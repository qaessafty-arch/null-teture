"""Gesture Architect self-check. Run:  python backend\\diagnose.py

Prints PASS / FAIL for everything the app needs, so problems can be found quickly.
Each camera test has a time limit, so this script itself never hangs.
"""
from __future__ import annotations

import importlib
import platform
import socket
import struct
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
results: list[tuple[bool, str]] = []


def report(ok: bool, text: str) -> None:
    results.append((ok, text))
    print(f"  [{'PASS' if ok else 'FAIL'}] {text}", flush=True)


def main() -> int:
    print("\nGESTURE ARCHITECT — SELF-CHECK\n", flush=True)
    bits = struct.calcsize("P") * 8
    v = sys.version_info
    report(v[:2] in ((3, 10), (3, 11)) and bits == 64,
           f"Python {platform.python_version()} {bits}-bit ({sys.executable}) — needs 64-bit 3.10 or 3.11")

    for name, pin in (("cv2", "4.10"), ("mediapipe", "0.10.21"), ("numpy", "1.26"), ("websockets", "12")):
        try:
            mod = importlib.import_module(name)
            ver = getattr(mod, "__version__", "?")
            report(ver.startswith(pin), f"{name} {ver} (expected {pin}.x)")
        except Exception as exc:
            report(False, f"{name} cannot be imported: {exc}  → run: pip install -r requirements.txt")

    model = ROOT / "models" / "hand_landmarker.task"
    if model.is_file() and model.stat().st_size > 1_000_000:
        report(True, f"hand model at {model}")
    else:
        report(True, "hand model not downloaded yet — it downloads automatically on first start (needs internet)")

    for port in (8000, 8765):
        with socket.socket() as s:
            busy = s.connect_ex(("127.0.0.1", port)) == 0
        report(not busy, f"port {port} is free" if not busy else f"port {port} is BUSY — the app is probably already running; close that window")

    for name in ("index.html", "src/main.js", "vendor/three.module.js"):
        f = ROOT / "frontend" / name
        report(f.is_file(), f"frontend/{name}")
    html = (ROOT / "frontend" / "index.html").read_text(encoding="utf-8", errors="ignore") if (ROOT / "frontend" / "index.html").is_file() else ""
    report('id="approve-bar"' in html, "app version 6 (preview + ACCEPT / REJECT)")

    try:
        import cv2
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        backends = [("DirectShow", cv2.CAP_DSHOW), ("MediaFoundation", cv2.CAP_MSMF)] if sys.platform == "win32" else [("default", cv2.CAP_ANY)]
        found = False
        for index in range(3):
            for label, backend in backends:
                out: dict = {}

                def probe() -> None:
                    t0 = time.monotonic()
                    cap = cv2.VideoCapture(index, backend)
                    if cap.isOpened():
                        ok, frame = cap.read()
                        out["frame"] = frame.shape if ok and frame is not None else None
                    else:
                        out["frame"] = "closed"
                    cap.release()
                    out["s"] = time.monotonic() - t0

                th = threading.Thread(target=probe, daemon=True)
                th.start()
                th.join(10)
                if th.is_alive():
                    report(False, f"camera {index} via {label}: NO ANSWER after 10 s (driver hang)")
                elif out.get("frame") == "closed":
                    continue
                elif out.get("frame") is None:
                    report(False, f"camera {index} via {label}: opens but gives no image (privacy setting or in use)")
                else:
                    h, w = out["frame"][:2]
                    report(True, f"camera {index} via {label}: {w}×{h} image in {out['s']:.1f} s")
                    found = True
        if not found:
            report(False, "no working camera found — check Windows Settings > Privacy & security > Camera")
    except Exception as exc:
        report(False, f"camera test failed: {exc}")

    fails = sum(1 for ok, _ in results if not ok)
    print(f"\n  {len(results) - fails} passed, {fails} failed.", flush=True)
    print("  Copy everything above into the chat if you need help.\n", flush=True)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
