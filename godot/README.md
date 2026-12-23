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

## First validated model milestone
The CI job has successfully:
- Extracted 54 assets from the original model packs with zero extraction warnings.
- Imported the player GLB into Godot 4.8 and audited its 41-bone skeleton,
  6 mesh nodes, 11 surfaces, and 11 surface materials.
- Imported and audited the Claudia, Eric, and Carla commentator GLBs (88 bones
  each), and smoke-tested the project main menu.

The original player and commentator GLBs are committed under
assets/characters/ and assets/commentators/. A complete extracted asset package
is also available from the latest [Godot asset-import workflow run](https://github.com/jtfresh90/gridiron-legends/actions/runs/51377744274).

## Recover/refresh the source assets
The shared model pack is in ../ios-app/www/models. Testgpt-specific studio
assets are preserved under source_assets/testgpt_models. Run:

    python3 tools/extract_web_models.py --source ../ios-app/www/models --source source_assets/testgpt_models --output assets/converted

Then open the project in Godot 4.8 to import any newly extracted GLBs. The
custom Fab sci-fi studio and stage geometry is preserved but still needs a
dedicated converter; it is not being replaced with a placeholder.

## Tests
    python3 -m unittest discover -s tools/tests -v

The latest automated Godot 4.8 asset-import, main-menu, player-rig, and
commentator-rig validation passed. Football gameplay, career modes, crowd/
stadium scene reconstruction, animation retargeting, and complete studio
reconstruction are still migration work.

See docs/FEATURE_PARITY.md, docs/ARCHITECTURE.md, docs/ASSET_PIPELINE.md, and
docs/IMPORT_AUDIT.md.
