extends Node

const SAVE_VERSION: int = 1

func save_slot(payload: Dictionary, slot: int = 1) -> Error:
	var file := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var envelope := {
		"save_version": SAVE_VERSION,
		"saved_at_unix": Time.get_unix_time_from_system(),
		"payload": payload
	}
	file.store_string(JSON.stringify(envelope, "\t"))
	file.close()
	return OK

func load_slot(slot: int = 1) -> Dictionary:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Unable to open save slot: %s" % path)
		return {}
	var parser := JSON.new()
	var parse_error := parser.parse(file.get_as_text())
	file.close()
	if parse_error != OK:
		push_error("Save JSON error at line %d: %s" % [parser.get_error_line(), parser.get_error_message()])
		return {}
	var envelope: Variant = parser.data
	if not envelope is Dictionary:
		return {}
	if int(envelope.get("save_version", -1)) != SAVE_VERSION:
		push_warning("Save version is not supported by this build.")
		return {}
	var payload: Variant = envelope.get("payload", {})
	return payload if payload is Dictionary else {}

func delete_slot(slot: int = 1) -> Error:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _slot_path(slot: int) -> String:
	return "user://gridiron_save_%02d.json" % maxi(1, slot)
