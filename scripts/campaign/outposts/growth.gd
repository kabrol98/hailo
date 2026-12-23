extends "res://scripts/environment/brood.gd"
## The Thorn's hold on a lost outpost, in the Hulk's armour: runners that cross
## what was shut, a coil round each post and claws arched over the roof.
## Each part's origin is its root, so scaling a node grows it out of the ground.


func _close(kind: String) -> ArrayMesh:
	var mesh := _finish(kind)
	st = SurfaceTool.new()
	return mesh


## A jointed runner along a smooth curve through `path`, `r0` thick at the
## root. It is armoured on the side facing `up_hint` and has `barbs` hooks.
func runner(path: Array, r0: float, r1: float, up_hint: Vector3, barbs := 5) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_runner(path, r0, r1, func(_t: float) -> Vector3: return up_hint, barbs)
	return _close("Runner")


## Runners that climb a square post of half-width `half` and close over its
## top at `top`.
func coil(half: float, top: float, turns: float, hook: float) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var path := []
		var n := 13
		var spin := 1.0 if k == 0 else -1.0
		for i in n:
			var t := i / float(n - 1)
			var a := k * 2.4 + spin * t * turns * TAU
			# out past the corners at the foot, tight against the faces above
			var r := half * (1.32 + 0.28 * pow(1.0 - t, 3.0))
			path.append(Vector3(cos(a) * r, top * (t * 1.02 - 0.06), sin(a) * r))
		var last: Vector3 = path[-1]
		var out := Vector3(last.x, 0, last.z).normalized()
		path.append(last + out * hook * 0.22 + Vector3.UP * hook * 0.5)
		path.append(last - out * hook * 0.12 + Vector3.UP * hook)
		_runner(path, 0.145 - 0.03 * k, 0.05, func(t: float) -> Vector3:
			var p := _along(path, t)
			return Vector3(p.x, 0.12, p.z), 4 - k)
	return _close("Coil")


## A claw that breaks out at the origin, rises `high` and arches `reach`
## metres over +X. Same section as the Hulk's nest spines. `lit`: with a seam
## of glowing tissue down both flanks.
func claw(high: float, reach: float, r0: float, lit := false) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := [Vector3(0.0, -0.7, 0), Vector3(-0.32, high * 0.14, 0), Vector3(-0.4, high * 0.42, 0.05),
		Vector3(0.0, high * 0.74, 0.1), Vector3(reach * 0.36, high * 0.95, 0.06), Vector3(reach * 0.74, high, 0.0),
		Vector3(reach, high * 0.86, -0.05)]
	var back := func(t: float) -> Vector3: return Vector3(-1.0 + t, 0.25 + t, 0)
	_runner(path, r0, r0 * 0.2, back, 6, 1.5)
	if lit:
		for s: float in [-1, 1]:
			_seam(path, r0, r0 * 0.2, back, s)
	return _close("Claw")


# Live tissue where a runner's plates part, half sunk in its flank. It swells
# and pinches unevenly and closes at both ends. At night it draws the arch.
func _seam(path: Array, r0: float, r1: float, hint: Callable, s: float) -> void:
	var rows := []
	for j in 41:
		var f := j / 40.0
		var t := lerpf(0.13, 0.93, f)
		var axis := (_along(path, t + 0.012) - _along(path, t - 0.012)).normalized()
		var out := (hint.call(t) as Vector3).slide(axis).normalized() * s
		var side := out.cross(axis)
		var w := lerpf(r0, r1, pow(t, 0.85))
		var swell := 0.62 + 0.24 * sin(f * 17.0 + s) + 0.14 * sin(f * 41.0 + 2.0 * s)
		var r := (0.06 + 0.16 * w) * swell * (1.0 - pow(absf(f * 2.0 - 1.0), 5.0)) + 0.001
		var c := _along(path, t) + side * w * 1.14
		var row := []
		for i in 9:
			var a := TAU * i / 8.0
			row.append([c + (out * cos(a) * 1.3 + side * sin(a)) * r, Vector2(i / 8.0, f * 5.0), Color(0.9, 0.25, (0.31 + 0.19 * maxf(sin(a), 0.0)) * (0.55 + 0.6 * swell), 0)])
		rows.append(row)
	_sweep(rows)


## Catmull-Rom through the points.
static func _along(path: Array, t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0) * (path.size() - 1)
	var i := mini(int(f), path.size() - 2)
	var a: Vector3 = path[maxi(i - 1, 0)]
	var b: Vector3 = path[i]
	var c: Vector3 = path[i + 1]
	var d: Vector3 = path[mini(i + 2, path.size() - 1)]
	return b.cubic_interpolate(c, a, d, f - i)


# Rings of plate, a keel along the outside, a lit groove either side of it.
func _runner(path: Array, r0: float, r1: float, hint: Callable, barbs: int, hook := 1.0) -> void:
	var steps := maxi(18, path.size() * 7)
	var sides := 16
	var bands := path.size() * 1.6
	var rows := []
	for j in steps + 1:
		var t := j / float(steps)
		var p := _along(path, t)
		var axis := (_along(path, t + 0.012) - _along(path, t - 0.012)).normalized()
		var out := (hint.call(t) as Vector3).slide(axis).normalized()
		var side := out.cross(axis)
		var tip := smoothstep(0.86, 1.0, t)
		var w := lerpf(r0, r1, pow(t, 0.85)) * (1.0 - 0.985 * tip * tip)
		var phase := t * bands
		var ring := pow(0.5 + 0.5 * cos(TAU * phase), 5.0)
		var row := []
		for i in sides + 1:
			var u := i / float(sides)
			var a := u * TAU
			var face := cos(a)
			var x := sin(a)
			var keel := pow(maxf(0.0, face), 5.0)
			var groove := 1.0 - smoothstep(0.0, 0.27, absf(face - 0.42))
			var flange := pow(absf(x), 6.0)
			var r := w * (1.0 + 0.3 * ring + 0.42 * keel - 0.15 * groove + 0.12 * flange)
			var pos := p + (out * face + side * x) * r + axis * w * (0.35 * keel - 0.2 * flange)
			var light := groove * (0.3 + 0.5 * ring) * (1.0 - 0.8 * tip)
			var ao := (0.6 + 0.3 * keel + 0.14 * flange) * (1.0 - 0.4 * groove)
			row.append([pos, Vector2(u * 2.0, t * path.size() * 0.55), Color(ao, 0, light, 0.3 * ring + 0.45 * keel + 0.6 * tip)])
		rows.append(row)
	_sweep(rows)
	for k in barbs:
		var t := 0.2 + 0.62 * (k + 0.5) / barbs
		var axis := (_along(path, t + 0.012) - _along(path, t - 0.012)).normalized()
		var out := (hint.call(t) as Vector3).slide(axis).normalized()
		_barb(_along(path, t), axis, out, lerpf(r0, r1, t) * hook)


# Brood's own barb assumes a spine lying in one plane.
func _barb(p: Vector3, axis: Vector3, out: Vector3, w: float) -> void:
	var side := out.cross(axis)
	var rows := []
	for j in 7:
		var f := j / 6.0
		var c := p + w * (out * (0.6 + 1.5 * f) + axis * (0.4 * f + 1.1 * f * f))
		var row := []
		for i in 9:
			var u := i / 8.0
			var x := cos(TAU * u)
			var pos := c + w * (out * x * 0.42 + side * sin(TAU * u) * 0.4 - axis * x * 0.42) * (1.0 - 0.995 * f)
			row.append([pos, Vector2(u, f * 0.63), Color(0.55 + 0.4 * f, 0, 0.2 * maxf(-x, 0.0), 0.9 * f)])
		rows.append(row)
	_sweep(rows)
