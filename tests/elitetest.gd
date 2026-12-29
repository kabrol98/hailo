extends Node
## Campaign elites, howlers and sentries (design doc "Elites", "New enemy
## types"), as scripted cases in the jungle zone with the game's own code:
## each elite modifier does its thing; a howler reaching an alarm spore puts
## its hive on full alert, and killing it first (or breaking the spores)
## doesn't; a sentry only fires inside its arc, never moves, and its weak
## point takes extra damage; elite chance by threat tier; a tier-3 hive gets
## at least one; elites survive squad despawn / respawn and the save. Run:
##   godot --headless --fixed-fps 60 -- --test=elitetest --zone=jungle --at=landing
## Prints PASS / FAIL per check, then "ELITETEST DONE: N failure(s)".
##
## The director's own squads are switched off; the test places its enemies
## itself around the player at the landing zone, then uses the temple hive.

const EnemyScript = preload("res://scripts/enemy.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const SquadScript = preload("res://scripts/campaign/squad.gd")
const HiveScript = preload("res://scripts/campaign/hive.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const DirectorScript = preload("res://scripts/campaign/director.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var spawned: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _secs(t: float) -> void:
	var n := int(ceil(t * Engine.physics_ticks_per_second))
	for i in n:
		await get_tree().physics_frame


## Wait up to `limit` s for `cond` to hold; returns the game time it took, or -1.
func _until(cond: Callable, limit: float) -> float:
	var n := int(ceil(limit * Engine.physics_ticks_per_second))
	for i in n:
		if cond.call():
			return float(i) / Engine.physics_ticks_per_second
		await get_tree().physics_frame
	return -1.0


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## An aware enemy on guard at `pos` (y ignored), facing `yaw`, optionally an
## elite, under `parent` (the world, or the campaign so its kill is paid).
func _spawn(type: String, pos: Vector3, yaw: float, elite := "", parent: Node = null) -> Node:
	var e := Factory.create(type, 1)
	e.make_elite(elite)
	e.player = player
	e.aware = true
	e.post = _ground(pos)
	e.post_yaw = yaw
	e.leash_home = e.post
	e.leash = 40.0
	e.awareness = "guard"
	(parent if parent != null else main.world).add_child(e)
	e.global_position = e.post + Vector3.UP * 0.3
	e.rotation.y = yaw
	spawned.append(e)
	return e


## Every enemy goes (the test's own and any a splitter left behind).
func _clear() -> void:
	for e in get_tree().get_nodes_in_group("enemy") + spawned:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	spawned.clear()
	for p in main.world.get_children():
		if p.get_script() == ProjectileScript:
			p.queue_free()
	await _secs(0.1)


func _teleport(p: Vector3) -> void:
	player.global_position = _ground(p) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await _secs(0.3)


## Enemy bolts in flight that `e` fired.
func _bolts_from(e: Node) -> Array:
	var out: Array = []
	for p in main.world.get_children() + main.campaign.get_children():
		if p.get_script() == ProjectileScript and p.shooter == e:
			out.append(p)
	return out


## A spot `dist` m from the player on open ground with a clear line to them.
func _clear_spot(dist: float) -> Vector3:
	var pp: Vector3 = player.global_position
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for i in 24:
		var a := TAU * i / 24.0
		var p := _ground(pp + Vector3(cos(a), 0, sin(a)) * dist)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.9, pp + Vector3.UP * 1.3, 1)
		var q2 := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN * 1.0, 1)
		var floor_hit := space.intersect_ray(q2)
		if space.intersect_ray(q).is_empty() and (floor_hit.is_empty() or floor_hit.position.y < p.y + 0.5):
			return p
	return Vector3.INF


func _run() -> void:
	arena = main.arena
	player = main.player
	_check("a zone with a director is loaded", main.Zones.current != "" and main.director != null)
	if fails > 0:
		main.test_finished(fails)
		return
	main.director.disable()
	main.start_game()
	player.godmode = true
	player.scripted = true
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	await _secs(0.5)
	EnemyScript.night = false

	await _elite_basics()
	await _regenerating()
	await _warden()
	await _splitter()
	await _cloaked()
	await _volatile()
	await _reflective()
	await _sentry()
	_elite_chance()
	await _squad_elites()
	await _hive_elite()
	await _howler()
	print("ELITETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _elite_basics() -> void:
	var pp: Vector3 = player.global_position
	var plain := _spawn("trooper", pp + Vector3(-6, 0, -20), PI)
	var e := _spawn("trooper", pp + Vector3(6, 0, -20), PI, "regenerating", main.campaign)
	await _secs(0.2)
	_check("an elite carries its modifier and a HUD identity", e.elite == "regenerating" and e.hud_cue() != ""
		and e.elite_name() == "Regenerating Trooper", e.elite_name() if e.hud_cue() != "" else "no tag")
	_check("elites are worth 3x score", e.score_value == plain.score_value * 3, "%d vs %d" % [e.score_value, plain.score_value])
	var glow: Color = e.skin_mat.get_shader_parameter("glow")
	_check("elites have gold veins", glow.is_equal_approx(EnemyScript.ELITE_GOLD)
		and e.glow_mat.albedo_color.is_equal_approx(EnemyScript.ELITE_GOLD * 3.0) and plain.elite == "")
	plain.make_elite("volatile")
	_check("make_elite also works on an enemy already in the world", plain.elite == "volatile" and plain.hud_cue() != ""
		and plain.elite_name() == "Volatile Trooper")
	e.make_elite("cloaked")
	_check("an elite keeps its one modifier", e.elite == "regenerating")
	var bogus := _spawn("stalker", pp + Vector3(0, 0, -24), PI, "glittering")
	_check("an unknown modifier is ignored", bogus.elite == "" and bogus.hud_cue() == "")
	# salvage: the director pays 3x for an elite
	var camp: Node = main.campaign
	main.director.add_extra(e)
	var before: int = camp.salvage_carried
	var picks: int = camp.get_children().filter(func(n): return n.get_script() == PickupScript).size()
	e.take_damage(1e6, "ballistic", pp, null)
	await _secs(0.1)
	var paid: int = camp.salvage_carried - before
	_check("an elite kill pays 3x salvage", paid == int(DirectorScript.KILL_SALVAGE.trooper) * 3, "%d" % paid)
	var after: int = camp.get_children().filter(func(n): return n.get_script() == PickupScript).size()
	_check("an elite always drops a pickup", after == picks + 1, "%d -> %d" % [picks, after])
	for n in camp.get_children():
		if n.get_script() == PickupScript:
			n.queue_free()
	await _clear()


func _regenerating() -> void:
	var pp: Vector3 = player.global_position
	var e := _spawn("trooper", pp + Vector3(0, 0, -22), PI, "regenerating")
	var plain := _spawn("trooper", pp + Vector3(8, 0, -22), PI)
	await _secs(0.2)
	for x in [e, plain]:
		x.shield = 0.0
		x.take_damage(35.0, "ballistic", pp, null)
	var hurt: float = e.health
	await _secs(2.0)
	_check("regeneration waits 3 s after damage", absf(e.health - hurt) < 0.01, "%.1f -> %.1f" % [hurt, e.health])
	await _secs(3.0)
	# from 3 s to 5 s: 2 s at 3% of max a second
	var want: float = hurt + e.max_health * 0.03 * 2.0
	_check("then it heals 3% of its health a second", absf(e.health - want) < e.max_health * 0.015,
		"%.1f, expected %.1f" % [e.health, want])
	_check("an ordinary enemy doesn't", absf(plain.health - hurt) < 0.01, "%.1f" % plain.health)
	await _clear()


func _warden() -> void:
	var pp: Vector3 = player.global_position
	# all facing away from the player (calm, standing still)
	var w := _spawn("trooper", pp + Vector3(0, 0, -25), 0.0, "warden")
	var near := _spawn("trooper", pp + Vector3(4, 0, -26), 0.0)
	var far := _spawn("trooper", pp + Vector3(-22, 0, -25), 0.0)
	await _secs(0.5)
	for x in [near, far]:
		x.shield = 0.0
		x.shield_delay = 0.0
	var t := 1.0
	await _secs(t)
	var ratio: float = near.shield / maxf(far.shield, 0.01)
	_check("allies within 10 m of a warden recharge shields 50% faster", absf(ratio - 1.5) < 0.1,
		"%.1f vs %.1f in %.0f s (x%.2f)" % [near.shield, far.shield, t, ratio])
	_check("the warden is tethered to the near ally only", w.warded().has(near) and not w.warded().has(far)
		and w._tethers.any(func(m): return m.visible))
	w.take_damage(1e6, "ballistic", pp, null)
	await _secs(0.6)   # the last boost runs out
	near.shield = 0.0
	far.shield = 0.0
	await _secs(1.0)
	_check("killing the warden ends it", absf(near.shield - far.shield) < 0.5 and not w._tethers.any(func(m): return m.visible),
		"%.1f vs %.1f" % [near.shield, far.shield])
	await _clear()


func _splitter() -> void:
	var pp: Vector3 = player.global_position
	var e := _spawn("stalker", pp + Vector3(0, 0, -22), 0.0, "splitter", main.campaign)
	await _secs(0.3)
	var extras_before: int = main.director.extras.size()
	var at: Vector3 = e.global_position
	e.take_damage(1e6, "ballistic", pp, null)
	await _secs(0.3)
	var kids := get_tree().get_nodes_in_group("enemy").filter(func(x): return x.minion)
	var small := true
	for x in kids:
		small = small and x.type == "stalker" and x.alive and x.global_position.distance_to(at) < 5.0 \
			and x.max_health < e.max_health * 0.5 and x.height < e.height
	_check("a splitter bursts into 3 small stalkers", kids.size() == 3 and small, "%d minions" % kids.size())
	_check("they come out fighting", kids.all(func(x): return x.awareness == "combat"))
	_check("the campaign director counts them", main.director.extras.size() >= extras_before + 3,
		"%d -> %d" % [extras_before, main.director.extras.size()])
	await _clear()
	# against a face too steep to stand on, with nothing behind it to land on,
	# like the walls of the Hulk's height field
	var foot: Vector3 = _ground(pp + Vector3(0, 0, -22))
	var face := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	var quad := [Vector3(0, -1, 12), Vector3(0, -1, -12), Vector3(0.2, 8, -12), Vector3(0.2, 8, 12)]
	sh.set_faces(PackedVector3Array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]]))
	cs.shape = sh
	face.add_child(cs)
	face.position = foot
	main.world.add_child(face)
	e = _spawn("stalker", foot + Vector3(-0.62, 0, 0), 0.0, "splitter", main.campaign)
	await _secs(0.3)
	at = e.global_position
	e.take_damage(1e6, "ballistic", pp, null)
	await get_tree().physics_frame
	kids = get_tree().get_nodes_in_group("enemy").filter(func(x): return x.minion)
	var worst := -INF
	for x in kids:
		worst = maxf(worst, x.global_position.x - (foot.x + (x.global_position.y - foot.y + 1.0) / 45.0))
	_check("none of them starts inside the wall it died against", kids.size() == 3 and at.x > foot.x - 1.2 and worst < -0.15,
		"%d minions, parent %.2f m off, worst %.2f m" % [kids.size(), foot.x - at.x, -worst])
	face.queue_free()
	_check("splitter is a stalker-only modifier", EnemyScript.elite_mods_for("stalker").has("splitter")
		and not EnemyScript.elite_mods_for("trooper").has("splitter"))
	await _clear()


func _cloaked() -> void:
	var pp: Vector3 = player.global_position
	var e := _spawn("trooper", pp + Vector3(0, 0, -28), 0.0, "cloaked")
	await _secs(1.0)
	var far_a: float = e.cloak_alpha()
	_check("a cloaked elite is nearly invisible beyond 15 m", far_a > 0.8 and e.hud_cue() == "", "transparency %.2f" % far_a)
	e.global_position = _ground(pp + Vector3(0, 0, -8)) + Vector3.UP * 0.3
	e.post = _ground(pp + Vector3(0, 0, -8))
	await _secs(1.0)
	_check("it shows up close", e.cloak_alpha() < 0.1 and e.hud_cue() != "", "transparency %.2f" % e.cloak_alpha())
	e.global_position = _ground(pp + Vector3(0, 0, -28)) + Vector3.UP * 0.3
	e.post = _ground(pp + Vector3(0, 0, -28))
	await _secs(1.0)
	e.velocity = Vector3(e.speed, 0, 0)
	var lo := 1.0
	for i in 30:
		e._cloak_update(1.0 / 60.0, 28.0)
		lo = minf(lo, e.cloak_alpha())
	_check("a shimmer gives it away when it moves", lo < far_a - 0.05, "down to %.2f" % lo)
	await _clear()


func _volatile() -> void:
	var pp: Vector3 = player.global_position
	var base := pp + Vector3(0, 0, -22)
	var v := _spawn("stalker", base, 0.0, "volatile")
	var by := _spawn("trooper", base + Vector3(2, 0, 0), 0.0)
	var safe := _spawn("trooper", base + Vector3(-8, 0, 0), 0.0)
	await _secs(0.3)
	v.take_damage(1e6, "ballistic", pp, null)
	await _secs(0.9)
	var untouched: bool = by.shield >= by.max_shield - 0.01 and by.health >= by.max_health - 0.01
	_check("a volatile elite doesn't blow at once", untouched)
	await _secs(0.6)
	_check("it explodes 1.2 s after death and hurts what's close", by.shield < by.max_shield - 1.0 or by.health < by.max_health,
		"shield %.0f/%.0f health %.0f" % [by.shield, by.max_shield, by.health])
	_check("not what's 8 m away (3.6 m blast)", safe.shield >= safe.max_shield - 0.01 and safe.health >= safe.max_health - 0.01)
	await _clear()


func _reflective() -> void:
	var pp: Vector3 = player.global_position
	var r := _spawn("trooper", pp + Vector3(0, 0, -18), 0.0, "reflective")
	var plain := _spawn("trooper", pp + Vector3(6, 0, -18), 0.0)
	await _secs(0.3)
	var s0: float = r.shield
	var hit: Vector3 = r.global_position + Vector3.UP * 1.2 + (pp - r.global_position).normalized() * 0.5
	var res: String = r.take_damage(20.0, "plasma", pp, hit)
	await get_tree().physics_frame
	var bolts := _bolts_from(r)
	_check("plasma on a reflective shield does no damage", res == "hit" and is_equal_approx(r.shield, s0)
		and is_equal_approx(r.health, r.max_health), "shield %.1f -> %.1f" % [s0, r.shield])
	var toward := false
	for b in bolts:
		toward = toward or (b.vel as Vector3).normalized().dot((pp + Vector3.UP * 1.1 - hit).normalized()) > 0.95
	_check("and comes back at the shooter", bolts.size() == 1 and toward, "%d bolts" % bolts.size())
	r.take_damage(20.0, "ballistic", pp, hit)
	_check("ballistic fire still breaks its shield", r.shield < s0 - 1.0)
	plain.take_damage(20.0, "plasma", pp, null)
	_check("an ordinary shield takes the plasma", plain.shield < plain.max_shield - 1.0 and _bolts_from(plain).is_empty())
	await _clear()


func _sentry() -> void:
	var pp: Vector3 = player.global_position
	var p := _clear_spot(20.0)
	_check("found a clear spot for the sentry", p != Vector3.INF)
	if p == Vector3.INF:
		return
	var s := _spawn("sentry", p, _yaw_to(p, pp), "", main.campaign)
	await _secs(0.5)
	var start: Vector3 = s.global_position
	_check("a sentry is an enemy (bot, radar, salvage)", s.is_in_group("enemy") and s.is_in_group("damageable"))
	var t := await _until(func(): return s.awareness == "combat", 5.0)
	_check("it spots a player in front of it", t >= 0.0, "%.1f s" % t)
	var fired := 0
	for i in 4 * 60:
		await get_tree().physics_frame
		fired = maxi(fired, _bolts_from(s).size())
	_check("and spits bolts at them", fired > 0, "%d bolts in flight at most" % fired)
	_check("it never moves", Vector2(s.global_position.x - start.x, s.global_position.z - start.z).length() < 0.05)
	_check("its arc is 180 degrees", s.in_arc(s.global_position + s.global_transform.basis * Vector3(-0.98, 0, -0.17) * 10.0)
		and not s.in_arc(s.global_position + s.global_transform.basis * Vector3(-0.98, 0, 0.17) * 10.0)
		and not s.in_arc(s.global_position + s.global_transform.basis.z * 10.0))
	# turn it away: the player is behind it now
	s.post_yaw = _yaw_to(p, pp) + PI
	await _secs(1.5)
	s.alert(pp)
	var behind := 0
	var old := _bolts_from(s)   # shots from before, still flying out over the gorge
	for i in 4 * 60:
		await get_tree().physics_frame
		behind = maxi(behind, _bolts_from(s).filter(func(b): return b not in old).size())
	_check("it can't fire behind itself", behind == 0 and s.awareness == "combat" and not s.in_arc(pp), "%d bolts" % behind)
	# the weak point on its back
	var h0: float = s.health
	var res: String = s.take_damage(10.0, "ballistic", pp, s.weak_point.global_position)
	var weak := h0 - float(s.health)
	var front: Vector3 = s.global_position + Vector3.UP * 1.5 - s.global_transform.basis.z * 0.8
	h0 = s.health
	s.take_damage(10.0, "ballistic", pp, front)
	var body := h0 - float(s.health)
	_check("its weak point takes extra damage", is_equal_approx(weak, body * 3.0) and res == "headshot",
		"%.1f vs %.1f" % [weak, body])
	_check("it has 300 HP (normal difficulty)", is_equal_approx(s.max_health, 300.0), "%.0f" % s.max_health)
	var camp: Node = main.campaign
	main.director.add_extra(s)
	var before: int = camp.salvage_carried
	s.take_damage(1e6, "ballistic", pp, null)
	await _secs(0.1)
	_check("killing it pays salvage", camp.salvage_carried - before == int(DirectorScript.KILL_SALVAGE.sentry))
	await _clear()
	# a squad owns one like any other member
	var base := _ground(pp + Vector3(0, 0, -30))
	var sq = SquadScript.new({"id": "sentry_sq", "home": base, "leash": 30.0, "members": [
		{"type": "sentry", "post": base, "yaw": 0.0}, {"type": "trooper", "post": base + Vector3(4, 0, 0), "yaw": 0.0}]})
	sq.spawn(main.world, player, arena)
	await _secs(0.3)
	var m: Node = sq.members[0]
	m.take_damage(50.0, "ballistic", pp, null)
	var hp: float = m.health
	sq.despawn()
	await _secs(0.1)
	sq.spawn(main.world, player, arena)
	await _secs(0.1)
	_check("a squad's sentry despawns and comes back with its health", sq.members[0].type == "sentry"
		and is_equal_approx(sq.members[0].health, hp) and sq.members[0].global_position.distance_to(base) < 1.0)
	sq.despawn()
	await _clear()


func _elite_chance() -> void:
	var line := ""
	for tier in [1, 2, 3, 4, 5]:
		var members: Array = []
		for i in 3000:
			members.append({"type": "trooper", "post": Vector3.ZERO, "yaw": 0.0})
		var sq = SquadScript.new({"id": "chance", "home": Vector3.ZERO, "tier": tier, "members": members})
		var n: int = sq.elites().size()
		var want: float = SquadScript.elite_chance(tier)
		var frac := float(n) / 3000.0
		line += " %d:%.1f%%" % [tier, frac * 100.0]
		if tier == 1:
			_check("tier 1 has no elites", n == 0, "%d" % n)
		else:
			_check("tier %d: about %.0f%% elites" % [tier, want * 100.0], absf(frac - want) < want * 0.3, "%.1f%%" % (frac * 100.0))
	print("elite rate by tier:" + line)
	var hw: Array = []
	for i in 500:
		hw.append({"type": ["howler", "sentry"][i % 2], "post": Vector3.ZERO})
	var hs = SquadScript.new({"id": "hs", "home": Vector3.ZERO, "tier": 6, "members": hw})
	_check("howlers and sentries are never elites", hs.elites().is_empty())
	var st: Array = []
	for i in 2000:
		st.append({"type": "stalker", "post": Vector3.ZERO})
	var ss = SquadScript.new({"id": "ss", "home": Vector3.ZERO, "tier": 5, "members": st})
	var mods := {}
	for m in ss.elites():
		mods[m.elite] = true
		if not EnemyScript.ELITE_MODS[m.elite].has("stalker"):
			mods["bad"] = true
	_check("rolls only pick a modifier the type can carry", not mods.has("bad") and mods.has("splitter"), str(mods.keys()))


func _squad_elites() -> void:
	var pp: Vector3 = player.global_position
	var base := pp + Vector3(0, 0, -30)
	var spec := {"id": "elite_sq", "home": base, "leash": 40.0, "tier": 1, "members": [
		{"type": "trooper", "post": base, "yaw": PI, "elite": "regenerating"},
		{"type": "stalker", "post": base + Vector3(4, 0, 0), "yaw": PI},
		{"type": "trooper", "post": base + Vector3(-4, 0, 0), "yaw": PI}]}
	var sq = SquadScript.new(spec)
	_check("a member spec can force an elite (even at tier 1)", sq.roster[0].elite == "regenerating"
		and sq.roster[1].elite == "" and sq.roster[2].elite == "")
	sq.roster[1]["elite"] = "volatile"   # as if a roll at a higher tier made it one
	sq.spawn(main.world, player, arena)
	await _secs(0.2)
	_check("spawned members carry their roster's elite", sq.members[0].elite == "regenerating" and sq.members[1].elite == "volatile"
		and sq.members[2].elite == "")
	sq.members[2].take_damage(1e6, "ballistic", pp, null)
	await _secs(0.1)
	sq.despawn()
	await _secs(0.1)
	sq.spawn(main.world, player, arena)
	await _secs(0.2)
	var by_type := {}
	for e in sq.members:
		by_type[e.type] = e.elite
	_check("elites survive a despawn and respawn", sq.members.size() == 2 and by_type.get("trooper") == "regenerating"
		and by_type.get("stalker") == "volatile", str(by_type))
	var saved: Array = sq.save_state()
	sq.despawn()
	await _secs(0.1)
	var sq2 = SquadScript.new(spec)
	sq2.load_state(saved)
	_check("elites survive the save", sq2.size() == 2 and sq2.roster[0].elite == "regenerating" and sq2.roster[1].elite == "volatile",
		str(saved))
	var sq3 = SquadScript.new(spec)
	sq3.load_state([{"i": 0}, {"i": 1}])
	_check("an old save without elites keeps the spec's forced one", sq3.roster[0].elite == "regenerating" and sq3.roster[1].elite == "")
	sq.restore()
	_check("restoring the squad (a hive reset) keeps forced elites", sq.roster[0].elite == "regenerating" and sq.size() == 3)
	await _clear()


## A squad of `n` troopers at `tier` that rolled no elite.
func _plain_squad(tag: String, tier: int, base: Vector3) -> Object:
	for k in 200:
		var members: Array = []
		for i in 3:
			members.append({"type": "trooper", "post": base + Vector3(3 * i, 0, 0), "yaw": 0.0})
		var sq = SquadScript.new({"id": "%s%d" % [tag, k], "home": base, "tier": tier, "members": members})
		if sq.elites().is_empty():
			return sq
	return null


func _hive_elite() -> void:
	var base := _ground(player.global_position + Vector3(0, 0, -40))
	for tier in [2, 3]:
		var sq = _plain_squad("hive_t%d_" % tier, tier, base)
		var h := HiveScript.new()
		h.player = player
		main.world.add_child(h)
		h.squads.append(sq)
		h.setup({"id": "test.hive.t%d" % tier, "title": "Test", "center": base, "radius": 20.0,
			"heart": base + Vector3(0, 0, -8), "pods": [], "tier": tier}, arena)
		var n: int = sq.elites().size()
		if tier >= 3:
			_check("a tier-3 hive always has an elite", n == 1, "%d" % n)
			var again = SquadScript.new({"id": sq.id, "home": base, "tier": tier, "members": sq.original.map(func(m): return m)})
			_check("the hive's elite sticks on its squad's spec", again.elites().size() == 1)
		else:
			_check("a tier-2 hive doesn't force one", n == 0, "%d" % n)
		h.queue_free()
	await _secs(0.1)


func _howler_of(hive: Node) -> Node:
	for sq in hive.squads:
		for e in sq.members:
			if is_instance_valid(e) and e.alive and e.type == "howler":
				return e
	return null


func _nearest_alarm(hive: Node, p: Vector3) -> float:
	var best := 1e9
	for a in hive.alarms:
		if is_instance_valid(a):
			best = minf(best, Vector2(a.global_position.x - p.x, a.global_position.z - p.z).length())
	return best


func _hive_down(hive: Node) -> void:
	hive.reset()
	for sq in hive.squads:
		sq.despawn()
	await _clear()


func _howler() -> void:
	var hive: Node = main.campaign.hives[0]
	await _teleport(arena.pois()["hive approach"])
	for sq in hive.squads:
		sq.spawn(main.world, player, arena)
	await _secs(1.0)
	var how := _howler_of(hive)
	_check("the temple hive has a howler and two alarm spores", how != null and hive.alarm_only and hive.live_alarms().size() == 2)
	if how == null:
		return
	_check("a howler is unarmed", how.weapon_id == "" and how.gun == null)
	how.alert(player.global_position)
	var t := await _until(func(): return hive.full_alert, 25.0)
	_check("a howler that reaches an alarm spore puts the hive on full alert", t >= 0.0 and hive.alarm_by == "howler",
		"%.1f s, raised by '%s'" % [t, hive.alarm_by])
	_check("it got there", is_instance_valid(how) and _nearest_alarm(hive, how.global_position) < 3.5,
		"%.1f m from a spore" % (_nearest_alarm(hive, how.global_position) if is_instance_valid(how) else -1.0))
	await _hive_down(hive)
	_check("a reset hive is calm again with its spores", not hive.full_alert and hive.live_alarms().size() == 2)

	# kill the howler first: the fight stays split into squads
	for sq in hive.squads:
		sq.spawn(main.world, player, arena)
	await _secs(1.0)
	how = _howler_of(hive)
	how.take_damage(1e6, "ballistic", player.global_position, null)
	hive.squads[0].members[0].alert(player.global_position)
	var fighting := false
	for i in 12 * 60:
		await get_tree().physics_frame
		fighting = fighting or hive.squads.any(func(sq): return sq.in_combat())
	_check("with the howler dead first, fighting doesn't bring full alert", fighting and not hive.full_alert,
		"fighting=%s full_alert=%s" % [fighting, hive.full_alert])
	await _hive_down(hive)

	# break the spores: a live howler has nowhere to run
	for sq in hive.squads:
		sq.spawn(main.world, player, arena)
	await _secs(1.0)
	for a in hive.live_alarms():
		a.take_damage(1e6, "explosive", player.global_position, null)
	await _secs(0.2)
	how = _howler_of(hive)
	how.alert(player.global_position)
	await _secs(10.0)
	var saved: Dictionary = hive.save_state()
	_check("with its spores broken a howler can't raise the alarm", not hive.full_alert and saved.get("alarms") == [false, false],
		str(saved.get("alarms")))
	await _hive_down(hive)
	_check("a reset regrows the spores", hive.live_alarms().size() == 2)

	# the hive's sentries grow from it: they wither with the heart
	for sq in hive.squads:
		sq.spawn(main.world, player, arena)
	await _secs(1.0)
	var sentries := 0
	for sq in hive.squads:
		sentries += sq.members.filter(func(e): return e.type == "sentry" and e.alive).size()
	hive.heart.take_damage(1e6, "explosive", player.global_position, null)
	await _secs(1.2)
	var left := 0
	for sq in hive.squads:
		left += sq.roster.filter(func(m): return m.type == "sentry").size()
	_check("its sentries wither when the heart dies", sentries == 2 and left == 0, "%d -> %d" % [sentries, left])
	await _hive_down(hive)
