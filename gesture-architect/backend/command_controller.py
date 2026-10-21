"""Maps stable hand states to application commands (pure logic, easy to test).

Events produced (all plain dicts, sent to the frontend as JSON):

    cursor          every frame: x, y (0..1), pose, angle, hands, hold (0..1 progress of a held pose)
    pinch_start     primary hand starts pinching   x, y, angle
    pinch_move      ...while pinching              x, y, angle
    pinch_end       ...releases                    x, y
    pinch_cancel    pinch aborted (hand lost, second hand joined)
    tool_next       open palm held for hold_s
    confirm         fist held for hold_s
    undo            V-sign (index + middle finger) held for hold_s
    two_hand_start / two_hand_move / two_hand_end
                    both hands pinching: scale (distance ratio), rotation (deg), x, y (midpoint)
    hand_lost       primary hand gone for longer than lost_grace_s
"""
from __future__ import annotations

import math
from collections import deque

from gesture_recognition import GestureConfig, HandState, Pose

HOLD_COMMANDS = {Pose.OPEN_PALM: "tool_next", Pose.FIST: "confirm", Pose.PEACE: "undo"}
# A pinch is only reported after confirm_frames, and the hand drifts while the fingers
# close or open. pinch_start / pinch_end use where the cursor was this long before.
PINCH_BACKDATE_S = 0.12


class CommandController:
    def __init__(self, config: GestureConfig | None = None) -> None:
        self.config = config or GestureConfig()
        self._primary: str | None = None
        self._last_seen = 0.0
        self._pinching = False
        self._ignore_pinch = False       # after a two-hand gesture, wait for a release
        self._two_hand: dict | None = None
        self._hold_pose: Pose | None = None
        self._hold_start = 0.0
        self._hold_fired = False
        self._last_command = -1e9
        self._trail: deque = deque(maxlen=60)     # (time, x, y) of the primary cursor

    def update(self, states: list[HandState], now: float) -> list[dict]:
        events: list[dict] = []
        primary = self._pick_primary(states)
        if primary is None:
            if self._primary is not None and now - self._last_seen > self.config.lost_grace_s:
                events += self._reset("hand_lost")
            return events
        if primary.label != self._primary:
            self._trail.clear()
        self._primary, self._last_seen = primary.label, now
        self._trail.append((now, primary.x, primary.y))

        hold = self._update_hold(primary, now, events)
        events.insert(0, {
            "type": "cursor", "x": round(primary.x, 4), "y": round(primary.y, 4),
            "pose": primary.pose.value, "angle": round(primary.angle, 1),
            "hands": len(states), "hold": round(hold, 2), "hand": primary.label,
            "holdPose": self._hold_pose.value if self._hold_pose else None,
        })

        pinching_hands = [s for s in states if s.pose == Pose.PINCH]
        if len(states) >= 2 and len(pinching_hands) >= 2:
            self._two_hands(pinching_hands[0], pinching_hands[1], events)
            return events
        if self._two_hand is not None:
            events.append({"type": "two_hand_end"})
            self._two_hand = None
            self._ignore_pinch = True

        is_pinch = primary.pose == Pose.PINCH
        if self._ignore_pinch:
            if is_pinch:
                is_pinch = False
            else:
                self._ignore_pinch = False
        pos = {"x": round(primary.x, 4), "y": round(primary.y, 4), "angle": round(primary.angle, 1)}
        if is_pinch and not self._pinching:
            self._pinching = True
            events.append({"type": "pinch_start", **pos, **self._settled(now)})
        elif is_pinch:
            events.append({"type": "pinch_move", **pos})
        elif self._pinching:
            self._pinching = False
            events.append({"type": "pinch_end", **self._settled(now)})
        return events

    def _settled(self, now: float) -> dict:
        """Cursor position PINCH_BACKDATE_S ago (before the fingers started moving)."""
        target = now - PINCH_BACKDATE_S
        best = self._trail[-1] if self._trail else (now, 0.0, 0.0)
        for sample in self._trail:
            if sample[0] <= target:
                best = sample
            else:
                break
        return {"x": round(best[1], 4), "y": round(best[2], 4)}

    def _pick_primary(self, states: list[HandState]) -> HandState | None:
        if not states:
            return None
        preferred = self.config.primary_hand
        if preferred in ("right", "left"):         # a fixed hand always wins when visible
            for state in states:
                if state.label.lower().startswith(preferred):
                    return state
        for state in states:                      # otherwise stay with the hand we already follow
            if state.label == self._primary:
                return state
        for state in states:
            if state.label == "Right":
                return state
        return states[0]

    def _update_hold(self, primary: HandState, now: float, events: list[dict]) -> float:
        pose = primary.pose if primary.pose in HOLD_COMMANDS and not self._pinching else None
        if pose != self._hold_pose:
            self._hold_pose, self._hold_start, self._hold_fired = pose, now, False
        if pose is None:
            return 0.0
        progress = min(1.0, (now - self._hold_start) / self.config.hold_s)
        if progress >= 1.0 and not self._hold_fired and now - self._last_command >= self.config.cooldown_s:
            self._hold_fired = True
            self._last_command = now
            events.append({"type": HOLD_COMMANDS[pose]})
        return 0.0 if self._hold_fired else progress

    def _two_hands(self, a: HandState, b: HandState, events: list[dict]) -> None:
        dx = (b.x - a.x) * a.aspect
        dy = b.y - a.y
        distance = math.hypot(dx, dy)
        angle = math.degrees(math.atan2(dy, dx))
        mid = {"x": round((a.x + b.x) / 2, 4), "y": round((a.y + b.y) / 2, 4)}
        if self._pinching:                        # a one-hand drag turns into a two-hand gesture
            self._pinching = False
            events.append({"type": "pinch_cancel"})
        if self._two_hand is None:
            self._two_hand = {"distance": max(distance, 1e-6), "angle": angle}
            events.append({"type": "two_hand_start", **mid})
            return
        rotation = (angle - self._two_hand["angle"] + 180) % 360 - 180
        events.append({
            "type": "two_hand_move", **mid,
            "scale": round(distance / self._two_hand["distance"], 4),
            "rotation": round(rotation, 2),
        })

    def _reset(self, reason: str) -> list[dict]:
        events = []
        if self._pinching:
            events.append({"type": "pinch_cancel"})
        if self._two_hand is not None:
            events.append({"type": "two_hand_end"})
        events.append({"type": reason})
        self._primary = None
        self._pinching = False
        self._two_hand = None
        self._ignore_pinch = False
        self._hold_pose = None
        return events
