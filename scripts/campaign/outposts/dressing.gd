extends Node3D
## What a captured outpost looks like from across the clearing. It owns no
## state: campaign.gd derives one word from the captured / fallen / fails it
## already saves and calls show_state(); asking for the same word again does
## nothing.
##
##   ""         not captured yet: nothing here
##   "held"     the aerial stands and its dish sweeps, both work lights are
##              out over the terminal and the cache, the service hatch is up
##   "damaged"  a raid got through but the garrison held: the aerial's top is
##              folded over, the hatch is burnt and sagging, one work light
##              hangs dead. The terminal and the cache still work
##   "lost"     the aerial lies on the roof, everything is shut and dark, and
##              the Thorn have grown over it. The hatch stays burnt on load.
##
## Changes near the player play out once; at a distance and on load they snap.
## Meshes and shapes are built at zone load. Bodies join on first capture
## and stay for subsequent raids. The bay and aerial
## carry collision. There are no draws from the global random stream.
##
## To dress another outpost, add its id to SITES. `hull` is the frame of a wall
## or wreck (position, euler), `aerial` a spot on its roof, `bay` the middle of
## the service bay on its +Z face, `claws` where Thorn break out of the roof
## [spot, turn (degrees; 0 arches toward +X), height, reach, thickness]. Two
## that arch at each other along a diagonal show as a pair from every side, and
## the thick ones (over 0.45) are lit down their flanks to show it at night.

const Kit = preload("res://scripts/campaign/outposts/kit.gd")
const Growth = preload("res://scripts/campaign/outposts/growth.gd")
const Brood = preload("res://scripts/environment/brood.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Fall = preload("res://assets/audio/thorn/shell_fall.wav")

const SITES := {
	"jungle.hive.crash": {
		# the bay hangs on the hull's north flank, by the cargo door: seen from
		# there the roof runs left and right, and her keel lies 3 m behind
		"hull": [Vector3(99.4, 1.613, 127.245), Vector3(-0.05, PI, 0)],
		"aerial": Vector3(-0.4, 2.16, 4.4), "bay": Vector3(0, -0.15, 6.7),
		"claws": [[Vector3(2.1, 1.9, 5.3), 104, 8.4, 4.6, 0.62], [Vector3(1.6, 1.9, 1.7), -76, 6.4, 4.2, 0.48],
			[Vector3(-1.0, 1.9, 2.4), 0, 5.2, 3.2, 0.4], [Vector3(4.6, 1.9, 3.6), 180, 4.4, 3.3, 0.36]],
	},
}

## Farther than this from the player a change snaps and the dish stands still.
const LIVE := 130.0
## Where campaign.gd puts the terminal, from the outpost's centre.
const TERMINAL := Vector3(-3, 0, 0)
## The screens that shut when the site is lost: [post, its width, top of the
## shutter, length] for the terminal and the beacon.
const SHUTTERED := [[TERMINAL, 0.72, 1.38, 0.72], [Vector3.ZERO, 0.62, 2.3, 1.12]]

## RISE brings the light gantry out of the ground. MEND is 0 with a burnt hatch
## and leaves missing from the dish, 1 once they're replaced.
enum {LIFT, REACH, BEND, BLOOM, HATCH, ARM_L, ARM_R, SCREEN, LAMP_L, LAMP_R, BAY, GROWTH, RISE, MEND, COUNT}
const LOOK := {
	"": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	"held": [1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1],
	"damaged": [0.96, 1, 1, 0.45, 1.06, 0.05, 1, 1, 0, 1, 0.55, 0, 1, 0],
	"lost": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0],
}
## When each part moves on the way to a state: [delay, length] in seconds.
const CUES := {
	"held": [[0.5, 1.7], [1.9, 1.5], [0.3, 1.0], [3.1, 1.1], [0.6, 1.1], [0.3, 1.0], [0.3, 1.0], [0.4, 0.8],
		[1.4, 0.12], [1.7, 0.12], [1.2, 0.15], [0.0, 0.9], [0.0, 0.8], [0.5, 0.45]],
	"damaged": [[0.0, 0.5], [0.0, 0.3], [0.05, 0.75], [0.1, 0.4], [0.0, 0.45], [0.1, 0.55], [0.0, 0.4], [0.0, 0.4],
		[0.0, 0.5], [0.0, 0.2], [0.0, 0.3], [0.0, 0.5], [0.0, 0.8], [0.0, 0.01]],
	"lost": [[1.0, 1.1], [0.3, 1.0], [0.0, 0.9], [0.0, 0.7], [0.2, 0.5], [0.1, 0.8], [0.35, 0.8], [0.15, 0.4],
		[0.0, 0.1], [0.15, 0.1], [0.05, 0.1], [0.8, 2.6], [0.0, 0.8], [0.0, 0.1]],
}
## One sound per change, at the wreck: catches going home as the gear goes up,
## a weight coming down when the mast does. [seconds in, pitch, dB]. It has a
## player of its own because Sfx.play_at() makes a random draw.
const SOUND := {"held": [0.35, 0.55, 4.0], "damaged": [0.55, 0.85, 2.0], "lost": [1.75, 0.7, 4.0]}
## Which way a broken aerial falls: across the views from the west, the north
## and the terminal alike.
const FALL := Vector3(0.7, 0, 0.7)

var state := ""
var player: Node3D
var _now: Array = LOOK[""].duplicate()
var _from: Array = LOOK[""].duplicate()
var _to: Array = LOOK[""].duplicate()
var _t := 0.0
var _length := 0.0
var _moving := false
var _idle := 0.0

var _gear := Node3D.new()
var _thorns := Node3D.new()
var _mast := Node3D.new()
var _upper := Node3D.new()
var _dish := Node3D.new()
var _leaves := MultiMesh.new()
var _tubes: Array[MeshInstance3D] = []
var _hatch := Node3D.new()
var _hatch_good: Node3D
var _hatch_burnt: MeshInstance3D
var _strips: MeshInstance3D
var _bay_light: OmniLight3D
var _stand := Node3D.new()
var _arms: Array[Node3D] = []
var _lenses: Array[MeshInstance3D] = []
var _spots: Array[SpotLight3D] = []
var _shutters := MultiMesh.new()
var _roots: Array[Node3D] = []
var _glow: OmniLight3D
var _sound := AudioStreamPlayer3D.new()
var _bend_axis := Vector3.RIGHT
var _pending: Dictionary = {}
var _petal_shape: ConcavePolygonShape3D
var _solids: Array[StaticBody3D] = []
var _petals: Array[StaticBody3D] = []
## The caps and lights of the terminal and beacon posts (campaign.gd builds
## the posts when the outpost is captured).
var _posts: Array = []


func setup(op: Dictionary, arena: Node) -> void:
	var site: Dictionary = SITES[op.id]
	name = "Dressing_" + str(op.id).replace(".", "_")
	var kit := Kit.new()
	var hull := Transform3D(Basis.from_euler(site.hull[1]), site.hull[0])
	var level := Basis(Vector3.UP, (site.hull[1] as Vector3).y)
	add_child(_gear)
	add_child(_thorns)
	_aerial(kit, hull, level, site.aerial)
	var bay := hull * Transform3D(Basis.IDENTITY, site.bay)
	_service_bay(kit, bay)
	var term: Vector3 = op.at + TERMINAL
	term.y = arena.floor_at(term)
	_gantry(kit, op.at)
	_screens(kit, op.at)
	_thorn(hull, site, op.at, term)
	_sound.position = hull * (site.aerial as Vector3)
	_sound.bus = "Effects"
	_sound.unit_size = 10.0
	_sound.max_db = -2.0
	_sound.attenuation_filter_cutoff_hz = 6500.0
	_sound.max_distance = LIVE
	_sound.add_to_group("game_audio")
	add_child(_sound)
	_apply()


## The terminal or beacon post, once campaign.gd has put it up: its lamp goes
## out behind the shutters and comes back with them.
func adopt(post: Node3D) -> void:
	for n in post.get_children():
		if n is OmniLight3D or (n is MeshInstance3D and (n as MeshInstance3D).mesh is CylinderMesh):
			_posts.append(n)
	_apply()


func show_state(s: String, snap := false) -> void:
	if s == state and not (snap and _moving):
		return
	# Bake the triangles at load, but keep bodies out of the physics
	# space until capture. Even masked bodies can change query ordering.
	if s != "" and not _pending.is_empty():
		for part: MeshInstance3D in _pending:
			_solids.append(_body(part, _pending[part]))
		_pending.clear()
		for i in Kit.PETALS:
			_petals.append(_body(_dish, _petal_shape))
	state = s
	var near := player != null and is_instance_valid(player) and player.is_inside_tree() \
		and player.global_position.distance_to(_mast.global_position) < LIVE
	_from = _now.duplicate()
	_to = LOOK[s].duplicate()
	_t = 0.0
	# (the difficulty button pressed once round comes back to the same pose)
	_moving = not snap and near and CUES.has(s) and _now != _to
	_length = 0.0
	if _moving:
		for c: Array in CUES[s]:
			_length = maxf(_length, float(c[0]) + float(c[1]))
	else:
		_now = _to.duplicate()
	_apply()


## Settled in its state (nothing still moving).
func settled() -> bool:
	return not _moving


func _process(delta: float) -> void:
	if state == "":
		return
	var near := player != null and is_instance_valid(player) and player.global_position.distance_to(_mast.global_position) < LIVE
	if _moving:
		_t += delta
		var hit: Array = SOUND[state]
		if _t >= hit[0] and _t - delta < hit[0] and DisplayServer.get_name() != "headless":
			_sound.stream = Sfx.get_stream("reload") if state == "held" else Fall
			_sound.pitch_scale = hit[1]
			_sound.volume_db = hit[2]
			_sound.play()
		for i in COUNT:
			var cue: Array = CUES[state][i]
			var f := clampf((_t - float(cue[0])) / float(cue[1]), 0.0, 1.0)
			_now[i] = lerpf(_from[i], _to[i], _curve(i, f))
		if state == "held" and _from[MEND] < 1.0:
			# a burnt hatch drops shut, the new one rolls down over it, then opens
			_now[HATCH] = _from[HATCH] * (1.0 - smoothstep(0.0, 0.45, _t)) + smoothstep(1.0, 2.1, _t)
		if _t >= _length:
			_moving = false
			_now = _to.duplicate()
		_apply()
	if near and state != "lost":
		_idle += delta
		_sway()


## Machines ease in and out. What breaks or drops falls, hits and rocks once.
func _curve(part: int, f: float) -> float:
	if state == "held" or part >= LAMP_L:
		return smoothstep(0.0, 1.0, f)
	var drop := minf(f / 0.7, 1.0)
	return drop * drop - 0.07 * sin(clampf((f - 0.7) / 0.3, 0.0, 1.0) * PI)


# ---------------------------------------------------------------- posing

func _apply() -> void:
	var up := state != ""
	_gear.visible = up
	_thorns.visible = up and _now[GROWTH] > 0.001
	_mast.rotation.x = -PI * 0.5 * (1.0 - _now[LIFT])
	_upper.position.y = lerpf(0.4, Kit.LOWER - 0.1, _now[REACH])
	_bay_light.visible = _now[BAY] > 0.01
	_bay_light.light_energy = 2.4 * _now[BAY]
	_strips.visible = _now[BAY] > 0.3
	_tubes[0].visible = _now[LAMP_R] > 0.3
	_hatch_good.visible = _now[MEND] > 0.0
	_hatch_good.scale.y = maxf(_now[MEND], 0.01)
	_hatch_burnt.visible = _now[MEND] < 1.0
	_hatch_good.position.z = 0.03 if _hatch_burnt.visible else 0.0   # over the burnt one, not through it
	_hatch.rotation = Vector3(deg_to_rad(-119.0) * _now[HATCH], 0, 0.08 * (1.0 - _now[MEND]))
	_stand.position.y = -(Kit.GANTRY + 0.2) * (1.0 - _now[RISE])
	for i in 2:
		_arms[i].rotation.z = deg_to_rad(-86.0) * (1.0 - _now[ARM_L + i])
		_lamp(i, _now[LAMP_L + i])
	for i in _shutters.instance_count:
		var post: Array = SHUTTERED[i / 4]
		var turn := Basis(Vector3.UP, i % 4 * PI / 2)
		var drop := Vector3(post[1], post[3] * lerpf(1.0, 0.1, _now[SCREEN]), 1.0)
		_shutters.set_instance_transform(i, Transform3D(turn * Basis.from_scale(drop), post[0] + turn.z * float(post[1]) * 0.5 + Vector3.UP * float(post[2])))
	for n: Node3D in _posts:
		if is_instance_valid(n):
			n.visible = _now[SCREEN] > 0.5
	for i in _roots.size():
		# one after another, from the bay outward
		var f := smoothstep(0.0, 1.0, clampf(_now[GROWTH] * 1.8 - 0.8 * i / _roots.size(), 0.0, 1.0))
		_roots[i].scale = Vector3(f * f, f, f * f).max(Vector3.ONE * 0.001)
	_glow.light_energy = 2.6 * _now[GROWTH]
	_glow.visible = _now[GROWTH] > 0.01
	for body in _solids:
		# Hidden scenery must not block the player before capture or after
		# repair. Keep the burnt panel solid until its replacement is full.
		var part := body.get_parent() as MeshInstance3D
		var active: bool = up and (part.visible or part in _tubes) and (part != _hatch_good or _now[MEND] >= 1.0)
		if part in _roots:
			active = up and part.scale.y >= 0.999
		body.collision_layer = 1 if active else 0
	_sway()


## The parts that never quite hold still.
func _sway() -> void:
	var bend: float = _now[BEND]
	var bloom: float = _now[BLOOM]
	var swing := (0.05 * sin(_idle * 1.7) + 0.02 * sin(_idle * 4.1)) * bend
	_upper.basis = Basis(_bend_axis, (deg_to_rad(57.0) + swing) * bend)
	# a survey sweep: across, hold, back
	var sweep := clampf(1.7 * sin(_idle * 0.42), -1.0, 1.0) * 1.15 * bloom * (1.0 - bend)
	_dish.basis = Basis(Vector3.UP, sweep) * Basis(Vector3.RIGHT, -lerpf(PI * 0.5, 0.6, bloom * (1.0 - bend)))
	for i in Kit.PETALS:
		var turn := Basis(Vector3.BACK, TAU * i / Kit.PETALS)
		var leaf := turn * Basis(Vector3.RIGHT, deg_to_rad(82.0) * (1.0 - bloom)) * Basis.from_scale(Vector3(lerpf(0.34, 1.0, bloom), 1, 1))
		if i in [1, 2, 5]:
			leaf *= Basis.from_scale(Vector3.ONE * maxf(_now[MEND], 0.001))
		var pose := Transform3D(leaf, turn.y * Kit.HUB)
		_leaves.set_instance_transform(i, pose)
		if _petals.is_empty():
			continue
		var active: bool = state != "" and (i not in [1, 2, 5] or _now[MEND] >= 1.0)
		_petals[i].collision_layer = 1 if active else 0
		if active:
			_petals[i].transform = pose
	_tubes[1].visible = _now[LAMP_R] > 0.3 and _now[REACH] > 0.9
	if state == "damaged":
		# the broken half of the mast drops out for a moment now and then
		var skip := fmod(_idle, 2.9)
		if skip < 0.12 or (skip > 0.2 and skip < 0.27) or (skip > 0.38 and skip < 0.7):
			_tubes[1].visible = false
		# the dead lamp spits twice every few seconds
		var beat := fmod(_idle, 4.3)
		_lamp(0, maxf(_now[LAMP_L], 0.45 if (beat < 0.07 or (beat > 0.19 and beat < 0.24)) else 0.0))


func _lamp(i: int, level: float) -> void:
	_lenses[i].visible = level > 0.05
	_spots[i].visible = level > 0.02
	_spots[i].light_energy = 13.0 * level


# ---------------------------------------------------------------- building

func _mesh(parent: Node3D, mesh: Mesh, reach: float, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = reach
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Static bodies inherit the hinge and mast transforms. Use the actual
## triangles so the folds, missing corner and gaps between tins stay open.
func _body(parent: Node3D, shape: Shape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.set_meta(&"surface", &"metal")
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body


func _solid(part: MeshInstance3D) -> MeshInstance3D:
	var shape := part.mesh.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = true
	_pending[part] = shape
	return part


func _aerial(kit: Kit, hull: Transform3D, level: Basis, at: Vector3) -> void:
	_solid(_mesh(_gear, kit.aerial_foot(), 120.0, false)).transform = hull.translated_local(at)
	# The roof leans with the wreck. The mast stands plumb, and still lies
	# along the roof when it's down.
	_mast.transform = Transform3D(level, hull * (at + Vector3.UP * 0.44))
	_gear.add_child(_mast)
	_solid(_mesh(_mast, kit.aerial_lower(), 260.0))
	_mast.add_child(_upper)
	_solid(_mesh(_upper, kit.aerial_upper(), 260.0))
	for tube: Array in [[_mast, kit.mast_tubes([Vector2(3.0, 4.5)], 0.27)], [_upper, kit.mast_tubes([Vector2(0.4, 1.7), Vector2(3.35, 4.7)], 0.19)]]:
		(tube[1] as Mesh).surface_set_material(0, _lit())
		_tubes.append(_solid(_mesh(tube[0], tube[1], 260.0, false)))
	_bend_axis = (level.inverse() * Vector3.UP.cross(FALL)).normalized()
	_dish.position.y = Kit.UPPER + 0.5
	_upper.add_child(_dish)
	_solid(_mesh(_dish, kit.dish_hub(), 200.0, false))
	_leaves.transform_format = MultiMesh.TRANSFORM_3D
	_leaves.mesh = kit.dish_petal()
	_leaves.instance_count = Kit.PETALS
	_petal_shape = _leaves.mesh.create_trimesh_shape() as ConcavePolygonShape3D
	_petal_shape.backface_collision = true
	_dish.add_child(_batch(_leaves, 260.0, 2.6))


## A few instances that move: give them a box that holds every pose.
func _batch(mm: MultiMesh, reach: float, r: float, shadow := true) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = reach
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -r, Vector3.ONE * 2.0 * r)
	return node


func _service_bay(kit: Kit, pose: Transform3D) -> void:
	_solid(_mesh(_gear, kit.bay(), 110.0, false)).transform = pose
	_strips = _solid(_mesh(_gear, kit.bay_strips(), 110.0, false))
	_strips.transform = pose
	_strips.mesh.surface_set_material(0, _lit())
	_hatch.transform = pose * Transform3D(Basis.IDENTITY, Vector3(0, Kit.BAY.y * 0.5 + 0.13, 0.27))
	var pivot := Node3D.new()
	pivot.transform = _hatch.transform
	_hatch.transform = Transform3D.IDENTITY
	_gear.add_child(pivot)
	pivot.add_child(_hatch)
	_hatch_good = _solid(_mesh(_hatch, kit.hatch(false), 160.0, false))
	var strips := _mesh(_hatch_good, kit.hatch_strips(), 110.0, false)
	strips.mesh.surface_set_material(0, _lit())
	_hatch_burnt = _solid(_mesh(_hatch, kit.hatch(true), 160.0, false))
	_bay_light = OmniLight3D.new()
	_bay_light.light_color = Color(1.0, 0.8, 0.54)
	_bay_light.omni_range = 7.5
	_bay_light.omni_attenuation = 1.3
	_bay_light.position = pose * Vector3(0, 0.62, 1.25)
	_fade(_bay_light)
	_gear.add_child(_bay_light)


func _gantry(kit: Kit, at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	_gear.add_child(root)
	root.add_child(_stand)
	_mesh(_stand, kit.gantry_post(), 140.0)
	var arm := kit.gantry_arm()
	var lens := kit.gantry_lens()
	lens.surface_set_material(0, _lit())
	for side: float in [-1, 1]:
		var hinge := Node3D.new()
		hinge.transform = Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3(side * 0.2, Kit.GANTRY, Kit.GANTRY_Z))
		_stand.add_child(hinge)
		var pivot := Node3D.new()
		hinge.add_child(pivot)
		_mesh(pivot, arm, 140.0)
		_arms.append(pivot)
		_lenses.append(_mesh(pivot, lens, 160.0, false))
		var spot := SpotLight3D.new()
		var pose := Kit._lamp_pose()
		spot.transform = Transform3D(Basis.looking_at(pose.basis.z, pose.basis.y), pose * Vector3(0, 0, 0.08))
		spot.spot_range = 11.0
		spot.spot_angle = 44.0
		spot.spot_angle_attenuation = 0.8
		spot.spot_attenuation = 1.2
		spot.light_color = Color(1.0, 0.86, 0.64)
		_fade(spot)
		pivot.add_child(spot)
		_spots.append(spot)


func _screens(kit: Kit, at: Vector3) -> void:
	_shutters.transform_format = MultiMesh.TRANSFORM_3D
	_shutters.mesh = kit.shutter()
	_shutters.instance_count = SHUTTERED.size() * 4
	var node := _batch(_shutters, 90.0, 4.0, false)
	node.position = at
	_gear.add_child(node)


func _thorn(hull: Transform3D, site: Dictionary, at: Vector3, term: Vector3) -> void:
	var grow := Growth.new()
	var skin := Brood.skin()
	# The claws have to show from across the clearing at night.
	var bright := Brood.skin()
	bright.set_shader_parameter("seam_color", Vector3(2.6, 0.12, 1.65))
	var bay: Vector3 = site.bay
	# Three runners cross the shut hatch and turn in over the roof's edge.
	var face := bay + Vector3(0, 0, 0.32)
	var roof := 2.3 - bay.y
	for path: Array in [
			[Vector3(-2.5, -1.9, -0.15), Vector3(-1.75, -0.95, -0.02), Vector3(-0.7, -0.1, 0.0), Vector3(0.6, 0.45, 0.03), Vector3(1.55, 1.2, 0.0),
				Vector3(1.95, roof, -0.7), Vector3(1.6, roof + 0.75, -1.8), Vector3(0.9, roof + 1.5, -2.2)],
			[Vector3(2.45, -1.9, -0.1), Vector3(1.75, -0.85, 0.02), Vector3(0.65, -0.35, 0.03), Vector3(-0.6, 0.35, 0.04), Vector3(-1.6, 1.0, 0.02),
				Vector3(-2.15, roof, -0.6), Vector3(-2.05, roof + 0.9, -1.4), Vector3(-1.2, roof + 1.7, -1.7)],
			[Vector3(0.5, -1.9, -0.05), Vector3(0.1, -1.0, 0.0), Vector3(-0.35, 0.1, 0.03), Vector3(0.05, 0.95, 0.04), Vector3(0.3, 1.5, -0.1),
				Vector3(0.2, roof + 0.1, -0.9), Vector3(0.05, roof + 0.55, -1.7)]]:
		var root: Vector3 = path[0]
		var local := path.map(func(p: Vector3) -> Vector3: return p - root)
		_root(grow.runner(local, 0.18 if path.size() > 7 else 0.14, 0.07, Vector3(0, 1.0, 0.55)), skin, hull * Transform3D(Basis.IDENTITY, face + root), false)
		# Runners cover the closed door. Only their fully grown mesh is solid.
		_solid(_roots.back())
	for c: Array in site.claws:
		var turn := Basis(Vector3.UP, deg_to_rad(c[1]))
		_root(grow.claw(c[2], c[3], c[4], c[4] > 0.45), bright, hull * Transform3D(turn, c[0]))
	_root(grow.coil(0.35, 1.5, 1.15, 1.0), skin, Transform3D(Basis.IDENTITY, term), false)
	_root(grow.coil(0.42, 2.5, 1.3, 1.5), skin, Transform3D(Basis(Vector3.UP, 1.1), at), false)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.36, 0.72)
	_glow.omni_range = 11.0
	_glow.omni_attenuation = 1.1
	_glow.position = hull * (bay + Vector3(0, 2.4, 1.2))
	_fade(_glow)
	_thorns.add_child(_glow)


func _root(mesh: ArrayMesh, skin: Material, pose: Transform3D, shadow := true) -> void:
	mesh.surface_set_material(0, skin)
	var holder := Node3D.new()
	holder.transform = pose
	_thorns.add_child(holder)
	_roots.append(_mesh(holder, mesh, 200.0, shadow))


static func _lit() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(3.4, 2.5, 1.45)
	return mat


static func _fade(l: Light3D) -> void:
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 25.0
