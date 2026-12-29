extends "res://scripts/arena.gd"
## Level: Thorn Hulk. A Thorn mothership crashed and split open along its
## spine. Its ribs still arch overhead, and the chitin deck is veined with
## glowing conduits. A human forward base is dug into the breach: a HESCO ring,
## a prefab command post with a roof deck, steel floodlight towers. Around it
## are the reactor heart (the alien cache grows there), a collapsed bulkhead
## forming a raised deck, a hatchery of egg pods in glowing pools, and the
## dropship that flew the base in. The Thorn pour out of eight ruptured
## corridors in the hull walls.

const BreachKit = preload("res://scripts/environment/breach_kit.gd")
const Salvage = preload("res://scripts/environment/salvage.gd")
const Splinter = preload("res://scripts/environment/splinter.gd")
const Brood = preload("res://scripts/environment/brood.gd")
const Reactor = preload("res://scripts/environment/reactor.gd")

## Deck layers: chitin plates, trodden rubble, glowing slime, hull plating on
## the walls.
const SHIP_GROUND := {
	"hd_layers": {"grass": "slate_floor_02", "dirt": "rocks_ground_08", "mud": "muddy_tracks", "rock": "metal_plate_02"},
	"hd_params": {"grass_tint": Color(0.55, 0.47, 0.6), "grass_saturation": 0.35, "wet_amount": 1.0,
		"grass_tile": 0.151, "dirt_tile": 0.367, "mud_tile": 0.22, "rock_tile": 0.05, "macro_dirt": 0.15},
	"proc_colors": {"grass": [Color(0.07, 0.05, 0.075), Color(0.2, 0.15, 0.2)],
		"dirt": [Color(0.15, 0.12, 0.1), Color(0.29, 0.24, 0.2)],
		"mud": [Color(0.05, 0.025, 0.05), Color(0.13, 0.06, 0.12)]},
	"proc_params": {"wet_amount": 1.0,"macro_dirt": 0.15},
}

## The Thorn's vein glow (enemy.gd's default, the alien cache, the spawn spikes).
const THORN := Color(1.0, 0.2, 0.8)

const BASE := Vector3(0, 0, -4)
const HQ_Z := -6.0
const RAMP_X := 4.5
const CORE := Vector3(34, 0, -32)
const DECK := Vector3(-38, 0, -34)
const HATCH := Vector3(-32, 0, 30)
const DROP := Vector3(32, 0, 28)
## The hull walls rise WALL_TOP metres over WALL_RUN metres past the arena edge.
const WALL_TOP := 20.0
const WALL_RUN := 12.0
## Ribs arch over the deck at these x positions; the broken ones are stubs.
const RIBS := {-48.0: "full", -24.0: "broken", 0.0: "full", 24.0: "broken", 48.0: "full"}
const RIB_A := HALF + 0.5 + WALL_RUN
const RIB_B := 22.0
## Ribs lying on the deck: [centre, radius, start angle].
const FALLEN_RIBS := [[Vector3(-4, 0, 37), 10.0, 0.6], [Vector3(43, 0, 6), 9.0, 2.3], [Vector3(0, 0, -44), 9.0, -0.4]]

## Glowing veins in the deck (terrain) and pools of bioluminescent fluid.
const TERRAIN_GLOW_UNIFORMS := """
uniform vec3 vein_color : source_color = vec3(1.0, 0.2, 0.8);
uniform float vein_energy = 0.6;
uniform vec3 pool_color : source_color = vec3(0.8, 0.18, 0.85);
uniform float pool_energy = 0.9;
// the zone's: a paler deck, and pools that are hot only near the core
uniform vec3 deck_gain = vec3(1.0);
uniform float deck_drain = 0.0;
uniform vec3 spark_tint = vec3(1.0);
uniform float hot_core = 0.0;
uniform vec3 hot_pool : source_color = vec3(0.75, 0.2, 0.1);
uniform vec2 core_xz = vec2(34.0, -32.0);
uniform vec2 base_xz = vec2(0.0, -4.0);
uniform float base_clear = 22.0;
uniform vec4 impact;
"""
const TERRAIN_GLOW := """
	{
		vec2 xz = wpos.xz;
		float va = texture(mask_tex, xz * 0.045 + vec2(0.31, 0.17)).r;
		float vaw = fwidth(va);
		float ridge = 1.0 - smoothstep(vaw * 0.5, vaw * 1.5 + 0.007, abs(va - 0.5));
		float vb = texture(mask_tex, xz * 0.12 + vec2(0.73, 0.41)).r;
		float vbw = fwidth(vb);
		ridge = max(ridge, (1.0 - smoothstep(vbw * 0.5, vbw * 1.5 + 0.005, abs(vb - 0.5))) * 0.4);
		vec4 shell = texture(armor,plate_uv(plate_axis(xz)));
		float seams = smoothstep(0.261,0.731,shell.a);
		ridge = max(ridge * (0.21 + shell.a*0.56),seams * smoothstep(0.262,0.681,vb));
		float dcore = distance(xz, core_xz);
		float patchy = smoothstep(0.53, 0.66, texture(mask_tex, xz * 0.016 + vec2(0.6)).r);
		patchy = max(patchy, (1.0 - smoothstep(8.0, 18.0, dcore)) * 0.7);
		patchy *= smoothstep(base_clear, base_clear + 10.0, distance(xz, base_xz));
		float flow = 0.5 + 0.5 * sin(TIME * 1.6 - dcore * 0.3);
		float vfade = 1.0 - smoothstep(35.0, 75.0, length(VERTEX));
		float v = ridge * patchy * (0.3 + 0.7 * flow) * (1.0 - GLOW_TRAIL * 0.9) * GLOW_CRACK * vfade;
		float shimmer = 0.7 + 0.3 * sin(TIME * 0.9 + xz.x * 0.4 + xz.y * 0.3);
		EMISSION = mix(vein_color,hot_pool,hot_core * (1.0 - smoothstep(30.0, 60.0, dcore))) * v * vein_energy;
		float hot = hot_core * (1.0 - smoothstep(30.0, 60.0, dcore));
		EMISSION += pool_light(xz,GLOW_POOL,shimmer,mix(pool_color,hot_pool,hot)*pool_energy,ROUGHNESS,NORMAL,mat3(VIEW_MATRIX)) * mix(spark_tint,vec3(1.0),hot);
		// Very dim blue light in the cuticle separates the walkable
		// plates from the wet seams at night. Keep pools magenta.
		EMISSION += vec3(0.007,0.009,0.017) * shell.b * (1.0 - GLOW_POOL) * (1.0 - GLOW_TRAIL * 0.8);
		ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.55, 0.15))), deck_drain) * deck_gain * (1.0 - GLOW_POOL * 0.6);
		// The tow marks trail from the two hot nacelles. Let the
		// ridges catch more soot and the recessed seams stay wet.
		vec2 rel = xz - impact.xy;
		vec2 drag = vec2(dot(rel,vec2(impact.w,-impact.z)),dot(rel,impact.zw));
		vec2 radius = (drag + vec2(0.0,1.2)) / vec2(6.4,11.7);
		float dust = smoothstep(0.37,0.67,0.3*va + 0.31*vb + 0.39*shell.b);
		float ash = 1.0-smoothstep(0.25,1.32,dot(radius,radius)+(0.54-dust)*0.71);
		float d = abs(abs(drag.x)-1.91 + (vb-0.5)*0.42);
		float skid = (1.0-smoothstep(0.213,0.91,d)) * (1.0-smoothstep(2.0,9.0,abs(drag.y+6.79)));
		float heat = max(ash*(0.56+dust*0.26),skid*0.93) * (1.0-seams*0.47);
		ALBEDO = mix(ALBEDO,vec3(0.023,0.017,0.021)*(0.61+0.75*vb),heat);
		ROUGHNESS = mix(ROUGHNESS,0.768,heat);
		EMISSION *= 1.0 - 0.87*heat;
	}
"""

## Hull metal and chitin: the structure shader plus iridescence and pulsing veins.
const ALIEN_UNIFORMS := """
uniform vec3 vein_color : source_color = vec3(1.0, 0.2, 0.8);
uniform float vein_energy = 1.0;
uniform float vein_cover = 0.35;
uniform float vein_scale = 0.4;
uniform float irid = 0.35;
"""
const ALIEN_GLOW := """
	{
		vec3 q = wpos * vein_scale;
		float vv = abs(sin(q.x * 2.1 + 1.6 * sin(q.y * 1.7)) * cos(q.z * 2.3 + 1.4 * sin(q.y * 1.3 + q.x)));
		float vein = 1.0 - smoothstep(0.0, 0.05 + fwidth(vv), vv);
		float cov = TRI(moss_noise, wpos * 0.06 + 0.37, bw).r;
		vein *= smoothstep(1.0 - vein_cover, 1.08 - vein_cover, cov);
		float pulse = 0.55 + 0.45 * sin(TIME * 1.7 - wpos.y * 0.5 + cov * 9.0);
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		vec3 film = 0.5 + 0.5 * cos(6.2832 * (fres * 0.9 + cov * 0.8 + vec3(0.0, 0.22, 0.45)));
		ALBEDO *= mix(vec3(1.0), film * 1.6, irid * (0.3 + 0.7 * fres));
		float vfade = 1.0 - smoothstep(60.0, 140.0, length(VERTEX));
		EMISSION = vein_color * vein * pulse * vein_energy * (1.0 - moss) * mix(0.3, 1.0, vfade);
	}
"""

## Spores hanging in the air, drifting and flickering.
const SPORE_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.4, 0.9);
uniform float energy = 2.0;
varying float ph;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	ph = fract(sin(dot(o, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float t = TIME * (0.2 + ph * 0.2) + ph * 6.2832;
	vec3 drift = vec3(sin(t * 1.3), sin(t * 0.7) * 1.6, cos(t)) * 0.7;
	VERTEX += drift / max(length(MODEL_MATRIX[0].xyz), 0.001);
}
void fragment() {
	float tw = 0.5 + 0.5 * sin(TIME * (1.0 + ph * 2.0) + ph * 20.0);
	ALBEDO = color * energy * (0.35 + 0.65 * tw);
}
"""

## What rises off the hatchery's pools, and what they throw on the eggs.
var brood_spores := Color(2.2, 0.7, 1.9)
var brood_light := Color(1.0, 0.3, 0.75)
var spawn_dirs: Array = []
var pools: Array = []
var floor_noise := FastNoiseLite.new()
var hull_noise := FastNoiseLite.new()
var m_cone: CylinderMesh
var m_aperture: ArrayMesh
var m_knuckle: ArrayMesh
var m_blister: ArrayMesh
var m_quill: ArrayMesh
var m_splinters: Array[ArrayMesh] = []
var m_rib: ArrayMesh
var deck_skin: ShaderMaterial
## Batched decoration: "mesh|material|shadows" -> {mesh, mat, shadows, xf}
var batches := {}


func _init() -> void:
	level_seed = 6613
	cover_color = Color(0.1, 0.07, 0.1)   # dark Thorn residue instead of moss
	player_spawn = Vector3(-3, 0.5, 9)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_hull()
	_entries()
	_base()
	_reactor()
	_bulkhead()
	_hatchery()
	_dropship()
	_fallen_ribs()
	_barrels()
	_shards()
	_growths()
	_scatter()
	_flush_batches()


# ---------------------------------------------------------------- materials

## A copy of `src` whose shader gets `uniforms` and ends its fragment() with
## `snippet`. Uniform values are carried over.
func _reshade(src: ShaderMaterial, key: String, uniforms: String, snippet: String) -> ShaderMaterial:
	var code: String = src.shader.code
	var at := code.find("void vertex()")
	code = code.substr(0, at) + uniforms + code.substr(at)
	var end := code.rfind("}")
	code = code.substr(0, end) + snippet + code.substr(end)
	if code.contains("#define PBR"):
		key += "_pbr"
	var m := ShaderMaterial.new()
	m.shader = Shaders._shader(key, code)
	for u in src.shader.get_shader_uniform_list():
		m.set_shader_parameter(u.name, src.get_shader_parameter(u.name))
	return m


func _alien(src: ShaderMaterial, cover: float, energy: float, irid: float, scale_v: float) -> ShaderMaterial:
	var m := _reshade(src, "ship_alien", ALIEN_UNIFORMS, ALIEN_GLOW)
	m.set_shader_parameter("vein_color", THORN)
	m.set_shader_parameter("vein_cover", cover)
	m.set_shader_parameter("vein_energy", energy)
	m.set_shader_parameter("irid", irid)
	m.set_shader_parameter("vein_scale", scale_v)
	return m


func _terrain_material() -> Material:
	var src := Shaders.terrain_material(SHIP_GROUND, preload("res://scripts/environment/carapace.gdshaderinc"))
	var glow := TERRAIN_GLOW
	if Shaders.use_hd:
		glow = glow.replace("GLOW_TRAIL", "max(tdirt, slope)").replace("GLOW_POOL", "tmud") \
			.replace("GLOW_CRACK", "mix(0.45, 1.0, 1.0 - smoothstep(0.3, 0.75, go.r))")
	else:
		# The shared finish now supplies the vertical shell in both paths.
		glow = glow.replace("GLOW_TRAIL", "clamp(dirt, 0.0, 1.0)").replace("GLOW_POOL", "mud").replace("GLOW_CRACK", "0.7")
	var m := _reshade(src, "ship_terrain_" + ("hd" if Shaders.use_hd else "proc"), TERRAIN_GLOW_UNIFORMS, glow)
	m.set_shader_parameter("vein_color", THORN)
	m.set_shader_parameter("armor", load("res://assets/environment/scutes.png"))
	m.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	m.set_shader_parameter("froth", load("res://assets/environment/froth.png"))
	m.set_shader_parameter("core_xz", Vector2(CORE.x, CORE.z))
	m.set_shader_parameter("base_xz", Vector2(BASE.x, BASE.z))
	deck_skin = m
	return m


func _make_hd_materials() -> void:
	super()
	var c := cover_color
	mats["grate"] = Shaders.hd_structure_material("metal_grate_rusty", 0.55, Color(0.58, 0.56, 0.56), 0.2, 1.0, 1.0, 0.3, 1.0, c)
	mats["hull_base"] = Shaders.hd_structure_material("metal_plate_02", 0.1, Color(0.5, 0.5, 0.64), 0.2, 0.7, 1.0, 0.3, 1.0, c)
	mats["corrode_base"] = Shaders.hd_structure_material("rusty_metal_04", 0.18, Color(0.55, 0.45, 0.55), 0.25, 1.0, 1.0, 0.3, 1.0, c)
	mats["chitin_base"] = Shaders.hd_structure_material("slate_floor_02", 0.35, Color(0.42, 0.33, 0.42), 0.15, 0.55, 0.0, 0.2, 1.3, c)


func _make_procedural_materials() -> void:
	super()
	var c := cover_color
	mats["grate"] = Shaders.structure_material(Color(0.2, 0.19, 0.18), Color(0.34, 0.32, 0.3), 0.2, 0.6, 0.5, 0.7, 0.12, 6.0, c)
	mats["hull_base"] = Shaders.structure_material(Color(0.07, 0.065, 0.08), Color(0.17, 0.15, 0.19), 0.2, 0.15, 0.45, 0.8, 0.08, 3.0, c)
	mats["corrode_base"] = Shaders.structure_material(Color(0.12, 0.08, 0.09), Color(0.26, 0.18, 0.18), 0.25, 0.25, 0.7, 0.6, 0.1, 5.0, c)
	mats["chitin_base"] = Shaders.structure_material(Color(0.08, 0.05, 0.07), Color(0.2, 0.13, 0.17), 0.15, 0.3, 0.4, 0.1, 0.09, 7.0, c)


func _make_materials() -> void:
	m_cone = CylinderMesh.new()
	m_cone.top_radius = 0.0
	m_cone.bottom_radius = 1.0
	m_cone.height = 1.0
	m_cone.radial_segments = 8
	super()
	# watchtowers become steel scaffolds
	mats["wood"] = mats.metal
	mats["gabion"] = BreachKit.revetment()
	fuel_finish = BreachKit.fuel_shell()
	mats["hull"] = _alien(mats.hull_base, 0.3, 1.0, 0.55, 0.35)
	mats["corrode"] = _alien(mats.corrode_base, 0.2, 0.9, 0.25, 0.5)
	mats["chitin"] = _alien(mats.chitin_base, 0.55, 1.2, 0.3, 0.9)
	mats["rock"] = mats.chitin
	# The four former skin materials each drew a pulse from the global RNG.
	# Keep those draws here so seeded wave and squad choices stay in sync.
	mats["brood"] = Brood.skin()
	var rate := randf_range(1.55, 1.89)
	var offset := randf_range(-0.65, 0.65)
	mats.brood.set_shader_parameter("pulse", Vector2(rate, offset))
	var brood_parts := Brood.new()
	m_rib = brood_parts.rib()
	var splinter := Splinter.new()
	m_splinters = [splinter.shard(0), splinter.shard(1), splinter.shard(2)]
	m_aperture = brood_parts.aperture()
	m_knuckle = brood_parts.nodule(false)
	m_blister = brood_parts.nodule(true)
	m_quill = brood_parts.quill()
	var line := ShaderMaterial.new()
	line.shader = preload("res://scripts/environment/conduit.gdshader")
	line.set_shader_parameter("skin", load("res://assets/environment/cuticle.png"))
	line.set_shader_parameter("pulse_speed", randf_range(1.82, 2.18))
	mats["conduit"] = line
	mats["core"] = Reactor.light(THORN, 4.5)
	var spore := ShaderMaterial.new()
	spore.shader = Shaders._shader("ship_spore", SPORE_SHADER)
	spore.set_shader_parameter("color", Color(1.0, 0.45, 0.85))
	mats["spore"] = spore
	_std("glass", Color(0.12, 0.15, 0.17), 0.08, 0.2)
	_std("tyre", Color(0.05, 0.05, 0.05), 0.9)
	var canvas := _std("canvas", Color(0.32, 0.34, 0.26), 0.95)
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beacon := StandardMaterial3D.new()
	beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.albedo_color = Color(4.0, 0.4, 0.2)
	mats["beacon"] = beacon


# ---------------------------------------------------------------- batching

func _batch(mesh: Mesh, mat: Material, xf: Transform3D, shadows := true) -> void:
	var key := "%d|%d|%s" % [mesh.get_instance_id(), mat.get_instance_id(), shadows]
	if not batches.has(key):
		batches[key] = {"mesh": mesh, "mat": mat, "shadows": shadows, "xf": []}
	batches[key].xf.append(xf)


func _flush_batches() -> void:
	for key in batches:
		var b: Dictionary = batches[key]
		_multimesh(b.mesh, b.mat, b.xf, [], b.shadows)
	batches.clear()


## Transform that stretches a unit box (or cylinder) from `a` to `b`, `w`
## wide along `side` and `d` deep.
func _beam_xf(a: Vector3, b: Vector3, side: Vector3, w: float, d: float, overlap := 0.3) -> Transform3D:
	var y := b - a
	var length := y.length()
	y /= length
	var x := (side - y * side.dot(y)).normalized()
	var z := x.cross(y)
	return Transform3D(Basis(x * w, y * (length + overlap), z * d), (a + b) * 0.5)


## A solid beam from `a` to `b` (collides, casts shadows).
func _solid_beam(a: Vector3, b: Vector3, side: Vector3, w: float, d: float, mat: Material) -> Node3D:
	var y := b - a
	var length := y.length()
	y /= length
	var x := (side - y * side.dot(y)).normalized()
	var z := x.cross(y)
	var body := _box(Vector3(w, length + 0.2, d), (a + b) * 0.5, mat)
	body.basis = Basis(x, y, z)
	return body


## A cable through `pts`, as cylinders of radius `r` (decoration).
func _cable(pts: Array, r: float, mat: Material, shadows := true) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var side := Vector3.UP if absf((b - a).normalized().y) < 0.9 else Vector3.RIGHT
		_batch(m_cyl, mat, _beam_xf(a, b, side, r, r, r * 0.8), shadows)


## A sagging cable from `a` to `b`.
func _hanging_cable(a: Vector3, b: Vector3, sag: float, r: float, mat: Material) -> void:
	var pts: Array = []
	for k in 13:
		var t := k / 12.0
		pts.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	_cable(pts, r, mat)


## An omni light with no bulb (alien glow), scaled by time of day like lamps.
func _glow_light(pos: Vector3, color: Color, energy: float, rng_m: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.6
	l.position = pos
	l.add_to_group("lamp")
	l.set_meta("base_energy", energy)
	deco.add_child(l)


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	flat_zones = [
		[Vector2(BASE.x, BASE.z), 27.0],
		[Vector2(CORE.x, CORE.z), 14.0],
		[Vector2(DECK.x, DECK.z), 12.0], [Vector2(-38, -15), 6.0], [Vector2(-21, -35), 6.0],
		[Vector2(HATCH.x, HATCH.z), 12.0],
		[Vector2(DROP.x, DROP.z), 12.0],
	]
	var pts := [Vector3(56, 0, -10), Vector3(56, 0, 20), Vector3(-56, 0, 10), Vector3(-56, 0, -16),
		Vector3(12, 0, -56), Vector3(-14, 0, -56), Vector3(-12, 0, 56), Vector3(14, 0, 56)]
	for p in pts:
		spawn_points.append(p)
		spawn_dirs.append(Vector2(signf(p.x), 0) if absf(p.x) > absf(p.z) else Vector2(0, signf(p.z)))
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	pools = [[Vector2(HATCH.x, HATCH.z), 5.5], [Vector2(HATCH.x + 8, HATCH.z + 6), 3.4],
		[Vector2(HATCH.x - 6, HATCH.z - 8), 3.0], [Vector2(HATCH.x - 8, HATCH.z + 6), 3.0],
		[Vector2(CORE.x, CORE.z), 4.2], [Vector2(-8, 34), 2.6], [Vector2(44, -6), 2.8], [Vector2(10, -40), 2.4]]
	floor_noise.seed = 23
	floor_noise.frequency = 0.035
	floor_noise.fractal_octaves = 3
	hnoise2.seed = 8
	hnoise2.frequency = 0.2
	hull_noise.seed = 51
	hull_noise.frequency = 0.06
	hull_noise.fractal_octaves = 3


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	var edge := maxf(absf(x), absf(z))
	# chitin deck: low swells between the plates
	var h := floor_noise.get_noise_2d(x, z) * 0.9 + hnoise2.get_noise_2d(x, z) * 0.08
	var mask := 1.0
	for fz in flat_zones:
		mask = minf(mask, smoothstep(fz[1], fz[1] + 8.0, p.distance_to(fz[0])))
	h *= mask
	# the reactor sits in a shallow bowl
	h -= 1.2 * (1.0 - smoothstep(6.0, 13.0, p.distance_to(Vector2(CORE.x, CORE.z))))
	# pools of glowing fluid
	var wet := 0.0
	for pl in pools:
		var r: float = pl[1]
		var d := p.distance_to(pl[0])
		if d < r * 1.2:
			h -= 0.45 * (1.0 - smoothstep(r * 0.6, r * 1.1, d))
			wet = maxf(wet, 1.0 - smoothstep(r * 0.7, r * 0.95, d))
	# hull walls all round, opened by a corridor behind each spawn point
	if edge > HALF + 0.5:
		var t := clampf((edge - HALF - 0.5) / WALL_RUN, 0.0, 1.0)
		var wall := WALL_TOP * (1.0 - sqrt(1.0 - t * t)) + hull_noise.get_noise_2d(x, z) * (0.4 + 2.5 * t * t)
		if edge > RIB_A:
			# the torn top edge of the hull
			wall = WALL_TOP + hull_noise.get_noise_2d(x * 0.4, z * 0.4) * 3.0 - maxf(edge - RIB_A - 3.0, 0.0) * 1.5
		var gap := 0.0
		for i in spawn_points.size():
			var dir: Vector2 = spawn_dirs[i]
			var along := p.dot(dir)
			if along > 50.0 and along < 80.0:
				var sp: Vector3 = spawn_points[i]
				var across := absf((p - Vector2(sp.x, sp.z)).dot(Vector2(-dir.y, dir.x)))
				gap = maxf(gap, (1.0 - smoothstep(4.0, 6.5, across)) * (1.0 - smoothstep(72.0, 78.0, along)))
		h = maxf(h, wall * (1.0 - gap))
	# trodden ground in the base and along the Thorn's routes in
	var path := 0.0
	if edge < HALF + 4.0:
		for sp in spawn_points:
			var d2 := _seg_dist(p, Vector2(sp.x, sp.z), Vector2(BASE.x, BASE.z + 6))
			path = maxf(path, (1.0 - smoothstep(0.6, 2.4, d2)) * 0.6)
		path = maxf(path, (1.0 - smoothstep(19.0, 27.0, p.distance_to(Vector2(BASE.x, BASE.z)))) * 0.75)
		path *= 0.4 + 1.0 * (hnoise2.get_noise_2d(x * 1.5, z * 1.5) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


# ---------------------------------------------------------------- the hull

## Frames and stringers up the hull walls, five great ribs arching overhead
## (two of them snapped), torn hull skin between them near the walls, and the
## ragged top edge of the hull against the sky.
func _hull() -> void:
	var hull: Material = mats.hull
	# frames every 12 m up the long walls; every other one carries on as a rib
	for i in 11:
		var x := -60.0 + i * 12.0
		for s in [-1.0, 1.0]:
			if _in_corridor(Vector2(x, s * RIB_A), 8.0):
				continue
			var pts: Array = []
			var e := HALF + 0.5
			while e <= RIB_A + 0.01:
				pts.append(Vector3(x, height_at(x, s * e) + 0.5, s * e))
				e += 1.5
			for k in pts.size() - 1:
				_batch(m_rib, mats.brood, _beam_xf(pts[k], pts[k + 1], Vector3.RIGHT, 1.8, 1.4))
	# frames up the end walls (bow and stern)
	for i in 9:
		var z := -48.0 + i * 12.0
		for s in [-1.0, 1.0]:
			if _in_corridor(Vector2(s * RIB_A, z), 8.0):
				continue
			var pts: Array = []
			var e := HALF + 0.5
			while e <= RIB_A + 0.01:
				pts.append(Vector3(s * e, height_at(s * e, z) + 0.5, z))
				e += 1.5
			for k in pts.size() - 1:
				_batch(m_rib, mats.brood, _beam_xf(pts[k], pts[k + 1], Vector3.BACK, 1.8, 1.4))
	# the ribs: ellipses from wall top to wall top
	for x in RIBS:
		var spans: Array = [[0.0, PI]] if RIBS[x] == "full" else ([[0.0, 1.05], [PI - 0.75, PI]] if x < 0 else [[0.0, 0.7], [PI - 1.2, PI]])
		for span in spans:
			var n := int(ceil((span[1] - span[0]) / 0.07))
			var prev := Vector3.ZERO
			var prev_in := Vector3.ZERO
			for k in n + 1:
				var th: float = lerpf(span[0], span[1], float(k) / n)
				var pt := _rib_point(x, th, 0.0)
				var pin := _rib_point(x, th, 2.6)
				if k > 0:
					_batch(m_rib, mats.brood, _beam_xf(prev, pt, Vector3.RIGHT, 2.4, 2.0))
					_batch(m_rib, mats.brood, _beam_xf(prev_in, pin, Vector3.RIGHT, 1.0, 0.7))
					if k % 2 == 0:
						_batch(m_box, hull, _beam_xf(pt, pin, Vector3.RIGHT, 0.6, 0.5, 0.0))
				prev = pt
				prev_in = pin
			# jagged broken end
			if RIBS[x] == "broken":
				var tip_th: float = span[1] if span[0] == 0.0 else span[0]
				var tip := _rib_point(x, tip_th, 0.0)
				var out := _rib_point(x, tip_th + (0.1 if span[0] == 0.0 else -0.1), 0.0)
				_batch(m_box, mats.corrode, _beam_xf(tip, tip.lerp(out, 0.6) + Vector3(0.6, -0.8, 0), Vector3.RIGHT, 1.2, 1.4))
	# torn hull skin between neighbouring ribs, low on each side
	var xs: Array = RIBS.keys()
	for i in xs.size() - 1:
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		for side in [0, 1]:
			var reach := rng.randf_range(0.35, 0.6)
			var th := 0.0
			while th < reach:
				var th2 := th + 0.09
				var a := 0.0 if side == 0 else PI
				var t0 := a + (th if side == 0 else -th)
				var t1 := a + (th2 if side == 0 else -th2)
				if rng.randf() > 0.2:
					var pa := _rib_point((x0 + x1) * 0.5, t0, 1.2)
					var pb := _rib_point((x0 + x1) * 0.5, t1, 1.2)
					var w := (x1 - x0) * (1.0 if th2 < reach - 0.1 else rng.randf_range(0.4, 0.8))
					_batch(m_box, hull, _beam_xf(pa, pb, Vector3.RIGHT, w, 0.35, 0.05))
				th = th2
	# stringers: horizontal beams along the walls between the frames
	for s in 4:
		for row in [0.3, 0.58, 0.84]:
			var e: float = HALF + 0.5 + row * WALL_RUN
			for i in 12:
				var a0 := -66.0 + i * 12.0
				var a1 := a0 + 12.0
				var q0: Vector2 = [Vector2(a0, e), Vector2(a0, -e), Vector2(e, a0), Vector2(-e, a0)][s]
				var q1: Vector2 = [Vector2(a1, e), Vector2(a1, -e), Vector2(e, a1), Vector2(-e, a1)][s]
				if _in_corridor(q0, 8.0) or _in_corridor(q1, 8.0) or _in_corridor((q0 + q1) * 0.5, 8.0):
					continue
				var y := WALL_TOP * (1.0 - sqrt(1.0 - row * row)) + 0.6
				_batch(m_box, mats.hull, _beam_xf(Vector3(q0.x, y, q0.y), Vector3(q1.x, y, q1.y), Vector3.UP, 0.9, 1.2))
	# the torn top edge: plates standing up ragged against the sky
	for s in 4:
		var along := -74.0
		while along < 74.0:
			var e := RIB_A + rng.randf_range(-0.5, 2.0)
			var p2: Vector2 = [Vector2(along, e), Vector2(along, -e), Vector2(e, along), Vector2(-e, along)][s]
			along += rng.randf_range(2.5, 4.5)
			if _in_corridor(p2, 8.0):
				continue
			var tangent := Vector3(1, 0, 0) if s < 2 else Vector3(0, 0, 1)
			var hgt := rng.randf_range(2.0, 9.0)
			var b := Basis(tangent, Vector3.UP, tangent.cross(Vector3.UP)).rotated(tangent, rng.randf_range(-0.5, 0.5)).rotated(Vector3.UP, rng.randf_range(-0.3, 0.3))
			b = b.rotated(b.z, rng.randf_range(-0.35, 0.35))
			_batch(m_box, mats.hull if rng.randf() < 0.6 else mats.corrode, Transform3D(b.scaled_local(Vector3(rng.randf_range(2.5, 6.0), hgt, 0.5)), Vector3(p2.x, height_at(p2.x, p2.y) + hgt * 0.3, p2.y)))


## True when `p` (out in the hull walls) is within `margin` of a spawn corridor's centre line.
func _in_corridor(p: Vector2, margin: float) -> bool:
	for i in spawn_points.size():
		var sp: Vector3 = spawn_points[i]
		var dir: Vector2 = spawn_dirs[i]
		if p.dot(dir) > 50.0 and absf((p - Vector2(sp.x, sp.z)).dot(Vector2(-dir.y, dir.x))) < margin:
			return true
	return false


## Point on the rib at `x`, angle `th` (0 = south wall top, PI = north),
## `inset` metres in from the hull.
func _rib_point(x: float, th: float, inset: float) -> Vector3:
	return Vector3(x, WALL_TOP - 1.0 + (RIB_B - inset) * sin(th), (RIB_A - inset) * cos(th))


func _rupture(mouth: Vector3, side: Vector3, out: Vector3) -> void:
	var ring := MeshInstance3D.new()
	ring.mesh = m_aperture
	ring.material_override = mats.brood
	ring.transform = Transform3D(Basis(side, out, Vector3.UP).scaled_local(Vector3(1.0, 1.4, 1.15)), mouth + Vector3.UP * 3.4 - out * 0.6)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deco.add_child(ring)


## Eight ruptured corridors where the Thorn come in: a torn hull frame, a
## glowing membrane ring and Thorn spikes pushing up through the deck.
func _entries() -> void:
	for i in spawn_points.size():
		var p: Vector3 = spawn_points[i]
		var d2: Vector2 = spawn_dirs[i]
		var out := Vector3(d2.x, 0, d2.y)
		var side := Vector3(-out.z, 0, out.x)
		var fb := Basis(side, Vector3.UP, side.cross(Vector3.UP))
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
		var mouth := p + out * 5.5
		mouth.y = height_at(mouth.x, mouth.z)
		# torn frame round the corridor mouth, a roof over the corridor
		for s in [-1.0, 1.0]:
			var foot: Vector3 = mouth + side * s * 7.0
			_batch(m_box, mats.hull, _beam_xf(foot + Vector3.DOWN, foot + Vector3.UP * 13.0, out, 2.6, 2.4))
			_batch(m_box, mats.corrode, _beam_xf(foot - side * s * 1.0 + Vector3.UP * 2.0, foot - side * s * 2.2 + Vector3.UP * 8.0, out, 0.8, 0.5))
		_batch(m_box, mats.hull, _beam_xf(mouth - side * 8.0 + Vector3.UP * 10.0, mouth + side * 8.0 + Vector3.UP * 10.5, out, 2.0, 2.6))
		_batch(m_box, mats.hull, Transform3D(fb.scaled_local(Vector3(15.0, 1.2, 16.0)), mouth + out * 8.0 + Vector3.UP * 11.0))
		# Place the torn metal on the lintel, clear of the opening.
		for k in 3:
			var hp: Vector3 = mouth + side * rng.randf_range(-5.5, 5.5) + Vector3.UP * rng.randf_range(11.68, 12.32) - out * 0.4
			var b := fb.rotated(out, rng.randf_range(-0.5, 0.5)).rotated(side, rng.randf_range(-0.3, 0.2))
			_batch(m_box, mats.corrode, Transform3D(b.scaled_local(Vector3(rng.randf_range(1.2, 2.4), rng.randf_range(2.0, 4.0), 0.15)), hp))
		# membrane ring: the wound the Thorn push through
		_rupture(mouth, side, out)
		# Thorn spikes either side (as in the desert's canyon mouths)
		for s in [-1.0, 1.0]:
			var base: Vector3 = p + side * 4.0 * s + out * 1.5
			base.y = height_at(base.x, base.z)
			for k in 3:
				var off: Vector3 = side * s * (k * 0.5) - out * (k * 0.35)
				var hgt := 2.8 - k * 0.7
				var rot := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), 0, s * rng.randf_range(0.1, 0.3)))
				_batch(m_quill, mats.brood, Transform3D(rot.scaled_local(Vector3(0.3, hgt, 0.3)), base + off + Vector3.UP * hgt * 0.45), false)


# ---------------------------------------------------------------- the forward base

func _base() -> void:
	_hesco_ring()
	_hq()
	_tower(Vector3(-14, 0, -15), Vector3(-1, 0, 0), BreachKit.new())
	_tower(Vector3(14, 0, 8), Vector3(1, 0, 0), BreachKit.new())
	_module(Vector3(-11, 0, 10.5), 0.0, mats.olive)
	_module(Vector3(13, 0, -17), 0.0, mats.metal)
	# sandbag nests in front of each gate
	_sandbag_arc(Vector3(BASE.x, 0, BASE.z + 8), 19.5, -0.3, 0.3, 5)
	_sandbag_arc(Vector3(BASE.x, 0, BASE.z - 8), 19.5, PI - 0.3, PI + 0.3, 5)
	_sandbag_arc(Vector3(BASE.x + 8, 0, BASE.z), 19.5, PI / 2 - 0.3, PI / 2 + 0.3, 5)
	_sandbag_arc(Vector3(BASE.x - 8, 0, BASE.z), 19.5, -PI / 2 - 0.3, -PI / 2 + 0.3, 5)
	# supply crates
	_crate_stacks([Vector3(-5.5, 0, 14), Vector3(17, 0, -7), Vector3(-9, 0, -21), Vector3(-17, 0, -6), Vector3(7, 0, 16), Vector3(18, 0, 0)], false, false)
	# fuel bladders and a generator
	for i in 2:
		_cyl(1.0, 4.0, Vector3(-16.2 + i * 2.3, 1.0, 2.0), mats.olive, true, Vector3(PI / 2, 0, 0))
	_box(Vector3(2.0, 1.5, 1.3), Vector3(8, 0.75, 14), mats.metal_dark)
	_box(Vector3(1.6, 0.3, 1.0), Vector3(8, 1.65, 14), mats.grate)
	_light(Vector3(8, 1.95, 14), Color(0.6, 1.0, 0.6), 0.6, 4.0)
	BreachKit.new().utilities(deco)
	# cable run from the generator to the command post
	_cable([Vector3(8, 0.05, 13.3), Vector3(5, 0.05, 6), Vector3(2.5, 0.05, -1.5)], 0.06, mats.tyre, false)
	# floodlight masts at the other two corners
	_flood_mast(Vector3(-13, 0, 13), Vector3(-32, 0, 30))
	_flood_mast(Vector3(13, 0, -21), Vector3(34, 0, -32))


## HESCO blast-wall ring round the base: an octagon with a gate in each side
## that faces a hull wall.
func _hesco_ring() -> void:
	var apothem := 23.0
	var r := apothem / cos(PI / 8)
	var c := Vector2(BASE.x, BASE.z)
	var verts: Array = []
	for k in 8:
		var ang := PI / 8 + k * PI / 4
		verts.append(c + Vector2(cos(ang), sin(ang)) * r)
	for k in 8:
		var v0: Vector2 = verts[k]
		var v1: Vector2 = verts[(k + 1) % 8]
		var mid := (v0 + v1) * 0.5
		var nrm := (mid - c).normalized()
		if absf(nrm.x) > 0.9 or absf(nrm.y) > 0.9:
			var dir := (v1 - v0).normalized()
			_barrier(v0, mid - dir * 2.6)
			_barrier(mid + dir * 2.6, v1)
		else:
			_barrier(v0, v1)


## Row of HESCO cubes from `a` to `b`, with wire-mesh edges.
func _barrier(a2: Vector2, b2: Vector2) -> void:
	var a := Vector3(a2.x, 0, a2.y)
	var b := Vector3(b2.x, 0, b2.y)
	var n := int(ceil(a.distance_to(b) / 1.1))
	var yaw := atan2(b.x - a.x, b.z - a.z)
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxf(n, 1))
		p.y = height_at(p.x, p.z)
		_box(Vector3(1.05, 1.4, 1.05), p + Vector3.UP * 0.7, mats.gabion, Vector3(0, yaw, 0))
		var basis := Basis(Vector3.UP, yaw)
		for sx in [-1.0, 1.0]:
			_batch(m_box, mats.metal_dark, Transform3D(basis.scaled_local(Vector3(0.035, 1.42, 0.035)), p + basis * Vector3(sx * 0.53, 0.71, 0.53)), false)
	var basis := Basis(Vector3.UP, yaw)
	for sx in [-1.0, 1.0]:
		for y in [1.41]:
			_batch(m_box, mats.metal_dark, Transform3D(basis.scaled_local(Vector3(0.05, 0.05, a.distance_to(b) + 1.05)), (a + b) * 0.5 + basis * Vector3(sx * 0.535, y, 0)), false)
	var mid := (a + b) * 0.5
	_occupy(Vector2(mid.x, mid.z), Vector2(absf(b.x - a.x) * 0.5 + 1.0, absf(b.z - a.z) * 0.5 + 1.0))


## The command post: prefab concrete walls, the armory and the human cache
## inside, a roof deck reached by a steel ramp, a comms mast and floodlights.
func _hq() -> void:
	var c: Material = mats.concrete
	var h := 3.4
	var t := 0.5
	var door := DOOR_W
	var hx := 6.5
	var hz := 4.0
	var z0 := HQ_Z - hz
	var z1 := HQ_Z + hz
	# a DOOR_W front door for the bulwark; the 2.4 m side doors are too narrow
	# for it, the other enemies use them
	var b := {"z": HQ_Z, "hx": hx, "hz": hz, "h": h, "t": t, "mat": c, "door": door, "side_door": 2.4}
	_occupy(Vector2(0, HQ_Z), Vector2(hx + 2, hz + 2))
	var top := _shell(b)
	var radio := Vector3(-4.2, 0, HQ_Z + 3.0)
	BreachKit.new().station(deco, b.merged({"radio": radio}), "ship")
	# tread-plate floor
	_box(Vector3(hx * 2, 0.1, hz * 2), Vector3(0, 0.05, HQ_Z), BreachKit.duty_floor("ship"), Vector3.ZERO, false)
	# prefab panel joints on the outside
	for i in 7:
		var x := -hx + 0.2 + i * (hx * 2 - 0.4) / 6.0
		if absf(x) > door / 2 + 0.3:
			_batch(m_box, mats.metal_dark, Transform3D(Basis().scaled(Vector3(0.16, h, 0.08)), Vector3(x, h / 2, z1 + 0.27)))
		_batch(m_box, mats.metal_dark, Transform3D(Basis().scaled(Vector3(0.16, h, 0.08)), Vector3(x, h / 2, z0 - 0.27)))
	# back parapet leaves a gap where the ramp arrives
	_parapet(b, top, RAMP_X - 1.7, RAMP_X + 1.7)
	_roof_ramp(b, RAMP_X, top, mats.grate)
	for s in [-1.0, 1.0]:
		_batch(m_box, mats.metal_dark, _beam_xf(Vector3(RAMP_X + s * 1.45, 1.0, z0 - 10.3), Vector3(RAMP_X + s * 1.45, top + 1.0, z0 - 0.3), Vector3.RIGHT, 0.06, 0.06), false)
	# inside: weapons rack, ammo cache, comms desks
	_armory(z0 + t / 2)
	_ammo_cache("human", Vector3(5.0, 0.1, HQ_Z + 2.4), PI / 2)
	_comms_desk(radio.x, radio.z, BreachKit.signal_face(Color("6ee4cd")))
	_light(Vector3(0, h - 0.3, HQ_Z), Color(1.0, 0.9, 0.75), 1.6, 10.0, true)
	# awning and lamp over the front door
	_awning(b, mats.canvas, Color(1.0, 0.8, 0.55), 1.0)
	# roof: comms mast, aerials, an ammo crate and a sandbag nest
	_mast(Vector3(-4.8, top, z0 + 1.4))
	_box(Vector3(1.2, 0.8, 0.8), Vector3(3.5, top + 0.4, HQ_Z + 2.4), mats.crate)
	_sandbag_arc(Vector3(0, top, HQ_Z - 1.0), 2.6, PI * 0.75, PI * 1.25, 3)
	for s in [-1.0, 1.0]:
		_rod(Vector3(s * 5.6, top, z1 - 0.4), Vector3(s * 5.7, top + 3.5, z1 - 0.4), 0.03, mats.metal_dark)


## Lattice radio mast with a red beacon.
func _mast(base: Vector3) -> void:
	var hgt := 12.0
	var r := 0.4
	var legs: Array = []
	for i in 3:
		var a := TAU * i / 3.0
		legs.append(Vector3(sin(a) * r, 0, cos(a) * r))
	for l in legs:
		_rod(base + l, base + l * 0.3 + Vector3.UP * hgt, 0.05, mats.metal_dark)
	for k in range(1, 6):
		var y := k * hgt / 6.0
		var f := 1.0 - 0.7 * y / hgt
		for i in 3:
			_rod(base + legs[i] * f + Vector3.UP * y, base + legs[(i + 1) % 3] * f + Vector3.UP * y, 0.025, mats.metal_dark)
	_box(Vector3(1.1, 0.5, 1.1), base + Vector3.UP * 0.25, mats.metal_dark)
	var tip := base + Vector3.UP * (hgt + 0.15)
	_deco_mesh(m_sph, mats.beacon, tip, Vector3.ONE * 0.16, Vector3.ZERO, null, false)
	_glow_light(tip, Color(1.0, 0.2, 0.1), 1.2, 7.0)


## A thin cylinder from `a` to `b` (decoration).
func _rod(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	_batch(m_cyl, mat, _beam_xf(a, b, Vector3.FORWARD if absf((b - a).normalized().y) > 0.5 else Vector3.UP, r, r, 0.0), false)


## A lamp mast with a floodlight aimed out at `target`.
func _flood_mast(base: Vector3, target: Vector3) -> void:
	_cyl(0.1, 6.0, base + Vector3.UP * 3.0, mats.metal_dark, true)
	_box(Vector3(1.2, 0.5, 0.5), base + Vector3.UP * 6.1, mats.metal_dark, Vector3(0, atan2(target.x - base.x, target.z - base.z), 0), false)
	var sl := SpotLight3D.new()
	sl.light_color = Color(1.0, 0.93, 0.8)
	sl.light_energy = 3.0
	sl.set_meta("base_energy", 3.0)
	sl.spot_range = 40.0
	sl.spot_angle = 30.0
	sl.spot_attenuation = 0.8
	sl.light_volumetric_fog_energy = 2.0
	sl.position = base + Vector3.UP * 6.0
	sl.add_to_group("flood")
	deco.add_child(sl)
	sl.look_at(target, Vector3.UP)
	_deco_mesh(m_sph, mats.lamp, sl.position, Vector3.ONE * 0.2, Vector3.ZERO, null, false)
	_light(base + Vector3.UP * 4.0, Color(1.0, 0.8, 0.55), 1.0, 11.0)
	_occupy(Vector2(base.x, base.z), Vector2(1, 1))


## A prefab cabin: one collider, ribbed walls, windows, a door and an AC unit.
func _module(pos: Vector3, yaw: float, mat: Material) -> void:
	var size := Vector3(6.0, 2.7, 2.6)
	var body := _box(size, pos + Vector3.UP * (size.y * 0.5 + 0.15), mat, Vector3(0, yaw, 0))
	for i in 9:
		var x := -2.7 + i * 0.675
		_box(Vector3(0.14, 2.4, 0.06), Vector3(x, 0, -size.z * 0.5 - 0.02), mat, Vector3.ZERO, false, body)
		if absf(x) > 2.5:
			_box(Vector3(0.14, 2.4, 0.06), Vector3(x, 0, size.z * 0.5 + 0.02), mat, Vector3.ZERO, false, body)
	for s in [-1.0, 1.0]:
		_box(Vector3(1.4, 0.55, 0.05), Vector3(s * 1.7, 0.45, size.z * 0.5 + 0.06), mats.glass, Vector3.ZERO, false, body)
	_box(Vector3(0.9, 2.0, 0.06), Vector3(0, -0.25, size.z * 0.5 + 0.05), mats.metal_dark, Vector3.ZERO, false, body)
	_box(Vector3(1.0, 0.5, 0.8), Vector3(1.6, size.y * 0.5 + 0.25, 0), mats.metal_dark, Vector3.ZERO, false, body)
	# skids it was dropped in on
	for s in [-1.0, 1.0]:
		_box(Vector3(size.x + 0.3, 0.15, 0.2), Vector3(0, -size.y * 0.5 - 0.08, s * 1.0), mats.metal_dark, Vector3.ZERO, false, body)
	BreachKit.new().module(body, "COMMS" if pos.x>0.0 else "SUPPLY")
	_occupy(Vector2(pos.x, pos.z), Vector2(3.4, 3.4))


func _barrels() -> void:
	_barrels_at([Vector3(-8, 0, 15), Vector3(10.5, 0, 14.5), Vector3(-18, 0, -9), Vector3(17.5, 0, -10),
		Vector3(-1, 0, -21), Vector3(27, 0, 22), Vector3(-20, 0, 30), Vector3(26, 0, -14), Vector3(-30, 0, -14)])


# ---------------------------------------------------------------- landmarks

# The campaign powers down this one mesh. The cage is independent.
func _heart(center: Vector3, scale_v: float) -> MeshInstance3D:
	var reactor_parts := Reactor.new()
	var core := _deco_mesh(reactor_parts.heart(), mats.core, center, Vector3.ONE*2.5*scale_v, Vector3.ZERO, null, false)
	var cage := reactor_parts.ring()
	for k in 2:
		_deco_mesh(cage, mats.brood, center, Vector3.ONE*scale_v, Vector3(0.5+k*0.9,k*1.3,0.3-k*0.5))
	return core


## The reactor heart: a sphere of Thorn light held up by six claws in a bowl
## of glowing fluid, with conduits running off to the hull. The alien cache
## grows at its foot.
func _reactor() -> void:
	var c := CORE
	_occupy(Vector2(c.x, c.z), Vector2(8, 8))
	var floor_y := height_at(c.x, c.z)
	# high enough that the near-vertical containment ring clears the bulwark
	# (2.7 m) where it dips over the bowl: rings have no collider
	var core_y := floor_y + 6.3
	var core := _heart(Vector3(c.x,core_y,c.z),1.0)
	_glow_light(core.position, THORN, 1.2, 18.0)
	var claw := Brood.new().spine(true)
	# claws: curve up and in round the core; their lower halves are cover
	for k in 6:
		var a := deg_to_rad(15.0 + k * 60.0)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		_claw(claw, c, floor_y, dir, side, 1.0)
		# conduit off across the deck (half buried)
		var far := c + dir * rng.randf_range(20.0, 30.0) + side * rng.randf_range(-6.0, 6.0)
		var cpts: Array = []
		for s in 9:
			var q := (c + dir * 6.4).lerp(far, s / 8.0)
			q.y = height_at(q.x, q.z) - 0.18
			cpts.append(q)
		_cable(cpts, 0.38, mats.conduit)
	# conduits up to the rib overhead
	for k in 3:
		var from := Vector3(c.x + cos(k * 2.1) * 1.8, core_y + 1.6, c.z + sin(k * 2.1) * 1.8)
		var to := _rib_point(48.0, acos(clampf((c.z + (k - 1) * 4.0) / RIB_A, -1.0, 1.0)), 2.6)
		_hanging_cable(from, to, 4.0 + k * 1.5, 0.28, mats.conduit)
	# Thorn growth spikes on the bowl's rim
	for k in 10:
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(9.0, 12.0)
		p.y = height_at(p.x, p.z)
		var hgt := rng.randf_range(1.0, 2.6)
		_batch(m_quill, mats.brood, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))).scaled_local(Vector3(0.25, hgt, 0.25)), p + Vector3.UP * hgt * 0.4), false)
	var ca := deg_to_rad(165.0)
	var cache_pos := c + Vector3(cos(ca), 0, sin(ca)) * 7.6
	_ammo_cache("alien", Vector3(cache_pos.x, height_at(cache_pos.x, cache_pos.z), cache_pos.z))


## A collapsed bulkhead: a deck section left standing four and a half metres
## up, the fallen bulkhead plate forming a ramp onto it, a second debris ramp,
## and the bulkhead's torn stump behind.
func _bulkhead(d := DECK) -> void:
	var ph := 4.5
	var hx := 6.0
	var hz := 4.5
	_occupy(Vector2(d.x, d.z), Vector2(hx + 1, hz + 1))
	_box(Vector3(hx * 2, 0.5, hz * 2), d + Vector3(0, ph - 0.25, 0), mats.hull)
	for pp in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)]:
		_box(Vector3(1.0, ph - 0.5, 1.0), d + Vector3(pp.x * (hx - 0.7), (ph - 0.5) / 2, pp.y * (hz - 0.7)), mats.hull)
	# low torn parapet on the west edge
	for k in 4:
		var hgt := rng.randf_range(0.6, 1.3)
		_box(Vector3(0.3, hgt, 2.0), d + Vector3(-hx + 0.15, ph + hgt / 2, -hz + 1.2 + k * 2.2), mats.corrode, Vector3(0, 0, rng.randf_range(-0.15, 0.15)))
	# the fallen bulkhead: a ramp up from the south
	_ramp(Vector3(d.x, 0, d.z + hz + 12.0), Vector3(0, 0, -1), 12.0, ph, 6.0, mats.hull)
	_occupy(Vector2(d.x, d.z + hz + 6.0), Vector2(3.5, 6.5))
	var slab_a := Vector3(d.x, -0.55, d.z + hz + 12.4)
	var slab_b := Vector3(d.x, ph - 0.95, d.z + hz + 0.2)
	_batch(m_box, mats.hull, _beam_xf(slab_a, slab_b, Vector3.RIGHT, 6.6, 1.4, 0.0))
	for s in [-1.0, 1.0]:
		var a := Vector3(d.x + s * 3.3, -0.1, d.z + hz + 12.0)
		var b := Vector3(d.x + s * 3.3, ph - 0.1, d.z + hz)
		_batch(m_box, mats.hull, _beam_xf(a, b, Vector3.RIGHT, 0.5, 1.6))
	# ribs across its underside
	for k in 4:
		var f := 0.15 + k * 0.23
		var q := slab_a.lerp(slab_b, f)
		_batch(m_box, mats.corrode, Transform3D(Basis(Vector3.RIGHT, atan2(ph, 12.0)).scaled_local(Vector3(6.8, 1.0, 0.5)), q + Vector3.DOWN * 0.6))
	# debris ramp from the east
	_ramp(Vector3(d.x + hx + 9.0, 0, d.z - 1.5), Vector3(-1, 0, 0), 9.0, ph, 3.5, mats.corrode)
	_occupy(Vector2(d.x + hx + 4.5, d.z - 1.5), Vector2(5, 2.5))
	# the bulkhead stump behind: a wall with a torn doorway under the deck
	var wz := d.z - hz - 0.8
	var bw := 17.0
	for s in [-1.0, 1.0]:
		_box(Vector3((bw - 5.0) / 2, 11.0, 1.2), Vector3(d.x + s * (2.5 + (bw - 5.0) / 4), 5.5, wz), mats.hull)
	_box(Vector3(5.0, 6.5, 1.2), Vector3(d.x, 4.0 + 6.5 / 2, wz), mats.hull)
	# jagged top
	for k in 6:
		var x := d.x - bw / 2 + 1.5 + k * 2.8
		var hgt := rng.randf_range(1.5, 4.5)
		_batch(m_box, mats.corrode, Transform3D(Basis.from_euler(Vector3(0, 0, rng.randf_range(-0.35, 0.35))).scaled_local(Vector3(rng.randf_range(1.2, 2.4), hgt, 1.0)), Vector3(x, 11.0 + hgt * 0.4, wz)))
	# frame round the doorway
	for s in [-1.0, 1.0]:
		_batch(m_box, mats.hull, Transform3D(Basis().scaled(Vector3(0.6, 4.2, 1.6)), Vector3(d.x + s * 2.7, 2.1, wz)))
	_occupy(Vector2(d.x, wz), Vector2(bw / 2, 1.5))
	# Thorn growth creeping over the deck edge
	_hanging_cable(d + Vector3(-hx, ph, -2), d + Vector3(-hx + 2.0, ph - 0.2, hz), 2.0, 0.22, mats.conduit)
	_hanging_cable(d + Vector3(hx - 1.0, ph, -hz), d + Vector3(hx - 1.0, 0.0, -hz - 3.0), 1.0, 0.25, mats.conduit)
	# Thorn light spilling through the doorway
	_glow_light(Vector3(d.x, 2.0, wz - 2.5), THORN, 1.4, 12.0)


## Keep the original two solid segments under each claw. Place the whole
## shell in the same frame, so the luminous grooves run across both joints.
func _claw(mesh: Mesh, c: Vector3, floor_y: float, dir: Vector3, side: Vector3, scale_v: float) -> void:
	var pts: Array = []
	for j in 3:
		var f := j / 6.0
		pts.append(c + dir * (6.2 - 3.4 * f * f) * scale_v + Vector3.UP * (floor_y - 0.6 + f * 8.6 * scale_v))
	for j in 2:
		var w := lerpf(1.1, 0.45, j / 6.0) * scale_v
		var root := _solid_beam(pts[j], pts[j+1], side, w, w * 1.2, mats.chitin)
		root.get_child(1).visible = false
	var frame := Basis(dir, Vector3.UP, side).scaled_local(Vector3.ONE * scale_v)
	_batch(mesh, mats.brood, Transform3D(frame, c + Vector3.UP * (floor_y - 0.6)))


## The hatchery: egg pods clustered round pools of glowing fluid, spines
## arching over the main pool, spores drifting up.
func _hatchery(c := HATCH) -> void:
	_occupy(Vector2(c.x, c.z), Vector2(9, 9))
	var pod_parts := Brood.new()
	var pod := pod_parts.pod()
	var mature := pod_parts.pod(false, true)
	var young := pod_parts.pod(true)
	var spine := pod_parts.spine(false)
	# big pods are cover
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 300:
		tries += 1
		var pl: Array = pools[rng.randi_range(0, 3)]
		var pc: Vector2 = pl[0]
		var a := rng.randf() * TAU
		var p2 := pc + Vector2(cos(a), sin(a)) * (float(pl[1]) * rng.randf_range(0.85, 1.25))
		var near := false
		for sp in spawn_points:
			if Vector2(sp.x, sp.z).distance_to(p2) < 9.0:
				near = true
		if near or _mask_at(path_mask, p2.x, p2.y) > 0.5:
			continue
		placed += 1
		var s := rng.randf_range(0.8, 1.3)
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"deck")
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.85 * s
		sh.height = 2.6 * s
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p2.x, height_at(p2.x, p2.y) + 0.9 * s, p2.y)
		body.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
		nav_region.add_child(body)
		_deco_mesh(mature if s > 1.046 else pod, mats.brood, Vector3.ZERO, Vector3.ONE * s, Vector3.ZERO, body)
		# smaller pods round its foot
		for k in rng.randi_range(2, 4):
			var b := rng.randf() * TAU
			var q := p2 + Vector2(cos(b), sin(b)) * rng.randf_range(1.0, 1.8) * s
			var qs := rng.randf_range(0.3, 0.6)
			var rot := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, 0))
			var pos := Vector3(q.x, height_at(q.x, q.y) + qs * 0.5, q.y)
			_batch(young, mats.brood, Transform3D(rot.scaled_local(Vector3.ONE * qs), pos))
	# spines arching over the main pool
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var pts: Array = []
		for s in 2:
			var f := s / 7.0
			pts.append(c + dir * (7.5 - 6.0 * f) + Vector3.UP * (sin(f * PI * 0.62) * 7.5 - 0.4))
		var root := _solid_beam(pts[0], pts[1], side, 0.8, 0.8, mats.chitin)
		root.get_child(1).visible = false
		_batch(spine, mats.brood, Transform3D(Basis(dir, Vector3.UP, side), c + Vector3.DOWN * 0.4))
	# spores rising off the pools
	var sp := CPUParticles3D.new()
	sp.amount = 48
	sp.lifetime = 9.0
	sp.preprocess = 9.0
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sp.emission_box_extents = Vector3(7, 0.3, 7)
	sp.direction = Vector3.UP
	sp.spread = 25.0
	sp.initial_velocity_min = 0.3
	sp.initial_velocity_max = 0.8
	sp.gravity = Vector3(0.05, 0.02, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 6
	sm.rings = 3
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = brood_spores
	sm.material = smat
	sp.mesh = sm
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.4
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.position = Vector3(c.x, height_at(c.x, c.z) + 0.3, c.z)
	deco.add_child(sp)
	_glow_light(Vector3(c.x, height_at(c.x, c.z) + 2.5, c.z), brood_light, 1.5, 15.0)


## The dropship that flew the base in, nose-down where it overshot the
## landing zone, still burning. Supplies spilled out of its rear ramp.
func _dropship(base := DROP) -> void:
	_occupy(Vector2(base.x, base.z), Vector2(10, 9))
	var yaw := 0.9
	var b := Basis(Vector3.UP, yaw)
	deck_skin.set_shader_parameter("impact", Vector4(base.x, base.z, b.z.x, b.z.z))
	var fuselage := _box(Vector3(5.0, 3.4, 12.0), base + b * Vector3(0, 1.1, 0), mats.olive, Vector3(0.16, yaw, -0.08))
	var cockpit := _box(Vector3(4.0, 2.6, 3.5), base + b * Vector3(0.3, 0.4, 7.0), mats.metal_dark, Vector3(0.42, yaw, -0.12))
	var wing := _box(Vector3(11.0, 0.35, 3.0), base + b * Vector3(-4.5, 1.9, -1.0), mats.olive, Vector3(0, yaw, -0.28))
	var stump := _box(Vector3(3.0, 0.3, 2.4), base + b * Vector3(5.5, 0.6, -0.5), mats.metal_dark, Vector3(0.2, yaw + 0.5, 0.5))
	var engines: Array[Transform3D] = []
	for s in [-1.0, 1.0]:
		var engine := _cyl(0.9, 2.8, base + b * Vector3(s * 1.9, 2.2, -6.5), mats.metal, true, Vector3(PI / 2 + 0.16, yaw, 0))
		engines.append(engine.transform)
	Salvage.new().wreck(deco, fuselage, cockpit, wing, stump, engines, true)
	# rear ramp down, crates spilled out of it
	_deco_mesh(m_box, mats.grate, base + b * Vector3(0, 0.35, -7.6), Vector3(3.6, 0.15, 3.2), Vector3(0.35, yaw, 0))
	for k in 4:
		var p := base + b * Vector3(rng.randf_range(-3.0, 3.0), 0, rng.randf_range(-12.0, -9.5))
		_box(Vector3(1.2, 1.2, 1.2), Vector3(p.x, height_at(p.x, p.z) + 0.6, p.z), mats.crate, Vector3(0, rng.randf() * TAU, rng.randf_range(-0.1, 0.1)))
	for i in 7:
		var dp := base + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-8, 8))
		if absf(dp.x - base.x) < 4 and absf(dp.z - base.z) < 6:
			continue
		var ds := Vector3(rng.randf_range(0.6, 2.0), rng.randf_range(0.3, 1.0), rng.randf_range(0.6, 2.2))
		dp.y = height_at(dp.x, dp.z)
		_box(ds, dp + Vector3.UP * ds.y * 0.3, mats.metal_dark, Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
	_wreck_fire(base + b * Vector3(0.0, 3.0, -5.5))


## Ribs that fell in the crash, lying across the deck as long curved cover.
func _fallen_ribs(ribs: Array = FALLEN_RIBS) -> void:
	for f in ribs:
		var c: Vector3 = f[0]
		var r: float = f[1]
		var a0: float = f[2]
		_occupy(Vector2(c.x, c.z), Vector2(r * 0.6, r * 0.6))
		var prev := Vector3.ZERO
		for k in 7:
			var a := a0 + k * 0.24
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			p.y = height_at(p.x, p.z) + 0.6 + sin(k / 6.0 * PI) * 0.5
			if k > 0 and k != 4:
				_solid_beam(prev, p, Vector3.UP, 1.5, 1.4, mats.hull)
			prev = p


# ---------------------------------------------------------------- cover & detail

## Render both faces on the body. Its original box still owns bullets,
## navigation and cover. The reinforced edge is part of the mesh.
func _shard(pos: Vector3, size: Vector3, rot: Vector3, index: int) -> void:
	var body := _box(size, pos, mats.brood, rot)
	var plate: MeshInstance3D = body.get_child(1)
	plate.scale = size / Splinter.SIZE
	plate.mesh = m_splinters[index % m_splinters.size()]


## Broken hull plates standing up out of the deck: tall cover in the open.
func _shards() -> void:
	var placed := 0
	var tries := 0
	while placed < 9 and tries < 500:
		tries += 1
		var p := Vector2(rng.randf_range(-52, 52), rng.randf_range(-52, 52))
		if p.distance_to(Vector2(BASE.x, BASE.z)) < 30.0 or not _is_free(p, 4.0) or _mask_at(path_mask, p.x, p.y) > 0.3 or _mask_at(wet_mask, p.x, p.y) > 0.2:
			continue
		placed += 1
		var hgt := rng.randf_range(3.5, 6.5)
		var w := rng.randf_range(2.5, 4.0)
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(-0.25, 0.25)
		var y := height_at(p.x, p.y)
		_shard(Vector3(p.x, y + hgt * 0.42, p.y), Vector3(w, hgt, 0.5), Vector3(0, yaw, tilt), placed)
		_occupy(p, Vector2(w * 0.6, w * 0.6))


## Chitin growths: knobbly mounds, some sprouting Thorn spikes.
func _growths() -> void:
	var placed := 0
	var tries := 0
	while placed < 26 and tries < 800:
		tries += 1
		var p := Vector2(rng.randf_range(-55, 55), rng.randf_range(-55, 55))
		if p.distance_to(Vector2(BASE.x, BASE.z)) < 27.0 or not _is_free(p, 2.0) or _mask_at(path_mask, p.x, p.y) > 0.5:
			continue
		placed += 1
		var s := rng.randf_range(0.8, 2.0)
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"stone")
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.15, p.y)
		nav_region.add_child(body)
		for k in 3:
			var o := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, 0.4), rng.randf_range(-0.5, 0.5)) * s
			_batch(m_knuckle, mats.brood, Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, 0)).scaled_local(Vector3(s * 1.0, s * 0.75, s * 0.9) * (1.0 - k * 0.2)), body.position + o))
		if rng.randf() < 0.5:
			for k in rng.randi_range(1, 3):
				var hgt := rng.randf_range(1.0, 2.2) * s
				var o := Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)) * s
				_batch(m_quill, mats.brood, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))).scaled_local(Vector3(0.18, hgt, 0.18) * s), body.position + o + Vector3.UP * (s * 0.4 + hgt * 0.4)), false)
		_occupy(p, Vector2(s, s))


## Batched small detail: hull debris, wall-foot scree, vein nodes and spores.
func _scatter() -> void:
	# debris along the foot of the hull walls
	for i in 180:
		var t := rng.randf_range(-HALF, HALF)
		var d := HALF - rng.randf_range(-0.5, 3.0)
		var p := [Vector2(t, d), Vector2(t, -d), Vector2(d, t), Vector2(-d, t)][i % 4] as Vector2
		var near := false
		for sp in spawn_points:
			if Vector2(sp.x, sp.z).distance_to(p) < 9.0:
				near = true
		if near:
			continue
		var s := Vector3(rng.randf_range(0.5, 2.2), rng.randf_range(0.2, 0.9), rng.randf_range(0.4, 1.6))
		var mat: Material = mats.hull if rng.randf() < 0.6 else mats.corrode
		_batch(m_box, mat, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled_local(s), Vector3(p.x, height_at(p.x, p.y) + s.y * 0.2, p.y)))
	# small debris across the deck
	for i in 140:
		var p := Vector2(rng.randf_range(-57, 57), rng.randf_range(-57, 57))
		if p.distance_to(Vector2(BASE.x, BASE.z)) < 24.0 or not _is_free(p, 0.5):
			continue
		var s := Vector3(rng.randf_range(0.2, 0.8), rng.randf_range(0.05, 0.25), rng.randf_range(0.2, 0.7))
		_batch(m_box, mats.hull if rng.randf() < 0.5 else mats.corrode, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))).scaled_local(s), Vector3(p.x, height_at(p.x, p.y) + s.y * 0.3, p.y)), false)
	# glowing vein nodes: clustered blisters on the deck
	for i in 40:
		var cpos := Vector2(rng.randf_range(-55, 55), rng.randf_range(-55, 55))
		if cpos.distance_to(Vector2(BASE.x, BASE.z)) < 28.0 or not _is_free(cpos, 1.0):
			continue
		for k in rng.randi_range(3, 7):
			var p := cpos + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			var s := rng.randf_range(0.12, 0.3)
			_batch(m_blister, mats.brood, Transform3D(Basis().scaled(Vector3(s, s * 0.6, s)), Vector3(p.x, height_at(p.x, p.y) + s * 0.1, p.y)), false)
	# spores hanging in the air round the hatchery and the reactor
	var spore_mesh := SphereMesh.new()
	spore_mesh.radius = 1.0
	spore_mesh.height = 2.0
	spore_mesh.radial_segments = 6
	spore_mesh.rings = 3
	for centre in [HATCH, CORE, Vector3(-10, 0, 36), Vector3(40, 0, 0), Vector3(-40, 0, -6)]:
		for k in 45:
			var p: Vector3 = centre + Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12))
			p.y = height_at(p.x, p.z) + rng.randf_range(0.5, 7.0)
			var s := rng.randf_range(0.03, 0.07)
			_batch(spore_mesh, mats.spore, Transform3D(Basis().scaled(Vector3.ONE * s), p), false)
