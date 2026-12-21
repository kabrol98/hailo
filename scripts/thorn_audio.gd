extends Node3D
## Attached to a living Thorn. Movement follows actual displacement, and vocals
## use a private random stream so the mixer cannot change combat outcomes.
const Sfx = preload("res://scripts/sfx.gd")
const TYPES := ["stalker", "trooper", "bulwark", "lancer", "howler", "sentry"]
const BOSSES := ["brood_mother", "lancer_spire", "rime", "spine", "colossus"]
const STRIDE := {"stalker": 1.35, "trooper": 1.72, "bulwark": 1.95, "lancer": 2.1,
	"howler": 1.95, "brood_mother": 3.0, "rime": 2.9}
const REACH := {"move": 26.0, "idle": 32.0, "pain": 38.0, "alert": 48.0, "ready": 72.0}
const LEVEL := {"move": -10.0, "idle": -9.0, "pain": -5.0, "alert": -3.0, "ready": 1.0}
const LIMIT := {"move": 5, "idle": 2, "pain": 3, "alert": 3, "ready": 6}
const REAR_BUS := &"Thorn rear"
# Hold decoded resources across repeated footsteps and squad respawns.
static var _bank: Dictionary = {}

var actor: Node3D
var species: String
var boss: bool
## A rig can supply its own voice and plant events. Keep attenuation, the
## rear bus and voice limits in one place for both kinds of footsteps.
var voice_override: Callable
var animated_steps := false
var _rng := RandomNumberGenerator.new()
var _last_pos: Vector3
var _last_yaw := 0.0
var _distance := 0.0
var _next_step := 0.0
var _next_voice := 0.0
var _next_pain := 0.0
var _next_alert := 0.0
var _previous_hp := 1.0
var _engaged := false
var _warning: AudioStreamPlayer3D
var _windup: AudioStreamPlayer3D
var _pitch := 1.0


static func sample(kind: String, cue: String) -> AudioStreamWAV:
	var key := kind + "_" + cue
	if not _bank.has(key):
		_bank[key] = load("res://assets/audio/thorn/" + key + ".wav")
	return _bank[key]


static func install_bus() -> void:
	# A softer top end distinguishes rear cues from centred sounds in front.
	if AudioServer.get_bus_index(REAR_BUS) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, REAR_BUS)
	AudioServer.set_bus_send(idx, &"Effects")
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = 3400.0
	filter.resonance = 0.35
	AudioServer.add_bus_effect(idx, filter)


static func attach(body: Node3D, kind: String, pitch := 1.0) -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null
	var voice := new()
	voice.species = kind
	voice._pitch = pitch
	body.add_child(voice)
	return voice


func _ready() -> void:
	actor = get_parent()
	boss = species in BOSSES
	_rng.seed = get_instance_id()
	_next_voice = _rng.randf_range(0.8, 4.5)
	_next_step = _rng.randf_range(0.0, 0.24)
	_last_pos = actor.global_position
	_previous_hp = _health()
	position.y = 2.6 if boss else actor.head_y * 0.78
	if species == "colossus":
		actor.foot_planted.connect(_stomp)


func _route(camera: Camera3D, at: Vector3) -> StringName:
	var offset := at - camera.global_position
	return REAR_BUS if camera.global_basis.z.dot(offset.normalized()) > 0.35 else &"Effects"


func _health() -> float:
	return actor.health_frac() if boss else actor.health / actor.max_health


func _physics_process(delta: float) -> void:
	if not actor.alive:
		for child in get_children():
			child.queue_free()
		set_physics_process(false)
		return
	var camera := get_viewport().get_camera_3d()
	var change := actor.global_position - _last_pos
	_last_pos = actor.global_position
	if camera == null:
		return
	if get_child_count() > 0:
		for i in get_child_count():
			var child := get_child(i) as AudioStreamPlayer3D
			var bus := _route(camera, child.global_position)
			if child.bus != bus:
				child.bus = bus
	var distance_sq := camera.global_position.distance_squared_to(global_position)
	if distance_sq > 72.0 * 72.0:
		_engaged = false
		return
	if not boss and actor.stun_t > 0:
		cancel_warning()
		return
	_next_alert -= delta
	_next_pain -= delta
	_next_voice -= delta
	_next_step -= delta
	var fighting: bool = actor.fighting if boss else actor.awareness == "combat"
	# Wave actors enter the world in combat, often beyond vocal range.
	# Let them call once when they close in, not at their spawn point.
	var audible: bool = fighting and distance_sq < 38.0 * 38.0
	var hp := _health()
	if hp < _previous_hp and hp > 0 and _next_pain <= 0.0:
		_emit("pain", 0.89 if hp < 0.3 else 1.0)
		_next_pain = 1.7 if boss else 0.78
		_next_voice = 2.0
	elif audible and not _engaged and not boss and _next_alert <= 0.0:
		_emit("alert")
		_next_alert = 5.0
		_next_voice = 3.0
	elif not fighting and _next_voice <= 0.0:
		_emit("idle")
		_next_voice = _rng.randf_range(5.0, 10.0)
	_engaged = audible
	_previous_hp = hp
	if not fighting:
		cancel_warning()
	if not boss and is_instance_valid(_windup) and actor.charge_t <= 0 and actor.slam_t <= 0:
		_windup.queue_free()
	if not animated_steps:
		_motion(Vector2(change.x, change.z).length())


func footstep(at: Vector3, pitch: float) -> void:
	_emit("move", pitch, "", 0.0, at)


func _motion(metres: float) -> void:
	if species == "colossus":
		return
	if species == "sentry":
		var yaw: float = actor.turret.rotation.y
		_distance += absf(angle_difference(_last_yaw, yaw))
		_last_yaw = yaw
	elif species in STRIDE:
		if metres > 1.0 or (not boss and species != "lancer" and not actor.is_on_floor()):
			return
		_distance += metres
	elif _next_step <= 0.0:
		# The stationary Spire and Spine cycle pressure instead of walking.
		_emit("move")
		_next_step = _rng.randf_range(2.4, 4.1)
		return
	if _next_step <= 0.0 and _distance >= float(STRIDE.get(species, 0.52)):
		_emit("move")
		_distance = 0.0
		_next_step = 0.5 if species == "sentry" else 0.15


# Its four legs land independently, including the delayed drag of a broken leg.
func _stomp(at: Vector3, strength: float) -> void:
	var p := _emit("move", 0.75 + 0.25 * strength, "", 0.0, at)
	if p:
		p.volume_db += linear_to_db(strength)


func warn() -> void:
	if not is_instance_valid(_warning):
		_warning = _emit("ready")


func call_out(clip: String, level: float, pitch: float, windup: bool) -> void:
	var urgent: bool = windup or clip == "howl" or actor.leaping
	var p := _emit("ready" if urgent else "alert", pitch, clip, level)
	if windup:
		_windup = p


func cancel_warning() -> void:
	if is_instance_valid(_windup):
		_windup.stop()
		_windup.queue_free()
		_windup = null
	if is_instance_valid(_warning):
		_warning.stop()
		_warning.queue_free()
		_warning = null


func _emit(cue: String, pitch := 1.0, clip := "", gain := 0.0, fixed_at := Vector3.INF) -> AudioStreamPlayer3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var source := global_position if fixed_at == Vector3.INF else fixed_at
	var offset := source - camera.global_position
	var reach: float = minf(REACH[cue] * (1.8 if boss else 1.0), 72.0)
	if offset.length_squared() >= reach * reach:
		return null
	var group := "thorn_" + cue
	# Keep separate slots for warnings. Distant actors leave space for close ones.
	var slots: int = LIMIT[cue]
	if offset.length_squared() > 18.0 * 18.0 and not boss:
		slots = maxi(1, slots - 2)
	if get_tree().get_node_count_in_group(group) >= slots:
		return null
	var p := AudioStreamPlayer3D.new()
	p.bus = _route(camera, source)
	p.add_to_group(group)
	p.add_to_group("game_audio")
	p.max_distance = reach
	# Give long-range charge cues more reach without flattening the
	# distance difference between an ordinary call at 4 m and one at 19 m.
	p.unit_size = 12.0 if boss or (species == "lancer" and cue == "ready") else 6.0
	p.max_db = -2.0 if cue == "ready" else -5.0
	p.attenuation_filter_cutoff_hz = 5400.0
	p.volume_db = gain if clip != "" else LEVEL[cue] + (3.0 if boss or species == "bulwark" else 0.0)
	p.pitch_scale = pitch if clip != "" else _pitch * pitch * _rng.randf_range(0.94, 1.06)
	if voice_override.is_valid():
		voice_override.call(cue, p)
	if not p.stream:
		p.stream = Sfx.get_stream(clip) if clip != "" else sample(species, cue)
	p.finished.connect(p.queue_free)
	add_child(p)
	if fixed_at != Vector3.INF:
		p.top_level = true
		p.global_position = fixed_at
	elif cue == "move" and species in STRIDE and species != "lancer":
		p.position.y = 0.15 - position.y
	p.play()
	return p
