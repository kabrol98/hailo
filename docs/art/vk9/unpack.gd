## The other way round from package.gd: writes the meshes of the packed gun and
## gloves to build/vk9/mesh.{json,bin}, and the six Thorn guns as the player
## holds them to build/vk9/thorn.{json,bin}. holds.py and look.py can then run in
## a fresh checkout, without the full rebuild.
##   godot --headless --script docs/art/vk9/unpack.gd
extends SceneTree

const Vk9 = preload("res://scripts/firstperson/vk9.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const OUT := "res://build/vk9/"
const THORN := ["spitter", "repeater", "spore_launcher", "lance", "quillcaster", "maw", "gall_cannon", "brood_launcher", "hive_lance"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Factory.configure(true, null)
	if not Vk9.available():
		printerr("no ", Vk9.PATH)
		quit(1)
		return
	var gun: Node3D = Vk9._asset.instantiate()
	var parts := {}
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		parts[mi.name] = _read(mi.mesh, Transform3D.IDENTITY)
	gun.free()
	_write("mesh", parts)
	parts = {}
	for id: String in THORN:
		var model := Weapons.model(id)
		root.add_child(model)
		var all := {}
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var x := Transform3D.IDENTITY
			var n: Node3D = mi
			while n != model:
				x = n.transform * x
				n = n.get_parent()
			var one := _read(mi.mesh, x)
			if all.is_empty():
				all = one
			else:
				var base: int = all.vertex.size()
				for i: int in one.index:
					all.index.append(i + base)
				all.vertex.append_array(one.vertex)
				all.normal.append_array(one.normal)
		parts[id] = all
		print(id, " ", all.index.size() / 3, " triangles, muzzle ", model.get_meta("muzzle"))
		model.free()
	_write("thorn", parts)
	print("UNPACK OK")
	quit()


func _read(mesh: Mesh, x: Transform3D) -> Dictionary:
	var vertex := PackedVector3Array()
	var normal := PackedVector3Array()
	var index := PackedInt32Array()
	var out := {}
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var from := vertex.size()
		vertex.append_array(x * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		if a[Mesh.ARRAY_NORMAL] != null:
			normal.append_array(Transform3D(x.basis.inverse().transposed()) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		normal.resize(vertex.size())
		# meshio's triangles wind counter-clockwise, Godot's the other way
		var list: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vertex.size() - from))
		for i in range(0, list.size(), 3):
			index.append_array([from + list[i], from + list[i + 2], from + list[i + 1]])
		if a[Mesh.ARRAY_BONES] != null:
			out.bones = a[Mesh.ARRAY_BONES]
			out.weights = PackedFloat32Array(a[Mesh.ARRAY_WEIGHTS])
	for i in normal.size():
		normal[i] = normal[i].normalized()
	out.merge({"vertex": vertex, "normal": normal, "index": index})
	return out


func _write(name: String, parts: Dictionary) -> void:
	var blob := PackedByteArray()
	var index := {}
	for part: String in parts:
		index[part] = {}
		for k: String in parts[part]:
			var bytes: PackedByteArray = parts[part][k].to_byte_array()
			index[part][k] = [blob.size(), bytes.size()]
			blob.append_array(bytes)
	FileAccess.open(OUT + name + ".bin", FileAccess.WRITE).store_buffer(blob)
	FileAccess.open(OUT + name + ".json", FileAccess.WRITE).store_string(JSON.stringify(index, " "))
