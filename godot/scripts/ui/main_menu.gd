extends Control

const GOLD := Color("#d8ad55")
const PANEL := Color("#111c2d")
const TEXT_MAIN := Color("#f4f0e6")
const TEXT_MUTED := Color("#aab5c5")

var _feature_buttons: Dictionary = {}
var _heading: Label
var _category: Label
var _status: Label
var _description: Label
var _systems: Label

func _ready() -> void:
	_build_ui()
	_show_feature("overview")

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("#08111f")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", 36)
	margins.add_theme_constant_override("margin_right", 36)
	margins.add_theme_constant_override("margin_top", 28)
	margins.add_theme_constant_override("margin_bottom", 24)
	add_child(margins)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 16)
	margins.add_child(page)

	var title := Label.new()
	title.text = "GRIDIRON LEGENDS"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", TEXT_MAIN)
	page.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "NATIVE GODOT PROJECT  /  FULL-FIDELITY PORT  /  GODOT 4.8"
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", GOLD)
	page.add_child(subtitle)

	var divider := ColorRect.new()
	divider.color = GOLD
	divider.custom_minimum_size = Vector2(0, 2)
	page.add_child(divider)

	var quick_actions := HBoxContainer.new()
	quick_actions.add_theme_constant_override("separation", 10)
	page.add_child(quick_actions)

	var play_button := Button.new()
	play_button.text = "PLAY 22-PLAYER FIELD TEST"
	play_button.custom_minimum_size = Vector2(250, 48)
	play_button.pressed.connect(_open_match)
	quick_actions.add_child(play_button)

	var equipment_button := Button.new()
	equipment_button.text = "HELMET FIT PREVIEW"
	equipment_button.custom_minimum_size = Vector2(210, 48)
	equipment_button.pressed.connect(_open_equipment_preview)
	quick_actions.add_child(equipment_button)

	var editor_button := Button.new()
	editor_button.text = "PLAYER EQUIPMENT EDITOR"
	editor_button.custom_minimum_size = Vector2(245, 48)
	editor_button.pressed.connect(_open_player_equipment_editor)
	quick_actions.add_child(editor_button)

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16)
	page.add_child(content)

	var navigation_panel := PanelContainer.new()
	navigation_panel.custom_minimum_size = Vector2(460, 0)
	navigation_panel.add_theme_stylebox_override("panel", _panel_style(PANEL, Color("#2d4058")))
	content.add_child(navigation_panel)

	var navigation := VBoxContainer.new()
	navigation.add_theme_constant_override("separation", 8)
	navigation_panel.add_child(navigation)
	var nav_title := Label.new()
	nav_title.text = "GAME SYSTEMS"
	nav_title.add_theme_color_override("font_color", TEXT_MAIN)
	navigation.add_child(nav_title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	navigation.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	for feature in FeatureRegistry.get_features():
		var feature_id := String(feature.get("id", ""))
		var button := Button.new()
		button.text = String(feature.get("title", feature_id))
		button.custom_minimum_size = Vector2(205, 62)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(_show_feature.bind(feature_id))
		grid.add_child(button)
		_feature_buttons[feature_id] = button

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", _panel_style(PANEL, Color("#2d4058")))
	content.add_child(detail_panel)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 12)
	detail_panel.add_child(detail)
	_category = _make_label("PROJECT", 12, GOLD)
	detail.add_child(_category)
	_heading = _make_label("Port Overview", 30, TEXT_MAIN)
	detail.add_child(_heading)
	_status = _make_label("FOUNDATION", 13, GOLD)
	detail.add_child(_status)
	_description = _make_label("", 16, TEXT_MAIN)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_description)
	_systems = _make_label("", 14, TEXT_MUTED)
	_systems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_systems.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.add_child(_systems)

	var footer := _make_label("PLAYER COUNT, PLAYER MODEL QUALITY, AND PRESENTATION DETAIL ARE NON-NEGOTIABLE.", 11, TEXT_MUTED)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	page.add_child(footer)

func _show_feature(feature_id: String) -> void:
	var feature := FeatureRegistry.get_by_id(feature_id)
	if feature.is_empty():
		return
	GameState.select_feature(feature_id)
	_category.text = String(feature.get("category", "GAME SYSTEM"))
	_heading.text = String(feature.get("title", "Feature"))
	_status.text = String(feature.get("status", "NOT PORTED"))
	_description.text = String(feature.get("summary", ""))
	var lines := PackedStringArray()
	for system in feature.get("systems", []):
		lines.append("•  " + String(system))
	_systems.text = "MIGRATION SCOPE

" + "
".join(lines)
	for key in _feature_buttons:
		var button: Button = _feature_buttons[key]
		button.modulate = Color.WHITE if key != feature_id else Color("#f4d99b")

func _make_label(value: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label

func _panel_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style


func _open_match() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/gameplay/match_field_vertical_slice.tscn")
	if error != OK:
		push_error("Could not open the 22-player field test: %s" % error_string(error))


func _open_equipment_preview() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/helmet_player_preview.tscn")
	if error != OK:
		push_error("Could not open the original helmet fit preview: %s" % error_string(error))


func _open_player_equipment_editor() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/player_equipment_editor.tscn")
	if error != OK:
		push_error("Could not open the player equipment editor: %s" % error_string(error))
