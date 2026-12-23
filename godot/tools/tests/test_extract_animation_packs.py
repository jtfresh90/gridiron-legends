import json
import tempfile
import unittest
from pathlib import Path

from extract_animation_packs import extract_animation_packs, parse_assignment, validate_clip


def clip(name: str) -> dict:
    return {
        "name": name,
        "duration": 1.0,
        "tracks": [{
            "name": "mixamorigHips.quaternion",
            "type": "quaternion",
            "times": [0.0],
            "values": [0.0, 0.0, 0.0, 1.0],
        }],
    }


class ExtractAnimationPackTests(unittest.TestCase):
    def test_parses_panim_and_mx82_assignment(self) -> None:
        payload = {"mx": {"run": clip("run")}, "rp": {}}
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary) / "peopleanim2.js"
            source.write_text("window.PANIM=" + json.dumps(payload) + ";", encoding="utf-8")
            self.assertEqual(parse_assignment(source, "PANIM"), payload)

    def test_validates_clip_track_key_width(self) -> None:
        validate_clip(clip("idle"), "idle")
        bad = clip("bad")
        bad["tracks"][0]["values"] = [0.0, 0.0, 1.0]
        with self.assertRaisesRegex(ValueError, "mismatched key values"):
            validate_clip(bad, "bad")

    def test_extracts_full_player_sideliner_and_supplemental_packs(self) -> None:
        panim = {
            "mx": {f"player_{index}": clip(f"player_{index}") for index in range(35)},
            "rp": {
                actor: {f"actor_clip_{index}": clip(f"actor_clip_{index}") for index in range(23)}
                for actor in ("nathan", "manuel", "sophia")
            },
        }
        mixamo82 = {f"extra_{index}": clip(f"extra_{index}") for index in range(8)}
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            people = root / "peopleanim2.js"
            mixamo = root / "mixamo82.js"
            output = root / "output"
            people.write_text("window.PANIM=" + json.dumps(panim) + ";", encoding="utf-8")
            mixamo.write_text("window.MX82=" + json.dumps(mixamo82) + ";", encoding="utf-8")
            manifest = extract_animation_packs(people, mixamo, output)
            self.assertEqual(manifest["player_clip_count"], 35)
            self.assertEqual(manifest["sideline_clip_count"], 69)
            self.assertEqual(manifest["supplemental_clip_count"], 8)
            self.assertEqual(json.loads((output / "peopleanim2_player.json").read_text()), panim["mx"])
            self.assertEqual(json.loads((output / "peopleanim2_sideliners.json").read_text()), panim["rp"])
            self.assertEqual(json.loads((output / "mixamo82.json").read_text()), mixamo82)


if __name__ == "__main__":
    unittest.main()
