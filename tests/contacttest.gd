extends Node
## Boots and bullets by surface (scripts/contact/). Walks the real capsule over
## every boundary and checks what each step met.
##   godot --headless --audio-driver Dummy -- --test=contacttest --level=jungle
## --zone=jungle walks the campaign's layout. On arctic (or --zone=frost) it
## walks between snow and lake ice instead, and
## on the other levels it tests the spawn surface and projectile impacts.
const Contact = preload("res://scripts/contact/contact.gd")
const Effects = preload("res://scripts/effects.gd")
const Decals = preload("res://scripts/decals.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const Levels = preload("res://scripts/levels.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Weapons = preload("res://scripts/weapons.gd")
const DT := 1.0 / 60.0


## Remembers how fast the fastest drop left, along the ground.
class Spy extends "res://scripts/contact/spray.gd":
	var fastest := 0.0

	func fleck(at: Vector3, vel: Vector3, size: float, color: Color, life: float, form: Dictionary) -> void:
		fastest = maxf(fastest, vel.slide(Vector3.UP).length())
		super(at, vel, size, color, life, form)


var main: Node
var fails := 0
var contact: Contact
var player: CharacterBody3D
var steps: Array[Dictionary] = []
var hits: Array[Dictionary] = []


func _ready() -> void:
	main.game_started = true
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	await run()
	print("CONTACTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", label, "" if detail.is_empty() else "  (%s)" % detail)


func run() -> void:
	contact = main.soundscape.contact
	player = main.player
	player.scripted = true
	player.autobot = false
	player.godmode = true
	main.state = "playing"
	get_tree().paused = false
	if main.campaign:
		# Patrols find the walker and stand in its way.
		main.campaign.process_mode = Node.PROCESS_MODE_DISABLED
		for e in get_tree().get_nodes_in_group("enemy"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	contact.stepped.connect(func(id: StringName, at: Vector3, force: float):
		var clip: String = contact._steps[posmod(contact._step_i - 1, Contact.STEP_VOICES)].stream.resource_path.get_file()
		steps.append({"id": id, "at": at, "force": force, "foot": player.global_position, "clip": clip, "tick": Engine.get_physics_frames()}))
	contact.struck.connect(func(id: StringName, at: Vector3, pellets: int): hits.append({"id": id, "at": at, "pellets": pellets}))
	await _frames(4)
	_clips()
	if contact.surfaces == null:
		await _fallback(main.arena.biome)
	elif main.arena.biome in ["desert", "city", "ship"]:
		await _survey()
	elif main.arena.biome == "arctic":
		await _frost()
	else:
		_low = contact.surfaces.sheet_y - 3.0
		_places()
		await _walks()
		await _edges()
		await _air()
		await _respawn()
		await _shots()
		_dash()
		await _pools()
		var known: RefCounted = contact.surfaces
		contact.surfaces = null
		await _fallback("jungle")
		contact.surfaces = known


func _survey() -> void:
	var biome: String = main.arena.biome
	if biome == "desert":
		_place("relay grate", Vector3(0, 0, 5.07), &"metal")
		_place("beyond the grate", Vector3(0, 0, 5.6), &"sand")
	var spawn: Vector3 = main.arena.player_spawn
	if main.Zones.current == "meridian":   # it starts on a roof
		_lift = main.arena.height_at(spawn.x, spawn.z)
	var at := Vector2(spawn.x, spawn.z)
	await _stand(at, at + Vector2.UP)
	var foot: Vector3 = player.global_position
	var id := _under(foot)
	_check("spawn has a footstep family", Contact.STEPS.has(id), str(id))
	contact._stride = Contact.STRIDE
	player.velocity = Vector3.FORWARD * 6.0
	contact.track(player, DT)
	_check("step on the spawn surface", not steps.is_empty() and steps.back().id == id)
	var space := player.get_world_3d().direct_space_state
	var eye := foot + Vector3.UP
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, foot + Vector3.DOWN, 1))
	hits.clear()
	seed(174)
	var expected := randi()
	seed(174)
	if not hit.is_empty():
		Contact.impact(player, eye, hit)
	_check("single impact uses the same surface without a random draw",
		hits.size() == 1 and hits[0].id == id and expected == randi(), str(hits))
	if not hit.is_empty():
		for friendly in [true, false]:
			hits.clear()
			var bolt := preload("res://scripts/projectile.gd").new()
			bolt.from_player = friendly
			bolt.color = Color.CYAN if friendly else Color.RED
			main.world.add_child(bolt)
			bolt.global_position = eye
			bolt._impact(hit)
			_check("bolt lands on " + str(id), hits.size() == 1 and hits[0].id == id)
	var known: RefCounted = contact.surfaces
	contact.surfaces = null
	await _fallback(biome)
	contact.surfaces = known


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _clips() -> void:
	for family: String in Sfx.CONTACT:
		var used := {}
		var last := -1
		var repeats := 0
		for i in 80:
			contact._clip(family)
			var take: int = contact._last[family]
			repeats += int(take == last)
			last = take
			used[take] = true
		var ok: bool = Sfx.CONTACT[family] >= 4 and used.size() == Sfx.CONTACT[family] and repeats == 0
		for i: int in Sfx.CONTACT[family]:
			var clip := Sfx.contact_clip(family, i)
			ok = ok and not clip.stereo and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED and clip.get_length() > 0.2
		_check("%s: %d takes, all used, none twice running" % [family, Sfx.CONTACT[family]], ok)
	for voice: Node in contact._steps + contact._hits:
		if voice.bus != &"Effects" or not voice.is_in_group("game_audio"):
			_check("voices on the Effects bus", false, str(voice))


# ---------------------------------------------------------------- places

## How far up the ground this test walks on lies (a zone can climb).
var _lift := 0.0
## And how far down it lies.
var _low := 0.0


func _top(x: float, z: float, from := 12.0) -> Vector3:
	from += _lift
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, minf(-5.0, _low), z), 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(x, -99.0, z)


func _under(at: Vector3) -> StringName:
	return contact.surfaces.under(at, player.get_world_3d().direct_space_state, [player.get_rid()])


func _place(label: String, at: Vector3, want: StringName) -> void:
	var got := _under(at)
	_check("%s is %s" % [label, want], got == want, "%s at %s" % [got, at])


## A point on the creek's line with the ground well under the sheet.
func _ford() -> Vector2:
	var pts: Array = main.arena.creek_pts
	var best := Vector2.INF
	var by := Vector2(-21, 46)
	if main.campaign:   # the gorge: wade in from the drowned side
		by = Vector2(-26, 68)
	for i in pts.size() - 1:
		for k in 9:
			var p: Vector2 = (pts[i] as Vector2).lerp(pts[i + 1], (k + 0.5) / 9.0)
			if absf(p.x) < main.arena.half - 4.0 and p.distance_to(by) < best.distance_to(by):
				if main.campaign and absf(contact.surfaces.sheet_y - main.arena.height_at(p.x, p.y) - 0.55) > 0.12:
					continue
				best = p
	return best


func _places() -> void:
	var s: RefCounted = contact.surfaces
	_place("the yard", _top(-3.5, 9.6), &"earth")
	_place("the tread plate at the door", _top(0.0, 5.6, 1.0), &"deck")
	_place("the duty floor", _top(0.4, -1.0, 2.0), &"deck")
	_place("the bunker roof", _top(1.2, -4.0), &"stone")
	_place("the roof ramp", _top(5.0, -13.0), &"metal")
	_place("the foot of the roof ramp", _top(5.0, -17.9), &"metal")
	_place("beside the bunker", _top(-9.4, 1.4), &"earth")
	_place("the tower deck", _top(-27.0, 16.0, 7.0), &"wood")
	_place("the tower ramp", _top(-27.0, 24.0, 7.0), &"wood")
	var wet := 0
	for x in range(-79, 80, 5):
		for z in range(-79, 40, 5):
			for y: float in [0.0, 0.12, 4.0]:
				wet += int(s.depth_at(Vector3(x * 0.1, y, z * 0.1)) > 0.0)
	_check("no water anywhere in the bunker or on its roof", wet == 0, str(wet))
	var ford := _ford()
	var bed := _top(ford.x, ford.y, 3.0)
	_place("the creek", bed, &"water")
	_check("knee deep in the middle", s.depth_at(bed) > 0.4 and s.depth_at(bed) < 0.7, "%.2f m" % s.depth_at(bed))
	_check("dry on a stone standing clear of it", s.depth_at(Vector3(bed.x, s.sheet_y + 0.05, bed.z)) == 0.0)
	# The registered sheet has to be the one that is drawn: anywhere the ground
	# dips below it inside the playable area must be inside the area.
	var dry_pits := 0
	var half := int(main.arena.half)
	for x in range(-half, half, 2):
		for z in range(-half, half, 2):
			if main.arena.height_at(x, z) < s.sheet_y - 0.05 and not s.sheet_area.has_point(Vector2(x, z)):
				dry_pits += 1
	_check("no ground below the waterline is outside the sheet", dry_pits == 0, str(dry_pits))
	if main.campaign:
		var pad: Vector3 = main.arena.LANDING
		_place("the landing pad", _top(pad.x + 3.0, pad.z - 2.0, pad.y + 3.0), &"deck")
		_place("off the landing pad", _top(pad.x + 9.4, pad.z, pad.y + 3.0), &"earth")


## Snow and the frozen lake, in the wave level or the campaign zone.
func _frost() -> void:
	var s: RefCounted = contact.surfaces
	var lake: Vector2 = s.sheet_area.get_center()
	var rim: Vector2 = s.sheet_area.size * 0.5
	if main.campaign:
		var st: Vector3 = main.arena.STATION
		_place("the station's upper floor", _top(st.x + 9.0, st.z + 6.0, main.arena.FLOORS[1] + 2.0), &"deck")
		var pad: Vector3 = main.arena.PAD
		_place("the landing pad", _top(pad.x + 3.0, pad.z - 2.0, pad.y + 3.0), &"deck")
		_place("off the landing pad", _top(pad.x + 9.4, pad.z, pad.y + 3.0), &"snow")
	else:
		_place("the duty floor", _top(0.4, -3.0, 2.0), &"deck")
		_place("the snow outside", _top(-3.0, 17.0, 3.0), &"snow")
	var strays := 0
	var half := int(main.arena.half)
	for x in range(-half, half, 2):
		for z in range(-half, half, 2):
			var out := ((Vector2(x, z) - lake) / rim).length()
			var under: float = s.depth_at(Vector3(x, main.arena.height_at(x, z), z))
			strays += int(out > 1.0 and under > 0.0) + int(out < 0.8 and under == 0.0)
	_check("ice is the drawn lake and nothing else", strays == 0, str(strays))
	# A way out from the north shore clear of the ship, ridges and stores.
	var way := Vector2(0.0, -rim.y) if main.campaign else Vector2(rim.x * 0.5, rim.y * -0.866)
	var shore := lake + way * 1.2
	_lift = s.sheet_y + 0.39
	var out_there := lake + way * 0.57
	for gait: String in ["walk", "crouch", "sprint"]:
		await _cross("snow and lake ice", shore, out_there, [&"snow", &"ice"], gait)
	_check("nothing splashes on ice", contact.spray._sheets.ripple.until == 0.0)
	var eye := Vector3(out_there.x, s.sheet_y + 1.8, out_there.y)
	var crack := _strike(eye, Vector3(out_there.x + 1.0, s.sheet_y, out_there.y))
	_check("a shot into the lake stops on the ice", crack.get("id") == &"ice" and absf(crack.at.y - s.sheet_y) < 0.001, str(crack))
	var bank := _top(shore.x, shore.y, 12.0)
	var drift := _strike(bank + Vector3(0.0, 1.6, 0.0), bank + Vector3(1.0, 0.0, 0.0))
	_check("a shot into the shore is snow", drift.get("id") == &"snow", str(drift))


# ---------------------------------------------------------------- walking

func _stand(at: Vector2, toward: Vector2) -> void:
	player.in_move = Vector2.ZERO
	player.in_sprint = false
	player.in_crouch = false
	# the Hulk's decks are up to 38 m over its lowest
	var g: float = main.arena.height_at(at.x, at.y)
	var deck := g if g > 5.0 else 0.0
	var top := _top(at.x, at.y, deck + 2.2)
	player.global_position = (top if top.y > -90.0 else _top(at.x, at.y, deck + 12.0)) + Vector3.UP * 0.02
	player.velocity = Vector3.ZERO
	player.rotation.y = atan2(at.x - toward.x, at.y - toward.y)
	player.reset_physics_interpolation()
	await _frames(12)
	contact._stride = 0.0
	contact._cover = contact.surfaces.cover(player.global_position) if contact.surfaces else &""
	steps.clear()


## Walk from a to b and back. Every step has to name the surface it is on, one
## at a time, and both sides of the boundary have to be heard each way.
func _cross(label: String, a: Vector2, b: Vector2, want: Array, gait: String) -> void:
	await _stand(a, b)
	var wrong := ""
	var close := ""
	var pace: float = {"walk": player.WALK_SPEED, "crouch": player.CROUCH_SPEED, "sprint": player.SPRINT_SPEED}[gait]
	for leg in 2:
		var to := b if leg == 0 else a
		player.rotation.y = atan2(player.global_position.x - to.x, player.global_position.z - to.y)
		player.in_move = Vector2(0, -1)
		player.in_sprint = gait == "sprint"
		player.in_crouch = gait == "crouch"
		var from := steps.size()
		for i in 600:
			await get_tree().physics_frame
			var left := to - Vector2(player.global_position.x, player.global_position.z)
			if left.length() < 0.35:
				break
			player.rotation.y = atan2(-left.x, -left.y)
		player.in_move = Vector2.ZERO
		await _frames(6)
		var seen: Array = []
		for i in range(from, steps.size()):
			var s := steps[i]
			if not s.id in seen:
				seen.append(s.id)
			var here := contact.surfaces.cover(s.foot)
			var expect: StringName = here if here != &"" else want[0]
			if s.id != expect:
				wrong += " %s at %s" % [s.id, s.foot]
			# By the clock: a steep bank gives less ground than the legs put in.
			if i > from and (s.tick - steps[i - 1].tick) * DT * pace < Contact.EARLY * 0.9:
				close += " %s after %s" % [s.foot, steps[i - 1].foot]
			if s.id == &"water" and absf(s.at.y - contact.surfaces.sheet_y) > (1.6 if main.campaign else 0.6):
				wrong += " depth"
		var order := want if leg == 0 else [want[1], want[0]]
		_check("%s, %s, %s" % [label, gait, "out" if leg == 0 else "back"], seen == order, "%s in %d steps" % [seen, steps.size() - from])
	_check("%s, %s: right surface every step" % [label, gait], wrong.is_empty(), wrong)
	_check("%s, %s: no double steps" % [label, gait], close.is_empty(), close)


## Dry ground on the near side of the ford.
func _bank() -> Vector2:
	var bank := _ford()
	var out := Vector2(0, 0.25 if main.campaign else -0.25)
	for i in 120:
		bank += out
		if main.arena.height_at(bank.x, bank.y) > contact.surfaces.sheet_y + 0.25:
			break
	return bank + out * 12.0


func _walks() -> void:
	var ford := _ford()
	var bank := _bank()
	for gait: String in ["walk", "crouch", "sprint"]:
		await _cross("trail and deck", Vector2(-0.4, 11.6), Vector2(0.0, 1.0), [&"earth", &"deck"], gait)
		await _cross("bank and creek", bank, ford, [&"earth", &"water"], gait)
	await _stand(ford, bank)
	await _frames(150)
	_check("standing in the creek is silent", steps.is_empty(), str(steps.size()))
	for i in 60:
		player.rotation.y += 0.1
		await get_tree().physics_frame
	_check("turning on the spot is silent", steps.is_empty(), str(steps.size()))
	# Up the ramp, over the roof.
	await _stand(Vector2(5.0, -21.4), Vector2(5.0, -4.0))
	player.in_move = Vector2(0, -1)
	await _frames(168)
	player.in_move = Vector2.ZERO
	var seen: Array = []
	for s in steps:
		if not s.id in seen:
			seen.append(s.id)
	_check("yard, ramp, roof", seen == [&"earth", &"metal", &"stone"], "%s, ended at %s" % [seen, player.global_position])


## Come up to each edge at every part of a stride. The new surface has to be
## heard within EARLY of it, and the first boot into water is always a splash.
func _edges() -> void:
	for way: Array in [["deck", Vector2(-0.4, 11.6), Vector2(0.0, 1.0), ["walk", "crouch"]], ["creek", _bank(), _ford(), ["walk", "crouch", "sprint"]]]:
		var a: Vector2 = way[1]
		var b: Vector2 = way[2]
		var edge := a
		while contact.surfaces.cover(_top(edge.x, edge.y, 2.2)) == &"" and edge != b:
			edge = edge.move_toward(b, 0.02)
		for gait: String in way[3]:
			var late := 0.0
			var firsts := []
			for stride: float in [0.1, 0.5, 0.9, 1.3]:
				await _stand(edge.move_toward(a, 0.9), b)
				contact._stride = stride - 0.9
				player.in_move = Vector2(0, -1)
				player.in_sprint = gait == "sprint"
				player.in_crouch = gait == "crouch"
				var crossed := Vector3.INF
				for i in 120:
					await get_tree().physics_frame
					if crossed == Vector3.INF and contact.surfaces.cover(player.global_position) != &"":
						crossed = player.global_position
					if not steps.is_empty() and steps[-1].id != &"earth":
						break
				late = maxf(late, crossed.distance_to(steps[-1].foot) if not steps.is_empty() and steps[-1].id != &"earth" else INF)
				firsts.append(steps[-1].clip if not steps.is_empty() else "")
			# A tick's travel either side, on a slope.
			_check("%s, %s: heard at the edge" % [way[0], gait], late < Contact.EARLY + 0.35, "%.2f m past it at most" % late)
			if way[0] == "creek":
				_check("%s, %s: the first boot in is a splash" % [way[0], gait], firsts.all(func(c: String): return c.begins_with("splash")), str(firsts))
	player.in_move = Vector2.ZERO
	player.in_sprint = false
	player.in_crouch = false


## Killed in mid-stride and in mid-air, back on its feet at an outpost.
func _respawn() -> void:
	await _stand(_ford(), _bank())
	contact._stride = 1.6
	contact._fall = 7.0
	main.state = "dead"
	await _frames(2)
	player.global_position = _top(-3.5, 9.6) + Vector3.UP * 0.02
	await _frames(2)
	main.state = "playing"
	await _frames(20)
	_check("no step or landing left over at the respawn point", steps.is_empty(), str(steps))


func _air() -> void:
	await _stand(Vector2(0.3, 0.6), Vector2(0.3, -4.0))
	player.in_jump = true
	await _frames(2)
	player.in_jump = false
	var aloft := 0
	for i in 90:
		await get_tree().physics_frame
		if not player.is_on_floor():
			aloft += 1
			if not steps.is_empty():
				break
	_check("a jump on the spot: one landing, on the deck", steps.size() == 1 and steps[0].id == &"deck" and aloft > 20,
		"%d steps, %d ticks up" % [steps.size(), aloft])
	var ford := _ford()
	await _stand(ford, ford + Vector2(6, 0))
	player.in_move = Vector2(0, -1)
	player.in_sprint = true
	await _frames(20)
	steps.clear()
	player.in_jump = true
	await _frames(2)
	player.in_jump = false
	while not player.is_on_floor():
		await get_tree().physics_frame
	await _frames(2)
	_check("a running jump lands once, in the water", steps.size() == 1 and steps[0].id == &"water", str(steps.size()))
	player.in_move = Vector2.ZERO
	player.in_sprint = false


# ---------------------------------------------------------------- bullets

func _aim(at: Vector3) -> void:
	var d: Vector3 = at - player.camera.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func _strike(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + (to - from) * 1.5, 1 | 4, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return contact.strike(from, hit) if not hit.is_empty() else {}


func _shots() -> void:
	var s: RefCounted = contact.surfaces
	var ford := _ford()
	var eye := Vector3(ford.x, 1.6, ford.y - 4.0)
	var wet := _strike(eye, Vector3(ford.x, s.sheet_y, ford.y))
	_check("a shot into the ford stops at the surface", wet.get("id") == &"water" and absf(wet.at.y - s.sheet_y) < 0.001
		and absf(wet.at.z - ford.y) < 0.05, str(wet))
	var slab := _strike(Vector3(0.4, 1.6, 1.0), Vector3(0.6, 0.12, -2.4))
	_check("a shot into the duty floor stops at its top", slab.get("id") == &"deck" and absf(slab.at.y - 0.12) < 0.001, str(slab))
	_check("the yard is earth", _strike(Vector3(-3.5, 1.6, 9.0), Vector3(-3.5, 0.0, 12.0)).get("id") == &"earth")
	_check("the back wall is stone", _strike(Vector3(1.0, 1.6, 0.0), Vector3(1.0, 3.2, -7.7)).get("id") == &"stone")
	for panel: Array in [["front", Vector3(4.6, 1.6, 9.0), Vector3(4.6, 1.5, 4.3)], ["east", Vector3(12.0, 1.6, 1.7), Vector3(8.3, 1.5, 1.7)],
			["back", Vector3(-3.0, 1.6, -12.0), Vector3(-3.0, 1.9, -8.3)]]:
		var hit := _strike(panel[1], panel[2])
		var proud: float = absf((hit.get("at", Vector3.ZERO) - panel[2]).dot(hit.get("normal", Vector3.ZERO)))
		_check("the %s panels are metal, and hit on their face" % panel[0], hit.get("id") == &"metal" and proud > 0.1 and proud < 0.15, str(hit))
	_check("the concrete beside a panel is stone", _strike(Vector3(12.0, 1.6, 3.9), Vector3(8.3, 1.5, 3.9)).get("id") == &"stone")
	var tree: Vector2 = main.arena.tree_spots[0]
	var trunk := Vector3(tree.x, main.arena.height_at(tree.x, tree.y) + 1.5, tree.y)
	var bark := _strike(trunk + Vector3(0, 0, 3.0), trunk)
	_check("a trunk is wood", bark.get("id") == &"wood", str(bark))
	if main.campaign:
		# (nothing in the stopped campaign answers a ray)
		var terminals: Array = main.campaign.find_children("Terminal_*", "", false, false)
		_check("terminal posts are metal", terminals.size() > 1 and terminals.all(func(t: Node): return s.of(t.get_child(0)) == &"metal"), str(terminals.size()))
	# Living things keep their own feedback.
	var guard := Factory.create("stalker", 1)
	guard.player = player
	guard.position = Vector3(-3.0, main.arena.height_at(-3.0, 12.0), 12.0)
	main.world.add_child(guard)
	await _frames(3)
	var chest: Vector3 = guard.global_position + Vector3.UP * 0.8
	var body := PhysicsRayQueryParameters3D.create(chest + Vector3(0, 0, -3.0), chest, 1 | 4, [player.get_rid()])
	var flesh := player.get_world_3d().direct_space_state.intersect_ray(body)
	_check("an enemy is not a surface", flesh.get("collider") == guard and contact.strike(body.from, flesh).is_empty())
	guard.set_physics_process(false)
	guard.global_position = player.global_position + Vector3(0, 0, 18.0)
	var heard: Array[float] = [contact._hush()]
	guard.charge_t = 1.0
	heard.append(contact._hush())
	guard.global_position.z += 40.0
	heard.append(contact._hush())
	_check("steps and hits drop while a Lancer near by winds up", heard == [0.0, Contact.HUSH, 0.0], str(heard))
	guard.free()
	# A world hit has to cost the global stream what it always has. Fire the
	# same shot down each path and compare the next number.
	await _stand(Vector2(-3.5, 8.0), Vector2(-3.5, 14.0))
	for id: String in ["carbine", "breacher", "railgun"]:
		var after: Array[int] = []
		for path in 3:
			var kept: RefCounted = contact.surfaces
			if path == 0:
				contact.remove_from_group("contact")
			elif path == 1:
				contact.surfaces = null
			player.weapons[0] = Weapons.new_state(id)
			player.combat.refresh_viewmodels()
			player.combat.select_weapon(0, true)
			_aim(Vector3(-3.5, 0.0, 13.0))
			hits.clear()
			seed(77)
			for i in 3:
				player.combat._fire(player.weapons[0])
			after.append(randi())
			contact.surfaces = kept
			contact.add_to_group("contact")
		_check("%s spends the same random draws, with surfaces, without and with no contact node" % id, after[0] == after[1] and after[1] == after[2], str(after))
		if id == "breacher":
			var pellets := 0
			for h in hits:
				pellets += h.pellets
			_check("a shotgun blast is one sound per surface", hits.size() == 3 and pellets == 12, "%d sounds, %d pellets" % [hits.size(), pellets])


## The dash and the grapple go through the creek at up to five times a sprint.
## What they throw up should not.
func _dash() -> void:
	var spray := contact.spray
	var spy := Spy.new()
	contact.add_child(spy)
	contact.spray = spy
	var ford := _ford()
	player.global_position = _top(ford.x, ford.y) + Vector3.UP * 0.02
	var state: int = contact._rng.state
	var thrown: Array[float] = []
	for speed: float in [player.SPRINT_SPEED, 47.0]:
		contact._rng.state = state
		spy.fastest = 0.0
		player.velocity = Vector3(0, 0, -speed)
		contact._step(player, player.global_position, speed, 0.0, true)
		thrown.append(spy.fastest)
	_check("a dash throws no more water than a sprint", thrown[0] > 5.0 and is_equal_approx(thrown[0], thrown[1]), str(thrown))
	player.velocity = Vector3.ZERO
	contact.spray = spray
	spy.free()


# ---------------------------------------------------------------- pools

func _pools() -> void:
	await _frames(60)
	contact.silent = false
	var nodes := get_tree().get_node_count()
	var ford := _ford()
	var wet := {"id": &"water", "at": Vector3(ford.x, contact.surfaces.sheet_y, ford.y), "normal": Vector3.UP}
	seed(77)
	var next := randi()
	seed(77)
	for i in 600:
		for id: StringName in Contact.HITS:
			var what := wet if id == &"water" else {"id": id, "at": Vector3(i % 7, 0.0, 11.0), "normal": Vector3.UP}
			contact.land(what)
		contact.settle()
		contact._wet_step(wet.at, Vector3(0, 0, 9.0), 1.0, 0.4, false, i % 8 == 0)
		contact._play_step(contact._clip("wade"), -9.0, 1.0)
	_check("none of them touch the global random stream", randi() == next)
	# Headless runs keep no instances, so watch which slots each hit takes.
	var blank := []
	for id: StringName in Contact.HITS:
		var pools: Dictionary = contact.spray._sheets
		var before := pools.values().map(func(pool: RefCounted): return pool.next)
		contact.land(wet if id == &"water" else {"id": id, "at": Vector3(0.0, 0.0, 11.0), "normal": Vector3.UP})
		var used := []
		for i in pools.size():
			if pools.values()[i].next != before[i]:
				used.append(pools.keys()[i])
		if used != (["fleck", "puff", "ripple"] if id == &"water" else ["fleck", "puff"]):
			blank.append("%s: %s" % [id, used])
	contact.settle()
	_check("every surface throws its own flecks and puffs, and water rings too", blank.is_empty(), ", ".join(blank))
	_check("%d impacts and 600 splashes add no nodes" % (600 * Contact.HITS.size()), get_tree().get_node_count() == nodes, "%d, was %d" % [get_tree().get_node_count(), nodes])
	var idle: Array = contact.spray._sheets.keys().filter(func(kind: String):
		var pool: RefCounted = contact.spray._sheets[kind]
		return not pool.node.visible or pool.until <= contact.spray._now)
	_check("flecks, puffs and ripples are all on screen while they are used", idle.is_empty(), "idle: %s" % [idle])
	await _frames(20)
	await get_tree().create_timer(2.2).timeout
	var shown := 0
	for sheet in contact.spray.get_children():
		shown += int(sheet.visible)
	_check("and not drawn once they are done", shown == 0 and not contact.spray.is_processing(), str(shown))
	for voice: Node in contact._steps + contact._hits:
		voice.stop()
	contact.silent = true
	# The mixer lets go of a stopped clip in its own time, not the game's.
	OS.delay_msec(120)


## Every other level: the biome's own pair, in turn, and no contact effects.
func _fallback(biome: String) -> void:
	await _stand(Vector2(main.arena.player_spawn.x, main.arena.player_spawn.z), Vector2(main.arena.player_spawn.x, main.arena.player_spawn.z - 4.0))
	var clips: Array = []
	player.velocity = Vector3(0, 0, -6.0)
	for i in 4:
		contact._stride = Contact.STRIDE
		contact.track(player, DT)
		clips.append(contact._steps[posmod(contact._step_i - 1, Contact.STEP_VOICES)].stream)
	var pair := [Sfx.get_stream("step_%s_0" % biome), Sfx.get_stream("step_%s_1" % biome)]
	var swapped := [pair[1], pair[0], pair[1], pair[0]]
	_check("%s keeps its step pair" % biome, clips == swapped or clips == [pair[0], pair[1], pair[0], pair[1]], str(steps.size()))
	var hit := {"collider": main.arena.nav_region.get_child(0), "position": Vector3.ZERO, "normal": Vector3.UP}
	_check("%s keeps its impact burst" % biome, contact.strike(Vector3.UP, hit).is_empty())
