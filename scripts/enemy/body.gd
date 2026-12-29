extends CharacterBody3D
## Shared Thorn state and geometry. Helpers depend on this base so loading
## the controller never preloads itself through a helper.

signal died(enemy)

const ThornAudio = preload("res://scripts/thorn_audio.gd")
const Effects = preload("res://scripts/effects.gd")
## Colliders only enemies bump into (shots, grenades and the player pass):
## campaign set dressing uses it to keep enemies off ledges with no way down.
const ENEMY_ONLY_LAYER := 64

## Bone each robot holds its weapon with (asset-pack models).
const HOLD_BONE := {"George": "LowerArm.R", "Mike": "LowerArm.R", "Stan": "LowerArm.R"}

const GRAVITY := 16.0

var type := "trooper"
var wave := 1
var max_health := 70.0
var health := 70.0
var max_shield := 0.0
var shield := 0.0
var shield_delay := 0.0
var shield_rate := 25.0
var speed := 4.2
var accel := 22.0
var radius := 0.45
var height := 1.8
var head_y := 1.45
var score_value := 100
var dmg_mult := 1.0
var min_range := 10.0
var max_range := 26.0

var player: Node3D
var agent: NavigationAgent3D
var collider: CollisionShape3D
var visual: Node3D
var legs: Array = []
var arms: Array = []
var skin_mat: ShaderMaterial
var dark_mat: ShaderMaterial
var glow_mat: StandardMaterial3D
var shell: MeshInstance3D
var shell_mat: StandardMaterial3D
var beam_root: Node3D
var beam_mat: StandardMaterial3D

var alive := true
var headshot_kill := false
var state := "fight"
var state_t := 0.0
var goal := Vector3.ZERO
## Meridian supplies a direction while a collapsed street is still on the map.
var ramp_dir := Vector3.ZERO
var repath_t := 0.0
var los := false
var los_t := 0.0
var fire_cd := 1.5
var burst_left := 0
var burst_cd := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var melee_cd := 0.0
## Bulwark ground slam: wind-up time left before it lands (0 = not slamming).
var slam_t := 0.0
const SLAM_WINDUP := 0.5
const SLAM_RANGE := 3.4   # starts the wind-up
const SLAM_REACH := 4.0   # still hit when it lands, so backing off dodges it
var leap_cd := 2.0
var spitter_recovery := 0.0
var leaping := false
var leap_t := 0.0
## Seconds left of the telegraph before a gun other than the standard one
## fires, and how long the whole of it is.
var wind_t := 0.0
var wind_time := 1.0
var charge_t := 0.0
var beam_aim := Vector3.ZERO
var flash_t := 0.0
var shell_t := 0.0
var walk_t := 0.0
var knock := Vector3.ZERO
var vocal_cd := 0.0
var thorn_audio: ThornAudio
var stuck_t := 0.0
var _last_pos := Vector3.ZERO
## Net-progress window (see _unstick): where it was and how long ago.
var _prog_pos := Vector3.ZERO
var _prog_t := 0.0
const PROGRESS_WINDOW := 3.0
const PROGRESS_MIN := 1.5
const PROGRESS_GOAL := 7.0
const PATH_REACH := 0.9
const TARGET_REACH := 1.2
const CORNER_REACH := 0.4
const COMMIT_AHEAD := 6.0
const COMMIT_TIME := 2.5
# asset-pack model (ModelKit); empty when using the procedural body
var model := {}
var anim: AnimationPlayer
var anim_lock := 0.0
var _cur_anim := ""
var _hover := 0.0
## The alien weapon this enemy carries (and drops).
var weapon_id := ""
var gun: Node3D
var gun_muzzle: Node3D
## The glow light every body carries (elites turn it gold).
var glow_light: OmniLight3D

# ------------------------------------------------ elites (campaign only)
## Modifier -> the types that can carry it (squad.gd rolls from these).
const ELITE_MODS := {
	"regenerating": ["stalker", "trooper", "bulwark", "lancer"],
	"warden": ["trooper", "bulwark", "lancer"],
	"splitter": ["stalker"],
	"cloaked": ["stalker", "trooper", "lancer"],
	"volatile": ["stalker", "trooper", "bulwark"],
	"reflective": ["trooper", "bulwark", "lancer"],
}
const ELITE_GOLD := Color(1.0, 0.74, 0.18)
const ELITE_SCORE := 3
## Regenerating: 3% of max health a second once 3 s pass without damage.
const REGEN_DELAY := 3.0
const REGEN_RATE := 0.03
## Warden: allies this close recharge shields this much faster.
const WARDEN_RANGE := 10.0
const WARDEN_BOOST := 1.5
## Splitter: bursts into this many small stalkers.
const SPLIT_COUNT := 3
const SPLIT_HP := 0.35
const SPLIT_SCALE := 0.62
## Cloaked: nearly invisible beyond this range.
const CLOAK_NEAR := 15.0
const CLOAK_FAR_ALPHA := 0.94
## Volatile: blows up this long after death, like a bulwark's spore.
const VOLATILE_FUSE := 1.2
const VOLATILE_RADIUS := 3.6
const VOLATILE_DAMAGE := 42.0
## Reflective: a plasma hit on its shield comes back at this share of damage.
const REFLECT_DAMAGE := 0.6
const REFLECT_SPEED := 42.0
## "" or one of ELITE_MODS.
var elite := ""
## Seconds of warden boost left (set by a warden nearby).
var warded_t := 0.0
## A small stalker a splitter burst into: no drops.
var minion := false
var _since_hit := 99.0
var _warden_t := 0.0
var _warded: Array = []
var _tethers: Array = []
var _tether_mat: StandardMaterial3D
var _cloak := 0.0
var _cloak_t := 0.0
var _cloak_meshes: Array = []

# ------------------------------------------------ howler / sentry
## Howler: the hive whose alarm spores it runs to (else its squad's owner).
var alarm_hive: Node = null
## Howler: it has raised the alarm (it then keeps its distance).
var howled := false
var _alarm_warning := false
var _alarm_run := false
var _sac: Node3D
## Sentry: the head that turns within its arc, where its bolts leave, and the
## weak point on its back.
var turret: Node3D
var mouth: Node3D
var weak_point: Node3D
var _weak_mat: StandardMaterial3D
const SENTRY_ARC := PI / 2.0     # either side of its facing: a 180 deg arc
const SENTRY_RANGE := 40.0
var sentry_range := SENTRY_RANGE
var sentry_burst := 3
const WEAK_REACH := 0.55
const WEAK_MULT := 3.0

# ------------------------------------------------ awareness (campaign only)
## Wave mode leaves `aware` off: every enemy is in combat from the start and
## always knows where the player is. Campaign squads (campaign/squad.gd) turn
## it on before adding the enemy: it then guards or patrols, notices the
## player by sight, noise and damage, searches when it loses them and walks
## back to its post. Combat is the wave-mode AI aimed at `known_pos`.
var aware := false
## dormant / guard / patrol / investigate / combat / search / return
var awareness := "combat"
## Where it stands guard (and returns to), and which way it faces there.
var post := Vector3.ZERO
var post_yaw := 0.0
## Patrol posts, walked in a loop; empty means guard `post`.
var route: Array = []
var route_i := 0
## Gives up the chase past leash + LEASH_SLACK m from `leash_home`.
var leash_home := Vector3.INF
var leash := 40.0
## The squad.gd that owns it (squad alerts), or null.
var squad = null
## Detection meter, 0..1: Investigate at 0.5, Combat at 1.
var detect := 0.0
var known_pos := Vector3.ZERO
var unseen_t := 0.0
## Time spent in the current awareness state.
var aware_t := 0.0
## Where in its look-around cycle this enemy starts, in radians (0..TAU). A
## guard's idle scan turns its real view cone, so this decides when it sees
## the player: it comes from who the guard is, never from an object id or the
## shared random stream. squad.gd sets it before the enemy enters the world;
## anyone else gets one from its type and post (_scan()). < 0 = not set yet.
var scan_phase := -1.0
## A squad alert arriving after a short delay (< 0 = none).
var alert_in := -1.0
var alert_pos := Vector3.ZERO
## Set by the director 90-150 m out: calm enemies update at 2 Hz.
var think_slow := false
## Campaign hazards, set by campaign/director.gd (1.0 in wave mode): sight
## range (spore fog) and shield recharge (blight) multipliers.
var sight_mult := 1.0
## Garrison posts can have a smaller watch area. Direct hits and relayed
## alerts still work at full range.
var watch_radius := INF
var shield_boost := 1.0
## A lancer only starts a lock on a player this close (m); 0 = no limit. Set
## by the director during a sandstorm (campaign/hazards.gd).
var lock_range := 0.0
var _slow_acc := 0.0
var _pause_t := 0.0
var _sweep_t := 0.0

## Campaign items (opt-in; wave mode never sets them):
## - stun(): Shatter Core. While stun_t > 0 the enemy stands still, holds
##   its fire and drops any wind-up (a lancer's charge, a bulwark's slam).
## - decoy: a sentry turret the enemy shoots at instead of the player (it
##   still chases and fights the player; only its aim moves). Cleared when
##   the turret goes.
var stun_t := 0.0
var decoy: Node3D = null

const SIGHT := 35.0
const SIGHT_LANCER := 60.0
const SIGHT_CONE := 0.5736   # cos(55 deg): a 110 deg cone
const LEASH_SLACK := 20.0
const UNSEEN_SEARCH := 8.0
const SEARCH_TIME := 8.0
const INVESTIGATE_TIME := 10.0
const SQUAD_ALERT_RANGE := 30.0
const SQUAD_ALERT_DELAY := 0.5
const CALM_SPEED := {"dormant": 0.0, "guard": 0.5, "patrol": 0.4, "investigate": 0.65, "search": 0.75, "return": 0.55}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The scan phase of member `i` of the group called `key`. The key sets where
## the group starts; each member is then a golden-ratio turn (222.5 deg) on
## from the one before, over the whole cycle. That keeps them apart whatever
## the group's size (52 deg or more for five, 20 for a dozen) and never moves
## one when another is added or lost.
static func scan_phase_for(key: String, i := 0) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	return fposmod(rng.randf() + i * 0.618034, 1.0) * TAU


## What the enemy shoots at: its decoy (a sentry turret) while there is one,
## else the player.
func _aim_node() -> Node3D:
	if decoy != null:
		if is_instance_valid(decoy) and decoy.is_inside_tree() and decoy.is_alive():
			return decoy
		decoy = null
	return player


func _aim_vel(n: Node3D) -> Vector3:
	var v = n.get("velocity")
	return v if v is Vector3 else Vector3.ZERO


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _nav_point(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), p)


func _anim_loop(key: String, speed := 1.0, blend := 0.2) -> void:
	if anim == null:
		return
	var n: String = model.anims.get(key, model.anims.idle)
	anim.speed_scale = speed
	if n != _cur_anim:
		anim.play(n, blend)
		_cur_anim = n


## Once the bone has a pose: undo the skeleton's scale and point the gun
## the way the enemy faces.
func _fit_gun(att: Node3D, size: float) -> void:
	await get_tree().process_frame
	if not is_instance_valid(att) or not is_instance_valid(gun):
		return
	var pb := att.global_transform.basis
	var want := global_transform.basis.scaled(Vector3.ONE * size)
	gun.transform.basis = pb.inverse() * want
	# stalker: turret on its back; lancer: slung under the eye; others: held out front
	var offset: Vector3 = {"stalker": Vector3(0, 0.55, -0.2), "lancer": Vector3(0, -0.5, -0.05)}.get(type, Vector3(0.1, -0.05, -0.42))
	gun.position = pb.inverse() * (global_transform.basis * offset)
	gun.visible = true


func _volatile_blast(at: Vector3) -> void:
	Effects.explode(self, at, VOLATILE_RADIUS, VOLATILE_DAMAGE * dmg_mult, "explosive", null)
