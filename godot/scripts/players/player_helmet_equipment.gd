extends RefCounted
## Original Gridiron Legends helmet equipment for the Godot player rig.
##
## The unmodified FBX files are used directly. The helmet root is mounted at
## the player's Mixamo head bone; source mesh geometry and material slots are
## not replaced, decimated, or procedurally rebuilt.

const HEAD_BONE_NAME := "mixamorigHead"
const ATTACHMENT_NAME := "HelmetAttachment"
const MODEL_NODE_NAME := "HelmetModel"

const HELMET_DEFINITIONS: Dictionary = {
	# Fit values align each unmodified source FBX to the original player GLB's
	# mixamorigHead -> mixamorigHeadTop_End span. FBX geometry stays untouched.
	"speedflex": {
		"label": "SpeedFlex 54",
		"path": "res://assets/equipment/helmets/fbx/helmet_speedflex54.fbx",
		"fit_scale": 0.68,
		"fit_offset": [0.0, -180.565, -0.789],
	},
	"f7": {
		"label": "F7 54",
		"path": "res://assets/equipment/helmets/fbx/helmet_f7_54.fbx",
		"fit_scale": 0.68,
		"fit_offset": [0.0, -180.939, -0.182],
	},
}


static func available_helmets() -> Array[Dictionary]:
	return [
		{"id": "speedflex", "label": "SpeedFlex 54"},
		{"id": "f7", "label": "F7 54"},
	]


static func attach_to_player(player: Node, helmet_id: String) -> Dictionary:
	if player == null:
		return {"ok": false, "error": "Player root is null."}
	if not HELMET_DEFINITIONS.has(helmet_id):
		return {"ok": false, "error": "Unknown helmet id: %s" % helmet_id}

	var skeleton := _find_player_skeleton(player)
	if skeleton == null:
		return {"ok": false, "error": "Player has no Skeleton3D."}

	if skeleton.find_bone(HEAD_BONE_NAME) < 0:
		return {"ok": false, "error": "Player skeleton is missing bone %s." % HEAD_BONE_NAME}

	var definition: Dictionary = HELMET_DEFINITIONS[helmet_id]
	var helmet_path: String = definition["path"]
	if not ResourceLoader.exists(helmet_path):
		return {"ok": false, "error": "Original helmet asset is missing: %s" % helmet_path}

	var packed_scene := ResourceLoader.load(helmet_path) as PackedScene
	if packed_scene == null:
		return {"ok": false, "error": "Godot did not import %s as a PackedScene." % helmet_path}

	var helmet_root := packed_scene.instantiate()
	if not (helmet_root is Node3D):
		helmet_root.free()
		return {"ok": false, "error": "Imported helmet root is not Node3D: %s" % helmet_path}

	var embedded_helmet_hidden := _hide_embedded_headgear(player)

	var attachment := skeleton.get_node_or_null(ATTACHMENT_NAME) as BoneAttachment3D
	if attachment == null:
		attachment = BoneAttachment3D.new()
		attachment.name = ATTACHMENT_NAME
		attachment.bone_name = HEAD_BONE_NAME
		attachment.override_pose = false
		skeleton.add_child(attachment)
	else:
		attachment.bone_name = HEAD_BONE_NAME

	# Re-selecting an option replaces the old helmet without accumulating nodes.
	for old_child in attachment.get_children():
		attachment.remove_child(old_child)
		old_child.queue_free()

	var helmet_node := helmet_root as Node3D
	helmet_node.name = MODEL_NODE_NAME
	helmet_node.scale *= float(definition["fit_scale"])
	var fit_offset: Array = definition["fit_offset"]
	helmet_node.position += Vector3(
		float(fit_offset[0]),
		float(fit_offset[1]),
		float(fit_offset[2])
	)
	attachment.add_child(helmet_node)

	return {
		"ok": true,
		"helmet_id": helmet_id,
		"label": String(definition["label"]),
		"head_bone": HEAD_BONE_NAME,
		"embedded_helmet_hidden": embedded_helmet_hidden,
		"attachment": attachment,
		"model": helmet_root,
		"asset_path": helmet_path,
	}


static func _find_player_skeleton(player: Node) -> Skeleton3D:
	if player is Skeleton3D:
		return player as Skeleton3D
	var skeleton_nodes := player.find_children("*", "Skeleton3D", true, false)
	if skeleton_nodes.is_empty():
		return null
	return skeleton_nodes[0] as Skeleton3D

static func _hide_embedded_headgear(player: Node) -> bool:
	# The imported player GLB has its old generic shell/mask as a separate
	# VisualInstance3D named "covers". Hide only that node; keep the face/eyes.
	var embedded_headgear := player.find_child("covers", true, false)
	if not (embedded_headgear is VisualInstance3D):
		return false
	(embedded_headgear as VisualInstance3D).visible = false
	return true
