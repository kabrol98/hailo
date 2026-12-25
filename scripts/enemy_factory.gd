extends RefCounted
## Single construction path for wave, squad and reinforcement spawns.
## Choose the presentation before callers apply elites, patrols and loadouts.
const Enemy = preload("res://scripts/enemy.gd")
const Shearjaw = preload("res://scripts/shearjaw/stalker.gd")
const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
const Thorn = preload("res://scripts/thorn/creature.gd")
const Ordnance = preload("res://scripts/thorn/ordnance.gd")
const Shot = preload("res://scripts/thorn/shot.gd")
const Effects = preload("res://scripts/effects.gd")


static func configure(animated: bool, sky: Node) -> void:
	Shearjaw.configure(animated, sky)
	Thorn.configure(animated, sky)
	ApexSkin.configure(animated, sky)
	Shot.configure(sky)


static func warm_up(parent: Node) -> void:
	Shearjaw.warm_up(parent)
	Thorn.warm_up(parent)
	if Shearjaw.game_asset or not Thorn.assets.is_empty():
		Ordnance.warm_up(parent)
	Shot.warm_up(parent)
	Effects.warm_up(parent)


static func create(kind: String, wave: int) -> Enemy:
	var enemy: Enemy
	if kind == "stalker" and Shearjaw.game_asset:
		enemy = Shearjaw.new()
	elif Thorn.assets.has(kind):
		enemy = Thorn.new()
	else:
		enemy = Enemy.new()
	enemy.setup(kind, wave)
	return enemy
