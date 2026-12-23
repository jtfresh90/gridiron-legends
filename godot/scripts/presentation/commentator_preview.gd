extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const COMMENTATOR_MODELS: Array[Dictionary] = [
	{"path": "res://assets/commentators/rp_claudia.glb", "name": "Claudia"},
	{"path": "res://assets/commentators/rp_eric.glb", "name": "Eric"},
	{"path": "res://assets/commentators/rp_carla.glb", "name": "Carla"}
]
const PREVIEW_X_POSITIONS := [-2.4, 0.0, 2.4]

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
		instance.position.x = PREVIEW_X_POSITIONS[index]
		add_child(instance)

		var audit := _audit_character(instance)
		print("COMMENTATOR ASSET AUDIT %s: %s" % [model_data["name"], JSON.stringify(audit)])
		if int(audit.get("skeleton_count", 0)) == 0:
			failures.append("%s: no Skeleton3D imported" % model_data["name"])
		if int(audit.get("mesh_surface_count", 0)) == 0:
			failures.append("%s: no mesh surfaces imported" % model_data["name"])
		if int(audit.get("surfaces_with_materials", 0)) != int(audit.get("mesh_surface_count", 0)):
			failures.append("%s: missing imported surface materials" % model_data["name"])

	PreviewFraming.frame_camera(self, 1.55)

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
