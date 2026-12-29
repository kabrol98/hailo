## Shared appearance of the six Thorn. The controller and all damage rules live in Enemy.
extends "res://scripts/enemy.gd"

const Discharge = preload("res://scripts/shearjaw/discharge.gd")
const Ejection = preload("res://scripts/shearjaw/ejection.gd")
const Levels = preload("res://scripts/levels.gd")
const Ordnance = preload("res://scripts/thorn/ordnance.gd")

## Put hit feedback and elite markings in the opaque pass. A transparent
## overlay would redraw every skinned surface, even between hits.
const HIDE := """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform float moon;
uniform float open_sky = 0.0;
uniform float patina = 0.0;
uniform float tone = 1.0;
uniform float pulse_speed = 2.3;
uniform float flash = 0.0;
uniform float glow_amount = 1.0;
uniform vec3 contact;
uniform vec3 glow = vec3(0.0);
// The rigs face +X. Light the flared plates and outboard fins on the
// posed mesh, leaving the eye, gun and lower limbs in shadow.
uniform vec3 signal_light = vec3(0.0);
varying float spread;
void vertex() {
	spread = smoothstep(0.24, 0.55, abs(VERTEX.z)) * smoothstep(0.55, 0.86, VERTEX.y);
}
void fragment() {
	vec3 hide = texture(pigment, UV).rgb;
	vec3 packed = texture(orm, UV).rgb;
	float keratin = smoothstep(0.005, 0.048, hide.g-hide.r);
	ALBEDO = hide * (tone + keratin * patina * vec3(0.55, 0.18, -0.48));
	AO = packed.r;
	ROUGHNESS = packed.g;
	METALLIC = packed.b;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	float tissue = (1.0-keratin) * (1.0-METALLIC);
	BACKLIGHT = vec3(0.065,0.027,0.015) * tissue * packed.r;
	// Damp skin and the worn edges of the scutes catch a second, finer
	// highlight. Keep dry cavities and the moving parts free of the film.
	CLEARCOAT = (1.0 - smoothstep(0.34, 0.61, ROUGHNESS)) * (1.0-METALLIC) * 0.26 * packed.r;
	CLEARCOAT_ROUGHNESS = 0.34;
	float up = clamp(dot(NORMAL,VIEW_MATRIX[1].xyz)*0.5+0.5, 0.0, 1.0);
	float rim = 1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	float edge = rim * rim * rim;
	// Let the cooler side of the silhouette survive fog and mip filtering.
	float distance_fade = smoothstep(2.7, 14.0, length(VERTEX));
	vec3 sky = vec3(0.054, 0.094, 0.154) * (0.42 + up + edge*(3.1+distance_fade));
	EMISSION = moon * sky * packed.r * (1.0 + 0.85*distance_fade)
		* (hide + vec3(0.032,0.056,0.086)*edge);
	// At dusk the low sun paints hide, bark and loam the same orange. The sky
	// overhead is still blue. Lay it along what is turned up to it: crest, fins
	// and shoulders. Scutes mirror it; soft hide only cools, or the hands turn
	// pale. Flanks and undersides keep the light of the ground, so the edge
	// never closes into an outline. It picks out a run-in and single bodies in
	// a crowd, and thins out close up. The attack cue is separate.
	// Zero by day (moon 0), at night (moon 1) and where open_sky is off.
	float dusk = moon * (1.0 - moon) * open_sky;
	if (dusk > 0.0) {
		float crown = smoothstep(0.5, 0.94, up) * (0.36 + 0.64 * rim) * packed.r;
		float reach = mix(0.35, 1.0, smoothstep(2.0, 8.0, length(VERTEX)));
		vec3 overhead = mix(vec3(0.017, 0.029, 0.051) + hide * vec3(0.5, 0.8, 1.5),
			vec3(0.055, 0.095, 0.17) + hide * vec3(0.3, 0.6, 1.0), keratin);
		EMISSION += 2.22 * dusk * crown * reach * overhead;
	}
	EMISSION += signal_light * spread * packed.r * (0.16 + 0.30 * keratin + 0.76 * rim * rim);
	// Elite scutes carry a gold edge and the hide's creases catch the light.
	EMISSION += glow * glow_amount * (1.0 + 0.15 * sin(TIME * pulse_speed)) * (keratin * (0.24 + 1.7 * rim * rim)
		+ 0.8 * smoothstep(0.21, 0.65, 1.0 - packed.r));
	if (flash > 0.0) {
		vec3 world_point = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float hit = 1.0 - smoothstep(0.09, 0.65, distance(world_point, contact));
		EMISSION += vec3(1.0, 0.31, 0.08) * flash * glow_amount * (0.02 + 0.27 * rim * rim + 0.36 * hit * hit);
	}
}
"""

const MOON := {"night": 1.0, "dusk": 0.28}
## Levels where the ground turns the colour of the hide at dusk. On snow and
## paving it already stands out, and a pale crest would sink towards the floor.
const WARM_DUSK := ["jungle", "desert"]
## Seconds to cross from one time of day to the next on the campaign clock.
const SKY_EASE := 3.0
static var _shader: Shader

## Bot runs without a display: a calm enemy's pose is work nobody sees and
## nothing reads (the skeleton only matters to a shot's muzzle), and it was
## 40% of a campaign run's CPU. --seen keeps it all going.
static var _unwatched := DisplayServer.get_name() == "headless" \
		and OS.get_cmdline_user_args().has("--autotest") and not OS.get_cmdline_user_args().has("--seen")
var _posing := true

var asset: PackedScene
var body: MeshInstance3D
var near_mesh: Mesh
var range_mesh: Mesh
var tod := "day"
var _sky_ease: Tween
var charge: StandardMaterial3D
var discharge: Discharge
var shot_age := 1.0
var mounted: MeshInstance3D  # the gun it carries; null when that is part of its own mesh
var released := false
var spent: Ejection
var sounds: Dictionary
var emitted := {}


static func coat_skin(creature: Node3D, time_of_day: String) -> MeshInstance3D:
	var part: MeshInstance3D = creature.find_children("*", "MeshInstance3D", true, false)[0]
	var original: StandardMaterial3D = part.mesh.surface_get_material(0)
	var coat := ShaderMaterial.new()
	if not _shader:
		_shader = Shader.new()
		_shader.code = HIDE
	coat.shader = _shader
	coat.set_shader_parameter("pigment", original.albedo_texture)
	coat.set_shader_parameter("normal_map", original.normal_texture)
	coat.set_shader_parameter("orm", original.roughness_texture)
	coat.set_shader_parameter("moon", MOON.get(time_of_day, 0.0))
	coat.set_shader_parameter("open_sky", 1.0 if Levels.current in WARM_DUSK else 0.0)
	part.set_surface_override_material(0, coat)
	# Release instance overrides while the underlying material RIDs are
	# still live. The dummy renderer also queries them during teardown.
	part.tree_exiting.connect(func() -> void:
		for index in part.mesh.get_surface_count():
			part.set_surface_override_material(index, null)
	)
	return part


## The campaign clock names the next time of day halfway through the change of
## light. Ease the skin across, so no one's shoulders switch on in view. Left
## running, that clock passes through dusk. The settings and a wait at an
## outpost can jump between night and day, sky and all: easing there would
## light the dusk term in full daylight.
## Returns the running tween, to pass back in at the next change.
static func cross_light(host: Node, coat: ShaderMaterial, from: String, to: String, running: Tween) -> Tween:
	if running:
		running.kill()
	var moon: float = MOON.get(to, 0.0)
	if not "dusk" in [from, to]:
		coat.set_shader_parameter("moon", moon)
		return null
	running = host.create_tween()
	running.tween_property(coat, "shader_parameter/moon", moon, SKY_EASE)
	return running


## Untyped: a freed node fails a typed parameter before the check below runs.
func follow_sky(sky) -> void:
	if not is_instance_valid(sky) or sky.tod == tod:
		return
	_sky_ease = cross_light(self, skin_mat, tod, sky.tod, _sky_ease)
	tod = sky.tod


func install_skin(creature: Node3D, part: MeshInstance3D) -> void:
	body = part
	near_mesh = part.mesh
	range_mesh = creature.get_meta("range_mesh")
	body.lod_bias = 0.27
	install_shadow(creature, part)


static func install_shadow(creature: Node3D, part: MeshInstance3D) -> void:
	# The untextured silhouette follows the same skeleton, including
	# recoil, foot contacts and the release of the shoulder gun.
	var caster := MeshInstance3D.new()
	caster.name = "Shadow"
	caster.transform = part.transform
	caster.mesh = creature.get_meta("shadow_mesh")
	caster.skeleton = part.skeleton
	caster.skin = part.skin
	caster.lod_bias = part.lod_bias
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	part.get_parent().add_child(caster)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _mount_gun() -> void:
	if weapon_id != "":
		mounted = Ordnance.mount(model.root, weapon_id, Weapons.standard(type))
		_work_gun()


## 0..1 while a gun other than its standard one is about to go off: how far
## through its telegraph it is.
func _wind() -> float:
	return 1.0 - wind_t / wind_time if wind_t > 0.0 else 0.0


## The same light as the cell of its own gun: brighter up to the shot.
func _work_gun() -> void:
	if mounted:
		Ordnance.work(mounted, weapon_id, charge.emission_energy_multiplier, 0.0, shot_age)
		Ordnance.recoil(mounted, mounted.get_instance_shader_parameter("recoil"))


## Where the flash of a shot goes: the mouth of the gun one can see. The shot
## itself leaves from gun_muzzle, on the slide of the gun that is folded away.
func _flash_point() -> Node3D:
	return mounted.get_node("Mouth") if mounted else gun_muzzle


## True while an unwatched enemy can go without its pose: calm, on its feet and
## not in the middle of an action. Pauses its players and skeleton passes.
func _skip_pose() -> bool:
	if not _unwatched:
		return false
	var idle: bool = awareness != "combat" and stun_t <= 0.0 and anim_lock <= 0.0 and not leaping and not _alarm_run
	if idle == _posing:
		_posing = not idle
		for c in model.root.get_children():
			if c is AnimationPlayer:
				c.active = _posing
		var rig: Node = model.root.find_children("*", "Skeleton3D", true, false)[0]
		for c in rig.get_children():
			if c is SkeletonModifier3D:
				c.active = _posing
				c.set_physics_process(_posing)
	return idle


## A second vertex buffer keeps GPU skinning proportional to screen size.
## Both meshes share materials, bind order and overlapping index LODs.
## Hysteresis prevents swapping every tick near the transition or on zoom.
func update_mesh(distance_sq: float) -> void:
	if not range_mesh:
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var pixels := get_viewport().get_visible_rect().size.y
	# The coarser body starts at about 5 cm object-space error. Delay the
	# handoff for the finer threshold and keep arm's-length detail in small windows.
	var threshold := 156.0 if get_viewport().mesh_lod_threshold <= 1.0 else 222.0
	var cut := maxf(3.0, maxf(1.0, height / 1.85) * pixels / (threshold * tan(deg_to_rad(camera.fov * 0.5))))
	if minion:
		cut *= SPLIT_SCALE
	if body.mesh == near_mesh and distance_sq > cut * cut:
		body.mesh = range_mesh
	elif body.mesh == range_mesh and distance_sq < 0.8 * cut * cut:
		body.mesh = near_mesh


## Spatial transient effects share a short audible radius and a per-sound cap.
func _foley(key: String, at: Vector3, gain: float, pitch := 1.0) -> void:
	if not sounds.has(key) or DisplayServer.get_name() == "headless":
		return
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(at) > 39.0 * 39.0:
		return
	var group := "thorn_foley_" + key
	if get_tree().get_node_count_in_group(group) >= 4:
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = sounds[key]
	sound.bus = "Effects"
	sound.add_to_group("game_audio")
	sound.add_to_group(group)
	sound.volume_db = gain
	sound.pitch_scale = pitch
	sound.unit_size = 4.5
	sound.max_db = -6.0
	sound.max_distance = 39
	sound.finished.connect(sound.queue_free)
	get_parent().add_child(sound)
	sound.global_position = at
	sound.play()
	emitted[key] = true
