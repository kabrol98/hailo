extends Node
## The campaign's day/night clock (design doc "The clock"): a 40-minute day,
## t in 0..1. Day 0-0.5 (20 min), dusk 0.5-0.6 (4 min), night 0.6-0.9
## (12 min), dawn 0.9-1.0 (4 min). It drives the atmosphere blend
## (atmosphere.apply_clock) and the enemies' night sight, pauses with the
## game (it lives in the pausable world) and keeps running during fights.
##
## --clock=<0..1> sets the starting time, --clock-scale=<n> speeds it up.

signal phase_changed(phase: String)

const EnemyScript = preload("res://scripts/enemy.gd")

const DAY_LENGTH := 2400.0
const PHASES := [[0.0, "day"], [0.5, "dusk"], [0.6, "night"], [0.9, "dawn"]]
## Where a new campaign starts: mid-morning.
const START := 0.12

var t := START
var speed := 1.0
var atmosphere: Node
var phase := ""
## Days completed since the campaign started.
var day := 0
var _apply_t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clock="):
			t = fposmod(float(a.get_slice("=", 1)), 1.0)
		elif a.begins_with("--clock-scale="):
			speed = maxf(float(a.get_slice("=", 1)), 0.0)
	_update(true)


func set_time(v: float) -> void:
	t = fposmod(v, 1.0)
	_update(true)


func _process(delta: float) -> void:
	var nt := t + delta * speed / DAY_LENGTH
	if nt >= 1.0:
		day += 1
	t = fposmod(nt, 1.0)
	_apply_t -= delta
	_update(_apply_t <= 0.0)


func _update(apply_atmosphere: bool) -> void:
	var p := phase_at(t)
	if p != phase:
		phase = p
		EnemyScript.night = p == "night"
		phase_changed.emit(p)
	if apply_atmosphere and atmosphere != null:
		_apply_t = 0.5
		atmosphere.apply_clock(t)


static func phase_at(v: float) -> String:
	var p := "day"
	for ph in PHASES:
		if v >= float(ph[0]):
			p = ph[1]
	return p


## Seconds of game time until the next phase begins, and its name.
func next_phase() -> Array:
	for i in PHASES.size():
		var start := float(PHASES[i][0])
		if start > t:
			return [(start - t) * DAY_LENGTH, PHASES[i][1]]
	return [(1.0 - t) * DAY_LENGTH, PHASES[0][1]]


func is_dark() -> bool:
	return phase == "night"


## "DAY · dusk in 14 min"
func text() -> String:
	var n := next_phase()
	var secs: float = n[0]
	var left := "%d min" % ceili(secs / 60.0) if secs >= 60.0 else "%d s" % ceili(secs)
	return "%s · %s in %s" % [phase.to_upper(), n[1], left]
