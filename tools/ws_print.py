"""Window Seat: everything that is printed on the machine: the playfield, the plastics, the bumper caps, the cards.
  python3 ws_print.py <fonts dir> <out dir>"""
import cairo, math, random, sys, os
import ws_layout as L
FONTS,OUT=sys.argv[1],sys.argv[2]; os.makedirs(OUT,exist_ok=True)
INK=(.035,.060,.105); NIGHT=(.055,.115,.175); TEAL=(.07,.235,.27); TEAL2=(.10,.33,.35); MUST=(.90,.62,.16); BRICK=(.66,.20,.12); CREAM=(.95,.87,.70); ROSE=(.84,.42,.40); LEAF=(.22,.42,.24)
HUES=[(.98,.72,.20),(.95,.45,.52),(.62,.42,.86),(.45,.76,.36),(.25,.70,.82),(.90,.27,.17)]
random.seed(16)
_f={}
def font(c,name):
    # pycairo has no direct loader for font files: go through FreeType with ctypes
    import ctypes as C
    if name not in _f:
        ft=C.CDLL('libfreetype.so.6'); co=C.CDLL('libcairo.so.2')
        if '_lib' not in _f: l=C.c_void_p(); ft.FT_Init_FreeType(C.byref(l)); _f['_lib']=l
        face=C.c_void_p(); assert ft.FT_New_Face(_f['_lib'],os.path.join(FONTS,name).encode(),0,C.byref(face))==0
        co.cairo_ft_font_face_create_for_ft_face.restype=C.c_void_p; co.cairo_ft_font_face_create_for_ft_face.argtypes=[C.c_void_p,C.c_int]
        _f[name]=(co,co.cairo_ft_font_face_create_for_ft_face(face,0))
    co,ff=_f[name]
    class P(C.Structure): _fields_=[('h',C.c_ssize_t),('t',C.c_void_p),('ctx',C.c_void_p),('b',C.c_void_p)]
    co.cairo_set_font_face.argtypes=[C.c_void_p,C.c_void_p]; co.cairo_set_font_face(P.from_address(id(c)).ctx,ff)
SCRIPT,CAPS='Yellowtail-Regular.ttf','LeagueGothic.ttf'
class Sheet:
    def __init__(s,x0,y0,x1,y1,k):
        s.x0,s.y1,s.k=x0,y1,k; s.sf=cairo.ImageSurface(cairo.FORMAT_ARGB32,round((x1-x0)*k),round((y1-y0)*k)); s.c=cairo.Context(s.sf); s.c.scale(k,-k); s.c.translate(-x0,-y1); s.c.set_line_join(1); s.c.set_line_cap(1)
    def poly(s,p,f=None,st=None,w=1,close=True):
        c=s.c; c.new_path(); [c.line_to(*q[:2]) for q in p]
        if close: c.close_path()
        s.paint(f,st,w)
    def paint(s,f,st=None,w=1):
        c=s.c
        if f is not None: c.set_source_rgba(*(f if len(f)==4 else (*f,1))); (c.fill_preserve if st else c.fill)()
        if st is not None: c.set_source_rgba(*(st if len(st)==4 else (*st,1))); c.set_line_width(w); c.stroke()
        c.new_path()
    def circ(s,x,y,r,f=None,st=None,w=1): s.c.new_path(); s.c.arc(x,y,r,0,2*math.pi); s.paint(f,st,w)
    def text(s,t,x,y,size,col,f=CAPS,ang=0.,sx=1.,track=0.,outline=None,ow=1.):
        c=s.c; c.save(); c.translate(x,y); c.rotate(math.radians(ang)); c.scale(sx,-1); font(c,f); c.set_font_size(size)
        ws=[c.text_extents(ch).x_advance+track for ch in t] if track else None
        e=c.text_extents(t); W=sum(ws)-track if track else e.x_advance; cx=-W/2; cy=-(e.y_bearing+e.height/2)
        c.new_path()
        if track:
            for ch,w in zip(t,ws): c.move_to(cx,cy); c.text_path(ch); cx+=w
        else: c.move_to(cx,cy); c.text_path(t)
        c.scale(1/sx,1)
        if outline: c.set_source_rgb(*outline); c.set_line_width(ow*2); c.stroke_preserve()
        c.set_source_rgb(*col[:3]); c.fill(); c.restore()
    def save(s,n): s.sf.write_to_png(os.path.join(OUT,n+'.png')); print(n,s.sf.get_width(),s.sf.get_height())
    def grad(s,p,col,a0,a1,q0,q1):
        g=cairo.LinearGradient(*q0,*q1); g.add_color_stop_rgba(0,*col,a0); g.add_color_stop_rgba(1,*col,a1); s.c.new_path(); [s.c.line_to(*q) for q in p]; s.c.close_path(); s.c.set_source(g); s.c.fill()
def mix(a,b,t): return tuple(x+(y-x)*t for x,y in zip(a,b))
# ---- icons for the six neighbours and the telephone, unit size, y up
def icon(s,i,x,y,r,col,bg):
    c=s.c; c.save(); c.translate(x,y); c.scale(r,r); P=lambda p,f=col:s.poly(p,f); C=lambda a,b,q,f=col:s.circ(a,b,q,f)
    if i==0: # trumpet
        P([(-.9,.06),(.35,.12),(.85,.48),(.85,-.48),(.35,-.10),(-.9,-.04)]); s.c.rectangle(-.45,-.38,.62,.26); s.paint(None,col,.1); [P([(a,.05),(a+.11,.05),(a+.11,.42),(a,.42)]) for a in (-.36,-.17,.02)]; C(-.9,.01,.1)
    if i==1: # scissors
        s.poly([(-.55,.9),(.24,-.32)],None,col,.17,False); s.poly([(.55,.9),(-.24,-.32)],None,col,.17,False); s.circ(-.4,-.6,.25,None,col,.14); s.circ(.4,-.6,.25,None,col,.14); C(0,.05,.07,bg)
    if i==2: # top hat and wand
        P([(-.8,-.42),(.8,-.42),(.8,-.6),(-.8,-.6)]); P([(-.44,-.42),(-.52,.7),(.52,.7),(.44,-.42)]); P([(-.455,-.26),(.455,-.26),(.47,-.04),(-.47,-.04)],bg)
    if i==3: # parrot
        c.new_path(); c.move_to(-.1,.85); c.curve_to(.55,.9,.6,.2,.35,-.15); c.line_to(.02,-.95); c.line_to(-.16,-.3); c.curve_to(-.45,0,-.5,.35,-.38,.55); c.curve_to(-.62,.5,-.68,.35,-.62,.18); c.curve_to(-.85,.6,-.5,.85,-.1,.85); s.paint(col); C(-.14,.56,.09,bg); s.poly([(.05,.2),(.3,-.05),(.1,-.55)],bg)
    if i==4: # chess knight
        P([(-.55,-.85),(.55,-.85),(.55,-.66),(-.55,-.66)]); c.new_path(); c.move_to(-.42,-.6); c.line_to(.42,-.6); c.curve_to(.62,.1,.45,.75,-.1,.78); c.line_to(-.16,.95); c.line_to(-.3,.7); c.line_to(-.72,.2); c.line_to(-.56,.0); c.line_to(-.2,.18); c.curve_to(.05,.1,-.3,-.25,-.42,-.6); s.paint(col); C(-.2,.48,.07,bg)
    if i==5: # boxing glove
        c.new_path(); c.move_to(-.35,-.45); c.curve_to(-.95,.1,-.6,.85,.05,.8); c.curve_to(.75,.8,.8,.2,.55,-.05); c.line_to(.35,-.45); c.close_path(); s.paint(col); P([(-.38,-.55),(.38,-.55),(.42,-.88),(-.42,-.88)]); c.new_path(); c.arc(-.42,.12,.3,-1.2,1.9); s.paint(None,bg,.09)
    if i==6: # telephone
        c.new_path(); c.move_to(-.85,.45); c.curve_to(-.6,.95,.6,.95,.85,.45); c.line_to(.85,.2); c.line_to(.48,.2); c.line_to(.45,.42); c.curve_to(.2,.55,-.2,.55,-.45,.42); c.line_to(-.48,.2); c.line_to(-.85,.2); c.close_path(); s.paint(col); P([(-.3,.35),(.3,.35),(.7,-.7),(-.7,-.7)]); C(0,-.18,.27,bg); C(0,-.18,.1)
    c.restore()
def shoe(s,x,y,r,ang,f=None,st=None,w=.1):
    c=s.c; c.save(); c.translate(x,y); c.rotate(math.radians(ang)); c.scale(r,r)
    c.new_path(); c.move_to(-.32,-.05); c.curve_to(-.5,.6,-.35,1.05,.02,1.05); c.curve_to(.42,1.05,.5,.55,.3,-.05); c.close_path(); s.paint(f,st,w)
    c.new_path(); c.move_to(-.28,-.25); c.line_to(.27,-.25); c.curve_to(.36,-.95,-.36,-.95,-.28,-.25); c.close_path(); s.paint(f,st,w); c.restore()
def arrow(x,y,a,r=1.):
    p=[(0,19),(15,-2),(7,-2),(7,-17),(-7,-17),(-7,-2),(-15,-2)]; t=math.radians(a); return [(x+r*(u*math.cos(t)-v*math.sin(t)),y+r*(u*math.sin(t)+v*math.cos(t))) for u,v in p]
def star(x,y,r): return [(x+(r if k%2==0 else r*.45)*math.sin(k*math.pi/5),y+(r if k%2==0 else r*.45)*math.cos(k*math.pi/5)) for k in range(10)]
# ================= the playfield: the courtyard from above
def playfield():
    s=Sheet(0,0,620,1200,4); c=s.c
    s.poly([(0,0),(620,0),(620,1200),(0,1200)],NIGHT)
    # paving: rings of slabs round the middle of the yard, no two quite the same colour
    ox,oy=284,612
    r=26; k=0
    while r<760:
        w=24+k*1.6; n=max(8,int(2*math.pi*r/(34+k*1.4))); off=random.random()
        for i in range(n):
            a0=2*math.pi*(i+off)/n+.012*30/r; a1=2*math.pi*(i+1+off)/n-.012*30/r; g=1.3/max(r,30)
            t=random.random(); far=min(1,r/620); col=mix(mix(TEAL,TEAL2,.55*t),NIGHT,.25+.6*far)
            c.new_path(); c.arc(ox,oy,r+w-1.6,a0+g,a1-g); c.arc_negative(ox,oy,r,a1-g,a0+g); c.close_path(); s.paint(col)
        r+=w; k+=1
    # light thrown from the six windows, one beam to each shot
    for i,(x,x2) in enumerate(((46,80),(150,186),(222,236),(346,332),(418,382),(522,488))):
        h=HUES[i]; top=1010 if i in(0,5) else 760 if i in (1,4) else 900; w0,w1=17,58
        s.grad([(x-w0,top),(x+w0,top),(x2+w1,330),(x2-w1,330)],h,.40,.0,(x,top),(x2,380))
    # garden beds either side, in cut paper leaves
    def bed(pts,seed):
        rnd=random.Random(seed); s.poly(pts,mix(LEAF,INK,.62),CREAM,1.6); c.save(); c.new_path(); [c.line_to(*p) for p in pts]; c.close_path(); c.clip()
        xs=[p[0] for p in pts]; ys=[p[1] for p in pts]
        for _ in range(int((max(xs)-min(xs))*(max(ys)-min(ys))/110)):
            x,y=rnd.uniform(min(xs),max(xs)),rnd.uniform(min(ys),max(ys)); a=rnd.uniform(0,6.3); l=rnd.uniform(9,19); w=l*.32; f=mix(LEAF,rnd.choice((TEAL2,(.42,.55,.25),INK)),rnd.uniform(.1,.6))
            c.save(); c.translate(x,y); c.rotate(a); c.new_path(); c.move_to(0,0); c.curve_to(l*.3,w,l*.7,w,l,0); c.curve_to(l*.7,-w,l*.3,-w,0,0); s.paint(f); c.restore()
        for _ in range(int((max(xs)-min(xs))*(max(ys)-min(ys))/750)):
            x,y=rnd.uniform(min(xs),max(xs)),rnd.uniform(min(ys),max(ys)); q=rnd.choice((ROSE,MUST,CREAM))
            for j in range(5): s.circ(x+3*math.cos(j*1.257),y+3*math.sin(j*1.257),2.2,q)
            s.circ(x,y,1.6,INK)
        c.restore()
    bed([(76,735),(112,680),(178,690),(196,748),(196,872),(140,896),(76,928)],1); bed([L.mir(p) for p in ((76,735),(112,680),(178,690),(196,748),(196,872),(140,896),(76,928))],2)
    # the lower yard: a dark lawn with the title on it
    c.new_path(); c.move_to(132,300); c.line_to(132,452); c.curve_to(150,560,200,640,284,650); c.curve_to(368,640,418,560,436,452); c.line_to(436,300); c.line_to(372,268); c.curve_to(330,236,238,236,196,268); c.close_path(); s.paint((*INK,.80),CREAM,2.2)
    c.save(); c.translate(270,404); c.scale(1,1); 
    for a in range(0,360,12): # moon-ray lines
        t=math.radians(a); s.poly([(58*math.cos(t),58*math.sin(t)),(130*math.cos(t),130*math.sin(t))],None,(*TEAL2,.35),1.,False)
    c.restore()
    s.circ(270,404,58,mix(CREAM,MUST,.18)); 
    for x,y,q in ((240,430,8),(290,444,6),(300,382,9),(252,372,7)): s.circ(x,y,q,mix(CREAM,MUST,.38))
    # a paper-cut pair on the moon: a chair by a window, and somebody in it with binoculars
    s.text('Window',262,420,47,BRICK,SCRIPT,8,outline=INK,ow=3.4); s.text('Seat',280,381,47,BRICK,SCRIPT,8,outline=INK,ow=3.4)
    s.text('Window',262,420,47,CREAM,SCRIPT,8); s.text('Seat',280,381,47,CREAM,SCRIPT,8)
    # rooftops under the bumpers
    for (x,y),r in L.bumpers:
        for q,f in ((56,BRICK),(50,MUST),(44,BRICK),(38,INK)): s.circ(x,y,q,f)
        for a in range(0,360,30): t=math.radians(a+15); s.poly([(x+45*math.cos(t),y+45*math.sin(t)),(x+55*math.cos(t),y+55*math.sin(t))],None,INK,2,False)
    # loops: arrows painted up the lanes and round the back
    for i in (0,5):
        x=L.LAMPS['arrow%d'%(6 if i else 0)][1]; f=HUES[i]
        for k in range(5): y=800+k*30; s.poly([(x-13,y),(x,y+13),(x+13,y),(x+13,y-6),(x,y+7),(x-13,y-6)],(*f,.85))
    s.text('GOOD FENCES',284,1112,15,CREAM,CAPS,track=2.2); 
    # lanes at the bottom
    for x,t,f in ((47,'FIRE ESCAPE',MUST),(521,'BACK STAIRS',MUST)):
        s.poly([(x-20,300),(x+20,300),(x+20,470),(x-20,470)],(*INK,.72)); s.text(t,x,425,15,f,CAPS,90,track=1.2)
        for k in range(3): y=312+k*13; s.poly([(x-9,y),(x,y+8),(x+9,y),(x+9,y-4),(x,y+4),(x-9,y-4)],f)
    for x in (103,465): s.poly([(x-20,262),(x+20,262),(x+20,440),(x-20,440)],(*INK,.55)); [s.poly([(x-9,y),(x,y-8),(x+9,y),(x+9,y+4),(x,y-4),(x-9,y+4)],(*CREAM,.8)) for y in (395,380,365)]
    # apron side of the flippers
    s.poly([(20,230),(239,100),(329,100),(548,230),(440,204),(284,120),(128,204)],INK)
    s.poly([(548,40),(600,40),(600,980),(548,930)],mix(INK,NIGHT,.4)); 
    for k in range(8): y=300+k*70; s.poly([(570-11,y),(570,y+12),(570+11,y),(570+11,y-7),(570,y+5),(570-11,y-7)],(*MUST,.8))
    # every lamp's surround
    for n,(kind,x,y,a) in L.LAMPS.items():
        i=int(n[-1]) if n[-1].isdigit() else 0
        if kind=='arrow': f=HUES[i if i<3 else i-1] if i!=3 else CREAM; s.poly(arrow(x,y,a,1.24),INK,CREAM,1.3)
        if kind=='ring': s.circ(x,y,14.5,INK,CREAM,1.2)
        if kind=='round': s.circ(x,y,15.5,INK,CREAM,1.2)
        if kind=='small': s.circ(x,y,11.5,INK,CREAM,1.)
        if kind=='star': s.circ(x,y,16.5,INK,CREAM,1.2)
        if kind=='step': shoe(s,x,y,14.5,a,INK,(*CREAM,.7),.09)
        if kind=='bar': s.poly([(x-14,y-10),(x+14,y-10),(x+14,y+10),(x-14,y+10)],INK,CREAM,1.)
    for i in range(3): x,y=L.LAMPS['shh%d'%i][1:3]; 
    s.text('HEAT WAVE',491,596,12,CREAM,CAPS,90,track=1.6)
    s.text('PULL THE BLINDS',113,600,10.5,CREAM,CAPS,93,track=1.1)
    s.text('CASES CLOSED',284,232,10,CREAM,CAPS,track=1.2); s.text('SAME BALL AGAIN',284,158,7,CREAM,CAPS,track=.5)
    s.text('CALL IT IN',284,690,10.5,MUST,CAPS,track=1.1)
    s.save('ws_playfield')
    from PIL import Image
    f=os.path.join(OUT,'ws_playfield.png'); im=Image.open(f).convert('RGB'); im=im.point([min(255,round(255*(1-(1-v/255)**1.45))) for v in range(256)]*3); im.save(f)
def lampart():
    """What each lamp's lens carries (white on clear; the lens shows it dark)."""
    for i in range(7):
        s=Sheet(-14,-14,14,14,10); icon(s,i,0,0,9.2,(0,0,0),(1,1,1)); s.save('ws_lens_ring%d'%i)
    for n,t in [('shh%d'%i,q) for i,q in enumerate('SHH')]+[('eye%d'%i,q) for i,q in enumerate('EYE')]+[('mult%d'%i,'%dX'%(i+2)) for i in range(4)]+[('kick','OUT'),('kickR','OUT')]:
        s=Sheet(-14,-14,14,14,10); s.text(t,0,0,{1:15,2:15,3:11}[len(t)],(0,0,0)); s.save('ws_lens_'+n)
def plastics():
    for side in 'LR':
        p=L.slingL if side=='L' else L.slingR; xs=[q[0] for q in p]; ys=[q[1] for q in p]; m=16
        s=Sheet(min(xs)-m,min(ys)-m,max(xs)+m,max(ys)+m,6); c=s.c; cx,cy=sum(xs)/3,sum(ys)/3
        s.poly([(0,0),(620,0),(620,620),(0,620)],BRICK); s.poly([(cx+(q[0]-cx)*.99,cy+(q[1]-cy)*.99) for q in p],MUST); s.poly([(cx+(q[0]-cx)*.80,cy+(q[1]-cy)*.80) for q in p],INK)
        sg=1 if side=='L' else -1
        # a window blind with an eye behind it
        x,y=(152,342) if side=='L' else (416,342)
        c.save(); c.translate(x,y); c.new_path(); c.move_to(-15,0); c.curve_to(-7,12,7,12,15,0); c.curve_to(7,-12,-7,-12,-15,0); s.paint(CREAM); s.circ(0,0,6.6,TEAL2); s.circ(0,0,3.2,INK); s.circ(1.6,1.8,1.2,CREAM); c.restore()
        for k in range(3): s.poly([(x-15,y+17+k*7),(x-15+(24-k*4.5 if side=='L' else 30),y+17+k*7)] if side=='L' else [(x+15,y+17+k*7),(x+15-(24-k*4.5),y+17+k*7)],None,MUST,2.4,False)
        s.save('ws_sling'+side)
    # bumper cap: the sun of a heat wave
    s=Sheet(-40,-40,40,40,10); s.circ(0,0,60,BRICK)
    for k in range(16): t=k*math.pi/8; s.poly([(13*math.cos(t-.12),13*math.sin(t-.12)),(33*math.cos(t),33*math.sin(t)),(13*math.cos(t+.12),13*math.sin(t+.12))],MUST if k%2 else CREAM)
    s.circ(0,0,16,CREAM); s.circ(0,0,14,BRICK); s.text('100°',.5,0,15,CREAM); s.save('ws_cap')
    # the apron: two cards
    s=Sheet(0,0,620,120,4); s.poly([(0,0),(620,0),(620,120),(0,120)],INK)
    for k in range(0,680,14): s.poly([(k,0),(k-40,120)],None,(*TEAL,.6),3,False)
    s.save('ws_apron')
    s=Sheet(0,0,130,62,8); s.poly([(0,0),(130,0),(130,62),(0,62)],CREAM); s.poly([(4,4),(126,4),(126,58),(4,58)],None,BRICK,1); s.text('Who did it?',65,46,17,BRICK,SCRIPT)
    for k,t in enumerate(('WATCH A LIT WINDOW FOR A CLUE','EVERY CLUE PUTS A LIGHT OUT','CALL IT IN, THEN NAME THE LAST ONE')): s.text(t,65,30-k*9.5,8.6,INK,CAPS,track=.5)
    s.save('ws_card1')
    s=Sheet(0,0,130,62,8); s.poly([(0,0),(130,0),(130,62),(0,62)],CREAM); s.poly([(4,4),(126,4),(126,58),(4,58)],None,BRICK,1); s.text('Three balls',65,46,17,BRICK,SCRIPT)
    for k,t in enumerate(('FOOTSTEPS MEAN YOU HAVE BEEN SEEN','S-H-H PULLS THE BLINDS','NO TAPPING ON THE GLASS')): s.text(t,65,30-k*9.5,8.6,INK,CAPS,track=.5)
    s.save('ws_card2')
    # the sign on the roof
    s=Sheet(-120,-26,120,26,8); s.text('HOTEL  ALBA',0,0,44,(1,1,1),CAPS,track=5); s.save('ws_sign')
if __name__=='__main__': playfield(); lampart(); plastics()
