extends Node3D

const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")
const HelmetEquipment = preload("res://scripts/players/player_helmet_equipment.gd")
const PlayerAppearance = preload("res://scripts/players/player_appearance.gd")

const PLAYER_MODEL_PATH := "res://assets/characters/player.glb"
const PLAYER_DISPLAY_SCALE := 1.0

var _failures: Array[String] = []
var _result_rows: Array[Dictionary] = []


func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	var player_scene := ResourceLoader.load(PLAYER_MODEL_PATH) as PackedScene
	if player_scene == null:
		push_error("Could not load the original full-quality player GLB for the helmet preview.")
		get_tree().quit(1)
		return

	_add_equipped_player(player_scene, "speedflex", "SpeedFlexPlayer", Vector3(-52.0, 0.0, 0.0))
	_add_equipped_player(player_scene, "f7", "F7Player", Vector3(52.0, 0.0, 0.0))
	_build_labels()

	await get_tree().process_frame
	for row_index in range(_result_rows.size()):
		var row: Dictionary = _result_rows[row_index]
		var actor := row["player"] as Node3D
		var skeleton_nodes := actor.find_children("*", "Skeleton3D", true, false)
		for skeleton_variant in skeleton_nodes:
			var skeleton := skeleton_variant as Skeleton3D
			if skeleton != null:
				skeleton.force_update_all_bone_transforms()
		var audit := _audit_equipment(actor, String(row["helmet_id"]), row.get("fit_alignment", {}))
		var pose_audit := await _audit_head_pose_follow(actor, String(row["helmet_id"]))
		audit["animated_head_pose"] = pose_audit
		if not bool(pose_audit.get("ok", false)):
			_failures.append("%s: helmet did not remain rigidly seated on the animated head bone (%s)." % [row["helmet_id"], pose_audit.get("error", "pose-follow check failed")])
		audit["player"] = actor
		_result_rows[row_index] = audit

	PreviewFraming.frame_camera(self, 1.35)
	await get_tree().process_frame
	await get_tree().process_frame
	_print_audit()
	_capture_review_screenshot()

	if not _failures.is_empty():
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)


func _add_equipped_player(player_scene: PackedScene, helmet_id: String, actor_name: String, actor_position: Vector3) -> void:
	var actor := player_scene.instantiate() as Node3D
	if actor == null:
		_failures.append("%s: original player scene root is not Node3D." % actor_name)
		return
	actor.name = actor_name
	actor.position = actor_position
	actor.scale = Vector3.ONE * PLAYER_DISPLAY_SCALE
	add_child(actor)
	var kit_result: Dictionary = PlayerAppearance.apply_team_kit(actor, helmet_id == "speedflex")
	if not bool(kit_result.get("ok", false)):
		_failures.append("%s: original team kit could not be applied: %s" % [actor_name, kit_result.get("error", "unknown kit error")])

	var team_shell_color := "#2457a6" if helmet_id == "speedflex" else "#a82d3b"
	var helmet_options := HelmetEquipment.default_options(helmet_id, team_shell_color)
	var attach_result: Dictionary = HelmetEquipment.attach_to_player(actor, helmet_id, helmet_options)
	if not bool(attach_result.get("ok", false)):
		_failures.append("%s: %s" % [actor_name, attach_result.get("error", "helmet attach failed")])
		actor.queue_free()
		return

	var appearance: Dictionary = attach_result.get("appearance", {})
	var shell_count := int(appearance.get("shell_surfaces", 0))
	var facemask_count := int(appearance.get("facemask_surfaces", 0))
	if shell_count <= 0:
		_failures.append("%s: original FBX shell material surfaces were not classified." % helmet_id)
	if facemask_count <= 0:
		_failures.append("%s: original FBX facemask material surfaces were not classified." % helmet_id)
	_result_rows.append({
		"helmet_id": helmet_id,
		"player": actor,
		"appearance": appearance,
		"fit_alignment": attach_result.get("fit_alignment", {}),
	})


func _audit_equipment(player: Node3D, helmet_id: String, fit_alignment: Dictionary) -> Dictionary:
	var skeleton_nodes := player.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		return {"helmet_id": helmet_id, "ok": false, "error": "No player skeleton after instantiation."}
	var skeleton := skeleton_nodes[0] as Skeleton3D
	var head_index := skeleton.find_bone(HelmetEquipment.HEAD_BONE_NAME)
	var head_top_index := skeleton.find_bone("mixamorigHeadTop_End")
	var attachment := skeleton.get_node_or_null(HelmetEquipment.ATTACHMENT_NAME) as BoneAttachment3D
	if head_index < 0 or attachment == null:
		return {"helmet_id": helmet_id, "ok": false, "error": "Head bone attachment was not created."}

	var helmet_root := attachment.get_node_or_null(HelmetEquipment.MODEL_NODE_NAME)
	if helmet_root == null:
		return {"helmet_id": helmet_id, "ok": false, "error": "Helmet model node is missing."}

	var mesh_nodes := helmet_root.find_children("*", "MeshInstance3D", true, false)
	var mesh_count := 0
	var surface_count := 0
	var material_surface_count := 0
	var combined_bounds := AABB()
	var has_bounds := false
	var player_inverse := player.global_transform.affine_inverse()
	for mesh_variant in mesh_nodes:
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		mesh_count += 1
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			surface_count += 1
			if mesh_instance.get_active_material(surface_index) != null:
				material_surface_count += 1
		var local_bounds := mesh_instance.get_aabb()
		for corner_index in range(8):
			var point := player_inverse * mesh_instance.global_transform * local_bounds.get_endpoint(corner_index)
			if not has_bounds:
				combined_bounds = AABB(point, Vector3.ZERO)
				has_bounds = true
			else:
				combined_bounds = combined_bounds.expand(point)

	var bounds_size := combined_bounds.size if has_bounds else Vector3.ZERO
	var skeleton_to_player := player_inverse * skeleton.global_transform
	var head_bone_position := skeleton_to_player * skeleton.get_bone_global_pose(head_index).origin
	var head_top_position := Vector3.ZERO
	var head_center_position := head_bone_position
	if head_top_index >= 0:
		head_top_position = skeleton_to_player * skeleton.get_bone_global_pose(head_top_index).origin
		head_center_position = head_bone_position.lerp(head_top_position, 0.5)

	var shell_center_player_local := Vector3.ZERO
	var shell_part_found := false
	for mesh_variant in mesh_nodes:
		var part := mesh_variant as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		if not part.name.to_lower().contains("playerhelmetshell"):
			continue
		var part_bounds := part.get_aabb()
		var part_points: Array[Vector3] = []
		for corner_index in range(8):
			part_points.append(player_inverse * part.global_transform * part_bounds.get_endpoint(corner_index))
		var part_box := _bounds_from_points(part_points)
		shell_center_player_local = part_box.get_center()
		shell_part_found = true

	var fit_error := 999999.0
	if head_top_index >= 0 and has_bounds:
		fit_error = combined_bounds.get_center().distance_to(head_center_position)
	var shell_center_error := 999999.0
	if shell_part_found:
		shell_center_error = shell_center_player_local.distance_to(head_center_position)
	var embedded_headgear := player.find_child("covers", true, false)
	var embedded_headgear_hidden := (
		embedded_headgear is VisualInstance3D
		and not (embedded_headgear as VisualInstance3D).visible
	)
	var chin_contact_error := float(fit_alignment.get("chin_contact_error", 999999.0))
	var chin_rest_gap := float(fit_alignment.get("chin_rest_gap", -999999.0))
	var chin_lateral_error := float(fit_alignment.get("chin_lateral_error", 999999.0))
	var chin_vertex_count := int(fit_alignment.get("chin_vertex_count", 0))
	var chin_cup_mesh := String(fit_alignment.get("chin_cup_mesh", ""))
	var chin_fit_valid := (
		chin_contact_error < 0.05
		and absf(chin_rest_gap - 0.8) < 0.05
		and chin_lateral_error < 1.0
		and chin_vertex_count > 0
		and not chin_cup_mesh.is_empty()
	)
	var valid_geometry := (
		mesh_count > 0
		and surface_count > 0
		and material_surface_count == surface_count
		and has_bounds
		and bounds_size.length_squared() > 0.000001
		and embedded_headgear_hidden
		and fit_error < 12.0
		and shell_part_found
		and chin_fit_valid
	)
	if not valid_geometry:
		_failures.append("%s: helmet geometry/materials, replacement headgear, or chin-to-cup fit failed (fit_error=%.3f, chin_contact_error=%.4f, chin_rest_gap=%.3f, chin_lateral_error=%.3f, chin_vertices=%d, cup_mesh=%s)." % [helmet_id, fit_error, chin_contact_error, chin_rest_gap, chin_lateral_error, chin_vertex_count, chin_cup_mesh])

	return {
		"helmet_id": helmet_id,
		"ok": valid_geometry,
		"head_bone": HelmetEquipment.HEAD_BONE_NAME,
		"mesh_nodes": mesh_count,
		"surfaces": surface_count,
		"surfaces_with_materials": material_surface_count,
		"fit_error": fit_error,
		"shell_center_error": shell_center_error,
		"shell_center_player_local": shell_center_player_local,
		"fit_alignment": fit_alignment,
		"embedded_headgear_hidden": embedded_headgear_hidden,
		"bounds_size_player_local": [bounds_size.x, bounds_size.y, bounds_size.z],
		"bounds_center_player_local": combined_bounds.get_center() if has_bounds else Vector3.ZERO,
		"head_bone_position_player_local": head_bone_position,
		"head_top_position_player_local": head_top_position,
		"head_center_position_player_local": head_center_position,
		"chin_contact_error": chin_contact_error,
		"chin_rest_gap": chin_rest_gap,
		"chin_lateral_error": chin_lateral_error,
		"chin_anchor_player_local": fit_alignment.get("chin_anchor_player_local", Vector3.ZERO),
		"chin_cup_mesh": chin_cup_mesh,
		"chin_vertex_count": chin_vertex_count,
	}


func _audit_head_pose_follow(player: Node3D, helmet_id: String) -> Dictionary:
	# Exercise the real head-bone attachment with a compound animated-style
	# rotation. The skinned face and helmet must inherit the same bone transform.
	var skeleton_nodes := player.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		return {"ok": false, "error": "player skeleton missing"}
	var skeleton := skeleton_nodes[0] as Skeleton3D
	var head_index := skeleton.find_bone(HelmetEquipment.HEAD_BONE_NAME)
	var attachment := skeleton.get_node_or_null(HelmetEquipment.ATTACHMENT_NAME) as BoneAttachment3D
	if head_index < 0 or attachment == null:
		return {"ok": false, "error": "head attachment missing"}
	var helmet := attachment.get_node_or_null(HelmetEquipment.MODEL_NODE_NAME) as Node3D
	if helmet == null:
		return {"ok": false, "error": "helmet model missing"}

	var original_rotation := skeleton.get_bone_pose_rotation(head_index)
	var original_position := skeleton.get_bone_pose_position(head_index)
	var original_scale := skeleton.get_bone_pose_scale(head_index)
	var local_fit_before := attachment.global_transform.affine_inverse() * helmet.global_transform
	var head_global_before := skeleton.get_bone_global_pose(head_index)
	var test_rotation := original_rotation * Quaternion(Vector3.UP, deg_to_rad(18.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(-12.0))
	skeleton.set_bone_pose_rotation(head_index, test_rotation)
	skeleton.force_update_all_bone_transforms()
	attachment.force_update_transform()
	await get_tree().process_frame
	skeleton.force_update_all_bone_transforms()
	attachment.force_update_transform()
	var local_fit_after := attachment.global_transform.affine_inverse() * helmet.global_transform
	var head_global_after := skeleton.get_bone_global_pose(head_index)
	var head_motion := head_global_before.origin.distance_to(head_global_after.origin) + head_global_before.basis.get_euler().distance_to(head_global_after.basis.get_euler())
	var relative_position_error := local_fit_before.origin.distance_to(local_fit_after.origin)
	var relative_basis_error := (
		local_fit_before.basis.x.distance_to(local_fit_after.basis.x)
		+ local_fit_before.basis.y.distance_to(local_fit_after.basis.y)
		+ local_fit_before.basis.z.distance_to(local_fit_after.basis.z)
	)
	var passed := head_motion > 0.05 and relative_position_error < 0.001 and relative_basis_error < 0.001

	# Restore the exact original pose so screenshots and subsequent checks remain neutral.
	skeleton.set_bone_pose_rotation(head_index, original_rotation)
	skeleton.set_bone_pose_position(head_index, original_position)
	skeleton.set_bone_pose_scale(head_index, original_scale)
	skeleton.force_update_all_bone_transforms()
	attachment.force_update_transform()
	await get_tree().process_frame
	return {
		"ok": passed,
		"head_pose_changed": head_motion,
		"helmet_attachment_position_error": relative_position_error,
		"helmet_attachment_basis_error": relative_basis_error,
		"test_yaw_degrees": 18.0,
		"test_pitch_degrees": -12.0,
	}

func _bounds_from_points(points: Array[Vector3]) -> AABB:
	var bounds := AABB()
	var has_point := false
	for point in points:
		if not has_point:
			bounds = AABB(point, Vector3.ZERO)
			has_point = true
		else:
			bounds = bounds.expand(point)
	return bounds


func _build_labels() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HelmetPreviewLabels"
	add_child(layer)

	var title := Label.new()
	title.text = "GRIDIRON LEGENDS  |  ORIGINAL HELMET MODELS"
	title.position = Vector2(28.0, 18.0)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	layer.add_child(title)

	var speedflex_label := Label.new()
	speedflex_label.text = "SPEEDFLEX 54"
	speedflex_label.position = Vector2(250.0, 825.0)
	speedflex_label.size = Vector2(420.0, 44.0)
	speedflex_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speedflex_label.add_theme_font_size_override("font_size", 28)
	speedflex_label.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	layer.add_child(speedflex_label)

	var f7_label := Label.new()
	f7_label.text = "F7 54"
	f7_label.position = Vector2(930.0, 825.0)
	f7_label.size = Vector2(420.0, 44.0)
	f7_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f7_label.add_theme_font_size_override("font_size", 28)
	f7_label.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	layer.add_child(f7_label)


func _print_audit() -> void:
	var speedflex_ok := false
	var f7_ok := false
	var output_rows: Array[Dictionary] = []
	for row in _result_rows:
		var clean_row: Dictionary = row.duplicate()
		clean_row.erase("player")
		output_rows.append(clean_row)
		if row.get("helmet_id") == "speedflex":
			speedflex_ok = bool(row.get("ok", false))
		elif row.get("helmet_id") == "f7":
			f7_ok = bool(row.get("ok", false))
	print("HELMET PLAYER PREVIEW: ", JSON.stringify({
		"speedflex": speedflex_ok,
		"f7": f7_ok,
		"head_bone": HelmetEquipment.HEAD_BONE_NAME,
		"models": output_rows,
	}))


func _capture_review_screenshot() -> void:
	if DisplayServer.get_name() == "headless":
		print("HELMET PREVIEW SCREENSHOT SKIPPED: the headless display server has no rendering surface.")
		return
	var directory := OS.get_environment("GL_SCREENSHOT_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(directory)
	var viewport_texture := get_viewport().get_texture()
	if viewport_texture == null:
		print("HELMET PREVIEW SCREENSHOT SKIPPED: headless viewport has no render texture.")
		return
	var image := viewport_texture.get_image()
	if image == null or image.is_empty():
		print("HELMET PREVIEW SCREENSHOT SKIPPED: viewport returned no image data.")
		return
	if not image.is_empty():
		var screenshot_path := directory.path_join("helmet_models.png")
		var error := image.save_png(screenshot_path)
		if error == OK:
			print("HELMET PLAYER SCREENSHOT SAVED: ", screenshot_path)
		else:
			push_error("Failed to save helmet preview screenshot: %s" % error)
