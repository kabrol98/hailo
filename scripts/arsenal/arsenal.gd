extends RefCounted
## The human guns but for the VK-9, modelled by docs/art/arsenal: one scene each
## in assets/arsenal, the same in the hand, on the rack, on the ground and in
## the HUD's icon. Body stays put; Action is what a reload works; Bolt, Spin and
## Shell move too (firstperson/human.gd). Meta "sight" is what the eye lines up
## with when aiming.

const PATH := "res://assets/arsenal/%s.scn"
static var _scenes := {}


static func available(id: String) -> bool:
	if not _scenes.has(id):
		_scenes[id] = load(PATH % id) if ResourceLoader.exists(PATH % id) else null
	return _scenes[id] != null


static func build(id: String) -> Node3D:
	return (_scenes[id] as PackedScene).instantiate()
