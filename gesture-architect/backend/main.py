"""Gesture Architect backend: camera → hand tracking → gestures → commands → browser.

Run from the project folder:

    python backend/main.py            # opens the app in your browser
    python backend/main.py --no-camera  # mouse/keyboard only
"""
from __future__ import annotations

import argparse
import base64
import logging
import os
import sys
import threading
import time
import webbrowser
from pathlib import Path

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
os.environ.setdefault("GLOG_minloglevel", "2")

import cv2  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
from camera import Camera, CameraError  # noqa: E402
from command_controller import CommandController  # noqa: E402
from gesture_recognition import GestureRecognizer  # noqa: E402
from server import AppServer  # noqa: E402

log = logging.getLogger("gesture_architect")
ROOT = Path(__file__).resolve().parent.parent
PROCESS_WIDTH = 640
PREVIEW_INTERVAL_S = 0.12
OPEN_TIMEOUT_S = 15.0       # MSMF can be slow; anything longer is treated as a hung driver


class TrackingLoop:
    """Runs on its own thread so camera work never blocks the network or the browser."""

    def __init__(self, server: AppServer, camera_index: int) -> None:
        self.server = server
        self.camera_index = camera_index
        self.recognizer = GestureRecognizer()
        self.controller = CommandController(self.recognizer.config)
        self._running = True
        self.paused = False
        self._pending_open: threading.Thread | None = None
        self.last_beat = time.monotonic()     # updated every loop pass; a stall means a hung driver
        self.camera_live = False
        self._stall_reported = False
        self._thread = threading.Thread(target=self._run, name="tracking", daemon=True)

    def start(self) -> None:
        self._thread.start()

    def stop(self) -> None:
        self._running = False
        self._thread.join(timeout=5)

    def handle_message(self, message: dict) -> None:
        if message.get("type") == "config":
            values = {k: v for k, v in message.items() if k != "type"}
            if isinstance(values.get("paused"), bool):
                self.paused = values.pop("paused")
                log.info("Tracking %s from the app", "paused" if self.paused else "resumed")
            changed = self.recognizer.configure(**values)
            log.info("Gesture settings changed: %s", ", ".join(changed) or "nothing")
            self._publish_config()

    def _publish_config(self) -> None:
        self.server.publish({"type": "config", **self.recognizer.config.as_dict(), "paused": self.paused})

    def _status(self, state: str, message: str) -> None:
        log.info("Tracking %s: %s", state, message)
        self.server.publish({"type": "status", "tracking": state, "message": message})

    def _run(self) -> None:
        self._publish_config()
        try:
            from hand_tracking import HAND_CONNECTIONS, HandTracker
            self._status("loading", "Loading hand model…")
            tracker = HandTracker()
        except Exception as exc:   # ModelError or MediaPipe failure; mouse still works
            log.exception("Hand tracker failed")
            self._status("error", f"Hand tracking unavailable: {exc}")
            return

        camera = None
        last_preview = 0.0
        frames, fps_t0 = 0, time.monotonic()
        try:
            while self._running:
                self.last_beat = time.monotonic()
                self._stall_reported = False
                self.camera_live = camera is not None
                if self.paused:
                    if camera is not None:          # free the webcam (and battery) while paused
                        camera.release()
                        camera = None
                        self._status("paused", "Camera paused — press RESUME in the hand panel.")
                    time.sleep(0.2)
                    continue
                if camera is None:
                    camera = Camera(self.camera_index)
                    self._status("starting", f"Opening camera {self.camera_index}…")
                    error = self._open_with_timeout(camera, OPEN_TIMEOUT_S)
                    if error:
                        camera = None
                        self._status("error", f"{error} Retrying in 5 s.")
                        time.sleep(5)
                        continue
                    self._status("ok", f"Camera {self.camera_index} · {camera.width}×{camera.height}")

                ok, frame = camera.read()
                if not ok or frame is None:
                    camera.release()
                    camera = None
                    self._status("error", "Camera stopped delivering frames. Reconnecting…")
                    time.sleep(1)
                    continue

                frame = cv2.flip(frame, 1)              # mirror: moving right moves the cursor right
                h, w = frame.shape[:2]
                small = cv2.resize(frame, (PROCESS_WIDTH, max(1, round(h * PROCESS_WIDTH / w))))
                t0 = time.perf_counter()
                hands = tracker.detect(cv2.cvtColor(small, cv2.COLOR_BGR2RGB))
                latency = (time.perf_counter() - t0) * 1000
                now = time.monotonic()
                states = self.recognizer.update(
                    [(hand.label, hand.landmarks, hand.image_size, hand.score) for hand in hands], now)
                for event in self.controller.update(states, now):
                    self.server.publish(event)

                frames += 1
                if now - last_preview >= PREVIEW_INTERVAL_S and self.server.client_count:
                    last_preview = now
                    fps = frames / max(1e-6, now - fps_t0)
                    frames, fps_t0 = 0, now
                    self.server.publish({
                        "type": "preview", "fps": round(fps, 1), "latency": round(latency),
                        "confidence": round(max((s.score for s in states), default=0.0), 2),
                        "image": self._preview(small, hands, states, HAND_CONNECTIONS)})
        finally:
            if camera is not None:
                camera.release()
            tracker.close()

    def _open_with_timeout(self, camera: Camera, timeout: float) -> str | None:
        """Open the camera on a helper thread. Some Windows drivers hang forever inside
        VideoCapture; this turns a silent hang into a clear message instead."""
        if self._pending_open is not None and self._pending_open.is_alive():
            return "The camera is still not responding (a previous attempt is stuck)."
        result: dict = {}

        def attempt() -> None:
            try:
                camera.open()
                result["ok"] = True
            except CameraError as exc:
                result["error"] = str(exc)
            except Exception as exc:  # unexpected driver/OpenCV failure
                result["error"] = f"Camera error: {exc}"

        thread = threading.Thread(target=attempt, name="camera-open", daemon=True)
        thread.start()
        thread.join(timeout)
        if thread.is_alive():
            self._pending_open = thread
            log.warning("Camera %d did not answer within %.0f s", self.camera_index, timeout)
            return (f"Camera {self.camera_index} did not respond within {timeout:.0f} s. Close other apps using it "
                    "(Teams, Zoom, Camera app, Ghost Lab), or restart with --camera 1.")
        return result.get("error")

    def check_stall(self) -> None:
        """Called by the main thread: report a camera that stopped answering mid-read."""
        if self.camera_live and not self.paused and not self._stall_reported and time.monotonic() - self.last_beat > 8:
            self._stall_reported = True
            self._status("error", "The camera stopped responding. Unplug/replug it or close other camera apps, "
                                  "then restart Gesture Architect.")

    @staticmethod
    def _preview(image, hands, states, connections) -> str:
        """Small JPEG of the camera with the skeletons drawn, for the tracking panel."""
        view = image.copy()
        for hand, state in zip(hands, states):
            color = (0, 60, 255) if state.pose.value == "pinch" else (0, 212, 255)
            pts = hand.landmarks.astype(int).tolist()
            for a, b in connections:
                cv2.line(view, tuple(pts[a]), tuple(pts[b]), color, 2)
            for x, y in pts:
                cv2.circle(view, (x, y), 3, (17, 17, 17), -1)
        view = cv2.resize(view, (320, round(view.shape[0] * 320 / view.shape[1])))
        ok, jpeg = cv2.imencode(".jpg", view, [cv2.IMWRITE_JPEG_QUALITY, 60])
        return "data:image/jpeg;base64," + base64.b64encode(jpeg.tobytes()).decode("ascii") if ok else ""


def main() -> int:
    parser = argparse.ArgumentParser(description="Gesture Architect backend")
    parser.add_argument("--camera", type=int, default=0, help="webcam index (default 0)")
    parser.add_argument("--no-camera", action="store_true", help="serve the app without hand tracking")
    parser.add_argument("--http-port", type=int, default=8000)
    parser.add_argument("--ws-port", type=int, default=8765)
    parser.add_argument("--no-browser", action="store_true", help="do not open the browser")
    parser.add_argument("--debug", action="store_true", help="verbose logs; allow injected test gestures")
    args = parser.parse_args()
    logging.basicConfig(level=logging.DEBUG if args.debug else logging.INFO,
                        format="%(asctime)s %(levelname)-7s %(name)s: %(message)s")

    loop: TrackingLoop | None = None
    server = AppServer(ROOT, args.http_port, args.ws_port,
                       on_message=lambda m: loop.handle_message(m) if loop else None,
                       allow_inject=args.debug)
    try:
        server.start()
    except OSError as exc:
        print(f"\n  Gesture Architect could not start: port {args.http_port} or {args.ws_port} is busy ({exc}).\n"
              f"  It is probably ALREADY RUNNING in another window: open http://127.0.0.1:{args.http_port}/\n"
              "  or close that window (Ctrl+C) and try again.\n", flush=True)
        return 1

    if args.no_camera:
        server.publish({"type": "status", "tracking": "off", "message": "Started with --no-camera"})
    else:
        loop = TrackingLoop(server, args.camera)
        loop.start()

    url = f"http://127.0.0.1:{args.http_port}/"
    if not args.no_browser:
        webbrowser.open(url)
    print("\n" + "=" * 64 +
          "\n  GESTURE ARCHITECT IS RUNNING"
          f"\n  Open in your browser:  http://127.0.0.1:{args.http_port}/"
          "\n  Keep this window open while you work. Press Ctrl+C here to stop."
          "\n" + "=" * 64 + "\n", flush=True)
    try:
        while True:
            time.sleep(0.5)
            if loop is not None:
                loop.check_stall()
    except KeyboardInterrupt:
        log.info("Shutting down…")
    finally:
        if loop is not None:
            loop.stop()
        server.stop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
