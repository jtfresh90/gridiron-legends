extends RefCounted
## Applies the source game's per-part team kit treatment without changing player geometry.

const BODY_TEXTURE_PATH := "res://assets/characters/player_body_d.jpg"
const HOME_JERSEY := Color("#2457a6")
const AWAY_JERSEY := Color("#a82d3b")
const HOME_PANTS := Color("#172235")
const AWAY_PANTS := Color("#20212a")
const SHOE_COLOR := Color("#17181c")

static var _flipped_body_texture: Texture2D


static func apply_team_kit(player_root: Node3D, is_home: bool) -> Dictionary:
	if player_root == null:
		return {"ok": false, "error": "Player root is null."}
	var body_texture := _get_body_texture()
	if body_texture == null:
		return {"ok": false, "error": "Original player body diffuse texture is unavailable."}

	var jersey_color := HOME_JERSEY if is_home else AWAY_JERSEY
	var pants_color := HOME_PANTS if is_home else AWAY_PANTS
	var jersey_surfaces := 0
	var pants_surfaces := 0
	var body_texture_surfaces := 0
	var shoe_surfaces := 0

	for mesh_variant in player_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_variant as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		match mesh_instance.name:
			"Body_2":
				for surface_index in range(mesh_instance.mesh.get_surface_count()):
					var original := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
					var material_name := original.resource_name if original != null else ""
					var surface_name: String = mesh_instance.mesh.surface_get_name(surface_index)
					if material_name not in ["Bodymat", "Fabric-Linen", "Fabric-Silk"] and surface_name not in ["Bodymat", "Fabric-Linen", "Fabric-Silk"]:
						continue
					var replacement := _duplicate_material(original)
					replacement.albedo_texture = body_texture
					replacement.albedo_color = Color.WHITE
					replacement.cull_mode = BaseMaterial3D.CULL_DISABLED
					mesh_instance.set_surface_override_material(surface_index, replacement)
					body_texture_surfaces += 1
			"shirt":
				jersey_surfaces += _color_all_surfaces(mesh_instance, jersey_color)
			"Body_3_2":
				pants_surfaces += _color_all_surfaces(mesh_instance, pants_color)
			"shoes":
				shoe_surfaces += _color_all_surfaces(mesh_instance, SHOE_COLOR)

	return {
		"ok": jersey_surfaces > 0 and pants_surfaces > 0 and body_texture_surfaces > 0,
		"jersey_surfaces": jersey_surfaces,
		"pants_surfaces": pants_surfaces,
		"body_texture_surfaces": body_texture_surfaces,
		"shoe_surfaces": shoe_surfaces,
		"jersey_color": jersey_color.to_html(false),
		"pants_color": pants_color.to_html(false),
	}


static func _get_body_texture() -> Texture2D:
	if _flipped_body_texture != null:
		return _flipped_body_texture
	if not ResourceLoader.exists(BODY_TEXTURE_PATH):
		return null
	var source := load(BODY_TEXTURE_PATH) as Texture2D
	if source == null:
		return null
	var image := source.get_image()
	if image == null:
		return null
	image.flip_y()
	_flipped_body_texture = ImageTexture.create_from_image(image)
	return _flipped_body_texture


static func _duplicate_material(original: StandardMaterial3D) -> StandardMaterial3D:
	if original != null:
		return original.duplicate() as StandardMaterial3D
	return StandardMaterial3D.new()


static func _color_all_surfaces(mesh_instance: MeshInstance3D, color: Color) -> int:
	var count := 0
	for surface_index in range(mesh_instance.mesh.get_surface_count()):
		var original := mesh_instance.get_active_material(surface_index) as StandardMaterial3D
		var replacement := _duplicate_material(original)
		# Tint the imported base color while retaining any original diffuse texture.
		# This preserves fabric weave, shading, and other authored surface detail.
		replacement.albedo_color = color
		replacement.roughness = 0.78
		replacement.metallic = 0.0
		replacement.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh_instance.set_surface_override_material(surface_index, replacement)
		count += 1
	return count
