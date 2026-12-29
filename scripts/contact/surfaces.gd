extends RefCounted
## What is underfoot and behind a bullet, by place. A level that wants surface
## contact makes one, fills it in while it builds and keeps it as `surfaces`.
## Outside Jungle we read the finished arena, including campaign variants.
##
## Three things decide a contact, in this order:
##   sheet     water or lake ice at one height over an area. It has no
##             collider, so its depth is measured from the sheet down to
##             whatever the boot stands on.
##   plates    floors that are drawn but not solid. The capsule stands on the
##             terrain under them, so they need their bounds and height.
##   solids    everything else, from the collider: its "surface" meta, or the
##             material of the box it wears.
## Only city uses the wet channel for lawns.

## Slack above and below a plate, for the capsule's margin and the terrain.
const SLACK := 0.1
const DECK = preload("res://scripts/deck.gdshader")
## A film this thin still sounds like the ground under it.
const WET := 0.02

const FINISHES := {"brick": &"stone", "brick_dark": &"stone", "rubble": &"stone", "gabion": &"stone",
	"plaster_a": &"stone", "plaster_b": &"stone", "plaster_c": &"stone", "plaster_d": &"stone",
	"auto": &"metal", "grate": &"metal", "corrugated": &"metal", "shutter": &"metal",
	"solar": &"metal", "hoarding": &"wood", "yellow": &"metal",
	"sidewalk": &"stone", "plaza": &"stone", "asphalt": &"stone",
	"chitin": &"deck", "brood": &"deck", "flesh": &"deck", "corrode": &"metal", "conduit": &"metal",
	"concrete": &"stone", "stone": &"stone", "rock": &"stone",
	"metal": &"metal", "metal_dark": &"metal", "olive": &"metal", "clad": &"metal", "shed": &"metal",
	"hull": &"metal", "orange": &"metal", "blue": &"metal", "glacier": &"ice",
	"wood": &"wood", "crate": &"wood", "bark": &"wood", "bark2": &"wood", "sandbag": &"sand"}

var _city: Node
var sheet := &""
var sheet_y := -INF
var sheet_area := Rect2()
## The sheet is the ellipse inside sheet_area, not all of it: a valley beside a
## lake can lie below its ice.
var sheet_oval := false
var _plates: Array[Dictionary] = []
var _faces: Array[Dictionary] = []
var _finishes := {}


## Learn the level's shared materials (arena.mats).
func paint(mats: Dictionary) -> void:
	for key: String in FINISHES:
		if mats.has(key):
			_finishes[mats[key]] = FINISHES[key]


func water(area: Rect2, y: float) -> void:
	sheet = &"water"
	sheet_area = area
	sheet_y = y


## Learn the height field separately from the buildings on it. The same
## biome and terrain channels are shared by a level and its campaign zone.
static func survey(arena: Node) -> RefCounted:
	var ground := {"arctic": &"snow", "desert": &"sand", "city": &"stone", "ship": &"deck"}
	if not ground.has(arena.biome):
		return null
	var found := new()
	found.paint(arena.mats)
	if arena.biome == "desert":
		found.plate(arena.dust_grate, Vector3(2.98, 0.06, 2.38), &"metal")
	if arena.biome == "city":
		found._city = arena
	for body: Node in arena.nav_region.get_children():
		if body is StaticBody3D and body.get_child_count() > 0 and body.get_child(0) is CollisionShape3D and body.get_child(0).shape is HeightMapShape3D:
			body.set_meta(&"surface", ground[arena.biome])
	if arena.biome == "arctic":
		var basin: Vector4 = arena.mats.ice.get_shader_parameter("basin")
		var rim := Vector2(basin.z, basin.w) * 1.08
		found.sheet = &"ice"
		found.sheet_y = arena.ice_y + 0.01
		found.sheet_area = Rect2(Vector2(basin.x, basin.y) - rim, rim * 2.0)
		found.sheet_oval = true
	# Non-solid deck plates, including landing pads.
	for part: Node in arena.deco.get_children():
		var laid := (part.get_child(0) if part.get_child_count() == 1 else null) as MeshInstance3D
		if laid != null and laid.material_override is ShaderMaterial and laid.material_override.shader == DECK:
			var box := laid.global_transform * laid.get_aabb()
			found.plate(box.get_center(), box.size, &"deck")
	return found


func plate(center: Vector3, size: Vector3, id: StringName) -> void:
	_plates.append({"area": Rect2(center.x - size.x * 0.5, center.z - size.z * 0.5, size.x, size.z),
		"base": center.y - size.y * 0.5, "top": center.y + size.y * 0.5, "id": id})


## Cladding over a wall of another material. A shot whose hit is inside `box`
## met `id`, standing `proud` metres off the collider, not the wall behind it.
## `frame` places the box on a wall that isn't square to the world. Returns the
## entry, for something that moves: write a new `proud` to it, 0 for not there.
func face(box: AABB, id: StringName, proud: float, frame := Transform3D.IDENTITY) -> Dictionary:
	var entry := {"box": box, "id": id, "proud": proud, "to": frame.affine_inverse()}
	_faces.append(entry)
	return entry


## How far below the sheet a boot at `foot` stands, or 0.
func depth_at(foot: Vector3) -> float:
	var depth := sheet_y - foot.y
	if depth <= WET or not sheet_area.has_point(Vector2(foot.x, foot.z)):
		return 0.0
	if sheet_oval and ((Vector2(foot.x, foot.z) - sheet_area.get_center()) / (sheet_area.size * 0.5)).length() > 1.0:
		return 0.0
	return depth


## The sheet or plate covering `foot`, or "" for solid ground. No queries, so
## it can run every tick.
func cover(foot: Vector3) -> StringName:
	if depth_at(foot) > 0.0:
		return sheet
	for p in _plates:
		if foot.y > p.base - SLACK and foot.y < p.top + SLACK and (p.area as Rect2).has_point(Vector2(foot.x, foot.z)):
			return p.id
	return &""


## The surface under a boot at `foot`, or "" when nothing here is registered.
func under(foot: Vector3, space: PhysicsDirectSpaceState3D, skip: Array[RID]) -> StringName:
	var id := cover(foot)
	if id != &"":
		return id
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.25, foot + Vector3.DOWN * 0.5, 1, skip))
	return _at(hit.collider, hit.position) if not hit.is_empty() else &""


func _at(body: Object, at: Vector3) -> StringName:
	if _city and body is StaticBody3D and body.get_child_count() > 0:
		var shape := body.get_child(0) as CollisionShape3D
		if shape and shape.shape is HeightMapShape3D and _city._mask_at(_city.wet_mask, at.x, at.z) > 0.5:
			return &"earth"
	return of(body)


## What a collider is made of, or "".
func of(body: Object) -> StringName:
	if body == null or not body is Node:
		return &""
	if body.has_meta(&"surface"):
		return body.get_meta(&"surface")
	for part in (body as Node).get_children():
		if part is MeshInstance3D and _finishes.has(part.material_override):
			return _finishes[part.material_override]
	return &""


## Where a shot from `from` first meets something, given the ray's `hit`.
## Sheets and plates have no collider, so the ray runs on to what is under them.
## {"id", "at", "normal"}, or {} for something unregistered.
func struck(from: Vector3, hit: Dictionary) -> Dictionary:
	var end: Vector3 = hit.position
	if from.y > sheet_y and end.y < sheet_y:
		var at := from.lerp(end, inverse_lerp(from.y, end.y, sheet_y))
		if sheet_area.has_point(Vector2(at.x, at.z)):
			return {"id": sheet, "at": at, "normal": Vector3.UP}
	for p in _plates:
		if from.y > p.top and end.y < p.top and end.y > p.base - SLACK:
			var at := from.lerp(end, inverse_lerp(from.y, end.y, p.top))
			if (p.area as Rect2).has_point(Vector2(at.x, at.z)):
				return {"id": p.id, "at": at, "normal": Vector3.UP}
	var back := (from - end).normalized()
	var slant := back.dot(hit.normal)
	for f in _faces:
		if f.proud <= 0.0:
			continue
		# Back along the shot, so the mark stays under the sight at a slant. It
		# met the face if it crossed the front of it or came in at the side.
		var off: float = f.proud / maxf(slant, 0.3)
		var crossed: Vector3 = end + (back - hit.normal * slant) * off
		if (f.box as AABB).has_point(f.to * end) or (f.box as AABB).has_point(f.to * crossed):
			# but not in the eyes of someone standing in the cladding
			off = minf(off, maxf(from.distance_to(end) - 0.3, 0.0))
			return {"id": f.id, "at": end + back * off, "normal": hit.normal}
	var id := _at(hit.collider, end)
	return {} if id == &"" else {"id": id, "at": end, "normal": hit.normal}
