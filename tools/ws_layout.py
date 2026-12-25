"""Window Seat (Table 16): geometry in world points (origin bottom-left, z up out of the playfield) and the fixed camera.
Everything else is made from this file: WsLayout.swift, the playfield print, the Blender table and the How to Play pictures."""
import math
R=15.0
W,H=600.,1300.
CX=284.
def ell(cx,cy,a,b,t0,t1,n): return [(cx+a*math.cos(math.radians(t0+(t1-t0)*i/n)), cy+b*math.sin(math.radians(t0+(t1-t0)*i/n))) for i in range(n+1)]
def bulge(s):
    pts=[(20,515),(40.9,525.21),(61.77,535.42),(64,539.5),(63.94,545.62),(63.55,555.83),(62.83,566.04),(61.77,576.25),(60.39,586.46),(58.71,596.67),(56.76,606.88),(54.55,617.08),(52.12,627.29),(49.5,637.5),(46.73,647.71),(43.85,657.92),(40.9,668.12),(37.92,678.33),(34.97,688.54),(32.09,698.75),(29.33,708.96),(26.76,719.17),(24.43,729.38),(22.43,739.58),(20.86,749.79),(20,760)]
    return pts if s>0 else [(2*CX-x,y) for x,y in pts]
def mir(p): return (2*CX-p[0],)+tuple(p[1:])
ARCH_Y=960.; ARCH_A=286.5; ARCH_B=200.; ARCH_CX=306.5
outer=[(239,30),(239,100),(20,230)]+bulge(1)+[(20,ARCH_Y)]+ell(ARCH_CX,ARCH_Y,ARCH_A,ARCH_B,180,0,56)[1:]+[(593,60),(548,60)]
right=[(548,930),(548,760)]+list(reversed(bulge(-1)))[1:]+[(548,230),(329,100),(329,30)]
shooter=[(548,60),(548,232)]
gate=((548,930),(593,964))
guideL=[(75,470),(75,251.37),(181.64,212.56)]; guideR=[mir(p) for p in guideL]
railL=[(75,470),(72,482)]; railR=[mir(p) for p in railL]
slingL=[(132,445),(132,300),(192.14,278.11)]; slingR=[mir(p) for p in slingL]
pivL,pivR=(185.,200.),(383.,200.)
FLIP_LEN=80.; FLIP_R0=12.; FLIP_R1=6.; FLIP_REST=.523599; FLIP_TRAVEL=.890118
# upper table: loop, ramp, alley, phone, alley, ramp, loop (the shot skeleton is Table 15's, which measured well)
LX=73.; RX=495.
IA=(RX-LX)/2; ICX=(RX+LX)/2; IB=146.
gapL,gapR=205.,363.
def innerArc(x0,x1,n):
    t0=math.degrees(math.acos((x0-ICX)/IA)); t1=math.degrees(math.acos((x1-ICX)/IA)); return ell(ICX,ARCH_Y,IA,IB,t0,t1,n)
RAMP_M=(146.,680.); RAMP_H=100.
RISE=128.; CURL=40.; DOWN=181.; SR_=120.; ST=40.8; TAIL=12.
RAMP_TOP=62.; RAMP_RISE=120.; RAMP_END=14.
VX0,VX1,VY=250.,318.,800.                           # the phone's block; its door is 254..314 at VY
VD=26.
AL,AR=196.,372.
def rampEdge(s,w):
    h=math.radians(RAMP_H); p=(RAMP_M[0]+s*math.cos(h),RAMP_M[1]+s*math.sin(h))
    return (p[0]-w*math.sin(h),p[1]+w*math.cos(h)),(p[0]+w*math.sin(h),p[1]-w*math.cos(h))
rl0,rr0=rampEdge(0,31)
leftOrbitInner=[(LX,735)]+[(LX,y) for y in (780,870,ARCH_Y)]+innerArc(LX+.01,gapL,14)[1:]
rightOrbitInner=[mir(p) for p in leftOrbitInner]
blockL=[(LX,735),rl0]; blockR=[mir(p) for p in blockL]
alleyL=[rr0,(AL,745),(AL,872),(140,896),(LX,930)]; alleyR=[mir(p) for p in alleyL]
phone=[(254,VY+VD),(254,VY),(VX0,VY),(VX0,874),(284,894),(VX1,874),(VX1,VY),(314,VY),(314,VY+VD),(254,VY+VD)]
lanePosts=[(257,1080),(311,1080)]
laneX=[(gapL+257)/2,284.,(311+gapR)/2]
bumpers=[((186,1002),25),((292,982),25),((394,1014),25)]
# three standing targets along the left wall: H I D E is the blinds you hide behind
def tgt(y): # on the bulge, facing the table
    b=bulge(1); i=min(range(len(b)),key=lambda k:abs(b[k][1]-y)); a,c=b[i-1],b[i+1]
    dx,dy=c[0]-a[0],c[1]-a[1]; l=math.hypot(dx,dy); n=(dy/l,-dx/l); return (b[i][0]+n[0]*7,b[i][1]+n[1]*7),(dx/l,dy/l)
hide=[]
for y in (566.04,601.8,637.5):
    (px,py),(tx,ty)=tgt(y); hide.append(((px-tx*13,py-ty*13),(px+tx*13,py+ty*13)))
chain=dict(outerWall=outer,rightWall=right,shooterLaneWall=shooter,laneGuideLeft=guideL,laneGuideRight=guideR,outlanePostRailLeft=railL,outlanePostRailRight=railR,
  leftOrbitInner=leftOrbitInner,rightOrbitInner=rightOrbitInner,blockL=blockL,blockR=blockR,alleyL=alleyL,alleyR=alleyR,phone=phone)
def ramp():
    """Up, over to the outside, and back down the wall to the inlane on the same side. (x, y, heading, distance)"""
    pts=[];x,y=RAMP_M;h=math.radians(RAMP_H);d=0
    pts.append((x,y,h,0.))
    def line(L):
        nonlocal x,y,d
        n=max(1,math.ceil(L/10))
        for i in range(n): x+=L/n*math.cos(h);y+=L/n*math.sin(h);d+=L/n;pts.append((x,y,h,d))
    def arc(r,turn):
        nonlocal x,y,h,d
        t=math.radians(turn);n=max(2,math.ceil(abs(t)*r/8));s=1 if t>0 else -1
        cx,cy=x-s*r*math.sin(h),y+s*r*math.cos(h);a0=math.atan2(y-cy,x-cx);h0=h
        for i in range(1,n+1): a=a0+t*i/n;x,y=cx+r*math.cos(a),cy+r*math.sin(a);h=h0+t*i/n;d+=abs(t)*r/n;pts.append((x,y,h,d))
    line(RISE); arc(CURL,270-RAMP_H); apex=RISE+math.radians(270-RAMP_H)*CURL*.55
    line(DOWN); arc(SR_,ST); arc(SR_,-ST); line(TAIL)
    return pts,apex
def rampHeight(s,apex,length):
    if s<=apex: return RAMP_TOP*math.sin(min(max(s,0)/RAMP_RISE,1)*math.pi/2)
    return RAMP_TOP+(RAMP_END-RAMP_TOP)*min((s-apex)/(length-apex),1)
def rampWidth(s): return 31+(20-31)*min(s/70,1)
# ---- the camera: a fixed lens over the player's end. Canvas 3:4 (an iPad); an iPhone shows the middle of it.
TILT=math.radians(34.); FOVY=math.radians(46.); CAM=(306.,-290.,1505.)
ASPECT=.75
def project(x,y,z=0.):
    """World point -> (u,v,depth): v 0 top..1 bottom of the canvas, u in canvas heights from the middle."""
    dx,dy,dz=x-CAM[0],y-CAM[1],z-CAM[2]
    f=dy*math.sin(TILT)-dz*math.cos(TILT); up=dy*math.cos(TILT)+dz*math.sin(TILT)
    k=.5/math.tan(FOVY/2)/f
    return dx*k,.5-up*k,f
# the building across the courtyard: leans back a little; (s, t) on its face -> world
FAC_Y,FAC_Z,FAC_LEAN,FAC_H=1182.,18.,math.radians(24.),265.
FAC_X0,FAC_X1=-36.,640.
def facade(x,t,out=0.): return (x,FAC_Y+t*math.sin(FAC_LEAN)-out*math.cos(FAC_LEAN),FAC_Z+t*math.cos(FAC_LEAN)+out*math.sin(FAC_LEAN))
WIN_W,WIN_H=124.,84.
WINX=(112.,302.,492.); WINT=(38.,150.)               # columns; window bottoms
# neighbours left to right by shot: loop L, ramp L, alley L, alley R, ramp R, loop R -> (column, row)
WINAT=[(0,1),(0,0),(1,1),(1,0),(2,0),(2,1)]
def window(i):
    c,r=WINAT[i]; return WINX[c]-WIN_W/2,WINT[r],WINX[c]+WIN_W/2,WINT[r]+WIN_H
GLASS=(144.,24.,424.,72.); GLASS_Z=40.                 # the message glass in the apron
# the score drums on the roof, in the same (x, t) face coordinates; set back `REEL_IN` behind the face at their nearest
NREEL=8; REEL_PITCH=43.; REEL_W=37.; REEL_R=30.; REELS=(306.-NREEL*REEL_PITCH/2,FAC_H+24.,306.+NREEL*REEL_PITCH/2,FAC_H+72.); REEL_IN=10.
def reel(k): a=REELS[0]+k*REEL_PITCH+(REEL_PITCH-REEL_W)/2; return a,REELS[1],a+REEL_W,REELS[3]
# lamps in the playfield: name -> (kind, x, y, turn in degrees)
def _lamps():
    o={}
    for i,(x,y,a) in enumerate(((46.5,752,0),(150,640,10),(222,722,0),(284,757,0),(346,722,0),(418,640,-10),(521.5,752,0))): o['arrow%d'%i]=('arrow',x,y,a)
    for i,(x,y) in enumerate(((46.5,706),(157.5,598),(222,676),(284,711),(346,676),(410.5,598),(521.5,706))): o['ring%d'%i]=('ring',x,y,0)
    for i,(x,y) in enumerate(((96,566),(93,602),(87,638))): o['shh%d'%i]=('small',x,y,0)
    for i,x in enumerate(laneX): o['eye%d'%i]=('small',x,1050,0)
    for i in range(8):
        t=i/7; y=632-t*338; m=math.sin(math.pi*t**1.15); dx=95*math.pi*math.cos(math.pi*t**1.15); a=math.degrees(math.atan2(dx,-338)); x=284+95*m; q=8 if i%2 else -8
        o['step%d'%i]=('step',x+q*math.cos(math.radians(-a)),y-q*math.sin(math.radians(-a)),180-a)
    for i in range(5): o['heat%d'%i]=('bar',470,548+i*24,0)
    for i,(x,y) in enumerate(((166,452),(180,496),(204,537),(238,572))): o['mult%d'%i]=('round',x,y,0)
    for i,(x,y) in enumerate(((246,262),(284,250),(322,262))): o['case%d'%i]=('star',x,y,0)
    o['kick']=('round',47,360,0); o['kickR']=('round',521,360,0); o['again']=('round',284,176,0)
    return o
LAMPS=_lamps()
# parts that move are rendered again in each position, inside these boxes (world x, y, z ranges); the rest of the picture stays
def _reg(x0,x1,y0,y1,z0,z1):
    q=[project(x,y,z) for x in (x0,x1) for y in (y0,y1) for z in (z0,z1)]; return min(p[0] for p in q),min(p[1] for p in q),max(p[0] for p in q),max(p[1] for p in q)
REGIONS={'flipL':(_reg(160,284,142,262,0,32),7),'flipR':(_reg(284,408,142,262,0,32),7),'plunger':(_reg(550,592,-60,128,0,28),4),'spin':(_reg(494,549,782,812,0,42),7),
  'ring0':(_reg(152,221,968,1034,0,52),1),'ring1':(_reg(258,327,948,1014,0,52),1),'ring2':(_reg(360,429,980,1046,0,52),1),'slingL':(_reg(122,204,268,452,8,24),1),'slingR':(_reg(364,446,268,452,8,24),1)}   # box, positions besides rest
if __name__=='__main__':
    from PIL import Image,ImageDraw
    SH=956; SW=int(SH*ASPECT); im=Image.new('RGB',(SW,SH),(18,20,28)); dr=ImageDraw.Draw(im)
    P=lambda p,z=0:(lambda q:(SW/2+q[0]*SH,q[1]*SH))(project(p[0],p[1],p[2] if len(p)>2 else z))
    dr.rectangle((SW/2-220,0,SW/2+220,SH),outline=(80,80,80))
    for k,v in chain.items():
        dr.line([P(p) for p in v],fill='white',width=2); dr.line([P(p,28) for p in v],fill=(120,120,140))
    for t in (slingL,slingR): dr.polygon([P(p,36) for p in t],fill='orange')
    def circ(c,r,z,f): dr.polygon([P((c[0]+r*math.cos(a/16*math.pi),c[1]+r*math.sin(a/16*math.pi)),z) for a in range(32)],fill=f)
    for c,r in bumpers: circ(c,r,0,(90,20,20)); circ(c,r+6,52,'red')
    for a,b in hide: dr.line([P(a,20),P(b,20)],fill='lime',width=4)
    pts,ap=ramp(); Ln=pts[-1][3]
    for m in (lambda p:p,mir):
        for s in (1,-1): dr.line([P(m((p[0]-s*rampWidth(p[3])*math.sin(p[2]),p[1]+s*rampWidth(p[3])*math.cos(p[2]),rampHeight(p[3],ap,Ln)))) for p in pts],fill='violet',width=2)
    dr.line([P(facade(x,t)) for x,t in ((FAC_X0,0),(FAC_X0,FAC_H),(FAC_X1,FAC_H),(FAC_X1,0),(FAC_X0,0))],fill='tan',width=2)
    for i in range(6):
        a,b,c,d=window(i); dr.polygon([P(facade(*q)) for q in ((a,b),(c,b),(c,d),(a,d))],fill='gold')
    for a,b in ((pivL,1),(pivR,-1)):
        dr.line([P(a,15),P((a[0]+b*80*math.cos(FLIP_REST),a[1]-80*math.sin(FLIP_REST)),15)],fill='yellow',width=9)
    circ((300,500),15,15,'silver'); circ((300,1120),15,15,'silver')
    for n,(k,x,y,a) in LAMPS.items(): circ((x,y),{'arrow':15,'ring':11,'small':8,'step':9,'bar':8,'round':12,'star':12}[k],0,(230,200,90))
    im.save('layout.png')
    for n,p in dict(flip=(284,200),apex=(306,1160),facT=facade(300,FAC_H),facB=facade(300,0),bottom=(284,60)).items(): u,v,f=project(*p); print(n,round(v*956),'scale',round(956*.5/math.tan(FOVY/2)/f,3))
    print('x span at 200',[round(P((x,200))[0]-SW/2) for x in (20,593)])
