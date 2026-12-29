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
const Weapons = preload("res://scripts/weapons.gd")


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


## `key` and `i` name this spawn (a squad and the place in it, a wave and the
## count so far) and so decide what it carries. Without them, the standard gun.
static func create(kind: String, wave: int, key := "", i := 0) -> Enemy:
	var enemy: Enemy
	if kind == "stalker" and Shearjaw.game_asset:
		enemy = Shearjaw.new()
	elif Thorn.assets.has(kind):
		enemy = Thorn.new()
	else:
		enemy = Enemy.new()
	enemy.setup(kind, wave)
	if key != "":
		enemy.carry(loadout(kind, wave, key, i))
	return enemy


## What the `i`th of the group called `key` carries. Stepping by the golden ratio
## spreads the guns over a group, so four troopers rarely all have the same.
## In the first two waves the standard gun is far commoner.
static func loadout(kind: String, wave: int, key: String, i := 0) -> String:
	var guns: Array = Weapons.LOADOUT.get(kind, [])
	if guns.is_empty():
		return ""
	var weights: Array = guns.map(func(g): return g[1])
	if wave < 3:
		weights[0] *= 4.0 - wave
	var total := 0.0
	for w: float in weights:
		total += w
	var at := Enemy.scan_phase_for(key + kind, i) / TAU * total
	for k in guns.size():
		at -= weights[k]
		if at < 0.0:
			return guns[k][0]
	return guns[0][0]
