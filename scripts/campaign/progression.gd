extends RefCounted
## The campaign catalogue (design doc "Progression"): every unlock, its cost
## and how it changes the player, plus the stash and loadout rules.
##
## campaign.gd owns the state: `unlocks` {item id: level owned}, `loadout`
## {weapons: [id, id], gadget, grenade, mods: {weapon id: mod id}}, the
## currencies and `zones_reached`. These functions read and change it, and
## apply() pushes the result onto the player (stats, weapons, gadget).
##
## Items:
##   name, type (weapon/signature/mod/armour/gadget/grenade/utility),
##   levels: [[salvage, cores], ...] (one entry per level; [] = not for sale),
##   zone: the zone that makes it available, source: "buy", "start", or the
##   objective that grants it ("hive", "uplink", "apex"), desc.
## Desert / Frost / Meridian items are listed so the terminal shows what's
## ahead; buying them waits for that zone (zones_reached).
## Where the mechanics live: weapons in weapons.gd / player_combat.gd (flame,
## rail, spin-up, the Hive Lance's chain, Plasma Rounds' shield_mult);
## gadgets and the Shatter Core in gadgets.gd (dome.gd, turret.gd); the
## incendiary in grenade.gd and fire.gd.

const Weapons = preload("res://scripts/weapons.gd")
const PlayerCombat = preload("res://scripts/player_combat.gd")

const ZONE_ORDER := ["jungle", "desert", "frost", "meridian", "hulk"]

const ITEMS := {
	# ---------------------------------------------------------------- weapons
	"carbine": {"name": "VK-9 Carbine", "type": "weapon", "levels": [], "zone": "jungle", "source": "start",
		"desc": "All-round automatic rifle."},
	"sidearm": {"name": "P-7 Sidearm", "type": "weapon", "levels": [], "zone": "jungle", "source": "start",
		"desc": "Accurate semi-auto pistol."},
	"breacher": {"name": "KR-4 Breacher", "type": "weapon", "levels": [], "zone": "jungle", "source": "hive",
		"desc": "Pump shotgun. Found in the first hive you clear."},
	"marksman": {"name": "LR-9 Marksman", "type": "weapon", "levels": [], "zone": "jungle", "source": "uplink",
		"desc": "Long rifle. Delivered when the first uplink comes online."},
	"rattler": {"name": "SK-6 Rattler", "type": "weapon", "levels": [[300, 0]], "zone": "jungle", "source": "buy",
		"desc": "Submachine gun. As straight on the run as standing still."},
	"triad": {"name": "TR-3 Triad", "type": "weapon", "levels": [[450, 0]], "zone": "jungle", "source": "buy",
		"desc": "Bullpup rifle. Three rounds a pull, all on one spot."},
	"shrike": {"name": "GL-2 Shrike", "type": "weapon", "levels": [[800, 3]], "zone": "desert", "source": "buy",
		"desc": "Twin launcher. The missile flies to wherever you keep looking."},
	"arc_caster": {"name": "Arc Caster", "type": "weapon", "levels": [[400, 0]], "zone": "jungle", "source": "buy",
		"desc": "Energy rifle: shreds shields, overheats, runs on a battery."},
	"incinerator": {"name": "Incinerator", "type": "weapon", "levels": [[600, 2]], "zone": "desert", "source": "buy",
		"desc": "8 m flame cone that burns for 3 s."},
	"railgun": {"name": "RG-2 Railgun", "type": "weapon", "levels": [[900, 4]], "zone": "desert", "source": "buy",
		"desc": "Charged shot, 140 damage, pierces up to 4 enemies."},
	"mauler": {"name": "Mauler", "type": "weapon", "levels": [[1200, 6]], "zone": "frost", "source": "buy",
		"desc": "Rotary cannon: 100-round belt, spin-up, slow walk while firing."},
	"brood_launcher": {"name": "Brood Launcher", "type": "signature", "levels": [], "zone": "jungle", "source": "apex",
		"desc": "Sticky spores that burst after 1.5 s. Dropped by the Brood Mother."},
	"hive_lance": {"name": "Hive Lance", "type": "signature", "levels": [], "zone": "desert", "source": "apex",
		"desc": "Charged beam that chains to 2 more enemies. Dropped by the Lancer Spire."},
	# ---------------------------------------------------------------- mods (one per weapon)
	"ext_mag": {"name": "Extended Mag", "type": "mod", "levels": [[250, 0]], "zone": "jungle", "source": "buy",
		"desc": "+50% magazine."},
	"reflex": {"name": "Reflex Optic", "type": "mod", "levels": [[250, 0]], "zone": "jungle", "source": "buy",
		"desc": "Aimed spread -40%."},
	"suppressor": {"name": "Suppressor", "type": "mod", "levels": [[350, 0]], "zone": "jungle", "source": "buy",
		"desc": "Shots are heard a third as far; damage -10%."},
	"plasma_rounds": {"name": "Plasma Rounds", "type": "mod", "levels": [[500, 1]], "zone": "desert", "source": "buy",
		"desc": "Ballistic gun: 1.4x shield damage, 0.85x health damage."},
	# ---------------------------------------------------------------- armour
	"shield_cap": {"name": "Shield Capacity", "type": "armour", "levels": [[400, 0], [900, 0], [1200, 4]], "zone": "jungle",
		"source": "buy", "desc": "Shields 100 > 125 > 150 > 175."},
	"shield_recharge": {"name": "Shield Recharge", "type": "armour", "levels": [[400, 0], [900, 0], [1200, 4]], "zone": "jungle",
		"source": "buy", "desc": "Recharge delay 4.5 > 3.9 > 3.4 > 3.0 s."},
	"health": {"name": "Health", "type": "armour", "levels": [[500, 0], [1000, 0], [1400, 5]], "zone": "desert",
		"source": "buy", "desc": "Health 100 > 120 > 140 > 160."},
	"plasma_plating": {"name": "Plasma Plating", "type": "armour", "levels": [[600, 0], [1200, 0], [1600, 5]], "zone": "frost",
		"source": "buy", "desc": "Plasma damage -10 / 20 / 30%."},
	"blast_plating": {"name": "Blast Plating", "type": "armour", "levels": [[600, 0], [1200, 0], [1600, 5]], "zone": "frost",
		"source": "buy", "desc": "Explosive damage -15 / 30 / 45%."},
	"shatter_core": {"name": "Shatter Core", "type": "signature", "levels": [], "zone": "frost", "source": "apex",
		"desc": "Your shield breaking stuns enemies within 6 m for 1.5 s. Dropped by Rime."},
	# ---------------------------------------------------------------- gadgets (one equipped)
	"motion_sensor": {"name": "Motion Sensor", "type": "gadget", "levels": [[500, 0]], "zone": "jungle", "source": "buy",
		"desc": "Marks enemies within 40 m through walls for 6 s. 20 s cooldown."},
	"dash": {"name": "Dash", "type": "gadget", "levels": [[600, 0]], "zone": "jungle", "source": "buy",
		"desc": "6 m burst. 2 charges, 6 s each."},
	"shield_dome": {"name": "Shield Dome", "type": "gadget", "levels": [[800, 2]], "zone": "desert", "source": "buy",
		"desc": "Blocks projectiles for 6 s. 45 s cooldown."},
	"sentry_turret": {"name": "Sentry Turret", "type": "gadget", "levels": [[1000, 3]], "zone": "frost", "source": "buy",
		"desc": "A turret for 30 s, 200 HP. 60 s cooldown."},
	"grapple": {"name": "Grapple-Dash", "type": "gadget", "levels": [], "zone": "meridian", "source": "apex",
		"desc": "Pulls you to a surface up to 25 m away. Dropped by the Spine."},
	# ---------------------------------------------------------------- grenades (one type carried)
	"frag": {"name": "Frag Grenade", "type": "grenade", "levels": [], "zone": "jungle", "source": "start",
		"desc": "The standard frag."},
	"emp": {"name": "EMP Grenade", "type": "grenade", "levels": [[400, 0]], "zone": "jungle", "source": "buy",
		"desc": "Strips shields within 5 m. No health damage."},
	"incendiary": {"name": "Incendiary Grenade", "type": "grenade", "levels": [[500, 1]], "zone": "desert", "source": "buy",
		"desc": "A 4 m burning area for 6 s."},
	# ---------------------------------------------------------------- utility
	"grenade_belt": {"name": "Grenade Belt", "type": "utility", "levels": [[300, 0], [700, 0]], "zone": "jungle", "source": "buy",
		"desc": "Carry 3 > 4 > 5 grenades."},
	"med_injector": {"name": "Med-Injector", "type": "utility", "levels": [[500, 0], [1000, 0]], "zone": "jungle", "source": "buy",
		"desc": "Carry 1 > 2 injectors (+50 health each, H / D-pad left), refilled at outposts."},
	"ammo_pouches": {"name": "Ammo Pouches", "type": "utility", "levels": [[400, 0]], "zone": "desert", "source": "buy",
		"desc": "+25% max reserve on human weapons."},
}

const START_UNLOCKS := {"carbine": 1, "sidearm": 1, "frag": 1}
const START_LOADOUT := {"weapons": ["carbine", "sidearm"], "gadget": "", "grenade": "frag", "mods": {}}

const SHIELD_CAP := [100.0, 125.0, 150.0, 175.0]
const SHIELD_DELAY := [4.5, 3.9, 3.4, 3.0]
const HEALTH := [100.0, 120.0, 140.0, 160.0]
const PLASMA_RESIST := [1.0, 0.9, 0.8, 0.7]
const BLAST_RESIST := [1.0, 0.85, 0.7, 0.55]
const GRENADES := [3, 4, 5]
const INJECTORS := [0, 1, 2]
const INJECTOR_HEAL := 50.0


static func level(unlocks: Dictionary, id: String) -> int:
	return int(unlocks.get(id, 0))


static func max_level(id: String) -> int:
	var it: Dictionary = ITEMS[id]
	return maxi(1, (it.levels as Array).size())


## Is the item's zone reached?
static func available(c: Object, id: String) -> bool:
	return c.zones_reached.has(str(ITEMS[id].zone))


## Why `id` can't be bought right now, or "" when it can.
static func buy_block(c: Object, id: String) -> String:
	if not ITEMS.has(id):
		return "Unknown item"
	var it: Dictionary = ITEMS[id]
	var lv := level(c.unlocks, id)
	if (it.levels as Array).is_empty():
		return "Owned" if lv > 0 else _source_text(it)
	if lv >= (it.levels as Array).size():
		return "Owned" if (it.levels as Array).size() == 1 else "Maxed"
	if not available(c, id):
		return "Reach the %s" % str(it.zone).capitalize()
	var cost: Array = it.levels[lv]
	if c.salvage_banked < int(cost[0]):
		return "Need %d salvage" % int(cost[0])
	if c.cores < int(cost[1]):
		return "Need %d cores" % int(cost[1])
	return ""


static func _source_text(it: Dictionary) -> String:
	match str(it.source):
		"hive":
			return "Clear a hive"
		"uplink":
			return "Bring an uplink online"
		"apex":
			return "Defeat the %s apex" % str(it.zone).capitalize()
	return "Locked"


## The next level's cost [salvage, cores], or [] when there's nothing to buy.
static func next_cost(unlocks: Dictionary, id: String) -> Array:
	var it: Dictionary = ITEMS[id]
	var lv := level(unlocks, id)
	if lv >= (it.levels as Array).size():
		return []
	return it.levels[lv]


## Spend banked salvage and cores on the next level of `id`.
static func buy(c: Object, id: String) -> bool:
	if buy_block(c, id) != "":
		return false
	var cost: Array = next_cost(c.unlocks, id)
	c.salvage_banked -= int(cost[0])
	c.cores -= int(cost[1])
	c.unlocks[id] = level(c.unlocks, id) + 1
	return true


## Weapon ids in the stash (unlocked weapons and signature weapons).
static func stash(unlocks: Dictionary) -> Array:
	var out: Array = []
	for id in ITEMS:
		var t := str(ITEMS[id].type)
		if (t == "weapon" or t == "signature") and Weapons.DEFS.has(id) and level(unlocks, id) > 0:
			out.append(id)
	return out


static func owned_of_type(unlocks: Dictionary, type: String) -> Array:
	var out: Array = []
	for id in ITEMS:
		if str(ITEMS[id].type) == type and level(unlocks, id) > 0:
			out.append(id)
	return out


## A fresh weapon state for `id` with its mod applied (and ammo pouches).
static func make_weapon(unlocks: Dictionary, loadout: Dictionary, id: String) -> Dictionary:
	var st := Weapons.new_state(id)
	var mod := str((loadout.get("mods", {}) as Dictionary).get(id, ""))
	if mod != "" and level(unlocks, mod) > 0:
		apply_mod(st, mod)
	if level(unlocks, "ammo_pouches") > 0 and str(st.family) == "human" and Weapons.uses_mag(st):
		st.max_reserve = int(round(st.max_reserve * 1.25))
		st.reserve = st.max_reserve
	return st


## Which mods suit a weapon: magazine mods need a magazine, the suppressor
## and plasma rounds a ballistic gun.
static func mod_fits(mod: String, weapon_id: String) -> bool:
	if not Weapons.DEFS.has(weapon_id):
		return false
	var d: Dictionary = Weapons.DEFS[weapon_id]
	match mod:
		"ext_mag":
			return d.has("mag")
		"suppressor", "plasma_rounds":
			return str(d.kind) == "ballistic"
		"reflex":
			return d.has("aim_spread")
	return false


static func apply_mod(st: Dictionary, mod: String) -> void:
	st["mod"] = mod
	match mod:
		"ext_mag":
			st.mag = int(round(st.mag * 1.5))
			st.ammo = st.mag
		"reflex":
			st.aim_spread = float(st.aim_spread) * 0.6
		"suppressor":
			st["noise"] = PlayerCombat.noise_radius(st) / 3.0
			st.damage = float(st.damage) * 0.9
		"plasma_rounds":
			st["shield_mult"] = 1.4
			st["health_mult"] = 0.85


## Push the unlocks onto the player: shields, recharge delay, health,
## resistances, grenade and injector capacity. Weapons are swapped only by
## equip() (the terminal), so this is safe to call any time.
static func apply(c: Object, player: Node) -> void:
	var u: Dictionary = c.unlocks
	var full_shield: bool = player.shield >= player.max_shield - 0.5
	player.max_shield = SHIELD_CAP[mini(level(u, "shield_cap"), 3)]
	if full_shield:
		player.shield = player.max_shield
	player.shield_delay_base = SHIELD_DELAY[mini(level(u, "shield_recharge"), 3)]
	var hp_frac: float = player.health / maxf(player.max_health, 1.0)
	player.max_health = HEALTH[mini(level(u, "health"), 3)]
	player.health = clampf(hp_frac * player.max_health, 0.0, player.max_health) if player.alive else player.health
	player.resist = {"plasma": PLASMA_RESIST[mini(level(u, "plasma_plating"), 3)],
		"explosive": BLAST_RESIST[mini(level(u, "blast_plating"), 3)]}
	player.max_grenades = GRENADES[mini(level(u, "grenade_belt"), 2)]
	player.grenades = mini(player.grenades, player.max_grenades)
	player.grenade_type = str(c.loadout.get("grenade", "frag"))
	player.max_injectors = INJECTORS[mini(level(u, "med_injector"), 2)]
	player.injectors = mini(player.injectors, player.max_injectors)


## The loadout's weapons onto the player, full, with mods.
static func equip(c: Object, player: Node) -> void:
	var states: Array = []
	for id in c.loadout.weapons:
		if level(c.unlocks, str(id)) > 0 and Weapons.DEFS.has(str(id)):
			states.append(make_weapon(c.unlocks, c.loadout, str(id)))
	if states.is_empty():
		states.append(make_weapon(c.unlocks, c.loadout, "carbine"))
	player.weapons = states
	player.combat.refresh_viewmodels()
	player.combat.select_weapon(0, true)


## Autotest bot: buy the cheapest thing it can afford that helps a fight,
## at each outpost visit, so bot runs exercise the economy.
static func bot_shop(c: Object) -> Array:
	var bought: Array = []
	var order := ["shield_cap", "shield_recharge", "med_injector", "grenade_belt", "health", "ext_mag", "reflex", "emp",
		"ammo_pouches", "plasma_plating", "blast_plating"]
	var again := true
	while again:
		again = false
		for id in order:
			if buy(c, id):
				bought.append(id)
				again = true
				break
	return bought
