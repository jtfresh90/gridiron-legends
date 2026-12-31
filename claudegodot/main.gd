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
	var busy := 0.0          # seconds left of a one-off action (throw, catch, dive, get-up)
	var last := Vector3.ZERO
	var vel := Vector3.ZERO
	func pos() -> Vector3: return node.position
	func play(c: String, rate := 1.0, blend := 0.18) -> void:
		if c != clip:
			clip = c
			anim.play(c, blend)
		anim.speed_scale = rate
	func act(c: String, rate := 1.0, blend := 0.12) -> void:
		clip = ""
		play(c, rate, blend)
		busy = anim.get_animation(c).length / rate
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
	_build_stadium_menu()
	_reset_play()
	intro = preload("res://intro.gd").new()
	add_child(intro)
	intro.setup(self)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_dir = a.substr(7)
			_demo()
			return
		if a.begins_with("--intro="):
			shot_dir = a.substr(8)
			_demo_intro()
			return
	_open_intro()

var intro: Node

# Play the pre-game once the chosen stadium is up. Coming back from the editor goes straight to the field.
func _open_intro() -> void:
	if OS.has_feature("web") and JavaScriptBridge.eval("location.search.indexOf('custom=1') >= 0", true):
		return
	intro.start()
	intro.set_process(false)
	for i in 3: await get_tree().process_frame
	while venue_busy: await get_tree().process_frame
	intro.set_process(true)

func _make_referee() -> Node3D:
	var node := Node3D.new()
	var model: Node3D = load("res://assets/player_home.glb").instantiate()
	model.scale = Vector3.ONE * 1.05
	node.add_child(model)
	add_child(node)
	var ap: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	_cut_clips(ap)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_children("kit", "MeshInstance3D", true, false)[0]
	body.mesh = _with_rest_height(body.mesh, "home")
	body.custom_aabb = AABB(Vector3(-130, -20, -130), Vector3(260, 260, 260))
	var skin: Color = SKINS[randi() % SKINS.size()]
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = mod(floor(UV2.y / 4.5), 2.0) < 1.0 ? vec3(0.85) : vec3(0.02);
	ROUGHNESS = 0.8;
}"""
	var stripes := ShaderMaterial.new()
	stripes.shader = sh
	for i in body.mesh.get_surface_count():
		var n: String = body.mesh.surface_get_material(i).resource_name
		if n.begins_with("jersey"):
			body.set_surface_override_material(i, stripes)
		elif n.begins_with("skin_tex_2"):
			body.set_surface_override_material(i, _flat(Color("#d9d9d9"), 0.8))
		elif n.ends_with("401a09") or n.ends_with("e6e6e6") and not n.begins_with("part5"):
			body.set_surface_override_material(i, _flat(skin, 0.7))
		elif n.ends_with("000843") or n.ends_with("e6e6e6"):
			body.set_surface_override_material(i, _flat(Color("#111111"), 0.7))
	var cap := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 10.5
	dome.height = 12.0
	dome.is_hemisphere = true
	cap.mesh = dome
	cap.material_override = _flat(Color("#111111"), 0.8)
	var head := _attach(skel, "mixamorigHead")
	head.add_child(cap)
	cap.transform = _bind(body, skel, "mixamorigHead") * Transform3D(Basis(), Vector3(_head_centre_x(body.mesh), 185.0, 1.5))
	return node

func _demo_intro() -> void:
	Engine.max_fps = 30
	for i in 10: await get_tree().process_frame
	intro.start()
	intro.set_process(false)
	while venue_busy: await get_tree().process_frame
	var shots := {"open": [1.5, 6.0], "warm": [2.0, 8.0], "out_away": [2.5, 7.0], "out_home": [2.0, 4.0, 8.0], "toss": [1.5, 4.0, 7.0], "kick": [1.0, 2.3, 4.2, 6.5]}
	while intro.on:
		var nm: String = intro.PHASES[intro.phase][0]
		var before: float = intro.pt
		# draw only the frames around a screenshot (there is no GPU in the test machine)
		RenderingServer.render_loop_enabled = shots[nm].any(func(at): return at - before < 0.2 and at >= before)
		intro._process(1.0 / 30.0)
		await get_tree().process_frame
		for at in shots[nm]:
			if before < at and intro.pt >= at and intro.PHASES[intro.phase][0] == nm:
				await _shot("i_%s_%d" % [nm, int(at * 10)])
	RenderingServer.render_loop_enabled = true
	for i in 6: await get_tree().process_frame
	await _shot("i_zz_presnap")
	get_tree().quit()

# ---------------------------------------------------------------- world
func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#8f7590")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#c9d4e8")
	e.ambient_light_energy = 0.75
	env.environment = e
	add_child(env)
	sky_env = e
	sun = DirectionalLight3D.new()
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

func _matrix(e: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(e[0], e[1], e[2]), Vector3(e[4], e[5], e[6]), Vector3(e[8], e[9], e[10])), Vector3(e[12], e[13], e[14]))

# The stadium is the web game's own scene (test90): field, stands, seats, boards, props and sideline people.
const SCENE_SHIFT := Vector3(0, 0, 50)

func _build_field() -> void:
	# the web game's own field painting (7 yd apron around the 100 yd field and end zones)
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(53.33 + 14.0, 134.0)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	field_mat = m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 1.0
	mi.material_override = m
	mi.position.y = 0.01
	mi.rotation.y = PI   # midfield logo reads upright from behind the offense
	add_child(mi)

# the structure (swapped by the Stadium option) and the sideline people (always there)
func _build_stadium() -> void:
	home_insts = JSON.parse_string(FileAccess.get_file_as_string("res://assets/inst.json"))
	stadium_node = _assemble(load("res://assets/env.glb").instantiate(), home_insts)
	_assemble(load("res://assets/people.glb").instantiate(), [])

func _assemble(src: Node3D, inst_list: Array) -> Node3D:
	var parent := Node3D.new()
	add_child(parent)
	var insts := {}
	for d in inst_list:
		insts[d.id] = d.m
	var tools := {}
	for m in src.find_children("*", "MeshInstance3D", true, false):
		if insts.has(str(m.name)):
			var list: Array = insts[str(m.name)]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m.mesh
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, _matrix(list[i]).translated(SCENE_SHIFT))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			parent.add_child(mi)
			continue
		var x: Transform3D = _xform_to(m, src).translated(SCENE_SHIFT)
		# the web scene was captured with its kickoff ball teed up at midfield; the game has its own ball
		var bb: AABB = x * m.get_aabb()
		if bb.size.length() < 0.6 and bb.get_center().distance_to(Vector3(0, 0.15, 0)) < 0.5:
			continue
		for i in m.mesh.get_surface_count():
			var mat: Material = m.mesh.surface_get_material(i)
			if mat is BaseMaterial3D and mat.resource_name.begins_with("unlit"):
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			# one batch per material and vertex layout, split into 40-unit cells so off-screen parts are culled
			var fmt: int = m.mesh.surface_get_format(i) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_COLOR)
			var at: Vector3 = x * m.get_aabb().get_center()
			var key := [mat, fmt, Vector2i(floori(at.x / 40.0), floori(at.z / 40.0))]
			if not tools.has(key):
				tools[key] = SurfaceTool.new()
			tools[key].append_from(m.mesh, i, x)
	for key in tools:
		var mi := MeshInstance3D.new()
		mi.mesh = tools[key].commit()
		mi.material_override = key[0]
		parent.add_child(mi)
	src.free()
	return parent

# The fans are the web game's impostor atlas (its own fan models, pre-rendered) recoloured per fan.
func _build_crowd() -> void:
	crowd_node = _make_crowd(JSON.parse_string(FileAccess.get_file_as_string("res://assets/fans.json")))

func _make_crowd(data: Dictionary) -> MultiMeshInstance3D:
	var fans: Array = data.fans
	var keys: Array = data.cards.keys()
	var rect := PackedVector4Array()
	var cell := PackedVector2Array()
	for k in keys:
		var c: Array = data.cards[k]
		rect.append(Vector4(c[0], c[1], c[2], c[3]))
		cell.append(Vector2(c[4], c[5]))
	var lv := PackedVector3Array()
	var lk := PackedVector3Array()
	for l in data.lv:
		lv.append(Vector3(l[0][0], l[0][1], l[0][2]))
		lk.append(Vector3(l[1][0], l[1][1], l[1][2]))
	const W := 1000   # texels per row: five per fan
	var img := Image.create(W, int(ceil(fans.size() * 5.0 / W)), false, Image.FORMAT_RGBAF)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = fans.size()
	for i in fans.size():
		var f: Array = fans[i]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(f[0], f[1], f[2]) + SCENE_SHIFT))
		var texels: Array[Color] = []
		for j in 4:
			var v := int(f[6 + j])
			texels.append(Color(((v >> 16) & 255) / 255.0, ((v >> 8) & 255) / 255.0, (v & 255) / 255.0))
		var key: String = str(f[5]) + str(int(f[4]))
		var card: int = max(0, keys.find(key))
		texels.append(Color(card, f[3], randf() * TAU, randf_range(4.0, 7.0) if f[5] == "cheer" else 0.0))
		for j in 5:
			var n := i * 5 + j
			img.set_pixel(n % W, n / W, texels[j])
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D col : filter_linear_mipmap;
uniform sampler2D msk : filter_linear_mipmap;
uniform sampler2D info : filter_nearest;
uniform vec4 rect[24];
uniform vec2 cells[24];
uniform vec3 lv[3];
uniform vec3 lk[3];
uniform vec3 tint = vec3(1.0);
varying flat vec3 vS; varying flat vec3 vP; varying flat vec3 vK; varying flat vec3 vH;
varying flat int kind;
varying vec2 atlas;
vec3 to_srgb(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
vec4 texel(int n) { return texelFetch(info, ivec2(n % 1000, n / 1000), 0); }
void vertex() {
	int b = INSTANCE_ID * 5;
	// the exported fan colours are linear; the blend below works in sRGB
	vS = to_srgb(texel(b).rgb); vP = to_srgb(texel(b + 1).rgb); vK = to_srgb(texel(b + 2).rgb); vH = to_srgb(texel(b + 3).rgb);
	vec4 d = texel(b + 4);
	int card = int(d.x + 0.5);
	vec4 r = rect[card];
	kind = int(cells[card].y * 3.0 + 0.5);
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - centre; to_cam.y = 0.0; to_cam = normalize(to_cam + vec3(0.0001, 0.0, 0.0));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	float hop = d.w > 0.0 ? max(0.0, sin(TIME * d.w + d.z)) * 0.08 : 0.0;
	float x = mix(r.x, r.y, UV.x) * d.y;
	float y = mix(r.z, r.w, 1.0 - UV.y) * d.y + hop;
	vec3 world = centre + right * x + vec3(0.0, y, 0.0);
	vec2 lu = UV; if (d.z > 3.14) lu.x = 1.0 - lu.x;
	atlas = vec2(cells[card].x + lu.x / 8.0, 1.0 - (cells[card].y + (1.0 - lu.y) / 3.0));
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}
vec3 to_linear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
void fragment() {
	vec4 b = texture(col, atlas);
	if (b.a < 0.5) discard;
	vec3 sc = to_srgb(b.rgb / max(b.a, 0.001));
	vec4 mk = texture(msk, atlas);
	float l = dot(sc, vec3(0.3, 0.59, 0.11));
	vec3 o = sc;
	if (mk.r > 0.5) o = vS * clamp(l / lv[kind].x, 0.5, 1.35);
	else if (mk.g > 0.5) o = vP * clamp(l / lv[kind].y, 0.5, 1.7);
	else if (mk.b > 0.5) o = vH * min(1.6, l / lv[kind].z) + 0.02;
	else {
		float mx = max(sc.r, max(sc.g, sc.b)), mn = min(sc.r, min(sc.g, sc.b));
		float s = mx > 0.0 ? (mx - mn) / mx : 0.0;
		if (sc.r > sc.g && sc.g >= sc.b * 0.85 && s > 0.18 && s < 0.72 && mx > 0.25) o = max(sc * vK / lk[kind], vK * 0.6);
	}
	ALBEDO = to_linear(clamp(o, 0.0, 1.0)) * tint;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	crowd_mat = mat
	mat.set_shader_parameter("col", load("res://assets/fan_col.png"))
	mat.set_shader_parameter("msk", load("res://assets/fan_msk.png"))
	mat.set_shader_parameter("info", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("rect", rect)
	mat.set_shader_parameter("cells", cell)
	mat.set_shader_parameter("lv", lv)
	mat.set_shader_parameter("lk", lk)
	quad.material = mat
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.custom_aabb = AABB(Vector3(-160, -40, -160), Vector3(320, 120, 320))
	add_child(inst)
	return inst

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

# The Mixamo downloads are long takes. Cut the part of each that fits a football moment and
# turn it to face the way the player is facing: [source, from s, to s, turn deg, loop mode]
const CUTS := {
	"set": ["stance", 2.30, 2.50, 0, 2],        # three-point stance
	"two": ["stance", 1.00, 1.10, 0, 2],        # receiver / corner two-point
	"ready": ["stance", 1.22, 1.34, 0, 2],      # back, linebacker, safety
	"qbset": ["throw", 0.00, 1.00, 0, 2],       # hands out for the snap, then scanning
	"block": ["tackle", 0.00, 0.55, -100, 2],   # hands up, engaged
	"dive": ["tackle", 0.75, 2.40, 180, 0],     # lunge and go down forwards
	"pass": ["throw", 4.70, 6.20, 0, 0],        # wind, release (0.77 s in), follow through
	"reach": ["rcatch", 0.05, 0.75, 0, 0],      # hands up for the ball (highest 0.45 s in)
	"hit": ["fall", 0.80, 3.00, 0, 0],          # knocked over backwards
	"rise": ["getup", 0.30, 2.40, 0, 0],
}

func _cut_clips(ap: AnimationPlayer) -> void:
	for n in ["run", "jog", "back", "sl", "sr", "idle", "cheer"]:
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	var lib := ap.get_animation_library("")
	if lib.has_animation("set"):
		return
	for name in CUTS:
		var c: Array = CUTS[name]
		var src := ap.get_animation(c[0])
		var a := Animation.new()
		a.length = c[2] - c[1]
		a.loop_mode = c[4]
		var turn := Quaternion(Vector3.UP, deg_to_rad(c[3]))
		var keys := int(ceil(a.length * 30.0))
		for tr in src.get_track_count():
			var type := src.track_get_type(tr)
			if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
				continue
			var path := src.track_get_path(tr)
			var hips := str(path).ends_with("mixamorigHips")
			var out := a.add_track(type)
			a.track_set_path(out, path)
			for k in keys + 1:
				var at: float = min(a.length, k / 30.0)
				if type == Animation.TYPE_ROTATION_3D:
					var q := src.rotation_track_interpolate(tr, c[1] + at)
					a.rotation_track_insert_key(out, at, turn * q if hips else q)
				else:
					var v := src.position_track_interpolate(tr, c[1] + at)
					# the fall take leaps head-high first; keep a hit on the ground
					if hips and name == "hit":
						v.y = min(v.y, src.position_track_interpolate(tr, c[1]).y)
					a.position_track_insert_key(out, at, v)
		lib.add_animation(name, a)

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
	_cut_clips(p.anim)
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
			uv2[k] = Vector2(verts[k].y, verts[k].x)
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
		p.play({"QB": "qbset", "RB": "ready", "WR1": "two", "WR2": "two", "WR3": "two"}.get(p.role, "set"), 1.0, 0.25)
	for p in defense:
		p.speed = 7.3 if p.role.begins_with("CB") or p.role.begins_with("S") else (6.8 if p.role.begins_with("LB") else 5.6)
		p.play("set" if p.role.begins_with("DL") else ("two" if p.role.begins_with("CB") else "ready"), 1.0, 0.25)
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
	p.busy = 0.0
	p.last = at
	p.vel = Vector3.ZERO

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
	ball_to = target.pos() + lead * (dur + WINDUP) + Vector3(0, 1.3, 0)
	flight = -WINDUP / dur
	flight_len = dur
	passer = offense[9]
	var aim := ball_to - passer.pos()
	passer.node.rotation.y = atan2(aim.x, aim.z)
	passer.act("pass", 0.77 / WINDUP)
	carrier = null
	state = "air"
	hand_btn.visible = false
	for b in pass_btns: b.visible = false

func _dead(text: String, spot: float, incomplete := false) -> void:
	state = "dead"
	t = 0.0
	msg.text = text
	for p in offense + defense:
		if not p.down and p.busy <= 0.0: p.play("idle", 1.0, 0.35)
	for b in pass_btns: b.visible = false
	hand_btn.visible = false
	var gained := 0.0 if incomplete else spot - los
	if spot >= 50.0 and not incomplete:
		score += 7
		msg.text = "TOUCHDOWN!"
		_next_series()
		for p in offense: p.act("cheer")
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

# ---------------------------------------------------------------- animation
const WINDUP := 0.4
var passer: Player

func _hand(p: Player) -> Vector3:
	var sk: Skeleton3D = p.node.find_children("*", "Skeleton3D", true, false)[0]
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorigRightHand")).origin

# Pick each free player's clip from how he is really moving relative to where he faces.
func _animate(delta: float) -> void:
	for p in offense + defense:
		var moved: Vector3 = (p.pos() - p.last) / maxf(delta, 0.001)
		p.last = p.pos()
		p.vel = p.vel.lerp(moved, min(1.0, delta * 12.0))
		if p.busy > 0.0:
			p.busy -= delta
			continue
		if state == "presnap" or state == "dead":
			continue
		var speed := Vector2(p.vel.x, p.vel.z).length()
		if speed < 3.5 and _engaged(p):
			p.play("block")
		elif speed < 0.7:
			p.play("qbset" if p == offense[9] and p == carrier else ("ready" if p.side == "away" else "idle"), 1.0, 0.25)
		else:
			var rel := wrapf(atan2(p.vel.x, p.vel.z) - p.node.rotation.y, -PI, PI)
			if abs(rel) < deg_to_rad(55):
				if speed > (3.6 if p.clip == "run" else 4.4): p.play("run", clamp(speed / 6.0, 0.8, 1.35))
				else: p.play("jog", clamp(speed / 3.0, 0.8, 1.4))
			elif abs(rel) > deg_to_rad(125):
				p.play("back", clamp(speed / 2.6, 0.8, 1.7))
			else:
				p.play("sl" if rel > 0 else "sr", clamp(speed / 2.4, 0.8, 1.6))

func _engaged(p: Player) -> bool:
	var i := offense.find(p)
	var j := defense.find(p)
	var block := {0: 1, 1: 0, 2: 2, 3: 0, 4: 3}
	for oi in block:
		if (oi == i or block[oi] == j) and offense[oi].pos().distance_to(defense[block[oi]].pos()) < 1.25:
			return true
	return false

# ---------------------------------------------------------------- simulation
func _move(p: Player, to: Vector3, mult := 1.0, delta := 0.016, look := Vector3.ZERO) -> bool:
	var d := to - p.node.position
	d.y = 0
	var dist := d.length()
	if dist < 0.15: return true
	var step: float = min(dist, p.speed * mult * delta)
	p.node.position += d / dist * step
	p.face(look if look != Vector3.ZERO else d)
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
			# a passer behind the line keeps his eyes downfield while dropping or sliding
			var passing := carrier == offense[9] and carrier.pos().z < los and dir.z < 0.5
			carrier.face(Vector3(0, 0, 1) if passing else dir)
		elif carrier == offense[9]:
			if t < 0.9: _move(carrier, carrier.start + Vector3(0, 0, -2.5), 0.55, delta, Vector3(0, 0, 1))
			else: carrier.face(Vector3(0, 0, 1))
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
	# line play: blockers stay between their rusher and the passer
	var protect: Vector3 = carrier.pos() if carrier else offense[9].pos()
	var block := {0: 1, 1: 0, 2: 2, 3: 0, 4: 3}
	for oi in block:
		var o := offense[oi]
		var d := defense[block[oi]]
		var spot: Vector3 = d.pos() + (protect - d.pos()).normalized() * 0.85
		_move(o, spot, 0.8, delta, d.pos() - o.pos())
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
		# cover men backpedal off the line, eyes on the offence, before turning to run
		var look := Vector3(0, 0, -1) if d.mark and t < 1.4 and goal.z > d.pos().z else Vector3.ZERO
		if t > 0.25:
			_move(d, goal, mult, delta, look)
		if carrier and d.pos().distance_to(carrier.pos()) < 0.95 and t > 0.3 and (not blocked or d.held <= t):
			_tackle(d)
			return
	_separate()
	if state == "play" and carrier:
		if carrier.pos().z >= 50.0: _dead("TOUCHDOWN!", 50.0)
		elif abs(carrier.pos().x) > HALF_W: _dead("OUT OF BOUNDS  %+d yds" % roundi(carrier.pos().z - los), carrier.pos().z)

func _tackle(d: Player) -> void:
	var c := carrier
	var to := c.pos() - d.pos()
	d.node.rotation.y = atan2(to.x, to.z)
	d.act("dive", 1.3)
	d.down = true
	# hit from the front: over backwards; from behind: down on his face
	if c.node.global_transform.basis.z.dot(-to) > 0.0:
		c.node.rotation.y = atan2(-to.x, -to.z)
		c.act("hit", 1.5)
	else:
		c.act("dive", 1.3)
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
	var before := flight
	flight += delta / flight_len
	var k: float = clamp(flight, 0.0, 1.0)
	_move(target, Vector3(ball_to.x, 0, ball_to.z), 1.0, delta)
	if flight < 0.0:   # still in his hand
		ball.position = _hand(passer)
		return
	if before < 0.0:
		ball_from = _hand(passer)
	ball.position = ball_from.lerp(ball_to, k) + Vector3(0, sin(k * PI) * flight_len * 2.6, 0)
	ball.look_at(ball_to + Vector3(0.001, 0, 0.001), Vector3.UP)
	if (1.0 - flight) * flight_len <= 0.3 and target.busy <= 0.0:
		target.act("reach", 1.5)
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
		carrier.busy = 0.12
		target = null
		state = "play"
		msg.text = ""
		if carrier.pos().z >= 50.0: _dead("TOUCHDOWN!", 50.0)

func _process(delta: float) -> void:
	if state == "intro": return   # intro.gd is in charge
	ball.visible = true
	delta = min(delta, 0.05)
	t += delta if state != "air" else delta
	if state == "play":
		_simulate(delta)
	elif state == "air":
		_fly(delta)
		if state == "air": _simulate(delta)
	elif state == "dead":
		for p in offense + defense:
			if p.down and p.busy <= 0.0:
				p.down = false
				p.act("rise", 1.5, 0.3)
		if t > 3.6:
			_reset_play()
	_animate(delta)
	_weather_follow()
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
	if menu and menu.visible:
		return
	if ev is InputEventScreenTouch and ev.pressed and ev.index > 0:
		for b in pass_btns + [snap_btn, hand_btn]:
			if b.visible and b.get_global_rect().has_point(ev.position):
				b.pressed.emit()
				get_viewport().set_input_as_handled()
				return

func _unhandled_input(ev: InputEvent) -> void:
	if menu and menu.visible:
		return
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
	p.play("idle", 1.0, 0.0)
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
	while state != "presnap": await get_tree().process_frame
	menu.visible = true
	await _wait(0.3)
	await _shot("7_menu")
	menu.visible = false
	for set_of in [["night", "rain", "turf"], ["day", "snow", "grass"], ["day", "clear", "dirt"]]:
		opts.time = set_of[0]
		opts.wx = set_of[1]
		opts.surf = set_of[2]
		_apply_stadium()
		await _wait(1.2)
		await _shot("8_" + set_of[0] + "_" + set_of[1])
	opts.time = "dusk"
	opts.wx = "clear"
	opts.surf = "grass"
	for v in ["small", "horseshoe", "tiers", "dome", "retract", "glass", "home"]:
		_choose("venue", v)
		while venue_busy: await get_tree().process_frame
		await _wait(0.5)
		await _shot("9_" + v)
		set_process(false)
		var keep := cam.transform
		cam.position = Vector3(0, 55, -105)
		cam.look_at(Vector3(0, 0, 5))
		for i in 4: await get_tree().process_frame
		await _shot("9w_" + v)
		cam.transform = keep
		set_process(true)
	get_tree().quit()

# ---------------------------------------------------------------- stadium options (same names as the web editor)
const CHOICES := [
	["venue", "Stadium", [["home", "Home"], ["small", "Small"], ["horseshoe", "Horseshoe"], ["tiers", "Three decks"], ["dome", "Dome"], ["retract", "Retractable"], ["glass", "Glass roof"], ["custom", "My design"]]],
	["time", "Time", [["day", "Day"], ["dusk", "Dusk"], ["night", "Night"]]],
	["wx", "Weather", [["clear", "Clear"], ["partly", "Partly cloudy"], ["overcast", "Overcast"], ["rain", "Rain"], ["snow", "Snow"], ["fog", "Fog"]]],
	["surf", "Surface", [["grass", "Grass"], ["turf", "Artificial turf"], ["concrete", "Concrete"], ["dirt", "Dirt"]]],
	["pat", "Pattern", [["stripes", "Mowed stripes"], ["checker", "Checkerboard"], ["plain", "Plain"]]],
	["mid", "Midfield logo", [["1", "On"], ["0", "Off"]]],
]
const SAVE := "user://stadium.cfg"

var opts := {"venue": "home", "time": "dusk", "wx": "clear", "surf": "grass", "pat": "stripes", "mid": "1"}
var sky_env: Environment
var sun: DirectionalLight3D
var field_mat: StandardMaterial3D
var crowd_mat: ShaderMaterial
var fall_fx: CPUParticles3D
var menu: Control
var menu_btn: Button
var chips := {}
var stadium_node: Node3D
var crowd_node: MultiMeshInstance3D
var home_insts: Array
var venue := "home"        # the one on screen
var venue_busy := false
var venue_note: Label
var design := {}           # facts about the stadium built in the editor page, if there is one
var design_field: Array = []

func _build_stadium_menu() -> void:
	var saved := ConfigFile.new()
	if shot_dir == "" and saved.load(SAVE) == OK:
		for k in opts:
			opts[k] = saved.get_value("stadium", k, opts[k])
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	menu_btn = _button("STADIUM", Vector2(150, 56), func(): menu.visible = true, layer)
	menu_btn.add_theme_font_size_override("font_size", 22)
	menu_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 14)
	menu = PanelContainer.new()
	menu.visible = false
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.06, 0.1, 0.93)
	bg.set_content_margin_all(24)
	menu.add_theme_stylebox_override("panel", bg)
	layer.add_child(menu)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	menu.add_child(rows)
	for c in CHOICES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		rows.add_child(row)
		var title := Label.new()
		title.text = c[1]
		title.custom_minimum_size = Vector2(170, 0)
		title.add_theme_font_size_override("font_size", 24)
		row.add_child(title)
		for o in c[2]:
			var b := Button.new()
			b.text = o[1]
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(100, 54)
			b.add_theme_font_size_override("font_size", 20)
			b.pressed.connect(_choose.bind(c[0], o[0]))
			row.add_child(b)
			chips[c[0] + ":" + o[0]] = b
	chips["venue:custom"].visible = false
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	if OS.has_feature("web"):
		var edit := Button.new()
		edit.text = "DESIGN MY OWN STADIUM  (opens the full editor)"
		edit.focus_mode = Control.FOCUS_NONE
		edit.custom_minimum_size = Vector2(0, 58)
		edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		edit.add_theme_font_size_override("font_size", 22)
		edit.pressed.connect(func(): JavaScriptBridge.eval("location.href = new URL('editor/index.html', location.href).href", true))
		foot.add_child(edit)
	var again := Button.new()
	again.text = "PLAY INTRO"
	again.focus_mode = Control.FOCUS_NONE
	again.custom_minimum_size = Vector2(170, 58)
	again.add_theme_font_size_override("font_size", 22)
	again.pressed.connect(func():
		if venue_busy: return
		menu.visible = false
		intro.start())
	foot.add_child(again)
	venue_note = Label.new()
	venue_note.add_theme_font_size_override("font_size", 22)
	rows.add_child(venue_note)
	var done := Button.new()
	done.text = "DONE"
	done.focus_mode = Control.FOCUS_NONE
	done.custom_minimum_size = Vector2(200, 64)
	done.size_flags_horizontal = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
	done.add_theme_font_size_override("font_size", 26)
	done.pressed.connect(func(): menu.visible = false)
	foot.add_child(done)
	rows.add_child(foot)
	fall_fx = CPUParticles3D.new()
	fall_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fall_fx.emission_box_extents = Vector3(24, 1, 24)
	fall_fx.local_coords = false
	add_child(fall_fx)
	_apply_stadium()
	_find_design()

# The editor page leaves its stadium in the browser's storage. Read it if it is there.
const READ_DESIGN := """window.__cgV = null;
(() => { const no = () => { window.__cgV = false; };
 try { const q = indexedDB.open('claudegodot', 1);
  q.onupgradeneeded = () => q.result.createObjectStore('venue');
  q.onerror = no;
  q.onsuccess = () => { const g = q.result.transaction('venue').objectStore('venue').get('custom');
   g.onsuccess = () => { window.__cgV = g.result || false; }; g.onerror = no; };
 } catch (e) { no(); } })();"""

func _find_design() -> void:
	if OS.has_feature("web"):
		venue_busy = true
		JavaScriptBridge.eval(READ_DESIGN, true)
		while JavaScriptBridge.eval("window.__cgV === null", true):
			await get_tree().process_frame
		venue_busy = false
		if JavaScriptBridge.eval("window.__cgV !== false", true):
			design = JSON.parse_string(JavaScriptBridge.eval("window.__cgV.meta", true))
			chips["venue:custom"].visible = true
			# just sent over from the editor: show it, with its kickoff time and weather
			if JavaScriptBridge.eval("location.search.indexOf('custom=1') >= 0", true):
				opts.venue = "custom"
				opts.time = design.time
				opts.wx = "partly" if design.wx == "dynamic" else design.wx
				JavaScriptBridge.eval("history.replaceState(null, '', location.pathname)", true)
	if opts.venue == "custom" and design.is_empty():
		opts.venue = "home"
	_apply_stadium()
	_load_venue()

func _indoor() -> bool:
	return venue in ["dome", "glass"] or (venue == "custom" and design.indoor)

func _png_texture(bytes: PackedByteArray) -> ImageTexture:
	var img := Image.new()
	img.load_png_from_buffer(bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _choose(key: String, value: String) -> void:
	opts[key] = value
	_apply_stadium()
	if key == "venue":
		_load_venue()
	var saved := ConfigFile.new()
	for k in opts:
		saved.set_value("stadium", k, opts[k])
	saved.save(SAVE)

func _apply_stadium() -> void:
	for id in chips:
		var kv: PackedStringArray = id.split(":")
		chips[id].set_pressed_no_signal(opts[kv[0]] == kv[1])
	var wx: String = "clear" if _indoor() else opts.wx
	# field art painted by the web game itself
	var surf: String = opts.surf
	var pat: String = "plain" if surf in ["concrete", "dirt"] else opts.pat
	if wx == "snow" and surf != "dirt" and surf != "concrete":
		surf = "snow"
		pat = "stripes"
	if venue == "custom":   # the editor painted its own field
		field_mat.albedo_texture = design_field[1 if wx == "snow" else 0]
	else:
		field_mat.albedo_texture = load("res://assets/field_%s_%s_%s.png" % [surf, pat, opts.mid])
	for id in chips:
		if id.begins_with("surf:") or id.begins_with("pat:") or id.begins_with("mid:"):
			chips[id].disabled = venue == "custom"
	# sky and light
	var look: Array = {
		"day": [Color("#8fbce8"), Color("#d6e2f2"), 0.8, Color("#fff4e0"), 1.0, 1.0],
		"dusk": [Color("#8f7590"), Color("#c9d4e8"), 0.75, Color("#ffd9b0"), 0.85, 0.95],
		"night": [Color("#0b1022"), Color("#a9bbdd"), 0.55, Color("#dfe8ff"), 0.8, 0.8],
	}[opts.time]
	var grey: float = {"clear": 0.0, "partly": 0.25, "overcast": 0.7, "rain": 0.8, "snow": 0.65, "fog": 0.75}[wx]
	var cloud := Color("#9aa0a8") if opts.time != "night" else Color("#1b1f2a")
	sky_env.background_color = look[0].lerp(cloud, grey)
	sky_env.ambient_light_color = look[1]
	sky_env.ambient_light_energy = look[2]
	sun.light_color = look[3]
	sun.light_energy = look[4] * (1.0 - grey * 0.6)
	var dim: float = look[5] * (1.0 - grey * 0.15)
	crowd_mat.set_shader_parameter("tint", Vector3(dim, dim, dim))
	sky_env.fog_enabled = wx in ["fog", "rain", "snow"]
	sky_env.fog_light_color = sky_env.background_color.lightened(0.15 if opts.time != "night" else 0.0)
	sky_env.fog_density = {"fog": 0.014, "rain": 0.004, "snow": 0.005}.get(wx, 0.0)
	_weather(wx)

func _weather(wx: String) -> void:
	fall_fx.emitting = wx == "rain" or wx == "snow"
	fall_fx.visible = fall_fx.emitting
	if not fall_fx.emitting:
		return
	var rain := wx == "rain"
	var flake := QuadMesh.new()
	flake.size = Vector2(0.02, 0.6) if rain else Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.82, 0.95, 0.5) if rain else Color(1, 1, 1, 0.9)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if rain else BaseMaterial3D.BILLBOARD_ENABLED
	flake.material = m
	fall_fx.mesh = flake
	fall_fx.amount = 1800 if rain else 1200
	fall_fx.lifetime = 0.9 if rain else 6.0
	fall_fx.preprocess = fall_fx.lifetime
	fall_fx.direction = Vector3.DOWN
	fall_fx.spread = 2.0 if rain else 25.0
	fall_fx.gravity = Vector3.ZERO
	fall_fx.initial_velocity_min = 16.0 if rain else 1.5
	fall_fx.initial_velocity_max = 20.0 if rain else 2.5

func _weather_follow() -> void:
	menu_btn.visible = state == "presnap"
	if fall_fx.visible:
		fall_fx.position = Vector3(cam.position.x, 13.0 if opts.wx == "rain" else 11.0, cam.position.z + 31.0)

# ---------------------------------------------------------------- other stadium layouts, exported from the web game
# Downloaded only when picked, so they add nothing to the first load.
func _venue_file(file: String) -> PackedByteArray:
	if not OS.has_feature("web"):
		return FileAccess.get_file_as_bytes("res://stadiums/" + file)
	var req := HTTPRequest.new()
	req.accept_gzip = false   # the browser already unzips what the host sends
	add_child(req)
	var base: String = JavaScriptBridge.eval("new URL('.', window.location.href).href", true)
	if req.request(base + "stadiums/" + file) != OK:
		req.queue_free()
		return PackedByteArray()
	var got: Array = await req.request_completed
	req.queue_free()
	return got[3] if got[0] == HTTPRequest.RESULT_SUCCESS and got[1] == 200 else PackedByteArray()

func _load_venue() -> void:
	if venue_busy:
		return   # the running load picks up the latest choice when it finishes
	venue_busy = true
	while venue != opts.venue:
		var want: String = opts.venue
		var node: Node3D = null
		var fans: Dictionary
		if want == "home":
			node = _assemble(load("res://assets/env.glb").instantiate(), home_insts)
			fans = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fans.json"))
		else:
			venue_note.text = "Loading stadium..."
			var glb: PackedByteArray
			var inst_bytes: PackedByteArray
			var fan_bytes: PackedByteArray
			if want == "custom":
				await get_tree().process_frame
				glb = JavaScriptBridge.eval("window.__cgV.glb", true)
				inst_bytes = String(JavaScriptBridge.eval("window.__cgV.inst", true)).to_utf8_buffer()
				fan_bytes = String(JavaScriptBridge.eval("window.__cgV.fans", true)).to_utf8_buffer()
				design_field = [_png_texture(JavaScriptBridge.eval("window.__cgV.field", true)),
					_png_texture(JavaScriptBridge.eval("window.__cgV.snow", true))]
			else:
				glb = await _venue_file(want + ".glb")
				inst_bytes = await _venue_file(want + "_inst.json")
				fan_bytes = await _venue_file(want + "_fans.json")
			var doc := GLTFDocument.new()
			var st := GLTFState.new()
			if glb.is_empty() or inst_bytes.is_empty() or fan_bytes.is_empty() or doc.append_from_buffer(glb, "", st) != OK:
				venue_note.text = "Could not load that stadium."
				opts.venue = venue
				break
			node = _assemble(doc.generate_scene(st), JSON.parse_string(inst_bytes.get_string_from_utf8()))
			fans = JSON.parse_string(fan_bytes.get_string_from_utf8())
		stadium_node.queue_free()
		crowd_node.queue_free()
		stadium_node = node
		crowd_node = _make_crowd(fans)
		venue = want
		venue_note.text = ""
	venue_busy = false
	_apply_stadium()
