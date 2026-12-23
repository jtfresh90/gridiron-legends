#!/usr/bin/env python3
"""Extract the original Three.js AnimationClip JSON packs without data reduction."""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path
from typing import Any


ASSIGNMENT_RE = {
    "PANIM": re.compile(r"(?:window\.)?PANIM\s*=\s*"),
    "MX82": re.compile(r"(?:window\.)?MX82\s*=\s*"),
}


def parse_assignment(path: Path, variable: str) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8")
    pattern = ASSIGNMENT_RE[variable]
    match = pattern.search(text)
    if match is None:
        raise ValueError(f"{path}: missing {variable} assignment")
    payload, _end = json.JSONDecoder().raw_decode(text[match.end():].lstrip())
    if not isinstance(payload, dict):
        raise ValueError(f"{path}: {variable} payload is not an object")
    return payload


def validate_clip(clip: Any, label: str) -> None:
    if not isinstance(clip, dict):
        raise ValueError(f"{label}: clip is not an object")
    duration = clip.get("duration")
    tracks = clip.get("tracks")
    if not isinstance(duration, (int, float)) or duration <= 0:
        raise ValueError(f"{label}: invalid duration")
    if not isinstance(tracks, list) or not tracks:
        raise ValueError(f"{label}: missing animation tracks")
    for index, track in enumerate(tracks):
        if not isinstance(track, dict):
            raise ValueError(f"{label}: track {index} is not an object")
        name = track.get("name")
        track_type = track.get("type")
        times = track.get("times")
        values = track.get("values")
        width = 4 if track_type == "quaternion" else 3 if track_type == "vector" else None
        if not isinstance(name, str) or not name:
            raise ValueError(f"{label}: track {index} has no name")
        if width is None:
            raise ValueError(f"{label}: unsupported track type {track_type!r}")
        if not isinstance(times, list) or not times:
            raise ValueError(f"{label}: track {index} has no key times")
        if not isinstance(values, list) or len(values) != len(times) * width:
            raise ValueError(f"{label}: track {index} has mismatched key values")
        if any(not isinstance(value, (int, float)) for value in times + values):
            raise ValueError(f"{label}: track {index} contains non-numeric key data")


def _write_json(path: Path, payload: Any) -> int:
    encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    path.write_bytes(encoded)
    return len(encoded)


def extract_animation_packs(people_path: Path, mixamo_path: Path, output_dir: Path) -> dict[str, Any]:
    panim = parse_assignment(people_path, "PANIM")
    mixamo82 = parse_assignment(mixamo_path, "MX82")
    player_clips = panim.get("mx")
    sideline_clips = panim.get("rp")
    if not isinstance(player_clips, dict) or not isinstance(sideline_clips, dict):
        raise ValueError("PANIM must contain object fields 'mx' and 'rp'")
    if len(player_clips) != 35:
        raise ValueError(f"Expected 35 player Mixamo clips, found {len(player_clips)}")
    if len(sideline_clips) != 3:
        raise ValueError(f"Expected 3 Renderpeople actor packs, found {len(sideline_clips)}")
    if len(mixamo82) != 8:
        raise ValueError(f"Expected 8 supplemental Mixamo clips, found {len(mixamo82)}")

    for name, clip in player_clips.items():
        validate_clip(clip, f"PANIM.mx.{name}")
    for actor_name, actor_clips in sideline_clips.items():
        if not isinstance(actor_clips, dict) or len(actor_clips) != 23:
            count = len(actor_clips) if isinstance(actor_clips, dict) else "invalid"
            raise ValueError(f"PANIM.rp.{actor_name}: expected 23 actor clips, found {count}")
        for name, clip in actor_clips.items():
            validate_clip(clip, f"PANIM.rp.{actor_name}.{name}")
    for name, clip in mixamo82.items():
        validate_clip(clip, f"MX82.{name}")

    output_dir.mkdir(parents=True, exist_ok=True)
    outputs = {
        "peopleanim2_player.json": player_clips,
        "peopleanim2_sideliners.json": sideline_clips,
        "mixamo82.json": mixamo82,
    }
    files: dict[str, dict[str, Any]] = {}
    for filename, payload in outputs.items():
        target = output_dir / filename
        byte_count = _write_json(target, payload)
        files[filename] = {
            "bytes": byte_count,
            "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
        }

    manifest = {
        "sources": {
            "peopleanim2": {
                "file": people_path.name,
                "sha256": hashlib.sha256(people_path.read_bytes()).hexdigest(),
            },
            "mixamo82": {
                "file": mixamo_path.name,
                "sha256": hashlib.sha256(mixamo_path.read_bytes()).hexdigest(),
            },
        },
        "player_clip_count": len(player_clips),
        "sideline_actor_count": len(sideline_clips),
        "sideline_clip_count": sum(len(clips) for clips in sideline_clips.values()),
        "sideline_actors": {name: len(clips) for name, clips in sideline_clips.items()},
        "supplemental_clip_count": len(mixamo82),
        "files": files,
    }
    manifest_path = output_dir / "animation_pack_manifest.json"
    _write_json(manifest_path, manifest)
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--peopleanim", type=Path, required=True)
    parser.add_argument("--mixamo82", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    try:
        manifest = extract_animation_packs(args.peopleanim, args.mixamo82, args.output_dir)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"ERROR: {error}")
        return 1

    print(
        "Animation JSON packs: "
        f"{manifest['player_clip_count']} player clips, "
        f"{manifest['supplemental_clip_count']} supplemental clips, "
        f"{manifest['sideline_actor_count']} sideline actors/"
        f"{manifest['sideline_clip_count']} actor clips"
    )
    for filename, info in manifest["files"].items():
        print(f"{filename}: {info['bytes']:,} bytes, SHA-256 {info['sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
