extends Node3D
## Something under the canopy, long enough to pull a ship out of the sky.
## A chain of tapering joints that uncoils upwards.

const Shaders = preload("res://scripts/shaders.gd")
const JOINTS := 22

var _joints: Array[Node3D] = []
var _seg := 1.5


func build(tall: float) -> void:
	_seg = tall / JOINTS
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("2a1420")
	skin.roughness = 0.45
	skin.rim_enabled = true
	skin.rim = 0.6
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.3, 0.6) * 2.4
	var at: Node3D = self
	for i in JOINTS:
		var k := float(i) / JOINTS
		var r := lerpf(1.5, 0.18, k)
		var j := Node3D.new()
		at.add_child(j)
		if i > 0:
			j.position.y = _seg
		var m := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = r
		c.height = _seg + r * 1.8
		c.radial_segments = 14
		c.rings = 3
		m.mesh = c
		m.material_override = skin
		m.position.y = _seg * 0.5
		j.add_child(m)
		if i % 2 == 1:
			# lit pores up the inside of it
			var p := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = r * 0.24
			s.height = r * 0.48
			p.mesh = s
			p.material_override = glow
			p.position = Vector3(-r * 0.9, _seg * 0.5, 0)
			j.add_child(p)
		_joints.append(j)
		at = j


## 0 coiled below the trees, 1 at full stretch.
func reach(k: float, t: float) -> void:
	visible = k > 0.01
	scale = Vector3(1, 0.15 + 0.85 * k, 1)
	for i in _joints.size():
		var f := float(i) / JOINTS
		_joints[i].rotation.z = (1.0 - k) * 0.42 * f + sin(t * 2.2 - f * 5.0) * 0.035
		_joints[i].rotation.x = cos(t * 1.7 - f * 4.0) * 0.03 + f * f * 0.06
