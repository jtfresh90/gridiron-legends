# Gridiron Legends — Godot feature-parity checklist

Source of truth: the testgpt build published on gh-pages and its model assets.
Legend: [x] implemented in this foundation; [ ] not yet ported.
A feature is not checked just because it exists in the browser source.

## Non-negotiable parity

- [ ] Keep every on-field player slot and the full walkout lineup. Never reduce player count for performance.
- [ ] Preserve full player-model quality, skeletons, skin weights, textures, materials, and animation fidelity. Do not decimate player meshes.
- [ ] Preserve the full sideline, referee, coach, commentator, pep-band, cheer, press, and crowd cast.
- [ ] Preserve the commentator models and the complete studio set.
- [ ] Preserve all team/player customization, uniforms, helmet options, decals, and accessories.
- [ ] Preserve every league, gameplay, career, and presentation system.
- [ ] Optimize by streaming, visibility, instancing, background LOD, batching, and scheduling—not by degrading hero players.

## Godot foundation

- [x] Separate godot-port branch; web builds remain unchanged.
- [x] Godot 4.8 project configuration and main scene.
- [x] Feature registry and migration-control menu.
- [x] Versioned local save-file foundation.
- [x] Source model archive and asset manifest.
- [x] First GLB/texture extraction tool and unit tests.
- [ ] Open and run the project in Godot editor.
- [ ] Validate the imported player GLB, skeleton, skins, and animation library.
- [ ] Validate stadium, studio, sideline, and crowd asset imports.

## Modes, leagues, and management

- [ ] Quick Play setup, team select, matchup, rules, and pregame flow.
- [ ] Professional and college league generation, team identity, and rivalries.
- [ ] CFL and other supported rules and field dimensions.
- [ ] Custom leagues, conferences, schedules, standings, rankings, and strength of schedule.
- [ ] Playoffs, conference championships, bowls, brackets, and championship games.
- [ ] Front Office / franchise and College Program / dynasty.
- [ ] Four-stage recruiting: scouting, pitch, visits, signing.
- [ ] Pro scouting and combine.
- [ ] Coaching carousel, job offers, and staff systems.
- [ ] Undrafted free agents and free-agency bidding.
- [ ] Position battles, depth charts, progression, injuries, and recovery.
- [ ] Awards, leaders, polls, season reviews, newspaper, and career history.

## On-field football simulation

- [ ] Fixed-step match simulation separate from rendering.
- [ ] Clock, quarters, downs, distance, field position, score, and substitutions.
- [ ] Offensive/defensive playbooks and play-call interface.
- [ ] Snap/hike, quarterback drop, passing, throw timing, ball flight, and interceptions.
- [ ] Routes, separation, catches, drops, and receiver animations.
- [ ] Handoffs, tosses, designed runs, option reads, and RPO keep/throw.
- [ ] Blocking assignments, pass rush, pursuit, coverage, and AI.
- [ ] Tackles, wrap tackles, dives, fumbles, injuries, and recovery.
- [ ] Kickoffs, punts, field goals, extra points, and PAT defense.
- [ ] Penalties, first-down logic, touchdowns, safeties, and scoring.
- [ ] Replays and post-play stats/results.

## Player models, animation, and customization

- [ ] Import full-quality football player model, without reducing mesh or texture quality.
- [ ] Validate bones, skin weights, bind pose, scale, and root motion.
- [ ] Import and retarget the original animation library.
- [ ] Idle, walk, jog, sprint, backpedal, strafe, tackle, fall, get-up, hike, kick, throw, catch, celebration.
- [ ] Full roster, bench substitutions, and complete walkout lineup.
- [ ] Supported player appearance options and equipment.
- [ ] Jersey, pants, sleeve, sock, glove, shoe, and uniform customization.
- [ ] Helmet shells, facemasks, visors, decals, logos, stripes, finishes, and colours.
- [ ] Texture-mask material system and team colour maps.
- [ ] Referee, coach, chain crew, and sideline character rigs/clips.

## Stadium, environment, crowd, and sideline

- [ ] Procedural seeded stadium generation and stadium editor.
- [ ] Indoor/outdoor environments, roof states/styles, and lighting.
- [ ] Field dimensions, markings, logos, surfaces, and team-specific presentation.
- [ ] Bleachers, seats, suites, press areas, tunnels, and stadium structures.
- [ ] Day/night, dusk, weather, rain, snow, and environmental effects.
- [ ] Sideline equipment, benches, medical tent, cameras, chain gang, photographers.
- [ ] Security, coaches, referees, sideline reporter, band, cheer, and guests.
- [ ] Crowd population, instance/impostor system, and distance-aware updates.
- [ ] Crowd ambience, cheers, rhythm, and event-driven audio.
- [ ] Full player walkout and pregame warmups—no reduced player count.

## Broadcast, studio, and presentation

- [ ] Preserve commentator character models and complete studio set.
- [ ] Studio cameras, anchor animations, and synchronized speech.
- [ ] Play-by-play, analyst, sideline reporter, and weekly-show presentation.
- [ ] Voice playback, TTS fallback, commentary triggers, and audio mix.
- [ ] Pregame, halftime, final, and championship flows.
- [ ] Scorebug, down/distance, lower thirds, weather, matchup graphics.
- [ ] Game cameras, sideline/zoom/wide/stadium angles, and replays.
- [ ] Celebrations, 3D championship presentation, music, effects, crowd ambience.

## Platform, persistence, and quality

- [ ] Settings, controls, camera, audio, graphics, and accessibility.
- [ ] Save/load leagues, rosters, customization, careers, and settings.
- [ ] Compatible web-save import where practical.
- [ ] Desktop and mobile build/input validation.
- [ ] Asset-import and missing-asset regression tests.
- [ ] Full player-count and animation-coverage tests.
- [ ] Headless gameplay and season simulation tests.
- [ ] Browser-vs-Godot rules/result parity tests.
- [ ] Visual baselines for players, helmets, uniforms, studio, sideline, stadium, crowd.
- [ ] Performance profiling on real hardware before any quality-tier changes.

## Port order

1. Asset extraction, skeleton/animation inspection, and material validation.
2. Core data model, leagues, rules, schedules, saves, and deterministic simulation.
3. Full-quality player rig and customization.
4. Stadium renderer, crowd, sideline, and studio.
5. Playable match loop and AI.
6. Broadcast presentation and audio.
7. Franchise, dynasty, and remaining management screens.
8. Full parity QA, exports, and profiling.
