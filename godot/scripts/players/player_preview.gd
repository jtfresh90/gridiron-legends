extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const PLAYER_MODEL_PATH := "res://assets/characters/player.glb"
const PLAYER_BODY_TEXTURE_PATH := "res://assets/characters/player_body_d.jpg"

func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	if not ResourceLoader.exists(PLAYER_MODEL_PATH):
		push_warning("Player GLB is not staged yet. Run the Godot asset extraction workflow.")
		return

	var packed_scene := load(PLAYER_MODEL_PATH) as PackedScene
	if packed_scene == null:
		push_error("Godot could not import the player GLB as a PackedScene.")
		return

	var player_root := packed_scene.instantiate()
	player_root.name = "OriginalFullQualityFootballPlayer"
	add_child(player_root)
	PreviewFraming.frame_camera(self, 1.5)

	var texture_audit := _apply_original_body_texture(player_root)
	var audit := _audit_character(player_root)
	audit["external_body_texture"] = texture_audit
	print("PLAYER ASSET AUDIT: ", JSON.stringify(audit))
	if int(audit.get("skeleton_count", 0)) == 0:
		push_error("The imported player asset has no Skeleton3D.")
	if int(audit.get("mesh_surface_count", 0)) == 0:
		push_error("The imported player asset has no mesh surfaces.")

	else:
		call_deferred("_capture_review_screenshot")


func _capture_review_screenshot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	ScreenshotCapture.save_viewport(get_viewport(), "player_model.png")


func _apply_original_body_texture(root: Node) -> Dictionary:
	if not ResourceLoader.exists(PLAYER_BODY_TEXTURE_PATH):
		push_error("The original separate player body diffuse texture is missing: " + PLAYER_BODY_TEXTURE_PATH)
		return {"loaded": false, "textured_surfaces": 0}

	var source_texture := load(PLAYER_BODY_TEXTURE_PATH) as Texture2D
	if source_texture == null:
		push_error("Godot could not load the original player body diffuse texture.")
		return {"loaded": false, "textured_surfaces": 0}

	# The original Three.js player loader uses flipY=true for body_d.jpg.
	# Match that UV orientation without mutating the shared imported image.
	var image := source_texture.get_image()
	if image != null:
		image.flip_y()
		source_texture = ImageTexture.create_from_image(image)

	var textured_surfaces := 0
	var mesh_nodes := root.find_children("*", "MeshInstance3D", true, false)
	for mesh_variant in mesh_nodes:
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if mesh_instance.name != "Body_2":
			continue

		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var original_material := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
			if original_material == null:
				continue
			var material_name := original_material.resource_name
			var surface_name: String = mesh_instance.mesh.surface_get_name(surface_index)
			if not (
				material_name == "Bodymat"
				or material_name == "Fabric-Linen"
				or material_name == "Fabric-Silk"
				or surface_name == "Bodymat"
				or surface_name == "Fabric-Linen"
				or surface_name == "Fabric-Silk"
			):
				continue

			var replacement := original_material.duplicate() as StandardMaterial3D
			replacement.albedo_texture = source_texture
			replacement.albedo_color = Color.WHITE
			replacement.cull_mode = BaseMaterial3D.CULL_DISABLED
			replacement.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mesh_instance.set_surface_override_material(surface_index, replacement)
			textured_surfaces += 1

	if textured_surfaces == 0:
		push_warning("The player body texture loaded, but no Body_2 skin surfaces matched its original material slots.")
	return {
		"loaded": true,
		"texture_size": source_texture.get_size(),
		"textured_surfaces": textured_surfaces,
	}


func _audit_character(root: Node) -> Dictionary:
	var skeleton_nodes := root.find_children("*", "Skeleton3D", true, false)
	var mesh_nodes := root.find_children("*", "MeshInstance3D", true, false)
	var bone_count := 0
	var surface_count := 0
	var materials_found := 0
	var skeleton_names: Array[String] = []

	for skeleton_variant in skeleton_nodes:
		var skeleton := skeleton_variant as Skeleton3D
		if skeleton == null:
			continue
		bone_count += skeleton.get_bone_count()
		skeleton_names.append(skeleton.name)

	for mesh_variant in mesh_nodes:
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var count := mesh_instance.mesh.get_surface_count()
		surface_count += count
		for surface_index in range(count):
			if mesh_instance.get_active_material(surface_index) != null:
				materials_found += 1

	return {
		"skeleton_count": skeleton_nodes.size(),
		"skeleton_names": skeleton_names,
		"bone_count": bone_count,
		"mesh_node_count": mesh_nodes.size(),
		"mesh_surface_count": surface_count,
		"surfaces_with_materials": materials_found
	}
