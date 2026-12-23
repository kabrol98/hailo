extends RefCounted
## Dev and test runs only: keeps what building a level computes from scratch
## every launch and never changes until its inputs do. A zone's terrain is
## 231,000 _raw_height() calls (2-10 s) and its two navmesh bakes another
## second, for every test, bot run and still. Off unless HAILO_BUILD_CACHE names
## a folder; tools/godot.py sets it, the game itself never does.
##
## An entry's name is a hash of everything it is computed from, so there is
## nothing to clear and a stale entry can't be read: any edit to a script the
## terrain comes from, or a prop moved a centimetre, is another entry.

static var _dir := OS.get_environment("HAILO_BUILD_CACHE")


static func enabled() -> bool:
	return _dir != ""


static func read(key: String) -> Variant:
	var path := _dir.path_join(key)
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_var() if f else null


## Written beside the entry and renamed, so a run starting now never reads half
## a file.
static func write(key: String, value: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(_dir)
	var path := _dir.path_join(key)
	var part := "%s.%d" % [path, OS.get_process_id()]
	var f := FileAccess.open(part, FileAccess.WRITE)
	if f == null:
		return
	f.store_var(value)
	f.close()
	DirAccess.rename_absolute(part, path)


static func _name(kind: String, parts: Array) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	# another engine build or CPU rounds differently
	h.update(var_to_bytes([Engine.get_version_info().hash, Engine.get_architecture_name()]))
	for p in parts:
		h.update(p if p is PackedByteArray else var_to_bytes(p))
	return "%s-%s" % [kind, h.finish().hex_encode().left(32)]


## The terrain's key: the source of the level's script and of every script it
## extends, down to arena.gd. arena._terrain() also recomputes a sample of
## the cells it reads, in case a height ever comes to depend on another file.
static func terrain_key(level: Script, settings: Array) -> String:
	var parts: Array = [settings]
	var s := level
	while s != null:
		parts.append(s.source_code)
		s = s.get_base_script()
	return _name("terrain", parts)


## Bakes nm from src, or fills it in from the last bake of the same geometry
## with the same settings.
static func bake(nm: NavigationMesh, src: NavigationMeshSourceGeometryData3D) -> void:
	if not enabled():
		NavigationServer3D.bake_from_source_geometry_data(nm, src)
		return
	var parts: Array = [src.get_vertices().to_byte_array(), src.get_indices().to_byte_array(), src.get_projected_obstructions()]
	for p in nm.get_property_list():
		if p.usage & PROPERTY_USAGE_STORAGE and p.name not in ["vertices", "polygons", "resource_name", "resource_path"]:
			parts.append([p.name, nm.get(p.name)])
	var key := _name("nav", parts)
	var hit = read(key)
	if hit is Array:
		nm.vertices = hit[0]
		for poly in hit[1]:
			nm.add_polygon(poly)
		return
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var polys: Array[PackedInt32Array] = []
	for i in nm.get_polygon_count():
		polys.append(nm.get_polygon(i))
	write(key, [nm.vertices, polys])
