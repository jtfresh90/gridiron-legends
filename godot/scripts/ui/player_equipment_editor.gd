extends Node3D
## Per-player helmet customization editor using the original Gridiron Legends player and FBX assets.

const PLAYER_MODEL_PATH := "res://assets/characters/player.glb"
const PreviewFraming = preload("res://scripts/presentation/preview_framing.gd")
const PlayerAppearance = preload("res://scripts/players/player_appearance.gd")
const HelmetEquipment = preload("res://scripts/players/player_helmet_equipment.gd")

var _preview_player: Node3D
var _player_selector: OptionButton
var _helmet_selector: OptionButton
var _shell_color_picker: ColorPickerButton
var _facemask_color_picker: ColorPickerButton
var _chinstrap_color_picker: ColorPickerButton
var _chinstrap_support_note: Label
var _shell_finish_selector: OptionButton
var _facemask_finish_selector: OptionButton
var _visor_enabled: CheckBox
var _visor_tint_selector: OptionButton
var _status_label: Label

var _current_player_id := "match.home.player.01"
var _current_helmet_id := "speedflex"
var _is_home_player := true
var _loading_controls := false
var _has_unsaved_changes := false
var _last_preview_result: Dictionary = {}


func _ready() -> void:
	PreviewFraming.setup_preview_environment(self)
	_create_preview_player()
	_build_editor_ui()
	_populate_player_selector()
	_load_player(0)
	var chinstrap_feature_check := {}
	if DisplayServer.get_name() == "headless":
		var speedflex_chinstrap_enabled := not _chinstrap_color_picker.disabled
		_helmet_selector.select(1)
		_on_helmet_selected(1)
		var f7_chinstrap_enabled := not _chinstrap_color_picker.disabled
		_helmet_selector.select(0)
		_on_helmet_selected(0)
		_has_unsaved_changes = false
		_status_label.text = "Loaded %s. Saved choices are restored automatically." % _current_player_id
		chinstrap_feature_check = {
			"speedflex_independent_chinstrap_tint": speedflex_chinstrap_enabled,
			"f7_independent_chinstrap_tint": f7_chinstrap_enabled,
		}
	var appearance: Dictionary = _last_preview_result.get("appearance", {})
	print("PLAYER EQUIPMENT EDITOR READY: ", JSON.stringify({
		"player_selector_count": _player_selector.item_count,
		"player_selector_selected_index": _player_selector.selected,
		"visor_tint_disabled": _visor_tint_selector.disabled,
		"chinstrap_feature_check": chinstrap_feature_check,
		"original_player_loaded": _preview_player != null,
		"helmet_preview_ok": bool(_last_preview_result.get("ok", false)),
		"selected_player_id": _current_player_id,
		"helmet_id": _current_helmet_id,
		"appearance": appearance,
	}))


func _create_preview_player() -> void:
	if not ResourceLoader.exists(PLAYER_MODEL_PATH):
		push_error("Original full-quality player model is missing: " + PLAYER_MODEL_PATH)
		return
	var packed := load(PLAYER_MODEL_PATH) as PackedScene
	if packed == null:
		push_error("Godot could not load the original player GLB for the equipment editor.")
		return
	_preview_player = packed.instantiate() as Node3D
	if _preview_player == null:
		push_error("Original player GLB did not instantiate as Node3D.")
		return
	_preview_player.name = "EquipmentEditorPlayer"
	add_child(_preview_player)
	var frame := PreviewFraming.frame_camera(self, 1.4)
	var camera := get_node_or_null("Camera3D") as Camera3D
	if camera != null and not frame.is_empty():
		var center: Vector3 = frame.get("bounds_center", Vector3.ZERO)
		# Shift the subject left of the right-hand controls without cropping the rig.
		camera.look_at(center + Vector3(58.0, 0.0, 0.0), Vector3.UP)


func _build_editor_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "EquipmentEditorUI"
	add_child(layer)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -526.0
	panel.offset_right = -24.0
	panel.offset_top = 24.0
	panel.offset_bottom = -24.0
	panel.add_theme_stylebox_override("panel", _panel_style())
	layer.add_child(panel)

	var margins := MarginContainer.new()
	margins.add_theme_constant_override("margin_left", 14)
	margins.add_theme_constant_override("margin_right", 14)
	margins.add_theme_constant_override("margin_top", 12)
	margins.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margins)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	margins.add_child(page)

	var title := Label.new()
	title.text = "PLAYER EQUIPMENT"
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", Color("#f4f0e6"))
	page.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "ORIGINAL SPEEDFLEX 54 / F7 54"
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", Color("#d8ad55"))
	page.add_child(subtitle)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)

	var controls := VBoxContainer.new()
	controls.add_theme_constant_override("separation", 9)
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(controls)

	_add_section_title(controls, "PLAYER")
	_player_selector = OptionButton.new()
	_player_selector.custom_minimum_size = Vector2(0, 40)
	_player_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(_player_selector)
	_player_selector.item_selected.connect(_on_player_selected)

	_add_section_title(controls, "HELMET MODEL")
	_helmet_selector = _make_option(["SpeedFlex 54", "F7 54"])
	controls.add_child(_helmet_selector)
	_helmet_selector.item_selected.connect(_on_helmet_selected)

	_add_section_title(controls, "SHELL AND FACEGUARD COLOURS")
	_shell_color_picker = _make_color_row(controls, "Helmet shell", Color("#2457a6"))
	_facemask_color_picker = _make_color_row(controls, "Facemask / cage", Color("#dddddd"))
	_chinstrap_color_picker = _make_color_row(controls, "Chinstrap", Color("#1b1d21"))
	_chinstrap_support_note = Label.new()
	_chinstrap_support_note.text = "SpeedFlex 54 combines this part into its original accessories mesh. Separate chinstrap tint is available on F7 54."
	_chinstrap_support_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chinstrap_support_note.add_theme_font_size_override("font_size", 11)
	_chinstrap_support_note.add_theme_color_override("font_color", Color("#aab5c5"))
	controls.add_child(_chinstrap_support_note)
	_shell_color_picker.color_changed.connect(_on_color_changed)
	_facemask_color_picker.color_changed.connect(_on_color_changed)
	_chinstrap_color_picker.color_changed.connect(_on_color_changed)

	_add_section_title(controls, "MATERIAL FINISH")
	_shell_finish_selector = _make_option(["Glossy", "Matte", "Chrome"])
	_add_labeled_control(controls, "Shell finish", _shell_finish_selector)
	_facemask_finish_selector = _make_option(["Glossy", "Matte", "Chrome"])
	_add_labeled_control(controls, "Facemask finish", _facemask_finish_selector)
	_shell_finish_selector.item_selected.connect(_on_option_changed)
	_facemask_finish_selector.item_selected.connect(_on_option_changed)

	_add_section_title(controls, "VISOR")
	_visor_enabled = CheckBox.new()
	_visor_enabled.text = "Equip visor"
	_visor_enabled.add_theme_font_size_override("font_size", 15)
	controls.add_child(_visor_enabled)
	_visor_enabled.toggled.connect(_on_visor_toggled)
	_visor_tint_selector = _make_option(["Clear", "Smoke", "Dark", "Gold", "Blue mirror", "Team colour"])
	_add_labeled_control(controls, "Visor tint", _visor_tint_selector)
	_visor_tint_selector.item_selected.connect(_on_option_changed)

	var note := Label.new()
	note.text = "Edits are saved to this player's stable match ID and will be restored automatically when that player is loaded into a match."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color("#aab5c5"))
	controls.add_child(note)

	_status_label = Label.new()
	_status_label.text = "Choose a player and customize their equipment."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color("#d8ad55"))
	page.add_child(_status_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	page.add_child(buttons)

	var save_button := Button.new()
	save_button.text = "SAVE PLAYER"
	save_button.custom_minimum_size = Vector2(145, 44)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save_current_player)
	buttons.add_child(save_button)

	var reset_button := Button.new()
	reset_button.text = "TEAM DEFAULTS"
	reset_button.custom_minimum_size = Vector2(145, 44)
	reset_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_button.pressed.connect(_reset_to_team_defaults)
	buttons.add_child(reset_button)

	var menu_button := Button.new()
	menu_button.text = "MAIN MENU"
	menu_button.custom_minimum_size = Vector2(0, 42)
	menu_button.pressed.connect(_return_to_main_menu)
	page.add_child(menu_button)


func _populate_player_selector() -> void:
	for side in ["home", "away"]:
		for slot in range(1, 12):
			var player_id := "match.%s.player.%02d" % [side, slot]
			var label := "%s  /  PLAYER %02d" % [side.to_upper(), slot]
			_player_selector.add_item(label)
			_player_selector.set_item_metadata(_player_selector.item_count - 1, player_id)


func _load_player(index: int) -> void:
	if index < 0 or index >= _player_selector.item_count:
		return
	_loading_controls = true
	_player_selector.select(index)
	_current_player_id = String(_player_selector.get_item_metadata(index))
	_is_home_player = _current_player_id.contains(".home.")
	var saved_equipment := PlayerCustomization.get_player_equipment(_current_player_id)
	var default_helmet := "speedflex" if _is_home_player else "f7"
	_current_helmet_id = String(saved_equipment.get("helmet_id", default_helmet))
	if _current_helmet_id not in ["speedflex", "f7"]:
		_current_helmet_id = default_helmet

	var team_color := "#2457a6" if _is_home_player else "#a82d3b"
	var options := HelmetEquipment.default_options(_current_helmet_id, team_color)
	var stored_options: Variant = saved_equipment.get("helmet_options", {})
	if stored_options is Dictionary:
		for key in stored_options:
			options[key] = stored_options[key]

	_helmet_selector.select(0 if _current_helmet_id == "speedflex" else 1)
	_shell_color_picker.color = Color.from_string(String(options.get("shell_color", team_color)), Color.from_string(team_color, Color.WHITE))
	_facemask_color_picker.color = Color.from_string(String(options.get("facemask_color", "#dddddd")), Color("#dddddd"))
	_chinstrap_color_picker.color = Color.from_string(String(options.get("chinstrap_color", "#1b1d21")), Color("#1b1d21"))
	_shell_finish_selector.select(clampi(int(options.get("shell_finish", 0)), 0, 2))
	_facemask_finish_selector.select(clampi(int(options.get("facemask_finish", 0)), 0, 2))
	_visor_enabled.button_pressed = bool(options.get("visor_enabled", _current_helmet_id == "f7"))
	_visor_tint_selector.disabled = not _visor_enabled.button_pressed
	_visor_tint_selector.select(clampi(int(options.get("visor_tint", 1)), 0, 5))
	_has_unsaved_changes = false
	_loading_controls = false
	_apply_preview()
	_status_label.text = "Loaded %s. Saved choices are restored automatically." % _current_player_id


func _collect_options() -> Dictionary:
	return {
		"shell_color": _color_to_html(_shell_color_picker.color),
		"facemask_color": _color_to_html(_facemask_color_picker.color),
		"chinstrap_color": _color_to_html(_chinstrap_color_picker.color),
		"shell_finish": _shell_finish_selector.selected,
		"facemask_finish": _facemask_finish_selector.selected,
		"visor_enabled": _visor_enabled.button_pressed,
		"visor_tint": _visor_tint_selector.selected,
	}


func _apply_preview() -> void:
	if _preview_player == null:
		return
	PlayerAppearance.apply_team_kit(_preview_player, _is_home_player)
	var result: Dictionary = HelmetEquipment.attach_to_player(
		_preview_player,
		_current_helmet_id,
		_collect_options()
	)
	_last_preview_result = result
	if not bool(result.get("ok", false)):
		_status_label.text = "PREVIEW ERROR: " + String(result.get("error", "Unknown helmet error"))
		return
	var appearance: Dictionary = result.get("appearance", {})
	var has_separate_chinstrap := int(appearance.get("chinstrap_surfaces", 0)) > 0
	_chinstrap_color_picker.disabled = not has_separate_chinstrap
	_chinstrap_support_note.visible = not has_separate_chinstrap
	_chinstrap_color_picker.tooltip_text = "This original helmet does not expose a separate chinstrap mesh." if not has_separate_chinstrap else "Tint the original separate chinstrap mesh."
	if not _has_unsaved_changes:
		_status_label.text = "Previewing %s  /  %s" % [_current_player_id, _current_helmet_id.to_upper()]


func _on_player_selected(index: int) -> void:
	# Preserve edits when the user changes roster slots instead of silently
	# discarding the previous player's appearance settings.
	if _has_unsaved_changes and not _save_current_player():
		var previous_index := _find_player_index(_current_player_id)
		if previous_index >= 0:
			_loading_controls = true
			_player_selector.select(previous_index)
			_loading_controls = false
		return
	_load_player(index)


func _find_player_index(player_id: String) -> int:
	for index in range(_player_selector.item_count):
		if String(_player_selector.get_item_metadata(index)) == player_id:
			return index
	return -1


func _on_helmet_selected(index: int) -> void:
	_current_helmet_id = "speedflex" if index == 0 else "f7"
	_mark_changed()


func _on_option_changed(_index: int) -> void:
	_mark_changed()


func _on_color_changed(_color: Color) -> void:
	_mark_changed()


func _on_visor_toggled(enabled: bool) -> void:
	_visor_tint_selector.disabled = not enabled
	_mark_changed()


func _mark_changed() -> void:
	if _loading_controls:
		return
	_has_unsaved_changes = true
	_status_label.text = "UNSAVED CHANGES  /  %s" % _current_player_id
	_apply_preview()


func _save_current_player() -> bool:
	var result: Dictionary = PlayerCustomization.set_helmet_customization(
		_current_player_id,
		_current_helmet_id,
		_collect_options(),
		null,
		true
	)
	if bool(result.get("ok", false)):
		_has_unsaved_changes = false
		_status_label.text = "SAVED  /  %s  /  %s" % [_current_player_id, _current_helmet_id.to_upper()]
	else:
		_status_label.text = "SAVE ERROR: " + String(result.get("error", "Unknown save error"))
		return false
	return true


func _reset_to_team_defaults() -> void:
	var default_helmet := "speedflex" if _is_home_player else "f7"
	var team_color := "#2457a6" if _is_home_player else "#a82d3b"
	var options := HelmetEquipment.default_options(default_helmet, team_color)
	_loading_controls = true
	_current_helmet_id = default_helmet
	_helmet_selector.select(0 if default_helmet == "speedflex" else 1)
	_shell_color_picker.color = Color.from_string(team_color, Color.WHITE)
	_facemask_color_picker.color = Color("#dddddd")
	_chinstrap_color_picker.color = Color("#1b1d21")
	_shell_finish_selector.select(0)
	_facemask_finish_selector.select(0)
	_visor_enabled.button_pressed = bool(options["visor_enabled"])
	_visor_tint_selector.disabled = not _visor_enabled.button_pressed
	_visor_tint_selector.select(1)
	_loading_controls = false
	_has_unsaved_changes = true
	_status_label.text = "TEAM DEFAULTS PREVIEWED  /  SAVE PLAYER TO KEEP"
	_apply_preview()


func _return_to_main_menu() -> void:
	if _has_unsaved_changes and not _save_current_player():
		return
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not return to the main menu from equipment editor: %s" % error_string(error))


func _add_section_title(parent: VBoxContainer, value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("#d8ad55"))
	parent.add_child(label)


func _make_option(items: Array) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0, 38)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		option.add_item(String(item))
	return option


func _make_color_row(parent: VBoxContainer, label_text: String, initial_color: Color) -> ColorPickerButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(160, 38)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var picker := ColorPickerButton.new()
	picker.color = initial_color
	picker.custom_minimum_size = Vector2(0, 38)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(picker)
	return picker


func _add_labeled_control(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(160, 38)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	row.add_child(control)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#111c2d")
	style.border_color = Color("#40536b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style


func _color_to_html(value: Color) -> String:
	return "#" + value.to_html(false)
