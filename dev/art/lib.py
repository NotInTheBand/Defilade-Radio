# Small helpers for drawing with Blender from a script, for pieces.py.
import bpy,math,bmesh,sys
from mathutils import Vector
def reset(W,H,scale):
    bpy.ops.wm.read_factory_settings(use_empty=True); s=bpy.context.scene
    s.render.engine='CYCLES'; s.cycles.device='CPU'; s.cycles.samples=int(next((a[2:] for a in sys.argv if a.startswith('-s') and a[2:].isdigit()),64)); s.cycles.use_denoising=True; s.cycles.max_bounces=5
    s.render.film_transparent=True; s.render.resolution_x=int(W*scale); s.render.resolution_y=int(H*scale); s.render.image_settings.color_mode='RGBA'
    s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.62,.70,.80,1); w.node_tree.nodes['Background'].inputs[1].default_value=.42
    c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=max(W,H)/100; o=bpy.data.objects.new('c',c); o.location=(0,0,10); s.collection.objects.link(o); s.camera=o
    def area(loc,size,e,col):
        l=bpy.data.lights.new('l','AREA'); l.size=size; l.energy=e; l.color=col; o=bpy.data.objects.new('l',l); o.location=loc; o.rotation_euler=(Vector((0,0,0))-Vector(loc)).to_track_quat('-Z','Y').to_euler(); s.collection.objects.link(o)
    area((-3.2,4.6,5),1.6,420,(1,.95,.88)); area((4,1,4),3,70,(.75,.86,1))
M={}
def mat(n,col,rough=.5,metal=0,wear=None,grain=.02,emit=None,bump=.12,nscale=60):
    m=bpy.data.materials.new(n); m.use_nodes=True; t=m.node_tree; N=t.nodes; L=t.links; b=N['Principled BSDF']
    b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if emit: b.inputs['Emission Color'].default_value=(*emit[0],1); b.inputs['Emission Strength'].default_value=emit[1]
    tc=N.new('ShaderNodeTexCoord'); ns=N.new('ShaderNodeTexNoise'); ns.inputs['Scale'].default_value=nscale; ns.inputs['Detail'].default_value=6; L.new(tc.outputs['Object'],ns.inputs['Vector'])
    bp=N.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=bump; bp.inputs['Distance'].default_value=.01; L.new(ns.outputs['Fac'],bp.inputs['Height']); L.new(bp.outputs['Normal'],b.inputs['Normal'])
    big=N.new('ShaderNodeTexNoise'); big.inputs['Scale'].default_value=2.2; big.inputs['Detail'].default_value=8; L.new(tc.outputs['Object'],big.inputs['Vector'])
    r=N.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.3; r.color_ramp.elements[1].position=.7
    r.color_ramp.elements[0].color=(*[c*.82 for c in col],1); r.color_ramp.elements[1].color=(*[min(1,c*1.14) for c in col],1); L.new(big.outputs['Fac'],r.inputs['Fac']); out=r.outputs['Color']
    if wear:
        bv=N.new('ShaderNodeBevel'); bv.samples=8; bv.inputs['Radius'].default_value=.035
        g=N.new('ShaderNodeNewGeometry'); d=N.new('ShaderNodeVectorMath'); d.operation='DOT_PRODUCT'; L.new(bv.outputs[0],d.inputs[0]); L.new(g.outputs['True Normal'],d.inputs[1])
        n2=N.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value=9; n2.inputs['Detail'].default_value=10; L.new(tc.outputs['Object'],n2.inputs['Vector'])
        i=N.new('ShaderNodeMath'); i.operation='SUBTRACT'; i.inputs[0].default_value=1; L.new(d.outputs['Value'],i.inputs[1])
        p=N.new('ShaderNodeMath'); p.operation='MULTIPLY'; L.new(i.outputs[0],p.inputs[0]); L.new(n2.outputs['Fac'],p.inputs[1])
        k=N.new('ShaderNodeValToRGB'); k.color_ramp.elements[0].position=.055; k.color_ramp.elements[1].position=.10; L.new(p.outputs[0],k.inputs['Fac'])
        mx=N.new('ShaderNodeMix'); mx.data_type='RGBA'; L.new(k.outputs['Color'],mx.inputs['Factor']); L.new(out,mx.inputs[6]); mx.inputs[7].default_value=(*wear,1); out=mx.outputs[2]
    L.new(out,b.inputs['Base Color']); M[n]=m; return m
def fin(o,m,bev=.02,seg=3,smooth=True):
    o.data.materials.append(M[m])
    if bev: b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=seg; b.limit_method='ANGLE'; b.angle_limit=.6
    if smooth:
        for p in o.data.polygons: p.use_smooth=True
        w=o.modifiers.new('w','WEIGHTED_NORMAL')
    return o
def mesh(n,v,f):
    me=bpy.data.meshes.new(n); me.from_pydata(v,[],f); me.update(); o=bpy.data.objects.new(n,me); bpy.context.scene.collection.objects.link(o); return o
def rr(x0,x1,y0,y1,r,n=8):
    p=[]
    for cx,cy,a in((x1-r,y1-r,0),(x0+r,y1-r,90),(x0+r,y0+r,180),(x1-r,y0+r,270)):
        for i in range(n+1): t=math.radians(a+90*i/n); p.append((cx+r*math.cos(t),cy+r*math.sin(t)))
    return p
def solid(p,z0,z1,m,bev=.02,seg=3):
    n=len(p); v=[(x,y,z0) for x,y in p]+[(x,y,z1) for x,y in p]
    f=[tuple(range(n))[::-1],tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
    return fin(mesh('s',v,f),m,bev,seg)
def plate(x0,x1,y0,y1,z0,z1,m,r=.05,bev=.02,seg=3): return solid(rr(x0,x1,y0,y1,r),z0,z1,m,bev,seg)
def disc(x,y,r,z0,z1,m,bev=.02,n=64): return solid([(x+r*math.cos(2*math.pi*i/n),y+r*math.sin(2*math.pi*i/n)) for i in range(n)],z0,z1,m,bev)
def gear(x,y,r,z0,z1,m,teeth=30,d=.06,bev=.008):
    p=[]
    for i in range(teeth):
        for q,rr_ in((0,1-d),(.25,1),(.5,1),(.75,1-d)): a=2*math.pi*(i+q)/teeth; p.append((x+r*rr_*math.cos(a),y+r*rr_*math.sin(a)))
    return solid(p,z0,z1,m,bev,2)
def cut(o,c):
    b=o.modifiers.new('c','BOOLEAN'); b.object=c; b.operation='DIFFERENCE'; b.solver='EXACT'; c.hide_render=True
    [setattr(p,'use_smooth',False) for p in o.data.polygons]
    w=o.modifiers.get('w')
    if w: o.modifiers.remove(w)
    ms=[m.name for m in o.modifiers]; o.modifiers.move(ms.index('c'),0)
def tube(pts,r,m,cyc=False):
    cu=bpy.data.curves.new('t','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=6; s=cu.splines.new('POLY'); s.points.add(len(pts)-1); s.use_cyclic_u=cyc
    for p,q in zip(s.points,pts): p.co=(*q,1)
    s.use_smooth=True; o=bpy.data.objects.new('t',cu); bpy.context.scene.collection.objects.link(o); cu.materials.append(M[m]); return o
def screw(x,y,z,r=.05,a=30):
    disc(x,y,r,z,z+.025,'steel',.01,32); c=solid([(x+dx*math.cos(math.radians(a))-dy*math.sin(math.radians(a)),y+dx*math.sin(math.radians(a))+dy*math.cos(math.radians(a))) for dx,dy in((-r*.8,-.007),(r*.8,-.007),(r*.8,.007),(-r*.8,.007))],z+.02,z+.03,'black',0)
def knob(x,y,r,z,a,m='rubber',mark='white',teeth=30):
    disc(x,y,r*1.12,z-.02,z+.03,'black',.01); gear(x,y,r,z,z+.26,m,teeth); disc(x,y,r*.8,z+.2,z+.34,m,.04)
    if '-np' in sys.argv: return
    t=math.radians(90-a); c,s=math.cos(t),math.sin(t); w=.018
    solid([(x+c*d*r-s*w*k,y+s*d*r+c*w*k) for d,k in((.38,-1),(.74,-1),(.74,1),(.38,1))],z+.33,z+.352,mark,0)
def shot(path): bpy.context.scene.render.filepath=path; bpy.ops.render.render(write_still=True)

BODY='-body' in sys.argv   # only what never moves, for the finished picture
def btn(*a,**k):
    if not BODY: return plate(*a,**k)
_k=knob
def knob(x,y,r,z,a,m='rubber',mark='white',teeth=30):
    if BODY: disc(x,y,r*1.12,z-.02,z+.03,'black',.01); disc(x,y,r*.25,z,z+.12,'steel',.01)
    else: _k(x,y,r,z,a,m,mark,teeth)
def woodmat(n,a,b,rough=.32,sc=1.0):
    m=mat(n,a,rough,bump=.05); t=m.node_tree; N=t.nodes; L=t.links; p=N['Principled BSDF']
    tc=N.new('ShaderNodeTexCoord'); mp=N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(.55*sc,7*sc,1); L.new(tc.outputs['Object'],mp.inputs['Vector'])
    n1=N.new('ShaderNodeTexNoise'); n1.inputs['Scale'].default_value=2.2; n1.inputs['Detail'].default_value=9; n1.inputs['Distortion'].default_value=1.1; L.new(mp.outputs[0],n1.inputs['Vector'])
    r=N.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.32; r.color_ramp.elements[1].position=.68; r.color_ramp.elements[0].color=(*a,1); r.color_ramp.elements[1].color=(*b,1); L.new(n1.outputs['Fac'],r.inputs['Fac']); L.new(r.outputs[0],p.inputs['Base Color'])
    p.inputs['Coat Weight'].default_value=.35; p.inputs['Coat Roughness'].default_value=.12; return m
def cloth(n,a,b,s=46):
    m=mat(n,a,.9,bump=.0); t=m.node_tree; N=t.nodes; L=t.links; p=N['Principled BSDF']
    tc=N.new('ShaderNodeTexCoord'); c=N.new('ShaderNodeTexChecker'); c.inputs['Scale'].default_value=s; c.inputs['Color1'].default_value=(*a,1); c.inputs['Color2'].default_value=(*b,1); L.new(tc.outputs['Object'],c.inputs['Vector']); L.new(c.outputs[0],p.inputs['Base Color'])
    return m
def dome(r,base,x=0,y=0,n=64,c=.05):   # half disc on a strip
    p=[(x+r*math.cos(math.pi*i/n),y+r*math.sin(math.pi*i/n)) for i in range(n+1)]
    return p+[(x-r,y-base+c),(x-r+c,y-base),(x+r-c,y-base),(x+r,y-base+c)]
