# Gridiron Legends — Godot port

This is a separate native Godot project. Existing web builds and the testgpt
link remain unchanged.

## Engine
- Godot 4.8 stable.
- GDScript; no .NET dependency.
- Forward+ desktop renderer and a Mobile renderer profile for later validation.

## Open
Open godot/project.godot from the Godot Project Manager. The first scene is a
working migration-control menu; feature entries describe scope and are not
claims that the game systems have already been ported.

## Recover the original 3D assets
The shared model pack is in ../ios-app/www/models. The testgpt-specific studio
assets are preserved under source_assets/testgpt_models. Run:

    python3 tools/extract_web_models.py --source ../ios-app/www/models --source source_assets/testgpt_models --output assets/converted

Then open the project in Godot 4.8 to import the resulting GLBs. Some custom
Fab procedural geometry still needs a dedicated converter.

## Tests
    python3 -m unittest discover -s tools/tests -v

The Godot runtime has not yet been run in this environment because a Godot
executable is not installed. Editor/runtime validation is the next gate.

See docs/FEATURE_PARITY.md, docs/ARCHITECTURE.md, and docs/ASSET_PIPELINE.md.
