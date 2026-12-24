extends Node3D
# Gridiron Legends - Godot prototype. 1 unit = 1 yard. Field runs along +Z, goal lines at z = +/-50.

const HALF_W := 26.66
const TEAMS := {
	"home": {"abbr": "BUF", "shell": Color("#00338d"), "mask": Color("#c60c30"), "num": Color.WHITE, "sock": Color("#00338d"), "sock_band": Color("#c60c30"), "logo": "res://assets/logo_buf.png"},
	"away": {"abbr": "MIA", "shell": Color("#f2f4f5"), "mask": Color("#008e97"), "num": Color("#008e97"), "sock": Color("#008e97"), "sock_band": Color("#fc4c02"), "logo": "res://assets/logo_mia.png"},
}
const HELMETS := ["xenith", "speedflex", "f7"]
const SKINS := [Color("#f1c7a5"), Color("#c68e66"), Color("#8a5a36"), Color("#5f3d27")]

class Player:
	var node: Node3D
	var anim: AnimationPlayer
	var label: String
	var role: String
	var side: String
	var start := Vector3.ZERO
	var route: Array = []
	var leg := 0
	var speed := 7.0
	var down := false
	var held := 0.0
	var mark: Player
	var clip := ""
	func pos() -> Vector3: return node.position
	func play(c: String, rate := 1.0, loop := true) -> void:
		if c == clip and loop: return
		clip = c
		var a := anim.get_animation(c)
		a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
		anim.play(c, 0.15, rate)
	func face(dir: Vector3) -> void:
		if dir.length_squared() > 0.001: node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), 0.25)

var offense: Array[Player] = []
var defense: Array[Player] = []
var carrier: Player
var target: Player
var ball: MeshInstance3D
var cam: Camera3D
var state := "presnap"
var t := 0.0
var los := -25.0
var down := 1
var to_go := 10.0
var score := 0
var ball_from := Vector3.ZERO
var ball_to := Vector3.ZERO
var flight := 0.0
var flight_len := 1.0
var stick := Vector2.ZERO
var stick_id := -1
var stick_origin := Vector2.ZERO

var score_label: Label
var msg: Label
var snap_btn: Button
var hand_btn: Button
var pass_btns: Array[Button] = []
var shot_dir := ""

func _ready() -> void:
	randomize()
	_build_world()
	_build_stadium()
	_build_field()
	_build_crowd()
	_build_teams()
	_build_ui()
	_reset_play()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_dir = a.substr(7)
			_demo()

# ---------------------------------------------------------------- world
func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#7fa9d8")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c9d4e8")
	e.ambient_light_energy = 0.75
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.light_energy = 0.9
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 40
	cam.far = 900
	add_child(cam)
	ball = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.11
	s.height = 0.22
	ball.mesh = s
	ball.scale = Vector3(1, 1, 1.7)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color("#6b3a1f")
	ball.material_override = bm
	add_child(ball)

func _xform_to(n: Node, root: Node) -> Transform3D:
	var x := Transform3D.IDENTITY
	while n != null and n != root and n is Node3D:
		x = n.transform * x
		n = n.get_parent()
	return x

func _build_stadium() -> void:
	# The exported stadium is ~1700 small meshes; merge them by material to keep draw calls low.
	var src: Node3D = load("res://assets/stadium.glb").instantiate()
	var tools := {}
	for m in src.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mat: Material = m.mesh.surface_get_material(i)
			var fmt: int = m.mesh.surface_get_format(i) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_COLOR)
			var key := [mat, fmt]
			if not tools.has(key):
				tools[key] = SurfaceTool.new()
			tools[key].append_from(m.mesh, i, _xform_to(m, src))
	for key in tools:
		var mi := MeshInstance3D.new()
		mi.mesh = tools[key].commit()
		mi.material_override = key[0]
		add_child(mi)
	src.free()

func _slab(x: float, z: float, w: float, l: float, y: float, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(w, l)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	mi.material_override = m
	mi.position = Vector3(x, y, z)
	add_child(mi)

func _paint(text: String, at: Vector3, yaw: float, px: float, c: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 160
	l.outline_size = 0
	l.pixel_size = px
	l.modulate = c
	l.shaded = true
	l.double_sided = false
	l.position = at
	l.rotation = Vector3(-PI / 2, yaw, 0)
	add_child(l)

func _build_field() -> void:
	_slab(0, 0, HALF_W * 2 + 10, 130, 0.045, Color("#2f6b2c"))
	for i in 20:
		_slab(0, -47.5 + i * 5, HALF_W * 2, 5, 0.05, Color("#35792f") if i % 2 == 0 else Color("#3d8736"))
	for end in [-1.0, 1.0]:
		_slab(0, end * 55, HALF_W * 2, 10, 0.05, TEAMS.home.shell)
		_paint("BUFFALO", Vector3(0, 0.07, end * 55), PI if end > 0 else 0.0, 0.04, Color.WHITE)
		_slab(end * HALF_W, 0, 0.25, 120, 0.062, Color.WHITE)
		_slab(0, end * 60, HALF_W * 2, 0.25, 0.062, Color.WHITE)
	for y in range(-50, 51, 5):
		_slab(0, y, HALF_W * 2, 0.2 if y % 50 == 0 else 0.11, 0.06, Color.WHITE)
	for y in range(-49, 50):
		for x in [-HALF_W + 0.6, -3.1, 3.1, HALF_W - 0.6]:
			_slab(x, y, 0.65, 0.07, 0.061, Color.WHITE)
	for y in range(-40, 41, 10):
		for side in [-1.0, 1.0]:
			_paint(str(50 - abs(y)), Vector3(side * 17.0, 0.07, y), -side * PI / 2, 0.012, Color.WHITE)

func _fan_texture() -> ImageTexture:
	var img := Image.create(32, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 32:
			if Vector2(x - 15.5, y - 11).length() < 7.5:
				img.set_pixel(x, y, Color(0, 1, 0, 1))          # head
			elif y > 18 and abs(x - 15.5) < min(13.0, 6.0 + (y - 18) * 1.4):
				img.set_pixel(x, y, Color(1, 0, 0, 1))          # shirt
	return ImageTexture.create_from_image(img)

func _build_crowd() -> void:
	var fans: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/crowd.json"))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.95, 1.4)
	quad.center_offset = Vector3(0, 0.7, 0)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : filter_linear;
varying vec3 shirt;
varying vec3 skin;
void vertex() {
	shirt = COLOR.rgb;
	float h = fract(float(INSTANCE_ID) * 0.6180339);
	skin = mix(vec3(0.75, 0.50, 0.34), vec3(0.16, 0.08, 0.04), h);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) discard;
	ALBEDO = c.r > 0.5 ? shirt * 0.85 : skin;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tex", _fan_texture())
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = fans.size()
	for i in fans.size():
		var f: Array = fans[i]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(f[0], f[1], f[2])))
		var c := Color.from_string(str(f[4]), Color(0.6, 0.6, 0.65))
		mm.set_instance_color(i, c.srgb_to_linear())
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	add_child(inst)

# ---------------------------------------------------------------- players
func _flat(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _helmet(kind: String, team: Dictionary) -> Node3D:
	var src: Node3D = load("res://assets/helmet_%s.glb" % kind).instantiate()
	var meshes := src.find_children("*", "MeshInstance3D", true, false)
	var body: MeshInstance3D = meshes[0]
	for i in body.mesh.get_surface_count():
		var src_mat: StandardMaterial3D = body.mesh.surface_get_material(i)
		var c := src_mat.albedo_color
		var col := c
		if c.r > 0.9 and c.g > 0.9 and c.b > 0.9:
			col = team.shell
		elif c.g > 0.4 and c.b > 0.4 and c.r < 0.1:
			col = team.mask
		if i == 2:   # export slot 2 is the visor; keep these helmets open-faced
			var clear := _flat(Color(1, 1, 1, 0), 0.1)
			clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			body.set_surface_override_material(i, clear)
			continue
		var m := _flat(col, 0.3)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		body.set_surface_override_material(i, m)
	# second mesh is the logo wrap over the shell (surface 0 only)
	var logo_src: MeshInstance3D = meshes[1]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, logo_src.mesh.surface_get_arrays(0))
	var lm := StandardMaterial3D.new()
	lm.albedo_texture = load(team.logo)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	lm.render_priority = 1
	lm.grow = true
	lm.grow_amount = 0.04
	am.surface_set_material(0, lm)
	logo_src.mesh = am
	return src

func _lock_root_motion(ap: AnimationPlayer) -> void:
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		for tr in a.get_track_count():
			if a.track_get_type(tr) != Animation.TYPE_POSITION_3D or a.track_get_key_count(tr) == 0:
				continue
			var first: Vector3 = a.track_get_key_value(tr, 0)
			for k in a.track_get_key_count(tr):
				var v: Vector3 = a.track_get_key_value(tr, k)
				a.track_set_key_value(tr, k, Vector3(first.x, v.y, first.z))

func _make_player(side: String, role: String, num: int, helmet: String) -> Player:
	var p := Player.new()
	p.side = side
	p.role = role
	p.node = Node3D.new()
	var model: Node3D = load("res://assets/player_%s.glb" % side).instantiate()
	model.scale = Vector3.ONE * 1.05
	p.node.add_child(model)
	add_child(p.node)
	p.anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	_lock_root_motion(p.anim)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_children("kit", "MeshInstance3D", true, false)[0]
	body.mesh = _with_rest_height(body.mesh, side)
	body.custom_aabb = AABB(Vector3(-130, -20, -130), Vector3(260, 260, 260))
	var skin: Color = SKINS[randi() % SKINS.size()]
	for i in body.mesh.get_surface_count():
		var m: StandardMaterial3D = body.mesh.surface_get_material(i)
		if m.resource_name.ends_with("401a09"):
			body.set_surface_override_material(i, _leg_paint(side, skin))
		elif m.resource_name.ends_with("000843"):
			body.set_surface_override_material(i, _leg_paint(side, TEAMS[side].sock))
	var team: Dictionary = TEAMS[side]
	var head := _attach(skel, "mixamorigHead")
	var h := _helmet(helmet, team)
	head.add_child(h)
	# slightly wider than modelled for the old head, so the ears sit inside the shell
	var centre := Vector3(0, 179.5, 1.0)
	var grow := Transform3D(Basis.from_scale(Vector3(1.09, 1.04, 1.05)), Vector3.ZERO)
	# the body sits a few cm off the origin the old helmets were built around
	var off := Vector3(_head_centre_x(body.mesh), 0, 0)
	h.transform = _bind(body, skel, "mixamorigHead") * Transform3D(Basis(), centre + off) * grow * Transform3D(Basis(), -centre)
	var chest := _attach(skel, "mixamorigSpine2")
	var bind := _bind(body, skel, "mixamorigSpine2")
	var rest := bind.affine_inverse().origin   # bone position in mesh (cm) space
	for front in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = str(num)
		l.font_size = 96
		l.pixel_size = 0.24
		l.outline_size = 8
		l.modulate = team.num
		l.outline_modulate = team.mask
		l.double_sided = false
		chest.add_child(l)
		# sit the number just outside the jersey surface at that height
		var y := rest.y + 1.0
		var z := rest.z
		for v in body.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]:
			if abs(v.x - rest.x) < 11.0 and abs(v.y - y) < 11.0:
				z = max(z, v.z) if front > 0 else min(z, v.z)
		z += 0.9 * front
		l.transform = bind * Transform3D(Basis(Vector3.UP, 0.0 if front > 0 else PI), Vector3(rest.x, y, z))
	return p

var _rest_meshes := {}
var _paint_cache := {}

# Skinned vertices move before the shader sees them, so keep each vertex's bind-pose height in UV2.
func _with_rest_height(src: Mesh, side: String) -> ArrayMesh:
	if _rest_meshes.has(side): return _rest_meshes[side]
	var am := ArrayMesh.new()
	for i in src.get_surface_count():
		var arr := src.surface_get_arrays(i)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv2 := PackedVector2Array()
		uv2.resize(verts.size())
		for k in verts.size():
			uv2[k] = Vector2(verts[k].y, 0)
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var flags: int = src.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		am.surface_set_material(i, src.surface_get_material(i))
	_rest_meshes[side] = am
	return am

# Same sock layout as the web game's pro sock: white foot, a band, then team colour up to the knee.
func _leg_paint(side: String, base: Color) -> ShaderMaterial:
	var key := side + base.to_html()
	if _paint_cache.has(key): return _paint_cache[key]
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform vec3 base : source_color;
uniform vec3 top : source_color;
uniform vec3 band : source_color;
void fragment() {
	float y = UV2.x;   // bind-pose height in cm
	vec3 c = base;
	if (y > 8.0 && y < 50.0) c = y < 34.3 ? vec3(0.9) : (y < 37.4 ? band : top);
	ALBEDO = c;
	ROUGHNESS = 0.8;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("top", TEAMS[side].sock)
	m.set_shader_parameter("band", TEAMS[side].sock_band)
	_paint_cache[key] = m
	return m

func _head_centre_x(mesh: Mesh) -> float:
	var lo := INF
	var hi := -INF
	for i in mesh.get_surface_count():
		if not mesh.surface_get_material(i).resource_name.begins_with("skin_tex_45"): continue
		for v in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if v.y > 174.0 and v.y < 190.0:
				lo = min(lo, v.x)
				hi = max(hi, v.x)
	return 0.0 if lo > hi else (lo + hi) * 0.5

func _attach(skel: Skeleton3D, bone: String) -> BoneAttachment3D:
	var b := BoneAttachment3D.new()
	b.bone_name = bone
	skel.add_child(b)
	return b

# transform taking mesh-space coordinates into the bone's local space
func _bind(body: MeshInstance3D, skel: Skeleton3D, bone: String) -> Transform3D:
	var idx := skel.find_bone(bone)
	var sk := body.skin
	for i in sk.get_bind_count():
		if sk.get_bind_name(i) == bone or sk.get_bind_bone(i) == idx:
			return sk.get_bind_pose(i)
	return skel.get_bone_global_rest(idx).affine_inverse()

func _build_teams() -> void:
	var off := [["C",55,"f7"],["LG",64,"f7"],["RG",66,"f7"],["LT",72,"f7"],["RT",78,"f7"],["TE",88,"speedflex"],["WR1",14,"speedflex"],["WR2",18,"xenith"],["WR3",11,"speedflex"],["QB",17,"speedflex"],["RB",26,"xenith"]]
	for d in off:
		offense.append(_make_player("home", d[0], d[1], d[2]))
	var dfn := [["DL1",91,"f7"],["DL2",95,"f7"],["DL3",97,"f7"],["DL4",99,"f7"],["LB1",52,"speedflex"],["LB2",54,"f7"],["LB3",58,"speedflex"],["CB1",24,"xenith"],["CB2",29,"xenith"],["S1",31,"xenith"],["S2",36,"speedflex"]]
	for d in dfn:
		defense.append(_make_player("away", d[0], d[1], d[2]))

# ---------------------------------------------------------------- play flow
func _reset_play() -> void:
	state = "presnap"
	t = 0.0
	var z := los
	var offs := [Vector2(0,-0.6),Vector2(-1.6,-0.8),Vector2(1.6,-0.8),Vector2(-3.2,-1),Vector2(3.2,-1),Vector2(4.9,-1),Vector2(-19,-0.7),Vector2(19,-0.7),Vector2(-12,-1.6),Vector2(0,-4.8),Vector2(-2,-6.8)]
	var defs := [Vector2(-3.8,1),Vector2(-1.3,1),Vector2(1.3,1),Vector2(3.8,1),Vector2(-5,5),Vector2(0,5),Vector2(5,5),Vector2(-18.5,4),Vector2(18.5,4),Vector2(-7,12),Vector2(7,12)]
	for i in 11:
		_place(offense[i], Vector3(offs[i].x, 0, z + offs[i].y), 0.0)
		_place(defense[i], Vector3(defs[i].x, 0, z + defs[i].y), PI)
	for p in offense:
		p.speed = {"QB": 6.4, "RB": 8.0, "WR1": 8.3, "WR2": 8.2, "WR3": 8.1, "TE": 6.8}.get(p.role, 5.0)
		p.play("stance" if p.role not in ["QB","WR1","WR2","WR3"] else "idle")
	for p in defense:
		p.speed = 7.3 if p.role.begins_with("CB") or p.role.begins_with("S") else (6.8 if p.role.begins_with("LB") else 5.6)
		p.play("stance" if p.role.begins_with("DL") else "idle")
	_route(6, [Vector2(0,12), Vector2(7,22), Vector2(8,45)])
	_route(7, [Vector2(0,7), Vector2(-6,9), Vector2(-16,10)])
	_route(8, [Vector2(0,5), Vector2(10,14), Vector2(12,40)])
	_route(5, [Vector2(0,6), Vector2(2,8), Vector2(2,30)])
	defense[7].mark = offense[6]
	defense[8].mark = offense[7]
	defense[9].mark = offense[8]
	defense[6].mark = offense[5]
	carrier = offense[9]
	target = null
	snap_btn.visible = true
	hand_btn.visible = false
	for b in pass_btns: b.visible = false
	msg.text = "SNAP, then drag the left side to run. Tap a number to pass." if down == 1 and score == 0 and los == -25.0 else ""
	_hud()

func _place(p: Player, at: Vector3, yaw: float) -> void:
	p.node.position = at
	p.node.rotation = Vector3(0, yaw, 0)
	p.start = at
	p.down = false
	p.leg = 0
	p.route = []
	p.mark = null
	p.held = randf_range(1.6, 4.2)
	p.clip = ""

func _route(i: int, legs: Array) -> void:
	var p := offense[i]
	var sx: float = sign(p.start.x) if p.start.x != 0 else 1.0
	for l in legs:
		p.route.append(Vector3(clamp(p.start.x + l.x * sx, -HALF_W + 1, HALF_W - 1), 0, p.start.z + l.y))

func _snap() -> void:
	if state != "presnap": return
	state = "play"
	t = 0.0
	msg.text = ""
	snap_btn.visible = false
	hand_btn.visible = true
	for b in pass_btns: b.visible = true

func _handoff() -> void:
	if state != "play" or carrier != offense[9] or t > 2.0 or offense[10].pos().distance_to(carrier.pos()) > 4.5: return
	carrier = offense[10]
	hand_btn.visible = false
	for b in pass_btns: b.visible = false

func _throw(i: int) -> void:
	if state != "play" or carrier != offense[9] or carrier.pos().z > los: return
	target = offense[[6, 7, 8, 5][i]]
	ball_from = carrier.pos() + Vector3(0, 1.7, 0)
	var lead := Vector3.ZERO
	if target.leg < target.route.size():
		lead = (target.route[target.leg] - target.pos()).normalized() * target.speed
	var dur: float = max(0.45, ball_from.distance_to(target.pos()) / 24.0)
	ball_to = target.pos() + lead * dur + Vector3(0, 1.3, 0)
	flight = 0.0
	flight_len = dur
	offense[9].play("throw", 3.0, false)
	carrier = null
	state = "air"
	hand_btn.visible = false
	for b in pass_btns: b.visible = false

func _dead(text: String, spot: float, incomplete := false) -> void:
	state = "dead"
	t = 0.0
	msg.text = text
	for b in pass_btns: b.visible = false
	hand_btn.visible = false
	var gained := 0.0 if incomplete else spot - los
	if spot >= 50.0 and not incomplete:
		score += 7
		msg.text = "TOUCHDOWN!"
		_next_series()
		for p in offense: p.play("cheer")
		return
	los = clamp(los + gained, -49.0, 49.0)
	to_go -= gained
	if to_go <= 0.0:
		down = 1
		to_go = min(10.0, 50.0 - los)
		msg.text += "  -  FIRST DOWN"
	else:
		down += 1
		if down > 4:
			msg.text = "TURNOVER ON DOWNS"
			_next_series()

func _next_series() -> void:
	los = -25.0
	down = 1
	to_go = 10.0

# ---------------------------------------------------------------- simulation
func _move(p: Player, to: Vector3, mult := 1.0, delta := 0.016) -> bool:
	var d := to - p.node.position
	d.y = 0
	var dist := d.length()
	if dist < 0.15: return true
	var step: float = min(dist, p.speed * mult * delta)
	p.node.position += d / dist * step
	p.face(d)
	p.play("run" if mult > 0.6 else "jog")
	return false

func _input_dir() -> Vector2:
	var v := stick
	v.x += float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))
	v.y += float(Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W))
	return v.limit_length(1.0)

func _simulate(delta: float) -> void:
	# ball carrier: player controlled
	if carrier:
		var v := _input_dir()
		if v.length() > 0.1:
			# camera looks toward +Z, so screen right is -X
			var dir := Vector3(-v.x, 0, -v.y)
			carrier.node.position += dir * carrier.speed * delta
			carrier.face(dir)
			carrier.play("run")
		elif carrier == offense[9]:
			if t < 0.9: _move(carrier, carrier.start + Vector3(0, 0, -2.5), 0.55, delta)
			else:
				carrier.play("idle")
				carrier.face(Vector3(0, 0, 1))
		else:
			_move(carrier, carrier.pos() + Vector3(0, 0, 3), 1.0, delta)
		carrier.node.position.x = clamp(carrier.node.position.x, -HALF_W - 1, HALF_W + 1)
	if state == "play" and offense[10] != carrier and carrier == offense[9] and t < 2.0:
		_move(offense[10], carrier.pos() + Vector3(-1.2, 0, -0.6), 0.6, delta)
	# receivers
	for i in [5, 6, 7, 8]:
		var p := offense[i]
		if p == carrier or (state == "air" and p == target): continue
		if p.leg < p.route.size():
			if _move(p, p.route[p.leg], 0.92, delta): p.leg += 1
		else:
			p.play("idle")
	# line play: blockers stay between their rusher and the passer
	var protect: Vector3 = carrier.pos() if carrier else offense[9].pos()
	var block := {0: 1, 1: 0, 2: 2, 3: 0, 4: 3}
	for oi in block:
		var o := offense[oi]
		var d := defense[block[oi]]
		var spot: Vector3 = d.pos() + (protect - d.pos()).normalized() * 0.85
		_move(o, spot, 0.8, delta)
		o.face(d.pos() - o.pos())
	# defence
	for i in 11:
		var d := defense[i]
		var goal := protect
		var mult := 1.0
		var blocked := false
		for oi in block:
			if block[oi] == i and offense[oi].pos().distance_to(d.pos()) < 1.2: blocked = true
		if blocked and d.held > t:
			mult = 0.12
		if d.mark and carrier == offense[9] and t < 6.0:
			goal = d.mark.pos() + Vector3(0, 0, 1.6)
			mult *= 0.95
		elif i >= 9 and carrier == offense[9]:
			goal = Vector3(d.start.x, 0, max(d.start.z, offense[6].pos().z + 3.0))
			mult = 0.6
		elif i in [4, 5] and carrier == offense[9] and t < 2.2:
			goal = d.start
		if state == "air" and i >= 4:
			goal = Vector3(ball_to.x, 0, ball_to.z)
		if t > 0.25 and _move(d, goal, mult, delta):
			d.play("idle")
		if carrier and d.pos().distance_to(carrier.pos()) < 0.95 and t > 0.3 and (not blocked or d.held <= t):
			_tackle(d)
			return
	_separate()
	if state == "play" and carrier:
		if carrier.pos().z >= 50.0: _dead("TOUCHDOWN!", 50.0)
		elif abs(carrier.pos().x) > HALF_W: _dead("OUT OF BOUNDS  %+d yds" % roundi(carrier.pos().z - los), carrier.pos().z)

func _tackle(d: Player) -> void:
	var c := carrier
	d.face(c.pos() - d.pos())
	d.play("tackle", 2.2, false)
	c.play("fall", 2.2, false)
	c.down = true
	var gain := c.pos().z - los
	var who := "SACK" if c == offense[9] and gain < 0 else "TACKLED"
	_dead("%s  %+d yds" % [who, roundi(gain)], c.pos().z)

func _separate() -> void:
	var all := offense + defense
	for i in all.size():
		for j in range(i + 1, all.size()):
			var d: Vector3 = all[j].node.position - all[i].node.position
			var l := d.length()
			if l < 0.7 and l > 0.001:
				var push := d / l * (0.7 - l) * 0.5
				all[i].node.position -= push
				all[j].node.position += push

func _fly(delta: float) -> void:
	flight += delta / flight_len
	var k: float = min(flight, 1.0)
	ball.position = ball_from.lerp(ball_to, k) + Vector3(0, sin(k * PI) * flight_len * 2.6, 0)
	ball.look_at(ball_to + Vector3(0.001, 0, 0.001), Vector3.UP)
	_move(target, Vector3(ball_to.x, 0, ball_to.z), 1.0, delta)
	if flight < 1.0: return
	var reach := target.pos().distance_to(Vector3(ball_to.x, 0, ball_to.z))
	var cover := 99.0
	for d in defense:
		cover = min(cover, d.pos().distance_to(target.pos()))
	if reach > 2.0 or abs(target.pos().x) > HALF_W:
		_dead("INCOMPLETE", los, true)
	elif cover < 1.1 and randf() < 0.65:
		_dead("BROKEN UP", los, true)
	else:
		carrier = target
		target = null
		state = "play"
		msg.text = ""
		if carrier.pos().z >= 50.0: _dead("TOUCHDOWN!", 50.0)

func _process(delta: float) -> void:
	delta = min(delta, 0.05)
	t += delta if state != "air" else delta
	if state == "play":
		_simulate(delta)
	elif state == "air":
		_fly(delta)
		if state == "air": _simulate(delta)
	elif state == "dead" and t > 3.0:
		_reset_play()
	_hold_ball()
	_camera(delta)
	_place_pass_buttons()

func _hold_ball() -> void:
	if state == "air": return
	ball.rotation = Vector3.ZERO
	if state == "presnap":
		ball.position = Vector3(0, 0.14, los)
	elif carrier:
		var side := carrier.node.global_transform.basis.x
		ball.position = carrier.pos() + side * -0.33 + Vector3(0, 0.3 if carrier.down else 1.2, 0.0)

func _camera(delta: float) -> void:
	var focus := Vector3(0, 0, los)
	if state == "air": focus = ball.position
	elif carrier and state != "presnap": focus = carrier.pos()
	var want := Vector3(focus.x * 0.55, 8.5, focus.z - 17.0)
	cam.position = cam.position.lerp(want, min(1.0, delta * 4.0)) if cam.position != Vector3.ZERO else want
	cam.look_at(Vector3(focus.x * 0.75, 0.0, focus.z + 7.0))

# ---------------------------------------------------------------- UI
func _button(text: String, size: Vector2, cb: Callable, layer: CanvasLayer) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.size = size
	b.add_theme_font_size_override("font_size", 26)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	layer.add_child(b)
	return b

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	score_label = Label.new()
	score_label.add_theme_font_size_override("font_size", 28)
	score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	score_label.add_theme_constant_override("outline_size", 8)
	score_label.position = Vector2(24, 16)
	layer.add_child(score_label)
	msg = Label.new()
	msg.add_theme_font_size_override("font_size", 40)
	msg.add_theme_color_override("font_outline_color", Color.BLACK)
	msg.add_theme_constant_override("outline_size", 10)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	msg.offset_top = 70
	layer.add_child(msg)
	snap_btn = _button("SNAP", Vector2(190, 90), _snap, layer)
	snap_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 30)
	hand_btn = _button("HANDOFF", Vector2(190, 90), _handoff, layer)
	hand_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 30)
	for i in 4:
		pass_btns.append(_button(str(i + 1), Vector2(64, 56), _throw.bind(i), layer))

func _place_pass_buttons() -> void:
	for i in 4:
		var p := offense[[6, 7, 8, 5][i]]
		var at := p.pos() + Vector3(0, 2.9, 0)
		var size := get_viewport().get_visible_rect().size
		var s := cam.unproject_position(at)
		if cam.is_position_behind(at): s = Vector2(size.x * 0.5, 120)
		pass_btns[i].position = (s - Vector2(32, 56)).clamp(Vector2(8, 70), size - Vector2(72, 64))

func _hud() -> void:
	var ord: String = ["1ST", "2ND", "3RD", "4TH"][clamp(down - 1, 0, 3)]
	var spot := roundi(50 - abs(los))
	var where := "MIDFIELD" if spot == 50 else ("%s %d" % ["BUF" if los < 0 else "MIA", spot])
	score_label.text = "BUF %d   MIA 0      %s & %s   ON %s" % [score, ord, "GOAL" if los + to_go >= 50.0 else str(maxi(1, roundi(to_go))), where]

# Buttons only follow the first finger; let a second finger press them while the first is steering.
func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch and ev.pressed and ev.index > 0:
		for b in pass_btns + [snap_btn, hand_btn]:
			if b.visible and b.get_global_rect().has_point(ev.position):
				b.pressed.emit()
				get_viewport().set_input_as_handled()
				return

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_SPACE: _snap()
			KEY_H: _handoff()
			KEY_1: _throw(0)
			KEY_2: _throw(1)
			KEY_3: _throw(2)
			KEY_4: _throw(3)
	var half := get_viewport().get_visible_rect().size.x * 0.5
	if ev is InputEventScreenTouch:
		if ev.pressed and ev.position.x < half and stick_id < 0:
			stick_id = ev.index
			stick_origin = ev.position
		elif not ev.pressed and ev.index == stick_id:
			stick_id = -1
			stick = Vector2.ZERO
	elif ev is InputEventScreenDrag and ev.index == stick_id:
		stick = ((ev.position - stick_origin) / 70.0).limit_length(1.0)

# ---------------------------------------------------------------- screenshot demo
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir.path_join(name + ".png"))
	print("shot ", name, " state=", state, " t=", snappedf(t, 0.01), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func _wait(sec: float) -> void:
	var start := t
	while t - start < sec and t >= start:
		await get_tree().process_frame

func _demo() -> void:
	Engine.max_fps = 30
	for i in 20: await get_tree().process_frame
	await _shot("1_presnap")
	# close-up of the models
	set_process(false)
	var p := offense[9]
	p.play("idle")
	cam.position = p.pos() + Vector3(0.9, 1.9, 2.6)
	cam.look_at(p.pos() + Vector3(0, 1.35, 0))
	for i in 8: await get_tree().process_frame
	await _shot("2_closeup")
	cam.position = p.pos() + Vector3(-2.6, 1.9, -0.6)
	cam.look_at(p.pos() + Vector3(0, 1.35, 0))
	for i in 4: await get_tree().process_frame
	await _shot("3_side")
	var head := p.pos() + Vector3(0, 1.88, 0)
	cam.position = head + Vector3(0.05, 0.05, 1.05)
	cam.look_at(head)
	for i in 4: await get_tree().process_frame
	await _shot("3b_helmet_front")
	cam.position = head + Vector3(1.05, 0.05, 0.05)
	cam.look_at(head)
	for i in 4: await get_tree().process_frame
	await _shot("3c_helmet_side")
	cam.position = p.pos() + Vector3(0.6, 0.75, 1.9)
	cam.look_at(p.pos() + Vector3(0, 0.55, 0))
	for i in 4: await get_tree().process_frame
	await _shot("3d_socks")
	var lm := offense[0]
	head = lm.pos() + Vector3(0, 1.3, 0)
	set_process(true)
	cam.position = Vector3.ZERO
	_snap()
	await _wait(1.1)
	await _shot("4_play")
	_throw(1)
	await _wait(0.35)
	await _shot("5_pass")
	while state != "dead": await get_tree().process_frame
	await _wait(0.8)
	await _shot("6_result")
	get_tree().quit()
