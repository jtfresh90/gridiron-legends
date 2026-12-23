extends RefCounted

static func save_viewport(viewport: Viewport, file_name: String) -> void:
	var directory := OS.get_environment("GL_SCREENSHOT_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://screenshots")
	var make_directory_error := DirAccess.make_dir_recursive_absolute(directory)
	if make_directory_error != OK and make_directory_error != ERR_ALREADY_EXISTS:
		push_error("Could not create screenshot directory '%s': %s" % [directory, error_string(make_directory_error)])
		return

	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Viewport screenshot is empty; make sure capture is called after rendered frames.")
		return
	var output_path := directory.path_join(file_name)
	var save_error := image.save_png(output_path)
	if save_error != OK:
		push_error("Could not save screenshot '%s': %s" % [output_path, error_string(save_error)])
		return
	print("VISUAL SCREENSHOT SAVED: %s (%dx%d)" % [output_path, image.get_width(), image.get_height()])
