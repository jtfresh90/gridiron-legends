#!/usr/bin/env python3
"""Decompress original compact STAFFANIM quaternion and root-motion tracks."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import math
import re
import struct
from pathlib import Path
from typing import Any


ASSIGNMENT_RE = re.compile(r"(?:window\.)?STAFFANIM\s*=\s*")


def parse_staffanim(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8")
    match = ASSIGNMENT_RE.search(text)
    if match is None:
        raise ValueError(f"{path}: missing STAFFANIM assignment")
    payload, _end = json.JSONDecoder().raw_decode(text[match.end():].lstrip())
    if not isinstance(payload, dict):
        raise ValueError(f"{path}: STAFFANIM payload is not an object")
    return payload


def _decode_clip(compact: dict[str, Any], label: str) -> dict[str, Any]:
    try:
        frame_count = int(compact["n"])
        fps = float(compact["fps"])
        duration = float(compact["dur"])
        bones = compact["b"]
        quaternion_bytes = base64.b64decode(compact["q"], validate=True)
        position_bytes = base64.b64decode(compact["p"], validate=True)
    except (KeyError, TypeError, ValueError) as error:
        raise ValueError(f"{label}: malformed compact clip: {error}") from error

    if frame_count <= 0 or fps <= 0 or duration <= 0:
        raise ValueError(f"{label}: frame count, fps, and duration must be positive")
    if not isinstance(bones, list) or not bones or any(not isinstance(name, str) or not name for name in bones):
        raise ValueError(f"{label}: invalid bone list")
    expected_quaternion_bytes = len(bones) * frame_count * 4 * 2
    expected_position_bytes = frame_count * 3 * 4
    if len(quaternion_bytes) != expected_quaternion_bytes:
        raise ValueError(
            f"{label}: expected {expected_quaternion_bytes} quaternion bytes, "
            f"found {len(quaternion_bytes)}"
        )
    if len(position_bytes) != expected_position_bytes:
        raise ValueError(
            f"{label}: expected {expected_position_bytes} root-position bytes, "
            f"found {len(position_bytes)}"
        )

    quaternion_count = len(quaternion_bytes) // 2
    quantized = struct.unpack(f"<{quaternion_count}h", quaternion_bytes)
    positions = struct.unpack(f"<{frame_count * 3}f", position_bytes)
    if any(not math.isfinite(value) for value in positions):
        raise ValueError(f"{label}: root position contains non-finite values")

    times = [min(duration, frame / fps) for frame in range(frame_count)]
    tracks: list[dict[str, Any]] = []
    values_per_bone = frame_count * 4
    for bone_index, bone_name in enumerate(bones):
        start = bone_index * values_per_bone
        end = start + values_per_bone
        values = [value / 32767.0 for value in quantized[start:end]]
        tracks.append({
            "name": f"{bone_name}.quaternion",
            "type": "quaternion",
            "times": times,
            "values": values,
        })
    tracks.append({
        "name": f"{bones[0]}.position",
        "type": "vector",
        "times": times,
        "values": list(positions),
    })
    return {"name": label.rsplit(".", 1)[-1], "duration": duration, "tracks": tracks}


def decompress_staff_animations(source_path: Path, output_dir: Path) -> dict[str, Any]:
    source = parse_staffanim(source_path)
    mx = source.get("mx")
    rp = source.get("rp")
    if not isinstance(mx, dict) or len(mx) != 14:
        raise ValueError(f"Expected 14 STAFFANIM.mx clips, found {len(mx) if isinstance(mx, dict) else 'invalid'}")
    if not isinstance(rp, dict) or set(rp) != {"sophia", "nathan", "manuel"}:
        raise ValueError("STAFFANIM.rp must contain sophia, nathan, and manuel")

    player_clips: dict[str, Any] = {}
    for name, compact in mx.items():
        player_clips[name] = _decode_clip(compact, f"mx.{name}")

    sideline_clips: dict[str, dict[str, Any]] = {}
    actor_counts: dict[str, int] = {}
    for actor_name, clips in rp.items():
        if not isinstance(clips, dict) or len(clips) != 21:
            count = len(clips) if isinstance(clips, dict) else "invalid"
            raise ValueError(f"STAFFANIM.rp.{actor_name}: expected 21 clips, found {count}")
        sideline_clips[actor_name] = {}
        for name, compact in clips.items():
            sideline_clips[actor_name][name] = _decode_clip(compact, f"rp.{actor_name}.{name}")
        actor_counts[actor_name] = len(clips)

    output_dir.mkdir(parents=True, exist_ok=True)
    outputs = {
        "staffanim_player.json": player_clips,
        "staffanim_sideliners.json": sideline_clips,
    }
    files: dict[str, dict[str, Any]] = {}
    for filename, payload in outputs.items():
        target = output_dir / filename
        encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        target.write_bytes(encoded)
        files[filename] = {
            "bytes": len(encoded),
            "sha256": hashlib.sha256(encoded).hexdigest(),
        }

    return {
        "source_sha256": hashlib.sha256(source_path.read_bytes()).hexdigest(),
        "player_clip_count": len(player_clips),
        "sideline_actor_count": len(sideline_clips),
        "sideline_clip_count": sum(actor_counts.values()),
        "sideline_actors": actor_counts,
        "files": files,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    try:
        manifest = decompress_staff_animations(args.source, args.output_dir)
    except (OSError, ValueError, json.JSONDecodeError, struct.error) as error:
        print(f"ERROR: {error}")
        return 1

    print(
        "STAFFANIM decompressed: "
        f"{manifest['player_clip_count']} player clips, "
        f"{manifest['sideline_actor_count']} sideline actors/"
        f"{manifest['sideline_clip_count']} sideline clips"
    )
    for filename, info in manifest["files"].items():
        print(f"{filename}: {info['bytes']:,} bytes, SHA-256 {info['sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
