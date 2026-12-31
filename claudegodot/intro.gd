extends Node
# Pre-game broadcast, in the web game's order: opening, warmups, both teams out of the
# tunnels, coin toss, opening kickoff. Borrows the 22 game players and hands them back.

const PHASES := [["open", 8.0], ["warm", 12.0], ["out_away", 8.5], ["out_home", 9.5], ["toss", 11.0], ["kick", 7.5]]
const SIDE_X := 23.0

var g                      # the game (main.gd)
var on := false
var phase := 0
var pt := 0.0              # seconds into the phase
var everyone: Array = []
var layer: CanvasLayer
var title: Label
var subtitle: Label
var box: PanelContainer
var caption: Label
var fade: ColorRect
var ref: Node3D
var ref_anim: AnimationPlayer
var coin: MeshInstance3D
var doorway: Node3D
var smoke: CPUParticles3D
var amb: AudioStreamPlayer
var cheer: AudioStreamPlayer
var said := -1
var mark := {}             # per-player bookkeeping for the current phase
var heads := false
var call_heads := false
var buf_wins := false

func setup(game) -> void:
	g = game
	everyone = g.offense + g.defense
	_build_ui()
	amb = _sound("res://assets/crowd_amb.mp3", -10.0, true)
	cheer = _sound("res://assets/crowd_cheer.mp3", -4.0, false)

func _sound(path: String, db: float, loop: bool) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	var s: AudioStreamMP3 = load(path)
	s.loop = loop
	a.stream = s
	a.volume_db = db
	add_child(a)
	return a

func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _build_ui() -> void:
	layer = CanvasLayer.new()
	layer.layer = 5
	layer.visible = false
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade)
	title = _label(54)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 90
	layer.add_child(title)
	subtitle = _label(30)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	subtitle.offset_top = 160
	subtitle.add_theme_color_override("font_color", Color("#ffd60a"))
	layer.add_child(subtitle)
	box = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.06, 0.12, 0.86)
	st.border_color = Color("#ffd60a")
	st.border_width_left = 8
	st.set_content_margin_all(16)
	box.add_theme_stylebox_override("panel", st)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_bottom = -22
	box.offset_top = -118
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(box)
	caption = Label.new()
	caption.add_theme_font_size_override("font_size", 27)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(caption)
	var skip: Button = g._button("SKIP INTRO", Vector2(200, 58), finish, layer)
	skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 16)
	var nxt: Button = g._button("NEXT", Vector2(120, 58), _next, layer)
	nxt.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 16)
	nxt.offset_left -= 214
	nxt.offset_right -= 214

# ---------------------------------------------------------------- flow
func start() -> void:
	if on: return
	on = true
	g.state = "intro"
	_game_ui(false)
	layer.visible = true
	g.msg.text = ""
	_build_props()
	amb.play()
	_enter(0)

func finish() -> void:
	if not on: return
	on = false
	layer.visible = false
	for p in everyone:
		p.node.visible = true
	for n in [ref, coin, doorway, smoke]:
		if n: n.queue_free()
	ref = null
	coin = null
	doorway = null
	smoke = null
	cheer.stop()
	amb.volume_db = -16.0
	g.cam.position = Vector3.ZERO
	g.ball.scale = Vector3(1, 1, 1.7)
	g.cam.fov = 40
	g.los = -25.0
	g.down = 1
	g.to_go = 10.0
	g._reset_play()
	g.msg.text = "SNAP, then drag the left side to run. Tap a number to pass."
	_game_ui(true)

func _game_ui(show: bool) -> void:
	g.score_label.visible = show
	g.msg.visible = show
	if g.menu_btn: g.menu_btn.visible = show
	g.snap_btn.visible = show
	g.hand_btn.visible = false
	for b in g.pass_btns: b.visible = false

func _next() -> void:
	if phase + 1 >= PHASES.size(): finish()
	else: _enter(phase + 1)

func _say(text: String) -> void:
	caption.text = text
	box.visible = text != ""

func _venue_name() -> String:
	if g.venue == "home": return "Buffalo Field"
	if g.venue == "custom": return "a stadium of your own design"
	for c in g.CHOICES[0][2]:
		if c[0] == g.venue: return "the %s stadium" % String(c[1]).to_lower()
	return "Buffalo"

func _conditions() -> String:
	var when: String = {"day": "a bright afternoon", "dusk": "a dusk kickoff", "night": "a night under the lights"}[g.opts.time]
	if g._indoor(): return "Roof closed, so no weather to worry about on %s." % when
	var sky: String = {"clear": "not a cloud in the way", "partly": "some cloud about", "overcast": "a heavy grey sky", "rain": "steady rain", "snow": "snow coming down", "fog": "fog rolling across the field"}[g.opts.wx]
	return "It is %s, with %s." % [when, sky]

func _show_all(home: bool, away: bool) -> void:
	for p in g.offense: p.node.visible = home
	for p in g.defense: p.node.visible = away

func _put(p, at: Vector3, toward: Vector3) -> void:
	p.node.position = at
	p.node.rotation = Vector3(0, atan2(toward.x - at.x, toward.z - at.z), 0)
	p.clip = ""
	p.busy = 0.0

func _loop(p, clip: String, rate := 1.0, offset := -1.0) -> void:
	p.clip = ""
	p.play(clip, rate, 0.2)
	if offset >= 0.0: p.anim.seek(offset, true)

# run toward a spot; true once there
func _go(p, to: Vector3, speed: float, delta: float) -> bool:
	var d: Vector3 = to - p.node.position
	d.y = 0
	var dist := d.length()
	if dist < 0.2: return true
	p.node.position += d / dist * min(dist, speed * delta)
	p.node.rotation.y = lerp_angle(p.node.rotation.y, atan2(d.x, d.z), min(1.0, delta * 9.0))
	if speed > 4.0: p.play("run", clamp(speed / 6.0, 0.8, 1.3))
	else: p.play("jog", clamp(speed / 3.0, 0.8, 1.4))
	return false

func _camera(a: Vector3, b: Vector3, look_a: Vector3, look_b: Vector3, k: float, fov := 40.0) -> void:
	var e := smoothstep(0.0, 1.0, clampf(k, 0.0, 1.0))
	g.cam.position = a.lerp(b, e)
	g.cam.fov = fov
	g.cam.look_at(look_a.lerp(look_b, e))

func _enter(n: int) -> void:
	phase = n
	pt = 0.0
	said = -1
	mark = {}
	title.text = ""
	subtitle.text = ""
	cheer.stop()
	if coin: coin.visible = false
	if ref: ref.visible = false
	if smoke: smoke.emitting = false
	g.ball.visible = false
	match PHASES[n][0]:
		"open":
			title.text = "MIAMI  at  BUFFALO"
			subtitle.text = "GRIDIRON TONIGHT"
			_show_all(false, false)
		"warm": _enter_warm()
		"out_away": _enter_out(false)
		"out_home": _enter_out(true)
		"toss": _enter_toss()
		"kick": _enter_kick()

func _process(delta: float) -> void:
	if not on: return
	delta = min(delta, 0.05)
	pt += delta
	var length: float = PHASES[phase][1]
	var fin: float = 1.0 - clampf(pt / 0.45, 0.0, 1.0)
	var fout: float = clampf((pt - (length - 0.35)) / 0.35, 0.0, 1.0)
	fade.color.a = maxf(fin, fout)
	match PHASES[phase][0]:
		"open": _open()
		"warm": _warm(delta)
		"out_away": _out(false, delta)
		"out_home": _out(true, delta)
		"toss": _toss(delta)
		"kick": _kick(delta)
	g._weather_follow()
	if on and pt >= length:
		_next()

func _line(at: float, i: int, text: String) -> void:
	if pt >= at and said < i:
		said = i
		_say(text)

func _open() -> void:
	var a := -0.9 + pt * 0.11
	var from := Vector3(sin(a) * 96.0, 52.0 - pt * 2.2, -cos(a) * 112.0)
	_camera(from, from, Vector3(0, 4, 4), Vector3(0, 4, 4), 0.0, 48.0)
	_line(0.0, 0, "Good evening and welcome to %s, where Miami are in town to take on Buffalo." % _venue_name())
	_line(4.2, 1, _conditions() + " The teams are out on the field getting loose.")

# ---------------------------------------------------------------- warmups
func _enter_warm() -> void:
	_show_all(true, true)
	for team in [[g.offense, 1.0], [g.defense, -1.0]]:
		var list: Array = team[0]
		var s: float = team[1]
		for i in list.size():
			var p = list[i]
			var r: String = p.role
			var at := Vector3(-10.0 + (i % 4) * 4.5, 0, s * (27.0 + (i / 4) * 4.5))
			var job := "stretch"
			if r == "QB" or r == "S1": job = "throw"
			elif r == "WR1" or r == "S2": job = "catch"
			elif r.begins_with("WR") or r == "RB": job = "laps"
			elif r.begins_with("CB"): job = "shuffle"
			elif r.begins_with("LB"): job = "pedal"
			if job == "throw": at = Vector3(-6, 0, s * 12.0)
			if job == "catch": at = Vector3(9, 0, s * 17.0)
			if job == "laps": at = Vector3(-21.0 + i * 0.6, 0, s * (8.0 + (i % 3) * 3.0))
			if job == "shuffle": at = Vector3(14.0 + (3.0 if r == "CB2" else 0.0), 0, s * 34.0)
			_put(p, at, at + Vector3(0, 0, -s))
			mark[p] = {"job": job, "at": at, "s": s, "t": randf() * 1.5, "dir": 1.0, "mate": null}
			if job == "stretch":
				if r.begins_with("DL") or r in ["C", "LG", "RG", "LT", "RT"]: _loop(p, "set" if i % 2 == 0 else "ready", 1.0, randf() * 0.1)
				else: _loop(p, ["idle", "ready", "two"][i % 3], 1.0, randf() * 0.1)
			elif job == "catch": _loop(p, "idle")
		var passer = list.filter(func(p): return mark[p].job == "throw")[0]
		var hands = list.filter(func(p): return mark[p].job == "catch")[0]
		mark[passer].mate = hands
		passer.node.rotation.y = atan2(hands.pos().x - passer.pos().x, hands.pos().z - passer.pos().z)
		hands.node.rotation.y = passer.node.rotation.y + PI

func _warm(delta: float) -> void:
	var flying := false
	for p in mark:
		var m: Dictionary = mark[p]
		m.t += delta
		match m.job:
			"laps":
				if _go(p, m.at + Vector3(30.0 if m.dir > 0 else 0.0, 0, 0), 3.4, delta): m.dir = -m.dir
			"shuffle", "pedal":
				var axis := Vector3(3.5, 0, 0) if m.job == "shuffle" else Vector3(0, 0, 4.0 * m.s)
				var to: Vector3 = m.at + axis * (1.0 if m.dir > 0 else -1.0)
				var d: Vector3 = to - p.node.position
				if d.length() < 0.25: m.dir = -m.dir
				else: p.node.position += d.normalized() * 2.4 * delta
				if m.job == "shuffle":
					var rel := wrapf(atan2(d.x, d.z) - p.node.rotation.y, -PI, PI)
					p.play("sl" if rel > 0 else "sr", 1.0)
				else:
					p.play("back" if d.z * m.s > 0 else "jog", 1.0)
			"throw":
				var cycle := fmod(m.t, 3.0)
				if cycle < delta: p.act("pass", 1.0)
				var mate = m.mate
				var out := cycle - 0.77
				if out > 0.0 and out < 0.9:
					var a: Vector3 = p.pos() + Vector3(0, 1.9, 0)
					var b: Vector3 = mate.pos() + Vector3(0, 1.45, 0)
					var k := out / 0.9
					if m.s > 0 and pt < 6.0 or m.s < 0 and pt >= 6.0:
						g.ball.visible = true
						g.ball.position = a.lerp(b, k) + Vector3(0, 4.0 * k * (1.0 - k) * 1.6, 0)
						g.ball.rotation = Vector3(0, atan2(b.x - a.x, b.z - a.z), 0)
						flying = true
				if out >= 0.45 and out - delta < 0.45: mate.act("reach", 1.0)
			"catch":
				if p.anim.current_animation == "reach" and not p.anim.is_playing(): _loop(p, "idle")
	if not flying: g.ball.visible = false
	if pt < 6.0:
		_camera(Vector3(-17, 3.0, 3.0), Vector3(-10, 2.4, 6.0), Vector3(2, 1.2, 22), Vector3(2, 1.2, 20), pt / 6.0, 42.0)
	else:
		_camera(Vector3(19, 3.2, -4.0), Vector3(13, 2.6, -8.0), Vector3(-2, 1.2, -22), Vector3(-3, 1.2, -20), (pt - 6.0) / 6.0, 42.0)
	_line(0.2, 0, "Buffalo's passers are loosening up. The linemen are working through their stances.")
	_line(6.0, 1, "At the far end, the Miami backs are on their footwork. Not long now.")

# ---------------------------------------------------------------- tunnels
func _enter_out(home: bool) -> void:
	_show_all(home, true)
	var team: Array = g.offense if home else g.defense
	var s := 1.0 if home else -1.0
	var side := 1.0 if home else -1.0
	for i in team.size():
		var p = team[i]
		var lane := -1.3 if i % 2 == 0 else 1.3
		var at := Vector3(lane, 0, s * (66.0 + (i / 2) * 1.5))
		_put(p, at, Vector3(lane, 0, 0))
		_loop(p, "idle")
		var spot := Vector3(side * (SIDE_X + (i % 3) * 1.3), 0, s * (14.0 + i * 2.2))
		mark[p] = {"delay": 0.6 + i * 0.28, "way": [Vector3(lane * 2.0, 0, s * 52.0), spot], "leg": 0}
	if home:   # the visitors are already on their sideline
		for i in g.defense.size():
			var at := Vector3(-SIDE_X - (i % 3) * 1.3, 0, -(14.0 + i * 2.2))
			_put(g.defense[i], at, Vector3(0, 0, at.z))
			_loop(g.defense[i], "idle", 1.0, randf() * 3.0)
		smoke.position = Vector3(0, 0.3, 61.0)
		smoke.emitting = true
	cheer.volume_db = -2.0 if home else -12.0
	cheer.play()

func _out(home: bool, delta: float) -> void:
	var team: Array = g.offense if home else g.defense
	var s := 1.0 if home else -1.0
	for p in team:
		var m: Dictionary = mark[p]
		if pt < m.delay: continue
		if m.leg < m.way.size():
			if _go(p, m.way[m.leg], 8.0, delta):
				m.leg += 1
				if m.leg == m.way.size():
					p.node.rotation.y = atan2(-p.pos().x, 0.0)
					_loop(p, "cheer" if home else "idle", 1.0, randf() * 4.0)
	if home and pt > 3.0 and not cheer.playing: cheer.play()
	if pt < 5.5:
		_camera(Vector3(8.5, 2.2, s * 45.0), Vector3(5.0, 2.0, s * 47.0), Vector3(0, 1.8, s * 64.0), Vector3(0, 1.4, s * 56.0), pt / 5.5, 44.0)
	else:
		var side := 1.0 if home else -1.0
		_camera(Vector3(-side * 6.0, 7.0, s * 4.0), Vector3(-side * 2.0, 8.0, s * 1.0), Vector3(side * 16.0, 1.0, s * 28.0), Vector3(side * 20.0, 1.0, s * 26.0), (pt - 5.5) / 4.0, 42.0)
	if home:
		_line(0.2, 0, "And here is the noise! Out of the tunnel come your Buffalo Blizzard!")
		_line(5.5, 1, "The whole building is on its feet for the home side.")
	else:
		_line(0.2, 0, "First out of the tunnel, the visitors from Miami.")
		_line(5.5, 1, "A polite welcome, and that is being generous.")

# ---------------------------------------------------------------- coin toss
func _enter_toss() -> void:
	_show_all(true, true)
	var caps := [g.offense[9], g.offense[0], g.offense[6], g.defense[5], g.defense[9], g.defense[0]]
	for i in everyone.size():
		var p = everyone[i]
		if p in caps: continue
		var home: bool = p in g.offense
		var at := Vector3((SIDE_X + (i % 3) * 1.3) * (1.0 if home else -1.0), 0, (i % 11) * 2.4 - 12.0)
		_put(p, at, Vector3(0, 0, at.z))
		_loop(p, "idle", 1.0, randf() * 3.0)
	for i in 6:
		var home := i < 3
		var z := 1.7 if home else -1.7
		var at := Vector3([0.0, -1.3, 1.3][i % 3], 0, z)
		_put(caps[i], at, Vector3(at.x, 0, 0))
		_loop(caps[i], "idle", 1.0, randf() * 3.0)
	ref.visible = true
	ref.position = Vector3(-2.9, 0, 0)
	ref.rotation = Vector3(0, PI * 0.5, 0)
	ref_anim.play("idle")
	heads = randf() < 0.5
	call_heads = randf() < 0.5
	buf_wins = call_heads != heads   # Miami, the visitors, call it

func _toss(_delta: float) -> void:
	var flip := clampf((pt - 3.0) / 2.2, 0.0, 1.0)
	coin.visible = pt > 3.0
	coin.position = Vector3(-1.9, lerpf(1.3, 0.03, flip) + sin(flip * PI) * 1.9, 0)
	coin.rotation = Vector3(flip * TAU * 7.0 + (0.0 if heads else PI), 0, 0)
	_camera(Vector3(5.6, 2.5, -1.4), Vector3(4.4, 2.1, 1.0), Vector3(-1.2, 1.25, 0), Vector3(-1.2, 1.15, 0), pt / 11.0, 40.0)
	_line(0.2, 0, "The captains meet the referee at midfield. Miami are the visitors, so they call it.")
	_line(2.8, 1, "Miami call %s. The coin is in the air." % ("heads" if call_heads else "tails"))
	if pt > 5.4 and said < 2:
		said = 2
		var face := "heads" if heads else "tails"
		if buf_wins:
			_say("It is %s. Buffalo win the toss, and they want the football." % face)
			cheer.volume_db = -4.0
			cheer.play()
			for p in [g.offense[9], g.offense[0], g.offense[6]]: _loop(p, "cheer", 1.3)
		else:
			_say("It is %s. Miami win the toss and defer, so Buffalo will receive." % face)

# ---------------------------------------------------------------- opening kickoff
func _enter_kick() -> void:
	_show_all(true, true)
	for i in g.defense.size() - 1:   # Miami cover, on their own 35
		var x: float = -22.0 + i * 4.4 + (4.4 if i >= 5 else 0.0)
		_put(g.defense[i], Vector3(x, 0, 16.0), Vector3(x, 0, -60))
		_loop(g.defense[i], "ready", 1.0, randf() * 0.1)
		mark[g.defense[i]] = {"to": Vector3(x * 0.55, 0, -34.0 + randf() * 8.0)}
	var k = g.defense[10]
	_put(k, Vector3(-1.6, 0, 19.0), Vector3(0, 0, 14.6))
	_loop(k, "idle")
	for i in g.offense.size() - 1:   # Buffalo return team
		var at := Vector3(-18.0 + (i % 5) * 9.0, 0, 3.0 - (i / 5) * 15.0)
		_put(g.offense[i], at, at + Vector3(0, 0, 10))
		_loop(g.offense[i], "two", 1.0, randf() * 0.1)
	var back = g.offense[10]
	_put(back, Vector3(0, 0, -54.0), Vector3.ZERO)
	_loop(back, "ready")
	g.ball.visible = true
	g.ball.position = Vector3(0, 0.22, 15.0)
	g.ball.rotation = Vector3(PI * 0.5, 0, 0)

func _kick(delta: float) -> void:
	var k = g.defense[10]
	var back = g.offense[10]
	const RUN := 1.2     # the approach starts
	const HIT := 2.45    # boot meets ball
	const DOWN := 5.6    # ball arrives
	if pt > RUN and pt < HIT - 0.55:
		_go(k, Vector3(-0.45, 0, 16.0), 3.4, delta)
	if pt >= HIT - 0.55 and not mark.has("kicked"):
		mark["kicked"] = true
		k.node.rotation.y = PI
		k.act("kick", 1.0)
	if pt >= HIT:
		var u := clampf((pt - HIT) / (DOWN - HIT), 0.0, 1.0)
		g.ball.position = Vector3(0, 0.22, 15.0).lerp(Vector3(0, 1.25, -54.4), u) + Vector3(0, sin(u * PI) * 19.0, 0)
		g.ball.rotation = Vector3(PI * 0.5 - (pt - HIT) * 11.0, 0, 0) if u < 1.0 else Vector3.ZERO
		for p in mark:
			if p is String or p == k: continue
			if pt > HIT + 0.1: _go(p, mark[p].to, 6.6, delta)
		if pt > HIT + 0.8 and pt < DOWN - 0.2:
			for i in g.offense.size() - 1:
				var p = g.offense[i]
				var d: Vector3 = p.pos() + Vector3(0, 0, -6)
				if i < 5: _go(p, Vector3(p.pos().x, 0, -14.0), 4.5, delta)
				else: p.play("ready")
		if pt >= DOWN - 0.45 and not mark.has("caught"):
			mark["caught"] = true
			back.act("reach", 1.0)
		if pt >= DOWN:
			g.ball.position = back.pos() + Vector3(0.2, 1.15, 0.3)
	if pt < HIT + 0.25:
		_camera(Vector3(11, 3.0, 27), Vector3(9, 2.6, 23), Vector3(-0.5, 1.0, 15), Vector3(-0.5, 1.0, 15), pt / HIT, 42.0)
	else:
		var at: Vector3 = g.ball.position
		g.ball.scale = Vector3(1, 1, 1.7) * 2.0   # easier to follow in the air
		g.cam.position = Vector3(27.0, 11.0, -24.0)
		g.cam.fov = 58
		# tilt only part of the way up, so the field and stands stay in shot under the ball
		g.cam.look_at(Vector3(0, 1.0 + at.y * 0.45, clampf(at.z, -52.0, -12.0)))
	_line(0.0, 0, "Miami will kick it away, and we are ready for football.")
	_line(HIT, 1, "It is up, and it is deep!")
	_line(DOWN, 2, "Into the end zone. Touchback, and Buffalo start on their own 25.")

# ---------------------------------------------------------------- props
func _flat(c: Color, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = 0.4 if metal > 0 else 0.8
	return m

func _box(parent: Node3D, size: Vector3, at: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = _flat(c)
	mi.position = at
	parent.add_child(mi)

func _build_props() -> void:
	# the visitors' way in: a plain dark doorway behind their end zone (the home tunnel is part of the stadium)
	doorway = Node3D.new()
	add_child(doorway)
	for sx in [-3.4, 3.4]:
		_box(doorway, Vector3(0.6, 3.8, 5.0), Vector3(sx, 1.9, -67.5), Color("#20242c"))
	_box(doorway, Vector3(7.4, 0.7, 5.0), Vector3(0, 4.1, -67.5), Color("#20242c"))
	_box(doorway, Vector3(7.4, 3.8, 0.3), Vector3(0, 1.9, -75.0), Color("#05060a"))
	smoke = CPUParticles3D.new()
	smoke.amount = 60
	smoke.lifetime = 2.2
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(4.5, 0.2, 0.8)
	smoke.direction = Vector3(0, 1, -0.4)
	smoke.spread = 30.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.8
	smoke.gravity = Vector3(0, 0.3, 0)
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var grad := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 0.35))
	gr.set_color(1, Color(1, 1, 1, 0.0))
	grad.gradient = gr
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.5, 0.5)
	grad.fill_to = Vector2(0.5, 0.0)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = grad
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = sm
	smoke.mesh = q
	smoke.emitting = false
	add_child(smoke)
	coin = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.13
	c.bottom_radius = 0.13
	c.height = 0.025
	coin.mesh = c
	coin.material_override = _flat(Color("#e8b923"), 0.8)
	coin.visible = false
	add_child(coin)
	ref = g._make_referee()
	ref_anim = ref.find_children("*", "AnimationPlayer", true, false)[0]
	ref.visible = false
