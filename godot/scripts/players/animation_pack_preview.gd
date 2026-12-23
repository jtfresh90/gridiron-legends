extends Node3D

const ANIMATION_PACK_PATH := "res://assets/animations/anims.glb"

func _ready() -> void:
	if not ResourceLoader.exists(ANIMATION_PACK_PATH):
		push_error("Original animation GLB is missing; run the asset extraction workflow.")
		get_tree().quit(1)
		return

	var packed_scene := load(ANIMATION_PACK_PATH) as PackedScene
	if packed_scene == null:
		push_error("Godot did not import the original animation GLB as a PackedScene.")
		get_tree().quit(1)
		return

	var animation_root := packed_scene.instantiate()
	animation_root.name = "OriginalAnimationPack"
	add_child(animation_root)
	var audit := _audit_animation_pack(animation_root)
	print("ORIGINAL ANIMATION PACK AUDIT: ", JSON.stringify(audit))

	if int(audit["animation_player_count"]) == 0:
		push_error("No AnimationPlayer was imported from the original animation GLB.")
		get_tree().quit(1)
	elif int(audit["clip_count"]) == 0 or int(audit["track_count"]) == 0:
		push_error("The original animation GLB imported without playable animation tracks.")
		get_tree().quit(1)


func _audit_animation_pack(root: Node) -> Dictionary:
	var animation_players := root.find_children("*", "AnimationPlayer", true, false)
	var skeleton_nodes := root.find_children("*", "Skeleton3D", true, false)
	var clip_count := 0
	var track_count := 0
	var transform_track_count := 0
	var clip_samples: Array[String] = []
	var track_path_samples: Array[String] = []
	var skeleton_bones := 0
	var skeleton_names: Array[String] = []

	for skeleton_variant in skeleton_nodes:
		var skeleton := skeleton_variant as Skeleton3D
		if skeleton == null:
			continue
		skeleton_bones += skeleton.get_bone_count()
		skeleton_names.append(skeleton.name)

	for player_variant in animation_players:
		var player := player_variant as AnimationPlayer
		if player == null:
			continue
		for animation_name in player.get_animation_list():
			var animation := player.get_animation(animation_name)
			if animation == null:
				continue
			clip_count += 1
			if clip_samples.size() < 20:
				clip_samples.append(String(animation_name))
			for track_index in range(animation.get_track_count()):
				track_count += 1
				var track_type := animation.track_get_type(track_index)
				if track_type == Animation.TYPE_POSITION_3D or track_type == Animation.TYPE_ROTATION_3D or track_type == Animation.TYPE_SCALE_3D:
					transform_track_count += 1
				if track_path_samples.size() < 20:
					track_path_samples.append(String(animation.track_get_path(track_index)))

	return {
		"animation_player_count": animation_players.size(),
		"clip_count": clip_count,
		"track_count": track_count,
		"transform_track_count": transform_track_count,
		"skeleton_count": skeleton_nodes.size(),
		"skeleton_bone_count": skeleton_bones,
		"skeleton_names": skeleton_names,
		"clip_samples": clip_samples,
		"track_path_samples": track_path_samples,
	}
