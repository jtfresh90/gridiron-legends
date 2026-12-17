# Football-models pack -> game rig (Dec 17)

Source: jtfresh13's `football-models.zip` (Blender, static meshes). `conv.py` loads the game's
`player.glb` (Mixamo skeleton, 41 joints), aligns the pack (same A-pose, scale 0.006351, feet-centre
offset), transfers skin weights from the nearest game-body vertices (normal-aware, 4 neighbours),
and exports one GLB with every piece skinned to the game skeleton.

Output `www/models/fb/players_v2_rigged.glb` holds: m_body, m_head, m_legs, m_shoes (mannequin),
jersey_default/long/tight/fan, shirt_pads, pants_default/above_knee/on_knee, socks_low/default/high,
undersocks_default/above_knee. Helmets (static, attach to head bone) and the brand template textures
are NOT in the build yet.

Usage: `python3 conv.py items2.json out.glb "[0,-213.8,377]"` (needs player.glb, the pack, three r128 + loaders in /tmp/fv).
`pose.py` renders a bone-rotation test of the result.
