extends "res://scripts/cutscene/scene.gd"
## The Brood Mother wakes curled round Command's crate, and covers it before
## she looks at you. Her own collapse, run backwards, is how she gets up.

const LINES := []

var boss: Node3D
var _anim: AnimationPlayer
var _eyes: StandardMaterial3D


func _build() -> void:
	length = 9.5
	var c: Vector3 = boss.global_position
	var fwd := -boss.global_basis.z
	var side := boss.global_basis.x
	fade_to(1.0, 0.0, 0.01)
	fade_to(0.0, 0.05, 1.0)
	fade_to(1.0, 9.0, 9.4)
	if boss._art:
		boss._visual.process_mode = Node.PROCESS_MODE_ALWAYS
		_anim = boss._art.player
		_eyes = boss._art.eyes
		_eyes.emission_energy_multiplier = 0.0
		_anim.play("Death")
		_anim.speed_scale = 0.0
		_anim.seek(_anim.current_animation_length, true)
	# the clearing, and a shape in it
	shot(0.0, 3.4, [c + fwd * 17.0 + side * 6.0 + Vector3.UP * 1.6, c + Vector3.UP * 1.4, 42.0],
		[c + fwd * 13.0 + side * 5.0 + Vector3.UP * 1.5, c + Vector3.UP * 1.3, 40.0])
	# the eye
	var head := c + fwd * 3.2 + Vector3.UP * 1.1
	shot(3.4, 5.6, [head + fwd * 3.4 + side * 2.6 + Vector3.UP * 0.5, head, 34.0],
		[head + fwd * 3.0 + side * 2.2 + Vector3.UP * 0.5, head + Vector3.UP * 0.1, 30.0])
	# up, over you
	shot(5.6, 9.5, [c + fwd * 10.5 + side * 2.0 + Vector3.UP * 0.7, c + Vector3.UP * 2.2, 52.0],
		[c + fwd * 11.5 + side * 1.0 + Vector3.UP * 0.8, c + Vector3.UP * 3.4, 56.0])
	at(0.3, func(): sound("thorn/brood_mother_idle", 2.0, 0.7))
	at(4.0, func(): sound("thorn/brood_mother_move", 0.0, 0.8))
	at(5.6, _rise)
	at(7.4, func():
		sound("brood_mother", 4.0, 0.6)
		shake = 1.4)


func _rise() -> void:
	if _anim != null:
		_anim.speed_scale = 1.0
		_anim.play_backwards("Death")


func _step(_dt: float) -> void:
	if _eyes != null:
		_eyes.emission_energy_multiplier = 5.0 * smoothstep(3.9, 4.5, t)


func _restore() -> void:
	if boss._art:
		_anim.speed_scale = 1.0
		boss._visual.process_mode = Node.PROCESS_MODE_INHERIT
		_eyes.emission_energy_multiplier = 2.5
		_anim.play("Idle", 0.0)
