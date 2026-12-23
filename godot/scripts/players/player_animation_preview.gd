extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const PLAYER_PATH := "res://assets/characters/player.glb"
const GLB_ANIMATION_PATH := "res://assets/animations/anims.glb"
const FBX_DIRECTORY := "res://assets/animations/fbx/"
const PLAYER_EXTRA_CLIPS_PATH := "res://assets/animations/peopleanim2_player.json"
const SUPPLEMENTAL_CLIPS_PATH := "res://assets/animations/mixamo82.json"
const STAFF_CLIPS_PATH := "res://assets/animations/staffanim_player.json"

# This is the exact source mapping used by the legacy game's CLIPS table.
const FBX_CLIPS: Array[Dictionary] = [
	{"key": "idle", "file": "idle", "family": "b"},
	{"key": "run", "file": "running", "family": "b"},
	{"key": "jog", "file": "jogging", "family": "b"},
	{"key": "back", "file": "running_backward", "family": "b"},
	{"key": "sl", "file": "strafe_left", "family": "b"},
	{"key": "sr", "file": "strafe_right", "family": "b"},
	{"key": "tackle", "file": "tackle", "family": "b"},
	{"key": "fall", "file": "falling_down", "family": "b"},
	{"key": "getup", "file": "getting_up", "family": "b"},
	{"key": "kick", "file": "kick", "family": "b"},
	{"key": "cheer", "file": "celebration", "family": "b"},
	{"key": "catch", "file": "football_catch", "family": "m"},
	{"key": "stance", "file": "football_stance", "family": "m"},
	{"key": "hike", "file": "football_hike", "family": "m"},
	{"key": "def", "file": "defender", "family": "m"},
	{"key": "throw", "file": "quarterback_pass", "family": "m"},
	{"key": "rcatch", "file": "receiver_catch", "family": "m"},
	{"key": "def2", "file": "defender_2", "family": "m"},
	{"key": "punt", "file": "drop_kick", "family": "m"},
]

var _failures: Array[String] = []
var _target_skeleton: Skeleton3D
var _skeleton_path := NodePath()
var _bone_set: Dictionary = {}
var _target_hip_y := 104.0
var _preview_animation_player: AnimationPlayer


func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	var player_scene := load(PLAYER_PATH) as PackedScene
	if player_scene == null:
		_fail("Could not load the original player GLB.")
		return

	var player_root := player_scene.instantiate()
	player_root.name = "OriginalFullQualityPlayer"
	add_child(player_root)

	var skeleton_nodes := player_root.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		_fail("The original player GLB has no Skeleton3D.")
		return
	_target_skeleton = skeleton_nodes[0] as Skeleton3D
	_skeleton_path = player_root.get_path_to(_target_skeleton)
	for bone_index in range(_target_skeleton.get_bone_count()):
		_bone_set[String(_target_skeleton.get_bone_name(bone_index))] = true

	var hip_index := _find_bone("mixamorigHips")
	if hip_index >= 0:
		var hip_rest := _target_skeleton.get_bone_rest(hip_index)
		if hip_rest.origin.y > 20.0:
			_target_hip_y = hip_rest.origin.y

	var animation_player := AnimationPlayer.new()
	_preview_animation_player = animation_player
	animation_player.name = "PlayerAnimationPlayer"
	animation_player.root_node = NodePath("..")
	player_root.add_child(animation_player)

	var library := AnimationLibrary.new()
	var glb_count := _load_glb_animation_pack(library)
	var fbx_count := _load_fbx_clips(library)
	var player_extra_count := _load_threejs_json_pack(
		library,
		PLAYER_EXTRA_CLIPS_PATH,
		"x_",
		false,
		1.0
	)
	var supplemental_count := _load_threejs_json_pack(
		library,
		SUPPLEMENTAL_CLIPS_PATH,
		"x_",
		false,
		1.0
	)
	var staff_count := _load_threejs_json_pack(
		library,
		STAFF_CLIPS_PATH,
		"staff_",
		false,
		1.0
	)
	var add_error := animation_player.add_animation_library("", library)
	if add_error != OK:
		_fail("Could not register the retargeted player animation library: %s" % error_string(add_error))
		return

	var clip_names := animation_player.get_animation_list()
	var track_total := 0
	for clip_name in clip_names:
		var clip := animation_player.get_animation(clip_name)
		if clip != null:
			track_total += clip.get_track_count()

	var summary := {
		"target_skeleton_path": str(_skeleton_path),
		"target_bone_count": _target_skeleton.get_bone_count(),
		"target_hip_y": _target_hip_y,
		"glb_clips": glb_count,
		"fbx_clips": fbx_count,
		"additional_mixamo_clips": player_extra_count,
		"supplemental_mixamo_clips": supplemental_count,
		"staff_animation_clips": staff_count,
		"retargeted_clip_count": clip_names.size(),
		"retargeted_track_count": track_total,
		"clip_names": clip_names,
	}
	print("PLAYER ANIMATION LIBRARY BUILD: ", JSON.stringify(summary))

	if glb_count != 29:
		_fail("Expected 29 original GLB animation clips; retargeted %d." % glb_count)
	if fbx_count != FBX_CLIPS.size():
		_fail("Expected %d legacy FBX clips; retargeted %d." % [FBX_CLIPS.size(), fbx_count])
	if player_extra_count != 35:
		_fail("Expected 35 original additional player clips; retargeted %d." % player_extra_count)
	if supplemental_count != 8:
		_fail("Expected 8 original supplemental Mixamo clips; retargeted %d." % supplemental_count)
	if staff_count != 14:
		_fail("Expected 14 original compact staff clips; retargeted %d." % staff_count)
	var expected_total := glb_count + fbx_count + player_extra_count + supplemental_count + staff_count
	if clip_names.size() != expected_total or expected_total != 105:
		_fail("The combined player library does not contain all 105 original source clips.")

	_validate_live_pose(animation_player, "run")
	_validate_live_pose(animation_player, "x_carry_run")
	_validate_live_pose(animation_player, "staff_coach_pace")
	_validate_live_pose(animation_player, "run")

	if not _failures.is_empty():
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)

	else:
		call_deferred("_capture_review_screenshot")


func _capture_review_screenshot() -> void:
	# Football movement is driven by the match simulation, not by translating
	# the whole player off the preview stage. Preserve all joint rotations but
	# disable the preview-only Hips.position track for a centered action pose.
	if _preview_animation_player != null and _preview_animation_player.has_animation("run"):
		var run_animation := _preview_animation_player.get_animation("run")
		for track_index in range(run_animation.get_track_count()):
			if run_animation.track_get_type(track_index) != Animation.TYPE_POSITION_3D:
				continue
			if String(run_animation.track_get_path(track_index)).ends_with(":mixamorigHips"):
				run_animation.track_set_enabled(track_index, false)
		_target_skeleton.reset_bone_poses()
		_preview_animation_player.stop()
		_preview_animation_player.play("run")
		_preview_animation_player.advance(0.0)
		_preview_animation_player.advance(0.34)
		_target_skeleton.force_update_all_bone_transforms()
		PreviewFraming.frame_camera(self, 1.5)

	await get_tree().process_frame
	await get_tree().process_frame
	ScreenshotCapture.save_viewport(get_viewport(), "player_animation.png")


func _load_glb_animation_pack(library: AnimationLibrary) -> int:
	var pack_scene := load(GLB_ANIMATION_PATH) as PackedScene
	if pack_scene == null:
		_fail("Godot could not load the original 29-clip GLB animation pack.")
		return 0

	var pack_root := pack_scene.instantiate()
	add_child(pack_root)
	var source_players := pack_root.find_children("*", "AnimationPlayer", true, false)
	if source_players.is_empty():
		_fail("The original GLB animation pack has no AnimationPlayer.")
		remove_child(pack_root)
		pack_root.free()
		return 0

	var source_player := source_players[0] as AnimationPlayer
	var hip_scale := 1.0
	for clip_name in source_player.get_animation_list():
		var source_animation := source_player.get_animation(clip_name)
		if source_animation == null:
			continue
		var first_hip_y := _first_hips_position_y(source_animation)
		if first_hip_y > 1.0:
			hip_scale = _target_hip_y / first_hip_y
			break

	var loaded := 0
	for clip_name in source_player.get_animation_list():
		var source_animation := source_player.get_animation(clip_name)
		if source_animation == null:
			continue
		var output_name := "x_" + String(clip_name)
		var retargeted := _filter_and_rebase(source_animation, hip_scale)
		if retargeted.get_track_count() == 0:
			_fail("The GLB source clip '%s' produced no player tracks." % clip_name)
			continue
		var error_code := library.add_animation(output_name, retargeted)
		if error_code != OK:
			_fail("Could not add GLB animation '%s': %s" % [output_name, error_string(error_code)])
			continue
		loaded += 1

	remove_child(pack_root)
	pack_root.free()
	return loaded


func _load_threejs_json_pack(
	library: AnimationLibrary,
	path: String,
	prefix: String,
	legacy_fix_clip: bool,
	hip_scale: float
) -> int:
	if not FileAccess.file_exists(path):
		_fail("Original Three.js animation JSON pack is missing: " + path)
		return 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		_fail("Could not parse original Three.js animation pack: " + path)
		return 0

	var clips: Dictionary = parsed
	var loaded := 0
	for clip_name_variant in clips.keys():
		var clip_name := String(clip_name_variant)
		var clip_data: Variant = clips[clip_name_variant]
		if not clip_data is Dictionary:
			_fail("%s: animation '%s' is not an object." % [path, clip_name])
			continue
		var converted := _convert_threejs_json_clip(clip_data, legacy_fix_clip, hip_scale)
		if converted.get_track_count() == 0:
			_fail("%s: animation '%s' produced no player tracks." % [path, clip_name])
			continue
		var output_name := prefix + clip_name
		var error_code := library.add_animation(output_name, converted)
		if error_code != OK:
			_fail("Could not add JSON animation '%s': %s" % [output_name, error_string(error_code)])
			continue
		loaded += 1
	return loaded


func _convert_threejs_json_clip(
	clip_data: Dictionary,
	legacy_fix_clip: bool,
	hip_scale: float
) -> Animation:
	var animation := Animation.new()
	animation.length = float(clip_data.get("duration", 0.0))
	animation.loop_mode = Animation.LOOP_LINEAR
	var tracks: Variant = clip_data.get("tracks", [])
	if not tracks is Array:
		return animation

	for source_track_variant in tracks:
		if not source_track_variant is Dictionary:
			continue
		var source_track: Dictionary = source_track_variant
		var track_name := String(source_track.get("name", ""))
		var separator := track_name.rfind(".")
		if separator < 0:
			continue
		var source_bone := track_name.substr(0, separator)
		var property_name := track_name.substr(separator + 1)
		var bone_name := _canonical_bone_name(source_bone)
		if not bone_name.begins_with("mixamorig") or not _bone_set.has(bone_name):
			continue
		if legacy_fix_clip and _is_finger_bone(bone_name):
			continue
		if property_name == "scale":
			continue
		if property_name == "position" and legacy_fix_clip and bone_name != "mixamorigHips":
			continue

		var source_type := String(source_track.get("type", ""))
		var output_type: Animation.TrackType
		if source_type == "quaternion" and property_name == "quaternion":
			output_type = Animation.TYPE_ROTATION_3D
		elif source_type == "vector" and property_name == "position":
			output_type = Animation.TYPE_POSITION_3D
		else:
			continue

		var times: Variant = source_track.get("times", [])
		var values: Variant = source_track.get("values", [])
		var value_width := 4 if output_type == Animation.TYPE_ROTATION_3D else 3
		if not times is Array or not values is Array or values.size() != times.size() * value_width:
			continue

		var track_index := animation.add_track(output_type)
		animation.track_set_path(
			track_index,
			NodePath(str(_skeleton_path) + ":" + bone_name)
		)
		animation.track_set_interpolation_type(track_index, Animation.INTERPOLATION_LINEAR)

		for key_index in range(times.size()):
			var key_time := float(times[key_index])
			var value_offset := key_index * value_width
			if output_type == Animation.TYPE_ROTATION_3D:
				var rotation := Quaternion(
					float(values[value_offset]),
					float(values[value_offset + 1]),
					float(values[value_offset + 2]),
					float(values[value_offset + 3])
				)
				animation.track_insert_key(track_index, key_time, rotation)
			else:
				var position := Vector3(
					float(values[value_offset]),
					float(values[value_offset + 1]),
					float(values[value_offset + 2])
				)
				if legacy_fix_clip:
					position = Vector3(0.0, position.y * hip_scale, 0.0)
				animation.track_insert_key(track_index, key_time, position)

	return animation


func _load_fbx_clips(library: AnimationLibrary) -> int:
	var idle_source := _load_longest_fbx_animation("idle")
	if idle_source == null:
		_fail("Could not read the original idle FBX clip to derive its hip normalization.")
		return 0
	var idle_hip_y := _first_hips_position_y(idle_source)
	var body_scale := _target_hip_y / idle_hip_y if idle_hip_y > 1.0 else 0.43
	var mocap_scale := _target_hip_y / 104.275

	var loaded := 0
	for entry in FBX_CLIPS:
		var source_animation := _load_longest_fbx_animation(String(entry["file"]))
		if source_animation == null:
			_fail("Could not load the original FBX animation '%s'." % entry["file"])
			continue

		var hip_scale := body_scale if String(entry["family"]) == "b" else mocap_scale
		var retargeted := _filter_and_rebase(source_animation, hip_scale)
		if retargeted.get_track_count() == 0:
			_fail("FBX source clip '%s' produced no player tracks." % entry["file"])
			continue

		var output_name := String(entry["key"])
		var error_code := library.add_animation(output_name, retargeted)
		if error_code != OK:
			_fail("Could not add FBX animation '%s': %s" % [output_name, error_string(error_code)])
			continue
		loaded += 1

	return loaded


func _load_longest_fbx_animation(file_stem: String) -> Animation:
	var path := FBX_DIRECTORY + file_stem + ".fbx"
	var packed_scene := load(path) as PackedScene
	if packed_scene == null:
		return null
	var instance := packed_scene.instantiate()
	add_child(instance)

	var animation_players := instance.find_children("*", "AnimationPlayer", true, false)
	if animation_players.is_empty():
		remove_child(instance)
		instance.free()
		return null

	var source_player := animation_players[0] as AnimationPlayer
	var longest: Animation
	for animation_name in source_player.get_animation_list():
		var candidate := source_player.get_animation(animation_name)
		if candidate != null and (longest == null or candidate.length > longest.length):
			longest = candidate

	var result: Animation
	if longest != null:
		result = longest.duplicate(true) as Animation

	remove_child(instance)
	instance.free()
	return result


func _filter_and_rebase(source: Animation, hip_scale: float) -> Animation:
	var output := source.duplicate(true) as Animation
	if output == null:
		return Animation.new()

	for track_index in range(output.get_track_count() - 1, -1, -1):
		var track_type := output.track_get_type(track_index)
		if track_type != Animation.TYPE_POSITION_3D and track_type != Animation.TYPE_ROTATION_3D:
			output.remove_track(track_index)
			continue

		var source_path := String(output.track_get_path(track_index))
		var separator := source_path.rfind(":")
		if separator < 0:
			output.remove_track(track_index)
			continue
		var source_bone := source_path.substr(separator + 1)
		var bone_name := _canonical_bone_name(source_bone)
		if not bone_name.begins_with("mixamorig") or not _bone_set.has(bone_name):
			output.remove_track(track_index)
			continue
		if _is_finger_bone(bone_name):
			output.remove_track(track_index)
			continue

		if track_type == Animation.TYPE_POSITION_3D and bone_name != "mixamorigHips":
			output.remove_track(track_index)
			continue

		output.track_set_path(
			track_index,
			NodePath(str(_skeleton_path) + ":" + bone_name)
		)

		if track_type == Animation.TYPE_POSITION_3D:
			for key_index in range(output.track_get_key_count(track_index)):
				var key_value: Variant = output.track_get_key_value(track_index, key_index)
				if key_value is Vector3:
					var fixed_position := Vector3(
						0.0,
						key_value.y * hip_scale,
						0.0
					)
					output.track_set_key_value(track_index, key_index, fixed_position)

	return output


func _first_hips_position_y(animation: Animation) -> float:
	for track_index in range(animation.get_track_count()):
		if animation.track_get_type(track_index) != Animation.TYPE_POSITION_3D:
			continue
		var source_path := String(animation.track_get_path(track_index))
		var separator := source_path.rfind(":")
		if separator < 0:
			continue
		if _canonical_bone_name(source_path.substr(separator + 1)) != "mixamorigHips":
			continue
		if animation.track_get_key_count(track_index) == 0:
			continue
		var value: Variant = animation.track_get_key_value(track_index, 0)
		if value is Vector3:
			return value.y
	return 0.0


func _find_bone(bone_name: String) -> int:
	for bone_index in range(_target_skeleton.get_bone_count()):
		if String(_target_skeleton.get_bone_name(bone_index)) == bone_name:
			return bone_index
	return -1


func _canonical_bone_name(bone_name: String) -> String:
	if bone_name.begins_with("mixamorig_"):
		return "mixamorig" + bone_name.trim_prefix("mixamorig_")
	return bone_name


func _is_finger_bone(bone_name: String) -> bool:
	return (
		bone_name.contains("HandIndex")
		or bone_name.contains("HandThumb")
		or bone_name.contains("HandMiddle")
		or bone_name.contains("HandRing")
		or bone_name.contains("HandPinky")
	)


func _validate_live_pose(animation_player: AnimationPlayer, clip_name: String) -> void:
	if not animation_player.has_animation(clip_name):
		_fail("Retargeted player library is missing '%s'." % clip_name)
		return

	_target_skeleton.reset_bone_poses()
	animation_player.stop()
	animation_player.play(clip_name)
	animation_player.advance(0.0)
	var clip := animation_player.get_animation(clip_name)
	var sample_time := minf(maxf(clip.length * 0.35, 0.05), 0.75)
	animation_player.advance(sample_time)
	_target_skeleton.force_update_all_bone_transforms()

	var changed_rotations := 0
	for bone_index in range(_target_skeleton.get_bone_count()):
		var pose_rotation := _target_skeleton.get_bone_pose_rotation(bone_index)
		if absf(pose_rotation.dot(Quaternion.IDENTITY)) < 0.99999:
			changed_rotations += 1

	print("PLAYER ANIMATION POSE TEST %s: %s" % [clip_name, JSON.stringify({
		"sample_time": sample_time,
		"changed_bone_rotations": changed_rotations,
		"track_count": clip.get_track_count(),
	})])
	if changed_rotations == 0:
		_fail("Retargeted clip '%s' did not change any player bone rotations." % clip_name)


func _fail(message: String) -> void:
	_failures.append(message)
