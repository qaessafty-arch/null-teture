"""Webcam capture with clear, user-facing error messages."""
from __future__ import annotations

import logging
import sys

import cv2
import numpy as np

log = logging.getLogger(__name__)


class CameraError(RuntimeError):
    """Raised when the webcam cannot be opened or stops producing frames."""


def _open_device(index: int) -> cv2.VideoCapture | None:
    # DirectShow opens webcams much faster than the default Media Foundation
    # backend on Windows, so it is tried first.
    if sys.platform == "win32":
        backends = [cv2.CAP_DSHOW, cv2.CAP_MSMF, cv2.CAP_ANY]
    else:
        backends = [cv2.CAP_ANY]
    for backend in backends:
        capture = cv2.VideoCapture(index, backend)
        if capture.isOpened():
            return capture
        capture.release()
    return None


class Camera:
    """Thin wrapper around cv2.VideoCapture that requests 720p and validates frames."""

    def __init__(self, index: int = 0, width: int = 1280, height: int = 720, fps: int = 30):
        self.index = index
        self._requested = (width, height, fps)
        self._capture: cv2.VideoCapture | None = None
        self.width = 0
        self.height = 0
        self.fps = 0.0

    @property
    def is_open(self) -> bool:
        return self._capture is not None

    def open(self) -> None:
        if self._capture is not None:
            return
        capture = _open_device(self.index)
        if capture is None:
            raise CameraError(
                f"No camera found at index {self.index}. Check that the webcam is connected "
                "and enabled, or choose another camera index in the settings panel."
            )

        width, height, fps = self._requested
        capture.set(cv2.CAP_PROP_FRAME_WIDTH, width)
        capture.set(cv2.CAP_PROP_FRAME_HEIGHT, height)
        capture.set(cv2.CAP_PROP_FPS, fps)
        capture.set(cv2.CAP_PROP_BUFFERSIZE, 1)

        # A camera can open yet deliver nothing when Windows blocks access,
        # so confirm that a real frame arrives before reporting success.
        ok, frame = capture.read()
        if not ok or frame is None:
            capture.release()
            raise CameraError(
                f"Camera {self.index} opened but returned no image. Check Windows Settings > "
                "Privacy & security > Camera (allow desktop apps) and close other apps "
                "such as Teams, Zoom or the Camera app that may be using the webcam."
            )

        self._capture = capture
        self.height, self.width = frame.shape[:2]
        reported = capture.get(cv2.CAP_PROP_FPS)
        self.fps = float(reported) if reported and reported > 1 else float(fps)
        log.info("Camera %d opened at %dx%d", self.index, self.width, self.height)

    def read(self) -> tuple[bool, np.ndarray | None]:
        if self._capture is None:
            return False, None
        return self._capture.read()

    def release(self) -> None:
        if self._capture is not None:
            self._capture.release()
            self._capture = None
            log.info("Camera %d released", self.index)
