extends Area3D
## Ammo caches. A human cache (in the bunker) tops up magazine reserves, the
## Arc Caster's battery and frags; an alien cache (a Thorn pod at the crash
## site) recharges alien weapons. Each has a few refills (by difficulty) that
## come back in the break before every RESET_EVERY-th wave. Walk into it to use it; a refill is only
## spent once something is properly low (see Player.REFILL_BELOW).

const FieldKit = preload("res://scripts/field_kit.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Growth = preload("res://scripts/environment/growth.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const RESET_EVERY := 5
## What is left of an alien cache's colour once it is empty.
const DRAINED := Color(0.24, 0.17, 0.19)

static var case_mesh: ArrayMesh
var family := "human"
var max_refills := 3
var refills := 3
var _cd := 0.0
var _told := false  # "not low enough" shown for this visit
var _glow: StandardMaterial3D
var _light: OmniLight3D
var _pod: MeshInstance3D
var _cells: MultiMeshInstance3D
var _tint := Color(1.0, 0.3, 0.85)
var _wilt := 0.0
var _t := 0.0


func _ready() -> void:
	add_to_group("ammo_cache")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.3
	cs.shape = sh
	cs.position.y = 0.6
	add_child(cs)
	max_refills = Difficulty.refills()
	refills = max_refills
	var col := Color(0.3, 0.9, 1.0) if family == "human" else _tint
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.albedo_color = Color(col.r * 2.5, col.g * 2.5, col.b * 2.5)
	if family == "human":
		_build_crate()
	else:
		_build_pod(col)
	_light = OmniLight3D.new()
	_light.light_color = col
	_light.light_energy = 1.2
	_light.omni_range = 4.0
	_light.position.y = 1.0
	add_child(_light)
	_update_lights()


func _build_crate() -> void:
	var base := StandardMaterial3D.new()
	base.albedo_color = Color(0.18, 0.2, 0.17)
	base.metallic = 0.5
	base.roughness = 0.5
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 0.9, 1.0)
	body.mesh = bm
	body.material_override = base
	body.position.y = 0.45
	add_child(body)
	if case_mesh == null:
		case_mesh = FieldKit.new().supply_case()
	var panels := MeshInstance3D.new()
	panels.mesh = case_mesh
	add_child(panels)
	var strip := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.62, 0.035, 1.02)
	strip.mesh = sm
	strip.material_override = _glow
	strip.position.y = 0.75
	add_child(strip)


## An opened pod, its charges standing in the bed; each refill takes one.
func _build_pod(col: Color) -> void:
	# The game's random stream must not move: the enemy skin the pod used to
	# wear took one of these for its pulse.
	randf_range(1.8, 2.8)
	_pod = Growth.plant(self, "cache", col)


## Its charges, those already taken burst open.
func _stock() -> void:
	if _cells:
		_cells.queue_free()
	var at: Array[Transform3D] = []
	for i in max_refills:
		var a := TAU * i / max_refills + 0.35
		var r := 0.0 if max_refills == 1 else 0.17 + 0.012 * max_refills
		var stand := Basis(Vector3(cos(a), 0, -sin(a)), 0.16 if max_refills > 1 else 0.0) * Basis(Vector3.UP, a * 2.0)
		at.append(Transform3D(stand.scaled(Vector3.ONE * (0.25 - 0.01 * (i % 3))), Vector3(sin(a) * r, 0.42, cos(a) * r)))
	_cells = Growth.scatter(_pod, "cell", _tint, at, refills)


func _update_lights() -> void:
	var on := refills > 0
	_glow.albedo_color.a = 1.0 if on else 0.25
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if on else BaseMaterial3D.TRANSPARENCY_ALPHA
	if _light:
		_light.light_energy = 1.2 if on else 0.2
	if _pod:
		_stock()


func _process(delta: float) -> void:
	_t += delta
	_cd = maxf(_cd - delta, 0.0)
	if refills > 0:
		_light.light_energy = 1.0 + 0.3 * sin(_t * 3.0)
	if _pod:
		# emptied, the leaves fold down over the bed and their light goes out
		_wilt = move_toward(_wilt, 0.0 if refills > 0 else 1.0, delta * 0.9)
		_pod.set_instance_shader_parameter("beat", smoothstep(0.0, 1.0, _wilt))
		_pod.set_instance_shader_parameter("power", lerpf(1.0 + 0.2 * sin(_t * 3.0), 0.0, _wilt))
		_pod.set_instance_shader_parameter("tint", _tint.lerp(DRAINED, _wilt))
	if _cd > 0.0:
		return
	var inside := false
	for b in get_overlapping_bodies():
		if b.has_method("refill"):
			inside = true
			_use(b)
	if not inside:
		_told = false


func _use(player: Node) -> void:
	_cd = 1.0
	if refills <= 0:
		if not _told:
			player.notify("%s CACHE EMPTY - restocks before every %dth wave" % [family.to_upper(), RESET_EVERY])
			_told = true
		return
	var res: String = player.refill(family)
	if res == "low" and not _told:
		player.notify("AMMO ABOVE HALF - CACHE SAVED FOR LATER")
		_told = true
	if res != "refilled":
		return
	_told = true
	refills -= 1
	Sfx.play_ui(self, "pickup", -3.0, 0.8 if family == "alien" else 1.0)
	player.notify("%s WEAPONS REFILLED  (%d left)" % [family.to_upper(), refills])
	_update_lights()


## Before a run starts: take the newly chosen difficulty's full refill count.
func reset_refills() -> void:
	max_refills = Difficulty.refills()
	refills = max_refills
	_update_lights()


func on_wave_started(_wave: int) -> void:
	max_refills = Difficulty.refills()
	refills = mini(refills, max_refills)
	_update_lights()


## Called in the break before every RESET_EVERY-th wave (see main.gd).
func restock() -> void:
	max_refills = Difficulty.refills()
	refills = max_refills
	_update_lights()
