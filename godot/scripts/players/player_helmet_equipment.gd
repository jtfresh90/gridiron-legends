extends RefCounted
## Original Gridiron Legends SpeedFlex 54 and F7 54 equipment for the player rig.
##
## The original FBX meshes are attached to mixamorigHead and fitted from the
## player's actual lower-face chin contour into each model's original chin cup.
## Appearance changes remain material overrides; source geometry and UVs stay intact.

const HEAD_BONE_NAME := "mixamorigHead"
const ATTACHMENT_NAME := "HelmetAttachment"
const MODEL_NODE_NAME := "HelmetModel"

const HELMET_DEFINITIONS: Dictionary = {
	"speedflex": {
		"label": "SpeedFlex 54",
		"path": "res://assets/equipment/helmets/fbx/helmet_speedflex54.fbx",
		"fit_scale": 0.68,
	},
	"f7": {
		"label": "F7 54",
		"path": "res://assets/equipment/helmets/fbx/helmet_f7_54.fbx",
		"fit_scale": 0.68,
	},
}

const VISOR_TINTS: Array[Dictionary] = [
	{"label": "Clear", "color": "#dfeaf2", "opacity": 0.20},
	{"label": "Smoke", "color": "#3a4048", "opacity": 0.62},
	{"label": "Dark", "color": "#0b0e14", "opacity": 0.90},
	{"label": "Gold", "color": "#d4a017", "opacity": 0.60},
	{"label": "Blue mirror", "color": "#3a7bd5", "opacity": 0.60},
	{"label": "Team colour", "color": "", "opacity": 0.60},
]


static func available_helmets() -> Array[Dictionary]:
	return [
		{"id": "speedflex", "label": "SpeedFlex 54"},
		{"id": "f7", "label": "F7 54"},
	]


static func default_options(helmet_id: String, team_color: String = "#2457a6") -> Dictionary:
	var safe_team_color := team_color if Color.html_is_valid(team_color) else "#2457a6"
	return {
		"shell_color": safe_team_color,
		"facemask_color": "#dddddd",
		"visor_enabled": helmet_id == "f7",
		"visor_tint": 1,
		"shell_finish": 0,
		"facemask_finish": 0,
		"chinstrap_color": "#1b1d21",
		"front_bumper_color": "#c8ccd2",
		"back_bumper_color": "#c8ccd2",
	}


static func attach_to_player(player: Node, helmet_id: String, options: Dictionary = {}) -> Dictionary:
	if player == null:
		return {"ok": false, "error": "Player root is null."}
	if not HELMET_DEFINITIONS.has(helmet_id):
		return {"ok": false, "error": "Unknown helmet id: %s" % helmet_id}

	var skeleton := _find_player_skeleton(player)
	if skeleton == null:
		return {"ok": false, "error": "Player has no Skeleton3D."}
	if skeleton.find_bone(HEAD_BONE_NAME) < 0:
		return {"ok": false, "error": "Player skeleton is missing bone %s." % HEAD_BONE_NAME}

	var definition: Dictionary = HELMET_DEFINITIONS[helmet_id]
	var helmet_path: String = definition["path"]
	if not ResourceLoader.exists(helmet_path):
		return {"ok": false, "error": "Original helmet asset is missing: %s" % helmet_path}

	var packed_scene := ResourceLoader.load(helmet_path) as PackedScene
	if packed_scene == null:
		return {"ok": false, "error": "Godot did not import %s as a PackedScene." % helmet_path}

	var helmet_root := packed_scene.instantiate()
	if not (helmet_root is Node3D):
		helmet_root.free()
		return {"ok": false, "error": "Imported helmet root is not Node3D: %s" % helmet_path}

	var embedded_helmet_hidden := _hide_embedded_headgear(player)
	var attachment := skeleton.get_node_or_null(ATTACHMENT_NAME) as BoneAttachment3D
	if attachment == null:
		attachment = BoneAttachment3D.new()
		attachment.name = ATTACHMENT_NAME
		attachment.bone_name = HEAD_BONE_NAME
		attachment.override_pose = false
		skeleton.add_child(attachment)
	else:
		attachment.bone_name = HEAD_BONE_NAME

	# Re-selecting an option replaces the old helmet instead of accumulating meshes.
	for old_child in attachment.get_children():
		attachment.remove_child(old_child)
		old_child.queue_free()

	var helmet_node := helmet_root as Node3D
	helmet_node.name = MODEL_NODE_NAME
	helmet_node.scale *= float(definition["fit_scale"])
	attachment.add_child(helmet_node)

	var player_root := player as Node3D
	if player_root == null:
		attachment.remove_child(helmet_node)
		helmet_node.queue_free()
		return {"ok": false, "error": "Player root must be Node3D for chin-based helmet fitting."}
	var fit_alignment := _align_chin_to_chin_cup(player_root, skeleton, helmet_node, helmet_id)
	if not bool(fit_alignment.get("ok", false)):
		attachment.remove_child(helmet_node)
		helmet_node.queue_free()
		return {
			"ok": false,
			"error": String(fit_alignment.get("error", "Could not seat the player's chin in the original helmet chinpiece.")),
		}

	var appearance := apply_appearance(helmet_node, helmet_id, options)
	return {
		"ok": true,
		"helmet_id": helmet_id,
		"label": String(definition["label"]),
		"head_bone": HEAD_BONE_NAME,
		"embedded_helmet_hidden": embedded_helmet_hidden,
		"attachment": attachment,
		"model": helmet_root,
		"asset_path": helmet_path,
		"fit_alignment": fit_alignment,
		"appearance": appearance,
	}


static func _align_chin_to_chin_cup(player: Node3D, skeleton: Skeleton3D, helmet_root: Node3D, helmet_id: String) -> Dictionary:
	# Fit from the player's actual lower-front face geometry, not the head-bone
	# midpoint. The source player rig's head bone is laterally offset from its
	# visible face, which made shell-centering visually wrong.
	skeleton.force_update_all_bone_transforms()
	var head_index := skeleton.find_bone(HEAD_BONE_NAME)
	if head_index < 0:
		return {"ok": false, "error": "Player rig is missing the head bone."}

	var chin_result := _find_player_chin_anchor(player)
	if not bool(chin_result.get("ok", false)):
		return {"ok": false, "error": String(chin_result.get("error", "Could not locate the player's chin."))}
	var cup_result := _find_helmet_chin_cup_anchor(helmet_root, helmet_id)
	if not bool(cup_result.get("ok", false)):
		return {"ok": false, "error": String(cup_result.get("error", "Could not locate the original helmet chinpiece."))}

	# Convert the chin point from player-root space into the head attachment's
	# local space, so the exact same fit works in the editor and in match rosters.
	var player_to_skeleton := (player.global_transform.affine_inverse() * skeleton.global_transform).affine_inverse()
	var chin_anchor_player: Vector3 = chin_result["chin_anchor_player_local"]
	var eye_center_player: Vector3 = chin_result["eye_center_player_local"]
	var chin_lateral_error := absf(chin_anchor_player.x - eye_center_player.x)
	var chin_in_skeleton: Vector3 = player_to_skeleton * chin_anchor_player
	var head_pose: Transform3D = skeleton.get_bone_global_pose(head_index)
	var chin_in_attachment: Vector3 = head_pose.affine_inverse() * chin_in_skeleton

	var cup_anchor_root: Vector3 = cup_result["cup_anchor_root_local"]
	var cup_before_attachment: Vector3 = helmet_root.transform * cup_anchor_root
	# Keep a small clearance so the chin rests on the cup surface without intersecting it.
	var desired_cup_attachment := chin_in_attachment + Vector3(0.0, -0.8, 0.0)
	var correction := desired_cup_attachment - cup_before_attachment
	helmet_root.position += correction
	helmet_root.force_update_transform()

	var cup_after_attachment: Vector3 = helmet_root.transform * cup_anchor_root
	var expected_delta := Vector3(0.0, -0.8, 0.0)
	var actual_delta := cup_after_attachment - chin_in_attachment
	var contact_error := (actual_delta - expected_delta).length()
	return {
		"ok": contact_error < 0.05,
		"chin_source_mesh": String(chin_result.get("chin_source_mesh", "Body_2")),
		"chin_anchor_player_local": chin_result["chin_anchor_player_local"],
		"chin_anchor_attachment_local": chin_in_attachment,
		"chin_eye_center_player_local": eye_center_player,
		"chin_lateral_error": chin_lateral_error,
		"chin_vertex_count": int(chin_result.get("chin_vertex_count", 0)),
		"chin_cup_mesh": String(cup_result.get("chin_cup_mesh", "")),
		"chin_cup_anchor_root_local": cup_anchor_root,
		"chin_cup_anchor_attachment_local": cup_after_attachment,
		"correction_attachment_local": correction,
		"chin_rest_gap": chin_in_attachment.y - cup_after_attachment.y,
		"chin_contact_error": contact_error,
	}


static func _find_player_chin_anchor(player: Node3D) -> Dictionary:
	var eyes_mesh: MeshInstance3D
	var body_mesh: MeshInstance3D
	for mesh_variant in player.find_children("*", "MeshInstance3D", true, false):
		var candidate := mesh_variant as MeshInstance3D
		if candidate == null or candidate.mesh == null:
			continue
		match candidate.name.to_lower():
			"eyes":
				eyes_mesh = candidate
			"body_2":
				body_mesh = candidate
	if eyes_mesh == null or body_mesh == null:
		return {"ok": false, "error": "The original player face landmarks (Eyes and Body_2) are missing."}

	var eye_points := _mesh_points_in_ancestor(eyes_mesh, player)
	var face_points := _mesh_points_in_ancestor(body_mesh, player)
	if eye_points.is_empty() or face_points.is_empty():
		return {"ok": false, "error": "The original player face meshes have no vertex data."}
	var eye_bounds := _bounds_from_points(eye_points)
	var eye_center := eye_bounds.get_center()

	# Stay within the face-height band and in front of the eye line. A wider
	# y-range includes the neck/throat and is not a valid chin contact point.
	var lower_face_y := eye_center.y - 17.0
	var x_tolerance := maxf(8.0, eye_bounds.size.x)
	var front_z := eye_center.z - 2.0
	var lower_face_points: Array[Vector3] = []
	for point in face_points:
		if (
			point.y >= lower_face_y
			and point.y <= eye_center.y + 5.0
			and absf(point.x - eye_center.x) <= x_tolerance
			and point.z >= front_z
		):
			lower_face_points.append(point)
	if lower_face_points.is_empty():
		return {"ok": false, "error": "No lower-front facial vertices were found for chin alignment."}

	var chin_min_y := lower_face_points[0].y
	for point in lower_face_points:
		chin_min_y = minf(chin_min_y, point.y)
	var chin_band: Array[Vector3] = []
	for point in lower_face_points:
		if point.y <= chin_min_y + 1.0:
			chin_band.append(point)
	if chin_band.is_empty():
		return {"ok": false, "error": "The player chin contour could not be isolated."}

	var chin_sum := Vector3.ZERO
	for point in chin_band:
		chin_sum += point
	return {
		"ok": true,
		"chin_source_mesh": body_mesh.name,
		"chin_anchor_player_local": chin_sum / float(chin_band.size()),
		"chin_vertex_count": chin_band.size(),
		"eye_center_player_local": eye_center,
	}


static func _find_helmet_chin_cup_anchor(helmet_root: Node3D, helmet_id: String) -> Dictionary:
	# F7 exposes the chin cup as its own mesh. SpeedFlex's original FBX keeps
	# the same lower chinpiece within its accessories mesh.
	var desired_name := "playerhelmetchinstrap" if helmet_id == "f7" else "playerhelmetaccessories"
	var chin_mesh: MeshInstance3D
	for mesh_variant in helmet_root.find_children("*", "MeshInstance3D", true, false):
		var candidate := mesh_variant as MeshInstance3D
		if candidate != null and candidate.mesh != null and candidate.name.to_lower().contains(desired_name):
			chin_mesh = candidate
			break
	if chin_mesh == null:
		return {"ok": false, "error": "Original %s chinpiece mesh is missing." % helmet_id}

	var points := _mesh_points_in_ancestor(chin_mesh, helmet_root)
	if points.is_empty():
		return {"ok": false, "error": "Original %s chinpiece has no vertex data." % helmet_id}
	var bounds := _bounds_from_points(points)
	var min_y := bounds.position.y
	var center_x := bounds.get_center().x
	var central_half_width := maxf(1.0, bounds.size.x * 0.20)
	var lower_band_height := maxf(1.0, bounds.size.y * 0.06)
	var cup_points: Array[Vector3] = []
	for point in points:
		if (
			point.y <= min_y + lower_band_height
			and absf(point.x - center_x) <= central_half_width
		):
			cup_points.append(point)
	if cup_points.is_empty():
		for point in points:
			if point.y <= min_y + maxf(1.5, lower_band_height):
				cup_points.append(point)
	if cup_points.is_empty():
		return {"ok": false, "error": "Original %s chin cup contact region could not be isolated." % helmet_id}

	var cup_sum := Vector3.ZERO
	for point in cup_points:
		cup_sum += point
	return {
		"ok": true,
		"chin_cup_mesh": chin_mesh.name,
		"cup_anchor_root_local": cup_sum / float(cup_points.size()),
		"cup_vertex_count": cup_points.size(),
	}


static func _mesh_points_in_ancestor(mesh_instance: MeshInstance3D, ancestor: Node3D) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var mesh_to_ancestor := Transform3D.IDENTITY
	var cursor: Node3D = mesh_instance
	while cursor != ancestor:
		mesh_to_ancestor = cursor.transform * mesh_to_ancestor
		cursor = cursor.get_parent() as Node3D
		if cursor == null:
			return []
	for surface_index in range(mesh_instance.mesh.get_surface_count()):
		var arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_index)
		var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
		if vertices is PackedVector3Array:
			for vertex in vertices:
				points.append(mesh_to_ancestor * vertex)
	return points


static func _bounds_from_points(points: Array[Vector3]) -> AABB:
	var bounds := AABB()
	var has_point := false
	for point in points:
		if not has_point:
			bounds = AABB(point, Vector3.ZERO)
			has_point = true
		else:
			bounds = bounds.expand(point)
	return bounds

static func apply_appearance(helmet_root: Node3D, helmet_id: String, requested_options: Dictionary = {}) -> Dictionary:
	var options := default_options(helmet_id)
	for key in requested_options:
		options[key] = requested_options[key]

	var shell_color := Color.from_string(String(options.get("shell_color", "#2457a6")), Color("#2457a6"))
	var facemask_color := Color.from_string(String(options.get("facemask_color", "#dddddd")), Color("#dddddd"))
	var chinstrap_color := Color.from_string(String(options.get("chinstrap_color", "#1b1d21")), Color("#1b1d21"))
	var front_bumper_color := Color.from_string(String(options.get("front_bumper_color", "#c8ccd2")), Color("#c8ccd2"))
	var back_bumper_color := Color.from_string(String(options.get("back_bumper_color", "#c8ccd2")), Color("#c8ccd2"))
	var visor_enabled := bool(options.get("visor_enabled", helmet_id == "f7"))
	var visor_tint_index := clampi(int(options.get("visor_tint", 1)), 0, VISOR_TINTS.size() - 1)
	var visor_tint: Dictionary = VISOR_TINTS[visor_tint_index]
	var visor_color_string := String(visor_tint.get("color", ""))
	if visor_color_string.is_empty():
		visor_color_string = String(options.get("shell_color", "#2457a6"))
	var visor_color := Color.from_string(visor_color_string, shell_color)
	var visor_opacity := float(visor_tint.get("opacity", 0.62))

	var counts := {
		"shell_surfaces": 0,
		"facemask_surfaces": 0,
		"visor_surfaces": 0,
		"chinstrap_surfaces": 0,
		"front_bumper_surfaces": 0,
		"back_bumper_surfaces": 0,
		"visor_hidden_meshes": 0,
		"unclassified_surfaces": 0,
	}

	for mesh_variant in helmet_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var node_category := _classify_part(helmet_id, mesh_instance.name, "", "")
		if node_category == "visor" and not visor_enabled:
			mesh_instance.visible = false
			counts["visor_hidden_meshes"] += 1
			continue

		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var original := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
			if original == null:
				counts["unclassified_surfaces"] += 1
				continue
			var surface_name: String = mesh_instance.mesh.surface_get_name(surface_index)
			var category := _classify_part(helmet_id, mesh_instance.name, original.resource_name, surface_name)
			var replacement := original.duplicate() as StandardMaterial3D

			match category:
				"shell":
					replacement.albedo_color = shell_color
					_apply_finish(replacement, int(options.get("shell_finish", 0)))
					counts["shell_surfaces"] += 1
				"facemask":
					replacement.albedo_color = facemask_color
					_apply_finish(replacement, int(options.get("facemask_finish", 0)))
					counts["facemask_surfaces"] += 1
				"visor":
					if not visor_enabled:
						replacement.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						replacement.albedo_color = Color(visor_color.r, visor_color.g, visor_color.b, 0.0)
						replacement.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
					else:
						replacement.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						replacement.albedo_color = Color(visor_color.r, visor_color.g, visor_color.b, visor_opacity)
						replacement.roughness = 0.12
						replacement.metallic = 0.35
						replacement.metallic_specular = 0.85
						replacement.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
					counts["visor_surfaces"] += 1
				"chinstrap":
					replacement.albedo_color = chinstrap_color
					replacement.roughness = 0.82
					replacement.metallic = 0.0
					counts["chinstrap_surfaces"] += 1
				"front_bumper":
					replacement.albedo_color = front_bumper_color
					replacement.roughness = 0.78
					counts["front_bumper_surfaces"] += 1
				"back_bumper":
					replacement.albedo_color = back_bumper_color
					replacement.roughness = 0.78
					counts["back_bumper_surfaces"] += 1
				_:
					counts["unclassified_surfaces"] += 1
					continue

			replacement.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_instance.set_surface_override_material(surface_index, replacement)

	return counts


static func _classify_part(helmet_id: String, mesh_name: String, material_name: String, surface_name: String) -> String:
	var node := mesh_name.to_lower()
	var material := material_name.to_lower()
	var surface := surface_name.to_lower()
	var source := node + " " + material + " " + surface

	# These names mirror the original Gridiron Legends FBX material/mesh map.
	if source.contains("helmetvisor_") or (helmet_id == "f7" and source.contains("mask_mount")):
		return "visor"
	if source.contains("helmetshell"):
		return "shell"
	if source.contains("helmetfacemask"):
		return "facemask"
	if source.contains("chinstrap"):
		return "chinstrap"
	if source.contains("front_bumper") or source.contains("bumper_front"):
		return "front_bumper"
	if source.contains("back_bumper") or source.contains("bumper_back"):
		return "back_bumper"
	return "other"


static func _apply_finish(material: StandardMaterial3D, finish: int) -> void:
	match clampi(finish, 0, 2):
		1: # Matte
			material.roughness = 0.82
			material.metallic = 0.0
			material.metallic_specular = 0.25
		2: # Chrome
			material.roughness = 0.16
			material.metallic = 0.92
			material.metallic_specular = 1.0
		_: # Glossy
			material.roughness = 0.24
			material.metallic = 0.12
			material.metallic_specular = 0.65


static func _find_player_skeleton(player: Node) -> Skeleton3D:
	if player is Skeleton3D:
		return player as Skeleton3D
	var skeleton_nodes := player.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		return null
	return skeleton_nodes[0] as Skeleton3D


static func _hide_embedded_headgear(player: Node) -> bool:
	# The imported player GLB has its old generic shell/mask as a separate
	# VisualInstance3D named "covers". Hide only that node; keep the face/eyes.
	var embedded_headgear := player.find_child("covers", true, false)
	if not (embedded_headgear is VisualInstance3D):
		return false
	(embedded_headgear as VisualInstance3D).visible = false
	return true
