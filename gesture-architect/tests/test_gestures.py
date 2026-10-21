"""Gesture recognition and gesture → command mapping, with synthetic landmarks.

Run from the project folder:  python -m unittest discover -s tests -v
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "backend"))
from command_controller import CommandController  # noqa: E402
from gesture_recognition import (  # noqa: E402
    GestureConfig, GestureRecognizer, HandState, OneEuroFilter, Pose, classify_pose, hand_angle, pinch_ratio,
)

SIZE = (640, 360)


def hand(extended=(True, True, True, True), pinch=False, offset=(0.0, 0.0), roll_deg=0.0) -> np.ndarray:
    """21 landmarks of an upright right hand (pixels). Wrist at the bottom, fingers up."""
    lm = np.zeros((21, 2), np.float32)
    wrist = np.array([300.0, 300.0])
    lm[0] = wrist
    for i, x in enumerate((-30, -10, 10, 30)):             # index, middle, ring, pinky
        base = 5 + 4 * i                                     # MCP, PIP, DIP, TIP indices
        lm[base] = wrist + (x, -100)                         # MCP
        lm[base + 1] = wrist + (x, -150)                     # PIP
        if extended[i]:
            lm[base + 2] = wrist + (x, -175)
            lm[base + 3] = wrist + (x, -200)                 # tip far from wrist
        else:
            lm[base + 2] = wrist + (x, -125)
            lm[base + 3] = wrist + (x, -110)                 # tip curled back toward the palm
    lm[1], lm[2], lm[3] = wrist + (-50, -30), wrist + (-70, -60), wrist + (-80, -90)
    lm[4] = lm[8] + (4, 3) if pinch else wrist + (-95, -110)  # thumb tip
    if roll_deg:
        a = np.radians(roll_deg)
        rot = np.array([[np.cos(a), -np.sin(a)], [np.sin(a), np.cos(a)]])
        lm = (lm - wrist) @ rot.T + wrist
    return (lm + np.array(offset)).astype(np.float32)


def state(pose: Pose, x=0.5, y=0.5, label="Right", angle=0.0) -> HandState:
    return HandState(label=label, pose=pose, x=x, y=y, angle=angle, pinch_ratio=0.1, aspect=16 / 9)


class PoseClassification(unittest.TestCase):
    def test_poses(self):
        self.assertEqual(classify_pose(hand(), pinched=False), Pose.OPEN_PALM)
        self.assertEqual(classify_pose(hand((False,) * 4), pinched=False), Pose.FIST)
        self.assertEqual(classify_pose(hand((True, False, False, False)), pinched=False), Pose.POINT)
        self.assertEqual(classify_pose(hand((True, True, False, False)), pinched=False), Pose.PEACE)
        self.assertEqual(classify_pose(hand((True, True, True, False)), pinched=False), Pose.NONE)
        self.assertEqual(classify_pose(hand(), pinched=True), Pose.PINCH)

    def test_pose_is_rotation_invariant(self):
        for roll in (-60, 30, 90):
            self.assertEqual(classify_pose(hand(roll_deg=roll), pinched=False), Pose.OPEN_PALM)
            self.assertEqual(classify_pose(hand((False,) * 4, roll_deg=roll), pinched=False), Pose.FIST)

    def test_pinch_ratio_is_scale_invariant(self):
        a = pinch_ratio(hand(pinch=True))
        big = (hand(pinch=True) - 300) * 2 + 300
        self.assertAlmostEqual(a, pinch_ratio(big), places=5)
        self.assertLess(a, 0.1)
        self.assertGreater(pinch_ratio(hand()), 0.6)

    def test_hand_angle(self):
        base = hand_angle(hand())
        self.assertAlmostEqual(hand_angle(hand(roll_deg=30)) - base, 30.0, places=3)
        self.assertAlmostEqual(hand_angle(hand(roll_deg=-45)) - base, -45.0, places=3)


class Recognizer(unittest.TestCase):
    def feed(self, rec, lm, n, t0=0.0, label="Right"):
        out = None
        for i in range(n):
            out = rec.update([(label, lm, SIZE)], t0 + i / 30)
        return out

    def test_debounce_requires_confirm_frames(self):
        rec = GestureRecognizer(GestureConfig(confirm_frames=3))
        self.assertEqual(self.feed(rec, hand(), 2)[0].pose, Pose.NONE)
        self.assertEqual(self.feed(rec, hand(), 1, t0=0.1)[0].pose, Pose.OPEN_PALM)

    def test_single_glitch_frame_is_ignored(self):
        rec = GestureRecognizer(GestureConfig(confirm_frames=3))
        self.feed(rec, hand(), 5)
        out = self.feed(rec, hand((False,) * 4), 1, t0=0.5)       # one fist frame
        self.assertEqual(out[0].pose, Pose.OPEN_PALM)

    def test_pinch_hysteresis(self):
        cfg = GestureConfig(pinch_close=0.30, pinch_open=0.45, confirm_frames=1)
        rec = GestureRecognizer(cfg)
        lm = hand()
        def with_gap(ratio):
            x = lm.copy()
            size = np.linalg.norm(x[0] - x[9])
            x[4] = x[8] + (ratio * size, 0)
            return x
        self.assertEqual(self.feed(rec, with_gap(0.35), 1)[0].pose, Pose.OPEN_PALM)   # not yet pinching
        self.assertEqual(self.feed(rec, with_gap(0.20), 1, 0.1)[0].pose, Pose.PINCH)
        self.assertEqual(self.feed(rec, with_gap(0.40), 1, 0.2)[0].pose, Pose.PINCH)   # inside the band: hold
        self.assertNotEqual(self.feed(rec, with_gap(0.50), 1, 0.3)[0].pose, Pose.PINCH)

    def test_cursor_is_normalised_and_smoothed(self):
        rec = GestureRecognizer(GestureConfig(confirm_frames=1, cursor_anchor="fingertip"))
        out = self.feed(rec, hand((True, False, False, False)), 10)
        self.assertAlmostEqual(out[0].x, (300 - 30) / 640, places=3)
        self.assertAlmostEqual(out[0].y, (300 - 200) / 360, places=3)
        jitter = [rec.update([("Right", hand((True, False, False, False), offset=(dx, 0)), SIZE)], 1 + i / 30)[0].x
                  for i, dx in enumerate([3, -3] * 10)]
        self.assertLess(max(jitter) - min(jitter), 6 / 640)     # ±3 px of noise is damped

    def test_config_is_clamped(self):
        cfg = GestureConfig()
        cfg.update(pinch_close=5, confirm_frames=99.7, unknown=1, hold_s="x")
        self.assertEqual(cfg.pinch_close, 0.6)
        self.assertEqual(cfg.confirm_frames, 10)
        self.assertGreater(cfg.pinch_open, cfg.pinch_close)

    def test_primary_hand_setting(self):
        cfg = GestureConfig()
        self.assertEqual(cfg.update(primary_hand="left"), ["primary_hand"])
        self.assertEqual(cfg.primary_hand, "left")
        cfg.update(primary_hand="middle")          # invalid values are ignored
        self.assertEqual(cfg.primary_hand, "left")
        self.assertEqual(cfg.as_dict()["primary_hand"], "left")

    def test_one_euro_filter(self):
        f = OneEuroFilter(1.0, 0.0)
        self.assertEqual(f(5.0, 0.0), 5.0)
        self.assertLess(f(10.0, 1 / 30), 10.0)


class Commands(unittest.TestCase):
    def types(self, events):
        return [e["type"] for e in events if e["type"] != "cursor"]

    def test_pinch_start_move_end(self):
        c = CommandController(GestureConfig())
        self.assertEqual(self.types(c.update([state(Pose.POINT)], 0.0)), [])
        self.assertEqual(self.types(c.update([state(Pose.PINCH, 0.4)], 0.1)), ["pinch_start"])
        self.assertEqual(self.types(c.update([state(Pose.PINCH, 0.5)], 0.2)), ["pinch_move"])
        self.assertEqual(self.types(c.update([state(Pose.POINT, 0.5)], 0.3)), ["pinch_end"])

    def test_every_frame_has_a_cursor(self):
        c = CommandController(GestureConfig())
        events = c.update([state(Pose.POINT, 0.25, 0.75)], 0.0)
        self.assertEqual(events[0]["type"], "cursor")
        self.assertEqual((events[0]["x"], events[0]["y"], events[0]["pose"]), (0.25, 0.75, "point"))

    def test_open_palm_hold_switches_tool_once_with_cooldown(self):
        cfg = GestureConfig(hold_s=0.6, cooldown_s=2.0)
        c = CommandController(cfg)
        fired = []
        for i in range(30):                                    # hold for 1 s
            fired += self.types(c.update([state(Pose.OPEN_PALM)], i / 30))
        self.assertEqual(fired, ["tool_next"])
        c.update([state(Pose.POINT)], 1.0)                     # release and re-open quickly
        fired = []
        for i in range(10):
            fired += self.types(c.update([state(Pose.OPEN_PALM)], 1.05 + i * 0.07))
        self.assertEqual(fired, [], "cooldown blocks an immediate second command")

    def test_short_fist_does_nothing_long_fist_confirms(self):
        c = CommandController(GestureConfig(hold_s=0.6))
        out = []
        for i in range(5):
            out += self.types(c.update([state(Pose.FIST)], i / 30))
        self.assertEqual(out, [])
        for i in range(5, 25):
            out += self.types(c.update([state(Pose.FIST)], i / 30))
        self.assertEqual(out, ["confirm"])

    def test_v_sign_hold_undoes(self):
        c = CommandController(GestureConfig(hold_s=0.5))
        out = []
        for i in range(25):
            out += self.types(c.update([state(Pose.PEACE)], i / 30))
        self.assertEqual(out, ["undo"])

    def test_fixed_primary_hand_wins(self):
        c = CommandController(GestureConfig(primary_hand="left"))
        cursor = c.update([state(Pose.POINT, 0.8, label="Right"), state(Pose.POINT, 0.2, label="Left")], 0.0)[0]
        self.assertEqual((cursor["x"], cursor["hand"]), (0.2, "Left"))

    def test_hold_progress_is_reported(self):
        c = CommandController(GestureConfig(hold_s=1.0))
        c.update([state(Pose.FIST)], 0.0)
        cursor = c.update([state(Pose.FIST)], 0.5)[0]
        self.assertAlmostEqual(cursor["hold"], 0.5, places=2)

    def test_lost_hand_cancels_a_pinch_after_grace_period(self):
        c = CommandController(GestureConfig(lost_grace_s=0.3))
        c.update([state(Pose.PINCH)], 0.0)
        self.assertEqual(c.update([], 0.1), [])                # brief dropout ignored
        self.assertEqual(self.types(c.update([], 0.5)), ["pinch_cancel", "hand_lost"])

    def test_brief_dropout_does_not_break_a_drag(self):
        c = CommandController(GestureConfig(lost_grace_s=0.3))
        c.update([state(Pose.PINCH)], 0.0)
        c.update([], 0.1)
        self.assertEqual(self.types(c.update([state(Pose.PINCH)], 0.15)), ["pinch_move"])

    def test_two_hand_scale_and_rotation(self):
        c = CommandController(GestureConfig())
        a, b = state(Pose.PINCH, 0.4, 0.5, "Left"), state(Pose.PINCH, 0.6, 0.5, "Right")
        self.assertEqual(self.types(c.update([a, b], 0.0)), ["two_hand_start"])
        a2, b2 = state(Pose.PINCH, 0.3, 0.5, "Left"), state(Pose.PINCH, 0.7, 0.5, "Right")
        move = [e for e in c.update([a2, b2], 0.1) if e["type"] == "two_hand_move"][0]
        self.assertAlmostEqual(move["scale"], 2.0, places=3)
        self.assertAlmostEqual(move["rotation"], 0.0, places=3)
        self.assertEqual(self.types(c.update([state(Pose.POINT, label="Right")], 0.2)), ["two_hand_end"])

    def test_one_hand_drag_becomes_two_hand_gesture(self):
        c = CommandController(GestureConfig())
        c.update([state(Pose.PINCH, label="Right")], 0.0)
        types = self.types(c.update([state(Pose.PINCH, 0.6, label="Right"), state(Pose.PINCH, 0.3, label="Left")], 0.1))
        self.assertEqual(types, ["pinch_cancel", "two_hand_start"])
        # after the two-hand gesture, the remaining pinch must be released before a new drag
        c.update([state(Pose.PINCH, label="Right")], 0.2)
        self.assertEqual(self.types(c.update([state(Pose.PINCH, label="Right")], 0.3)), [])

    def test_primary_hand_is_sticky(self):
        c = CommandController(GestureConfig())
        c.update([state(Pose.POINT, 0.2, label="Left")], 0.0)
        cursor = c.update([state(Pose.POINT, 0.8, label="Right"), state(Pose.POINT, 0.2, label="Left")], 0.1)[0]
        self.assertEqual(cursor["x"], 0.2)


    def test_pinch_start_and_end_use_the_settled_position(self):
        c = CommandController(GestureConfig())
        for i in range(10):                                    # hover still at x = 0.30
            c.update([state(Pose.POINT, 0.30)], i * 0.033)
        c.update([state(Pose.POINT, 0.34)], 0.36)              # hand drifts while the fingers close
        start = [e for e in c.update([state(Pose.PINCH, 0.36)], 0.40) if e["type"] == "pinch_start"][0]
        self.assertEqual(start["x"], 0.30)
        for i in range(10):
            c.update([state(Pose.PINCH, 0.60)], 0.5 + i * 0.033)
        c.update([state(Pose.PINCH, 0.65)], 0.85)              # drift while opening
        end = [e for e in c.update([state(Pose.POINT, 0.68)], 0.88) if e["type"] == "pinch_end"][0]
        self.assertEqual(end["x"], 0.60)


class CursorAnchor(unittest.TestCase):
    def run_frames(self, cfg, lm):
        r = GestureRecognizer(cfg)
        out = None
        for i in range(6):
            out = r.update([("Right", lm, SIZE)], i / 30)[0]
        return out

    def test_knuckle_cursor_does_not_jump_when_pinching(self):
        cfg = GestureConfig(cursor_anchor="knuckle", confirm_frames=1)
        point = self.run_frames(cfg, hand((True, False, False, False)))
        pinch = self.run_frames(cfg, hand((True, False, False, False), pinch=True))
        self.assertAlmostEqual(point.x, pinch.x, places=3)
        self.assertAlmostEqual(point.y, pinch.y, places=3)

    def test_anchor_setting(self):
        cfg = GestureConfig()
        self.assertEqual(cfg.cursor_anchor, "knuckle")
        self.assertEqual(cfg.update(cursor_anchor="fingertip"), ["cursor_anchor"])
        cfg.update(cursor_anchor="elbow")
        self.assertEqual(cfg.cursor_anchor, "fingertip")


if __name__ == "__main__":
    unittest.main()
