extends RefCounted
## Single construction path for wave, squad and reinforcement spawns.
## Choose the presentation before callers apply elites, patrols and loadouts.
const Enemy = preload("res://scripts/enemy.gd")
const Shearjaw = preload("res://scripts/shearjaw/stalker.gd")


static func create(kind: String, wave: int) -> Enemy:
	var enemy: Enemy = Shearjaw.new() if kind == "stalker" and Shearjaw.game_asset else Enemy.new()
	enemy.setup(kind, wave)
	return enemy
