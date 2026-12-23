import base64
import struct
import tempfile
import unittest
from pathlib import Path

from extract_web_models import extract, is_fbx, is_glb


def make_fbx() -> bytes:
    return b"Kaydara FBX Binary  \x00\x1a\x00" + struct.pack("<I", 7400) + b"\x00" * 16


def make_glb() -> bytes:
    json_chunk = b'{}  '
    total_length = 12 + 8 + len(json_chunk)
    return (
        struct.pack("<4sII", b"glTF", 2, total_length)
        + struct.pack("<II", len(json_chunk), 0x4E4F534A)
        + json_chunk
    )


class ExtractWebModelsTests(unittest.TestCase):
    def test_glb_header_validation(self) -> None:
        self.assertTrue(is_glb(make_glb()))
        self.assertFalse(is_glb(b"not a glb"))

    def test_extracts_direct_glb_data_uri(self) -> None:
        glb = make_glb()
        encoded = base64.b64encode(glb).decode("ascii")
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source, output = root / "source", root / "output"
            source.mkdir()
            (source / "rp_host.js").write_text(
                '(window.GLM=window.GLM||{})["rp_host"]={"glb":"data:model/gltf-binary;base64,'
                + encoded + '"};',
                encoding="utf-8",
            )
            manifest = extract([source], output)
            self.assertEqual(len(manifest["assets"]), 1)
            self.assertEqual((output / "rp_host_glb.glb").read_bytes(), glb)

    def test_extracts_direct_base64_glb_assignment(self) -> None:
        glb = make_glb()
        encoded = base64.b64encode(glb).decode("ascii")
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source, output = root / "source", root / "output"
            source.mkdir()
            (source / "anims.js").write_text(
                '(window.GLM=window.GLM||{})["anims"]="' + encoded + '";',
                encoding="utf-8",
            )
            manifest = extract([source], output)
            self.assertEqual((output / "anims.glb").read_bytes(), glb)
            self.assertEqual(len(manifest["assets"]), 1)

    def test_extracts_direct_base64_fbx_assignment(self) -> None:
        fbx = make_fbx()
        encoded = base64.b64encode(fbx).decode("ascii")
        self.assertTrue(is_fbx(fbx))
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source, output = root / "source", root / "output"
            source.mkdir()
            (source / "idle.js").write_text(
                '(window.GLM=window.GLM||{})["idle"]="' + encoded + '";',
                encoding="utf-8",
            )
            manifest = extract([source], output)
            self.assertEqual((output / "idle.fbx").read_bytes(), fbx)
            self.assertEqual(manifest["assets"][0]["mime"], "model/vnd.autodesk.fbx")

    def test_reassembles_chunked_player_glb(self) -> None:
        glb = make_glb()
        encoded = base64.b64encode(glb).decode("ascii")
        split = len(encoded) // 2
        template = '(window.GLM=window.GLM||{})["player"]=((window.GLM||{})["player"]||"")+"%s";'
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source, output = root / "source", root / "output"
            source.mkdir()
            (source / "player_p1.js").write_text(template % encoded[:split], encoding="utf-8")
            (source / "player_p2.js").write_text(template % encoded[split:], encoding="utf-8")
            manifest = extract([source], output)
            self.assertEqual((output / "player.glb").read_bytes(), glb)
            self.assertEqual(len(manifest["assets"]), 1)


if __name__ == "__main__":
    unittest.main()
