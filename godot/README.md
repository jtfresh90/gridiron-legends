# Gridiron Legends — Godot port

This is a separate native Godot project. Existing web builds and the testgpt
link remain unchanged.

## Engine
- Godot 4.8 stable.
- GDScript; no .NET dependency.
- Forward+ desktop renderer and a Mobile renderer profile for later validation.

## Open
Open godot/project.godot from the Godot Project Manager. The first scene is the
migration-control menu. The complete feature scope is in docs/FEATURE_PARITY.md;
unported game systems are not falsely marked complete.

## Browser preview
The current Godot Web test build is published at:
https://jtfresh90.github.io/gridiron-legends/gptgodot/

The preview is built from the gptgodot branch and checked in Chromium. It is a
playable development slice, not a claim that full game parity is complete.
The current build includes a 22-slot per-player helmet editor and the original SpeedFlex/F7 comparison.
Chinstrap tint is enabled only for the F7, whose original FBX exposes a separate chinstrap mesh; its color is covered by save/load regression tests.
The browser test captures both SpeedFlex and F7 states in the equipment editor.
The separate TestGPT browser build remains unchanged.

## Imported original assets
The Godot CI workflow extracts and audits the original player, commentators,
and Fab studio geometry. The player model retains its original GLB data and is
audited at 41 bones, 6 mesh nodes, and 11 material-backed surfaces. The Claudia,
Eric, and Carla commentator rigs each import with 88 bones.

The two custom Fab studio assets are converted from their original indexed
geometry payloads: 8 parts/1,110 triangles for fab_scifi and 9 parts/3,146
triangles for fab_stage. Every source position and index is retained. See
docs/IMPORT_AUDIT.md for exactly what is and is not present in those source
payloads.

## Recover/refresh the source assets
The shared model pack is in ../ios-app/www/models. Testgpt-specific studio
assets are preserved under source_assets/testgpt_models. Run:

    python3 tools/extract_web_models.py --source ../ios-app/www/models --source source_assets/testgpt_models --output assets/converted
    python3 tools/convert_fab_geometry.py --source source_assets/testgpt_models/fab_scifi.js --source source_assets/testgpt_models/fab_stage.js --output-dir assets/converted

Then open the project in Godot 4.8 to import newly generated GLBs.

## Tests
    python3 -m unittest discover -s tools/tests -v

The automated Godot workflow imports the main project and runs dedicated
headless audits for the player, commentator, and studio geometry scenes.
Football gameplay, animation retargeting, career modes, crowd/stadium
reconstruction, exact studio materials/placement, and complete broadcast
reconstruction remain migration work.

See docs/FEATURE_PARITY.md, docs/ARCHITECTURE.md, docs/ASSET_PIPELINE.md, and
docs/IMPORT_AUDIT.md.
