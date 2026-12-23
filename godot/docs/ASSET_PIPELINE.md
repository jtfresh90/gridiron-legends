# Asset recovery and import

The original build stores several kinds of data in JavaScript files:

1. Base64 data:model/gltf-binary payloads.
2. GLB base64 chunks appended to the same window.GLM key across numbered files
   (notably player_p1.js, player_p2.js, and player_p3.js).
3. Embedded PNG/JPEG/WEBP textures and masks.
4. Custom procedural Fab geometry data (including compact Fab prop packs).

Run the tools from the godot/ folder:

    python3 tools/extract_web_models.py --source ../ios-app/www/models --source source_assets/testgpt_models --output assets/converted
    python3 tools/convert_fab_geometry.py --source source_assets/testgpt_models/fab_scifi.js --source source_assets/testgpt_models/fab_stage.js --output-dir assets/converted
    python3 -m unittest discover -s tools/tests -v

The GLB extractor validates the source header and declared byte length. It
does not simplify meshes, downsample textures, or alter animation data.

## Fab geometry conversion

The testgpt Fab studio payloads are JSON mesh packs inside JavaScript
assignments, not GLB files. The converter writes standard GLB 2.0 while
preserving each source part as a separately named mesh. It retains every
position, triangle index, source material identifier, and source hex colour.
Normals are generated from the indexed triangles using area-weighted vertex
accumulation, matching the usual indexed BufferGeometry normal workflow.

The two preserved assets currently contain:

- fab_scifi.js: 8 named parts and 1,110 triangles.
- fab_stage.js: 9 named parts and 3,146 triangles.

These two custom payloads do not contain UV coordinates, texture images, or
PBR material parameters. The converter does not invent texture detail or claim
that the source material appearance has been reproduced exactly. It keeps the
material identifiers and base colour in GLB extras and uses a neutral PBR
baseline until the original material definitions are recovered.

## Import validation

The 2026-12-23 Godot 4.8 stable CI import validated the original full-quality
player model and three commentator models. The player audit found one
Skeleton3D with 41 bones, six mesh nodes, 11 mesh surfaces, and material
assignments on all 11 surfaces. Each commentator audit found one Skeleton3D
with 88 bones, one mesh node, and one material-backed surface.

The custom Fab geometry validation checks the 8/9 source part counts and the
1,110/3,146 source triangle counts before and after Godot import. It also checks
that every imported surface has a material.

The complete extracted model/texture archive is published by the
[Godot asset-import workflow](https://github.com/jtfresh90/gridiron-legends/actions).

The original source JavaScript files remain preserved under
source_assets/testgpt_models and are not overwritten by generated assets.

Player skin-weight deformation, bind pose, animation retargeting, exact studio
material appearance, studio placement, and visual comparison remain required
before the presentation models are considered fully validated.
