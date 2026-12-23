extends Node

const SIDELINE_ANIMATION_PATH := "res://assets/animations/peopleanim2_sideliners.json"
const EXPECTED_ACTORS := ["nathan", "manuel", "sophia"]
const EXPECTED_CLIPS_PER_ACTOR := 23

func _ready() -> void:
	if not FileAccess.file_exists(SIDELINE_ANIMATION_PATH):
		push_error("Original Renderpeople sideline animation pack is missing.")
		get_tree().quit(1)
		return

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SIDELINE_ANIMATION_PATH))
	if not parsed is Dictionary:
		push_error("Could not parse original Renderpeople sideline animation JSON.")
		get_tree().quit(1)
		return

	var actors: Dictionary = parsed
	var failures: Array[String] = []
	var total_clips := 0
	var total_tracks := 0
	var total_keys := 0
	var actor_summaries: Array[Dictionary] = []

	for actor_name in EXPECTED_ACTORS:
		if not actors.has(actor_name):
			failures.append("Missing original sideline actor pack: " + actor_name)
			continue
		var actor_clips: Variant = actors[actor_name]
		if not actor_clips is Dictionary:
			failures.append("%s: clip pack is not an object" % actor_name)
			continue
		var actor_track_count := 0
		var actor_key_count := 0
		for clip_name_variant in actor_clips.keys():
			var clip_name := String(clip_name_variant)
			var clip_data: Variant = actor_clips[clip_name_variant]
			if not clip_data is Dictionary:
				failures.append("%s/%s: clip is not an object" % [actor_name, clip_name])
				continue
			var tracks: Variant = clip_data.get("tracks", [])
			if not tracks is Array or tracks.is_empty():
				failures.append("%s/%s: animation has no tracks" % [actor_name, clip_name])
				continue
			total_clips += 1
			actor_track_count += tracks.size()
			for track_variant in tracks:
				if track_variant is Dictionary:
					var times: Variant = track_variant.get("times", [])
					if times is Array:
						actor_key_count += times.size()
		if actor_clips.size() != EXPECTED_CLIPS_PER_ACTOR:
			failures.append(
				"%s: expected %d clips, found %d"
				% [actor_name, EXPECTED_CLIPS_PER_ACTOR, actor_clips.size()]
			)
		total_tracks += actor_track_count
		total_keys += actor_key_count
		actor_summaries.append({
			"actor": actor_name,
			"clip_count": actor_clips.size(),
			"track_count": actor_track_count,
			"key_count": actor_key_count,
		})

	print("ORIGINAL SIDELINE ANIMATION PACK AUDIT: ", JSON.stringify({
		"actor_count": actors.size(),
		"clip_count": total_clips,
		"track_count": total_tracks,
		"key_count": total_keys,
		"actors": actor_summaries,
	}))

	if actors.size() != EXPECTED_ACTORS.size():
		failures.append("The sideline animation JSON contains unexpected/missing actor packs.")
	if total_clips != EXPECTED_ACTORS.size() * EXPECTED_CLIPS_PER_ACTOR:
		failures.append("The sideline animation JSON does not contain all 69 source clips.")

	if not failures.is_empty():
		for failure in failures:
			push_error(failure)
		get_tree().quit(1)
