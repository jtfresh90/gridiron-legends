extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const FAB_ASSETS: Array[Dictionary] = [
	{
		"path": "res://assets/studio/fab_scifi.glb",
		"name": "fab_scifi",
		"expected_parts": 8,
		"expected_triangles": 1110,
	},
	{
		"path": "res://assets/studio/fab_stage.glb",
		"name": "fab_stage",
		"expected_parts": 9,
		"expected_triangles": 3146,
	},
]

func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	var failures: Array[String] = []
	for asset_index in range(FAB_ASSETS.size()):
		var asset: Dictionary = FAB_ASSETS[asset_index]
		var path := String(asset["path"])
		if not ResourceLoader.exists(path):
			failures.append("%s: converted GLB missing" % asset["name"])
			continue

		var packed_scene := load(path) as PackedScene
		if packed_scene == null:
			failures.append("%s: Godot did not import the GLB as PackedScene" % asset["name"])
			continue

		var instance := packed_scene.instantiate()
		instance.name = String(asset["name"])
		instance.position.x = -0.62 if asset_index == 0 else 0.62
		add_child(instance)

		var audit := _audit_fab_asset(instance)
		print("FAB STUDIO ASSET AUDIT %s: %s" % [asset["name"], JSON.stringify(audit)])
		if int(audit["mesh_node_count"]) != int(asset["expected_parts"]):
			failures.append(
				"%s: expected %d mesh parts, imported %d"
				% [asset["name"], int(asset["expected_parts"]), int(audit["mesh_node_count"])]
			)
		if int(audit["triangle_count"]) != int(asset["expected_triangles"]):
			failures.append(
				"%s: expected %d triangles, imported %d"
				% [asset["name"], int(asset["expected_triangles"]), int(audit["triangle_count"])]
			)
		if int(audit["surfaces_with_materials"]) != int(audit["surface_count"]):
			failures.append("%s: one or more imported surfaces has no material" % asset["name"])

	var camera_frame := PreviewFraming.frame_camera(self, 1.08)
	var preview_camera := find_child("Camera3D", true, false) as Camera3D
	if preview_camera != null:
		preview_camera.position += Vector3(0.7, 0.7, 0.0)
		preview_camera.look_at(camera_frame.get("bounds_center", Vector3.ZERO), Vector3.UP)

	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		get_tree().quit(1)

	else:
		call_deferred("_capture_review_screenshot")


func _capture_review_screenshot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	ScreenshotCapture.save_viewport(get_viewport(), "studio_geometry.png")


func _audit_fab_asset(root: Node) -> Dictionary:
	var mesh_nodes := root.find_children("*", "MeshInstance3D", true, false)
	var triangle_count := 0
	var surface_count := 0
	var materials_found := 0
	for mesh_variant in mesh_nodes:
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			surface_count += 1
			if mesh_instance.get_active_material(surface_index) != null:
				materials_found += 1
			var surface_arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_index)
			var index_data = surface_arrays[Mesh.ARRAY_INDEX]
			if index_data is PackedInt32Array:
				triangle_count += index_data.size() / 3
			elif index_data is PackedInt64Array:
				triangle_count += index_data.size() / 3
			else:
				var vertex_data = surface_arrays[Mesh.ARRAY_VERTEX]
				if vertex_data is PackedVector3Array:
					triangle_count += vertex_data.size() / 3

	return {
		"mesh_node_count": mesh_nodes.size(),
		"surface_count": surface_count,
		"surfaces_with_materials": materials_found,
		"triangle_count": triangle_count,
	}
