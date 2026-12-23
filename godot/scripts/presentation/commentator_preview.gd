extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const COMMENTATOR_MODELS: Array[Dictionary] = [
	{"path": "res://assets/commentators/rp_claudia.glb", "name": "Claudia", "diffuse": "res://assets/commentators/rp_claudia_dif.jpg", "mask": "res://assets/commentators/rp_claudia_mask.jpg", "photo": true},
	{"path": "res://assets/commentators/rp_eric.glb", "name": "Eric", "diffuse": "res://assets/commentators/rp_eric_dif.jpg", "mask": "res://assets/commentators/rp_eric_mask.jpg", "photo": true},
	{"path": "res://assets/commentators/rp_carla.glb", "name": "Carla", "diffuse": "res://assets/commentators/rp_carla_dif.jpg", "mask": "res://assets/commentators/rp_carla_mask.jpg", "photo": true}
]
const PREVIEW_X_SPACING := 115.0

func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	var failures: Array[String] = []
	for index in range(COMMENTATOR_MODELS.size()):
		var model_data: Dictionary = COMMENTATOR_MODELS[index]
		var path := String(model_data["path"])
		if not ResourceLoader.exists(path):
			failures.append("%s: missing resource" % model_data["name"])
			continue

		var packed_scene := load(path) as PackedScene
		if packed_scene == null:
			failures.append("%s: resource did not import as PackedScene" % model_data["name"])
			continue

		var instance := packed_scene.instantiate()
		instance.name = String(model_data["name"])
		instance.position.x = (float(index) - 1.0) * PREVIEW_X_SPACING
		add_child(instance)
		var orientation_audit := PreviewFraming.orient_renderpeople_actor(instance)
		if orientation_audit.is_empty():
			failures.append("%s: legacy Renderpeople upright orientation could not be derived" % model_data["name"])
		var texture_audit := _apply_original_diffuse(instance, model_data)

		var audit := _audit_character(instance)
		audit["orientation"] = orientation_audit
		audit["texture"] = texture_audit
		print("COMMENTATOR ASSET AUDIT %s: %s" % [model_data["name"], JSON.stringify(audit)])
		if int(audit.get("skeleton_count", 0)) == 0:
			failures.append("%s: no Skeleton3D imported" % model_data["name"])
		if int(audit.get("mesh_surface_count", 0)) == 0:
			failures.append("%s: no mesh surfaces imported" % model_data["name"])
		if int(audit.get("surfaces_with_materials", 0)) != int(audit.get("mesh_surface_count", 0)):
			failures.append("%s: missing imported surface materials" % model_data["name"])

	PreviewFraming.frame_camera(self, 1.55, -1.0)

	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		get_tree().quit(1)

	else:
		call_deferred("_capture_review_screenshot")


func _capture_review_screenshot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	ScreenshotCapture.save_viewport(get_viewport(), "commentators.png")


func _apply_original_diffuse(root: Node, model_data: Dictionary) -> Dictionary:
	var diffuse_path := String(model_data["diffuse"])
	var mask_path := String(model_data["mask"])
	var diffuse := load(diffuse_path) as Texture2D if ResourceLoader.exists(diffuse_path) else null
	var mask := load(mask_path) as Texture2D if ResourceLoader.exists(mask_path) else null
	if diffuse == null:
		push_error("%s: original Renderpeople diffuse texture is missing." % model_data["name"])
		return {"diffuse_loaded": false, "mask_loaded": mask != null}

	var source_image := diffuse.get_image()
	if source_image != null and not bool(model_data.get("photo", false)):
		# The legacy RP photo models explicitly use flipY=false; the other
		# Renderpeople models use the regular TextureLoader flipY=true path.
		source_image.flip_y()
		diffuse = ImageTexture.create_from_image(source_image)

	var textured_surfaces := 0
	for mesh_variant in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var original := mesh_instance.get_active_material(surface_index)
			var material := StandardMaterial3D.new()
			if original is StandardMaterial3D:
				material = (original as StandardMaterial3D).duplicate() as StandardMaterial3D
			material.albedo_texture = diffuse
			material.albedo_color = Color.WHITE
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.roughness = 0.62
			material.metallic = 0.0
			mesh_instance.set_surface_override_material(surface_index, material)
			textured_surfaces += 1

	return {
		"diffuse_loaded": true,
		"diffuse_size": diffuse.get_size(),
		"mask_loaded": mask != null,
		"mask_size": mask.get_size() if mask != null else Vector2i.ZERO,
		"textured_surfaces": textured_surfaces,
	}


func _audit_character(root: Node) -> Dictionary:
	var skeleton_nodes := root.find_children("*", "Skeleton3D", true, false)
	var mesh_nodes := root.find_children("*", "MeshInstance3D", true, false)
	var bone_count := 0
	var surface_count := 0
	var materials_found := 0

	for skeleton_variant in skeleton_nodes:
		var skeleton := skeleton_variant as Skeleton3D
		if skeleton != null:
			bone_count += skeleton.get_bone_count()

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
		"bone_count": bone_count,
		"mesh_node_count": mesh_nodes.size(),
		"mesh_surface_count": surface_count,
		"surfaces_with_materials": materials_found
	}
