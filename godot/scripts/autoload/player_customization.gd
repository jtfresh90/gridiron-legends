extends Node
## Persistent equipment and appearance selections keyed by stable roster IDs.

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


func get_helmet_options(player_id: String) -> Dictionary:
	var stored: Variant = get_player_equipment(player_id).get("helmet_options", {})
	return stored.duplicate(true) if stored is Dictionary else {}


func get_or_create_helmet_id(player_id: String, default_helmet_id: String = "speedflex") -> String:
	if player_id.strip_edges().is_empty():
		push_error("Cannot resolve equipment for an empty stable player ID.")
		return "speedflex"
	var current := get_player_equipment(player_id)
	var stored_id := String(current.get("helmet_id", ""))
	if _is_valid_helmet(stored_id):
		return stored_id
	var safe_default := default_helmet_id if _is_valid_helmet(default_helmet_id) else "speedflex"
	current["helmet_id"] = safe_default
	_players[player_id] = current
	return safe_default


func set_helmet(player_id: String, helmet_id: String, player_node: Node3D = null, persist: bool = true) -> Dictionary:
	if player_id.strip_edges().is_empty():
		return {"ok": false, "error": "A stable player ID is required."}
	if not _is_valid_helmet(helmet_id):
		return {"ok": false, "error": "Unknown helmet ID: %s" % helmet_id}

	var equipment := get_player_equipment(player_id)
	var options := HelmetEquipment.default_options(helmet_id)
	var stored_options: Variant = equipment.get("helmet_options", {})
	if stored_options is Dictionary:
		for key in stored_options:
			options[key] = stored_options[key]
	if player_node != null:
		var result: Dictionary = HelmetEquipment.attach_to_player(player_node, helmet_id, options)
		if not bool(result.get("ok", false)):
			return result

	equipment["helmet_id"] = helmet_id
	if not equipment.has("helmet_options"):
		equipment["helmet_options"] = options
	_players[player_id] = equipment
	if persist:
		var save_result := _save_to_slot(SAVE_SLOT)
		if save_result != OK:
			return {"ok": false, "error": "Equipment changed in memory but save failed: %s" % error_string(save_result)}
	return {"ok": true, "player_id": player_id, "helmet_id": helmet_id, "helmet_options": options}


func set_helmet_customization(player_id: String, helmet_id: String, requested_options: Dictionary, player_node: Node3D = null, persist: bool = true) -> Dictionary:
	if player_id.strip_edges().is_empty():
		return {"ok": false, "error": "A stable player ID is required."}
	if not _is_valid_helmet(helmet_id):
		return {"ok": false, "error": "Unknown helmet ID: %s" % helmet_id}
	var validation := _validate_helmet_options(requested_options)
	if not bool(validation.get("ok", false)):
		return validation

	var options := HelmetEquipment.default_options(helmet_id)
	var current_options := get_helmet_options(player_id)
	for key in current_options:
		options[key] = current_options[key]
	for key in requested_options:
		options[key] = requested_options[key]

	if player_node != null:
		var attach_result: Dictionary = HelmetEquipment.attach_to_player(player_node, helmet_id, options)
		if not bool(attach_result.get("ok", false)):
			return attach_result

	var equipment := get_player_equipment(player_id)
	equipment["helmet_id"] = helmet_id
	equipment["helmet_options"] = options.duplicate(true)
	_players[player_id] = equipment
	if persist:
		var save_result := _save_to_slot(SAVE_SLOT)
		if save_result != OK:
			return {"ok": false, "error": "Equipment changed in memory but save failed: %s" % error_string(save_result)}
	return {"ok": true, "player_id": player_id, "helmet_id": helmet_id, "helmet_options": options}


func apply_to_player(player_id: String, player_node: Node3D, default_options: Dictionary = {}) -> Dictionary:
	var helmet_id := get_or_create_helmet_id(player_id)
	var options := HelmetEquipment.default_options(helmet_id)
	for key in default_options:
		options[key] = default_options[key]
	var current := get_player_equipment(player_id)
	var stored_options: Variant = current.get("helmet_options", {})
	if stored_options is Dictionary:
		for key in stored_options:
			options[key] = stored_options[key]
	else:
		current["helmet_options"] = options.duplicate(true)
		_players[player_id] = current
	if not current.has("helmet_options"):
		current["helmet_options"] = options.duplicate(true)
		_players[player_id] = current
	return HelmetEquipment.attach_to_player(player_node, helmet_id, options)


func load_equipment(slot: int = SAVE_SLOT) -> void:
	var payload := SaveSystem.load_slot(slot)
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


func _validate_helmet_options(options: Dictionary) -> Dictionary:
	var color_keys := ["shell_color", "facemask_color", "chinstrap_color", "front_bumper_color", "back_bumper_color"]
	for key in color_keys:
		if options.has(key) and not Color.html_is_valid(String(options[key])):
			return {"ok": false, "error": "Invalid HTML colour for %s." % key}
	if options.has("visor_enabled") and typeof(options["visor_enabled"]) != TYPE_BOOL:
		return {"ok": false, "error": "visor_enabled must be a Boolean."}
	for key in ["shell_finish", "facemask_finish"]:
		if options.has(key) and int(options[key]) not in [0, 1, 2]:
			return {"ok": false, "error": "%s must be 0 (glossy), 1 (matte), or 2 (chrome)." % key}
	if options.has("visor_tint") and (int(options["visor_tint"]) < 0 or int(options["visor_tint"]) > 5):
		return {"ok": false, "error": "visor_tint must be between 0 and 5."}
	return {"ok": true}


func _is_valid_helmet(helmet_id: String) -> bool:
	for definition in HelmetEquipment.available_helmets():
		if String(definition.get("id", "")) == helmet_id:
			return true
	return false
