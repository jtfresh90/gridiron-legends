extends Node3D

const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")
const HeadwearEquipment = preload("res://scripts/players/headwear_equipment.gd")
const PLAYER_MODEL_PATH := "res://assets/characters/player.glb"

var _failures: Array[String] = []


func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	var packed := load(PLAYER_MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Could not load the original full-quality player for the headwear preview.")
		get_tree().quit(1)
		return

	_add_cap_player(packed, "RefereeWhiteCap", Vector3(-0.8, 0.0, 0.0), Color("#f2f2f2"))
	_add_cap_player(packed, "StaffNavyCap", Vector3(0.8, 0.0, 0.0), Color("#1d2e49"))
	_build_environment()
	_build_labels()
	await get_tree().process_frame
	await get_tree().process_frame
	if not _failures.is_empty():
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)
		return
	_capture_screenshot()


func _add_cap_player(packed: PackedScene, actor_name: String, actor_position: Vector3, color: Color) -> void:
	var actor := packed.instantiate() as Node3D
	if actor == null:
		_failures.append("%s: original player scene root is not Node3D." % actor_name)
		return
	actor.name = actor_name
	actor.scale = Vector3.ONE * 0.009
	actor.position = actor_position
	add_child(actor)
	var embedded_headgear := actor.find_child("covers", true, false)
	if embedded_headgear is VisualInstance3D:
		(embedded_headgear as VisualInstance3D).visible = false
	var result: Dictionary = HeadwearEquipment.attach_cap(actor, color)
	if not bool(result.get("ok", false)):
		_failures.append("%s: %s" % [actor_name, result.get("error", "cap attachment failed")])
		return

	var skeleton := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head_index := skeleton.find_bone(HeadwearEquipment.PLAYER_HEAD_BONE)
	var head_position := skeleton.global_transform * skeleton.get_bone_global_pose(head_index).origin
	var cap_root := result["cap"] as Node3D
	var cap_bounds := AABB()
	var has_bounds := false
	for mesh_variant in cap_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var bounds := mesh_instance.get_aabb()
		for corner_index in range(8):
			var world_point := mesh_instance.global_transform * bounds.get_endpoint(corner_index)
			if not has_bounds:
				cap_bounds = AABB(world_point, Vector3.ZERO)
				has_bounds = true
			else:
				cap_bounds = cap_bounds.expand(world_point)
	if not has_bounds:
		_failures.append("%s: cap has no measurable bounds." % actor_name)
		return
	var fit_error := cap_bounds.get_center().distance_to(head_position)
	if fit_error > 0.32:
		_failures.append("%s: cap is not seated on the head (fit error %.3f m)." % [actor_name, fit_error])
	print("HEADWEAR FIT %s: %s" % [actor_name, JSON.stringify({
		"mesh_nodes": result["mesh_nodes"],
		"triangles": result["triangles"],
		"fit_error_m": fit_error,
		"head_bone": result["bone"],
	})])


func _build_environment() -> void:
	var floor := MeshInstance3D.new()
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(8.0, 0.12, 5.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#1b2633")
	floor_material.roughness = 0.96
	floor.material_override = floor_material
	floor.position.y = -0.12
	add_child(floor)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-34.0, -24.0, 0.0)
	light.light_energy = 1.25
	light.shadow_enabled = true
	add_child(light)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.9, 5.8)
	camera.look_at(Vector3(0.0, 0.88, 0.0), Vector3.UP)
	camera.fov = 35.0
	camera.current = true
	add_child(camera)


func _build_labels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "GRIDIRON LEGENDS  |  ORIGINAL FAB HEADWEAR FIT"
	title.position = Vector2(28.0, 18.0)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#f4f0e6"))
	layer.add_child(title)
	var left := Label.new()
	left.text = "REFEREE  /  WHITE CAP"
	left.position = Vector2(300.0, 820.0)
	left.size = Vector2(420.0, 44.0)
	left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_theme_font_size_override("font_size", 24)
	left.add_theme_color_override("font_color", Color("#f4f0e6"))
	layer.add_child(left)
	var right := Label.new()
	right.text = "SIDELINE STAFF  /  NAVY CAP"
	right.position = Vector2(880.0, 820.0)
	right.size = Vector2(480.0, 44.0)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_theme_font_size_override("font_size", 24)
	right.add_theme_color_override("font_color", Color("#f4f0e6"))
	layer.add_child(right)


func _capture_screenshot() -> void:
	var directory := OS.get_environment("GL_SCREENSHOT_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(directory)
	var image := get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		var path := directory.path_join("headwear_models.png")
		var error := image.save_png(path)
		if error == OK:
			print("HEADWEAR PREVIEW SCREENSHOT SAVED: ", path)
		else:
			push_error("Could not save headwear preview screenshot: %s" % error_string(error))
