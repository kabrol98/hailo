"""Blender 5.3 study. Metres, +X forward, Z up. Run from repository root."""
from pathlib import Path
import math
import sys

import bpy
import numpy as np
from mathutils import Vector as V, Matrix, Quaternion

out = Path("build/shearjaw").resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24
scene.frame_end = 48
scene.render.engine = 'CYCLES'
scene.cycles.samples = 5
scene.cycles.use_denoising = True
scene.cycles.use_adaptive_sampling = False
scene.render.resolution_percentage = 100
scene.render.resolution_x, scene.render.resolution_y = 900, 600
scene.world = bpy.data.worlds.new("Softbox")
scene.world.color = (.29,.32,.38)
scene.render.film_transparent = False


def material(name, rgb, rough=.52, metal=0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb,1)
    m.roughness, m.metallic = rough, metal
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    for field, value in [('Base Color',(*rgb,1)),('Roughness',rough),('Metallic',metal)]:
        bs.inputs[field].default_value = value
    return m


skin = material("Clay",(.38,.36,.33))
plate = material("Scutes",(.16,.19,.20),.36)
horn = material("Horn",(.67,.59,.46),.32)
mouth = material("Mucosa",(.12,.075,.065),.32)
black = material("Recess",(.009,.007,.006),.24)
eye = material("Iris",(.94,.39,.045),.22)
metal = material("Spitter",(.36,.27,.15),.31,.7)
floor = material("Cyclorama",(.18,.20,.23))
bones = {}
parts = {}
flesh = []


def bone(name, a, b, parent=None):
    bones[name] = (V(a),V(b),parent)
    return name


def mesh(name, verts, faces, mat, joint):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces)
    data.update()
    obj = bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    data.materials.append(mat)
    data.polygons.foreach_set("use_smooth",[True]*len(data.polygons))
    if joint is None:
        flesh.append(obj)
    else:
        parts[obj] = joint
    return obj


def tube(name, path, mat=skin, joint=None, axis=(0,1,0), n=32):
    # Cross-sections normal to the centreline. First radius follows the guide.
    verts, faces = [], []
    for i,row in enumerate(path):
        p = V(row[:3])
        d = (V(path[min(i+1,len(path)-1)][:3])-V(path[max(0,i-1)][:3])).normalized()
        v = d.cross(V(axis)).normalized()
        u = v.cross(d)
        for k in range(n):
            t = math.tau*k/n
            verts.append(p+u*(row[3]*math.cos(t))+v*(row[-1]*math.sin(t)))
            if i:
                a = (i-1)*n+k
                b = (i-1)*n+(k+1)%n
                faces.append((a,b,b+n,a+n))
    faces.extend([tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))])
    return mesh(name,verts,faces,mat,joint)


def oval(name,p,r,mat=skin,joint=None,tilt=0):
    rot = Matrix.Rotation(tilt,3,'Y')
    path = []
    for t in np.linspace(-1.55,1.55,15):
        path.append((* (V(p)+rot@V((r[0]*math.sin(t),0,0))),r[1]*math.cos(t),r[2]*math.cos(t)))
    return tube(name,path,mat,joint,n=24)


hip, chest, skull = (-.25,0,.71),(.16,0,.87),(.34,0,.86)
bone('Pelvis',hip,chest)
bone('Neck',chest,skull,'Pelvis')
bone('Skull',skull,(.68,0,.86),'Neck')
hinge = (.395,0,.787)
bone('Jaw',hinge,(.65,0,.74),'Skull')
tube("Trunk",[(-.45,0,.69,.065),(-.37,0,.71,.175,.17),(-.23,0,.71,.198,.185),
    (-.09,0,.74,.15,.168),(.04,0,.80,.212,.218),(.16,0,.852,.241,.229),
    (.26,0,.86,.193,.181),(.385,0,.858,.133,.126),(.46,0,.86,.082)])
tube("Face",[(.30,0,.87,.11),(.397,0,.871,.175,.14),(.48,0,.86,.188,.127),
    (.572,0,.844,.157,.10),(.65,0,.828,.114,.069),(.699,0,.818,.068,.039)])
tube("Mandible",[(.374,0,.789,.085,.047),(.45,0,.741,.132,.064),(.57,0,.716,.114,.045),
    (.641,0,.717,.076,.035),(.66,0,.73,.044,.019)],skin,'Jaw')
oval("Tongue",(.54,0,.754),(.115,.087,.019),mouth,'Jaw')
oval("Palate",(.545,0,.775),(.137,.106,.023),mouth,'Skull')
tube("Chin hook",[(.626,0,.707,.026),(.664,0,.722,.02),(.684,0,.746,.012),(.688,0,.77,.001)],horn,'Jaw')
tube("Crown",[(.29,0,1.028,.045,.008),(.394,0,.989,.178,.039),(.488,0,.964,.207,.041),
    (.565,0,.938,.175,.037),(.665,0,.885,.091,.024),(.70,0,.86,.02,.005)],plate,'Skull')
for s in (-1,1):
    oval("Naris",(.677,s*.071,.834),(.019,.011,.008),black,'Skull',.2)
    tube("Saber",[(.527,s*.142,.813,.04),(.557,s*.151,.779,.036),
        (.59,s*.146,.716,.026),(.632,s*.121,.676,.017),(.678,s*.083,.658,.001)],horn,'Skull')
    for i in range(6):
        x = .477+.031*i
        y = s*(.106-.002*i*i)
        tube("Tooth",[(x,y,.786,.014),(x+.007,y,.747+.006*(i%2),.0005)],horn,'Skull')
    for i,(x,y,z,r) in enumerate([(.588,.137,.864,.029),(.514,.178,.892,.022),(.524,.171,.844,.019)]):
        normal = V((.68,s*.73,0)) if not i else V((.25,s*.968,0))
        p = V((x,s*y,z))
        oval("Orbit",p,(r*1.5,r*1.28,r*1.24),plate,'Skull')
        oval("Amber",p+normal*r*.53,(r,r,r),eye,'Skull')
        oval("Pupil",p+normal*r*1.43,(r*.31,r*.31,r*.59),black,'Skull')
        # Sculpt upper and lower lids around each cornea.
        tangent = V((-normal.y,normal.x,0))
        for sign in (-1,1):
            rim = []
            for t in np.linspace(-1.48,1.48,13):
                q = p + normal*r*(.84+.31*math.cos(t)) + tangent*r*1.08*math.sin(t)
                q.z += sign*r*.72*math.cos(t)
                rim.append((*q,r*(.14+.13*math.cos(t))))
            tube("Lid",rim,skin,'Skull',normal)
    tube("Temple",[(.258,s*.224,1.022,.002),(.349,s*.198,.978,.04,.026),
        (.452,s*.188,.951,.051,.032),(.545,s*.163,.926,.028,.017),(.61,s*.124,.896,.007)],plate,'Skull')
    for i in range(3):
        tube("Throat fold",[(.31+i*.027,s*.123,.897,.013),(.324+i*.027,s*.143,.819,.017),
            (.35+i*.027,s*.092,.754,.011)],skin,'Neck')
    side = '.L' if s==1 else '.R'
    def point(x,y,z):
        return (x,s*y,z)
    shoulder, elbow, wrist = point(.16,.237,.852),point(.106,.398,.506),point(.442,.407,.257)
    knee, hock, ball = point(-.044,.256,.43),point(-.375,.265,.217),point(-.268,.265,.06)
    leg = bone('Thigh'+side,point(-.25,.14,.71),knee,'Pelvis')
    shin = bone('Shin'+side,knee,hock,leg)
    heel = bone('Heel'+side,hock,ball,shin)
    foot = bone('Foot'+side,ball,point(-.11,.265,.06),heel)
    arm = bone('Arm'+side,shoulder,elbow,'Pelvis')
    fore = bone('Forearm'+side,elbow,wrist,arm)
    hand = bone('Palm'+side,wrist,point(.497,.407,.155),fore)
    tube("Quadriceps",[(-.30,s*.217,.715,.078),(-.194,s*.309,.603,.074),
        (-.087,s*.315,.484,.059),(-.06,s*.287,.439,.042)])
    tube("Extensor",[(.105,s*.415,.528,.045),(.189,s*.467,.453,.032),
        (.353,s*.447,.321,.018),(.424,s*.423,.276,.014)])
    tube("Haunch",[(-.374,s*.147,.762,.061),(-.276,s*.17,.694,.151,.176),
        (-.18,s*.216,.592,.148,.165),(-.088,s*.254,.484,.108,.115),(*knee,.081),(-.047,s*.259,.38,.048)])
    tube("Calf",[(*knee,.077),(-.13,s*.26,.373,.087,.104),(-.23,s*.265,.32,.071,.084),
        (-.346,s*.265,.242,.045),(-.405,s*.265,.216,.035)])
    tube("Achilles",[(-.408,s*.265,.24,.027),(*hock,.051),(-.313,s*.265,.123,.042),(*ball,.055)])
    oval("Instep",point(-.231,.265,.055),(.099,.075,.051))
    tube("Deltoid",[(.16,s*.172,.917,.083),(*shoulder,.131,.137),(.137,s*.314,.741,.119,.124),
        (.111,s*.372,.598,.077,.092),(*elbow,.068),(.111,s*.397,.467,.033)])
    tube("Ulna",[(*elbow,.068),(.177,s*.408,.456,.083,.089),(.287,s*.411,.382,.064,.067),
        (.407,s*.407,.284,.04),(*wrist,.047)])
    oval("Knuckles",point(.472,.407,.201),(.081,.076,.044),tilt=1.01)
    oval("Palm cushion",point(.409,.407,.195),(.042,.059,.045))
    oval("Palm heel",point(.437,.407,.206),(.048,.062,.055))
    for i in (-1,0,1):
        y = s*(.265+i*.054)
        x = -.121-.025*abs(i)
        tube("Toe",[(-.233,y,.058,.035),(x-.04,y,.04,.037),(x,y,.039,.028)])
        tube("Talon",[(x-.021,y,.046,.026),(x+.011,y,.04,.02),(x+.045,y,.006,.002)],horn,foot)
        base = V(point(.492,.407+i*.048,.169))
        mid = base+V((.048-.017*abs(i),s*i*.024,-.059))
        tip = mid+V((-.004,s*i*.01,-.048+.012*abs(i)))
        digit = bone(f'Digit{i}'+side,base,mid,hand)
        end = bone(f'Tip{i}'+side,mid,tip,digit)
        tube("Finger",[(*base,.029),(*mid,.022),(*tip,.019)])
        oval("Pad",tip,(.021,.021,.021))
        tube("Hook",[(*tip,.018),(*(tip+V((.001,0,-.026))),.014),
            (*(tip+V((-.014,0,-.046))),.008),(*(tip+V((-.036,0,-.058))),.001)],horn,end)
    # Layered, thin lanceolate shoulder shells with a raised central vein.
    for j in range(2):
        path = [(.286,.246,.865,.015,.006),(.20,.268,.945,.102,.041),
                (.105,.299,1.026,.126,.05),(.005,.338,1.097,.087,.033),
                (-.068,.36,1.161,.052,.02),(-.186,.387,1.237,.002,.001)]
        path = [(x-.071*j,s*(y-.028*j),z-.072*j,w*(1-.24*j),h) for x,y,z,w,h in path]
        tube("Scapular blade",path,plate,'Pelvis',(0,s,.33))
        tube("Keel",[(x,y+s*h*.6,z+h*.85,w*.14,h*.31) for x,y,z,w,h in path],plate,'Pelvis')
oval("Saddle",(.081,0,1.049),(.145,.115,.069),plate,'Pelvis')
for a,b,r,m in [(-.087,.165,.061,metal),(.155,.393,.038,metal),(.357,.414,.047,metal),
                (.413,.416,.035,black),(-.06,-.033,.068,plate),(.099,.126,.066,plate),(.21,.225,.044,plate)]:
    tube("Spitter",[(a,0,1.136,r),(b,0,1.136,r)],m,'Pelvis',n=32)

def select(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


select(flesh)
bpy.ops.object.join()
body = flesh[0]
body.name = "Shearjaw • continuous skin"
body.data.remesh_voxel_size = .006
bpy.ops.object.voxel_remesh()
for kind,settings in [('SMOOTH',dict(factor=.75,iterations=6)),('DECIMATE',dict(ratio=.37))]:
    mod = body.modifiers.new(kind,kind)
    for key,val in settings.items():
        setattr(mod,key,val)
    bpy.ops.object.modifier_apply(modifier=mod.name)
body.data.polygons.foreach_set("use_smooth",[True]*len(body.data.polygons))
rig = bpy.data.objects.new('Shearjaw',bpy.data.armatures.new('Skeleton'))
scene.collection.objects.link(rig)
select([rig])
bpy.ops.object.mode_set(mode='EDIT')
for name,(a,b,parent) in bones.items():
    e = rig.data.edit_bones.new(name)
    e.head,e.tail = a,b
    if parent:
        e.parent = rig.data.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')
rig.data.display_type = 'STICK'
# Inverse distance skinning with narrower influence for small end joints.
verts = np.array([v.co[:] for v in body.data.vertices])
weights = []
for name,(a,b,_) in bones.items():
    d = np.array(b-a)
    rel = verts-np.array(a)
    t = np.clip(np.sum(rel*d,axis=1)/d.dot(d),0,1)
    dist = np.linalg.norm(rel-t[:,None]*d,axis=1)
    width = .032 if name.startswith(('Digit','Tip')) else .06 if name.startswith(('Palm','Foot','Heel')) else .106
    w = (dist**2+width**2*.23)**-3
    if name.startswith('Palm'):
        w *= 3.5
    if name=='Jaw':
        w[:] = 0
    if name.endswith(('.L','.R')):
        w[verts[:,1]*(1 if name.endswith('.L') else -1)<0] = 0
    weights.append(w)
weights = np.stack(weights,axis=1)
ids = np.argsort(weights,axis=1)[:,-4:]
groups = [body.vertex_groups.new(name=k) for k in bones]
for i,row in enumerate(ids):
    fractions = weights[i,row]
    fractions[fractions<fractions.max()*.018] = 0
    for j,w in zip(row,fractions/fractions.sum()):
        if w:
            groups[j].add([i],float(w),'REPLACE')
body.modifiers.new('Skin','ARMATURE').object = rig
body.modifiers['Skin'].use_deform_preserve_volume = True
for obj,name in parts.items():
    obj.vertex_groups.new(name=name).add(list(range(len(obj.data.vertices))),1,'REPLACE')
    obj.modifiers.new('Attachment','ARMATURE').object = rig
    obj.parent = rig
body.parent = rig
print('SKIN',len(verts),len(bones),flush=True)


def aim(obj,target):
    obj.rotation_euler = (V(target)-obj.location).to_track_quat('-Z','Y').to_euler()


def camera(name,p,target,lens):
    bpy.ops.object.camera_add(location=p)
    cam = bpy.context.object
    cam.name = name
    cam.data.lens = lens
    aim(cam,target)
    return cam


bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.003))
ground = bpy.context.object
ground.data.materials.append(floor)
for p,power,size,color in [((4,-3,5),540,4,(1,.88,.76)),((-2,2,4),690,3,(.78,.89,1)),((3,4,2),160,3,(1,.95,.91))]:
    bpy.ops.object.light_add(type='AREA',location=p)
    lamp = bpy.context.object
    lamp.data.energy,lamp.data.shape,lamp.data.size,lamp.data.color = power,'DISK',size,color
    aim(lamp,(0,0,.6))
hero = camera('Portrait',(2.47,-2.95,1.42),(.105,0,.54),52)
sidecam = camera('Track',(0,-5,1.12),(0,0,.97),44)
player = camera('Player',(2.24,0,1.62),(0,0,.98),24)
scene.camera = hero


def render(tag):
    scene.render.filepath = str(out/(tag+'.png'))
    bpy.ops.render.render(write_still=True)


if '--portrait' in sys.argv:
    scene.cycles.samples = 12
    scene.render.resolution_x,scene.render.resolution_y = 1440,960
    render('portrait')
    sys.exit(0)

def ease(frame, keys):
    for (a,x),(b,y) in zip(keys,keys[1:]):
        if frame <= b:
            t = max(0,(frame-a)/(b-a))
            return x+(y-x)*t*t*(3-2*t)
    return keys[-1][1]


def rotate(angle):
    return Matrix.Rotation(math.radians(angle),3,'Y')


def solve(a,b,c,start,end,pole):
    # Two links, fixed lengths even for unreachable targets.
    l,r = (b-a).length,(c-b).length
    d = (end-start).normalized()
    dist = min(l+r-.0001,max(abs(l-r)+.0001,(end-start).length))
    along = (l*l-r*r+dist*dist)/(2*dist)
    offset = (V(pole)-d*d.dot(V(pole))).normalized()
    return start+d*along+offset*math.sqrt(max(0,l*l-along*along)),start+d*dist


def transform(origin,rotation,point):
    return Matrix.Translation(point) @ rotation.to_4x4() @ Matrix.Translation(-origin)


def link(joint,p,q):
    a,b,_ = bones[joint]
    rot = (b-a).rotation_difference(q-p).to_matrix()
    pose[joint] = transform(a,rot,p)


def pivot(joint,deg):
    a,_,parent = bones[joint]
    pose[joint] = pose[parent] @ transform(a,rotate(deg),a)


def key_pose(f):
    for name,mat in pose.items():
        pb = rig.pose.bones[name]
        rest = pb.bone.matrix_local
        parent = bones[name][2]
        local = rest.inverted() @ (pose[parent].inverted() if parent else Matrix.Identity(4)) @ mat @ rest
        pb.matrix_basis = local
        for channel in ('location','rotation_quaternion'):
            pb.keyframe_insert(data_path=channel,frame=f)


for f in range(1,49):
    scene.frame_set(f)
    curve = lambda *keys: ease(f,keys)
    t = max(0,min(15,f-14))/24
    travel = (t-.625)*6.4
    lift = 5*t-8*t*t
    load = curve((1,0),(6,0),(12,1),(16,0),(28,0),(32,.78),(41,0),(48,0))
    fly = curve((13,0),(19,1),(23,1),(29,0))
    reach = curve((15,0),(21,1),(24,1),(30,0))
    settle = curve((28,0),(32,1),(40,0))
    yaw = curve((1,0),(8,-3),(14,0),(23,3),(30,9),(40,0))
    root = V(hip)+V((travel-.122*load+.235*settle,0,lift-.285*load+.038*fly))
    rot = Matrix.Rotation(math.radians(yaw),3,'Z') @ rotate(6*load+11*settle+8*fly)
    pose = {'Pelvis':transform(V(hip),rot,root)}
    pivot('Neck',-6*load-6*fly-7*settle)
    pivot('Skull',-6*fly-5*settle)
    pivot('Jaw',curve((1,2),(10,0),(17,39),(25,32),(31,17),(38,0),(45,5),(48,2)))
    for s in (-1,1):
        suffix = '.L' if s==1 else '.R'
        thigh,shin,heel,foot,arm,fore,palm = [k+suffix for k in ('Thigh','Shin','Heel','Foot','Arm','Forearm','Palm')]
        a,b,_ = bones[thigh]
        c,d,_ = bones[heel]
        start = pose['Pelvis']@a
        lag = 3 if s==1 else 0
        trail = ease(f,[(14,0),(19,1),(22+lag,1),(29+lag,0)])
        ankle = V((travel,0,lift))+d+V((-.69*trail,0,(.42+.075*s)*trail))
        ankle_rot = rotate(58*trail+21*load)
        k,h = solve(a,b,c,start,ankle-ankle_rot@(d-c),(1,s*.26,.22))
        link(thigh,start,k)
        link(shin,k,h)
        pose[heel] = transform(c,ankle_rot,h)
        pose[foot] = transform(d,rotate(59*trail),pose[heel]@d)
        a,b,_ = bones[arm]
        c = bones[palm][0]
        start = pose['Pelvis']@a
        brace = curve((24,0),(29,1),(33,1),(40,0)) if s<0 else 0
        sweep = curve((22,0),(30,1),(38,0)) if s>0 else 0
        target = V((travel,0,lift))+c+V(((.49-.12*(s>0))*reach-.24*load-.46*sweep,s*(.045*reach+.25*sweep),
                    (.49+.14*s)*reach+.34*sweep-.055*load+.03*curve((33,0),(37,1),(40,0))))
        target = target.lerp(V((.543,-.383,.106)),brace)
        e,w = solve(a,b,c,start,target,(-.85,s*.52,-.24))
        link(arm,start,e)
        link(fore,e,w)
        pose[palm] = transform(c,rotate(-67*reach-35*load*(1-brace)-62*brace+48*sweep),w)
        oval("Palm cushion",point(.409,.407,.195),(.042,.059,.045))
    oval("Palm heel",point(.437,.407,.206),(.048,.062,.055))
    for i in (-1,0,1):
            pivot(f'Digit{i}'+suffix,17*load*(1-brace)-28*reach-30*brace)
            pivot(f'Tip{i}'+suffix,12*load*(1-brace)-15*reach-12*brace)
    key_pose(f)
    sidecam.location.x = travel+.13
    sidecam.location.z = 1.12+.32*lift
    sidecam.keyframe_insert(data_path='location',frame=f)
    aim(player,(travel+.18,0,.66+.66*lift-.18*load))
    player.keyframe_insert(data_path='rotation_euler',frame=f)
rig.animation_data.action.name = 'Shearjaw • coil / pounce / catch'
for f,label in [(1,'Track'),(12,'Coil'),(14,'Launch'),(21,'Reach'),(29,'Contact'),(32,'Absorb'),(42,'Recover')]:
    scene.timeline_markers.new(label,frame=f)
scene.frame_set(44)
scene.camera = sidecam
select([rig,body,*parts])
bpy.ops.export_scene.gltf(filepath=str(out/'Shearjaw.glb'),use_selection=True,export_animation_mode='SCENE',export_force_sampling=True)
select([rig])
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Shearjaw.blend'))
if '--check' in sys.argv:
    scene.render.resolution_x,scene.render.resolution_y = 600,400
    scene.cycles.samples = 3
    for i,cam in enumerate([sidecam,player]):
        scene.camera = cam
        for f in [12,21,29,32,44]:
            scene.frame_set(f)
            render(f'test{i}-{f}')
