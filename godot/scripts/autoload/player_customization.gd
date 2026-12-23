extends Node
## Persistent per-player equipment selections keyed by stable roster IDs.

const SAVE_SLOT := 1
const EQUIPMENT_KEY := "player_equipment"
const HelmetEquipment = preload("res://scripts/players/player_helmet_equipment.gd")

var _players: Dictionary = {}


func _ready() -> void:
	load_equipment()


func get_player_equipment(player_id: String) -> Dictionary:
	var stored: Variant = _players.get(player_id, {})
	return stored.duplicate(true) if stored is Dictionary else {}


func get_helmet_id(player_id: String) -> String:
	return String(get_player_equipment(player_id).get("helmet_id", "speedflex"))


func get_or_create_helmet_id(player_id: String, default_helmet_id: String = "speedflex") -> String:
	if player_id.strip_edges().is_empty():
		push_error("Cannot resolve equipment for an empty stable player ID.")
		return "speedflex"
	var current := get_player_equipment(player_id)
	var stored_id := String(current.get("helmet_id", ""))
	if _is_valid_helmet(stored_id):
		return stored_id
	var safe_default := default_helmet_id if _is_valid_helmet(default_helmet_id) else "speedflex"
	_players[player_id] = {"helmet_id": safe_default}
	return safe_default


func set_helmet(player_id: String, helmet_id: String, player_node: Node3D = null, persist: bool = true) -> Dictionary:
	if player_id.strip_edges().is_empty():
		return {"ok": false, "error": "A stable player ID is required."}
	if not _is_valid_helmet(helmet_id):
		return {"ok": false, "error": "Unknown helmet ID: %s" % helmet_id}
	if player_node != null:
		var result: Dictionary = HelmetEquipment.attach_to_player(player_node, helmet_id)
		if not bool(result.get("ok", false)):
			return result
	_players[player_id] = {"helmet_id": helmet_id}
	if persist:
		var save_result := _save_to_slot(SAVE_SLOT)
		if save_result != OK:
			return {"ok": false, "error": "Equipment changed in memory but save failed: %s" % error_string(save_result)}
	return {"ok": true, "player_id": player_id, "helmet_id": helmet_id}


func apply_to_player(player_id: String, player_node: Node3D) -> Dictionary:
	var helmet_id := get_or_create_helmet_id(player_id)
	return HelmetEquipment.attach_to_player(player_node, helmet_id)


func load_equipment() -> void:
	var payload := SaveSystem.load_slot(SAVE_SLOT)
	var stored: Variant = payload.get(EQUIPMENT_KEY, {})
	_players = stored.duplicate(true) if stored is Dictionary else {}


func save_equipment() -> Error:
	return _save_to_slot(SAVE_SLOT)


func save_equipment_for_test(slot: int) -> Error:
	return _save_to_slot(slot)


func _save_to_slot(slot: int) -> Error:
	var payload := SaveSystem.load_slot(slot)
	payload[EQUIPMENT_KEY] = _players.duplicate(true)
	return SaveSystem.save_slot(payload, slot)


func _is_valid_helmet(helmet_id: String) -> bool:
	for definition in HelmetEquipment.available_helmets():
		if String(definition.get("id", "")) == helmet_id:
			return true
	return false
