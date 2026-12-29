extends RefCounted
## Weapon registry: stats, fire modes, models and per-weapon state.
##
## A weapon "state" is a Dictionary: a copy of its DEFS entry plus runtime
## fields (ammo / reserve for magazine weapons, battery for energy weapons,
## heat / overheated / charge). The player carries two; dropped and racked
## weapons keep theirs, so a half-empty gun stays half-empty when picked up.
##
## Families:
##   human - from the armory rack and human ammo caches. Magazine + reserve
##           (reload), except the Arc Caster which runs on a battery.
##   alien - carried by the Thorn and dropped when they die. Battery only, no
##           reload; most overheat. Recharged at alien caches.
##
## Fire modes: hitscan (pellets > 1 = shotgun), bolt (projectile),
## charge_bolt (tap for bolts, hold to charge a heavy shot), lob (arcing
## explosive), beam (hold to charge, then a hitscan beam), sticky_lob (a lob
## that sticks to what it hits and bursts after "fuse" s; the campaign's
## Brood Launcher, which wave mode never hands out).
##
## missile (the Shrike): flies to whatever the shooter keeps looking at.
## quill - barbs that turn toward what you aim near and stick in it; QUILLS in
##         one body burst together (thorn/quills.gd).
## scatter (the Splinter Maw) - short-lived splinters in a fan; "bite" is its
##         melee damage.
## heave (the Gall Cannon) - hold to charge, release a slow burning orb.
## Also: "burst" rounds a pull, "burst_gap" s apart (the Triad); "steady" guns
## don't scatter on the move (the Rattler).
##
## Campaign-only weapons (bought at an outpost terminal or dropped by a boss;
## not in RACK or LOADOUT, so wave mode never hands them out):
##   flame - the Incinerator: while held, burns everything in a "range" m
##           cone of "cone" degrees (half-angle) for "damage" a tick plus a
##           burn of "burn_dps" for "burn_time" s; runs on a fuel tank.
##   rail  - the RG-2 Railgun: hold to charge, release to fire a slug that
##           passes through up to "pierce" enemies.
##   spin_up (hitscan) - the Mauler: "charge_time" s of spin before it fires,
##           and the player walks at "fire_slow" of the pace while it spins.
##   chain (beam) - the Hive Lance: the beam jumps on to "chain" more enemies
##           within "chain_range" m, each for "chain_mult" of the last hit.

const Shaders = preload("res://scripts/shaders.gd")
const ModelKit = preload("res://scripts/model_kit.gd")
const Ordnance = preload("res://scripts/thorn/ordnance.gd")
const Shot = preload("res://scripts/thorn/shot.gd")
const Arms = preload("res://scripts/thorn/arms.gd")
const Arsenal = preload("res://scripts/arsenal/arsenal.gd")

## Shared with the Stalker's shoulder mount and the pickup it releases.
## Null in procedural mode or when the packaged creature is unavailable.
static var spitter_mesh: Mesh
static var thorn_meshes := {}

const DEFS := {
	# ---------------------------------------------------------------- human
	"carbine": {"name": "VK-9 CARBINE", "short": "CARBINE", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": true, "rate": 0.095, "damage": 13.0,
		"mag": 32, "start_reserve": 192, "max_reserve": 320, "reload": 1.8,
		"spread": 0.024, "aim_spread": 0.006, "recoil": 0.011, "zoom": 52.0,
		"sfx": "rifle", "sfx_pitch": 1.0, "tracer": 0.6, "flash": Color(1.0, 0.75, 0.4),
		"blurb": "All-round automatic rifle. Headshots once shields are down."},
	"sidearm": {"name": "P-7 SIDEARM", "short": "SIDEARM", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": false, "rate": 0.17, "damage": 24.0,
		"mag": 12, "start_reserve": 60, "max_reserve": 120, "reload": 1.3,
		"spread": 0.016, "aim_spread": 0.003, "recoil": 0.022, "zoom": 58.0,
		"sfx": "sidearm", "tracer": 0.4, "flash": Color(1.0, 0.75, 0.4),
		"blurb": "Accurate semi-auto pistol. Fast reload, great for headshots."},
	"breacher": {"name": "KR-4 BREACHER", "short": "BREACHER", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": false, "rate": 0.8, "damage": 11.0, "pellets": 9,
		"falloff": Vector2(6.0, 24.0),
		"mag": 6, "start_reserve": 24, "max_reserve": 42, "reload": 2.4,
		"spread": 0.075, "aim_spread": 0.06, "recoil": 0.05, "zoom": 66.0,
		"sfx": "breacher", "sfx_vol": 2.0, "tracer": 0.25, "flash": Color(1.0, 0.7, 0.35),
		"blurb": "Pump shotgun. Devastating up close, useless at range."},
	"marksman": {"name": "LR-9 MARKSMAN", "short": "MARKSMAN", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": false, "rate": 0.75, "damage": 75.0,
		"mag": 5, "start_reserve": 20, "max_reserve": 35, "reload": 2.6,
		"spread": 0.035, "aim_spread": 0.0004, "recoil": 0.045, "zoom": 20.0,
		"sfx": "marksman", "sfx_vol": 2.0, "tracer": 1.0, "flash": Color(1.0, 0.75, 0.4),
		"blurb": "Long rifle with a strong zoom. Lancers and headshots."},
	"rattler": {"name": "SK-6 RATTLER", "short": "RATTLER", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": true, "rate": 0.056, "damage": 7.5, "falloff": Vector2(12.0, 40.0), "steady": true,
		"mag": 60, "start_reserve": 240, "max_reserve": 360, "reload": 1.6,
		"spread": 0.034, "aim_spread": 0.019, "recoil": 0.006, "zoom": 64.0,
		"sfx": "rattler", "sfx_vol": -2.0, "tracer": 0.35, "flash": Color(1.0, 0.78, 0.45),
		"blurb": "Submachine gun. Shoots as straight on the run as standing still; fades past 20 m."},
	"triad": {"name": "TR-3 TRIAD", "short": "TRIAD", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": false, "rate": 0.32, "damage": 19.0, "burst": 3, "burst_gap": 0.05,
		"mag": 36, "start_reserve": 144, "max_reserve": 216, "reload": 2.1,
		"spread": 0.020, "aim_spread": 0.0014, "recoil": 0.011, "zoom": 34.0,
		"sfx": "triad", "tracer": 0.9, "flash": Color(1.0, 0.8, 0.5),
		"blurb": "Bullpup rifle: three rounds a pull, all on one spot. Heads at middle range."},
	"shrike": {"name": "GL-2 SHRIKE", "short": "SHRIKE", "family": "human", "mode": "missile",
		"kind": "explosive", "auto": false, "rate": 1.0, "damage": 190.0, "speed": 30.0, "blast": 5.0, "steer": 3.4,
		"mag": 2, "start_reserve": 4, "max_reserve": 8, "reload": 3.2, "noise": 90.0,
		"spread": 0.0, "aim_spread": 0.0, "recoil": 0.09, "zoom": 48.0,
		"sfx": "shrike", "sfx_vol": 2.0, "color": Color(1.0, 0.55, 0.2), "flash": Color(1.0, 0.7, 0.4),
		"blurb": "Twin launcher. The missile flies to wherever you keep looking."},
	"arc_caster": {"name": "ARC CASTER", "short": "ARC CASTER", "family": "human", "mode": "bolt",
		"kind": "plasma", "auto": true, "rate": 0.15, "damage": 19.0, "speed": 75.0,
		"drain": 0.0035, "heat_per_shot": 0.085, "cool_rate": 0.42, "overheat_time": 2.3,
		"spread": 0.014, "aim_spread": 0.005, "recoil": 0.007, "zoom": 60.0,
		"sfx": "arc", "color": Color(0.3, 0.85, 1.0), "flash": Color(0.4, 0.8, 1.0),
		"blurb": "Experimental energy rifle. Shreds shields, overheats, runs on a battery."},
	# ---------------------------------------------------------------- alien (the Thorn)
	"spitter": {"name": "THORN SPITTER", "short": "SPITTER", "family": "alien", "mode": "charge_bolt",
		"kind": "plasma", "auto": false, "rate": 0.14, "damage": 11.0, "speed": 55.0,
		"drain": 0.006, "heat_per_shot": 0.07, "cool_rate": 0.55, "overheat_time": 2.0,
		"charge_time": 0.7, "charge_damage": 42.0, "charge_drain": 0.05, "charge_heat": 0.45,
		"spread": 0.02, "aim_spread": 0.008, "recoil": 0.008, "zoom": 64.0,
		"sfx": "enemy_bolt", "color": Color(1.0, 0.7, 0.15), "flash": Color(1.0, 0.7, 0.2),
		"glow": Color(1.0, 0.75, 0.1), "skin": Color(0.4, 0.22, 0.1),
		"blurb": "Stalker sidearm. Tap for quick bolts; hold to charge a seed that strips shields."},
	"repeater": {"name": "THORN REPEATER", "short": "REPEATER", "family": "alien", "mode": "bolt",
		"kind": "plasma", "auto": true, "rate": 0.11, "damage": 8.0, "speed": 62.0,
		"drain": 0.0035, "heat_per_shot": 0.045, "cool_rate": 0.5, "overheat_time": 2.2,
		"spread": 0.03, "aim_spread": 0.014, "recoil": 0.006, "zoom": 58.0,
		"sfx": "enemy_bolt", "sfx_pitch": 1.15, "color": Color(1.0, 0.2, 0.75), "flash": Color(1.0, 0.3, 0.8),
		"glow": Color(1.0, 0.2, 0.75), "skin": Color(0.12, 0.2, 0.2),
		"blurb": "Trooper rifle. Rapid plasma bolts, good against shields."},
	"spore_launcher": {"name": "SPORE LAUNCHER", "short": "SPORE LAUNCHER", "family": "alien", "mode": "lob",
		"kind": "explosive", "auto": false, "rate": 1.0, "damage": 70.0, "speed": 24.0, "grav": 14.0,
		"blast": 3.6, "drain": 0.085,
		"spread": 0.0, "aim_spread": 0.0, "recoil": 0.05, "zoom": 62.0,
		"sfx": "mortar", "color": Color(0.4, 1.0, 0.3), "flash": Color(0.5, 1.0, 0.4),
		"glow": Color(0.4, 1.0, 0.3), "skin": Color(0.22, 0.25, 0.12),
		"blurb": "Bulwark launcher. Lobs explosive spores in an arc. Mind the blast."},
	"lance": {"name": "THORN LANCE", "short": "LANCE", "family": "alien", "mode": "beam",
		"kind": "plasma", "auto": false, "rate": 0.9, "damage": 90.0, "charge_time": 0.55,
		"drain": 0.1, "spread": 0.04, "aim_spread": 0.0008, "recoil": 0.06, "zoom": 24.0,
		"sfx": "lancer_fire", "color": Color(1.0, 0.25, 0.15), "flash": Color(1.0, 0.3, 0.2),
		"glow": Color(1.0, 0.15, 0.1), "skin": Color(0.18, 0.14, 0.2),
		"blurb": "Lancer beam rifle. Hold to charge, release for a long-range beam."},
	"quillcaster": {"name": "QUILLCASTER", "short": "QUILLCASTER", "family": "alien", "mode": "quill",
		"kind": "plasma", "auto": true, "rate": 0.095, "damage": 5.0, "speed": 40.0, "homing": 5.5, "burst_damage": 70.0, "drain": 0.0062,
		"spread": 0.026, "aim_spread": 0.014, "recoil": 0.005, "zoom": 60.0,
		"sfx": "quill", "color": Color(0.25, 1.0, 0.72), "flash": Color(0.3, 1.0, 0.75),
		"glow": Color(0.25, 1.0, 0.72), "skin": Color(0.12, 0.2, 0.18),
		"blurb": "Barbs that turn toward the living. Seven in one body burst together."},
	"maw": {"name": "SPLINTER MAW", "short": "MAW", "family": "alien", "mode": "scatter",
		"kind": "plasma", "auto": false, "rate": 0.62, "damage": 12.0, "pellets": 9, "speed": 62.0, "reach": 15.0, "bite": 140.0,
		"drain": 0.05, "spread": 0.085, "aim_spread": 0.065, "recoil": 0.045, "zoom": 68.0,
		"sfx": "maw", "color": Color(1.0, 0.86, 0.52), "flash": Color(1.0, 0.85, 0.5),
		"glow": Color(1.0, 0.8, 0.4), "skin": Color(0.3, 0.12, 0.1),
		"blurb": "Coughs a fan of bone splinters. Its jaws bite whatever you club."},
	"gall_cannon": {"name": "GALL CANNON", "short": "GALL CANNON", "family": "alien", "mode": "heave",
		"kind": "plasma", "auto": false, "rate": 1.1, "damage": 165.0, "charge_time": 1.0, "speed": 27.0, "blast": 4.4,
		"drain": 0.125, "spread": 0.012, "aim_spread": 0.0, "recoil": 0.08, "zoom": 56.0,
		"sfx": "gall", "color": Color(1.0, 0.36, 0.05), "flash": Color(1.0, 0.45, 0.12),
		"glow": Color(1.0, 0.36, 0.05), "skin": Color(0.2, 0.13, 0.12),
		"blurb": "Hold until it swells, then let go: a slow burning star that empties a room."},
	# ---------------------------------------------------------------- signature (campaign boss drops)
	"brood_launcher": {"name": "BROOD LAUNCHER", "short": "BROOD LAUNCHER", "family": "alien", "mode": "sticky_lob",
		"kind": "explosive", "auto": false, "rate": 0.7, "damage": 95.0, "speed": 26.0, "grav": 12.0,
		"blast": 3.8, "fuse": 1.5, "drain": 0.08, "noise": 25.0, "signature": true,
		"spread": 0.0, "aim_spread": 0.0, "recoil": 0.045, "zoom": 62.0,
		"sfx": "mortar", "sfx_pitch": 1.3, "color": Color(0.75, 1.0, 0.25), "flash": Color(0.7, 1.0, 0.35),
		"glow": Color(0.75, 1.0, 0.25), "skin": Color(0.3, 0.15, 0.2),
		"blurb": "The Brood Mother's gift. Spores stick to whatever they hit and burst 1.5 s later."},
	"hive_lance": {"name": "HIVE LANCE", "short": "HIVE LANCE", "family": "alien", "mode": "beam",
		"kind": "plasma", "auto": false, "rate": 0.8, "damage": 100.0, "charge_time": 0.6,
		"chain": 2, "chain_range": 12.0, "chain_mult": 0.7, "drain": 0.07, "signature": true,
		"spread": 0.03, "aim_spread": 0.0006, "recoil": 0.05, "zoom": 28.0,
		"sfx": "lancer_fire", "sfx_pitch": 0.8, "color": Color(0.75, 0.35, 1.0), "flash": Color(0.8, 0.4, 1.0),
		"glow": Color(0.7, 0.3, 1.0), "skin": Color(0.16, 0.1, 0.22),
		"blurb": "The Lancer Spire's beam. Hold to charge; it arcs on to two more enemies."},
	# ---------------------------------------------------------------- campaign (terminal purchases)
	"incinerator": {"name": "INCINERATOR", "short": "INCINERATOR", "family": "human", "mode": "flame",
		"kind": "fire", "auto": true, "rate": 0.1, "damage": 7.0, "range": 8.0, "cone": 16.0,
		"burn_dps": 8.0, "burn_time": 3.0, "drain": 0.007, "noise": 30.0,
		"spread": 0.0, "aim_spread": 0.0, "recoil": 0.002, "zoom": 70.0,
		"sfx": "flame", "sfx_vol": -3.0, "color": Color(1.0, 0.5, 0.12), "flash": Color(1.0, 0.55, 0.2),
		"blurb": "An 8 m flame cone. Whatever it touches burns for 3 s. Runs on a fuel tank."},
	"railgun": {"name": "RG-2 RAILGUN", "short": "RAILGUN", "family": "human", "mode": "rail",
		"kind": "ballistic", "auto": false, "rate": 0.9, "damage": 140.0, "charge_time": 0.8, "pierce": 4,
		"mag": 4, "start_reserve": 12, "max_reserve": 24, "reload": 2.8,
		"spread": 0.03, "aim_spread": 0.0, "recoil": 0.07, "zoom": 30.0,
		"sfx": "railgun", "sfx_vol": 2.0, "color": Color(0.35, 0.85, 1.0), "flash": Color(0.4, 0.85, 1.0),
		"blurb": "Hold to charge, release: a 140-damage slug through up to four enemies."},
	"mauler": {"name": "MAULER", "short": "MAULER", "family": "human", "mode": "hitscan",
		"kind": "ballistic", "auto": true, "rate": 0.055, "damage": 10.0, "spin_up": true, "charge_time": 0.6,
		"fire_slow": 0.45, "mag": 100, "start_reserve": 200, "max_reserve": 400, "reload": 4.2,
		"spread": 0.045, "aim_spread": 0.03, "recoil": 0.005, "zoom": 66.0,
		"sfx": "mauler", "tracer": 0.5, "flash": Color(1.0, 0.75, 0.4),
		"blurb": "Rotary cannon: a 100-round belt after a 0.6 s spin-up. You walk slowly while it spins."},
}

const START := ["carbine", "sidearm"]
## The bunker armory, left to right.
## Five bays; the sixth gun on hangs under the first, and so on.
const RACK := ["breacher", "marksman", "arc_caster", "carbine", "sidearm", "rattler", "triad", "shrike"]
const BAYS := 5
## What each Thorn type carries (and drops).
## What each Thorn may carry and how often, its standard gun first (the one it was
## modelled with). EnemyFactory.loadout() draws from it; how it fights with each
## is in enemy/combat.gd.
const LOADOUT := {
	"stalker": [["spitter", 5.0], ["maw", 2.6], ["quillcaster", 2.4]],
	"trooper": [["repeater", 5.0], ["quillcaster", 2.8], ["maw", 2.2]],
	"bulwark": [["spore_launcher", 4.5], ["gall_cannon", 3.0], ["repeater", 2.5]],
	"lancer": [["lance", 6.0], ["quillcaster", 2.0], ["gall_cannon", 2.0]],
}


## The pickup and the hardware behind it share the same centreline.
## x along the wall and y above the floor.
static func rack_at(index: int) -> Vector2:
	var y := 1.45
	if index % BAYS + BAYS < RACK.size():
		y = 1.68 if index < BAYS else 1.21
	return Vector2((index % BAYS - (BAYS - 1) * 0.5) * 1.55, y)


## The gun this kind was modelled with, or "" for one that carries none.
static func standard(kind: String) -> String:
	return LOADOUT[kind][0][0] if LOADOUT.has(kind) else ""


## A fresh state. `fill` (0..1) sets how loaded it is: magazine weapons get a
## full mag and that fraction of their starting reserve, battery weapons that
## much charge.
static func new_state(id: String, fill := 1.0) -> Dictionary:
	var st: Dictionary = DEFS[id].duplicate(true)
	st.id = id
	st.heat = 0.0
	st.overheated = 0.0
	st.charge = 0.0
	if st.has("mag"):
		st.ammo = int(st.mag)
		st.reserve = int(round(float(st.start_reserve) * fill))
	if st.get("drain", 0.0) > 0.0:
		st.battery = clampf(fill, 0.0, 1.0)
	return st


static func uses_mag(st: Dictionary) -> bool:
	return st.has("mag")


static func uses_battery(st: Dictionary) -> bool:
	return st.has("battery")


static func is_empty(st: Dictionary) -> bool:
	if uses_mag(st):
		return st.ammo <= 0 and st.reserve <= 0
	return st.battery <= 0.0005


## Fraction of "full" (for HUD and ammo transfer).
static func fullness(st: Dictionary) -> float:
	if uses_mag(st):
		return float(st.ammo + st.reserve) / float(st.mag + st.max_reserve)
	return st.battery


## Moves ammo from a dropped copy of the same weapon into the carried one.
## Returns true if anything was taken.
static func scavenge(into: Dictionary, from: Dictionary) -> bool:
	if uses_mag(into):
		var room: int = int(into.max_reserve) - int(into.reserve)
		var avail: int = int(from.ammo) + int(from.reserve)
		var take := mini(room, avail)
		if take <= 0:
			return false
		into.reserve += take
		var left := avail - take
		from.ammo = mini(left, int(from.mag))
		from.reserve = left - from.ammo
		return true
	# batteries can't be split: swap to the fuller one
	if from.battery > into.battery + 0.01:
		var t: float = into.battery
		into.battery = from.battery
		from.battery = t
		return true
	return false


# ---------------------------------------------------------------- models

static var _mesh := {}


static func _m(key: String) -> Mesh:
	if _mesh.is_empty():
		var cap := CapsuleMesh.new()
		cap.radius = 0.5
		cap.height = 2.0
		cap.radial_segments = 10
		cap.rings = 3
		var sph := SphereMesh.new()
		sph.radius = 0.5
		sph.height = 1.0
		sph.radial_segments = 10
		sph.rings = 5
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.5
		cone.height = 1.0
		cone.radial_segments = 6
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.5
		cyl.bottom_radius = 0.5
		cyl.height = 1.0
		cyl.radial_segments = 10
		var box := BoxMesh.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.75
		tor.outer_radius = 1.0
		_mesh = {"cap": cap, "sph": sph, "cone": cone, "cyl": cyl, "box": box, "tor": tor}
	return _mesh[key]


static func _part(parent: Node3D, mesh: String, mat: Material, pos: Vector3, scl: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _m(mesh)
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _std(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _glow(c: Color, e := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * e, c.g * e, c.b * e)
	return m


## The models setting asks for the animated arsenal (as Vk9.wanted()).
static func animated() -> bool:
	return ModelKit.enabled or spitter_mesh != null or not thorn_meshes.is_empty()


const VK9_PATH := "res://assets/vk9/VK9.scn"
static var vk9_scene: PackedScene


static func has_vk9() -> bool:
	if vk9_scene == null and ResourceLoader.exists(VK9_PATH):
		vk9_scene = load(VK9_PATH)
	return vk9_scene != null


## Model for a weapon, pointing down -Z with the grip near the origin. The
## muzzle position is stored in meta "muzzle" (Vector3, model space).
## Human weapons come from docs/art/arsenal, the carbine from docs/art/vk9.
static func model(id: String) -> Node3D:
	var d: Dictionary = DEFS[id]
	var root: Node3D
	var loose := released(id)
	if loose:
		root = _carried(id, loose)
	elif id == "carbine" and animated() and has_vk9():
		root = vk9_scene.instantiate()
		root.get_node("Arms").free()
		root.get_node("Gun/Magazine").transform = root.get_meta("mag")
	elif animated() and Arms.available(id):
		root = Arms.build(id)
	elif animated() and Arsenal.available(id):
		root = Arsenal.build(id)
	elif d.family == "human" and id in ["incinerator", "railgun", "mauler"]:
		root = _campaign_proc(id)
	elif d.family == "human":
		root = _human_proc(id)
	else:
		root = _alien(id)
	root.name = id
	return root


## The guns that come from the creatures' own files.
const THORN_BODIED := ["spitter", "repeater", "spore_launcher", "lance"]
## Grown after the creatures were modelled, so none has one of these moulded on.
const LATER_GUNS := ["quillcaster", "maw", "gall_cannon"]


## What a Thorn's gun looks like once it has left the Thorn, on the ground and
## in the player's hand: scripts/thorn/ordnance.gd, or without its files the
## mesh the enemy carries. Null in procedural mode.
static func released(id: String) -> Mesh:
	if id in LATER_GUNS:
		return Ordnance.mesh(id) if spitter_mesh or not thorn_meshes.is_empty() else null
	var carried: Mesh = spitter_mesh if id == "spitter" else thorn_meshes.get(id)
	var finer := Ordnance.mesh(id) if carried else null
	return finer if finer else carried


static func _carried(id: String, loose: Mesh) -> Node3D:
	var root := Node3D.new()
	var barrel := MeshInstance3D.new()
	barrel.mesh = loose
	# The imported barrel faces +X. The viewmodel points down -Z.
	barrel.rotation.y = PI / 2
	# Sight line above the casing. Only the carried model is reduced to
	# fit the player's hands. The drop keeps the enemy's original size.
	var size: float = {"repeater": 0.81, "spore_launcher": 0.49, "lance": 0.79}.get(id, loose.get_meta("held", 1.0))
	barrel.scale = Vector3.ONE * size
	barrel.position = Vector3(0, -0.048 if id == "spore_launcher" else -0.012, -0.20)
	# Two draws from the game's random stream, whichever mesh it is.
	var energy := randf_range(3.05, 3.45)
	var hue := randf_range(0.93, 1.0)
	if loose == Ordnance.mesh(id):
		Ordnance.charge(barrel, energy)
	else:
		var cell: StandardMaterial3D = loose.surface_get_material(1).duplicate()
		cell.emission_energy_multiplier = energy
		cell.emission = Color(1.0, hue, 0.93)
		barrel.set_surface_override_material(1, cell)
		# Remove the override before the dummy renderer releases its material.
		barrel.tree_exiting.connect(barrel.set_surface_override_material.bind(1, null))
	root.add_child(barrel)
	var reach: float = loose.get_meta("reach", 0.33)
	root.set_meta("muzzle", barrel.position + Vector3.FORWARD * reach * size)
	return root


## Simple box-and-cylinder guns for when the models are set to procedural.
static func _human_proc(id: String) -> Node3D:
	var r := Node3D.new()
	var gun := _std(Color(0.17, 0.18, 0.19), 0.4, 0.7)
	var grip := _std(Color(0.07, 0.07, 0.07), 0.85)
	var olive := _std(Color(0.25, 0.28, 0.17), 0.7, 0.1)
	var wood := _std(Color(0.35, 0.22, 0.12), 0.7)
	# [body length, barrel length, body height, stock?, furniture]
	var spec: Array = {"carbine": [0.42, 0.22, 0.09, true, olive], "sidearm": [0.2, 0.05, 0.07, false, gun],
		"rattler": [0.26, 0.16, 0.09, true, olive], "triad": [0.5, 0.22, 0.1, true, gun], "shrike": [0.6, 0.1, 0.14, false, olive],
		"breacher": [0.36, 0.3, 0.08, true, wood], "marksman": [0.5, 0.4, 0.08, true, olive],
		"arc_caster": [0.38, 0.12, 0.11, false, _std(Color(0.82, 0.84, 0.8), 0.3, 0.3)]}[id]
	var bl: float = spec[0]
	var brl: float = spec[1]
	var bh: float = spec[2]
	_part(r, "box", gun, Vector3(0, 0, -bl * 0.35), Vector3(0.06, bh, bl))
	_part(r, "box", spec[4], Vector3(0, -0.01, -bl * 0.75), Vector3(0.055, bh * 0.75, bl * 0.4))
	_part(r, "cyl", gun, Vector3(0, 0.01, -bl * 0.85 - brl * 0.5), Vector3(0.03, brl, 0.03), Vector3(PI / 2, 0, 0))
	_part(r, "box", grip, Vector3(0, -0.11, -0.05), Vector3(0.045, 0.16, 0.06), Vector3(0.25, 0, 0))
	if spec[3]:
		_part(r, "box", spec[4], Vector3(0, -0.02, bl * 0.3), Vector3(0.05, 0.08, 0.2))
	if id == "marksman":
		_part(r, "cyl", grip, Vector3(0, 0.08, -0.1), Vector3(0.05, 0.2, 0.05), Vector3(PI / 2, 0, 0))
	if id == "breacher":
		_part(r, "cyl", gun, Vector3(0, -0.03, -bl * 0.85 - brl * 0.5), Vector3(0.028, brl, 0.028), Vector3(PI / 2, 0, 0))
	r.set_meta("muzzle", Vector3(0, 0.01, -bl * 0.85 - brl))
	return r


## Organic Thorn weapons: veined skin, glowing sacs and spines.
static func _alien(id: String) -> Node3D:
	var d: Dictionary = DEFS[id]
	var r := Node3D.new()
	var skin := Shaders.enemy_skin(d.skin, d.glow, 1.0)
	var dark := Shaders.enemy_skin(Color(d.skin.r * 0.4, d.skin.g * 0.4, d.skin.b * 0.4), d.glow, 0.3)
	var glow := Shot.gland(d.glow)
	var muzzle := Vector3.ZERO
	match id:
		"spitter":
			_part(r, "cap", skin, Vector3(0, 0, -0.1), Vector3(0.09, 0.15, 0.09), Vector3(PI / 2, 0, 0))
			_part(r, "sph", glow, Vector3(0, 0.05, -0.05), Vector3(0.07, 0.06, 0.1))
			for s in [-1.0, 1.0]:
				_part(r, "cone", dark, Vector3(0.028 * s, 0, -0.27), Vector3(0.025, 0.09, 0.025), Vector3(-PI / 2, 0, 0.2 * s))
			_part(r, "cap", dark, Vector3(0, -0.08, 0.02), Vector3(0.05, 0.06, 0.05), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.28)
		"repeater":
			_part(r, "cap", skin, Vector3(0, 0, -0.16), Vector3(0.11, 0.24, 0.11), Vector3(PI / 2, 0, 0))
			for z in [-0.08, -0.18, -0.28]:
				_part(r, "tor", glow, Vector3(0, 0, z), Vector3.ONE * 0.065, Vector3(PI / 2, 0, 0))
			for a in 3:
				var ang := TAU * a / 3.0
				_part(r, "cone", dark, Vector3(cos(ang) * 0.035, sin(ang) * 0.035, -0.43), Vector3(0.022, 0.1, 0.022), Vector3(-PI / 2, 0, 0))
			_part(r, "sph", glow, Vector3(0, -0.06, -0.14), Vector3(0.06, 0.05, 0.12))
			_part(r, "cap", dark, Vector3(0, -0.1, 0.03), Vector3(0.05, 0.07, 0.05), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.44)
		"spore_launcher":
			_part(r, "cap", skin, Vector3(0, 0, -0.14), Vector3(0.17, 0.24, 0.17), Vector3(PI / 2, 0, 0))
			_part(r, "sph", glow, Vector3(0, 0.08, -0.22), Vector3.ONE * 0.13)
			_part(r, "cyl", dark, Vector3(0, 0, -0.38), Vector3(0.09, 0.12, 0.09), Vector3(PI / 2, 0, 0))
			for i in 4:
				_part(r, "cone", dark, Vector3(-0.06 + i * 0.04, 0.1, 0.02), Vector3(0.025, 0.08, 0.025), Vector3(0.6, 0, 0))
			_part(r, "cap", dark, Vector3(0, -0.12, 0.04), Vector3(0.055, 0.07, 0.055), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.45)
		"lance":
			_part(r, "cap", skin, Vector3(0, 0, -0.3), Vector3(0.065, 0.45, 0.065), Vector3(PI / 2, 0, 0))
			_part(r, "box", dark, Vector3(0, 0.045, -0.25), Vector3(0.012, 0.05, 0.6))
			for s in [-1.0, 1.0]:
				_part(r, "box", dark, Vector3(0.045 * s, 0, -0.15), Vector3(0.05, 0.012, 0.18), Vector3(0, 0.3 * s, 0))
			_part(r, "sph", glow, Vector3(0, 0, -0.72), Vector3.ONE * 0.055)
			_part(r, "box", glow, Vector3(0, 0.02, -0.3), Vector3(0.008, 0.008, 0.4))
			_part(r, "cap", dark, Vector3(0, -0.09, 0.0), Vector3(0.045, 0.065, 0.045), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.75)
		"quillcaster":
			# a low back with a fan of quills standing out of it
			_part(r, "cap", skin, Vector3(0, 0, -0.14), Vector3(0.10, 0.24, 0.10), Vector3(PI / 2, 0, 0))
			for i in 6:
				_part(r, "cone", glow, Vector3(0.012 * (i % 2 * 2 - 1), 0.075, 0.02 - i * 0.045), Vector3(0.012, 0.12, 0.012), Vector3(0.5, 0, 0))
			_part(r, "cone", dark, Vector3(0, 0, -0.38), Vector3(0.04, 0.12, 0.04), Vector3(-PI / 2, 0, 0))
			_part(r, "cap", dark, Vector3(0, -0.1, 0.03), Vector3(0.05, 0.07, 0.05), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.44)
		"maw":
			# a short throat ringed with teeth
			_part(r, "cap", skin, Vector3(0, 0, -0.12), Vector3(0.15, 0.2, 0.15), Vector3(PI / 2, 0, 0))
			_part(r, "sph", glow, Vector3(0, 0, -0.26), Vector3(0.11, 0.11, 0.05))
			for i in 7:
				var turn := TAU * i / 7.0
				_part(r, "cone", dark, Vector3(cos(turn) * 0.065, sin(turn) * 0.065, -0.31), Vector3(0.025, 0.1, 0.025), Vector3(-PI / 2, 0, 0))
			_part(r, "cap", dark, Vector3(0, -0.12, 0.04), Vector3(0.055, 0.07, 0.055), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.34)
		"gall_cannon":
			# a great blister behind a short thick pipe
			_part(r, "cap", skin, Vector3(0, 0, -0.12), Vector3(0.18, 0.26, 0.18), Vector3(PI / 2, 0, 0))
			_part(r, "sph", glow, Vector3(0, 0.09, -0.06), Vector3(0.17, 0.15, 0.2))
			_part(r, "cyl", dark, Vector3(0, 0, -0.42), Vector3(0.12, 0.2, 0.12), Vector3(PI / 2, 0, 0))
			_part(r, "tor", glow, Vector3(0, 0, -0.52), Vector3.ONE * 0.09, Vector3(PI / 2, 0, 0))
			_part(r, "cap", dark, Vector3(0, -0.12, 0.04), Vector3(0.055, 0.07, 0.055), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.55)
		"brood_launcher":
			# a swollen brood sac with three eggs on top and a fleshy throat
			_part(r, "sph", skin, Vector3(0, 0, -0.12), Vector3(0.2, 0.18, 0.34))
			for i in 3:
				var egg := Shot.egg(r, d.glow, 0.036 + 0.004 * (i % 2), Vector3(-0.42 + 0.42 * i, 1.0, -0.3 + 0.3 * i).normalized())
				egg.position = Vector3(-0.05 + i * 0.05, 0.103 - 0.006 * absi(i - 1), -0.2 + i * 0.07)
			_part(r, "cyl", dark, Vector3(0, 0.01, -0.34), Vector3(0.1, 0.16, 0.1), Vector3(PI / 2, 0, 0))
			_part(r, "tor", glow, Vector3(0, 0.01, -0.42), Vector3.ONE * 0.07, Vector3(PI / 2, 0, 0))
			for s in [-1.0, 1.0]:
				_part(r, "cone", dark, Vector3(0.09 * s, 0.05, -0.02), Vector3(0.025, 0.12, 0.025), Vector3(0.9, 0, 0.4 * s))
			_part(r, "cap", dark, Vector3(0, -0.12, 0.04), Vector3(0.055, 0.07, 0.055), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0.01, -0.45)
		"hive_lance":
			# a lancer's spine grown long, with three glowing nodes and a forked tip
			_part(r, "cap", skin, Vector3(0, 0, -0.32), Vector3(0.075, 0.5, 0.075), Vector3(PI / 2, 0, 0))
			for i in 3:
				_part(r, "sph", glow, Vector3(0, 0.05, -0.12 - i * 0.18), Vector3.ONE * (0.05 - i * 0.008))
			for s in [-1.0, 1.0]:
				_part(r, "cone", dark, Vector3(0.035 * s, 0, -0.78), Vector3(0.02, 0.16, 0.02), Vector3(-PI / 2, 0, -0.25 * s))
				_part(r, "box", dark, Vector3(0.05 * s, 0.0, -0.2), Vector3(0.05, 0.012, 0.22), Vector3(0, 0.25 * s, 0))
			_part(r, "sph", glow, Vector3(0, 0, -0.8), Vector3.ONE * 0.06)
			_part(r, "cap", dark, Vector3(0, -0.09, 0.0), Vector3(0.045, 0.065, 0.045), Vector3(0.3, 0, 0))
			muzzle = Vector3(0, 0, -0.84)
	r.set_meta("muzzle", muzzle)
	r.set_meta("glow_mat", glow)
	return r


## The campaign's bought weapons, built from primitives with or without the
## asset packs: a fuel tank and nozzle, a rail frame with coils, a barrel cluster.
static func _campaign_proc(id: String) -> Node3D:
	var r := Node3D.new()
	var gun := _std(Color(0.17, 0.18, 0.19), 0.4, 0.7)
	var grip := _std(Color(0.07, 0.07, 0.07), 0.85)
	var muzzle := Vector3.ZERO
	match id:
		"incinerator":
			var tank := _std(Color(0.62, 0.16, 0.08), 0.5, 0.3)
			_part(r, "box", gun, Vector3(0, 0, -0.2), Vector3(0.07, 0.09, 0.36))
			_part(r, "cyl", tank, Vector3(0, -0.09, -0.16), Vector3(0.09, 0.24, 0.09), Vector3(PI / 2, 0, 0))
			_part(r, "cyl", gun, Vector3(0, 0.02, -0.5), Vector3(0.035, 0.28, 0.035), Vector3(PI / 2, 0, 0))
			_part(r, "cyl", gun, Vector3(0, 0.02, -0.65), Vector3(0.055, 0.04, 0.055), Vector3(PI / 2, 0, 0))
			_part(r, "sph", _glow(Color(1.0, 0.45, 0.1), 3.0), Vector3(0, -0.01, -0.67), Vector3.ONE * 0.02)
			_part(r, "box", grip, Vector3(0, -0.11, 0.0), Vector3(0.045, 0.16, 0.06), Vector3(0.25, 0, 0))
			_part(r, "box", grip, Vector3(0, -0.08, -0.38), Vector3(0.04, 0.12, 0.05), Vector3(-0.2, 0, 0))
			muzzle = Vector3(0, 0.02, -0.68)
		"railgun":
			var coil := _glow(Color(0.3, 0.8, 1.0), 2.5)
			_part(r, "box", gun, Vector3(0, 0, -0.15), Vector3(0.07, 0.1, 0.4))
			for s in [-1.0, 1.0]:
				_part(r, "box", gun, Vector3(0.028 * s, 0.01, -0.6), Vector3(0.014, 0.05, 0.62))
			for i in 4:
				_part(r, "tor", coil, Vector3(0, 0.01, -0.4 - i * 0.12), Vector3.ONE * 0.06, Vector3(PI / 2, 0, 0))
			_part(r, "box", grip, Vector3(0, -0.11, -0.02), Vector3(0.045, 0.16, 0.06), Vector3(0.25, 0, 0))
			_part(r, "box", grip, Vector3(0, -0.02, 0.15), Vector3(0.05, 0.08, 0.2))
			_part(r, "cyl", grip, Vector3(0, 0.08, -0.12), Vector3(0.045, 0.18, 0.045), Vector3(PI / 2, 0, 0))
			muzzle = Vector3(0, 0.01, -0.92)
		"mauler":
			var olive := _std(Color(0.25, 0.28, 0.17), 0.7, 0.1)
			_part(r, "box", olive, Vector3(0, 0, -0.12), Vector3(0.12, 0.13, 0.34))
			for i in 6:
				var a := TAU * i / 6.0
				_part(r, "cyl", gun, Vector3(cos(a) * 0.032, 0.01 + sin(a) * 0.032, -0.5), Vector3(0.02, 0.44, 0.02), Vector3(PI / 2, 0, 0))
			for z in [-0.34, -0.66]:
				_part(r, "cyl", gun, Vector3(0, 0.01, z), Vector3(0.1, 0.03, 0.1), Vector3(PI / 2, 0, 0))
			_part(r, "box", _std(Color(0.55, 0.45, 0.2), 0.5, 0.6), Vector3(-0.08, -0.04, -0.08), Vector3(0.05, 0.08, 0.18))
			_part(r, "box", grip, Vector3(0, -0.12, 0.0), Vector3(0.045, 0.16, 0.06), Vector3(0.25, 0, 0))
			_part(r, "box", grip, Vector3(0, 0.1, -0.12), Vector3(0.03, 0.06, 0.16))
			muzzle = Vector3(0, 0.01, -0.73)
	r.set_meta("muzzle", muzzle)
	return r
