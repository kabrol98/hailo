extends RefCounted
## Difficulty levels. main.gd sets `level` from the settings; everything else
## reads the multipliers below. Changing it mid-run applies to enemies that
## spawn afterwards.

static var level := "normal"

const ORDER := ["easy", "normal", "hard", "nightmare"]

const LEVELS := {
	# dmg / hp / spread / fire_delay / wave: multipliers on enemy damage, health + shields,
	# aim spread, time between shots and wave size (stalkers + troopers). heavy: pace of
	# the bulwarks and lancers after the first of each (waves.heavies()). refills: uses per ammo cache.
	# drops: med-pack / ammo drop chance. shield_delay: wait before your shield
	# recharges (x 4.5 s). wave_heal: health restored when a wave is cleared.
	"easy":      {"dmg": 0.6, "hp": 0.8, "spread": 1.45, "fire_delay": 1.3, "wave": 0.75, "heavy": 0.75, "refills": 4, "drops": 1.3,
		"shield_delay": 1.0, "wave_heal": 30},
	"normal":    {"dmg": 1.0, "hp": 1.0, "spread": 1.0, "fire_delay": 1.0, "wave": 1.0, "heavy": 1.0, "refills": 3, "drops": 1.0,
		"shield_delay": 1.0, "wave_heal": 30},
	"hard":      {"dmg": 1.4, "hp": 1.25, "spread": 0.75, "fire_delay": 0.82, "wave": 1.3, "heavy": 1.15, "refills": 2, "drops": 0.75,
		"shield_delay": 1.0, "wave_heal": 30},
	"nightmare": {"dmg": 1.75, "hp": 1.5, "spread": 0.6, "fire_delay": 0.7, "wave": 1.5, "heavy": 1.3, "refills": 1, "drops": 0.6,
		"shield_delay": 1.4, "wave_heal": 15},
}

## One line for the mission screen.
const DESCRIPTIONS := {
	"easy": "Enemies hit softer, miss more and come in smaller waves. 4 refills per ammo cache.",
	"normal": "The intended balance. 3 refills per ammo cache.",
	"hard": "Tougher, more accurate enemies in bigger waves. 2 refills per ammo cache.",
	"nightmare": "Hard, and then some: your shield waits longer to recharge, clearing a wave heals only 15, and each cache has 1 refill.",
}

## Campaign additions (design doc "Difficulty presets"), read with campaign():
##   salvage        multiplier on salvage earned
##   counterattack  chance per night that the Thorn hit a captured outpost
##   death_case     carried salvage on death: "keep" (recoverable, kept if you
##                  die again), "once" (recoverable once), "lost"
##   fall_after     failed (undefended) counterattacks before an outpost
##                  falls; 0: outposts never fall
const CAMPAIGN := {
	"easy":      {"salvage": 1.25, "counterattack": 0.15, "death_case": "keep", "fall_after": 0},
	"normal":    {"salvage": 1.0, "counterattack": 0.25, "death_case": "once", "fall_after": 2},
	"hard":      {"salvage": 1.0, "counterattack": 0.35, "death_case": "once", "fall_after": 1},
	"nightmare": {"salvage": 1.0, "counterattack": 0.45, "death_case": "lost", "fall_after": 1},
}


static func v(key: String) -> float:
	return float(LEVELS.get(level, LEVELS.normal)[key])


## A campaign key for the current level (see CAMPAIGN).
static func campaign(key: String) -> Variant:
	return CAMPAIGN.get(level, CAMPAIGN.normal)[key]


static func refills() -> int:
	return int(v("refills"))


## The easier of two levels ("" counts as no level yet).
static func easier(a: String, b: String) -> String:
	if a == "" or ORDER.find(b) < ORDER.find(a):
		return b
	return a
