#!/usr/bin/env python3
"""Extract original GLB and texture payloads from the legacy JS model packs.

The web game stores glTF data as base64 data URIs or base64 strings appended
to window.GLM keys. This writes ordinary .glb and texture files for Godot's
native importer without simplifying meshes or downsampling textures.
"""
from __future__ import annotations

import argparse
import base64
import binascii
import hashlib
import json
import re
import struct
from pathlib import Path
from typing import Any

FBX_MAGIC = b"Kaydara FBX Binary  \\x00\\x1a\\x00"

DATA_URI_RE = re.compile(r'data:(?P<mime>[^;,]+);base64,(?P<data>[A-Za-z0-9+/=\r\n]+)')
FIELD_RE = re.compile(r'"(?P<field>glb|dif|mask|image|texture)"\s*:\s*"')
CHUNK_RE = re.compile(
    r'\["(?P<key>[A-Za-z0-9_-]+)"\]\s*=\s*'
    r'\(\(window\.GLM\|\|\{\}\)\["(?P=key)"\]\|\|""\)\s*'
    r'\+\s*"(?P<data>[A-Za-z0-9+/=]+)"'
)

DIRECT_B64_RE = re.compile(
    r'\[\s*["\'](?P<key>[A-Za-z0-9_-]+)["\']\s*\]\s*=\s*'
    r'["\'](?P<data>[A-Za-z0-9+/=\r\n]{16,})["\']'
)

MIME_EXTENSIONS = {
    "model/gltf-binary": ".glb",
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/webp": ".webp",
}


def decode_base64(value: str) -> bytes:
    compact = re.sub(r"\s+", "", value)
    compact += "=" * ((4 - len(compact) % 4) % 4)
    return base64.b64decode(compact, validate=True)


def is_glb(data: bytes) -> bool:
    if len(data) < 12:
        return False
    magic, version, declared_length = struct.unpack_from("<4sII", data, 0)
    return magic == b"glTF" and version == 2 and declared_length == len(data)


def is_fbx(data: bytes) -> bool:
    # Binary FBX signature plus version field; ASCII FBX is not used in these packs.
    return len(data) >= 27 and data.startswith(FBX_MAGIC)


def safe_stem(value: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_.-]+", "_", value).strip("._")
    return cleaned or "asset"


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def extract(source_dirs: list[Path], output_dir: Path) -> dict[str, Any]:
    output_dir.mkdir(parents=True, exist_ok=True)
    assets: list[dict[str, Any]] = []
    warnings: list[str] = []
    chunks: dict[str, list[tuple[str, str]]] = {}
    direct_assets: dict[str, tuple[Path, bytes, str, str]] = {}
    source_files: list[Path] = []
    for source_dir in source_dirs:
        if not source_dir.exists():
            warnings.append(f"Source directory not found: {source_dir}")
            continue
        source_files.extend(source_dir.rglob("*.js"))

    for source in sorted(set(source_files)):
        try:
            text = source.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            warnings.append(f"Skipped non-UTF-8 source: {source}")
            continue
        for match in CHUNK_RE.finditer(text):
            chunks.setdefault(match.group("key"), []).append(
                (source.name, match.group("data"))
            )

        # Some source packs store one complete GLB as a raw base64 string.
        # This is how the original animation library (GLM["anims"]) is packed.
        for match in DIRECT_B64_RE.finditer(text):
            try:
                payload = decode_base64(match.group("data"))
            except (ValueError, binascii.Error):
                continue
            if is_glb(payload):
                extension, mime = ".glb", "model/gltf-binary"
            elif is_fbx(payload):
                extension, mime = ".fbx", "model/vnd.autodesk.fbx"
            else:
                continue
            key = match.group("key")
            previous = direct_assets.get(key)
            if previous is not None and previous[1] != payload:
                warnings.append(
                    f"Conflicting direct binary assignments for key {key}: "
                    f"{previous[0].name} and {source.name}"
                )
                continue
            direct_assets[key] = (source, payload, extension, mime)

        uri_index = 0
        for match in DATA_URI_RE.finditer(text):
            mime = match.group("mime")
            extension = MIME_EXTENSIONS.get(mime)
            if extension is None:
                continue
            try:
                payload = decode_base64(match.group("data"))
            except (ValueError, binascii.Error) as error:
                warnings.append(f"Invalid data URI in {source}: {error}")
                continue
            if mime == "model/gltf-binary" and not is_glb(payload):
                warnings.append(f"Invalid GLB payload in {source}")
                continue
            field_match = FIELD_RE.search(text[max(0, match.start() - 40):match.start()])
            field = field_match.group("field") if field_match else str(uri_index)
            target = output_dir / f"{safe_stem(source.stem)}_{field}{extension}"
            target.write_bytes(payload)
            assets.append({
                "source": str(source),
                "output": str(target),
                "mime": mime,
                "bytes": len(payload),
                "sha256": sha256(payload)
            })
            uri_index += 1

    for key, (source, payload, extension, mime) in direct_assets.items():
        target = output_dir / f"{safe_stem(key)}{extension}"
        target.write_bytes(payload)
        assets.append({
            "source": str(source),
            "output": str(target),
            "mime": mime,
            "bytes": len(payload),
            "sha256": sha256(payload)
        })

    for key, pieces in chunks.items():
        pieces.sort(key=lambda item: item[0])
        encoded = "".join(piece for _, piece in pieces)
        try:
            payload = decode_base64(encoded)
        except (ValueError, binascii.Error) as error:
            warnings.append(f"Could not decode GLM key {key}: {error}")
            continue
        if not is_glb(payload):
            warnings.append(f"GLM key {key} is not a complete GLB; kept in source assets.")
            continue
        target = output_dir / f"{safe_stem(key)}.glb"
        target.write_bytes(payload)
        assets.append({
            "source": [name for name, _ in pieces],
            "output": str(target),
            "mime": "model/gltf-binary",
            "bytes": len(payload),
            "sha256": sha256(payload)
        })

    manifest = {
        "format": 1,
        "description": "Original GLB, FBX, and texture payloads; mesh and texture bytes are not simplified.",
        "assets": assets,
        "warnings": warnings
    }
    (output_dir / "asset_import_manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n",
        encoding="utf-8"
    )
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source",
        type=Path,
        action="append",
        required=True,
        help="Source folder; pass more than once to combine sources."
    )
    parser.add_argument(
        "--output",
        type=Path,
        required=True,
        help="Directory for extracted GLB and textures."
    )
    args = parser.parse_args()
    manifest = extract(args.source, args.output)
    print(f"Extracted {len(manifest['assets'])} assets to {args.output}")
    for warning in manifest["warnings"]:
        print(f"WARNING: {warning}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
