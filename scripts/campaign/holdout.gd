extends Node3D
## A holdout (design doc "Holdouts"): hold the beacon's interact button for
## HOLD_TIME s, then press it again within CONFIRM_TIME s to confirm (the
## barriers trap you until the holdout ends), and membrane barriers rise in a
## ring around it; the wave
## director (waves.gd) then runs `wave_count` waves whose enemies come in
## through breaches in the ring. Survive them all and the barriers drop.
##
## Strength: the first wave is waves.gd's wave 2 x tier + 1, so a tier-1
## holdout opens like endless wave 3.
##
## Spec (from the zone script's holdouts()):
##   {id, center: Vector3, radius, waves, breaches, tier}

signal started(h: Node)
signal completed(h: Node)

const EnemyScript = preload("res://scripts/enemy.gd")
const Sfx = preload("res://scripts/sfx.gd")

const HOLD_TIME := 1.5
const CONFIRM_TIME := 5.0
const RISE_TIME := 2.0
const WALL_H := 4.5       # above the ground
const WALL_DEPTH := 2.5   # below it, so slopes leave no gap
const SEG_LEN := 4.0

var id := ""
var center := Vector3.ZERO
var radius := 22.0
var wave_count := 3
var breach_count := 4
var tier := 1
var player: Node3D
var waves: Node
var arena: Node
## idle / active / done
var phase := "idle"
var waves_done := 0
var walls: Array = []
var breaches: Array = []
var _hold := 0.0
var _near := false
## > 0 while waiting for the confirming press
var _confirm_t := 0.0
var _was_down := false
var _saved_spawns: Array = []
var _exclusion: Array = []


func setup(spec: Dictionary, a: Node) -> void:
	arena = a
	id = spec.id
	radius = float(spec.get("radius", 22.0))
	wave_count = int(spec.get("waves", 3))
	breach_count = int(spec.get("breaches", 4))
	tier = int(spec.get("tier", 1))
	var c: Vector3 = spec.center
	center = Vector3(c.x, arena.height_at(c.x, c.z), c.z)
	_beacon()


func _beacon() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.27, 0.3)
	mat.metallic = 0.6
	mat.roughness = 0.4
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.8, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.3, 0.8, 1.0)
	glow.emission_energy_multiplier = 3.0
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 2.0, 0.8)
	cs.shape = box
	cs.position.y = 1.0
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	mi.material_override = mat
	mi.position.y = 1.0
	body.add_child(mi)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.35
	cm.height = 0.5
	cap.mesh = cm
	cap.material_override = glow
	cap.position.y = 2.25
	body.add_child(cap)
	var l := OmniLight3D.new()
	l.light_color = glow.emission
	l.light_energy = 1.5
	l.omni_range = 8.0
	l.position.y = 2.6
	body.add_child(l)
	add_child(body)
	body.global_position = center


func _physics_process(delta: float) -> void:
	if phase != "idle" or player == null or not is_instance_valid(player) or not player.is_alive():
		return
	var d := Vector2(player.global_position.x - center.x, player.global_position.z - center.z).length()
	var near := d < 3.0
	if near and not _near:
		player.notify("HOLD E / X: START HOLDOUT (%d WAVES)" % wave_count)
	_near = near
	var down := near and (Input.is_action_pressed("interact") or Input.is_action_pressed("pad_x"))
	var pressed := down and not _was_down
	_was_down = down
	if _confirm_t > 0.0:
		_confirm_t -= delta
		if not near:
			_confirm_t = 0.0
			player.notify("HOLDOUT CANCELLED")
		elif pressed:
			_confirm_t = 0.0
			activate()
		elif _confirm_t <= 0.0:
			player.notify("HOLDOUT CANCELLED")
		return
	if down:
		_hold += delta
		if _hold >= HOLD_TIME:
			_hold = 0.0
			_was_down = true   # the confirming press must be a new one
			request_start()
	else:
		_hold = 0.0


## Ask before raising the barriers: they trap the player until the end.
func request_start() -> void:
	_confirm_t = CONFIRM_TIME
	player.notify("BARRIERS WILL TRAP YOU: PRESS E / X AGAIN TO START, WALK AWAY TO CANCEL")


## Raise the barriers and start the first wave.
func activate() -> void:
	if phase != "idle":
		return
	phase = "active"
	waves_done = 0
	_raise_walls()
	_exclusion = [center, radius]
	EnemyScript.exclusions.append(_exclusion)
	_saved_spawns = waves.spawn_points
	waves.spawn_points = breaches
	waves.wave = 2 * tier
	waves.wave_cleared.connect(_on_wave_cleared)
	waves.auto_start = true
	waves.intermission = RISE_TIME + 1.0
	print("HOLDOUT %s STARTED  waves=%d from wave %d" % [id, wave_count, waves.wave + 1])
	started.emit(self)


func _on_wave_cleared(_n: int) -> void:
	waves_done += 1
	print("HOLDOUT %s wave %d/%d cleared" % [id, waves_done, wave_count])
	if waves_done < wave_count:
		return
	waves.auto_start = false
	waves.wave_cleared.disconnect(_on_wave_cleared)
	waves.spawn_points = _saved_spawns
	EnemyScript.exclusions.erase(_exclusion)
	phase = "done"
	_lower_walls()
	print("HOLDOUT %s COMPLETE" % id)
	completed.emit(self)


func _wall_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.1, 0.3, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.6, 0.15, 0.45)
	m.emission_energy_multiplier = 0.8
	m.roughness = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _raise_walls() -> void:
	var mat := _wall_mat()
	var n := int(ceil(TAU * radius / SEG_LEN))
	var seg := TAU * radius / n + 0.6   # overlap so corners close
	var total := WALL_H + WALL_DEPTH
	breaches.clear()
	for i in breach_count:
		var a := TAU * (float(i) + 0.5) / breach_count
		var bp := center + Vector3(cos(a), 0, sin(a)) * (radius - 4.0)
		breaches.append(Vector3(bp.x, arena.height_at(bp.x, bp.z), bp.z))
	for i in n:
		var a := TAU * i / n
		var p := center + Vector3(cos(a), 0, sin(a)) * radius
		var ground: float = arena.height_at(p.x, p.z)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(seg, total, 1.0)
		cs.shape = box
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		mi.mesh = bm
		mi.material_override = mat
		body.add_child(mi)
		add_child(body)
		var top := Vector3(p.x, ground + WALL_H - total * 0.5, p.z)
		body.global_position = top - Vector3.UP * total
		# face the centre: the box's x axis runs along the ring
		body.rotation.y = -a + PI * 0.5
		var tw := body.create_tween()
		tw.tween_property(body, "global_position", top, RISE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		walls.append(body)
	# breaches: glowing rifts in the wall where the waves come through
	for bp in breaches:
		var l := OmniLight3D.new()
		l.light_color = Color(0.9, 0.3, 0.7)
		l.light_energy = 2.0
		l.omni_range = 7.0
		add_child(l)
		l.global_position = bp + Vector3.UP * 1.5
		walls.append(l)
	Sfx.play_at(self, "roar", center, 2.0, 0.6)


func _lower_walls() -> void:
	for w in walls:
		if not is_instance_valid(w):
			continue
		if w is StaticBody3D:
			var tw := (w as Node3D).create_tween()
			tw.tween_property(w, "global_position", (w as Node3D).global_position - Vector3.UP * (WALL_H + WALL_DEPTH), RISE_TIME)
			tw.tween_callback(w.queue_free)
		else:
			w.queue_free()
	walls.clear()


## Whether `p` is inside the ring (for tests).
func inside(p: Vector3, margin := 0.0) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() <= radius + margin
