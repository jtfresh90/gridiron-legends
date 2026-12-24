extends Node3D

const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")

const ACTORS: Array[Dictionary] = [
	{
		"name": "nathan",
		"shirt_tint": Color("#f1f2f3"),
		"pants_tint": Color("#20252d"),
		"model": "res://assets/characters/sideline/nathan.glb",
		"diffuse": "res://assets/characters/sideline/nathan_dif.jpg",
		"mask": "res://assets/characters/sideline/nathan_mask.png",
		"animation_source": "nathan",
	},
	{
		"name": "manuel",
		"model": "res://assets/characters/sideline/manuel.glb",
		"diffuse": "res://assets/characters/sideline/manuel_dif.jpg",
		"mask": "res://assets/characters/sideline/manuel_mask.png",
		"animation_source": "manuel",
		"shirt_tint": Color("#315b9b"),
		"pants_tint": Color("#252a32"),
	},
	{
		"name": "sophia",
		"shirt_tint": Color("#315b9b"),
		"pants_tint": Color("#252a32"),
		"model": "res://assets/characters/sideline/sophia.glb",
		"diffuse": "res://assets/characters/sideline/sophia_dif.jpg",
		"mask": "res://assets/characters/sideline/sophia_mask.png",
		"animation_source": "sophia",
	},
	{
		"name": "eric",
		"shirt_tint": Color("#f2f2f2"),
		"pants_tint": Color("#20252d"),
		"model": "res://assets/commentators/rp_eric.glb",
		"diffuse": "res://assets/commentators/rp_eric_dif.jpg",
		"mask": "res://assets/commentators/rp_eric_mask.jpg",
		"animation_source": "nathan",
	},
	{
		"name": "carla",
		"shirt_tint": Color("#315b9b"),
		"pants_tint": Color("#252a32"),
		"model": "res://assets/commentators/rp_carla.glb",
		"diffuse": "res://assets/commentators/rp_carla_dif.jpg",
		"mask": "res://assets/commentators/rp_carla_mask.jpg",
		"animation_source": "sophia",
	},
	{
		"name": "claudia",
		"shirt_tint": Color("#315b9b"),
		"pants_tint": Color("#252a32"),
		"model": "res://assets/commentators/rp_claudia.glb",
		"diffuse": "res://assets/commentators/rp_claudia_dif.jpg",
		"mask": "res://assets/commentators/rp_claudia_mask.jpg",
		"animation_source": "sophia",
	},
]
const LEGACY_PACK_PATH := "res://assets/animations/peopleanim2_sideliners.json"
const STAFF_PACK_PATH := "res://assets/animations/staffanim_sideliners.json"
const CLOTHING_SHADER_PATH := "res://shaders/renderpeople_clothing.gdshader"

var _failures: Array[String] = []


func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	var legacy := _read_json_dictionary(LEGACY_PACK_PATH)
	var staff := _read_json_dictionary(STAFF_PACK_PATH)
	if legacy.is_empty() or staff.is_empty():
		get_tree().quit(1)
		return

	var actor_count := 0
	var animated_actor_count := 0
	var total_animation_count := 0
	var summaries: Array[Dictionary] = []

	for actor_index in range(ACTORS.size()):
		var actor_data: Dictionary = ACTORS[actor_index]
		var actor_name := String(actor_data["name"])
		var animation_source := String(actor_data["animation_source"])
		var model_path := String(actor_data["model"])
		if not ResourceLoader.exists(model_path):
			_failures.append("%s: original GLB model is missing." % actor_name)
			continue
		var packed_scene := load(model_path) as PackedScene
		if packed_scene == null:
			_failures.append("%s: Godot did not import the original Renderpeople GLB." % actor_name)
			continue

		var actor_root := packed_scene.instantiate()
		actor_root.name = "OriginalSideline_" + actor_name
		actor_root.position = Vector3(
			(float(actor_index) - (float(ACTORS.size()) - 1.0) * 0.5) * 68.0,
			0.0,
			0.0
		)
		add_child(actor_root)
		var orientation_audit := PreviewFraming.orient_renderpeople_actor(actor_root)
		if orientation_audit.is_empty():
			_failures.append("%s: legacy Renderpeople upright orientation could not be derived." % actor_name)

		var skeleton_nodes := actor_root.find_children("*", "Skeleton3D", true, false)
		if skeleton_nodes.is_empty():
			_failures.append("%s: GLB has no Skeleton3D." % actor_name)
			continue
		var skeleton := skeleton_nodes[0] as Skeleton3D
		var bone_set: Dictionary = {}
		for bone_index in range(skeleton.get_bone_count()):
			bone_set[String(skeleton.get_bone_name(bone_index))] = true

		var texture_audit := _apply_original_textures(actor_root, actor_data)
		var actor_player := AnimationPlayer.new()
		actor_player.name = "SidelineAnimationPlayer"
		actor_player.root_node = NodePath("..")
		actor_root.add_child(actor_player)

		var library := AnimationLibrary.new()
		var legacy_clips: Dictionary = legacy.get(animation_source, {})
		var staff_clips: Dictionary = staff.get(animation_source, {})
		var clip_count := 0
		var track_count := 0
		var mapped_track_count := 0
		var skeleton_path := actor_root.get_path_to(skeleton)

		for clip_name_variant in legacy_clips.keys():
			var clip_name := String(clip_name_variant)
			var converted := _convert_clip(legacy_clips[clip_name_variant], bone_set, skeleton_path)
			if converted.get_track_count() == 0:
				_failures.append("%s/%s: legacy actor clip has no matched skeleton tracks." % [actor_name, clip_name])
				continue
			var add_error := library.add_animation(clip_name, converted)
			if add_error != OK:
				_failures.append("%s/%s: could not add legacy animation (%s)." % [actor_name, clip_name, error_string(add_error)])
				continue
			clip_count += 1
			track_count += converted.get_track_count()
			mapped_track_count += converted.get_track_count()

		# The source loader merges STAFFANIM after PANIM and does not replace
		# actor clips with the same name; mirror that order exactly.
		for clip_name_variant in staff_clips.keys():
			var clip_name := String(clip_name_variant)
			if library.has_animation(clip_name):
				continue
			var converted := _convert_clip(staff_clips[clip_name_variant], bone_set, skeleton_path)
			if converted.get_track_count() == 0:
				_failures.append("%s/%s: compact staff clip has no matched skeleton tracks." % [actor_name, clip_name])
				continue
			var add_error := library.add_animation(clip_name, converted)
			if add_error != OK:
				_failures.append("%s/%s: could not add staff animation (%s)." % [actor_name, clip_name, error_string(add_error)])
				continue
			clip_count += 1
			track_count += converted.get_track_count()
			mapped_track_count += converted.get_track_count()

		var library_error := actor_player.add_animation_library("", library)
		if library_error != OK:
			_failures.append("%s: failed to register actor animation library (%s)." % [actor_name, error_string(library_error)])
			continue

		var animated := _test_actor_pose(actor_player, skeleton, actor_name, "ref_td")
		var staff_animated := _test_actor_pose(actor_player, skeleton, actor_name, "coach_pace")
		if animated and staff_animated:
			animated_actor_count += 1
		else:
			_failures.append("%s: both original and compact staff animations must deform the actor rig." % actor_name)
		# The pose tests deliberately advance two clips. Restore the original
		# bind pose before the review render so each actor faces the camera.
		actor_player.stop()
		skeleton.reset_bone_poses()
		skeleton.force_update_all_bone_transforms()

		actor_count += 1
		total_animation_count += clip_count
		summaries.append({
			"actor": actor_name,
			"skeleton_bones": skeleton.get_bone_count(),
			"mesh_node_count": actor_root.find_children("*", "MeshInstance3D", true, false).size(),
			"animation_count": clip_count,
			"track_count": track_count,
			"matched_track_count": mapped_track_count,
			"texture_audit": texture_audit,
			"orientation_audit": orientation_audit,
			"legacy_clip_test": animated,
			"staff_clip_test": staff_animated,
		})

	var result := {
		"actor_count": actor_count,
		"animated_actor_count": animated_actor_count,
		"animation_count": total_animation_count,
		"actors": summaries,
	}
	print("SIDELINE CHARACTER AND ANIMATION AUDIT: ", JSON.stringify(result))

	if actor_count != ACTORS.size():
		_failures.append("Expected all six original sideline and broadcast characters.")
	if animated_actor_count != ACTORS.size():
		_failures.append("Not all six Renderpeople characters passed both animation tests.")
	if total_animation_count != ACTORS.size() * 41:
		_failures.append("Expected 41 merged actor clips per character (246 total).")

	PreviewFraming.frame_camera(self, 1.55, -1.0)

	if not _failures.is_empty():
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)

	else:
		call_deferred("_capture_review_screenshot")


func _capture_review_screenshot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	ScreenshotCapture.save_viewport(get_viewport(), "sideline_cast.png")


func _read_json_dictionary(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_failures.append("Missing animation data file: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		_failures.append("Invalid JSON animation pack: " + path)
		return {}
	return parsed


func _convert_clip(
	clip_data: Variant,
	bone_set: Dictionary,
	skeleton_path: NodePath
) -> Animation:
	var animation := Animation.new()
	if not clip_data is Dictionary:
		return animation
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
		var bone_name := track_name.substr(0, separator)
		var property_name := track_name.substr(separator + 1)
		if not bone_set.has(bone_name):
			continue

		var source_type := String(source_track.get("type", ""))
		var track_type: Animation.TrackType
		if source_type == "quaternion" and property_name == "quaternion":
			track_type = Animation.TYPE_ROTATION_3D
		elif source_type == "vector" and property_name == "position":
			track_type = Animation.TYPE_POSITION_3D
		else:
			continue

		var times: Variant = source_track.get("times", [])
		var values: Variant = source_track.get("values", [])
		var width := 4 if track_type == Animation.TYPE_ROTATION_3D else 3
		if not times is Array or not values is Array or values.size() != times.size() * width:
			continue

		var new_track_index := animation.add_track(track_type)
		animation.track_set_path(
			new_track_index,
			NodePath(str(skeleton_path) + ":" + bone_name)
		)
		animation.track_set_interpolation_type(new_track_index, Animation.INTERPOLATION_LINEAR)
		for key_index in range(times.size()):
			var key_time := float(times[key_index])
			var offset := key_index * width
			if track_type == Animation.TYPE_ROTATION_3D:
				animation.track_insert_key(
					new_track_index,
					key_time,
					Quaternion(
						float(values[offset]),
						float(values[offset + 1]),
						float(values[offset + 2]),
						float(values[offset + 3])
					)
				)
			else:
				animation.track_insert_key(
					new_track_index,
					key_time,
					Vector3(
						float(values[offset]),
						float(values[offset + 1]),
						float(values[offset + 2])
					)
				)
	return animation


func _test_actor_pose(player: AnimationPlayer, skeleton: Skeleton3D, actor: String, clip_name: String) -> bool:
	if not player.has_animation(clip_name):
		_failures.append("%s: missing animation '%s'." % [actor, clip_name])
		return false
	skeleton.reset_bone_poses()
	player.stop()
	player.play(clip_name)
	player.advance(0.0)
	var animation := player.get_animation(clip_name)
	player.advance(minf(maxf(animation.length * 0.35, 0.05), 0.75))
	skeleton.force_update_all_bone_transforms()
	var changed := 0
	for bone_index in range(skeleton.get_bone_count()):
		var pose := skeleton.get_bone_pose_rotation(bone_index)
		if absf(pose.dot(Quaternion.IDENTITY)) < 0.99999:
			changed += 1
	print("SIDELINE ACTOR POSE %s/%s: %d bones" % [actor, clip_name, changed])
	return changed > 0


func _apply_original_textures(actor_root: Node, actor_data: Dictionary) -> Dictionary:
	var actor_name := String(actor_data["name"])
	var diffuse_path := String(actor_data["diffuse"])
	var mask_path := String(actor_data["mask"])
	var diffuse := load(diffuse_path) as Texture2D if ResourceLoader.exists(diffuse_path) else null
	var mask := load(mask_path) as Texture2D if ResourceLoader.exists(mask_path) else null
	var clothing_shader := load(CLOTHING_SHADER_PATH) as Shader if ResourceLoader.exists(CLOTHING_SHADER_PATH) else null
	if diffuse == null:
		_failures.append("%s: original diffuse texture is missing." % actor_name)
	if mask == null:
		_failures.append("%s: original RGB clothing mask is missing." % actor_name)
	if clothing_shader == null:
		_failures.append("Original Renderpeople clothing shader is missing.")
	if diffuse != null and mask != null and clothing_shader != null:
		var shirt_tint: Color = actor_data.get("shirt_tint", Color.WHITE)
		var pants_tint: Color = actor_data.get("pants_tint", Color.WHITE)
		var hair_tint: Color = actor_data.get("hair_tint", Color.WHITE)
		var mesh_nodes := actor_root.find_children("*", "MeshInstance3D", true, false)
		var material_count := 0
		for mesh_variant in mesh_nodes:
			var mesh_instance := mesh_variant as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var material := ShaderMaterial.new()
				material.shader = clothing_shader
				material.set_shader_parameter("diffuse_texture", diffuse)
				material.set_shader_parameter("mask_texture", mask)
				material.set_shader_parameter("shirt_tint", shirt_tint)
				material.set_shader_parameter("pants_tint", pants_tint)
				material.set_shader_parameter("hair_tint", hair_tint)
				mesh_instance.set_surface_override_material(surface_index, material)
				material_count += 1
		actor_root.set_meta("original_clothing_mask", mask)
		return {
			"diffuse_loaded": true,
			"mask_loaded": true,
			"mask_channels": ["shirt_red", "pants_green", "hair_blue"],
			"material_count": material_count,
			"shirt_tint": shirt_tint,
			"pants_tint": pants_tint,
			"diffuse_dimensions": diffuse.get_size(),
			"mask_dimensions": mask.get_size(),
		}
	return {
		"diffuse_loaded": diffuse != null,
		"mask_loaded": mask != null,
		"shader_loaded": clothing_shader != null,
		"diffuse_dimensions": diffuse.get_size() if diffuse != null else Vector2i.ZERO,
		"mask_dimensions": mask.get_size() if mask != null else Vector2i.ZERO,
	}

func _fail(message: String) -> void:
	_failures.append(message)
