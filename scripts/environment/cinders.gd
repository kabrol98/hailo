extends RefCounted
## Show the extent of the four existing fire hazards. Shorter jets at the
## edge leave the route along either wall visible at player height.
const Shaders = preload("res://scripts/shaders.gd")

var st := SurfaceTool.new()
var rng := RandomNumberGenerator.new()


static func plume() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/charring.gdshader")
	mat.set_shader_parameter("ash",load("res://assets/environment/silt.png"))
	return mat


func scatter(arena: Node, sites: Array) -> void:
	var flame := ShaderMaterial.new()
	flame.shader = preload("res://scripts/environment/ember.gdshader")
	flame.set_shader_parameter("wisps",Shaders.noise_tex(Color.BLACK,Color.WHITE,0.052,256))
	for site: Array in sites:
		var p: Vector3 = site[0]
		var radius: float = site[1]
		rng.seed = 8186 + roundi(p.x) * 7813 + roundi(p.z) * 31
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 57:
			var angle := 2.399963 * i + rng.randf_range(-0.124,0.124)
			var dist := pow(i/57.0,0.473)
			var point := p + Vector3(sin(angle),0,cos(angle)) * (0.871*dist*radius)
			var height := (1.69*(1.0-dist) + 0.352) * rng.randf_range(0.645,1.385)
			var spread := minf(radius*0.22, height * rng.randf_range(0.311,0.694))
			point.y = arena.height_at(point.x,point.z)
			_curl(point-p,spread,height)
		st.index()
		var node := MeshInstance3D.new()
		node.mesh = st.commit()
		node.material_override = flame
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = p
		node.extra_cull_margin = 3.4
		node.visibility_range_end = 84.0
		node.visibility_range_end_margin = 3.0
		arena.deco.add_child(node)
		arena.roads.scorch(p,1.43*radius)


func _curl(center: Vector3, spread: float, height: float) -> void:
	st.set_uv2(Vector2(spread,height))
	st.set_color(Color(rng.randf(),rng.randf(),rng.randf()))
	for k: int in [0,1,2,2,1,3]:
		st.set_uv(Vector2(k%2, 1 if k>1 else 0))
		st.add_vertex(center)
