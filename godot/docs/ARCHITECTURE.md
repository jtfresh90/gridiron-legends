# Godot port architecture

## Guiding rule

Keep football rules and simulation independent from the 3D presentation. The
browser implementation is the behavior oracle; Godot scenes and resources are
the native presentation and interaction layer.

## Runtime layers

- **Core data:** typed Resources or serializable Dictionaries for teams, players,
  rosters, uniforms, leagues, schedules, rules, injuries, and career state.
- **Simulation:** deterministic services for league generation, schedules,
  game simulation, progression, recruiting, free agency, and standings. Use a
  seeded random generator for reproducible tests.
- **Match runtime:** fixed-step simulation distinct from render FPS. Own ball
  state, player intent, routes, blocking, contact, clock, penalties, and outcomes.
- **Presentation:** scenes for menus, matchup, field, player, stadium, sideline,
  studio, replay, and post-game. Presentation reads simulation state and sends
  input commands; it must not change season/stat rules.
- **Persistence:** versioned save envelope and migration. User data lives under
  user://; project content remains read-only.
- **Audio:** event-driven buses for commentary, stadium ambience, crowd reactions,
  music, and gameplay effects.

## Scene plan

- scenes/main.tscn: application root.
- scenes/ui/: league setup, team select, roster, uniform editor, stadium editor,
  franchise, dynasty, recruiting, settings, broadcast overlays.
- scenes/gameplay/: match root, field, ball, play clock, players, cameras.
- scenes/players/: rigged player, equipment attachment points, animation tree,
  and appearance/material resources.
- scenes/stadium/: procedural stadium, field, stands, suites, tunnels, lights,
  weather, crowd, sideline.
- scenes/presentation/: studio, commentator rigs, scorebug, replay, graphics.

## Asset conversion

The web model files contain base64 GLB payloads, base64 chunks concatenated
under window.GLM keys, textures, and custom procedural geometry payloads.
tools/extract_web_models.py extracts complete GLBs and embedded textures
without reducing mesh or texture quality.

Use Godot's glTF importer for rigged player, Renderpeople, and animation scenes.
Validate skeleton names, skin weights, bind pose, animation tracks, materials,
coordinate axes, scale, and root motion before gameplay integration. Custom
fab_*.js geometry needs its own converter; do not discard it because it is not
GLB.

## Fidelity and performance

- Never reduce active player count, walkout lineup, or player model fidelity.
- Keep full-resolution player meshes for gameplay, close-ups, studio anchors,
  referees, and other hero characters.
- Use frustum/occlusion visibility, staged loading, GPU instancing for scenery,
  distance-based animation scheduling, and LOD only for distant background props.
- Keep the full visual crowd population; optimize its representation at distance.
- Forward+ is the desktop baseline. Profile the Mobile renderer separately.

## Test strategy

- Unit tests for deterministic league/game logic and save migrations.
- Import tests for required GLB and texture payloads.
- Skeleton/animation coverage tests for the player rig.
- Scene smoke tests for player, studio, sideline, stadium, and crowd.
- Full-play tests for run, pass, catch, tackle, kick, penalties, and scoring.
- Season tests for recruiting, free agency, progression, playoffs, and saves.
- Visual baselines for model quality, uniforms, helmets, stadium, studio, and crowd.
