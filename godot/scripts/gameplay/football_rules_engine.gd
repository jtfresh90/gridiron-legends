extends RefCounted
class_name FootballRulesEngine

# These values are copied from the legacy RULES table. Field length is
# goal-line to goal-line; end zones are stored separately.
const RULE_PRESETS: Dictionary = {
	"pro": {
		"id": "pro", "name": "Pro",
		"field_length": 100.0, "field_width": 53.33, "end_zone_depth": 10.0,
		"downs": 4, "players_per_side": 11, "hash_width": 3.08,
		"kickoff_spot": 35.0, "touchback_yards": 35.0,
		"pat_distance": 15.0, "two_point_distance": 2.0,
		"posts_at_goal_line": false, "rouge": false,
		"overtime_format": "timed", "overtime_spot": 25.0,
		"max_overtime_rounds": 1, "warning_seconds": 120.0,
	},
	"college": {
		"id": "college", "name": "College",
		"field_length": 100.0, "field_width": 53.33, "end_zone_depth": 10.0,
		"downs": 4, "players_per_side": 11, "hash_width": 6.67,
		"kickoff_spot": 35.0, "touchback_yards": 25.0,
		"pat_distance": 3.0, "two_point_distance": 3.0,
		"posts_at_goal_line": false, "rouge": false,
		"overtime_format": "shootout", "overtime_spot": 25.0,
		"max_overtime_rounds": 99, "warning_seconds": 0.0,
	},
	"cfl": {
		"id": "cfl", "name": "Canadian",
		"field_length": 110.0, "field_width": 65.0, "end_zone_depth": 20.0,
		"downs": 3, "players_per_side": 12, "hash_width": 8.5,
		"kickoff_spot": 30.0, "touchback_yards": 35.0,
		"pat_distance": 25.0, "two_point_distance": 3.0,
		"posts_at_goal_line": true, "rouge": true,
		"overtime_format": "shootout", "overtime_spot": 35.0,
		"max_overtime_rounds": 2, "warning_seconds": 180.0,
	},
}


func get_rule_preset(rule_id: String) -> Dictionary:
	if not RULE_PRESETS.has(rule_id):
		return {}
	return (RULE_PRESETS[rule_id] as Dictionary).duplicate(true)


func get_rule_ids() -> Array[String]:
	return ["pro", "college", "cfl"]


func create_match(
	rule_id: String,
	home_name: String = "Home",
	away_name: String = "Away",
	quarter_minutes: float = 15.0,
	first_possession: int = 0,
	is_playoff: bool = false
) -> Dictionary:
	var rules: Dictionary = get_rule_preset(rule_id)
	if rules.is_empty():
		push_error("Unknown football rules preset: " + rule_id)
		return {}

	var length_seconds: float = maxf(60.0, quarter_minutes * 60.0)
	var first_team: int = clampi(first_possession, 0, 1)
	var state: Dictionary = {
		"rules": rules,
		"teams": [
			{"id": "home", "name": home_name},
			{"id": "away", "name": away_name},
		],
		"score": [0, 0],
		"team_stats": [
			{"first_downs": 0, "total_yards": 0, "pass_yards": 0, "rush_yards": 0, "sacks": 0},
			{"first_downs": 0, "total_yards": 0, "pass_yards": 0, "rush_yards": 0, "sacks": 0},
		],
		"period": 1,
		"quarter_seconds": length_seconds,
		"clock_seconds": length_seconds,
		"clock_running": false,
		"warning_periods_seen": [],
		"possession": first_team,
		"opening_receiving_team": first_team,
		"line_of_scrimmage": float(rules["field_length"]) * 0.5,
		"line_to_gain": 0.0,
		"down": 1,
		"yards_to_go": 10.0,
		"phase": "pre_snap",
		"try_type": "",
		"last_scoring_team": -1,
		"kickoff_team": -1,
		"receiving_team": -1,
		"kickoff_own_yard_line": float(rules["kickoff_spot"]),
		"last_event": "match_started",
		"last_message": "Match ready",
		"match_over": false,
		"is_playoff": is_playoff,
		"overtime": {},
		"last_play_gain": 0.0,
	}
	_set_series(state, first_team, float(rules["field_length"]) * 0.5)
	return state


func snapshot(state: Dictionary) -> Dictionary:
	return state.duplicate(true)


func snap(state: Dictionary) -> Dictionary:
	if bool(state.get("match_over", true)):
		return _event(state, "match_over", "The match is over")
	if String(state.get("phase", "")) != "pre_snap":
		return _event(state, "invalid_phase", "The ball is not ready to be snapped")
	state["phase"] = "live"
	state["clock_running"] = true
	return _event(state, "snap", "Play started")


# Outcome.kind values supported here are intentionally event-level. Player
# motion, ball flight, blocking and tackling will feed this rules service later.
func finish_play(state: Dictionary, outcome: Dictionary) -> Dictionary:
	if String(state.get("phase", "")) != "live":
		return _event(state, "invalid_phase", "A live play is required")

	var kind: String = String(outcome.get("kind", ""))
	var offense: int = int(state["possession"])
	var defense: int = 1 - offense
	var rules: Dictionary = state["rules"]
	var field_length: float = float(rules["field_length"])
	var yard_line: float = clampf(
		float(outcome.get("yard_line", state["line_of_scrimmage"])),
		0.0,
		field_length
	)
	state["clock_running"] = false
	state["last_play_gain"] = (yard_line - float(state["line_of_scrimmage"])) * _direction(offense)

	match kind:
		"run", "complete", "kneel", "sack", "out_of_bounds", "downed":
			return _resolve_scrimmage_down(state, offense, yard_line, kind)
		"incomplete":
			return _resolve_scrimmage_down(
				state, offense, float(state["line_of_scrimmage"]), kind
			)
		"touchdown":
			var scoring_team: int = clampi(int(outcome.get("scoring_team", offense)), 0, 1)
			_add_score(state, scoring_team, 6)
			state["last_scoring_team"] = scoring_team
			state["phase"] = "try"
			state["try_type"] = "pat_or_two"
			state["last_event"] = "touchdown"
			state["last_message"] = "Touchdown"
			return _event(state, "touchdown", "Touchdown", {"scoring_team": scoring_team})
		"safety":
			var scoring_safety: int = defense
			_add_score(state, scoring_safety, 2)
			state["last_scoring_team"] = scoring_safety
			_schedule_kickoff(state, offense, true)
			return _event(state, "safety", "Safety", {"scoring_team": scoring_safety})
		"interception", "fumble":
			var recovering_team: int = clampi(int(outcome.get("recovering_team", defense)), 0, 1)
			_change_possession(state, recovering_team, yard_line)
			return _event(state, kind, "Possession changed", {"recovering_team": recovering_team})
		"turnover_on_downs":
			_change_possession(state, defense, yard_line)
			return _event(state, "turnover_on_downs", "Turnover on downs")
		"field_goal_good":
			_add_score(state, offense, 3)
			state["last_scoring_team"] = offense
			_schedule_kickoff(state, defense, false)
			return _event(state, "field_goal_good", "Field goal is good", {"scoring_team": offense})
		"field_goal_missed":
			if bool(rules["rouge"]) and bool(outcome.get("deep", false)):
				_add_score(state, offense, 1)
				state["last_scoring_team"] = offense
				_change_possession_to_own_yard(state, defense, 35.0)
				return _event(state, "rouge", "Rouge — single point", {"scoring_team": offense})
			var missed_return_yard: float = clampf(
				float(outcome.get("return_yard", yard_line)), 0.0, field_length
			)
			_change_possession(state, defense, missed_return_yard)
			return _event(state, "field_goal_missed", "Field goal no good")
		"punt":
			if bool(outcome.get("rouge", false)) and bool(rules["rouge"]):
				_add_score(state, offense, 1)
				state["last_scoring_team"] = offense
				_change_possession_to_own_yard(state, defense, 35.0)
				return _event(state, "rouge", "Rouge — single point", {"scoring_team": offense})
			if bool(outcome.get("touchback", false)):
				_change_possession_to_own_yard(state, defense, float(rules["touchback_yards"]))
				return _event(state, "punt_touchback", "Punt touchback")
			var punt_return_yard: float = clampf(
				float(outcome.get("return_yard", yard_line)), 0.0, field_length
			)
			_change_possession(state, defense, punt_return_yard)
			return _event(state, "punt", "Punt and return")
		"touchback":
			var touchback_team: int = clampi(int(outcome.get("receiving_team", defense)), 0, 1)
			_change_possession_to_own_yard(state, touchback_team, float(rules["touchback_yards"]))
			return _event(state, "touchback", "Touchback")
		"rouge":
			if not bool(rules["rouge"]):
				return _event(state, "invalid_rule", "Rouge scoring is only available under Canadian rules")
			_add_score(state, offense, 1)
			state["last_scoring_team"] = offense
			_change_possession_to_own_yard(state, defense, 35.0)
			return _event(state, "rouge", "Rouge — single point", {"scoring_team": offense})
		_:
			return _event(state, "invalid_outcome", "Unsupported play result: " + kind)


func resolve_try(state: Dictionary, successful: bool, try_type: String = "pat") -> Dictionary:
	if String(state.get("phase", "")) != "try":
		return _event(state, "invalid_phase", "A scoring try is not pending")
	var scoring_team: int = int(state["last_scoring_team"])
	if try_type != "pat" and try_type != "two_point":
		return _event(state, "invalid_try", "Try type must be 'pat' or 'two_point'")
	if successful:
		var points: int = 1 if try_type == "pat" else 2
		_add_score(state, scoring_team, points)
	_schedule_kickoff(state, 1 - scoring_team, false)
	var event_name: String = "try_good" if successful else "try_failed"
	var message: String = "Extra point is good" if successful and try_type == "pat" else (
		"Two-point try is good" if successful else "Try failed"
	)
	return _event(state, event_name, message, {"scoring_team": scoring_team, "try_type": try_type})


func resolve_kickoff(state: Dictionary, outcome: Dictionary) -> Dictionary:
	if String(state.get("phase", "")) != "kickoff":
		return _event(state, "invalid_phase", "A kickoff is not pending")
	var kind: String = String(outcome.get("kind", "return"))
	var kicking_team: int = int(state["kickoff_team"])
	var receiving_team: int = int(state["receiving_team"])
	var rules: Dictionary = state["rules"]
	var field_length: float = float(rules["field_length"])
	match kind:
		"touchback":
			_change_possession_to_own_yard(state, receiving_team, float(rules["touchback_yards"]))
			return _event(state, "kickoff_touchback", "Kickoff touchback")
		"rouge":
			if not bool(rules["rouge"]):
				return _event(state, "invalid_rule", "Rouge scoring is only available under Canadian rules")
			_add_score(state, kicking_team, 1)
			state["last_scoring_team"] = kicking_team
			_change_possession_to_own_yard(state, receiving_team, 35.0)
			return _event(state, "kickoff_rouge", "Kickoff rouge", {"scoring_team": kicking_team})
		"onside_recovered":
			var recovery_team: int = clampi(int(outcome.get("recovering_team", kicking_team)), 0, 1)
			var recovery_yard: float = clampf(float(outcome.get("yard_line", _kickoff_absolute_yard(state))), 0.0, field_length)
			_change_possession(state, recovery_team, recovery_yard)
			return _event(state, "onside_recovery", "Onside kick recovered", {"recovering_team": recovery_team})
		"return":
			var return_yard: float = clampf(
				float(outcome.get("return_yard", _own_to_absolute(receiving_team, 25.0, field_length))),
				0.0,
				field_length
			)
			_change_possession(state, receiving_team, return_yard)
			return _event(state, "kickoff_return", "Kickoff returned")
		_:
			return _event(state, "invalid_outcome", "Unsupported kickoff result: " + kind)


func advance_clock(state: Dictionary, seconds: float) -> Dictionary:
	if seconds <= 0.0:
		return _event(state, "invalid_time", "Clock advance must be positive")
	if not bool(state.get("clock_running", false)):
		return _event(state, "clock_stopped", "The game clock is stopped")
	if String(state.get("phase", "")) != "live":
		return _event(state, "invalid_phase", "Game clock advances only during live play")
	var before: float = float(state["clock_seconds"])
	var after: float = maxf(0.0, before - seconds)
	state["clock_seconds"] = after
	var rules: Dictionary = state["rules"]
	var warning: float = float(rules["warning_seconds"])
	var warnings_seen: Array = state["warning_periods_seen"]
	if int(state["period"]) < 5 and warning > 0.0 and before > warning and after <= warning and not warnings_seen.has(int(state["period"])):
		warnings_seen.append(int(state["period"]))
		state["warning_periods_seen"] = warnings_seen
		state["last_event"] = "clock_warning"
		state["last_message"] = "Clock warning"
		return _event(state, "clock_warning", "Clock warning", {"seconds_remaining": after})
	if after <= 0.0:
		state["clock_running"] = false
		return _end_period(state)
	state["last_event"] = "clock_tick"
	return _event(state, "clock_tick", "Clock advanced", {"seconds_remaining": after})


func start_next_period(state: Dictionary) -> Dictionary:
	if String(state.get("phase", "")) != "period_break":
		return _event(state, "invalid_phase", "No period break is pending")
	var period: int = int(state["period"])
	if period == 3:
		# The team that received the opening kickoff kicks to the other team
		# after halftime, matching the legacy second-half kickoff flow.
		var halftime_kicking_team: int = int(state["opening_receiving_team"])
		_schedule_kickoff(state, halftime_kicking_team, false)
		return _event(state, "second_half_kickoff", "Second-half kickoff")
	state["phase"] = "pre_snap"
	return _event(state, "period_started", "Period started")


func complete_overtime_possession(state: Dictionary) -> Dictionary:
	if String(state.get("phase", "")) != "overtime":
		return _event(state, "invalid_phase", "No overtime possession is active")
	var overtime: Dictionary = state["overtime"]
	var team: int = int(overtime.get("active_team", state["possession"]))
	var done: Array = overtime.get("possessions_done", [false, false])
	done[team] = true
	overtime["possessions_done"] = done
	if not bool(done[0]) or not bool(done[1]):
		var next_team: int = 1 - team
		overtime["active_team"] = next_team
		_set_series(state, next_team, _own_to_absolute(
			next_team, float(state["rules"]["overtime_spot"]), float(state["rules"]["field_length"])
		))
		state["phase"] = "overtime"
		state["overtime"] = overtime
		return _event(state, "overtime_other_possession", "Other team receives its overtime possession")
	var score: Array = state["score"]
	if int(score[0]) != int(score[1]):
		state["match_over"] = true
		state["phase"] = "game_over"
		return _event(state, "overtime_winner", "Overtime winner declared")
	var next_round: int = int(overtime.get("round", 1)) + 1
	var rules: Dictionary = state["rules"]
	var max_rounds: int = int(rules["max_overtime_rounds"])
	if String(rules["overtime_format"]) == "shootout" and next_round > max_rounds and not bool(state["is_playoff"]):
		state["match_over"] = true
		state["phase"] = "game_over"
		return _event(state, "overtime_tie", "Maximum overtime rounds reached")
	overtime["round"] = next_round
	overtime["possessions_done"] = [false, false]
	overtime["active_team"] = 0
	overtime["two_point_only"] = String(rules["id"]) == "college" and next_round >= 3
	_set_series(state, 0, _own_to_absolute(
		0, float(rules["overtime_spot"]), float(rules["field_length"])
	))
	state["phase"] = "overtime"
	state["clock_running"] = false
	state["overtime"] = overtime
	return _event(state, "overtime_new_round", "Next overtime round", {
		"round": next_round,
		"two_point_only": bool(overtime["two_point_only"]),
	})


func resume_overtime_possession(state: Dictionary) -> Dictionary:
	if String(state.get("phase", "")) != "overtime":
		return _event(state, "invalid_phase", "No overtime period is active")
	var overtime: Dictionary = state["overtime"]
	var rules: Dictionary = state["rules"]
	var team: int = int(overtime.get("active_team", 0))
	var yard: float = _own_to_absolute(
		team, float(rules["overtime_spot"]), float(rules["field_length"])
	)
	_set_series(state, team, yard)
	state["phase"] = "overtime"
	return _event(state, "overtime_possession_ready", "Overtime possession ready", {"team": team})


func _resolve_scrimmage_down(state: Dictionary, offense: int, yard_line: float, kind: String) -> Dictionary:
	var old_los: float = float(state["line_of_scrimmage"])
	var gain: float = (yard_line - old_los) * _direction(offense)
	var to_go: float = float(state["yards_to_go"])
	var rules: Dictionary = state["rules"]
	var stats: Array = state["team_stats"]
	if gain >= to_go - 0.0001:
		stats[offense]["first_downs"] = int(stats[offense]["first_downs"]) + 1
		state["team_stats"] = stats
		_set_series(state, offense, yard_line)
		return _event(state, "first_down", "First down", {"gain": gain, "result": kind})
	if int(state["down"]) >= int(rules["downs"]):
		_change_possession(state, 1 - offense, yard_line)
		return _event(state, "turnover_on_downs", "Turnover on downs", {"gain": gain})
	state["line_of_scrimmage"] = yard_line
	state["down"] = int(state["down"]) + 1
	var remaining_to_goal: float = _distance_to_opponents_goal(offense, yard_line, float(rules["field_length"]))
	state["yards_to_go"] = minf(
		absf(float(state["line_to_gain"]) - yard_line),
		remaining_to_goal
	)
	state["phase"] = "pre_snap"
	state["clock_running"] = false
	var event_name: String = "incomplete" if kind == "incomplete" else "play_complete"
	var message: String = "Incomplete pass" if kind == "incomplete" else "Down advanced"
	return _event(state, event_name, message, {"gain": gain, "down": state["down"], "yards_to_go": state["yards_to_go"]})


func _end_period(state: Dictionary) -> Dictionary:
	var period: int = int(state["period"])
	var score: Array = state["score"]
	state["clock_running"] = false

	if period < 4:
		state["period"] = period + 1
		state["clock_seconds"] = float(state["quarter_seconds"])
		state["phase"] = "period_break"
		if period == 2:
			return _event(state, "halftime", "Halftime")
		return _event(state, "period_end", "End of period " + str(period))

	if int(score[0]) != int(score[1]):
		state["phase"] = "game_over"
		state["match_over"] = true
		return _event(state, "game_over", "Final")

	var rules: Dictionary = state["rules"]
	var overtime_format: String = String(rules["overtime_format"])
	if period >= 5 and overtime_format == "timed":
		if not bool(state["is_playoff"]):
			state["phase"] = "game_over"
			state["match_over"] = true
			return _event(state, "game_over_tie", "Final — overtime ended tied")

		var overtime: Dictionary = state["overtime"]
		var next_round: int = int(overtime.get("round", 1)) + 1
		var next_team: int = 1 - int(overtime.get("active_team", 0))
		overtime["round"] = next_round
		overtime["active_team"] = next_team
		overtime["possessions_done"] = [false, false]
		overtime["two_point_only"] = false
		state["overtime"] = overtime
		state["period"] = period + 1
		state["clock_seconds"] = float(state["quarter_seconds"])
		_set_series(
			state,
			next_team,
			_own_to_absolute(next_team, float(rules["overtime_spot"]), float(rules["field_length"]))
		)
		return _event(state, "overtime_period_started", "Next timed overtime period", {
			"round": next_round,
			"team": next_team,
		})

	_begin_overtime(state)
	return _event(state, "overtime_started", "Overtime")


func _begin_overtime(state: Dictionary) -> void:
	var rules: Dictionary = state["rules"]
	var format: String = String(rules["overtime_format"])
	var first_team: int = 0
	state["period"] = 5
	state["clock_running"] = false
	state["overtime"] = {
		"format": format,
		"round": 1,
		"active_team": first_team,
		"possessions_done": [false, false],
		"two_point_only": false,
	}
	if format == "timed":
		# The original Pro game uses a 10-minute regular-season OT and a
		# full 15-minute playoff OT. It is a clocked period with live snaps.
		var duration_scale: float = 1.0 if bool(state["is_playoff"]) else (2.0 / 3.0)
		state["clock_seconds"] = float(state["quarter_seconds"]) * duration_scale
		_set_series(
			state,
			first_team,
			_own_to_absolute(first_team, float(rules["overtime_spot"]), float(rules["field_length"]))
		)
		return

	state["clock_seconds"] = 0.0
	state["phase"] = "overtime"
	_set_series(
		state,
		first_team,
		_own_to_absolute(first_team, float(rules["overtime_spot"]), float(rules["field_length"]))
	)
	state["phase"] = "overtime"


func _schedule_kickoff(state: Dictionary, kicking_team: int, safety: bool) -> void:
	var rules: Dictionary = state["rules"]
	state["phase"] = "kickoff"
	state["clock_running"] = false
	state["kickoff_team"] = kicking_team
	state["receiving_team"] = 1 - kicking_team
	state["kickoff_own_yard_line"] = 20.0 if safety else float(rules["kickoff_spot"])
	state["possession"] = 1 - kicking_team


func _change_possession(state: Dictionary, new_team: int, yard_line: float) -> void:
	_set_series(state, new_team, yard_line)


func _change_possession_to_own_yard(state: Dictionary, new_team: int, own_yards: float) -> void:
	var length: float = float(state["rules"]["field_length"])
	_change_possession(state, new_team, _own_to_absolute(new_team, own_yards, length))


func _set_series(state: Dictionary, team: int, yard_line: float) -> void:
	var rules: Dictionary = state["rules"]
	var length: float = float(rules["field_length"])
	var line: float = clampf(yard_line, 0.0, length)
	var distance_to_goal: float = _distance_to_opponents_goal(team, line, length)
	var to_gain: float = minf(10.0, distance_to_goal)
	state["possession"] = team
	state["line_of_scrimmage"] = line
	state["down"] = 1
	state["yards_to_go"] = to_gain
	state["line_to_gain"] = line + _direction(team) * to_gain
	state["phase"] = "pre_snap"
	state["clock_running"] = false


func _distance_to_opponents_goal(team: int, yard_line: float, field_length: float) -> float:
	return field_length - yard_line if team == 0 else yard_line


func _direction(team: int) -> float:
	return 1.0 if team == 0 else -1.0


func _own_to_absolute(team: int, own_yards: float, field_length: float) -> float:
	return own_yards if team == 0 else field_length - own_yards


func _kickoff_absolute_yard(state: Dictionary) -> float:
	var rules: Dictionary = state["rules"]
	return _own_to_absolute(
		int(state["kickoff_team"]),
		float(state["kickoff_own_yard_line"]),
		float(rules["field_length"])
	)


func _add_score(state: Dictionary, team: int, points: int) -> void:
	var score: Array = state["score"]
	score[team] = int(score[team]) + points
	state["score"] = score


func _event(state: Dictionary, event_name: String, message: String, extra: Dictionary = {}) -> Dictionary:
	state["last_event"] = event_name
	state["last_message"] = message
	var result: Dictionary = {
		"event": event_name,
		"message": message,
		"state": state.duplicate(true),
	}
	for key in extra:
		result[key] = extra[key]
	return result
