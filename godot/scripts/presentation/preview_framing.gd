extends RefCounted

static func setup_preview_environment(root: Node3D) -> void:
	var environment_node := WorldEnvironment.new()
	environment_node.name = "PreviewWorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.025, 0.034, 0.052, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.59, 0.66, 1.0)
	environment.ambient_light_energy = 0.16
	environment_node.environment = environment
	root.add_child(environment_node)

	# Preview scenes also define their own key light. Keep that key, but avoid
	# washing out the photo textures with an excessive ambient + fill stack.
	var existing_lights := root.find_children("*", "DirectionalLight3D", true, false)
	for light_variant in existing_lights:
		var key_light := light_variant as DirectionalLight3D
		if key_light != null:
			key_light.light_energy = minf(key_light.light_energy, 0.56)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "PreviewFillLight"
	fill_light.rotation_degrees = Vector3(-22.0, 145.0, 0.0)
	fill_light.light_color = Color(0.78, 0.84, 0.95, 1.0)
	fill_light.light_energy = 0.10
	fill_light.shadow_enabled = false
	root.add_child(fill_light)


# Matches the legacy Renderpeople prepRP coordinate conversion: infer the
# source model's up and lateral directions from head, feet, and upper arms,
# rotate it into the game's Y-up player-facing basis, and put the feet on Y=0.
static func orient_renderpeople_actor(model_root: Node3D) -> Dictionary:
	var skeleton_nodes := model_root.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		push_warning("Renderpeople orientation: no Skeleton3D found for " + model_root.name)
		return {}
	var skeleton := skeleton_nodes[0] as Skeleton3D
	if skeleton == null:
		return {}

	var head_index := skeleton.find_bone("head")
	var left_foot_index := skeleton.find_bone("foot_l")
	var right_foot_index := skeleton.find_bone("foot_r")
	var left_arm_index := skeleton.find_bone("upperarm_l")
	var right_arm_index := skeleton.find_bone("upperarm_r")
	if head_index < 0 or left_foot_index < 0 or right_foot_index < 0 or left_arm_index < 0 or right_arm_index < 0:
		push_warning("Renderpeople orientation: required reference bones missing for " + model_root.name)
		return {}

	skeleton.force_update_all_bone_transforms()
	var root_inverse := model_root.global_transform.affine_inverse()
	var skeleton_transform := skeleton.global_transform
	var head_position := root_inverse * (skeleton_transform * skeleton.get_bone_global_pose(head_index).origin)
	var left_foot := root_inverse * (skeleton_transform * skeleton.get_bone_global_pose(left_foot_index).origin)
	var right_foot := root_inverse * (skeleton_transform * skeleton.get_bone_global_pose(right_foot_index).origin)
	var left_arm := root_inverse * (skeleton_transform * skeleton.get_bone_global_pose(left_arm_index).origin)
	var right_arm := root_inverse * (skeleton_transform * skeleton.get_bone_global_pose(right_arm_index).origin)

	var feet_center := (left_foot + right_foot) * 0.5
	var up := (head_position - feet_center).normalized()
	var lateral := left_arm - right_arm
	lateral -= up * lateral.dot(up)
	if up.length_squared() < 0.9 or lateral.length_squared() < 0.0001:
		push_warning("Renderpeople orientation: degenerate reference axes for " + model_root.name)
		return {}

	lateral = lateral.normalized()
	var forward := lateral.cross(up).normalized()
	var right := up.cross(forward).normalized()
	if forward.length_squared() < 0.9 or right.length_squared() < 0.9:
		push_warning("Renderpeople orientation: could not build a stable basis for " + model_root.name)
		return {}

	var orientation := Basis(right, up, forward).get_rotation_quaternion().inverse()
	orientation = Quaternion(Vector3.UP, PI) * orientation

	var lowest_y := 1.0e20
	var highest_y := -1.0e20
	for bone_index in range(skeleton.get_bone_count()):
		var bone_position := root_inverse * (
			skeleton_transform * skeleton.get_bone_global_pose(bone_index).origin
		)
		var oriented_position := orientation * bone_position
		lowest_y = minf(lowest_y, oriented_position.y)
		highest_y = maxf(highest_y, oriented_position.y)

	model_root.quaternion = orientation * model_root.quaternion
	model_root.position.y -= lowest_y
	model_root.force_update_transform()

	var summary := {
		"bone_count": skeleton.get_bone_count(),
		"height": highest_y - lowest_y,
		"floor_offset": -lowest_y,
		"up": up,
		"forward": forward,
	}
	print("RENDERPEOPLE MODEL ORIENTATION %s: %s" % [model_root.name, JSON.stringify(summary)])
	return summary


static func frame_camera(root: Node3D, margin: float = 1.35, camera_side: float = 1.0) -> Dictionary:
	var camera := root.find_child("Camera3D", true, false) as Camera3D
	if camera == null:
		push_warning("Preview framing: scene has no Camera3D.")
		return {}

	root.force_update_transform()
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

	# Skinned MeshInstance3D.get_aabb() can report the bind-pose box rather than
	# the live deformed character. Include the actual Skeleton3D global bone
	# positions so cameras frame people by their animated rig, not stale mesh bounds.
	var skeleton_nodes := root.find_children("*", "Skeleton3D", true, false)
	var skeleton_bone_count := 0
	for skeleton_variant in skeleton_nodes:
		var skeleton := skeleton_variant as Skeleton3D
		if skeleton == null:
			continue
		skeleton.force_update_all_bone_transforms()
		for bone_index in range(skeleton.get_bone_count()):
			var bone_transform: Transform3D = (
				skeleton.global_transform
				* skeleton.get_bone_global_pose(bone_index)
			)
			var world_position: Vector3 = bone_transform.origin
			var bone_extent: Vector3 = Vector3(6.0, 7.0, 6.0)
			var bone_offsets: Array[Vector3] = [
				Vector3(-bone_extent.x, -bone_extent.y, -bone_extent.z),
				Vector3(bone_extent.x, bone_extent.y, bone_extent.z),
			]
			for offset: Vector3 in bone_offsets:
				var bone_corner: Vector3 = world_position + offset
				if not has_bounds:
					bounds = AABB(bone_corner, Vector3.ZERO)
					has_bounds = true
				else:
					bounds = bounds.expand(bone_corner)
			skeleton_bone_count += 1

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
	var side: float = -1.0 if camera_side < 0.0 else 1.0
	camera.position = target + Vector3(0.0, bounds.size.y * 0.06, (distance + bounds.size.z * 0.15) * side)
	camera.look_at(target, Vector3.UP)
	camera.near = maxf(0.02, distance * 0.0005)
	camera.far = maxf(1000.0, distance * 40.0)

	var summary := {
		"mesh_count": meshes.size(),
		"skeleton_count": skeleton_nodes.size(),
		"skeleton_bone_count": skeleton_bone_count,
		"bounds_center": target,
		"bounds_size": bounds.size,
		"camera_position": camera.position,
		"camera_side": side,
		"camera_distance": distance,
	}
	print("PREVIEW CAMERA FRAME: ", JSON.stringify(summary))
	return summary
