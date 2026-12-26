extends Node3D
## Meridian's biome hazards (design doc "Biome hazards"), made by hazards.gd
## when the zone script has weak_floor_list() or fires().
##
## Weak floors: road over the metro (zones/meridian.gd WEAK). One caves in
## when a bulwark stands on it for CREAK s (a groan and dust first) or a blast
## reaches it (grenades, barrels: a row of "damageable" sensors under the
## slab). Whoever is on it drops DEPTH m into the pit: a bulwark doesn't get
## up, anything else loses CRUSH of its health, the player takes PLAYER_HIT.
## The zone rebakes its navmesh without the slab (both maps; the old mesh
## serves until the new one is in), and the pit's ramp walks you out. The
## counterplay: bait a bulwark onto one, or shoot the barrel beside it.
## Collapses aren't saved: the streets are whole again on a reload.
##
## Fires: burning buildings and wrecks ([centre, radius]) burn whoever walks
## through, player and Thorn alike, FIRE_DPS while inside. The first time the
## player steps in, a notice says so.

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

const TICK := 0.25
const CREAK := 0.7
const CRUSH := 0.6
const PLAYER_HIT := 25.0
## Damage a blast must do at a sensor to bring a floor down.
const BLAST_MIN := 15.0
const FIRE_DPS := 10.0
const FIRE_TOP := 3.0
const SENSOR_PITCH := 3.0

var campaign: Node
var arena: Node
## The zone's weak floors ({id, rect, collapsed, ...}, zones/meridian.gd).
var floors: Array = []
## [{at: Vector3 (ground at the centre), r}]
var fires: Array = []
var collapses := 0
## Fire damage ticks dealt to enemies (tests).
var enemy_burns := 0
var _creak := {}
var _t := 0.0
var _in_fire := false
var _told_fire := false
var _told_floor := false


func setup() -> void:
	arena = campaign.arena
	if arena.has_method("weak_floor_list"):
		floors = arena.weak_floor_list()
		for w in floors:
			_sensors(w)
	if arena.has_method("fires"):
		for f in arena.fires():
			var c: Vector3 = f[0]
			fires.append({"at": Vector3(c.x, arena.height_at(c.x, c.z), c.z), "r": float(f[1])})
	print("CITY hazards: %d weak floors, %d fires" % [floors.size(), fires.size()])


## Blast sensors over a floor (Effects.explode() damages "damageable" nodes in
## range and in sight).
func _sensors(w: Dictionary) -> void:
	var r: Rect2 = w.rect
	var nx := maxi(1, int(round(r.size.x / SENSOR_PITCH)))
	var nz := maxi(1, int(round(r.size.y / SENSOR_PITCH)))
	for i in nx:
		for k in nz:
			var s := Sensor.new()
			s.hazards = self
			s.floor_id = str(w.id)
			add_child(s)
			s.global_position = Vector3(r.position.x + (i + 0.5) * r.size.x / nx, float(w.top) - 0.6,
				r.position.y + (k + 0.5) * r.size.y / nz)


func floor_by_id(id: String) -> Dictionary:
	for w in floors:
		if str(w.id) == id:
			return w
	return {}


func on_floor(w: Dictionary, p: Vector3) -> bool:
	var r: Rect2 = w.rect
	return r.has_point(Vector2(p.x, p.z)) and p.y < float(w.top) + 1.2 and p.y > float(w.top) - 0.8


func in_fire(p: Vector3) -> bool:
	for f in fires:
		var at: Vector3 = f.at
		if p.y < at.y + FIRE_TOP and Vector2(p.x - at.x, p.z - at.z).length() < float(f.r):
			return true
	return false


## Physics drops the slab immediately. Until this enemy's map has the pit,
## the first path point can be directly overhead, beyond the agent's height
## correction. Walk towards the middle of the ramp, even for late arrivals.
func _ramp_dir(p: Vector3, map: RID) -> Vector3:
	if p.y >= 0.0:
		return Vector3.ZERO
	for w in floors:
		var r: Rect2 = w.rect
		if not w.collapsed or not r.has_point(Vector2(p.x, p.z)):
			continue
		var c := _centre(w)
		var bottom: Vector3 = c - Vector3.UP * arena.WEAK_DEPTH
		if NavigationServer3D.map_get_closest_point(map, bottom).y < 0.0:
			return Vector3.ZERO
		var up: Vector2 = w.ramp
		var exit := r.get_center() + up * r.size * 0.5
		return Vector3(exit.x - p.x, 0, exit.y - p.z).normalized()
	return Vector3.ZERO


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = TICK
	var enemies := get_tree().get_nodes_in_group("enemy")
	if collapses > 0:
		for e in enemies:
			if is_instance_valid(e) and e.alive and e.agent != null:
				e.ramp_dir = _ramp_dir(e.global_position, e.agent.get_navigation_map())
	# heavy feet on the weak floors
	for w in floors:
		if w.collapsed:
			continue
		var heavy := false
		for e in enemies:
			if is_instance_valid(e) and e.alive and e.type == "bulwark" and on_floor(w, e.global_position):
				heavy = true
				break
		var id := str(w.id)
		if not heavy:
			_creak.erase(id)
			continue
		if not _creak.has(id):
			_creak[id] = CREAK
			var c := _centre(w)
			Sfx.play_at(self, "shield_hit", c, 2.0, 0.35)
			Effects.burst(self, c, Vector3.UP, Color(0.5, 0.47, 0.42), 16, 3.0, 1.0, 0.12, 2.0, 160.0)
			continue
		_creak[id] = float(_creak[id]) - TICK
		if float(_creak[id]) <= 0.0:
			collapse(id, "bulwark")
	# fire
	if not fires.is_empty():
		for e in enemies:
			if is_instance_valid(e) and e.alive and in_fire(e.global_position):
				e.take_damage(FIRE_DPS * TICK, "fire", e.global_position + Vector3.UP)
				enemy_burns += 1
	var player: Node3D = campaign.player
	if player == null or not is_instance_valid(player) or not player.is_alive():
		_in_fire = false
		return
	var pp := player.global_position
	var now := in_fire(pp)
	if now:
		player.take_damage(FIRE_DPS * TICK, "fire", pp + Vector3.UP * 0.2)
		if not _told_fire:
			_told_fire = true
			player.notify("FIRE  ·  the burning buildings burn you too, and the Thorn")
	_in_fire = now
	if not _told_floor:
		for w in floors:
			if not w.collapsed and Vector2(pp.x, pp.z).distance_to((w.rect as Rect2).get_center()) < 14.0:
				_told_floor = true
				player.notify("HOLLOW STREET  ·  the metro's under it: a bulwark or a blast brings it down")
				break


func _centre(w: Dictionary) -> Vector3:
	var c: Vector2 = (w.rect as Rect2).get_center()
	return Vector3(c.x, float(w.top), c.y)


## Bring floor `id` down (cause: "bulwark", "blast" or "test").
func collapse(id: String, cause := "test") -> void:
	var w := floor_by_id(id)
	if w.is_empty() or w.collapsed:
		return
	_creak.erase(id)
	collapses += 1
	var c := _centre(w)
	print("CITY floor %s collapses (%s)" % [id, cause])
	# who was on it
	var victims: Array = []
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.alive and on_floor(w, e.global_position):
			victims.append(e)
	var player: Node3D = campaign.player
	var player_on: bool = player != null and is_instance_valid(player) and player.is_alive() and on_floor(w, player.global_position)
	arena.collapse_floor(id)
	for s in get_children():
		if s is Sensor and s.floor_id == id:
			s.queue_free()
	for e in victims:
		if e.type == "bulwark":
			e.take_damage(1e6, "explosive", c)
		else:
			e.take_damage(e.max_health * CRUSH, "explosive", c)
	if player_on:
		player.take_damage(PLAYER_HIT, "explosive", c)
	if player != null and is_instance_valid(player) and player.has_method("add_shake"):
		var d := player.global_position.distance_to(c)
		player.add_shake(clampf(1.0 - d / 40.0, 0.0, 0.8))
	var r: Rect2 = w.rect
	for k in 6:
		var p := Vector3(randf_range(r.position.x, r.end.x), c.y, randf_range(r.position.y, r.end.y))
		Effects.burst(self, p, Vector3.UP, Color(0.45, 0.42, 0.38), 18, 6.0, 1.4, 0.2, 6.0, 120.0)
		Effects.smoke(self, p)
	Sfx.play_at(self, "explosion", c, 8.0, 0.45)
	get_tree().call_group("aware", "hear", c, 60.0)


## One blast sensor: a "damageable" point under a weak floor's slab.
class Sensor extends Node3D:
	var hazards: Node
	var floor_id := ""

	func _ready() -> void:
		add_to_group("damageable")

	func is_alive() -> bool:
		return true

	func take_damage(amount: float, _kind: String, _from: Vector3, _hit_pos = null) -> String:
		if amount >= hazards.BLAST_MIN:
			hazards.collapse.call_deferred(floor_id, "blast")
		return ""
