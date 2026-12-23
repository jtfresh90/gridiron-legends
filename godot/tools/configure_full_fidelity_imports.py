#!/usr/bin/env python3
"""Configure Godot scene imports to preserve original mesh and animation data."""
from __future__ import annotations

import argparse
from pathlib import Path
from typing import Iterable

REQUIRED_SETTINGS = {
    "meshes/generate_lods": "false",
    "meshes/force_disable_compression": "true",
    "animation/trimming": "false",
    "animation/remove_immutable_tracks": "false",
}


def _set_setting(lines: list[str], key: str, value: str, path: Path) -> list[str]:
    prefix = key + "="
    matching = [index for index, line in enumerate(lines) if line.startswith(prefix)]
    if len(matching) != 1:
        raise ValueError(
            f"{path}: expected exactly one {key!r} import setting, found {len(matching)}"
        )
    lines[matching[0]] = f"{key}={value}"
    return lines


def configure_import(import_path: Path) -> dict[str, str]:
    if not import_path.is_file():
        raise FileNotFoundError(f"Missing Godot import sidecar: {import_path}")
    lines = import_path.read_text(encoding="utf-8").splitlines()
    for key, value in REQUIRED_SETTINGS.items():
        lines = _set_setting(lines, key, value, import_path)
    import_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return dict(REQUIRED_SETTINGS)


def configure_assets(project_dir: Path, asset_paths: Iterable[str]) -> int:
    root = project_dir.resolve()
    configured = 0
    for relative in asset_paths:
        asset_path = root / relative
        if not asset_path.is_file():
            raise FileNotFoundError(f"Missing original source asset: {asset_path}")
        configure_import(Path(str(asset_path) + ".import"))
        configured += 1
    return configured


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--asset", action="append", required=True,
                        help="Project-relative .glb or .fbx asset; repeat for each original model.")
    args = parser.parse_args()
    try:
        count = configure_assets(args.project, args.asset)
    except (OSError, ValueError) as error:
        print(f"ERROR: {error}")
        return 1
    print(
        f"FULL-FIDELITY IMPORT SETTINGS: configured {count} original GLB/FBX assets; "
        "generated LODs disabled, mesh compression disabled, animation trimming disabled, "
        "immutable animation track removal disabled"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
