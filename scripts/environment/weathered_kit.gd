extends "res://scripts/field_kit.gd"
## Dented enamel with exposed metal and build-up on the lower panels.


static func fuel_shell() -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/fuel.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	return mat


func _finish() -> ArrayMesh:
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/coating.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	mesh.surface_set_material(0, mat)
	return mesh
