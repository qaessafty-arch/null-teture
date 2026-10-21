"""MediaPipe hand landmark detection (model download on first use)."""
from __future__ import annotations

import logging
import os
import shutil
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path

import mediapipe as mp
import numpy as np
from mediapipe.tasks.python import BaseOptions, vision

log = logging.getLogger(__name__)

HAND_MODEL = "hand_landmarker.task"
HAND_MODEL_URL = (
    "https://storage.googleapis.com/mediapipe-models/hand_landmarker/"
    "hand_landmarker/float16/latest/hand_landmarker.task"
)
HAND_CONNECTIONS = [(c.start, c.end) for c in vision.HandLandmarksConnections.HAND_CONNECTIONS]


class ModelError(RuntimeError):
    """The hand model is missing and could not be downloaded."""


def _models_dir() -> Path:
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent / "models"
    return Path(__file__).resolve().parent.parent / "models"


def ensure_hand_model() -> Path:
    target = _models_dir() / HAND_MODEL
    if target.is_file() and target.stat().st_size > 0:
        return target
    partial = target.with_name(target.name + ".part")
    log.info("Downloading %s to %s", HAND_MODEL, target)
    try:
        target.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(HAND_MODEL_URL, timeout=60) as response, open(partial, "wb") as handle:
            shutil.copyfileobj(response, handle)
        os.replace(partial, target)
    except (OSError, urllib.error.URLError) as exc:
        partial.unlink(missing_ok=True)
        raise ModelError(
            f"Could not download the hand model ({exc}). Download it manually from\n"
            f"{HAND_MODEL_URL}\nand save it as\n{target}"
        ) from exc
    return target


@dataclass
class HandObservation:
    label: str               # "Left" / "Right" as reported by MediaPipe
    score: float
    landmarks: np.ndarray    # (21, 2) float32 pixel coordinates in the analysed image
    image_size: tuple[int, int]  # (width, height) of the analysed image


class HandTracker:
    """MediaPipe HandLandmarker in VIDEO mode (tracks hands between frames)."""

    def __init__(self, num_hands: int = 2) -> None:
        options = vision.HandLandmarkerOptions(
            base_options=BaseOptions(model_asset_path=str(ensure_hand_model())),
            running_mode=vision.RunningMode.VIDEO,
            num_hands=num_hands,
            min_hand_detection_confidence=0.6,
            min_hand_presence_confidence=0.5,
            min_tracking_confidence=0.5,
        )
        self._landmarker = vision.HandLandmarker.create_from_options(options)
        self._last_timestamp = -1

    def detect(self, rgb: np.ndarray) -> list[HandObservation]:
        h, w = rgb.shape[:2]
        timestamp = int(time.monotonic() * 1000)
        if timestamp <= self._last_timestamp:   # VIDEO mode needs increasing timestamps
            timestamp = self._last_timestamp + 1
        self._last_timestamp = timestamp
        image = mp.Image(image_format=mp.ImageFormat.SRGB, data=np.ascontiguousarray(rgb))
        result = self._landmarker.detect_for_video(image, timestamp)
        hands = []
        for landmarks, handedness in zip(result.hand_landmarks, result.handedness):
            points = np.array([[p.x * w, p.y * h] for p in landmarks], dtype=np.float32)
            hands.append(HandObservation(handedness[0].category_name, handedness[0].score, points, (w, h)))
        return hands

    def close(self) -> None:
        self._landmarker.close()
