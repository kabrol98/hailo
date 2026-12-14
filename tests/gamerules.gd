extends Node
## Game-rules test: wave composition, the difficulty table, the ammo-cache
## refill rule and best-score persistence, checked against the README
## ("How it plays", "Ammo caches", "Difficulty", "Enemies"). Run headless:
##   godot --headless -- --test=gamerules
## Prints PASS / FAIL per check, then "GAMERULES DONE: N failure(s)", and
## exits with the number of failures.
##
## Everything goes through the game's own code: waves.gd builds the waves,
## enemies and caches are set up at each difficulty, the player takes the
## cache refills, and runs end through the real death / window-close /
## leave-to-menu paths. The persistence part reloads the scene (leaving a run
## and deploying another level both do), so this node moves itself to the
## root first and picks up the new main scene after each reload.
##
## It writes user:// (best scores, settings). tools/test.sh gives every Godot
## process a throwaway HOME, and the files that were there before are put back
## at the end anyway.

const WavesScript = preload("res://scripts/waves.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const AmmoCache = preload("res://scripts/ammo_cache.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const Levels = preload("res://scripts/levels.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const SaveData = preload("res://scripts/save_data.gd")

## The README "Difficulty" table: what the code is held to. shield_delay is
## seconds, wave_heal health points, the rest multipliers on Normal (heavy: the
## extra bulwarks and lancers after the first of each).
const SPEC := {
	"easy":      {"dmg": 0.6,  "hp": 0.8,  "wave": 0.75, "heavy": 0.75, "refills": 4, "shield_delay": 4.5, "wave_heal": 30},
	"normal":    {"dmg": 1.0,  "hp": 1.0,  "wave": 1.0,  "heavy": 1.0,  "refills": 3, "shield_delay": 4.5, "wave_heal": 30},
	"hard":      {"dmg": 1.4,  "hp": 1.25, "wave": 1.3,  "heavy": 1.15, "refills": 2, "shield_delay": 4.5, "wave_heal": 30},
	"nightmare": {"dmg": 1.75, "hp": 1.5,  "wave": 1.5,  "heavy": 1.3,  "refills": 1, "shield_delay": 6.3, "wave_heal": 15},
}
## README "Difficulty": on Normal a bulwark joins every 3 waves and a lancer
## every 2 after the first of each.
const HEAVY_EVERY := {"bulwark": 3, "lancer": 2}
const TYPES := ["stalker", "trooper", "bulwark", "lancer"]
## README "Enemies": the wave each type first shows up on.
const FIRST_WAVE := {"stalker": 1, "trooper": 1, "bulwark": 3, "lancer": 4}
const WAVES := 30
## A wave bigger than this is a runaway formula, not a design.
const MAX_WAVE_SIZE := 250

var main: Node
var fails := 0
var _orig_diff := ""
var _finished := false
## user:// files this test writes, and what they held before (null: absent)
var _backup := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	_orig_diff = Difficulty.level
	seed(20261207)
	_waves()
	_difficulty()
	_cache_rule()
	_render_scale()
	Difficulty.level = _orig_diff
	await _persistence()
	_finish()


func _render_scale() -> void:
	var high: Dictionary = SettingsScript.PRESETS.high
	var uhd := 3840 * 2160
	_check("High keeps the requested 1080p render scale",
		is_equal_approx(SettingsScript.scale_for(1920 * 1080, high.render_scale, high.pixel_limit), 0.9))
	_check("High limits the 4K buffer to 2304 by 1296",
		is_equal_approx(SettingsScript.scale_for(uhd, high.render_scale, high.pixel_limit), 0.6))
	_check("Unlimited keeps the custom render scale", is_equal_approx(SettingsScript.scale_for(uhd, 0.83, 0), 0.83))
	_check("oversized displays respect the 50 percent floor",
		is_equal_approx(SettingsScript.scale_for(uhd * 4, 1.0, high.pixel_limit), 0.5))


func _finish() -> void:
	if _finished:
		return
	_finished = true
	Difficulty.level = _orig_diff
	print("GAMERULES DONE: %d failure(s)" % fails)
	main.test_finished(fails)
	queue_free()


# ---------------------------------------------------------------- waves

## {type: count} for wave n at the current difficulty.
func _wave(n: int) -> Dictionary:
	var w: Node = WavesScript.new()
	var list: Array = w._composition(n)
	w.free()
	var c := {}
	for t in TYPES:
		c[t] = 0
	for t in list:
		c[t] = int(c.get(t, 0)) + 1
	return c


func _total(c: Dictionary) -> int:
	var s := 0
	for t in c:
		s += int(c[t])
	return s


func _waves() -> void:
	# every 5th wave is a swarm, and the armory + caches restock in the break before it
	var swarm_ok := true
	var restock_ok := true
	for n in range(1, WAVES + 1):
		swarm_ok = swarm_ok and WavesScript.is_swarm(n) == (n % 5 == 0)
		if n > 1:
			restock_ok = restock_ok and WeaponPickup.restocks_before(n) == WavesScript.is_swarm(n)
	_check("every 5th wave is a swarm", swarm_ok)
	_check("armory restocks before exactly the swarm waves", restock_ok)

	var by_diff := {}
	for d in Difficulty.ORDER:
		Difficulty.level = d
		var ws: Array = [{}]   # 1-based
		for n in range(1, WAVES + 1):
			ws.append(_wave(n))
		by_diff[d] = ws
		# known types only, every type from its first wave on and never before
		var bad := ""
		for n in range(1, WAVES + 1):
			var c: Dictionary = ws[n]
			if c.size() != TYPES.size():
				bad = "wave %d: unknown type in %s" % [n, c]
			for t in TYPES:
				if (int(c[t]) > 0) != (n >= int(FIRST_WAVE[t])):
					bad = "wave %d: %d %s" % [n, c[t], t]
			if _total(c) < 1 or _total(c) > MAX_WAVE_SIZE:
				bad = "wave %d: %d enemies" % [n, _total(c)]
		_check("%s: stalkers + troopers from wave 1, bulwarks from 3, lancers from 4, sane sizes (waves 1-%d)" % [d, WAVES],
			bad == "", bad)
		# swarms: twice the stalkers of the waves either side, nothing else doubled
		var sw := ""
		for n in range(5, WAVES, 5):
			var around := (int(ws[n - 1].stalker) + int(ws[n + 1].stalker)) / 2.0
			var r := float(ws[n].stalker) / around
			if r < 1.8 or r > 2.2:
				sw = "wave %d: %d stalkers vs ~%.1f either side" % [n, ws[n].stalker, around]
			if int(ws[n].trooper) > int(ws[n + 1].trooper) or int(ws[n].trooper) < int(ws[n - 1].trooper):
				sw = "wave %d: troopers %d (waves either side %d, %d)" % [n, ws[n].trooper, ws[n - 1].trooper, ws[n + 1].trooper]
		_check("%s: swarm waves have twice the stalkers" % d, sw == "", sw)
		# grows: no type ever shrinks from one ordinary wave to the next, and the
		# total rises over any three (rounding can hold it level for a wave)
		var grow := ""
		var prev: Dictionary = ws[1]
		for n in range(2, WAVES + 1):
			var c: Dictionary = ws[n]
			if WavesScript.is_swarm(n):
				continue
			if n > 3 and not WavesScript.is_swarm(n - 3) and _total(c) <= _total(ws[n - 3]):
				grow = "wave %d: %d enemies, no more than wave %d" % [n, _total(c), n - 3]
			for t in TYPES:
				if int(c[t]) < int(prev[t]):
					grow = "wave %d has fewer %ss than the wave before" % [n, t]
			prev = c
		_check("%s: waves keep growing" % d, grow == "", grow)

	# difficulty scales the wave size (stalkers + troopers) by `wave`, and the
	# bulwarks + lancers after the first of each by `heavy`
	for d in Difficulty.ORDER:
		var base := 0
		var got := 0
		var extra_base := 0
		var extra_got := 0
		var heavy_base := 0
		var heavy_got := 0
		var all_base := 0
		var all_got := 0
		for n in range(1, WAVES + 1):
			var a: Dictionary = by_diff.normal[n]
			var b: Dictionary = by_diff[d][n]
			base += int(a.stalker) + int(a.trooper)
			got += int(b.stalker) + int(b.trooper)
			for t in HEAVY_EVERY:
				extra_base += maxi(0, int(a[t]) - 1)
				extra_got += maxi(0, int(b[t]) - 1)
				heavy_base += int(a[t])
				heavy_got += int(b[t])
			all_base += _total(a)
			all_got += _total(b)
		var ratio := float(got) / float(base)
		var want: float = SPEC[d].wave
		_check("%s waves are %d%% of Normal" % [d, int(round(want * 100))], absf(ratio - want) < 0.03,
			"%.3f (%d vs %d stalkers + troopers over waves 1-%d)" % [ratio, got, base, WAVES])
		# the extras round down, so a pace under 1 lands a little below it
		var hratio := float(extra_got) / float(extra_base)
		var hwant: float = SPEC[d].heavy
		_check("%s adds bulwarks + lancers at %d%% of Normal's pace" % [d, int(round(hwant * 100))], absf(hratio - hwant) < 0.05,
			"%.3f (%d vs %d after the first of each, waves 1-%d)" % [hratio, extra_got, extra_base, WAVES])
		# Easy used to keep Normal's heavies in smaller waves, so they were a
		# bigger share of it than on any other difficulty
		var share := float(heavy_got) / float(all_got)
		var share_n := float(heavy_base) / float(all_base)
		_check("%s waves are no heavier than Normal's (bulwarks + lancers as a share)" % d, share <= share_n + 0.005,
			"%.3f vs Normal %.3f, waves 1-%d" % [share, share_n, WAVES])
	# the first heavies are the same everywhere, then harder never means fewer
	var first_bad := ""
	var order_bad := ""
	for n in range(1, WAVES + 1):
		for t in HEAVY_EVERY:
			for i in Difficulty.ORDER.size():
				var d: String = Difficulty.ORDER[i]
				var c := int(by_diff[d][n][t])
				if n == int(FIRST_WAVE[t]) and c != 1:
					first_bad = "%s wave %d: %d %ss" % [d, n, c, t]
				if i > 0 and c < int(by_diff[Difficulty.ORDER[i - 1]][n][t]):
					order_bad = "wave %d: %s has fewer %ss than %s" % [n, d, t, Difficulty.ORDER[i - 1]]
	_check("every difficulty gets one bulwark on wave 3 and one lancer on wave 4", first_bad == "", first_bad)
	_check("a harder difficulty never has fewer bulwarks or lancers in a wave", order_bad == "", order_bad)
	# Normal is the intended balance: its heavies are pinned
	var normal_bad := ""
	for n in range(1, WAVES + 1):
		for t in HEAVY_EVERY:
			var first := int(FIRST_WAVE[t])
			var want := 0 if n < first else 1 + (n - first) / int(HEAVY_EVERY[t])
			if int(by_diff.normal[n][t]) != want:
				normal_bad = "wave %d: %d %ss, want %d" % [n, by_diff.normal[n][t], t, want]
	_check("Normal: a bulwark every 3 waves from 3, a lancer every 2 from 4", normal_bad == "", normal_bad)
	Difficulty.level = "normal"
	var first: Dictionary = _wave(1)
	_check("wave 1 is a handful of stalkers and troopers", _total(first) >= 3 and _total(first) <= 8, str(first))


# ---------------------------------------------------------------- difficulty

func _difficulty() -> void:
	# enemy health, shields and damage: an enemy set up at each difficulty vs Normal
	var normal := {}
	Difficulty.level = "normal"
	for t in TYPES:
		normal[t] = _enemy_stats(t)
	for d in Difficulty.ORDER:
		Difficulty.level = d
		var hp_bad := ""
		var dmg_bad := ""
		for t in TYPES:
			var s: Dictionary = _enemy_stats(t)
			var n: Dictionary = normal[t]
			if absf(s.health / n.health - SPEC[d].hp) > 0.001:
				hp_bad = "%s health %.0f vs %.0f" % [t, s.health, n.health]
			if n.shield > 0.0 and absf(s.shield / n.shield - SPEC[d].hp) > 0.001:
				hp_bad = "%s shield %.0f vs %.0f" % [t, s.shield, n.shield]
			if absf(s.dmg / n.dmg - SPEC[d].dmg) > 0.001:
				dmg_bad = "%s damage x%.3f vs x%.3f" % [t, s.dmg, n.dmg]
		_check("%s enemy health + shields are %d%%" % [d, int(round(SPEC[d].hp * 100))], hp_bad == "", hp_bad)
		_check("%s enemy damage is %d%%" % [d, int(round(SPEC[d].dmg * 100))], dmg_bad == "", dmg_bad)

	# cache refills: a cache placed at each difficulty
	for d in Difficulty.ORDER:
		Difficulty.level = d
		var got := []
		for fam in ["human", "alien"]:
			var c := _new_cache(fam)
			got.append(c.refills)
			remove_child(c)   # now, so the level's caches are the only ones in the group
			c.free()
		var want: int = SPEC[d].refills
		_check("%s caches have %d refills" % [d, want], got == [want, want], str(got))
		var desc: String = Difficulty.DESCRIPTIONS.get(d, "")
		_check("%s description gives the refill count" % d, desc.contains("%d refill" % want), desc)

	# your shield recharge delay and the health for clearing a wave
	var p: Node = main.player
	var snap := _snapshot(p)
	for d in Difficulty.ORDER:
		Difficulty.level = d
		p.shield_delay = 0.0
		p.take_damage(0.0, "test", p.global_position + Vector3(0, 0, -5))
		var want_delay: float = SPEC[d].shield_delay
		_check("%s shield recharges %.1f s after a hit" % [d, want_delay], absf(p.shield_delay - want_delay) < 0.01,
			"%.2f s" % p.shield_delay)
		p.health = 40.0
		p.on_wave_cleared()
		var want_heal: int = SPEC[d].wave_heal
		_check("%s clearing a wave heals %d" % [d, want_heal], is_equal_approx(p.health, 40.0 + want_heal),
			"%.0f" % (p.health - 40.0))
		_restore(p, snap)
	p.shield_delay = 0.0


## max health, max shield and damage multiplier of a freshly set-up enemy
func _enemy_stats(type: String) -> Dictionary:
	var e: Node = EnemyScript.new()
	e.setup(type, 1)
	var s := {"health": float(e.max_health), "shield": float(e.max_shield), "dmg": float(e.dmg_mult)}
	e.free()
	return s


## A cache the way arena.gd places one, out of everyone's reach.
func _new_cache(fam: String) -> Node:
	var c: Node = AmmoCache.new()
	c.family = fam
	c.position = Vector3(0, -500, 0)
	add_child(c)
	c.process_mode = Node.PROCESS_MODE_DISABLED
	return c


func _snapshot(p: Node) -> Dictionary:
	return {"weapons": p.weapons.duplicate(true), "grenades": p.grenades, "health": p.health, "shield": p.shield}


func _restore(p: Node, snap: Dictionary) -> void:
	for i in p.weapons.size():
		p.weapons[i] = snap.weapons[i].duplicate(true)
	p.grenades = snap.grenades
	p.health = snap.health
	p.shield = snap.shield


# ---------------------------------------------------------------- ammo caches

## A refill is only spent once a weapon of that family is at or below half its
## full load (magazine + reserve, or battery), or you're out of frags.
func _cache_rule() -> void:
	Difficulty.level = "normal"
	var p: Node = main.player
	var snap := _snapshot(p)
	var human: Node = null
	var alien: Node = null
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		if c.family == "human":
			human = c
		else:
			alien = c
	_check("level has a human and an alien cache", human != null and alien != null)
	if human == null or alien == null:
		_restore(p, snap)
		return
	human.reset_refills()
	alien.reset_refills()
	p.weapons[0] = Weapons.new_state("carbine")
	p.weapons[1] = Weapons.new_state("arc_caster")
	var full := int(p.weapons[0].mag) + int(p.weapons[0].max_reserve)
	var half := full / 2

	# magazine weapon: half spends a refill, one round more doesn't
	_case(human, p, func(): _load_rounds(p.weapons[0], half + 1), false, "carbine one round above half")
	_case(human, p, func(): _load_rounds(p.weapons[0], half), true, "carbine at half")
	_check("refill tops up magazine and reserve",
		p.weapons[0].ammo == p.weapons[0].mag and p.weapons[0].reserve == p.weapons[0].max_reserve)
	# battery weapon (Arc Caster, human)
	_case(human, p, func(): p.weapons[1].battery = 0.52, false, "Arc Caster at 52%")
	_case(human, p, func(): p.weapons[1].battery = 0.5, true, "Arc Caster at 50%")
	_check("refill charges the Arc Caster", is_equal_approx(p.weapons[1].battery, 1.0))
	# frags: out of frags is worth a refill, a few short isn't
	_case(human, p, func(): p.grenades = 1, false, "1 frag, guns full")
	_case(human, p, func(): p.grenades = 0, true, "out of frags, guns full")
	_check("refill gives 3 frags", p.grenades == 3, str(p.grenades))
	_case(human, p, func(): p.grenades = 3, false, "nothing missing")
	# the alien cache only looks at alien weapons
	_case(alien, p, func(): _starve_human(p), false, "alien cache, human guns and frags out")
	p.weapons[1] = Weapons.new_state("spitter", 0.6)
	_case(alien, p, func(): p.weapons[1].battery = 0.6, false, "alien cache, Spitter at 60%")
	_case(alien, p, func(): p.weapons[1].battery = 0.5, true, "alien cache, Spitter at 50%")
	_check("alien refill charges the Spitter", is_equal_approx(p.weapons[1].battery, 1.0))
	_restore(p, snap)

	# both caches restock in the break before each swarm wave, and only then
	var wrong := ""
	for n in range(1, 16):
		human.refills = 0
		alien.refills = 0
		main.waves.wave_cleared.emit(n)
		var restocked: bool = human.refills == human.max_refills and alien.refills == alien.max_refills
		var none: bool = human.refills == 0 and alien.refills == 0
		if (restocked and WavesScript.is_swarm(n + 1)) or (none and not WavesScript.is_swarm(n + 1)):
			continue
		wrong = "after wave %d: human %d, alien %d" % [n, human.refills, alien.refills]
	_check("both caches restock after waves 4, 9, 14 only", wrong == "", wrong)
	# a harder difficulty mid-run caps the refills left at the next wave start
	human.refills = 3
	Difficulty.level = "nightmare"
	human.on_wave_started(7)
	_check("refills capped when difficulty rises mid-run", human.refills == 1, str(human.refills))
	Difficulty.level = "normal"
	human.reset_refills()
	alien.reset_refills()


func _starve_human(p: Node) -> void:
	p.grenades = 0
	_load_rounds(p.weapons[0], 1)


func _load_rounds(st: Dictionary, rounds: int) -> void:
	st.ammo = mini(rounds, int(st.mag))
	st.reserve = rounds - int(st.ammo)


## Top everything up, apply `setup`, walk into `cache` and check whether a
## refill was spent.
func _case(cache: Node, p: Node, setup: Callable, spends: bool, what: String) -> void:
	for st in p.weapons:
		if Weapons.uses_mag(st):
			st.ammo = st.mag
			st.reserve = st.max_reserve
		else:
			st.battery = 1.0
	p.grenades = 3
	setup.call()
	cache.refills = cache.max_refills
	cache._use(p)
	var spent: bool = cache.refills == cache.max_refills - 1
	_check("%s %s a refill" % [what, "spends" if spends else "doesn't spend"], spent == spends,
		"%d of %d left" % [cache.refills, cache.max_refills])


# ---------------------------------------------------------------- persistence

# The save code's API (scripts/save_data.gd), as far as this test uses it.
func _best(level: String, diff: String) -> Array:
	return SaveData.best_for(level, diff)


func _stats_path() -> String:
	return SaveData.STATS_PATH


## Runs are started the way the mission screen does (deploy), given a wave and
## a score, and ended by dying, closing the window or leaving to the menu.
func _persistence() -> void:
	var lvl: String = Levels.current
	var other: String = Levels.ORDER[0] if lvl != Levels.ORDER[0] else Levels.ORDER[1]
	for path in [_stats_path(), SettingsScript.PATH]:
		if FileAccess.file_exists(path):
			_backup[path] = FileAccess.get_file_as_bytes(path)
		else:
			_backup[path] = null
	DirAccess.remove_absolute(_stats_path())
	# survive the scene reloads below
	reparent(get_tree().root)
	var fresh := true
	for d in Difficulty.ORDER:
		fresh = fresh and _best(lvl, d) == [0, 0]
	_check("no best scores to start with", fresh)

	# run 1: Hard, switched to Easy and then Nightmare mid-run, ended by closing the window
	_deploy(lvl, "hard")
	_play(4, 1234)
	main.settings.set_v("difficulty", "easy")
	main.settings.set_v("difficulty", "nightmare")
	main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check("closing the window saves the run", _best(lvl, "easy") == [4, 1234], str(_best(lvl, "easy")))
	_check("a run switched to Easy mid-run counts as Easy, not Hard or Nightmare",
		_best(lvl, "hard") == [0, 0] and _best(lvl, "nightmare") == [0, 0],
		"hard %s, nightmare %s" % [_best(lvl, "hard"), _best(lvl, "nightmare")])
	_play(9, 5000)
	main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check("a run is saved once", _best(lvl, "easy") == [4, 1234], str(_best(lvl, "easy")))
	if not await _leave():
		return

	# run 2: Normal, ended by dying
	_deploy(lvl, "normal")
	_play(3, 300)
	var p: Node = main.player
	p.take_damage(1.0e6, "test", p.global_position + Vector3(0, 0, -5))
	_check("dying saves the run", _best(lvl, "normal") == [3, 300], str(_best(lvl, "normal")))
	_check("death screen reports a new best", main.new_best)
	_check("other difficulties untouched", _best(lvl, "easy") == [4, 1234], str(_best(lvl, "easy")))
	if not await _leave():
		return

	# run 3: Normal, same wave and a higher score, ended by leaving to the menu
	_deploy(lvl, "normal")
	_play(3, 500)
	if not await _leave():
		return
	_check("leaving a run saves it", _best(lvl, "normal") == [3, 500], str(_best(lvl, "normal")))
	_check("the reloaded game reads the best back", main.best_wave == 3 and main.best_score == 500,
		"wave %d, score %d" % [main.best_wave, main.best_score])

	# run 4: Normal, a worse run
	_deploy(lvl, "normal")
	_play(2, 9999)
	main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check("a lower wave doesn't replace the best", _best(lvl, "normal") == [3, 500], str(_best(lvl, "normal")))

	# run 5: another level (deploy reloads the scene with it)
	var old := main.get_instance_id()
	main.deploy(other, "normal")
	if not await _new_scene(old):
		return
	_check("deploying %s builds it" % other, Levels.current == other and main.run_active(), Levels.current)
	_play(5, 50)
	main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check("best scores are kept per level", _best(other, "normal") == [5, 50] and _best(lvl, "normal") == [3, 500],
		"%s %s, %s %s" % [other, _best(other, "normal"), lvl, _best(lvl, "normal")])
	_check("and per difficulty", _best(other, "easy") == [0, 0] and _best(lvl, "easy") == [4, 1234])
	_restore_files()


## Start a run on this level the way the mission screen does.
func _deploy(level: String, diff: String) -> void:
	main.deploy(level, diff)
	main.waves.intermission = 1.0e9   # no enemies: these runs are about the record


## Pretend the run got this far.
func _play(wave: int, score: int) -> void:
	main.waves.wave = wave
	main.player.score = score


## Pause menu → leave to the home screen, which reloads the scene.
func _leave() -> bool:
	var old := main.get_instance_id()
	main.go_home()
	return await _new_scene(old)


func _new_scene(old_id: int) -> bool:
	for i in 900:
		await get_tree().process_frame
		var cs := get_tree().current_scene
		if cs != null and cs.get_instance_id() != old_id and cs.is_node_ready():
			main = cs
			await _frames(2)
			return true
	_check("scene reloaded", false, "no new main scene after 900 frames")
	_restore_files()
	_finish()
	return false


func _restore_files() -> void:
	for path in _backup:
		if _backup[path] == null:
			DirAccess.remove_absolute(path)
		else:
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_buffer(_backup[path])
			f.close()
	_backup.clear()
