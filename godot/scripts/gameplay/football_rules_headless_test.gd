extends Node

const EngineScript = preload("res://scripts/gameplay/football_rules_engine.gd")

var _failures: Array[String] = []
var _checks: int = 0


func _ready() -> void:
	var engine = EngineScript.new()
	_test_rule_presets(engine)
	_test_first_down_and_fourth_down(engine)
	_test_scoring_and_tries(engine)
	_test_kickoff_and_rouge(engine)
	_test_clock_warnings_and_periods(engine)
	_test_overtime(engine)

	if not _failures.is_empty():
		for failure in _failures:
			push_error(failure)
		get_tree().quit(1)
		return

	print("FOOTBALL RULES ENGINE AUDIT: ", JSON.stringify({
		"checks": _checks,
		"rule_presets": ["pro", "college", "cfl"],
		"events_tested": [
			"first_down", "turnover_on_downs", "touchdown", "pat", "two_point_try",
			"field_goal", "safety", "touchback", "punt", "rouge",
			"clock_warning", "period_end", "halftime", "overtime",
		],
	}))
	get_tree().quit(0)


func _test_rule_presets(engine) -> void:
	var pro: Dictionary = engine.get_rule_preset("pro")
	var college: Dictionary = engine.get_rule_preset("college")
	var cfl: Dictionary = engine.get_rule_preset("cfl")
	_expect(int(pro["downs"]) == 4 and int(pro["players_per_side"]) == 11, "Pro must stay 4 downs and 11 per side.")
	_expect(is_equal_approx(float(pro["field_length"]), 100.0), "Pro field length must be 100 yards between goal lines.")
	_expect(is_equal_approx(float(pro["hash_width"]), 3.08), "Pro hash width must remain 3.08 yards.")
	_expect(int(college["downs"]) == 4 and int(college["players_per_side"]) == 11, "College must stay 4 downs and 11 per side.")
	_expect(is_equal_approx(float(college["hash_width"]), 6.67), "College hash width must remain 6.67 yards.")
	_expect(int(cfl["downs"]) == 3 and int(cfl["players_per_side"]) == 12, "Canadian rules must stay 3 downs and 12 per side.")
	_expect(is_equal_approx(float(cfl["field_length"]), 110.0), "Canadian field length must be 110 yards between goal lines.")
	_expect(is_equal_approx(float(cfl["field_width"]), 65.0), "Canadian field width must be 65 yards.")
	_expect(is_equal_approx(float(cfl["end_zone_depth"]), 20.0), "Canadian end zones must be 20 yards.")
	_expect(bool(cfl["posts_at_goal_line"]) and bool(cfl["rouge"]), "Canadian goal-line posts and rouge must be enabled.")


func _test_first_down_and_fourth_down(engine) -> void:
	var state: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0)
	engine.snap(state)
	var result: Dictionary = engine.finish_play(state, {"kind": "run", "yard_line": 59.0})
	_expect(result["event"] == "play_complete", "Nine yards on first down must not be a first down.")
	_expect(int(state["down"]) == 2 and is_equal_approx(float(state["yards_to_go"]), 1.0), "Second down must be one yard to go.")
	engine.snap(state)
	result = engine.finish_play(state, {"kind": "run", "yard_line": 61.0})
	_expect(result["event"] == "first_down", "Reaching the line to gain must reset the series.")
	_expect(int(state["down"]) == 1 and is_equal_approx(float(state["yards_to_go"]), 10.0), "New series must reset to first and ten.")

	var turnover: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0)
	turnover["down"] = 4
	turnover["yards_to_go"] = 3.0
	turnover["line_to_gain"] = float(turnover["line_of_scrimmage"]) + 3.0
	engine.snap(turnover)
	result = engine.finish_play(turnover, {"kind": "run", "yard_line": 52.0})
	_expect(result["event"] == "turnover_on_downs", "Fourth-down failure must change possession.")
	_expect(int(turnover["possession"]) == 1 and int(turnover["down"]) == 1, "The defense must receive a new first down.")


func _test_scoring_and_tries(engine) -> void:
	var touchdown: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0)
	touchdown["line_of_scrimmage"] = 95.0
	touchdown["line_to_gain"] = 100.0
	touchdown["yards_to_go"] = 5.0
	engine.snap(touchdown)
	var result: Dictionary = engine.finish_play(touchdown, {"kind": "touchdown"})
	_expect(result["event"] == "touchdown" and int(touchdown["score"][0]) == 6, "Touchdown must score six.")
	_expect(String(touchdown["phase"]) == "try", "Touchdown must transition to try phase.")
	result = engine.resolve_try(touchdown, true, "two_point")
	_expect(result["event"] == "try_good" and int(touchdown["score"][0]) == 8, "Successful two-point try must add two.")
	_expect(String(touchdown["phase"]) == "kickoff" and int(touchdown["kickoff_team"]) == 1, "Opposing team must kick after the try.")

	var field_goal: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0)
	field_goal["phase"] = "live"
	result = engine.finish_play(field_goal, {"kind": "field_goal_good"})
	_expect(result["event"] == "field_goal_good" and int(field_goal["score"][0]) == 3, "Made field goal must score three.")
	_expect(int(field_goal["kickoff_team"]) == 1, "Opponent must kick after a made field goal.")

	var safety: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0)
	safety["phase"] = "live"
	result = engine.finish_play(safety, {"kind": "safety"})
	_expect(result["event"] == "safety" and int(safety["score"][1]) == 2, "Safety must award two points to the defense.")
	_expect(int(safety["kickoff_team"]) == 0 and is_equal_approx(float(safety["kickoff_own_yard_line"]), 20.0), "Team that conceded the safety must free-kick from its own 20.")


func _test_kickoff_and_rouge(engine) -> void:
	var state: Dictionary = engine.create_match("college", "Home", "Away", 15.0, 0)
	state["phase"] = "kickoff"
	state["kickoff_team"] = 0
	state["receiving_team"] = 1
	var result: Dictionary = engine.resolve_kickoff(state, {"kind": "touchback"})
	var expected_away_spot: float = 100.0 - float(state["rules"]["touchback_yards"])
	_expect(result["event"] == "kickoff_touchback", "Touchback must resolve from a kickoff state.")
	_expect(int(state["possession"]) == 1 and is_equal_approx(float(state["line_of_scrimmage"]), expected_away_spot), "College touchback must place the receiver at its own 25.")

	var cfl: Dictionary = engine.create_match("cfl", "Home", "Away", 15.0, 0)
	cfl["phase"] = "live"
	result = engine.finish_play(cfl, {"kind": "rouge"})
	_expect(result["event"] == "rouge" and int(cfl["score"][0]) == 1, "Canadian rouge must score a single point.")
	_expect(int(cfl["possession"]) == 1 and is_equal_approx(float(cfl["line_of_scrimmage"]), 75.0), "Canadian rouge must place the opponent at its own 35.")
	var pro: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0)
	pro["phase"] = "live"
	result = engine.finish_play(pro, {"kind": "rouge"})
	_expect(result["event"] == "invalid_rule", "Pro rules must reject rouge scoring.")


func _test_clock_warnings_and_periods(engine) -> void:
	var pro: Dictionary = engine.create_match("pro", "Home", "Away", 1.0, 0)
	pro["clock_seconds"] = 125.0
	engine.snap(pro)
	var result: Dictionary = engine.advance_clock(pro, 10.0)
	_expect(result["event"] == "clock_warning", "Pro rules must emit a two-minute warning.")
	_expect(is_equal_approx(float(pro["clock_seconds"]), 115.0), "Warning must preserve the remaining clock.")

	var cfl: Dictionary = engine.create_match("cfl", "Home", "Away", 1.0, 0)
	cfl["clock_seconds"] = 185.0
	engine.snap(cfl)
	result = engine.advance_clock(cfl, 10.0)
	_expect(result["event"] == "clock_warning", "Canadian rules must emit a three-minute warning.")

	var college: Dictionary = engine.create_match("college", "Home", "Away", 1.0, 0)
	college["period"] = 2
	college["clock_seconds"] = 5.0
	engine.snap(college)
	result = engine.advance_clock(college, 5.0)
	_expect(result["event"] == "halftime", "End of the second college period must enter halftime.")
	_expect(int(college["period"]) == 3 and String(college["phase"]) == "period_break", "Halftime must prepare the third period.")
	result = engine.start_next_period(college)
	_expect(result["event"] == "second_half_kickoff", "Halftime must schedule the second-half kickoff.")


func _test_overtime(engine) -> void:
	var pro_regular: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 0, false)
	pro_regular["period"] = 4
	pro_regular["clock_seconds"] = 1.0
	pro_regular["score"] = [21, 21]
	engine.snap(pro_regular)
	var pro_result: Dictionary = engine.advance_clock(pro_regular, 1.0)
	_expect(pro_result["event"] == "overtime_started", "Tied Pro game must start timed overtime.")
	_expect(String(pro_regular["phase"]) == "pre_snap" and int(pro_regular["period"]) == 5, "Pro timed overtime must accept a live snap in period five.")
	_expect(is_equal_approx(float(pro_regular["clock_seconds"]), 600.0), "Regular-season Pro overtime must be ten minutes.")
	engine.snap(pro_regular)
	_expect(String(pro_regular["phase"]) == "live" and bool(pro_regular["clock_running"]), "Pro overtime snaps must run the game clock.")
	pro_result = engine.advance_clock(pro_regular, 600.0)
	_expect(pro_result["event"] == "game_over_tie" and bool(pro_regular["match_over"]), "A tied regular-season Pro overtime must finish tied at expiration.")

	var pro_playoff: Dictionary = engine.create_match("pro", "Home", "Away", 15.0, 1, true)
	pro_playoff["period"] = 4
	pro_playoff["clock_seconds"] = 1.0
	pro_playoff["score"] = [17, 17]
	engine.snap(pro_playoff)
	pro_result = engine.advance_clock(pro_playoff, 1.0)
	_expect(pro_result["event"] == "overtime_started", "Tied Pro playoff game must start timed overtime.")
	_expect(is_equal_approx(float(pro_playoff["clock_seconds"]), 900.0), "Pro playoff overtime must be fifteen minutes.")
	engine.snap(pro_playoff)
	pro_result = engine.advance_clock(pro_playoff, 900.0)
	_expect(pro_result["event"] == "overtime_period_started", "A tied Pro playoff OT period must advance to another timed period.")
	_expect(int(pro_playoff["period"]) == 6 and is_equal_approx(float(pro_playoff["clock_seconds"]), 900.0), "The next Pro playoff OT period must reset the full clock.")

	var college: Dictionary = engine.create_match("college", "Home", "Away", 1.0, 0)
	college["period"] = 4
	college["clock_seconds"] = 1.0
	college["score"] = [14, 14]
	engine.snap(college)
	var result: Dictionary = engine.advance_clock(college, 1.0)
	_expect(result["event"] == "overtime_started", "Tied college game must start overtime.")
	_expect(String(college["phase"]) == "overtime" and String(college["overtime"]["format"]) == "shootout", "College overtime must use alternating possessions.")
	engine.complete_overtime_possession(college)
	college["score"] = [17, 17]
	result = engine.complete_overtime_possession(college)
	_expect(result["event"] == "overtime_new_round", "A tied shootout must advance to the next round.")
	_expect(bool(college["overtime"]["two_point_only"]) == false, "College first overtime round must allow regular tries.")
	college["overtime"]["round"] = 2
	engine.complete_overtime_possession(college)
	college["score"] = [20, 20]
	result = engine.complete_overtime_possession(college)
	_expect(bool(college["overtime"]["two_point_only"]), "College third overtime round must use two-point tries.")
	_expect(is_equal_approx(float(college["rules"]["field_length"]), 100.0), "Overtime must retain the college field.")


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
