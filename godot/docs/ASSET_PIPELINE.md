# Asset recovery and import

The original build stores several kinds of data in JavaScript files:

1. Base64 data:model/gltf-binary payloads.
2. GLB base64 chunks appended to the same window.GLM key across numbered files
   (notably player_p1.js, player_p2.js, and player_p3.js).
3. Embedded PNG/JPEG/WEBP textures and masks.
4. Custom procedural geometry data (including compact Fab prop packs).

Run the extractor from the godot/ folder:

    python3 tools/extract_web_models.py --source ../ios-app/www/models --source source_assets/testgpt_models --output assets/converted
    python3 -m unittest discover -s tools/tests -v

The extractor validates the GLB header and declared byte length before writing.
It does not simplify meshes, downsample textures, or alter animation data.
It writes a manifest with output hashes and warnings for payloads that are
not complete GLBs.

## First import validation

The 2026-12-23 Godot 4.8 stable CI run extracted 54 assets with zero warnings.
Godot imported the original full-quality player model and the three commentator
models. The player audit found one Skeleton3D with 41 bones, six mesh nodes,
11 mesh surfaces, and material assignments on all 11 surfaces. Each commentator
audit found one Skeleton3D with 88 bones, one mesh node, and one material-backed
surface. The main menu also passed a headless startup smoke test.

The complete extracted model/texture archive is available from the
[asset-import workflow run](https://github.com/jtfresh90/gridiron-legends/actions/runs/51377744274).

The Fab sci-fi studio and stage files are custom geometry payloads, not GLBs.
They remain preserved in source_assets/testgpt_models and still need a dedicated
converter. They are not being discarded or substituted with a rough model.

Open project.godot in Godot 4.8 to import the resulting GLB files. Skin-weight
deformation, bind pose, animation retargeting, and visual comparison remain
required before the player rig is ready for gameplay.
