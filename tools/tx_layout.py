"""Table X: geometry (world points, origin bottom-left). Generates TxGeo.swift; also used by the art tools."""
import math, sys
R=15.0
W,H=600.,1300.
CX=284.
def ell(cx,cy,a,b,t0,t1,n):
    return [(cx+a*math.cos(math.radians(t0+(t1-t0)*i/n)), cy+b*math.sin(math.radians(t0+(t1-t0)*i/n))) for i in range(n+1)]
def bulge(xw,s):
    # side wall bulge above each outlane, from Table 13's proven cabinet
    pts=[(20,515),(40.9,525.21),(61.77,535.42),(64,539.5),(63.94,545.62),(63.55,555.83),(62.83,566.04),(61.77,576.25),(60.39,586.46),(58.71,596.67),(56.76,606.88),(54.55,617.08),(52.12,627.29),(49.5,637.5),(46.73,647.71),(43.85,657.92),(40.9,668.12),(37.92,678.33),(34.97,688.54),(32.09,698.75),(29.33,708.96),(26.76,719.17),(24.43,729.38),(22.43,739.58),(20.86,749.79),(20,760)]
    return pts if s>0 else [(2*CX-x,y) for x,y in pts]
ARCH_Y=960.; ARCH_A=286.5; ARCH_B=200.; ARCH_CX=306.5
outer=[(239,30),(239,100),(20,230)]+bulge(20,1)+[(20,ARCH_Y)]+ell(ARCH_CX,ARCH_Y,ARCH_A,ARCH_B,180,0,56)[1:]+[(593,60),(548,60)]
right=[(548,930),(548,760)]+list(reversed(bulge(548,-1)))[1:]+[(548,230),(329,100),(329,30)]
shooter=[(548,60),(548,232)]
gate=((548,930),(593,964))
def mir(p): return (2*CX-p[0],p[1])
guideL=[(75,470),(75,251.37),(181.64,212.56)]; guideR=[mir(p) for p in guideL]
railL=[(75,470),(72,482)]; railR=[mir(p) for p in railL]
slingL=[(132,445),(132,300),(192.14,278.11)]; slingR=[mir(p) for p in slingL]
pivL,pivR=(185.,200.),(383.,200.)
# --- upper table ---
LX=73.; RX=495.                     # inner orbit walls
IA=(RX-LX)/2; ICX=(RX+LX)/2; IB=146.
gapL,gapR=205.,363.                 # opening at the top of the inner arch (three lanes)
def innerArc(x0,x1,n):
    t0=math.degrees(math.acos((x0-ICX)/IA)); t1=math.degrees(math.acos((x1-ICX)/IA))
    return ell(ICX,ARCH_Y,IA,IB,t0,t1,n)
RAMP_M=(146.,668.); RAMP_H=108.5    # ramp mouth and heading
BANK=((184.,752.),(258.,774.))      # drop bank face, left to right
G0,G1,GY=264.,330.,792.             # Gale's shutter: face
SC=(439.,716.); SCW=29.             # dumbwaiter mouth centre / half width
def rampEdge(s,w):                  # floor-solid flare edges
    h=math.radians(RAMP_H); p=(RAMP_M[0]+s*math.cos(h),RAMP_M[1]+s*math.sin(h))
    return (p[0]-w*math.sin(h),p[1]+w*math.cos(h)),(p[0]+w*math.sin(h),p[1]-w*math.cos(h))
rl0,rr0=rampEdge(0,31); rl1,rr1=rampEdge(70,20)
# left block: up the orbit's inner wall, down its sloped roof, round Gale, the bank, the ramp mouth
leftOrbitInner=[(LX,735)]+[(LX,y) for y in (780,870,ARCH_Y)]+innerArc(LX+.01,gapL,14)[1:]
rightOrbitInner=[(RX,735),(RX,780),(RX,ARCH_Y)]+innerArc(RX-.01,gapR,14)[1:]
blockL=[(LX,735),rl0]                                   # orbit wall foot to ramp's left flare
rampPocket=[rl0,rl1,rr1,rr0]                            # solid low end of the ramp (floor layer), open at the mouth
bankWall=[rr0,(184,744),(184,752)]
bankBack=[(184,760),(258,782)]                          # wall behind the drops
gale=[(262,776),(262,GY),(G0,GY)]
galeSide=[(G1,GY),(334,796),(334,852)]
roofL=[(LX,930),(240,882),(300,862),(334,852)]          # roof of the left block: everything rolls right into the alley
scoopBox=[(404,868),(404,700),(SC[0]-SCW,692),(SC[0]-SCW,740),(SC[0]+SCW,740),(SC[0]+SCW,692),(RX,735)]
roofR=[(RX,925),(404,868)]
lanePosts=[(257,1080),(311,1080)]
laneX=[ (gapL+257)/2,284.,(311+gapR)/2 ]
bumpers=[((166,1000),25),((284,968),25),((402,1000),25)]
chain=dict(outerWall=outer,rightWall=right,shooterLaneWall=shooter,laneGuideLeft=guideL,laneGuideRight=guideR,outlanePostRailLeft=railL,outlanePostRailRight=railR,
  leftOrbitInner=leftOrbitInner,rightOrbitInner=rightOrbitInner,blockL=blockL,rampPocket=rampPocket,bankWall=bankWall,bankBack=bankBack,gale=gale,galeSide=galeSide,roofL=roofL,scoopBox=scoopBox,roofR=roofR)
# ramp centreline: up the fire escape, over the top, then along the clothesline to the right inlane
def ramp():
    pts=[];x,y=RAMP_M;h=math.radians(RAMP_H);d=0
    pts.append((x,y,h,0.))
    def line(L):
        nonlocal x,y,d
        n=max(1,math.ceil(L/10));
        for i in range(n):
            x+=L/n*math.cos(h);y+=L/n*math.sin(h);d+=L/n;pts.append((x,y,h,d))
    def arc(r,turn):
        nonlocal x,y,h,d
        t=math.radians(turn);n=max(2,math.ceil(abs(t)*r/8));s=1 if t>0 else -1
        cx,cy=x-s*r*math.sin(h),y+s*r*math.cos(h);a0=math.atan2(y-cy,x-cx)
        h0=h
        for i in range(1,n+1):
            a=a0+t*i/n;x,y=cx+r*math.cos(a),cy+r*math.sin(a);h=h0+t*i/n;d+=abs(t)*r/n;pts.append((x,y,h,d))
    line(150); arc(52,-(RAMP_H+20)); apex=d-20
    line(LINE); arc(50,-70.0)
    line(TAIL); arc(120,-18); arc(120,18); line(12)
    return pts,apex
LINE=300.;TAIL=140.
def ramp_pts(): return ramp()
if __name__=='__main__':
    import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
    f,ax=plt.subplots(figsize=(9,17))
    for k,v in chain.items(): ax.plot(*zip(*v),lw=2,label=k)
    for t in (slingL,slingR): ax.fill(*zip(*t),alpha=.4)
    for (c,r) in bumpers: ax.add_patch(plt.Circle(c,r,alpha=.5))
    for p in lanePosts: ax.add_patch(plt.Circle(p,5,color='k'))
    pts,ap=ramp()
    ax.plot([p[0] for p in pts],[p[1] for p in pts],'m-',lw=1); 
    for s in (1,-1): ax.plot([p[0]-s*20*math.sin(p[2]) for p in pts],[p[1]+s*20*math.cos(p[2]) for p in pts],'m-',lw=.7)
    print('ramp end',pts[-1],'len',pts[-1][3],'apex',ap)
    ax.plot(*zip(*BANK),'r',lw=4); ax.plot([G0,G1],[GY,GY],'r',lw=4); ax.plot(*zip(*gate),'orange',lw=3)
    for a,b in ((pivL,30),(pivR,150)): pass
    ax.plot([185,185+80*math.cos(math.radians(-30))],[200,160],'b',lw=8);ax.plot([383,383-80*math.cos(math.radians(-30))],[200,160],'b',lw=8)
    for s in ((227,214),(341,214)):
        for t in ((46,700),(146,668),(221,763),(297,792),(369,790),(438,716),(522,700)):
            ax.plot([s[0],t[0]],[s[1],t[1]],color='c' if s[0]<284 else 'orange',lw=.5)
            if s[0]<284 and t[0]>284 or s[0]>284 and t[0]<300: ax.text(t[0],t[1]-(20 if s[0]<284 else 40),'%.0f'%math.degrees(math.atan2(t[1]-s[1],t[0]-s[0])),fontsize=8)
    ax.add_patch(plt.Circle((300,600),R,color='gray')); ax.set_aspect('equal'); ax.set_xlim(0,600); ax.set_ylim(0,1200); ax.grid(alpha=.3)
    plt.savefig('layout.png',dpi=62,bbox_inches='tight')
