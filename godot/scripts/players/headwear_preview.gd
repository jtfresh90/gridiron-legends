extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")
const HeadwearEquipment = preload("res://scripts/players/headwear_equipment.gd")

const ACTORS: Array[Dictionary] = [
	{
		"name": "RefereeEric",
		"model": "res://assets/commentators/rp_eric.glb",
		"diffuse": "res://assets/commentators/rp_eric_dif.jpg",
		"color": Color("#f2f2f2"),
	},
	{
		"name": "CoachManuel",
		"model": "res://assets/characters/sideline/manuel.glb",
		"diffuse": "res://assets/characters/sideline/manuel_dif.jpg",
		"color": Color("#1d2e49"),
	},
]

var _failures: Array[String] = []


func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	for actor_index in range(ACTORS.size()):
		_add_renderpeople_cap(ACTORS[actor_index], actor_index)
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


func _add_renderpeople_cap(actor_data: Dictionary, actor_index: int) -> void:
	var actor_name := String(actor_data["name"])
	var model_path := String(actor_data["model"])
	if not ResourceLoader.exists(model_path):
		_failures.append("%s: original Renderpeople model is missing: %s" % [actor_name, model_path])
		return
	var packed := load(model_path) as PackedScene
	if packed == null:
		_failures.append("%s: Godot could not import the original Renderpeople model." % actor_name)
		return

	var actor := packed.instantiate() as Node3D
	if actor == null:
		_failures.append("%s: original Renderpeople scene root is not Node3D." % actor_name)
		return
	actor.name = actor_name
	actor.scale = Vector3.ONE * 0.009
	actor.position = Vector3.ZERO
	add_child(actor)

	var orientation_audit := PreviewFraming.orient_renderpeople_actor(actor)
	if orientation_audit.is_empty():
		_failures.append("%s: original Renderpeople orientation could not be derived." % actor_name)
		return

	var actor_bounds := _actor_world_bounds(actor)
	if actor_bounds.size.length_squared() < 0.000001:
		_failures.append("%s: original Renderpeople mesh bounds are empty." % actor_name)
		return
	var target_x := -0.62 if actor_index == 0 else 0.62
	actor.position.x += target_x - actor_bounds.get_center().x
	actor.position.y -= actor_bounds.position.y
	actor.force_update_transform()

	var diffuse_path := String(actor_data["diffuse"])
	var diffuse := load(diffuse_path) as Texture2D if ResourceLoader.exists(diffuse_path) else null
	if diffuse == null:
		_failures.append("%s: original diffuse texture is missing." % actor_name)
	else:
		for mesh_variant in actor.find_children("*", "MeshInstance3D", true, false):
			var mesh := mesh_variant as MeshInstance3D
			if mesh == null or mesh.mesh == null:
				continue
			for surface_index in range(mesh.mesh.get_surface_count()):
				var source_material := mesh.get_active_material(surface_index)
				var material := StandardMaterial3D.new()
				if source_material is StandardMaterial3D:
					material = (source_material as StandardMaterial3D).duplicate() as StandardMaterial3D
				material.albedo_texture = diffuse
				mesh.set_surface_override_material(surface_index, material)

	var result: Dictionary = HeadwearEquipment.attach_cap(actor, actor_data["color"])
	if not bool(result.get("ok", false)):
		_failures.append("%s: %s" % [actor_name, result.get("error", "cap attachment failed")])
		return

	var skeleton := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton.force_update_all_bone_transforms()
	var head_index := int(result["bone_index"])
	var head_position := skeleton.global_transform * skeleton.get_bone_global_pose(head_index).origin
	var cap_root := result["cap"] as Node3D
	var cap_bounds := AABB()
	var has_bounds := false
	for mesh_variant in cap_root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_variant as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var local_bounds := mesh.get_aabb()
		for corner_index in range(8):
			var point := mesh.global_transform * local_bounds.get_endpoint(corner_index)
			if not has_bounds:
				cap_bounds = AABB(point, Vector3.ZERO)
				has_bounds = true
			else:
				cap_bounds = cap_bounds.expand(point)
	if not has_bounds:
		_failures.append("%s: original cap has no measurable bounds." % actor_name)
		return

	var head_to_cap_center := cap_bounds.get_center().distance_to(head_position)
	var closest_point := Vector3(
		clampf(head_position.x, cap_bounds.position.x, cap_bounds.end.x),
		clampf(head_position.y, cap_bounds.position.y, cap_bounds.end.y),
		clampf(head_position.z, cap_bounds.position.z, cap_bounds.end.z)
	)
	var head_outside_cap_bounds: float = closest_point.distance_to(head_position)
	print("HEADWEAR FIT %s: %s" % [actor_name, JSON.stringify({
		"head_bone": result["bone"],
		"head_to_cap_center_m": head_to_cap_center,
		"head_outside_cap_bounds_m": head_outside_cap_bounds,
		"mesh_nodes": result["mesh_nodes"],
		"triangles": result["triangles"],
		"renderpeople_height": orientation_audit.get("height", 0.0),
	})])
	if head_outside_cap_bounds > 0.14:
		_failures.append("%s: cap bounding volume misses the head bone by %.3f m." % [actor_name, head_outside_cap_bounds])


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
	light.light_energy = 0.56
	light.shadow_enabled = true
	add_child(light)

	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.55, -5.8)
	camera.fov = 38.0
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.92, 0.0), Vector3.UP)


func _build_labels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "GRIDIRON LEGENDS  |  ORIGINAL RENDERPEOPLE HEADWEAR FIT"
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
	right.text = "COACH  /  NAVY CAP"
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


func _actor_world_bounds(actor: Node3D) -> AABB:
	var bounds := AABB()
	var has_bounds := false
	for mesh_variant in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_variant as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var local_bounds := mesh.get_aabb()
		for corner_index in range(8):
			var point := mesh.global_transform * local_bounds.get_endpoint(corner_index)
			if not has_bounds:
				bounds = AABB(point, Vector3.ZERO)
				has_bounds = true
			else:
				bounds = bounds.expand(point)
	return bounds
