# Draws the pieces of the tin: python3 pieces.py -- -part=<piece> -out=<folder>/ [-scale=4] [-s64]
# Pieces: body, cap, knob, key_back, key_pause, key_forward, tag, and all (only to look at). finish.py makes the files out of them.
from lib import *
import random
random.seed(4)
def opt(n,d): return next((a[len(n)+2:] for a in sys.argv if a.startswith('-'+n+'=')),d)
PART=opt('part','all')
reset(300,280,float(opt('scale','4')))
mat('tin',(.23,.20,.12),.6,wear=(.17,.075,.03),bump=.35); mat('tin2',(.17,.15,.09),.65,wear=(.2,.09,.04),bump=.35); mat('steel',(.40,.38,.35),.4,1,bump=.2); mat('black',(.006,.006,.006),.6); mat('rubber',(.02,.02,.02),.5)
mat('card',(.50,.36,.21),.95,bump=.3,nscale=25); mat('tape',(.62,.58,.47),.7,bump=.25,nscale=18); mat('red',(.46,.030,.02),.35); mat('white',(.8,.78,.7),.45); mat('blue',(.03,.10,.32),.4); mat('green',(.05,.09,.04),.45)
mat('glass',(.10,.13,.085),.2,bump=0,emit=((.55,.75,.35),.12)); mat('cord',(.17,.19,.10),.85,bump=.6,nscale=40); mat('cord2',(.30,.28,.17),.85,bump=.6,nscale=40); mat('tag',(.74,.64,.44),.85,bump=.2,nscale=22); mat('ring',(.45,.30,.17),.8); mat('string',(.60,.52,.36),.9,bump=.5); mat('wire1',(.5,.04,.03),.4); mat('wire2',(.62,.50,.08),.4); mat('cap',(.52,.05,.035),.28,.4)
OUT=opt('out','./')+('tin' if PART=='all' else PART)+'.png'
def cap(): gear(-.62,-.36,.25,.05,.17,'cap',21,.09,.02); disc(-.62,-.36,.19,.16,.18,'cap',.02); disc(-.62,-.36,.04,.17,.21,'steel',.01)
def vol():
    x,y,r,z=1.13,-.86,.21,.02; disc(x,y,r*1.12,z-.02,z+.03,'black',.01); gear(x,y,r,z,z+.26,'rubber',6); disc(x,y,r*.8,z+.2,z+.34,'rubber',.04)
def key(k):   # 30 x 26 at x 180, 217, 254 and y 153
    x,h,m={'key_back':(.30,.12,'blue'),'key_pause':(.67,.13,'white'),'key_forward':(1.04,.12,'green')}[k]; plate(x,x+.30,-.39,-.13,.0,h,m,.04,.03)
def handle(Y1):   # wire with round corners, two hinges and a grip wound with cord
    t=Y1+.27; c=.13; L=[(-.72,Y1+.02,-.3),(-.70,t-c,-.3)]+[(-.70+.02+c-c*math.cos(a),t-c+c*math.sin(a),-.3) for a in[math.pi/2*k/8 for k in range(1,9)]]
    tube(L+[(-p[0],p[1],p[2]) for p in L[::-1]],.036,'steel')
    for q in(-1,1): plate(q*.72-.085,q*.72+.085,Y1+.03,Y1+.135,-.42,-.20,'steel',.025,.015)
    for k in range(27): x=-.39+.03*k; tube([(x-.012+.024*u,t+.058*math.cos(math.pi*u),-.3+.062*math.sin(math.pi*u)) for u in[n/10 for n in range(11)]],.0175,'cord' if k%9 else 'cord2')
def tag():   # paper label on a string, 88 x 24 at (211,-5), hangs from the right corner of the handle
    a=math.radians(2); cx,cy=.61,1.33
    def r(x,y): return (cx+(x-cx)*math.cos(a)-(y-cy)*math.sin(a),cy+(x-cx)*math.sin(a)+(y-cy)*math.cos(a))
    p=[(.69,1.45),(.61,1.375),(.61,1.285),(.69,1.21),(1.49,1.21),(1.49,1.45)]; o=solid([r(*q) for q in p],.0,.014,'tag',.004,1)
    hx,hy=r(.672,1.33); disc(hx,hy,.034,.012,.020,'ring',.004,32); disc(hx,hy,.017,.018,.0225,'black',0,24)
    def soft(q,n=8):   # a line that bends softly through its points
        q=[q[0]]+q+[q[-1]]; w=[]
        for i in range(1,len(q)-2):
            for k in range(n):
                t=k/n; w.append(tuple(.5*(2*q[i][j]+(q[i+1][j]-q[i-1][j])*t+(2*q[i-1][j]-5*q[i][j]+4*q[i+1][j]-q[i+2][j])*t*t+(-q[i-1][j]+3*q[i][j]-3*q[i+1][j]+q[i+2][j])*t**3) for j in range(3)))
        return w+[q[-1]]
    for h,e in((.0,.0),(.045,.03)): tube(soft([(hx,hy,.03),(hx-.055,hy+.04+h*.5,.05),(hx-.12,hy+.01+h,.05),(.55+e*.3,1.24+h*.4,.05),(.53-e,1.185,.03)]),.0095,'string')
def catch(z):   # shows nothing but the shadow that falls on it
    o=mesh('c',[(-3,-3,z),(3,-3,z),(3,3,z),(-3,3,z)],[(0,1,2,3)]); o.is_shadow_catcher=True
def cardboard():
    random.seed(4); p=[(-.62+(.76+random.uniform(-.012,.012))*math.cos(2*math.pi*i/40),-.36+(.76+random.uniform(-.012,.012))*math.sin(2*math.pi*i/40)) for i in range(40)]; solid(p,.01,.045,'card',.006,1)
def tin():
    X,Y0,Y1=1.44,-1.36,.98
    plate(-X,X,Y0,Y1,-.9,0,'tin',.07,.04); plate(-X-.035,X+.035,.74,Y1+.10,-.95,.09,'tin2',.06,.035)            # box and lid
    plate(-X+.12,X-.12,.80,.87,.08,.12,'tin2',.03,.02)
    plate(-.22,.22,.50,.92,.09,.15,'steel',.03,.015); tube([(-.14,.60,.18),(.14,.60,.18)],.028,'steel')                                     # latch
    handle(Y1)
    # dial of cardboard, cut with a knife
    p=[(-.62+(.76+random.uniform(-.012,.012))*math.cos(2*math.pi*i/40),-.36+(.76+random.uniform(-.012,.012))*math.sin(2*math.pi*i/40)) for i in range(40)]
    solid(p,.01,.045,'card',.006,1)
    def strip(x,y,w,h,a,z,m='tape'):
        c,s=math.cos(math.radians(a)),math.sin(math.radians(a)); q=[]
        for i in range(9): q.append((w/2+random.uniform(-.018,.018),-h/2+h*i/8))
        q.append((-w/2,h/2)); 
        for i in range(9): q.append((-w/2+random.uniform(-.018,.018),h/2-h*i/8))
        return solid([(x+u*c-v*s,y+u*s+v*c) for u,v in q],z,z+.012,m,.003,1)
    strip(-1.18,.27,.42,.13,42,.05); strip(-.06,-.96,.42,.13,40,.05); strip(-1.2,-.98,.40,.13,-42,.05)
    # little display out of something else, held by tape
    plate(.25,1.35,.0,.53,.0,.10,'rubber',.05,.02); plate(.29,1.31,.04,.49,.095,.108,'glass',.02,0)   # lit part: 100 x 43 at (180,92)
    strip(.52,.62,.24,.11,83,.11); strip(1.40,.33,.16,.11,-4,.105); strip(1.12,-.045,.13,.11,86,.105)
    for k in ('key_back','key_pause','key_forward'):
        if PART=='all': key(k)
    # holes knocked in with a nail
    for j in range(4):
        for i in range(5):
            x,y=.36+i*.115+random.uniform(-.012,.012),-.66-j*.125+random.uniform(-.012,.012); disc(x,y,.033,.0,.012,'steel',.004,10); disc(x,y,.024,.012,.016,'black',0,10)
    # wires
    for m,x0,y0,h,e in(('wire1',.04,.03,.13,.06),('wire2',-.03,.13,.17,.10)): tube([(x0-.06,y0-.04,.0)]+[(x0+(.29-x0)*t,y0+e*t+h*math.sin(t*3.14),.02+.09*math.sin(t*3.14)) for t in[k/14 for k in range(15)]],.018,m)
    if PART=='all': cap(); vol()
    for x in(-X+.10,X-.10): screw(x,Y0+.10,.0,.042,x*60)
    shot(OUT)
if PART in('all','body'): tin()
elif PART=='cardboard': cardboard(); shot(OUT)
elif PART=='tag': bpy.context.scene.camera.location.y=.20; tag(); catch(-.06); shot(OUT)
elif PART=='cap': cap(); catch(.045); shot(OUT)
elif PART=='knob': vol(); catch(0); shot(OUT)
else: key(PART); catch(0); shot(OUT)
