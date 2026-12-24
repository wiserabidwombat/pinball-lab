"""Table Y: geometry (world points, origin bottom-left). Generates TyLayout.swift; also used by the art tools."""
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
# --- upper table: symmetric about CX -- loop, ramp, alley, vault, alley, ramp, loop ---
LX=73.; RX=495.
IA=(RX-LX)/2; ICX=(RX+LX)/2; IB=146.
gapL,gapR=205.,363.
def innerArc(x0,x1,n):
    t0=math.degrees(math.acos((x0-ICX)/IA)); t1=math.degrees(math.acos((x1-ICX)/IA))
    return ell(ICX,ARCH_Y,IA,IB,t0,t1,n)
RAMP_M=(146.,680.); RAMP_H=100.                     # the left ramp's mouth and heading; the right one mirrors
RISE=128.; CURL=40.; DOWN=181.; SR_=120.; ST=40.8; TAIL=12.
VX0,VX1,VY=250.,318.,800.                           # the vault's block; the door is 254..314 at VY
VD=26.                                              # how deep the vault's pocket is
AL,AR=196.,372.                                     # the alleys' outer walls
def rampEdge(s,w):
    h=math.radians(RAMP_H); p=(RAMP_M[0]+s*math.cos(h),RAMP_M[1]+s*math.sin(h))
    return (p[0]-w*math.sin(h),p[1]+w*math.cos(h)),(p[0]+w*math.sin(h),p[1]-w*math.cos(h))
rl0,rr0=rampEdge(0,31); rl1,rr1=rampEdge(70,20)
leftOrbitInner=[(LX,735)]+[(LX,y) for y in (780,870,ARCH_Y)]+innerArc(LX+.01,gapL,14)[1:]
rightOrbitInner=[mir(p) for p in leftOrbitInner]
blockL=[(LX,735),rl0]; blockR=[mir(p) for p in blockL]
alleyL=[rr0,(AL,745),(AL,872),(140,896),(LX,930)]   # ramp's inner flare, the alley's wall, the roof over the ramp
alleyR=[mir(p) for p in alleyL]
vault=[(254,VY+VD),(254,VY),(VX0,VY),(VX0,874),(284,894),(VX1,874),(VX1,VY),(314,VY),(314,VY+VD),(254,VY+VD)]
lanePosts=[(257,1080),(311,1080)]
laneX=[(gapL+257)/2,284.,(311+gapR)/2]
bumpers=[((166,1000),25),((284,980),25),((402,1000),25)]
chain=dict(outerWall=outer,rightWall=right,shooterLaneWall=shooter,laneGuideLeft=guideL,laneGuideRight=guideR,outlanePostRailLeft=railL,outlanePostRailRight=railR,
  leftOrbitInner=leftOrbitInner,rightOrbitInner=rightOrbitInner,blockL=blockL,blockR=blockR,alleyL=alleyL,alleyR=alleyR,vault=vault)
def ramp():
    """Up, over to the outside, and back down the wall to the inlane on the same side."""
    pts=[];x,y=RAMP_M;h=math.radians(RAMP_H);d=0
    pts.append((x,y,h,0.))
    def line(L):
        nonlocal x,y,d
        n=max(1,math.ceil(L/10))
        for i in range(n):
            x+=L/n*math.cos(h);y+=L/n*math.sin(h);d+=L/n;pts.append((x,y,h,d))
    def arc(r,turn):
        nonlocal x,y,h,d
        t=math.radians(turn);n=max(2,math.ceil(abs(t)*r/8));s=1 if t>0 else -1
        cx,cy=x-s*r*math.sin(h),y+s*r*math.cos(h);a0=math.atan2(y-cy,x-cx)
        h0=h
        for i in range(1,n+1):
            a=a0+t*i/n;x,y=cx+r*math.cos(a),cy+r*math.sin(a);h=h0+t*i/n;d+=abs(t)*r/n;pts.append((x,y,h,d))
    line(RISE); arc(CURL,270-RAMP_H); apex=RISE+math.radians(270-RAMP_H)*CURL*.55
    line(DOWN); arc(SR_,ST); arc(SR_,-ST); line(TAIL)
    return pts,apex
DIAL=(284.,565.); DIAL_R=116.
if __name__=='__main__':
    from PIL import Image,ImageDraw
    K=1.1; im=Image.new('RGB',(int(W*K),int(1200*K)),'white'); dr=ImageDraw.Draw(im)
    P=lambda p:(p[0]*K,(1200-p[1])*K)
    for k,v in chain.items(): dr.line([P(p) for p in v],fill='black',width=3)
    for t in (slingL,slingR): dr.polygon([P(p) for p in t],fill='orange')
    def circ(p,r,**k): x,y=P(p);r*=K;dr.ellipse((x-r,y-r,x+r,y+r),**k)
    for c,r in bumpers: circ(c,r,fill='red')
    for p in lanePosts: circ(p,5,fill='black')
    circ(DIAL,DIAL_R,outline='blue',width=2)
    pts,ap=ramp(); print('ramp end',pts[-1],'apex',ap,'minx',min(p[0] for p in pts))
    for m in (lambda p:p,mir):
        for s in (1,-1): dr.line([P(m((p[0]-s*20*math.sin(p[2]),p[1]+s*20*math.cos(p[2])))) for p in pts],fill='purple',width=2)
    for s in ((227,214),(341,214)):
        for t in ((46,700),(146,680),(223,800),(284,800),(345,800),(422,680),(522,700)):
            dr.line([P(s),P(t)],fill='teal' if s[0]<284 else 'orange'); print(s,t,round(math.degrees(math.atan2(t[1]-s[1],t[0]-s[0])),1))
    dr.line([P((185,200)),P((254,160))],fill='blue',width=10);dr.line([P((383,200)),P((314,160))],fill='blue',width=10)
    circ((300,600),R,fill='gray'); im.save(sys.argv[1])
