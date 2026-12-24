extends Node3D

const HELMET_NAMES: Array[String] = [
	"helmet_bills",
	"helmet_f7_54",
	"helmet_football_helmet",
	"helmet_football_helmet_2",
	"helmet_helmet",
	"helmet_speedflex54",
]
const HELMET_DIRECTORY := "res://assets/equipment/helmets/fbx/"

func _ready() -> void:
	var failures: Array[String] = []
	var summaries: Array[Dictionary] = []
	var total_mesh_nodes := 0
	var total_surfaces := 0
	var total_triangles := 0

	for helmet_index in range(HELMET_NAMES.size()):
		var helmet_name := HELMET_NAMES[helmet_index]
		var path := HELMET_DIRECTORY + helmet_name + ".fbx"
		if not ResourceLoader.exists(path):
			failures.append("%s: original FBX asset is missing." % helmet_name)
			continue

		var packed_scene := load(path) as PackedScene
		if packed_scene == null:
			failures.append("%s: Godot did not import as PackedScene." % helmet_name)
			continue

		var instance := packed_scene.instantiate()
		instance.name = helmet_name
		instance.position = Vector3(float((helmet_index % 3) - 1) * 1.4, 0.0, -float(helmet_index / 3) * 1.8)
		add_child(instance)

		var mesh_nodes := instance.find_children("*", "MeshInstance3D", true, false)
		var surfaces := 0
		var material_surfaces := 0
		var triangles := 0
		var textures_found := 0
		var surface_details: Array[Dictionary] = []
		var combined_bounds := AABB()
		var has_bounds := false

		for mesh_variant in mesh_nodes:
			var mesh_instance := mesh_variant as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			var mesh := mesh_instance.mesh
			for surface_index in range(mesh.get_surface_count()):
				surfaces += 1
				var material := mesh_instance.get_active_material(surface_index)
				var surface_name: String = mesh.surface_get_name(surface_index)
				surface_details.append({
					"mesh_node": mesh_instance.name,
					"surface_name": surface_name,
					"material_name": material.resource_name if material != null else "<null>",
					"material_type": material.get_class() if material != null else "null",
				})
				if material != null:
					material_surfaces += 1
					if material is StandardMaterial3D and (material as StandardMaterial3D).albedo_texture != null:
						textures_found += 1
				var arrays: Array = mesh.surface_get_arrays(surface_index)
				var index_data: Variant = arrays[Mesh.ARRAY_INDEX]
				if index_data is PackedInt32Array or index_data is PackedInt64Array:
					triangles += index_data.size() / 3
				else:
					var vertex_data: Variant = arrays[Mesh.ARRAY_VERTEX]
					if vertex_data is PackedVector3Array:
						triangles += vertex_data.size() / 3
			var mesh_bounds := mesh.get_aabb()
			var transformed_bounds := mesh_bounds
			transformed_bounds.position = mesh_instance.transform * mesh_bounds.position
			if not has_bounds:
				combined_bounds = transformed_bounds
				has_bounds = true
			else:
				combined_bounds = combined_bounds.merge(transformed_bounds)

		total_mesh_nodes += mesh_nodes.size()
		total_surfaces += surfaces
		total_triangles += triangles
		var bounds_size := combined_bounds.size if has_bounds else Vector3.ZERO
		var valid_bounds := bounds_size.x > 0.0001 and bounds_size.y > 0.0001 and bounds_size.z > 0.0001
		var summary := {
			"name": helmet_name,
			"mesh_node_count": mesh_nodes.size(),
			"surface_count": surfaces,
			"surfaces_with_materials": material_surfaces,
			"surfaces_with_albedo_textures": textures_found,
			"surface_details": surface_details,
			"triangle_count": triangles,
			"bounds_size": bounds_size,
			"nonzero_bounds": valid_bounds,
		}
		summaries.append(summary)
		print("ORIGINAL HELMET AUDIT %s: %s" % [helmet_name, JSON.stringify(summary)])

		if mesh_nodes.is_empty() or surfaces == 0 or triangles == 0:
			failures.append("%s: no imported geometry." % helmet_name)
		if material_surfaces != surfaces:
			failures.append("%s: one or more original surfaces has no imported material." % helmet_name)
		if not valid_bounds:
			failures.append("%s: imported bounds are zero-sized." % helmet_name)

	print("HELMET ASSET LIBRARY AUDIT: ", JSON.stringify({
		"helmet_count": summaries.size(),
		"mesh_node_count": total_mesh_nodes,
		"surface_count": total_surfaces,
		"triangle_count": total_triangles,
		"helmets": summaries,
	}))

	if summaries.size() != HELMET_NAMES.size():
		failures.append("Expected all six original helmet models.")
	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		get_tree().quit(1)
