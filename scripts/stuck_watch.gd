extends Node
## Autotest helper: watches every live enemy and reports the ones that stop
## getting anywhere. An enemy that has moved less than MIN_MOVE metres over
## WINDOW game-seconds while it is not attacking and not within its attack
## range of the player prints, once:
##   STUCK <type> at (x, y, z)
## main.gd adds the count to the AUTOTEST DONE line as stuck=N. Typical
## causes: a doorway or overhang lower than the enemy, a gap narrower than it,
## or a navmesh island it can't path off.

const WINDOW := 10.0
const MIN_MOVE := 1.0
const SAMPLE := 0.5

var player: Node3D
## enemy instance id -> [anchor position, game time at the anchor]
var _track := {}
## enemy instance ids already reported, -> "type at position"
var reported := {}
var _t := 0.0
var _sample_t := 0.0


func _physics_process(delta: float) -> void:
	_t += delta
	_sample_t -= delta
	if _sample_t > 0.0:
		return
	_sample_t = SAMPLE
	var seen := {}
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.alive:
			continue
		var id: int = e.get_instance_id()
		seen[id] = true
		var pos: Vector3 = e.global_position
		if not _track.has(id) or pos.distance_to(_track[id][0]) >= MIN_MOVE or _busy(e):
			_track[id] = [pos, _t]
		elif _t - float(_track[id][1]) >= WINDOW and not reported.has(id):
			var where := "(%.1f, %.1f, %.1f)" % [pos.x, pos.y, pos.z]
			reported[id] = "%s at %s" % [e.type, where]
			print("STUCK %s at %s  (moved %.2f m in %.0f s, state=%s, %.1f m from the player)" % [
				e.type, where, pos.distance_to(_track[id][0]), _t - float(_track[id][1]), e.state, _flat_dist(e)])
	for id in _track.keys():
		if not seen.has(id):
			_track.erase(id)


## True while standing still is expected: winding up or firing an attack, or
## holding position within attack range of a player it can see.
func _busy(e: Node) -> bool:
	if player == null or not is_instance_valid(player) or not player.is_alive():
		return true
	if e.slam_t > 0.0 or e.charge_t > 0.0 or e.burst_left > 0 or e.leaping:
		return true
	var d := _flat_dist(e)
	if d < 4.0:
		return true   # melee / slam range
	return e.los and d <= e.max_range


func _flat_dist(e: Node) -> float:
	var d: Vector3 = player.global_position - e.global_position
	d.y = 0.0
	return d.length()
