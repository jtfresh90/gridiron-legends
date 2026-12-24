extends RefCounted
## Attaches the original Fab cap mesh to a Renderpeople or Mixamo head bone.
## The imported cap geometry remains full resolution; only its transform/material change.

const CAP_SCENE_PATH := "res://assets/equipment/caps/fab_cap.glb"
const HEAD_BONE_CANDIDATES: Array[String] = ["mixamorigHead", "head"]
const CAP_SCALE := Vector3(0.37, 0.33, 0.375)
const CAP_WORLD_OFFSET := Vector3(0.0, 0.06, 0.04)
const SOURCE_GEOMETRY_Z_OFFSET := 0.165


static func attach_cap(actor_root: Node3D, color: Color) -> Dictionary:
	if actor_root == null:
		return {"ok": false, "error": "Character root is null."}
	if not ResourceLoader.exists(CAP_SCENE_PATH):
		return {"ok": false, "error": "Original Fab cap GLB is missing: " + CAP_SCENE_PATH}
	var cap_scene := load(CAP_SCENE_PATH) as PackedScene
	if cap_scene == null:
		return {"ok": false, "error": "Godot could not import the original Fab cap GLB."}

	var skeletons := actor_root.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return {"ok": false, "error": "Character has no Skeleton3D."}
	var skeleton := skeletons[0] as Skeleton3D
	var head_bone := ""
	var head_index := -1
	for candidate in HEAD_BONE_CANDIDATES:
		head_index = skeleton.find_bone(candidate)
		if head_index >= 0:
			head_bone = candidate
			break
	if head_index < 0:
		return {"ok": false, "error": "Character skeleton has no supported head bone (%s)." % ", ".join(HEAD_BONE_CANDIDATES)}

	var actor_scale := skeleton.global_transform.basis.get_scale().x
	if actor_scale <= 0.000001:
		return {"ok": false, "error": "Character scale is invalid for cap fitting."}

	var attachment := BoneAttachment3D.new()
	attachment.name = "OriginalFabCapAttachment"
	attachment.bone_name = head_bone
	skeleton.add_child(attachment)

	var cap_root := cap_scene.instantiate() as Node3D
	if cap_root == null:
		attachment.queue_free()
		return {"ok": false, "error": "Original Fab cap scene root is not Node3D."}
	cap_root.name = "OriginalFabCap"
	attachment.add_child(cap_root)
	cap_root.scale = CAP_SCALE / actor_scale
	cap_root.position = CAP_WORLD_OFFSET / actor_scale
	cap_root.rotation.y = 0.0

	var mesh_count := 0
	var triangle_count := 0
	for mesh_variant in cap_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		mesh_count += 1
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
			if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
				triangle_count += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.84
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh_instance.material_override = material
		# Source cap geometry is flipped before a final 180-degree head-facing
		# rotation; those rotations cancel in the original web implementation.
		mesh_instance.position.z += SOURCE_GEOMETRY_Z_OFFSET

	if mesh_count == 0:
		attachment.queue_free()
		return {"ok": false, "error": "Original Fab cap contains no MeshInstance3D."}

	return {
		"ok": true,
		"bone": head_bone,
		"bone_index": head_index,
		"mesh_nodes": mesh_count,
		"triangles": triangle_count,
		"actor_scale": actor_scale,
		"attachment": attachment,
		"cap": cap_root,
	}
