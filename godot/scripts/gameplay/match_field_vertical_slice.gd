extends Node3D

const RulesEngine = preload("res://scripts/gameplay/football_rules_engine.gd")
const PlayerAppearance = preload("res://scripts/players/player_appearance.gd")
const HelmetEquipment = preload("res://scripts/players/player_helmet_equipment.gd")
const PLAYER_SCENE_PATH := "res://assets/characters/player.glb"

var _rules := RulesEngine.new()
var _match: Dictionary
var _status_label: Label
var _score_label: Label
var _down_label: Label
var _clock_label: Label
var _action_buttons: Array[Button] = []
var _player_instance_count: int = 0
var _helmet_instance_count: int = 0
var _helmet_speedflex_count: int = 0
var _helmet_f7_count: int = 0
var _team_kit_player_count: int = 0
var _team_kit_surface_count: int = 0


func _ready() -> void:
	_match = _rules.create_match("pro", "HOME", "AWAY", 15.0, 0)
	_build_field()
	_build_full_lineups()
	_build_hud()
	_refresh_hud()
	print("MATCH FIELD BUILD AUDIT: ", JSON.stringify({
		"field_length_yards": 100,
		"field_width_yards": 53.33,
		"end_zone_depth_yards": 10,
		"player_instances": _player_instance_count,
		"helmet_instances": _helmet_instance_count,
		"helmet_speedflex_instances": _helmet_speedflex_count,
		"helmet_f7_instances": _helmet_f7_count,
		"team_kit_players": _team_kit_player_count,
		"team_kit_surfaces": _team_kit_surface_count,
		"player_slots_per_side": 11,
		"rule_preset": "pro",
	}))
	call_deferred("_capture_review_screenshot")


func _build_field() -> void:
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.075, 0.25, 0.105)
	grass.roughness = 0.96
	var field := MeshInstance3D.new()
	var field_mesh := BoxMesh.new()
	field_mesh.size = Vector3(120.0, 0.25, 53.33)
	field.mesh = field_mesh
	field.material_override = grass
	field.position.y = -0.15
	add_child(field)

	var line_material := StandardMaterial3D.new()
	line_material.albedo_color = Color(0.91, 0.93, 0.84)
	line_material.roughness = 0.9
	for yard in range(0, 101, 5):
		var x := float(yard) - 50.0
		_add_box("YardLine_%d" % yard, Vector3(0.12, 0.015, 53.33), Vector3(x, 0.0, 0.0), line_material)
	for side in [-1.0, 1.0]:
		for yard in range(1, 100):
			var x := float(yard) - 50.0
			_add_box("Hash_%s_%d" % [str(side), yard], Vector3(0.1, 0.012, 0.55), Vector3(x, 0.012, side * 8.9), line_material)
		_add_box("Sideline_%s" % str(side), Vector3(120.0, 0.02, 0.18), Vector3(0.0, 0.015, side * 26.5), line_material)

	var end_zone_home := StandardMaterial3D.new()
	end_zone_home.albedo_color = Color(0.07, 0.13, 0.38)
	var end_zone_away := StandardMaterial3D.new()
	end_zone_away.albedo_color = Color(0.43, 0.08, 0.08)
	_add_box("HomeEndZone", Vector3(10.0, 0.03, 53.33), Vector3(-55.0, 0.01, 0.0), end_zone_home)
	_add_box("AwayEndZone", Vector3(10.0, 0.03, 53.33), Vector3(55.0, 0.01, 0.0), end_zone_away)

	var camera := Camera3D.new()
	camera.name = "MatchCamera"
	camera.position = Vector3(0.0, 83.0, 0.1)
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	camera.fov = 55.0
	camera.current = true
	add_child(camera)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -25.0, 0.0)
	light.light_energy = 0.72
	light.shadow_enabled = true
	add_child(light)

	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.04, 0.055)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.76, 0.82)
	environment.ambient_light_energy = 0.35
	environment_node.environment = environment
	add_child(environment_node)


func _build_full_lineups() -> void:
	if not ResourceLoader.exists(PLAYER_SCENE_PATH):
		push_warning("Original full-quality player GLB not staged; field geometry remains available.")
		return
	var packed := load(PLAYER_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Original player GLB could not be instantiated for the match field.")
		return
	var home_positions: Array[Vector2] = [
		Vector2(-1.5, -2.4), Vector2(-1.5, -1.2), Vector2(-1.5, 0.0),
		Vector2(-1.5, 1.2), Vector2(-1.5, 2.4), Vector2(-3.0, -4.0),
		Vector2(-3.0, 4.0), Vector2(-4.4, -6.0), Vector2(-4.4, 6.0),
		Vector2(-5.0, -2.0), Vector2(-5.0, 2.0),
	]
	var away_positions: Array[Vector2] = [
		Vector2(1.5, -2.4), Vector2(1.5, -1.2), Vector2(1.5, 0.0),
		Vector2(1.5, 1.2), Vector2(1.5, 2.4), Vector2(3.0, -4.0),
		Vector2(3.0, 4.0), Vector2(4.4, -6.0), Vector2(4.4, 6.0),
		Vector2(5.0, -2.0), Vector2(5.0, 2.0),
	]
	var index := 0
	for positions in [home_positions, away_positions]:
		for slot in positions:
			var actor := packed.instantiate() as Node3D
			actor.name = "Player_%s_%02d" % ["Home" if index < 11 else "Away", index % 11 + 1]
			actor.scale = Vector3.ONE * 0.009
			actor.position = Vector3(slot.x, 0.0, slot.y)
			if index >= 11:
				actor.rotation.y = PI
			add_child(actor)
			var is_home_side := index < 11
			var appearance_result: Dictionary = PlayerAppearance.apply_team_kit(actor, is_home_side)
			if bool(appearance_result.get("ok", false)):
				_team_kit_player_count += 1
				_team_kit_surface_count += (
					int(appearance_result.get("jersey_surfaces", 0))
					+ int(appearance_result.get("pants_surfaces", 0))
					+ int(appearance_result.get("body_texture_surfaces", 0))
				)
			else:
				push_error("Could not apply original player kit materials to %s: %s" % [actor.name, appearance_result.get("error", "unknown appearance error")])
			var side_id := "home" if index < 11 else "away"
			var player_id := "match.%s.player.%02d" % [side_id, index % 11 + 1]
			var default_helmet_id := "speedflex" if index < 11 else "f7"
			var default_shell_color := "#2457a6" if index < 11 else "#a82d3b"
			var default_helmet_options := HelmetEquipment.default_options(default_helmet_id, default_shell_color)
			var helmet_id := PlayerCustomization.get_or_create_helmet_id(player_id, default_helmet_id)
			var helmet_result: Dictionary = PlayerCustomization.apply_to_player(player_id, actor, default_helmet_options)
			if bool(helmet_result.get("ok", false)):
				_helmet_instance_count += 1
				if helmet_id == "speedflex":
					_helmet_speedflex_count += 1
				else:
					_helmet_f7_count += 1
			else:
				push_error("Could not attach the original %s helmet to %s: %s" % [String(helmet_id).capitalize(), actor.name, helmet_result.get("error", "unknown error")])
			_player_instance_count += 1
			index += 1
	if index != 22:
		push_error("Full match lineup must contain 22 original player model instances; got %d." % index)
	if _player_instance_count != 22:
		push_error("Full match field failed to instantiate all 22 player models.")
	# Persist newly assigned defaults once, after the full roster has been resolved.
	var save_result: Error = PlayerCustomization.save_equipment()
	if save_result != OK:
		push_error("Could not persist match roster equipment defaults: %s" % error_string(save_result))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 20)
	panel.custom_minimum_size = Vector2(520, 116)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)

	_score_label = Label.new()
	_score_label.add_theme_font_size_override("font_size", 25)
	column.add_child(_score_label)
	_down_label = Label.new()
	_down_label.add_theme_font_size_override("font_size", 17)
	column.add_child(_down_label)
	_clock_label = Label.new()
	_clock_label.add_theme_font_size_override("font_size", 16)
	column.add_child(_clock_label)

	var actions := HBoxContainer.new()
	actions.position = Vector2(24, 150)
	actions.add_theme_constant_override("separation", 8)
	layer.add_child(actions)
	_add_action_button(actions, "Snap", _on_snap)
	_add_action_button(actions, "Run +5", _on_run)
	_add_action_button(actions, "Incomplete", _on_incomplete)
	_add_action_button(actions, "Punt", _on_punt)

	var main_menu_button := Button.new()
	main_menu_button.text = "MAIN MENU"
	main_menu_button.position = Vector2(1410, 20)
	main_menu_button.custom_minimum_size = Vector2(166, 44)
	main_menu_button.pressed.connect(_on_main_menu)
	layer.add_child(main_menu_button)

	_status_label = Label.new()
	_status_label.position = Vector2(24, 205)
	_status_label.add_theme_font_size_override("font_size", 18)
	layer.add_child(_status_label)


func _add_action_button(parent: HBoxContainer, title: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(110, 42)
	button.pressed.connect(callback)
	parent.add_child(button)
	_action_buttons.append(button)


func _on_snap() -> void:
	var result: Dictionary = _rules.snap(_match)
	_set_status(String(result.get("message", "")))
	_refresh_hud()


func _on_run() -> void:
	if String(_match.get("phase", "")) != "live":
		_set_status("Snap the ball before resolving a play.")
		return
	var offense := int(_match["possession"])
	var destination := float(_match["line_of_scrimmage"]) + (5.0 * (1.0 if offense == 0 else -1.0))
	var result: Dictionary = _rules.finish_play(_match, {"kind": "run", "yard_line": destination})
	_set_status(String(result.get("message", "")))
	_refresh_hud()


func _on_incomplete() -> void:
	if String(_match.get("phase", "")) != "live":
		_set_status("Snap the ball before resolving a play.")
		return
	var result: Dictionary = _rules.finish_play(_match, {"kind": "incomplete"})
	_set_status(String(result.get("message", "")))
	_refresh_hud()


func _on_punt() -> void:
	if String(_match.get("phase", "")) != "live":
		_set_status("Snap the ball before resolving a play.")
		return
	var offense := int(_match["possession"])
	var destination := float(_match["line_of_scrimmage"]) + (32.0 * (1.0 if offense == 0 else -1.0))
	var result: Dictionary = _rules.finish_play(_match, {"kind": "punt", "return_yard": destination})
	_set_status(String(result.get("message", "")))
	_refresh_hud()


func _refresh_hud() -> void:
	if _score_label == null:
		return
	var score: Array = _match["score"]
	_score_label.text = "%s  %d  —  %d  %s" % [
		_match["teams"][0]["name"], int(score[0]), int(score[1]), _match["teams"][1]["name"]
	]
	_down_label.text = "Q%d  |  %d & %.0f  |  Ball on %s %d" % [
		int(_match["period"]), int(_match["down"]), float(_match["yards_to_go"]),
		"HOME" if int(_match["possession"]) == 0 else "AWAY",
		roundi(float(_match["line_of_scrimmage"]) if int(_match["possession"]) == 0 else 100.0 - float(_match["line_of_scrimmage"])),
	]
	var remaining := maxi(0, int(ceil(float(_match.get("clock_seconds", 900.0)))))
	_clock_label.text = "%02d:%02d  |  PRO RULES  |  FULL 22-PLAYER LINEUP" % [remaining / 60, remaining % 60]
	_status_label.text = String(_match.get("last_message", "Match ready"))
	for button in _action_buttons:
		button.disabled = bool(_match.get("match_over", false))


func _set_status(message: String) -> void:
	if _status_label != null:
		_status_label.text = message


func _add_box(label: String, size: Vector3, position: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = label
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.position = position
	add_child(mesh_instance)


func _capture_review_screenshot() -> void:
	if DisplayServer.get_name() == "headless":
		print("MATCH FIELD SCREENSHOT SKIPPED: the headless display server has no rendering surface.")
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var directory := OS.get_environment("GL_SCREENSHOT_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(directory)

	# Keep the field-wide capture for scale and roster-count review.
	var viewport_texture := get_viewport().get_texture()
	if viewport_texture == null:
		print("MATCH FIELD SCREENSHOT SKIPPED: headless viewport has no render texture.")
		return
	var image := viewport_texture.get_image()
	if image == null or image.is_empty():
		print("MATCH FIELD SCREENSHOT SKIPPED: viewport returned no image data.")
		return
	if not image.is_empty():
		var overview_path := directory.path_join("match_field_vertical_slice.png")
		image.save_png(overview_path)
		print("MATCH FIELD OVERVIEW SCREENSHOT SAVED: ", overview_path)

	# Add a second camera pass so the original player rigs and both helmet
	# families can be visually inspected without removing anyone from the 22.
	var camera := get_node_or_null("MatchCamera") as Camera3D
	if camera == null:
		push_error("Match camera missing during close-up visual capture.")
		return
	# A lower, tighter sideline angle makes individual full-quality players
	# legible while retaining the complete 22-player formation in frame.
	camera.position = Vector3(0.0, 11.5, 13.5)
	camera.look_at(Vector3(0.0, 0.65, 0.0), Vector3.UP)
	camera.fov = 38.0
	await get_tree().process_frame
	await get_tree().process_frame
	image = get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		var formation_path := directory.path_join("match_formation_closeup.png")
		image.save_png(formation_path)
		print("MATCH FORMATION CLOSE-UP SCREENSHOT SAVED: ", formation_path)


func _on_main_menu() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not return to the main menu: %s" % error_string(error))
