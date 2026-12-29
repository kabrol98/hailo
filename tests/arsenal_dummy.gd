extends "res://scripts/enemy.gd"
## A Thorn that stands still and counts what hits it (tests/arsenaltest.gd).

var hits: Array = []


func take_damage(amount: float, _kind: String, _from: Vector3, _hit_pos = null, _shield_mult := 1.0, _health_mult := 1.0) -> String:
	hits.append(amount)
	return "hit"
