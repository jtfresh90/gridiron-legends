import base64
import json
import struct
import tempfile
import unittest
from pathlib import Path

from extract_staff_animations import decompress_staff_animations


def packed_clip(name: str) -> dict:
    frames = 2
    bones = ["hip", "spine_01"]
    quaternion_values = [0, 0, 0, 32767] * (len(bones) * frames)
    position_values = [0.0, 100.0, 0.0, 0.0, 101.0, 0.0]
    quaternion_bytes = struct.pack(f"<{len(quaternion_values)}h", *quaternion_values)
    position_bytes = struct.pack("<6f", *position_values)
    return {
        "fps": 20,
        "dur": 0.1,
        "n": frames,
        "b": bones,
        "q": base64.b64encode(quaternion_bytes).decode("ascii"),
        "p": base64.b64encode(position_bytes).decode("ascii"),
    }


class ExtractStaffAnimationsTests(unittest.TestCase):
    def test_decompresses_packed_quaternion_and_root_position_tracks(self) -> None:
        fixture = {
            "mx": {"coach_pose": packed_clip("coach_pose")},
            "rp": {actor: {"coach_pose": packed_clip("coach_pose")} for actor in ("sophia", "nathan", "manuel")},
        }
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "staffanim.js"
            output = root / "output"
            # The production counts are fixed in the converter; duplicate the
            # minimal record to their required cardinalities for this fixture.
            for name in range(14):
                fixture["mx"][f"mx_{name}"] = packed_clip(f"mx_{name}")
            for actor in fixture["rp"]:
                for name in range(21):
                    fixture["rp"][actor][f"rp_{name}"] = packed_clip(f"rp_{name}")
            fixture["mx"].pop("coach_pose")
            for actor in fixture["rp"]:
                fixture["rp"][actor].pop("coach_pose")
            source.write_text("window.STAFFANIM=" + json.dumps(fixture) + ";", encoding="utf-8")
            manifest = decompress_staff_animations(source, output)
            self.assertEqual(manifest["player_clip_count"], 14)
            self.assertEqual(manifest["sideline_clip_count"], 63)
            player = json.loads((output / "staffanim_player.json").read_text())
            clip = player["mx_0"]
            self.assertEqual(len(clip["tracks"]), 3)
            self.assertEqual(clip["tracks"][0]["name"], "hip.quaternion")
            self.assertEqual(clip["tracks"][0]["values"], [0.0, 0.0, 0.0, 1.0] * 2)
            self.assertEqual(clip["tracks"][-1]["values"], [0.0, 100.0, 0.0, 0.0, 101.0, 0.0])


if __name__ == "__main__":
    unittest.main()
