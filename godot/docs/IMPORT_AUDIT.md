# Godot 4.8 import audit

**Engine:** Godot 4.8 stable.
**Automation:** [Godot asset extraction and import validation](https://github.com/jtfresh90/gridiron-legends/actions).

## Original source extraction

- 54 original GLB/texture assets are extracted by the base64 asset tool.
- The extractor validates GLB magic, version, and declared byte length.
- Source JavaScript model packs are retained unchanged.
- Extracted player/commentator files are original payloads: no mesh decimation or texture downsampling.

## Original football player

File: assets/characters/player.glb (7,749,860 bytes).

The Godot preview audit found:
- 1 Skeleton3D
- 41 bones
- 6 MeshInstance3D nodes
- 11 mesh surfaces
- 11 surfaces with active materials

## Original commentator models

- assets/commentators/rp_claudia.glb — 1 Skeleton3D, 88 bones, 1 mesh node, 1 surface with material.
- assets/commentators/rp_eric.glb — 1 Skeleton3D, 88 bones, 1 mesh node, 1 surface with material.
- assets/commentators/rp_carla.glb — 1 Skeleton3D, 88 bones, 1 mesh node, 1 surface with material.

## Original Fab studio geometry

The custom geometry converter reads the preserved JavaScript payloads and
writes standard GLB assets without reducing source vertex or index counts.

| Asset | Source mesh parts | Source triangles |
|---|---:|---:|
| fab_scifi | 8 | 1,110 |
| fab_stage | 9 | 3,146 |
| **Total** | **17** | **4,256** |

The dedicated Godot preview audit checks mesh-node count, total triangle count,
and material assignment for every imported surface.

Important source limitation: these custom payloads contain XYZ positions,
triangle indices, a source material identifier, and a hex base colour. They do
not contain UVs, image textures, or PBR scalar values. Geometry and supplied
colour/material identifiers are carried forward; the generated GLB uses a
neutral PBR baseline rather than pretending those absent parameters were
recovered.

## Automated checks

- Extractor unit tests: direct GLB URI, chunked player payload reassembly, and GLB-header validation.
- Fab converter unit tests: assignment parsing, vertex/index fidelity, generated normals, and invalid-index/triangle-count rejection.
- Godot editor/headless asset import.
- Main-menu startup smoke test.
- Player preview scene and skeleton/material audit.
- Three-commentator preview scene and skeleton/material audits.
- Fab studio-geometry preview scene and 17-part/4,256-triangle import audit.

## Not yet validated

- Skin-weight deformation under animation, bind pose, root motion, and all clip retargeting.
- Exact material/PBR appearance and placement of the complete source studio.
- Visual parity of the complete studio, field, stadium, sideline, and crowd.
- Full on-field game simulation, AI, league/career systems, and save migration.

Passing these import checks is not the same as completing the game port.
