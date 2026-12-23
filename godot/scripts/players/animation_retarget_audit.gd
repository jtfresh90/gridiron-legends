extends Node3D

const PLAYER_PATH := "res://assets/characters/player.glb"
const ANIMATION_PACK_PATH := "res://assets/animations/anims.glb"
const FBX_CLIPS: Array[String] = [
	"idle", "running", "jogging", "running_backward", "strafe_left",
	"strafe_right", "tackle", "falling_down", "getting_up", "kick",
	"celebration", "football_catch", "football_stance", "football_hike",
	"defender", "quarterback_pass", "receiver_catch", "defender_2", "drop_kick",
]

var _target_skeleton: Skeleton3D
var _failures: Array[String] = []


func _ready() -> void:
	var player_scene := load(PLAYER_PATH) as PackedScene
	if player_scene == null:
		push_error("Could not load original player GLB for retarget audit.")
		get_tree().quit(1)
		return
	var player_root := player_scene.instantiate()
	add_child(player_root)
	var target_skeletons := player_root.find_children("*", "Skeleton3D", true, false)
	if target_skeletons.is_empty():
		push_error("Original player GLB has no Skeleton3D.")
		get_tree().quit(1)
		return
	_target_skeleton = target_skeletons[0] as Skeleton3D
	print("TARGET PLAYER SKELETON: ", JSON.stringify({
		"path": str(player_root.get_path_to(_target_skeleton)),
		"bone_count": _target_skeleton.get_bone_count(),
		"bone_names": _bone_names(_target_skeleton),
	}))

	var animation_pack := load(ANIMATION_PACK_PATH) as PackedScene
	if animation_pack == null:
		push_error("Could not load original 29-clip GLB animation pack.")
		get_tree().quit(1)
		return
	var animation_root := animation_pack.instantiate()
	add_child(animation_root)
	var pack_skeletons := animation_root.find_children("*", "Skeleton3D", true, false)
	if pack_skeletons.is_empty():
		push_error("Original GLB animation pack has no Skeleton3D.")
		get_tree().quit(1)
	else:
		_report_pair("anims.glb", pack_skeletons[0] as Skeleton3D)
	remove_child(animation_root)
	animation_root.free()

	for clip_name in FBX_CLIPS:
		var path := "res://assets/animations/fbx/%s.fbx" % clip_name
		var clip_scene := load(path) as PackedScene
		if clip_scene == null:
			_failures.append("%s: FBX did not load as PackedScene" % clip_name)
			continue
		var clip_root := clip_scene.instantiate()
		add_child(clip_root)
		var source_skeletons := clip_root.find_children("*", "Skeleton3D", true, false)
		if source_skeletons.is_empty():
			_failures.append("%s: FBX has no Skeleton3D" % clip_name)
		else:
			_report_pair(clip_name + ".fbx", source_skeletons[0] as Skeleton3D)
		remove_child(clip_root)
		clip_root.free()

	if not _failures.is_empty():
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)


func _report_pair(label: String, source: Skeleton3D) -> void:
	if source == null or _target_skeleton == null:
		return
	var source_bones := {}
	for bone_index in range(source.get_bone_count()):
		var canonical_name := _canonical_bone_name(String(source.get_bone_name(bone_index)))
		source_bones[canonical_name] = bone_index

	var target_names := _canonical_bone_names(_target_skeleton)
	var source_names := _canonical_bone_names(source)
	var missing_target: Array[String] = []
	var extra_source: Array[String] = []
	var parent_mismatches := 0
	var max_origin_delta := 0.0
	var max_rotation_delta_degrees := 0.0
	var max_scale_delta := 0.0
	var matched := 0

	for bone_index in range(_target_skeleton.get_bone_count()):
		var bone_name := _canonical_bone_name(String(_target_skeleton.get_bone_name(bone_index)))
		if not source_bones.has(bone_name):
			missing_target.append(bone_name)
			continue
		matched += 1
		var source_index: int = int(source_bones[bone_name])
		var target_parent := _canonical_bone_name(_parent_bone_name(_target_skeleton, bone_index))
		var source_parent := _canonical_bone_name(_parent_bone_name(source, source_index))
		if target_parent != source_parent:
			parent_mismatches += 1

		var target_rest := _target_skeleton.get_bone_rest(bone_index)
		var source_rest := source.get_bone_rest(source_index)
		max_origin_delta = max(max_origin_delta, target_rest.origin.distance_to(source_rest.origin))
		var target_rotation := target_rest.basis.get_rotation_quaternion()
		var source_rotation := source_rest.basis.get_rotation_quaternion()
		var cosine: float = clampf(abs(target_rotation.dot(source_rotation)), 0.0, 1.0)
		max_rotation_delta_degrees = max(
			max_rotation_delta_degrees,
			rad_to_deg(2.0 * acos(cosine))
		)
		max_scale_delta = max(
			max_scale_delta,
			target_rest.basis.get_scale().distance_to(source_rest.basis.get_scale())
		)

	for bone_name in source_names:
		if not target_names.has(bone_name):
			extra_source.append(bone_name)

	print("SKELETON RETARGET COMPATIBILITY %s: %s" % [label, JSON.stringify({
		"source_bones": source.get_bone_count(),
		"target_bones": _target_skeleton.get_bone_count(),
		"matched_bones": matched,
		"missing_target_bones": missing_target,
		"extra_source_bones": extra_source,
		"parent_mismatches": parent_mismatches,
		"max_rest_origin_delta": max_origin_delta,
		"max_rest_rotation_delta_degrees": max_rotation_delta_degrees,
		"max_rest_scale_delta": max_scale_delta,
	})])


func _bone_names(skeleton: Skeleton3D) -> Array[String]:
	var names: Array[String] = []
	for bone_index in range(skeleton.get_bone_count()):
		names.append(String(skeleton.get_bone_name(bone_index)))
	return names


func _canonical_bone_names(skeleton: Skeleton3D) -> Array[String]:
	var names: Array[String] = []
	for bone_index in range(skeleton.get_bone_count()):
		names.append(_canonical_bone_name(String(skeleton.get_bone_name(bone_index))))
	return names


func _canonical_bone_name(bone_name: String) -> String:
	if bone_name.begins_with("mixamorig_"):
		return "mixamorig" + bone_name.trim_prefix("mixamorig_")
	return bone_name


func _parent_bone_name(skeleton: Skeleton3D, bone_index: int) -> String:
	var parent_index := skeleton.get_bone_parent(bone_index)
	if parent_index < 0:
		return ""
	return String(skeleton.get_bone_name(parent_index))
