extends Node3D
## Base class for campaign objectives (design doc "Objective types"): hives,
## holdouts, uplinks and minor sites. campaign.gd builds them from the zone
## script, ticks them twice a second, saves them and resets them when the
## player dies.
##
## State: dormant (not started), active (the player has engaged it; death
## resets it), complete (stays complete). `revealed` puts it on the compass and
## map; uplinks and intel logs reveal others.
##
## Ids are stable strings, "<zone>.<kind>.<name>" (jungle.hive.ruins), so the
## save survives objectives moving.

signal completed(o: Node)
## State, step or reveal changed: the HUD and save pick it up.
signal changed(o: Node)

const Sfx = preload("res://scripts/sfx.gd")

var id := ""
var kind := ""
var title := ""
var state := "dormant"
var revealed := false
var center := Vector3.ZERO
var radius := 10.0
var tier := 1
## The stretch of the journey it belongs to: the tracker goes through a zone's
## legs in order (campaign.gd open_objectives()). 0 everywhere by default.
var leg := 0
var player: Node3D
var arena: Node
## The campaign controller (campaign.gd); null in tests that build one alone.
var campaign: Node
## Ids of objectives this one reveals when it completes.
var reveals: Array = []
## Completing it captures an outpost here: {name, at: Vector3} (campaign.gd).
var outpost: Dictionary = {}

var _hold := 0.0
var _was_down := false


## Shared spec keys: id, title, center, radius, revealed, reveals, tier.
func setup(spec: Dictionary, a: Node) -> void:
	arena = a
	id = str(spec.id)
	title = str(spec.get("title", id))
	tier = int(spec.get("tier", 1))
	leg = int(spec.get("leg", 0))
	radius = float(spec.get("radius", radius))
	revealed = bool(spec.get("revealed", false))
	reveals = spec.get("reveals", [])
	outpost = spec.get("outpost", {})
	var c: Vector3 = spec.center
	center = Vector3(c.x, arena.floor_at(c), c.z)
	_build(spec)


## Subclasses build their props here.
func _build(_spec: Dictionary) -> void:
	pass


## Called by campaign.gd every 0.5 s.
func tick(_dt: float) -> void:
	pass


## The tracker line: what to do next ("Destroy the hive heart").
func step_text() -> String:
	return ""


func is_complete() -> bool:
	return state == "complete"


## Can the player fast-travel here?
func is_travel_point() -> bool:
	return false


## Does this objective forbid fast travel while it runs (holdouts)?
func blocks_travel() -> bool:
	return false


func set_state(s: String) -> void:
	if s == state:
		return
	state = s
	changed.emit(self)


func reveal() -> void:
	if revealed:
		return
	revealed = true
	changed.emit(self)


func complete() -> void:
	if state == "complete":
		return
	state = "complete"
	revealed = true
	print("OBJECTIVE %s COMPLETE" % id)
	Sfx.play_ui(self, "wave", -4.0)
	_on_complete(false)
	changed.emit(self)
	completed.emit(self)


## Leave the world as a completed objective leaves it; `loading` is true when
## a save restores it (no rewards, no effects).
func _on_complete(_loading: bool) -> void:
	pass


## The player died: an active objective goes back to how it started.
func reset() -> void:
	if state != "active":
		return
	_reset()
	state = "dormant"
	changed.emit(self)


func _reset() -> void:
	pass


func save_state() -> Dictionary:
	return {"state": state, "revealed": revealed}


func load_state(d: Dictionary) -> void:
	revealed = bool(d.get("revealed", revealed))
	if str(d.get("state", "dormant")) == "complete":
		state = "complete"
		_on_complete(true)


## Where the waypoint and the compass send the player next: the thing itself,
## when `center` is the middle of a site and there is nothing there to use.
func nav_point() -> Vector3:
	return center


func flat_dist(p: Vector3) -> float:
	return Vector2(p.x - center.x, p.z - center.z).length()


## Holding interact (E / pad X; the bot "holds" whenever it is near) for
## `hold_time` s while `near`. Returns true once, when the hold completes.
## Sets the campaign's prompt while near. Call it every frame (_physics_process):
## from tick(), twice a second, the prompt never shows and short holds are missed.
func hold_interact(delta: float, near: bool, hold_time: float, prompt: String) -> bool:
	if not near or player == null or not player.is_alive():
		_hold = 0.0
		return false
	if campaign != null:
		campaign.set_prompt(prompt, _hold / hold_time if hold_time > 0.0 else 0.0)
	var down: bool = Input.is_action_pressed("interact") or Input.is_action_pressed("pad_x") or player.autobot
	if not down:
		_hold = 0.0
		return false
	_hold += delta
	if _hold >= hold_time:
		_hold = 0.0
		return true
	return false


## A glowing marker post (beacons, terminals, recorders).
func _post(at: Vector3, col: Color, h := 2.0, w := 0.8) -> StaticBody3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.27, 0.3)
	mat.metallic = 0.6
	mat.roughness = 0.4
	var glow := StandardMaterial3D.new()
	glow.albedo_color = col
	glow.emission_enabled = true
	glow.emission = col
	glow.emission_energy_multiplier = 3.0
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"metal")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, h, w)
	cs.shape = box
	cs.position.y = h * 0.5
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	mi.material_override = mat
	mi.position.y = h * 0.5
	body.add_child(mi)
	preload("res://scripts/field_kit.gd").new().terminal(body, w, h)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = w * 0.3
	cm.bottom_radius = w * 0.45
	cm.height = 0.5
	cap.mesh = cm
	cap.material_override = glow
	cap.position.y = h + 0.25
	body.add_child(cap)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 1.5
	l.omni_range = 8.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	l.distance_fade_length = 20.0
	l.position.y = h + 0.6
	body.add_child(l)
	add_child(body)
	body.global_position = at
	return body
