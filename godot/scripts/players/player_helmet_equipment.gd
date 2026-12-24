extends RefCounted
## Original Gridiron Legends SpeedFlex 54 and F7 54 equipment for the player rig.
##
## The unmodified FBX meshes are attached to mixamorigHead. Appearance changes
## are material overrides only: source geometry, UVs, mesh surfaces, and fit are
## preserved.

const HEAD_BONE_NAME := "mixamorigHead"
const ATTACHMENT_NAME := "HelmetAttachment"
const MODEL_NODE_NAME := "HelmetModel"

const HELMET_DEFINITIONS: Dictionary = {
	"speedflex": {
		"label": "SpeedFlex 54",
		"path": "res://assets/equipment/helmets/fbx/helmet_speedflex54.fbx",
		"fit_scale": 0.68,
		"fit_offset": [0.0, -180.565, -0.789],
	},
	"f7": {
		"label": "F7 54",
		"path": "res://assets/equipment/helmets/fbx/helmet_f7_54.fbx",
		"fit_scale": 0.68,
		"fit_offset": [0.0, -180.939, -0.182],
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
	var fit_offset: Array = definition["fit_offset"]
	helmet_node.position += Vector3(
		float(fit_offset[0]),
		float(fit_offset[1]),
		float(fit_offset[2])
	)
	attachment.add_child(helmet_node)

	var fit_alignment := _align_shell_to_head_center(skeleton, helmet_node)
	if not bool(fit_alignment.get("ok", false)):
		attachment.remove_child(helmet_node)
		helmet_node.queue_free()
		return {
			"ok": false,
			"error": String(fit_alignment.get("error", "Could not align original helmet shell to player head.")),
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


static func _align_shell_to_head_center(skeleton: Skeleton3D, helmet_root: Node3D) -> Dictionary:
	# Keep the source FBX geometry intact. Only translate the imported helmet
	# root so its actual shell bounds are centered on the player's head landmarks.
	skeleton.force_update_all_bone_transforms()
	var head_index := skeleton.find_bone(HEAD_BONE_NAME)
	var head_top_index := skeleton.find_bone("mixamorigHeadTop_End")
	if head_index < 0 or head_top_index < 0:
		return {"ok": false, "error": "Player rig is missing head alignment landmarks."}

	var head_pose: Transform3D = skeleton.get_bone_global_pose(head_index)
	var head_top_pose: Transform3D = skeleton.get_bone_global_pose(head_top_index)
	var head_center_skeleton := head_pose.origin.lerp(head_top_pose.origin, 0.5)
	var target_center_attachment := head_pose.affine_inverse() * head_center_skeleton

	var shell_mesh: MeshInstance3D
	for mesh_variant in helmet_root.find_children("*", "MeshInstance3D", true, false):
		var candidate := mesh_variant as MeshInstance3D
		if candidate != null and candidate.mesh != null and candidate.name.to_lower().contains("playerhelmetshell"):
			shell_mesh = candidate
			break
	if shell_mesh == null:
		return {"ok": false, "error": "Original helmet FBX has no identifiable shell mesh."}

	# Compose the source mesh's nested transforms up to the helmet root. This
	# avoids depending on stale global transforms before the first rendered frame.
	var shell_to_root := Transform3D.IDENTITY
	var cursor: Node3D = shell_mesh
	while cursor != helmet_root:
		shell_to_root = cursor.transform * shell_to_root
		cursor = cursor.get_parent() as Node3D
		if cursor == null:
			return {"ok": false, "error": "Helmet shell is not a descendant of the imported helmet root."}

	var shell_center_root := shell_to_root * shell_mesh.get_aabb().get_center()
	var shell_center_attachment := helmet_root.transform * shell_center_root
	var correction := target_center_attachment - shell_center_attachment
	helmet_root.position += correction
	helmet_root.force_update_transform()

	return {
		"ok": true,
		"shell_mesh": shell_mesh.name,
		"correction_attachment_local": correction,
		"target_head_center_attachment_local": target_center_attachment,
		"shell_center_before_attachment_local": shell_center_attachment,
	}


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
