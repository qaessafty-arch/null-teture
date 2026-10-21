"""Turns raw hand landmarks into stable, debounced hand poses and a smoothed cursor.

This module has no camera or network code, so it can be tested with synthetic
landmarks. Poses:

* POINT      - only the index finger extended (hover / aim)
* PINCH      - thumb tip touching index tip (grab, draw, place)
* OPEN_PALM  - all four fingers extended (held: switch tool)
* FIST       - no fingers extended (held: confirm / finish)
* PEACE      - index + middle extended, V-sign (held: undo)
"""
from __future__ import annotations

import math
from dataclasses import dataclass, fields
from enum import Enum

import numpy as np

WRIST, THUMB_TIP = 0, 4
INDEX_MCP, INDEX_PIP, INDEX_TIP = 5, 6, 8
MIDDLE_MCP, MIDDLE_PIP, MIDDLE_TIP = 9, 10, 12
RING_PIP, RING_TIP = 14, 16
PINKY_PIP, PINKY_TIP = 18, 20
FINGERS = ((INDEX_TIP, INDEX_PIP), (MIDDLE_TIP, MIDDLE_PIP), (RING_TIP, RING_PIP), (PINKY_TIP, PINKY_PIP))


class Pose(str, Enum):
    NONE = "none"
    POINT = "point"
    PINCH = "pinch"
    OPEN_PALM = "open_palm"
    FIST = "fist"
    PEACE = "peace"


@dataclass
class GestureConfig:
    """User-tunable sensitivity. All values can be changed live from the frontend."""

    pinch_close: float = 0.30          # pinch starts below this thumb-index / hand-size ratio
    pinch_open: float = 0.45           # ...and ends above this one (hysteresis band)
    confirm_frames: int = 3            # a new pose must persist this many frames
    smoothing_min_cutoff: float = 1.2  # One Euro filter: lower = steadier cursor, more lag
    smoothing_beta: float = 0.02       # One Euro filter: higher = less lag on fast moves
    hold_s: float = 0.6                # open palm / fist must be held this long
    cooldown_s: float = 1.0            # minimum time between two hold commands
    lost_grace_s: float = 0.3          # tracking gaps shorter than this are ignored
    primary_hand: str = "auto"         # which hand drives the cursor: auto | right | left
    cursor_anchor: str = "knuckle"     # knuckle (steady: does not move when you pinch) | fingertip

    LIMITS = {
        "pinch_close": (0.1, 0.6), "pinch_open": (0.15, 0.9), "confirm_frames": (1, 10),
        "smoothing_min_cutoff": (0.05, 10.0), "smoothing_beta": (0.0, 1.0),
        "hold_s": (0.2, 3.0), "cooldown_s": (0.1, 5.0), "lost_grace_s": (0.05, 2.0),
    }

    def update(self, **values) -> list[str]:
        """Apply known keys (clamped to safe limits). Returns the keys that changed."""
        changed = []
        names = {f.name for f in fields(self)}
        hand = values.pop("primary_hand", None)
        if hand in ("auto", "right", "left"):
            self.primary_hand = hand
            changed.append("primary_hand")
        anchor = values.pop("cursor_anchor", None)
        if anchor in ("knuckle", "fingertip"):
            self.cursor_anchor = anchor
            changed.append("cursor_anchor")
        for key, value in values.items():
            if key not in names or not isinstance(value, (int, float)) or isinstance(value, bool):
                continue
            low, high = self.LIMITS[key]
            value = min(max(value, low), high)
            value = int(round(value)) if key == "confirm_frames" else float(value)
            setattr(self, key, value)
            changed.append(key)
        if self.pinch_open <= self.pinch_close:          # keep the hysteresis band valid
            self.pinch_open = self.pinch_close + 0.05
        return changed

    def as_dict(self) -> dict:
        return {f.name: getattr(self, f.name) for f in fields(self)}


def _dist(a: np.ndarray, b: np.ndarray) -> float:
    return float(np.linalg.norm(a - b))


def hand_size(lm: np.ndarray) -> float:
    return _dist(lm[WRIST], lm[MIDDLE_MCP])


def pinch_ratio(lm: np.ndarray) -> float:
    """Thumb-index distance divided by hand size; independent of camera distance."""
    size = hand_size(lm)
    return float("inf") if size < 1e-6 else _dist(lm[THUMB_TIP], lm[INDEX_TIP]) / size


def finger_extended(lm: np.ndarray, tip: int, pip: int) -> bool:
    """A finger is extended when its tip is clearly farther from the wrist than its middle joint."""
    return _dist(lm[WRIST], lm[tip]) > 1.15 * _dist(lm[WRIST], lm[pip])


def classify_pose(lm: np.ndarray, pinched: bool) -> Pose:
    if pinched:
        return Pose.PINCH
    extended = [finger_extended(lm, tip, pip) for tip, pip in FINGERS]
    count = sum(extended)
    if count == 4:
        return Pose.OPEN_PALM
    if count == 0:
        return Pose.FIST
    if extended[0] and count == 1:
        return Pose.POINT
    if extended[0] and extended[1] and count == 2:
        return Pose.PEACE
    return Pose.NONE


def hand_angle(lm: np.ndarray) -> float:
    """Roll of the hand in degrees: 0 = fingers up, positive = turned clockwise on screen."""
    dx, dy = (lm[MIDDLE_MCP] - lm[WRIST]).tolist()
    return math.degrees(math.atan2(dx, -dy))


class OneEuroFilter:
    """Speed-adaptive low-pass filter (Casiez et al. 2012): steady when slow, responsive when fast."""

    def __init__(self, min_cutoff: float, beta: float, d_cutoff: float = 1.0) -> None:
        self.min_cutoff, self.beta, self.d_cutoff = min_cutoff, beta, d_cutoff
        self._x: float | None = None
        self._dx = 0.0
        self._t: float | None = None

    @staticmethod
    def _alpha(cutoff: float, dt: float) -> float:
        tau = 1.0 / (2 * math.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)

    def __call__(self, x: float, t: float) -> float:
        if self._x is None or self._t is None or t <= self._t:
            self._x, self._t = x, t
            return x
        dt = t - self._t
        dx = (x - self._x) / dt
        a_d = self._alpha(self.d_cutoff, dt)
        self._dx = a_d * dx + (1 - a_d) * self._dx
        cutoff = self.min_cutoff + self.beta * abs(self._dx)
        a = self._alpha(cutoff, dt)
        self._x = a * x + (1 - a) * self._x
        self._t = t
        return self._x


@dataclass
class HandState:
    label: str
    pose: Pose
    x: float              # smoothed cursor, 0..1 of image width
    y: float              # smoothed cursor, 0..1 of image height
    angle: float          # smoothed hand roll in degrees
    pinch_ratio: float
    aspect: float         # image width / height, for undistorted two-hand maths
    score: float = 1.0    # handedness confidence from MediaPipe (0..1)


class _Track:
    def __init__(self, config: GestureConfig) -> None:
        self.pinched = False
        self.stable = Pose.NONE
        self.candidate = Pose.NONE
        self.count = 0
        self.fx = OneEuroFilter(config.smoothing_min_cutoff, config.smoothing_beta)
        self.fy = OneEuroFilter(config.smoothing_min_cutoff, config.smoothing_beta)
        self.fa = OneEuroFilter(config.smoothing_min_cutoff, config.smoothing_beta)
        self.last_angle: float | None = None


class GestureRecognizer:
    """Per-hand pose stabilisation (hysteresis + debounce) and cursor smoothing."""

    def __init__(self, config: GestureConfig | None = None) -> None:
        self.config = config or GestureConfig()
        self._tracks: dict[str, _Track] = {}

    def configure(self, **values) -> list[str]:
        changed = self.config.update(**values)
        if any(k.startswith("smoothing") for k in changed):
            self._tracks.clear()   # rebuild filters with the new parameters
        return changed

    def update(self, hands, now: float) -> list[HandState]:
        """``hands``: iterable of (label, landmarks_px (21,2), (width, height))."""
        cfg = self.config
        states, seen = [], set()
        for item in hands:
            label, lm, (w, h) = item[:3]
            score = item[3] if len(item) > 3 else 1.0
            if label in seen:             # MediaPipe occasionally labels both hands the same
                label = label + "2"
            seen.add(label)
            track = self._tracks.setdefault(label, _Track(cfg))

            ratio = pinch_ratio(lm)
            if track.pinched:
                track.pinched = ratio < cfg.pinch_open
            else:
                track.pinched = ratio < cfg.pinch_close
            raw = classify_pose(lm, track.pinched)

            if raw == track.candidate:
                track.count += 1
            else:
                track.candidate, track.count = raw, 1
            if track.count >= cfg.confirm_frames:
                track.stable = track.candidate

            # The index knuckle barely moves when the fingers close, so pinching does not shift
            # the cursor. Fingertip mode: pinch point while pinching, otherwise the index tip.
            if cfg.cursor_anchor == "knuckle":
                point = lm[INDEX_MCP]
            else:
                point = (lm[THUMB_TIP] + lm[INDEX_TIP]) / 2 if track.stable == Pose.PINCH else lm[INDEX_TIP]
            angle = hand_angle(lm)
            if track.last_angle is not None:          # unwrap so the filter never jumps 360°
                angle = track.last_angle + ((angle - track.last_angle + 180) % 360 - 180)
            track.last_angle = angle
            states.append(HandState(
                label=label,
                pose=track.stable,
                x=track.fx(float(point[0]) / w, now),
                y=track.fy(float(point[1]) / h, now),
                angle=track.fa(angle, now),
                pinch_ratio=ratio,
                aspect=w / h,
                score=float(score),
            ))
        for label in list(self._tracks):
            if label not in seen:
                del self._tracks[label]
        return states
