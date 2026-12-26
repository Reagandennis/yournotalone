
import bpy, sys, math, os
from mathutils import Vector, Matrix
argv = sys.argv[sys.argv.index('--')+1:]
variant, name, hexcol, out, res, samples = argv[0], argv[1], argv[2], argv[3], int(argv[4]), int(argv[5])

for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
sc = bpy.context.scene
clay = variant == 'clay'

def lin(h):
    h=h.lstrip('#'); v=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return [x/12.92 if x<=0.04045 else ((x+0.055)/1.055)**2.4 for x in v]

def mat(name, col, rough, stone):
    m=bpy.data.materials.new(name); m.use_nodes=True
    nt=m.node_tree; b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
    c=(*lin(col),1)
    b.inputs['Base Color'].default_value=c
    b.inputs['Roughness'].default_value=rough
    if stone:
        tc=nt.nodes.new('ShaderNodeTexCoord')
        nz=nt.nodes.new('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value=1.6; nz.inputs['Detail'].default_value=9; nz.inputs['Roughness'].default_value=.62
        nt.links.new(tc.outputs['Object'], nz.inputs['Vector'])
        ao=nt.nodes.new('ShaderNodeAmbientOcclusion'); ao.inputs['Distance'].default_value=.35
        ramp=nt.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].position=.35; ramp.color_ramp.elements[1].position=.72
        dark=[x*.90 for x in c[:3]]; light=[min(1,x*1.06+.012) for x in c[:3]]
        ramp.color_ramp.elements[0].color=(*dark,1); ramp.color_ramp.elements[1].color=(*light,1)
        nt.links.new(nz.outputs[0], ramp.inputs[0])
        mix=nt.nodes.new('ShaderNodeMix'); mix.data_type='RGBA'
        cin=[i for i in mix.inputs if i.type=='RGBA']; fac=next(i for i in mix.inputs if i.type=='VALUE')
        cin[0].default_value=(*[x*.38 for x in c[:3]],1)
        nt.links.new(ramp.outputs[0], cin[1]); nt.links.new(ao.outputs['AO'], fac)
        nt.links.new(next(o for o in mix.outputs if o.type=='RGBA'), b.inputs['Base Color'])
        fine=nt.nodes.new('ShaderNodeTexNoise'); fine.inputs['Scale'].default_value=22; fine.inputs['Detail'].default_value=6
        nt.links.new(tc.outputs['Object'], fine.inputs['Vector'])
        bump=nt.nodes.new('ShaderNodeBump'); bump.inputs['Strength'].default_value=.10; bump.inputs['Distance'].default_value=.05
        nt.links.new(fine.outputs[0], bump.inputs['Height']); nt.links.new(bump.outputs[0], b.inputs['Normal'])
    return m

M = mat('body', hexcol, .5 if clay else .62, not clay)

def add(me, name, m=M, smooth=True):
    o=bpy.data.objects.new(name, me); sc.collection.objects.link(o)
    me.materials.append(m)
    if smooth:
        for p in me.polygons: p.use_smooth=True
    return o

def lathe(profile, seg=160, rf=None, name='lathe'):
    vs=[];fs=[]
    for r,z in profile:
        for i in range(seg):
            a=2*math.pi*i/seg
            rr=rf(r,z,a) if rf else r
            vs.append((rr*math.cos(a), rr*math.sin(a), z))
    n=len(profile)
    for j in range(n-1):
        for i in range(seg):
            k=(i+1)%seg
            fs.append((j*seg+i, j*seg+k, (j+1)*seg+k, (j+1)*seg+i))
    fs.append(tuple(range(seg-1,-1,-1))); fs.append(tuple((n-1)*seg+i for i in range(seg)))
    me=bpy.data.meshes.new(name); me.from_pydata(vs,[],fs); me.update()
    return add(me,name)

def arc(rc,zc,rad_r,rad_z,a0,a1,n=18):
    return [(rc+rad_r*math.cos(math.radians(a0+(a1-a0)*i/n)), zc+rad_z*math.sin(math.radians(a0+(a1-a0)*i/n))) for i in range(n+1)]

def box(w,d,z0,z1,bev,name='box'):
    x,y=w,d
    vs=[(sx*x,sy*y,z) for z in (z0,z1) for sx,sy in ((-1,-1),(1,-1),(1,1),(-1,1))]
    fs=[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    me=bpy.data.meshes.new(name); me.from_pydata(vs,[],fs)
    o=add(me,name); b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=6; b.limit_method='NONE'
    return o

def ball(loc, s, rot=None, m=M):
    import bmesh
    bm=bmesh.new(); bmesh.ops.create_uvsphere(bm,u_segments=20,v_segments=12,radius=1)
    me=bpy.data.meshes.new('ball'); bm.to_mesh(me); bm.free()
    o=add(me,'ball',m); 
    T=Matrix.Translation(loc)@(rot if rot else Matrix.Identity(4))@Matrix.Diagonal((*s,1)); o.matrix_world=T
    return o

def tube(pts, radii, m=M, name='tube', cyclic=False):
    cu=bpy.data.curves.new(name,'CURVE'); cu.dimensions='3D'; cu.bevel_depth=1; cu.bevel_resolution=6; cu.use_fill_caps=True
    sp=cu.splines.new('POLY'); sp.points.add(len(pts)-1)
    for p,q,r in zip(sp.points,pts,radii): p.co=(*q,1); p.radius=r
    sp.use_smooth=True; sp.use_cyclic_u=cyclic
    o=bpy.data.objects.new(name,cu); sc.collection.objects.link(o); cu.materials.append(m)
    return o

# heights
S0 = 1.8
SH = 5.0 if clay else 9.5
S1 = S0+SH
D = S1-11.3          # shift for the capital, measured on a 13.2 tall column

# plinth and Attic base
box(1.63,1.63,0,.5,.13 if clay else .035)
prof=[(1.2,.48)]+arc(1.22,.81,.30,.31,-90,90)
prof+= [(1.26,1.12),(1.26,1.19)] + [(1.26-.12*math.sin(math.pi*t/10), 1.19+.17*t/10) for t in range(1,10)] + [(1.2,1.36)]
prof+= arc(1.08,1.52,.19,.16,-90,90) + [(1.09,1.68),(1.09,1.77),(1.02,1.82)]
lathe(prof)

# shaft
NF = 14 if clay else 24
top_r=.93
def e_at(z, lo, hi, hw):
    d=min(z-lo,hi-z)
    if d<=0: return 0
    if d>=hw: return 1
    return math.sqrt(max(0,1-((hw-d)/hw)**2))
f_lo, f_hi = S0+.16, (S0+SH*.47 if clay else S1-.12)
def flute(r,z,a):
    pitch=2*math.pi/NF
    u=((a+math.pi/2)/pitch)%1.0*2-1    # a rib or a flute centred at the front
    w=.80
    e=e_at(z,f_lo,f_hi,w*math.pi/NF)
    v=e*e-(u/w)**2
    return r-(.062 if clay else .085)*(24/NF)**.4*math.sqrt(v) if v>0 else r
zs=[]
def seg_z(a,b,n): zs.extend([a+(b-a)*i/n for i in range(n)])
seg_z(S0-.02,f_lo-.01,3); seg_z(f_lo-.01,f_lo+.3,40); seg_z(f_lo+.3,f_hi-.3,40); seg_z(f_hi-.3,f_hi+.01,40); seg_z(f_hi+.01,S1,24 if clay else 4); zs.append(S1+.02)
def sr(z):
    t=max(0,(z-S0)/SH); return 1.0-(1-top_r)*t**1.6
lathe([(sr(z),z) for z in zs], seg=NF*(26 if clay else 18), rf=flute, name='shaft')

# astragal, necking
lathe([(.9,11.28+D)]+arc(.98,11.44+D,.13,.13,-90,90)+[(.98,11.6+D),(.95,11.62+D)])
lathe([(.94,11.55+D),(.95,11.75+D),(.98,12.0+D),(1.03,12.16+D),(1.09,12.19+D),(1.09,12.24+D),(1.0,12.26+D)])

def onring(a,r,z): return Vector((r*math.cos(a), r*math.sin(a), z))
def frame(a, tilt=0, roll=0):
    return Matrix.Rotation(a-math.pi/2+math.pi,4,'Z')@Matrix.Rotation(tilt,4,'X')@Matrix.Rotation(roll,4,'Y')

if not clay:
    NL=16
    for i in range(NL):
        a=-math.pi/2+2*math.pi*(i)/NL
        for roll,l,h in ((0,.21,.0),(.42,.18,-.01),(-.42,.18,-.01),(.9,.13,-.05),(-.9,.13,-.05)):
            c=onring(a+roll*.075,.985,11.70+D+h)
            R=frame(a+roll*.075,0,roll)
            o=ball(c+R.to_3x3()@Vector((0,0,l)),(.043,.045,l),R)
        # arch between leaves
        a2=a+math.pi/NL
        pts=[onring(a2+.5*math.pi/NL*math.cos(t),1.005,11.86+D+.13*math.sin(t)) for t in [math.pi*k/10 for k in range(11)]]
        tube(pts,[.018]*11)
    # bead and reel
    NB=44
    for i in range(NB):
        a=-math.pi/2+2*math.pi*i/NB
        ball(onring(a,1.09,12.33+D),(.062,.055,.062) if i%2==0 else (.03,.045,.055),frame(a))
# echinus
lathe([(1.0,12.22+D),(1.04,12.42+D)]+[(1.04+.22*math.sin(math.pi/2*t/12),12.42+D+.42*t/12) for t in range(1,13)]+[(1.26,12.92+D)])
if not clay:
    NE=20
    for i in range(NE):
        a=-math.pi/2+2*math.pi*i/NE
        ball(onring(a,1.18,12.63+D),(.105,.10,.165),frame(a,-.35))
        pts=[onring(a+.142*math.sin(t),1.215-.10*(1-math.cos(t))/2,12.62+D+.03-.20*math.cos(t)*1.0+ .0) for t in [-2.35+4.7*k/20 for k in range(21)]]
        tube(pts,[.022]*21)
        a2=a+math.pi/NE
        ball(onring(a2,1.17,12.60+D),(.02,.03,.17),frame(a2,-.35))
else:
    NE=11
    for i in range(NE):
        a=-math.pi/2+2*math.pi*i/NE
        ball(onring(a,1.10,12.58+D),(.19,.16,.21),frame(a,-.3))

# volutes: a roll from front to back at each side, with a scroll on each face
VX,VZ,VR = (1.27,12.40+D,.50) if not clay else (1.27,12.34+D,.60)
Y=1.20
for sx in (-1,1):
    prof=[]
    for k in range(41):
        t=-1+2*k/40
        prof.append((VR*(.80+.17*abs(t)**2.2), t*(Y-.02)))
    o=lathe(prof,seg=96,name='bolster')
    o.matrix_world=Matrix.Translation((sx*VX,0,VZ))@Matrix.Rotation(math.pi/2,4,'X')
    for sy in (-1,1):
        turns=2.6 if not clay else 1.65
        n=150; pts=[];rad=[]
        lead=22
        # the band coming in under the abacus
        for k in range(lead):
            t=k/lead
            pts.append((sx*(VX*(.0+t)), sy*(Y+.0), VZ+VR*.93)); rad.append((.050 if not clay else .085))
        for k in range(n+1):
            t=k/n; th=math.pi/2-2*math.pi*turns*t
            r=VR*.93*((1-t)**1.12)*(.86)+VR*.93*.14*(1-t*.3)
            pts.append((sx*(VX+r*math.cos(th)), sy*Y, VZ+r*math.sin(th))); rad.append((.050-.022*t) if not clay else (.085-.03*t))
        tube(pts,rad,name='scroll')
        ball((sx*VX,sy*(Y+.0),VZ),(.085,.06,.085) if not clay else (.13,.09,.13))
# canalis: the slab between the scrolls
for sy in (-1,1):
    o=box(VX,.10,VZ+VR*.45,VZ+VR*.93,.03); o.location.y=sy*(Y-.10)
# abacus
if clay:
    box(1.66,1.46,12.84+D,13.22+D,.13)
else:
    box(1.50,1.36,12.86+D,12.96+D,.02)
    box(1.56,1.41,12.95+D,13.06+D,.035)
    box(1.63,1.47,13.05+D,13.20+D,.02)
TOP=13.22+D

# a sleeping face on the smooth part of the shaft
if clay:
    dark = '#151B33' if name!='navy' else '#F4EFE6'
    F=mat('face',dark,.6,False)
    zc=S0+SH*.735
    # for the app icon: a face this many times larger, drawn right under the
    # capital, so that it still reads at the size of a home screen
    big=float(argv[7]) if len(argv)>7 else 1
    if big!=1: zc=S1-.34-.36*big
    def on(x,z): 
        r=sr(z)+.004; return (x,-math.sqrt(max(0.0001,r*r-x*x)),z)
    w=.052*big
    face = argv[6] if len(argv)>6 else 'calm'
    def stroke(pts,w=w):
        tube(pts,[w]*len(pts),F)
        for p in (pts[0],pts[-1]): ball(p,(w,w,w),None,F)
    for ex in (-.36*big,.36*big):
        if face=='calm':
            stroke([on(ex+.17*big*math.cos(t),zc+big*(.24+.13*math.sin(t))) for t in [math.pi+math.pi*k/24 for k in range(25)]])
        elif face=='happy':
            stroke([on(ex+.17*big*math.cos(t),zc+big*(.14+.15*math.sin(t))) for t in [math.pi*k/24 for k in range(25)]])
        else:
            x,y,z=on(ex,zc+.22*big); ball((x,y,z),(.095*big,.05*big,.115*big),Matrix.Rotation(math.asin(ex/1.0),4,'Z'),F)
    a,b,h={'calm':(.44,.27,1.0),'happy':(.42,.34,1.0),'awake':(.26,.17,1.0),'steady':(.34,.10,1.0)}[face]
    stroke([on(a*big*math.cos(t),zc+big*(-.12+b*math.sin(t))) for t in [math.pi*1.07+math.pi*.86*k/30 for k in range(31)]])

# camera: long lens, a touch above the middle
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); sc.collection.objects.link(co); sc.camera=co
H=TOP; W=3.9
cam.lens=135; cam.sensor_fit='VERTICAL'; cam.sensor_height=24
frameH=H*1.05
dist=frameH/2/ math.tan(math.atan(12/135))
co.location=(0,-dist,H*.5+ (1.3 if clay else 1.0)); 
v=Vector((0,0,H*.5))-co.location; co.rotation_euler=v.to_track_quat('-Z','Y').to_euler()
sc.render.resolution_y=res; sc.render.resolution_x=int(res*W/frameH); sc.render.resolution_percentage=100

def light(loc,size,energy,col=(1,1,1)):
    l=bpy.data.lights.new('l','AREA'); l.size=size; l.energy=energy; l.color=col
    o=bpy.data.objects.new('l',l); sc.collection.objects.link(o); o.location=loc
    o.rotation_euler=(Vector((0,0,H*.55))-Vector(loc)).to_track_quat('-Z','Y').to_euler()
k=(H/13.2)**2
light((-9,-11,H+6),7 if clay else 4.5,(2600 if clay else 3600)*k)
light((11,-7,H*.45),9,(700 if clay else 520)*k)
light((5,9,H+3),5,1500*k)
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True
bg=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(1,1,1,1); bg.inputs[1].default_value=.42 if clay else .30

sc.render.engine='CYCLES'
try:
    p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='METAL'; p.get_devices()
    for d in p.devices: d.use=True
    sc.cycles.device='CPU'
except Exception as ex: print('cpu',ex)
sc.cycles.samples=samples; sc.cycles.use_denoising=True
sc.render.film_transparent=True
sc.view_settings.view_transform='Standard'; sc.view_settings.exposure=.42 if clay else .02
sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'
sc.render.filepath=out
bpy.ops.render.render(write_still=True)
print('DONE',out)
