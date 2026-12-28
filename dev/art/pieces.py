# Draws the pieces of the tin: python3 pieces.py -- <piece> <out.png> [scale] [samples]. body, cap, knob, glass, key_back, key_pause, key_forward
import sys
piece,path=sys.argv[1],sys.argv[2]; scale=float(sys.argv[3]) if len(sys.argv)>3 else 4; S=sys.argv[4] if len(sys.argv)>4 else '48'
sys.argv=['x','-s'+S,'-np']
from lib import *
import lib,random,bpy
random.seed(4); reset(300,280,scale)
mat('tin',(.23,.20,.12),.6,wear=(.17,.075,.03),bump=.35); mat('tin2',(.17,.15,.09),.65,wear=(.2,.09,.04),bump=.35); mat('steel',(.40,.38,.35),.4,1,bump=.2); mat('black',(.006,.006,.006),.6); mat('rubber',(.02,.02,.02),.5)
mat('card',(.50,.36,.21),.95,bump=.3,nscale=25); mat('tape',(.62,.58,.47),.7,bump=.25,nscale=18); mat('white',(.8,.78,.7),.45); mat('blue',(.03,.10,.32),.4); mat('green',(.05,.09,.04),.45)
mat('glass',(.03,.04,.028),.25,bump=0); mat('wire1',(.5,.04,.03),.4); mat('wire2',(.62,.50,.08),.4); mat('cap',(.52,.05,.035),.28,.4)
X,Y0,Y1=1.44,-1.36,.98
def strip(x,y,w,h,a,z,m='tape'):
    c,s=math.cos(math.radians(a)),math.sin(math.radians(a)); q=[]
    for i in range(9): q.append((w/2+random.uniform(-.018,.018),-h/2+h*i/8))
    q.append((-w/2,h/2))
    for i in range(9): q.append((-w/2+random.uniform(-.018,.018),h/2-h*i/8))
    return solid([(x+u*c-v*s,y+u*s+v*c) for u,v in q],z,z+.012,m,.003,1)
KEY=(-.40,-.14)
if piece=='body':
    plate(-X,X,Y0,Y1,-.9,0,'tin',.07,.04); plate(-X-.035,X+.035,.74,Y1+.10,-.95,.09,'tin2',.06,.035)
    plate(-X+.12,X-.12,.80,.87,.08,.12,'tin2',.03,.02)
    plate(-.22,.22,.56,.93,.09,.15,'steel',.03,.015); tube([(-.14,.65,.18),(.14,.65,.18)],.028,'steel')
    tube([(-.7,Y1+.08,-.3),(-.66,Y1+.27,-.3),(.66,Y1+.27,-.3),(.7,Y1+.08,-.3)],.035,'steel')
    solid([(-.62+(.76+random.uniform(-.012,.012))*math.cos(2*math.pi*i/40),-.36+(.76+random.uniform(-.012,.012))*math.sin(2*math.pi*i/40)) for i in range(40)],.01,.045,'card',.006,1)
    strip(-1.18,.27,.42,.13,42,.05); strip(-.06,-.96,.42,.13,40,.05); strip(-1.2,-.98,.40,.13,-42,.05)
    for j in range(4):
        for i in range(5):
            x,y=.36+i*.115+random.uniform(-.012,.012),-.64-j*.122+random.uniform(-.012,.012); disc(x,y,.033,.0,.012,'steel',.004,10); disc(x,y,.024,.012,.016,'black',0,10)
    tube([(-.02,.12,.06)]+[(-.02+.28*t,.12+.16*math.sin(t*3.14),.07+.05*math.sin(t*3.14)) for t in[k/14 for k in range(1,15)]],.018,'wire1')
    tube([(-.10,.24,.06)]+[(-.10+.36*t,.24+.18*math.sin(t*3.14),.07+.05*math.sin(t*3.14)) for t in[k/14 for k in range(1,15)]],.018,'wire2')
    for x in(-X+.10,X-.10): screw(x,Y0+.10,.0,.042,x*60)
else:
    z=.045 if piece=='cap' else 0
    g=mesh('ground',[(-3,-3,z),(3,-3,z),(3,3,z),(-3,3,z)],[(0,1,2,3)]); g.is_shadow_catcher=True
    if piece=='glass':
        plate(.24,1.36,-.01,.54,.0,.10,'rubber',.05,.02); plate(.30,1.30,.05,.48,.095,.108,'glass',.02,0)
        strip(.27,.50,.34,.10,-38,.11); strip(1.34,.02,.34,.10,-40,.11)
    if piece=='cap': gear(-.62,-.36,.25,.05,.17,'cap',21,.09,.02); disc(-.62,-.36,.19,.16,.18,'cap',.02); disc(-.62,-.36,.04,.17,.21,'steel',.01)
    if piece=='knob': knob(1.13,-.86,.21,.02,25,'rubber','white',6)
    if piece=='key_back': plate(.30,.60,*KEY,.0,.12,'blue',.04,.03)
    if piece=='key_pause': plate(.67,.97,*KEY,.0,.13,'white',.04,.03)
    if piece=='key_forward': plate(1.04,1.34,*KEY,.0,.12,'green',.04,.03)
shot(path)
