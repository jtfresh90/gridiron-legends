extends Node

signal feature_selected(feature_id: String)

var active_feature_id: String = "overview"
var active_mode_id: String = ""
var selected_team_id: String = ""
var current_league: Dictionary = {}
var current_match: Dictionary = {}
var settings: Dictionary = {
	"render_quality": "high",
	"crowd_detail": "full",
	"player_model_detail": "full",
	"stadium_detail": "full",
	"commentary_enabled": true,
	"camera_shake": true
}
var session_seed: int = 0

func select_feature(feature_id: String) -> void:
	active_feature_id = feature_id
	feature_selected.emit(feature_id)

func set_session_seed(value: int) -> void:
	session_seed = value
