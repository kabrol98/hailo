extends "res://scripts/campaign/objective.gd"
## Minor sites (design doc "Minor sites"), one script for the four kinds:
##   nest   a squad of lancers (and guards) holding high ground: kill them all
##   pod    a Thorn seed pod with a guard squad: destroy the pod
##   cache  a locked human supply crate: hold interact to open it (ammo for
##          every weapon, grenades, some health)
##   intel  a recorder: hold interact to play it (voice and captions); it reveals
##          the objectives in `reveals`
## Nests and pods reset when the player dies while fighting them.
##
## What a recorder says is in recordings.gd.
##
## Spec (from the zone script's sites()):
##   {id, kind, title, center: Vector3, squads: [squad ids] (nest, pod),
##    reveals: [objective ids]}

const HivePart = preload("res://scripts/campaign/hive_part.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Recordings = preload("res://scripts/campaign/recordings.gd")

const OPEN_TIME := 1.0
const POD_HP := 400.0
const CACHE_HEAL := 50.0

var squads: Array = []
var text: Array = []
var pod: Node
var _prop: Node3D


func _build(spec: Dictionary) -> void:
	kind = str(spec.kind)
	text = Recordings.LINES.get(id.replace(".intel.", "."), spec.get("text", []))
	match kind:
		"pod":
			_grow_pod()
		"cache":
			_prop = _crate(center)
		"intel":
			_prop = _post(center, Color(1.0, 0.75, 0.3), 1.0, 0.45)


func _grow_pod() -> void:
	pod = HivePart.new()
	pod.kind = "pod"
	pod.size = 1.1
	pod.max_health = POD_HP * (1.0 + 0.5 * (tier - 1))
	pod.color = Color(0.6, 1.0, 0.25)
	pod.name = id.replace(".", "_") + "_pod"
	add_child(pod)
	pod.global_position = center - Vector3.UP * 0.2
	pod.destroyed.connect(func(_n): complete())


func _crate(at: Vector3) -> Node3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 0.8, 0.9)
	cs.shape = box
	cs.position.y = 0.4
	body.add_child(cs)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.36, 0.22)
	mat.roughness = 0.7
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	mi.material_override = mat
	mi.position.y = 0.4
	body.add_child(mi)
	var trim := MeshInstance3D.new()
	trim.mesh = preload("res://scripts/field_kit.gd").new().cargo_mesh()
	trim.scale = box.size
	trim.position = mi.position
	body.add_child(trim)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.75, 0.3) * 2.0
	var strip := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.42, 0.06, 0.92)
	strip.mesh = sm
	strip.material_override = glow
	strip.position.y = 0.62
	strip.name = "Strip"
	body.add_child(strip)
	add_child(body)
	body.global_position = at
	return body


func tick(_dt: float) -> void:
	if state == "complete":
		return
	if kind == "nest" or kind == "pod":
		var left := 0
		var fighting := false
		for sq in squads:
			left += sq.size()
			if sq.in_combat():
				fighting = true
		if state == "dormant" and fighting:
			set_state("active")
		if kind == "nest" and left == 0 and not squads.is_empty():
			complete()


func _physics_process(delta: float) -> void:
	if state == "complete" or (kind != "cache" and kind != "intel") or player == null or not is_instance_valid(player):
		return
	var near := flat_dist(player.global_position) < 2.5 and absf(player.global_position.y - center.y) < 2.5
	var verb := "Open the supply cache" if kind == "cache" else "Play the recording"
	if hold_interact(delta, near, OPEN_TIME, "HOLD E / X · " + verb):
		if kind == "cache":
			_open_cache()
		elif campaign != null:
			campaign.play_intel(self)
		complete()


func _open_cache() -> void:
	for st in player.weapons:
		if Weapons.uses_mag(st):
			st.ammo = st.mag
			st.reserve = st.max_reserve
		else:
			st.battery = 1.0
	player.grenades = maxi(player.grenades, mini(player.grenades + 2, player.max_grenades))
	player.health = minf(player.max_health, player.health + CACHE_HEAL)
	player.notify("SUPPLY CACHE: ammo topped up, +2 grenades, +%d health" % int(CACHE_HEAL))


func step_text() -> String:
	if state == "complete":
		return "Done"
	match kind:
		"nest":
			var left := 0
			for sq in squads:
				left += sq.size()
			return "Clear the lancer nest: %d left" % left
		"pod":
			return "Destroy the seed pod"
		"cache":
			return "Open the supply cache"
		"intel":
			return "Play the recording"
	return ""


func _on_complete(loading: bool) -> void:
	if kind == "pod" and loading and pod != null and is_instance_valid(pod):
		pod.queue_free()
	if kind == "cache" and _prop != null:
		var strip := _prop.get_node_or_null("Strip")
		if strip != null:
			strip.visible = false
	if loading:
		for sq in squads:
			sq.despawn()
			sq.roster.clear()


func _reset() -> void:
	for sq in squads:
		sq.restore()
	if kind == "pod" and (pod == null or not is_instance_valid(pod)):
		_grow_pod()
