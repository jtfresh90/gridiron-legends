extends Node

const FBX_CLIPS: Array[String] = [
	"idle",
	"running",
	"jogging",
	"running_backward",
	"strafe_left",
	"strafe_right",
	"tackle",
	"falling_down",
	"getting_up",
	"kick",
	"celebration",
	"football_catch",
	"football_stance",
	"football_hike",
	"defender",
	"quarterback_pass",
	"receiver_catch",
	"defender_2",
	"drop_kick",
]

func _ready() -> void:
	var missing: Array[String] = []
	var failures: Array[String] = []
	var total_clips := 0
	var total_tracks := 0
	var total_transform_tracks := 0
	var imported_skeleton_bones := 0

	for clip_name in FBX_CLIPS:
		var path := "res://assets/animations/fbx/%s.fbx" % clip_name
		if not ResourceLoader.exists(path):
			missing.append(clip_name)
			continue

		var packed_scene := load(path) as PackedScene
		if packed_scene == null:
			failures.append("%s: Godot did not import as PackedScene" % clip_name)
			continue

		var instance := packed_scene.instantiate()
		instance.name = "FBX_" + clip_name
		add_child(instance)

		var animation_players := instance.find_children("*", "AnimationPlayer", true, false)
		var skeleton_nodes := instance.find_children("*", "Skeleton3D", true, false)
		var clip_count := 0
		var track_count := 0
		var transform_track_count := 0
		for skeleton_variant in skeleton_nodes:
			var skeleton := skeleton_variant as Skeleton3D
			if skeleton != null:
				imported_skeleton_bones = max(imported_skeleton_bones, skeleton.get_bone_count())

		for player_variant in animation_players:
			var player := player_variant as AnimationPlayer
			if player == null:
				continue
			for animation_name in player.get_animation_list():
				var animation := player.get_animation(animation_name)
				if animation == null:
					continue
				clip_count += 1
				for track_index in range(animation.get_track_count()):
					track_count += 1
					var track_type := animation.track_get_type(track_index)
					if track_type == Animation.TYPE_POSITION_3D or track_type == Animation.TYPE_ROTATION_3D or track_type == Animation.TYPE_SCALE_3D:
						transform_track_count += 1

		print(
			"FBX CLIP AUDIT %s: %s"
			% [clip_name, JSON.stringify({
				"animation_player_count": animation_players.size(),
				"skeleton_count": skeleton_nodes.size(),
				"animation_count": clip_count,
				"track_count": track_count,
				"transform_track_count": transform_track_count,
			})]
		)

		if animation_players.is_empty() or clip_count == 0 or track_count == 0 or transform_track_count == 0:
			failures.append("%s: no imported playable transform animation tracks" % clip_name)
		total_clips += clip_count
		total_tracks += track_count
		total_transform_tracks += transform_track_count

	print("FBX ANIMATION LIBRARY AUDIT: ", JSON.stringify({
		"source_clip_count": FBX_CLIPS.size(),
		"imported_source_files": FBX_CLIPS.size() - missing.size() - failures.size(),
		"animation_count": total_clips,
		"track_count": total_tracks,
		"transform_track_count": total_transform_tracks,
		"max_skeleton_bones": imported_skeleton_bones,
		"missing": missing,
		"failures": failures,
	}))

	if not missing.is_empty() or not failures.is_empty():
		for item in missing:
			push_error("Missing original FBX animation: " + item)
		for item in failures:
			push_error(item)
		get_tree().quit(1)
