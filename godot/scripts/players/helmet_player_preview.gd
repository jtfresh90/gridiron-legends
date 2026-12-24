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
	var valid_geometry := (
		mesh_count > 0
		and surface_count > 0
		and material_surface_count == surface_count
		and has_bounds
		and bounds_size.length_squared() > 0.000001
		and embedded_headgear_hidden
		and fit_error < 12.0
		and shell_part_found
		and shell_center_error < 0.5
	)
	if not valid_geometry:
		_failures.append("%s: helmet geometry/materials, replacement of embedded headgear, or shell/head alignment failed (fit_error=%.3f, shell_center_error=%.3f)." % [helmet_id, fit_error, shell_center_error])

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
		"player_mesh_geometry": _collect_mesh_geometry(player, player_inverse, true),
		"player_chin_region": _collect_player_chin_region(player, player_inverse),
		"helmet_contact_geometry": _collect_mesh_geometry(helmet_root, player_inverse, false),
	}


func _collect_player_chin_region(player: Node3D, player_inverse: Transform3D) -> Dictionary:
	var eye_nodes := player.find_children("*", "MeshInstance3D", true, false)
	var eye_center := Vector3.ZERO
	var eyes_found := false
	for eye_variant in eye_nodes:
		var eye_mesh := eye_variant as MeshInstance3D
		if eye_mesh != null and eye_mesh.mesh != null and eye_mesh.name.to_lower() == "eyes":
			var eye_box := _bounds_from_points(_mesh_points_in_player(eye_mesh, player_inverse))
			eye_center = eye_box.get_center()
			eyes_found = true
			break
	var body_mesh: MeshInstance3D
	for body_variant in eye_nodes:
		var candidate := body_variant as MeshInstance3D
		if candidate != null and candidate.mesh != null and candidate.name.to_lower() == "body_2":
			body_mesh = candidate
			break
	if body_mesh == null:
		return {"ok": false, "error": "Body_2 face/body mesh not found.", "eyes_found": eyes_found}
	var face_points: Array[Vector3] = []
	for point in _mesh_points_in_player(body_mesh, player_inverse):
		if point.y >= 150.0 and absf(point.x - eye_center.x) <= 10.0 and point.z >= eye_center.z - 2.0:
			face_points.append(point)
	if face_points.is_empty():
		return {"ok": false, "error": "No upper-front face vertices found.", "eyes_found": eyes_found, "eye_center": eye_center}
	var face_bounds := _bounds_from_points(face_points)
	var min_y := face_points[0].y
	for point in face_points:
		min_y = minf(min_y, point.y)
	var chin_points: Array[Vector3] = []
	for point in face_points:
		if point.y <= min_y + 1.0:
			chin_points.append(point)
	var chin_sum := Vector3.ZERO
	for point in chin_points:
		chin_sum += point
	return {
		"ok": true,
		"eyes_found": eyes_found,
		"eye_center": eye_center,
		"face_vertex_count": face_points.size(),
		"face_bounds_min": face_bounds.position,
		"face_bounds_max": face_bounds.position + face_bounds.size,
		"chin_vertex_count": chin_points.size(),
		"chin_anchor": chin_sum / float(chin_points.size()),
	}


func _mesh_points_in_player(mesh_instance: MeshInstance3D, player_inverse: Transform3D) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for surface_index in range(mesh_instance.mesh.get_surface_count()):
		var arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_index)
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		if vertices is PackedVector3Array:
			for vertex in vertices:
				points.append(player_inverse * mesh_instance.global_transform * vertex)
	return points

func _collect_mesh_geometry(root: Node, player_inverse: Transform3D, include_all: bool) -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for mesh_variant in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var node_name := mesh_instance.name.to_lower()
		if not include_all:
			var relevant := (
				node_name.contains("chinstrap")
				or node_name.contains("accessories")
				or node_name.contains("shell")
				or node_name.contains("facemask")
			)
			if not relevant:
				continue
		var points: Array[Vector3] = []
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_index)
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			if vertices is PackedVector3Array:
				for vertex in vertices:
					points.append(player_inverse * mesh_instance.global_transform * vertex)
		if points.is_empty():
			continue
		var bounds := _bounds_from_points(points)
		var min_y := points[0].y
		var max_z := points[0].z
		var min_y_point := points[0]
		var max_z_point := points[0]
		for point in points:
			if point.y < min_y:
				min_y = point.y
				min_y_point = point
			if point.z > max_z:
				max_z = point.z
				max_z_point = point
		var bottom_band_sum := Vector3.ZERO
		var bottom_band_count := 0
		for point in points:
			if point.y <= min_y + 1.5:
				bottom_band_sum += point
				bottom_band_count += 1
		var bottom_band_center := bottom_band_sum / float(bottom_band_count) if bottom_band_count > 0 else min_y_point
		summaries.append({
			"name": mesh_instance.name,
			"vertex_count": points.size(),
			"bounds_min": bounds.position,
			"bounds_max": bounds.position + bounds.size,
			"bounds_center": bounds.get_center(),
			"bounds_size": bounds.size,
			"lowest_vertex": min_y_point,
			"frontmost_vertex": max_z_point,
			"bottom_band_center": bottom_band_center,
		})
	return summaries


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
