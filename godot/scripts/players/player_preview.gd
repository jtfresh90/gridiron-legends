extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const PLAYER_MODEL_PATH := "res://assets/characters/player.glb"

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

	var audit := _audit_character(player_root)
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
