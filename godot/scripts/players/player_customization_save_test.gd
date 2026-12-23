extends Node

const EquipmentService = preload("res://scripts/autoload/player_customization.gd")
const TEST_SLOT := 99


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
	_assert(service.save_equipment_for_test(TEST_SLOT) == OK, "save equipment into existing payload")
	var loaded := SaveSystem.load_slot(TEST_SLOT)
	_assert(String(loaded.get("test_marker", "")) == "preserve-existing-data", "preserve unrelated save data")
	var equipment: Variant = loaded.get("player_equipment", {})
	_assert(equipment is Dictionary, "equipment dictionary exists")
	var qb: Variant = (equipment as Dictionary).get("player.home.qb", {})
	_assert(qb is Dictionary and String((qb as Dictionary).get("helmet_id", "")) == "speedflex", "stable player ID maps to SpeedFlex")
	_assert(not bool(service.set_helmet("", "f7", null, false).get("ok", false)), "reject empty player IDs")
	_assert(not bool(service.set_helmet("player.home.qb", "unknown", null, false).get("ok", false)), "reject unknown helmet IDs")
	SaveSystem.delete_slot(TEST_SLOT)
	print("PLAYER CUSTOMIZATION SAVE AUDIT: ", JSON.stringify({"stable_player_ids": true, "helmet_choice_saved": true, "existing_payload_preserved": true, "invalid_ids_rejected": true}))
	get_tree().quit(0)


func _assert(condition: bool, description: String) -> void:
	if not condition:
		push_error("Player customization save test failed: " + description)
		get_tree().quit(1)
