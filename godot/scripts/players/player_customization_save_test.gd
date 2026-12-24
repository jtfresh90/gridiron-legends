extends Node

const EquipmentService = preload("res://scripts/autoload/player_customization.gd")
const TEST_SLOT := 99

var _failed := false


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var service := EquipmentService.new()
	add_child(service)
	var payload := SaveSystem.load_slot(TEST_SLOT)
	payload["test_marker"] = "preserve-existing-data"
	_assert(SaveSystem.save_slot(payload, TEST_SLOT) == OK, "seed existing save payload")

	service._players = {"player.home.qb": {"helmet_id": "speedflex"}}
	_assert(service.get_or_create_helmet_id("player.home.qb", "f7") == "speedflex", "existing player choice overrides roster default")
	_assert(service.get_or_create_helmet_id("player.away.qb", "f7") == "f7", "new player receives side-specific default")

	var custom_options := {
		"shell_color": "#123456",
		"facemask_color": "#abcdef",
		"visor_enabled": true,
		"visor_tint": 2,
		"shell_finish": 1,
		"facemask_finish": 2,
		"chinstrap_color": "#e0b34a",
	}
	var customize_result: Dictionary = service.set_helmet_customization("player.home.qb", "f7", custom_options, null, false)
	_assert(bool(customize_result.get("ok", false)), "save validated per-player helmet appearance in memory")
	_assert(service.get_helmet_options("player.home.qb").get("shell_color") == "#123456", "per-player shell colour is stored")
	_assert(service.get_helmet_options("player.home.qb").get("visor_enabled") == true, "per-player visor toggle is stored")

	# Changing only the helmet model must not erase the saved appearance options.
	_assert(bool(service.set_helmet("player.home.qb", "speedflex", null, false).get("ok", false)), "switch helmet model")
	_assert(service.get_helmet_options("player.home.qb").get("shell_color") == "#123456", "helmet switch preserves shell colour")
	_assert(service.get_helmet_options("player.home.qb").get("visor_tint") == 2, "helmet switch preserves visor tint")

	_assert(not bool(service.set_helmet_customization("player.home.qb", "speedflex", {"shell_color": "not-a-colour"}, null, false).get("ok", false)), "reject invalid helmet colours")
	_assert(not bool(service.set_helmet("", "f7", null, false).get("ok", false)), "reject empty player IDs")
	_assert(not bool(service.set_helmet("player.home.qb", "unknown", null, false).get("ok", false)), "reject unknown helmet IDs")

	_assert(service.save_equipment_for_test(TEST_SLOT) == OK, "save equipment into existing payload")
	var loaded := SaveSystem.load_slot(TEST_SLOT)
	_assert(String(loaded.get("test_marker", "")) == "preserve-existing-data", "preserve unrelated save data")
	var equipment: Variant = loaded.get("player_equipment", {})
	_assert(equipment is Dictionary, "equipment dictionary exists")
	var qb: Variant = (equipment as Dictionary).get("player.home.qb", {})
	_assert(qb is Dictionary and String((qb as Dictionary).get("helmet_id", "")) == "speedflex", "stable player ID maps to selected helmet")
	var stored_options: Variant = (qb as Dictionary).get("helmet_options", {})
	_assert(stored_options is Dictionary, "per-player helmet options persist in save payload")
	_assert(String((stored_options as Dictionary).get("shell_color", "")) == "#123456", "saved shell colour survives reload")
	_assert(bool((stored_options as Dictionary).get("visor_enabled", false)), "saved visor toggle survives reload")
	service.load_equipment(TEST_SLOT)
	_assert(service.get_helmet_options("player.home.qb").get("facemask_color") == "#abcdef", "service restores per-player facemask colour")
	_assert(service.get_helmet_options("player.home.qb").get("chinstrap_color") == "#e0b34a", "service restores per-player chinstrap colour")
	SaveSystem.delete_slot(TEST_SLOT)
	if _failed:
		print("PLAYER CUSTOMIZATION SAVE AUDIT FAILED")
		get_tree().quit(1)
		return
	print("PLAYER CUSTOMIZATION SAVE AUDIT: ", JSON.stringify({
		"stable_player_ids": true,
		"helmet_choice_saved": true,
		"shell_and_facemask_colours_saved": true,
		"visor_options_saved": true,
		"chinstrap_color_saved": true,
		"helmet_switch_preserves_options": true,
		"existing_payload_preserved": true,
		"invalid_ids_and_colours_rejected": true
	}))
	get_tree().quit(0)


func _assert(condition: bool, description: String) -> void:
	if not condition:
		_failed = true
		push_error("Player customization save test failed: " + description)
