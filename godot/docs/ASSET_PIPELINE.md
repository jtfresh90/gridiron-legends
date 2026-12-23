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
It does not simplify geometry, downsample textures, or alter animation data.
It writes a manifest with output hashes and warnings for payloads that are
not complete GLBs.

Open project.godot in Godot 4.8 to import the resulting GLB files. The next
validation stage must inspect the player skeleton, skin weights, materials,
and animation library before retargeting or gameplay integration. The original
source files remain preserved.
