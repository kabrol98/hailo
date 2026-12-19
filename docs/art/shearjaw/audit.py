"""Check the deformed mesh, including individual nails, at each rendered frame."""
import bpy
import numpy as np

scene = bpy.context.scene
graph = bpy.context.evaluated_depsgraph_get()
loose = [o.name for o in scene.objects if o.type == 'MESH' and not o.parent]
assert loose == ['Studio floor'], loose
rig = scene.objects['Shearjaw']
scene.frame_set(1)
digits = {b.name: b.rotation_quaternion.copy() for b in rig.pose.bones
          if b.name.startswith(('Digit','Tip'))}
assert len(digits) == 12
scene.frame_set(21)
for name, start in digits.items():
    assert start.rotation_difference(rig.pose.bones[name].rotation_quaternion).angle > .15, name

for frame in range(1,scene.frame_end+1):
    scene.frame_set(frame)
    lowest = {}
    for obj in scene.objects:
        if obj.type != 'MESH' or not obj.parent:
            continue
        evaluated = obj.evaluated_get(graph)
        coords = np.empty(len(evaluated.data.vertices)*3,dtype=np.float32)
        evaluated.data.vertices.foreach_get('co',coords)
        assert np.isfinite(coords).all()
        world_z = np.array(evaluated.matrix_world[2])
        z = coords.reshape(-1,3) @ world_z[:3] + world_z[3]
        lowest[obj.name] = z.min()
        if obj.name.startswith('Shearjaw'):
            xyz = coords.reshape(-1,3)
            near = xyz[(xyz[:,1]<-.25) & (xyz[:,0]>.36)]
            if 29 <= frame <= 33:
                clearance = near[:,2].min()
                print('Brace',frame,round(clearance*1000,2),'mm')
                assert clearance < .005, (frame,clearance)
    name = min(lowest,key=lowest.get)
    print(frame,name,round(lowest[name]*1000,2),'mm')
    assert lowest[name] >= -.001, (frame,name,lowest[name])
