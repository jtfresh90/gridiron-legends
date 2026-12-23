extends RefCounted

static func setup_preview_environment(root: Node3D) -> void:
	var environment_node := WorldEnvironment.new()
	environment_node.name = "PreviewWorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.018, 0.028, 0.047, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.48, 0.53, 0.62, 1.0)
	environment.ambient_light_energy = 0.85
	environment_node.environment = environment
	root.add_child(environment_node)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "PreviewFillLight"
	fill_light.rotation_degrees = Vector3(-22.0, 145.0, 0.0)
	fill_light.light_color = Color(0.72, 0.81, 1.0, 1.0)
	fill_light.light_energy = 0.55
	fill_light.shadow_enabled = false
	root.add_child(fill_light)


static func frame_camera(root: Node3D, margin: float = 1.35) -> Dictionary:
	var camera := root.find_child("Camera3D", true, false) as Camera3D
	if camera == null:
		push_warning("Preview framing: scene has no Camera3D.")
		return {}

	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var has_bounds := false
	var bounds := AABB()
	for mesh_variant in meshes:
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var local_bounds := mesh_instance.get_aabb()
		for corner_index in range(8):
			var world_point := mesh_instance.global_transform * local_bounds.get_endpoint(corner_index)
			if not has_bounds:
				bounds = AABB(world_point, Vector3.ZERO)
				has_bounds = true
			else:
				bounds = bounds.expand(world_point)

	if not has_bounds or bounds.size.length_squared() < 0.000001:
		push_warning("Preview framing: no usable mesh bounds were found.")
		return {}

	var viewport_size := root.get_viewport().get_visible_rect().size
	var aspect := maxf(viewport_size.x / maxf(viewport_size.y, 1.0), 0.1)
	var vertical_fov := deg_to_rad(camera.fov)
	var horizontal_fov := 2.0 * atan(tan(vertical_fov * 0.5) * aspect)
	var vertical_distance := bounds.size.y * 0.5 / maxf(tan(vertical_fov * 0.5), 0.01)
	var horizontal_distance := bounds.size.x * 0.5 / maxf(tan(horizontal_fov * 0.5), 0.01)
	var depth_distance := bounds.size.z * 0.55
	var distance := maxf(maxf(vertical_distance, horizontal_distance), depth_distance) * margin
	distance = maxf(distance, 0.25)

	var target := bounds.get_center()
	camera.position = target + Vector3(0.0, bounds.size.y * 0.06, distance + bounds.size.z * 0.15)
	camera.look_at(target, Vector3.UP)
	camera.near = maxf(0.02, distance * 0.0005)
	camera.far = maxf(1000.0, distance * 40.0)

	var summary := {
		"mesh_count": meshes.size(),
		"bounds_center": target,
		"bounds_size": bounds.size,
		"camera_position": camera.position,
		"camera_distance": distance,
	}
	print("PREVIEW CAMERA FRAME: ", JSON.stringify(summary))
	return summary
