#!/usr/bin/env python3
"""Convert the legacy Fab indexed-mesh JSON payloads into lossless-geometry GLBs.

The source format stores named parts with flat XYZ positions, triangle indices,
a material identifier, and a hex colour. No UVs, texture images, or PBR values
are present in these payloads; those are not fabricated by this converter.
"""
from __future__ import annotations

import argparse
import json
import math
import re
import struct
from pathlib import Path
from typing import Any

ASSIGNMENT_RE = re.compile(r"\]\s*=\s*")
GLB_JSON_CHUNK = 0x4E4F534A
GLB_BIN_CHUNK = 0x004E4942


def parse_fab_source(source_path: Path) -> dict[str, Any]:
    source_text = source_path.read_text(encoding="utf-8")
    assignment = ASSIGNMENT_RE.search(source_text)
    if assignment is None:
        raise ValueError(f"{source_path}: missing window.GLM assignment")
    payload, _end = json.JSONDecoder().raw_decode(source_text[assignment.end():])
    if not isinstance(payload, dict):
        raise ValueError(f"{source_path}: Fab payload is not a JSON object")
    return payload


def _linear_channel(value: int) -> float:
    channel = value / 255.0
    if channel <= 0.04045:
        return channel / 12.92
    return ((channel + 0.055) / 1.055) ** 2.4


def _material_color(value: str) -> list[float]:
    if not re.fullmatch(r"#[0-9A-Fa-f]{6}", value):
        raise ValueError(f"Invalid Fab part colour: {value!r}")
    channels = [int(value[index:index + 2], 16) for index in (1, 3, 5)]
    return [_linear_channel(channel) for channel in channels] + [1.0]


def _compute_vertex_normals(positions: list[float], indices: list[int]) -> list[float]:
    vertex_count = len(positions) // 3
    normals = [0.0] * len(positions)
    for offset in range(0, len(indices), 3):
        ia, ib, ic = indices[offset:offset + 3]
        a = ia * 3
        b = ib * 3
        c = ic * 3
        ab = (
            positions[b] - positions[a],
            positions[b + 1] - positions[a + 1],
            positions[b + 2] - positions[a + 2],
        )
        ac = (
            positions[c] - positions[a],
            positions[c + 1] - positions[a + 1],
            positions[c + 2] - positions[a + 2],
        )
        nx = ab[1] * ac[2] - ab[2] * ac[1]
        ny = ab[2] * ac[0] - ab[0] * ac[2]
        nz = ab[0] * ac[1] - ab[1] * ac[0]
        for vertex in (a, b, c):
            normals[vertex] += nx
            normals[vertex + 1] += ny
            normals[vertex + 2] += nz

    for vertex in range(vertex_count):
        offset = vertex * 3
        length = math.sqrt(
            normals[offset] ** 2
            + normals[offset + 1] ** 2
            + normals[offset + 2] ** 2
        )
        if length > 1e-12:
            normals[offset] /= length
            normals[offset + 1] /= length
            normals[offset + 2] /= length
        else:
            # Degenerate/unreferenced vertices receive a deterministic finite normal.
            normals[offset:offset + 3] = [0.0, 1.0, 0.0]
    return normals


def _validate_payload(payload: dict[str, Any]) -> list[dict[str, Any]]:
    parts = payload.get("parts")
    if not isinstance(parts, list) or not parts:
        raise ValueError("Fab payload must contain a non-empty parts array")
    if not isinstance(payload.get("size"), list) or len(payload["size"]) != 3:
        raise ValueError("Fab payload must contain a three-axis size")

    checked: list[dict[str, Any]] = []
    triangle_total = 0
    names: set[str] = set()
    for index, part in enumerate(parts):
        if not isinstance(part, dict):
            raise ValueError(f"Part {index} is not an object")
        name = str(part.get("name", "")).strip()
        if not name:
            raise ValueError(f"Part {index} has no name")
        if name in names:
            raise ValueError(f"Duplicate Fab part name: {name}")
        names.add(name)

        positions = part.get("p")
        indices = part.get("i")
        if not isinstance(positions, list) or not positions or len(positions) % 3:
            raise ValueError(f"{name}: positions must be a non-empty flat XYZ array")
        if not isinstance(indices, list) or not indices or len(indices) % 3:
            raise ValueError(f"{name}: indices must be a non-empty triangle index array")
        vertex_count = len(positions) // 3
        if any(not isinstance(value, (int, float)) or not math.isfinite(value) for value in positions):
            raise ValueError(f"{name}: positions contain a non-finite/non-numeric value")
        if any(not isinstance(value, int) or value < 0 or value >= vertex_count for value in indices):
            raise ValueError(f"{name}: index is outside the vertex buffer")
        if any(value < 0 for value in positions):
            # Negative coordinates are valid in model space; this branch is intentionally absent.
            pass
        color = str(part.get("color", "#ffffff"))
        _material_color(color)
        material_name = str(part.get("mat", ""))
        if not material_name:
            raise ValueError(f"{name}: missing source material identifier")

        checked.append({
            "name": name,
            "material_name": material_name,
            "color": color,
            "positions": [float(value) for value in positions],
            "indices": indices,
        })
        triangle_total += len(indices) // 3

    expected_triangles = payload.get("tri")
    if expected_triangles is not None and int(expected_triangles) != triangle_total:
        raise ValueError(
            f"Fab triangle count mismatch: declared {expected_triangles}, "
            f"part buffers contain {triangle_total}"
        )
    return checked


def _append_aligned(binary: bytearray, data: bytes) -> int:
    while len(binary) % 4:
        binary.append(0)
    offset = len(binary)
    binary.extend(data)
    return offset


def build_glb(payload: dict[str, Any], source_name: str) -> tuple[bytes, dict[str, int]]:
    parts = _validate_payload(payload)
    binary = bytearray()
    buffer_views: list[dict[str, Any]] = []
    accessors: list[dict[str, Any]] = []
    meshes: list[dict[str, Any]] = []
    nodes: list[dict[str, Any]] = []
    materials: list[dict[str, Any]] = []
    material_indices: dict[tuple[str, str], int] = {}

    for part in parts:
        positions = part["positions"]
        indices = part["indices"]
        normals = _compute_vertex_normals(positions, indices)
        vertex_count = len(positions) // 3
        position_tuples = list(zip(positions[0::3], positions[1::3], positions[2::3]))
        minimum = [min(axis) for axis in zip(*position_tuples)]
        maximum = [max(axis) for axis in zip(*position_tuples)]

        position_bytes = struct.pack(f"<{len(positions)}f", *positions)
        normal_bytes = struct.pack(f"<{len(normals)}f", *normals)
        position_offset = _append_aligned(binary, position_bytes)
        normal_offset = _append_aligned(binary, normal_bytes)
        position_view = len(buffer_views)
        buffer_views.append({
            "buffer": 0, "byteOffset": position_offset,
            "byteLength": len(position_bytes), "target": 34962,
        })
        normal_view = len(buffer_views)
        buffer_views.append({
            "buffer": 0, "byteOffset": normal_offset,
            "byteLength": len(normal_bytes), "target": 34962,
        })
        position_accessor = len(accessors)
        accessors.append({
            "bufferView": position_view, "byteOffset": 0,
            "componentType": 5126, "count": vertex_count, "type": "VEC3",
            "min": minimum, "max": maximum,
        })
        normal_accessor = len(accessors)
        accessors.append({
            "bufferView": normal_view, "byteOffset": 0,
            "componentType": 5126, "count": vertex_count, "type": "VEC3",
        })

        index_component = 5123 if max(indices) <= 65535 else 5125
        index_format = "H" if index_component == 5123 else "I"
        index_bytes = struct.pack(f"<{len(indices)}{index_format}", *indices)
        index_offset = _append_aligned(binary, index_bytes)
        index_view = len(buffer_views)
        buffer_views.append({
            "buffer": 0, "byteOffset": index_offset,
            "byteLength": len(index_bytes), "target": 34963,
        })
        index_accessor = len(accessors)
        accessors.append({
            "bufferView": index_view, "byteOffset": 0,
            "componentType": index_component, "count": len(indices),
            "type": "SCALAR", "min": [min(indices)], "max": [max(indices)],
        })

        material_key = (part["material_name"], part["color"].lower())
        if material_key not in material_indices:
            material_indices[material_key] = len(materials)
            materials.append({
                "name": part["material_name"],
                "pbrMetallicRoughness": {
                    "baseColorFactor": _material_color(part["color"]),
                    "metallicFactor": 0.0,
                    "roughnessFactor": 0.7,
                },
                "extras": {
                    "sourceMaterialIdentifier": part["material_name"],
                    "sourceHexColor": part["color"],
                    "pbrParametersPresentInSource": False,
                },
            })
        material_index = material_indices[material_key]

        mesh_index = len(meshes)
        meshes.append({
            "name": part["name"],
            "primitives": [{
                "attributes": {
                    "POSITION": position_accessor,
                    "NORMAL": normal_accessor,
                },
                "indices": index_accessor,
                "material": material_index,
                "mode": 4,
            }],
            "extras": {
                "sourcePartName": part["name"],
                "sourceMaterialIdentifier": part["material_name"],
                "sourceVertexCount": vertex_count,
                "sourceIndexCount": len(indices),
            },
        })
        nodes.append({"name": part["name"], "mesh": mesh_index})

    while len(binary) % 4:
        binary.append(0)

    gltf: dict[str, Any] = {
        "asset": {"version": "2.0", "generator": "Gridiron Legends Fab Geometry Converter"},
        "scene": 0,
        "scenes": [{"name": Path(source_name).stem, "nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(binary)}],
        "extras": {
            "sourceFile": source_name,
            "sourceDeclaredSize": payload["size"],
            "sourceDeclaredTriangleCount": int(payload.get("tri", sum(len(p["indices"]) // 3 for p in parts))),
            "sourceVertexAttributes": ["position"],
            "sourceDoesNotContainUVsOrTextures": True,
            "sourceMaterialIdentifiersPreserved": True,
        },
    }
    json_chunk = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    while len(json_chunk) % 4:
        json_chunk += b" "
    total_length = 12 + 8 + len(json_chunk) + 8 + len(binary)
    glb = (
        struct.pack("<4sII", b"glTF", 2, total_length)
        + struct.pack("<II", len(json_chunk), GLB_JSON_CHUNK)
        + json_chunk
        + struct.pack("<II", len(binary), GLB_BIN_CHUNK)
        + bytes(binary)
    )
    return glb, {
        "parts": len(parts),
        "vertices": sum(len(part["positions"]) // 3 for part in parts),
        "triangles": sum(len(part["indices"]) // 3 for part in parts),
        "materials": len(materials),
        "bytes": len(glb),
    }


def convert_file(source_path: Path, output_path: Path) -> dict[str, int]:
    payload = parse_fab_source(source_path)
    glb, stats = build_glb(payload, source_path.name)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(glb)
    return stats


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, action="append", required=True,
                        help="Fab source JS file; pass once per asset.")
    parser.add_argument("--output-dir", type=Path, required=True,
                        help="Directory for converted GLB assets.")
    args = parser.parse_args()
    failed = False
    for source in args.source:
        output = args.output_dir / f"{source.stem}.glb"
        try:
            stats = convert_file(source, output)
        except (OSError, ValueError, json.JSONDecodeError, struct.error) as error:
            print(f"ERROR: {source}: {error}")
            failed = True
            continue
        print(
            f"{source.name} -> {output}: {stats['parts']} parts, "
            f"{stats['vertices']} vertices, {stats['triangles']} triangles, "
            f"{stats['materials']} materials, {stats['bytes']:,} bytes"
        )
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
