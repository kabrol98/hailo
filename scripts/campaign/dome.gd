extends StaticBody3D
## The Shield Dome gadget (design doc "Catalogue": blocks projectiles for 6 s;
## gadgets.gd places it on the player and runs the cooldown).
##
## A sphere on its own physics layer (projectile.gd DOME_LAYER). Enemy bolts,
## mortars, lancer beams and the Brood Mother's spit (ENEMY_FIRE_MASK) stop on
## it, and so does blast damage (effects.gd explode's line of sight).
## Nothing else collides with that layer: the player's shots, grenades and
## movement, and enemies walking in, all pass through. A ray that starts
## inside a shape doesn't hit it, so fire from inside the dome gets out.

const ProjectileScript = preload("res://scripts/projectile.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

const RADIUS := 3.6
const LIFE := 6.0
const COLOR := Color(0.35, 0.75, 1.0)

var life := LIFE
var blocked := 0
var _mat: StandardMaterial3D
var _flash := 0.0
var _mesh: MeshInstance3D


func _ready() -> void:
	add_to_group("shield_dome")
	collision_layer = ProjectileScript.DOME_LAYER
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = RADIUS
	cs.shape = sh
	add_child(cs)
	var sm := SphereMesh.new()
	sm.radius = RADIUS
	sm.height = RADIUS
	sm.is_hemisphere = true
	sm.radial_segments = 40
	sm.rings = 14
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.no_depth_test = false
	_mat.albedo_color = Color(COLOR.r, COLOR.g, COLOR.b, 0.16)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = sm
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	# a bright ring where it meets the ground
	var tm := TorusMesh.new()
	tm.inner_radius = RADIUS - 0.06
	tm.outer_radius = RADIUS + 0.06
	tm.rings = 48
	var ring := MeshInstance3D.new()
	ring.mesh = tm
	ring.material_override = Effects.glow_mat(COLOR, 3.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.05
	add_child(ring)
	var l := OmniLight3D.new()
	l.light_color = COLOR
	l.light_energy = 1.2
	l.omni_range = RADIUS * 2.0
	l.position.y = 1.5
	add_child(l)
	_mesh.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_mesh, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play_at(self, "shield_charge", global_position + Vector3.UP, 2.0, 0.8)


func is_alive() -> bool:
	return life > 0.0


## An enemy shot landed on the dome: it flashes there and soaks it up.
func take_damage(_amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	blocked += 1
	_flash = 0.15
	if hit_pos is Vector3:
		Effects.burst(self, hit_pos, ((hit_pos as Vector3) - global_position).normalized(), COLOR, 8, 4.0, 0.3, 0.05)
	Sfx.play_at(self, "shield_hit", hit_pos if hit_pos is Vector3 else global_position, -4.0)
	return ""


func _physics_process(delta: float) -> void:
	life -= delta
	_flash = maxf(_flash - delta, 0.0)
	var fade := clampf(life / 0.5, 0.0, 1.0)
	# flickers in its last second so the player knows it's going
	var flick := 1.0 if life > 1.0 else (0.5 + 0.5 * absf(sin(life * 30.0)))
	_mat.albedo_color.a = (0.16 + _flash * 2.0) * fade * flick
	if life <= 0.0:
		Sfx.play_at(self, "shield_break", global_position + Vector3.UP, -4.0, 1.2)
		queue_free()
