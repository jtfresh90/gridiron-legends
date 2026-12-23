import json
import struct
import tempfile
import unittest
from pathlib import Path

from convert_fab_geometry import build_glb, parse_fab_source


def fixture_payload() -> dict:
    return {
        "size": [1.0, 0.2, 1.0],
        "tri": 1,
        "parts": [{
            "name": "stage_panel",
            "mat": "M",
            "color": "#ffffff",
            "p": [0, 0, 0, 1, 0, 0, 0, 0, 1],
            "i": [0, 1, 2],
        }],
    }


def unpack_glb(data: bytes) -> tuple[dict, bytes]:
    magic, version, declared = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or declared != len(data):
        raise ValueError("invalid GLB header")
    json_length, json_type = struct.unpack_from("<II", data, 12)
    if json_type != 0x4E4F534A:
        raise ValueError("missing GLB JSON chunk")
    json_start = 20
    gltf = json.loads(data[json_start:json_start + json_length].decode("utf-8").rstrip(" \t\r\n"))
    bin_header = json_start + json_length
    bin_length, bin_type = struct.unpack_from("<II", data, bin_header)
    if bin_type != 0x004E4942:
        raise ValueError("missing GLB binary chunk")
    binary_start = bin_header + 8
    return gltf, data[binary_start:binary_start + bin_length]


class ConvertFabGeometryTests(unittest.TestCase):
    def test_parses_legacy_window_glm_assignment(self) -> None:
        payload = fixture_payload()
        with tempfile.TemporaryDirectory() as temporary:
            source = Path(temporary) / "fab_test.js"
            source.write_text(
                "(window.GLM=window.GLM||{})['fab_test']=" +
                json.dumps(payload) + ";",
                encoding="utf-8",
            )
            self.assertEqual(parse_fab_source(source), payload)

    def test_builds_glb_preserving_named_part_and_geometry(self) -> None:
        glb, stats = build_glb(fixture_payload(), "fab_test.js")
        gltf, binary = unpack_glb(glb)
        self.assertEqual(stats["parts"], 1)
        self.assertEqual(stats["vertices"], 3)
        self.assertEqual(stats["triangles"], 1)
        self.assertEqual(gltf["meshes"][0]["name"], "stage_panel")
        self.assertEqual(gltf["meshes"][0]["extras"]["sourcePartName"], "stage_panel")
        self.assertEqual(gltf["materials"][0]["extras"]["sourceMaterialIdentifier"], "M")
        self.assertEqual(gltf["extras"]["sourceDeclaredSize"], [1.0, 0.2, 1.0])

        position_view = gltf["bufferViews"][0]
        positions = struct.unpack_from(
            "<9f", binary, position_view["byteOffset"]
        )
        self.assertEqual(positions, (0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0))

        normal_view = gltf["bufferViews"][1]
        normals = struct.unpack_from("<9f", binary, normal_view["byteOffset"])
        self.assertEqual(normals, (0.0, -1.0, 0.0) * 3)

        index_view = gltf["bufferViews"][2]
        indices = struct.unpack_from("<3H", binary, index_view["byteOffset"])
        self.assertEqual(indices, (0, 1, 2))

    def test_rejects_out_of_range_indices(self) -> None:
        payload = fixture_payload()
        payload["parts"][0]["i"] = [0, 1, 3]
        with self.assertRaisesRegex(ValueError, "outside the vertex buffer"):
            build_glb(payload, "bad.js")

    def test_rejects_triangle_count_mismatch(self) -> None:
        payload = fixture_payload()
        payload["tri"] = 2
        with self.assertRaisesRegex(ValueError, "triangle count mismatch"):
            build_glb(payload, "bad.js")


if __name__ == "__main__":
    unittest.main()
