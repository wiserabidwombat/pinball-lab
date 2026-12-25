"""Window Seat: the six neighbours as shadows on their curtains. One sheet: a row each, eight frames of what they do at
night, then one of them standing still and looking straight at you.   python3 ws_people.py <out png>"""
import cairo, math, sys
from PIL import Image, ImageFilter
import numpy as np
CW,CH,F=248,168,9
sf=cairo.ImageSurface(cairo.FORMAT_ARGB32,CW*F*2,CH*6*2); c=cairo.Context(sf); c.scale(2,2)
def limb(p,w0,w1=None):
    w1=w0 if w1 is None else w1
    for a,b in zip(p,p[1:]):
        d=math.dist(a,b) or 1; nx,ny=(b[1]-a[1])/d,-(b[0]-a[0])/d; c.new_path(); c.move_to(a[0]+nx*w0,a[1]+ny*w0); c.line_to(b[0]+nx*w1,b[1]+ny*w1); c.line_to(b[0]-nx*w1,b[1]-ny*w1); c.line_to(a[0]-nx*w0,a[1]-ny*w0); c.close_path(); c.fill(); dot(*a,w0); dot(*b,w1); w0=w1
def dot(x,y,r,ry=None,rot=0): c.save(); c.translate(x,y); c.rotate(rot); c.scale(r,ry or r); c.new_path(); c.arc(0,0,1,0,7); c.fill(); c.restore()
def poly(p): c.new_path(); [c.line_to(*q) for q in p]; c.close_path(); c.fill()
def curve(p0,*segs): c.new_path(); c.move_to(*p0); [c.curve_to(*s) if len(s)==6 else c.line_to(*s) for s in segs]; c.close_path(); c.fill()
def torso(x,y,w,h,hip): curve((x-w*.32,y),(x-w,y+4,x-w,y+16,x-w*.93,y+h*.5),(x-hip,y+h),(x+hip,y+h),(x+w*.93,y+h*.5),(x+w,y+16,x+w,y+4,x+w*.32,y))
def head(x,y,r=15,face=1):                       # face: 1 looks right, -1 left, 0 at you
    dot(x,y,r*.86,r*1.08)
    if face: curve((x+face*r*.6,y-r*.5),(x+face*r*.98,y-r*.1),(x+face*r*1.24,y+r*.22),(x+face*r*.92,y+r*.32),(x+face*r*.95,y+r*.75),(x+face*r*.5,y+r*1.02),(x,y+r))
    poly([(x-r*.42,y+r*.7),(x+r*.42,y+r*.7),(x+r*.5,y+r*1.7),(x-r*.5,y+r*1.7)])
def fedora(x,y,r,f=1): dot(x+f*2,y-r*.55,r*1.6,r*.22,-.06*f); curve((x-r*.95,y-r*.55),(x-r*.95,y-r*1.7,x-r*.3,y-r*1.75,x,y-r*1.5),(x+r*.3,y-r*1.75,x+r*.95,y-r*1.7,x+r*.95,y-r*.55))
def lamp(x,y): poly([(x-15,y),(x+15,y),(x+9,y-20),(x-9,y-20)]); limb([(x,y),(x,170)],1.4)
def plant(x,y): 
    poly([(x-11,y),(x+11,y),(x+8,y+22),(x-8,y+22)])
    for a in (-1.1,-.6,-.2,.25,.7,1.15): limb([(x,y),(x+14*math.sin(a),y-16*math.cos(a)),(x+30*math.sin(a),y-24*math.cos(a*1.3))],1.2,2.2)
for row in range(6):
    for f in range(F):
        c.save(); c.translate(f*CW,row*CH); c.rectangle(0,0,CW,CH); c.clip(); t=f/8*2*math.pi; s,co=math.sin(t),math.cos(t); still=f==8; X=124
        if still:
            w,hp,r=[(34,30,16),(27,26,14.5),(36,34,15.5),(40,42,16),(33,31,15.5),(40,30,16)][row]; torso(X,78,w,96,hp); head(X,56,r,0)
            limb([(X-w+7,92),(X-w-2,130),(X-w+2,172)],8,7); limb([(X+w-7,92),(X+w+2,130),(X+w-2,172)],8,7)
            if row==0: fedora(X,55,16,0)
            if row==1: dot(X,36,9); 
            if row==2: poly([(X-26,46),(X+26,46),(X+26,42),(X-26,42)]); poly([(X-15,43),(X-17,8),(X+17,8),(X+15,43)]); poly([(X-20,80),(X-60,172),(X+60,172),(X+20,80)])
            if row==3: [dot(X+q*8,38+abs(q)*4,6.5) for q in (-2,-1,0,1,2)]; dot(X+42,72,7,10); dot(X+42,61,6)
            if row==4: dot(X-13,46,8,6); dot(X+13,46,8,6); curve((X-12,60),(X-10,86),(X,92),(X+10,86),(X+12,60))
            if row==5: dot(X-w-1,168,13); dot(X+w+1,168,13)
        elif row==0:
            y=4*abs(s); a=-.16+.13*s; x=100; torso(x,84+y,33,90,29); head(x+3,60+y,15.5,1); fedora(x+4,59+y,15.5)
            m=(x+20,64+y); u=(math.cos(a),math.sin(a)); P=lambda d,e:(m[0]+u[0]*d-u[1]*e,m[1]+u[1]*d+u[0]*e)
            limb([P(0,0),P(48,0)],2.2); poly([P(44,-3),P(60,-7),P(74,-19),P(74,19),P(60,7),P(44,3)]); limb([P(14,0),P(14,12),P(40,12),P(40,0)],2); [limb([P(q,-9),P(q,4)],1.6) for q in (22,28,34)]
            limb([(x-16,94+y),(x+4,122+y),P(24,7)],9,6); limb([(x+20,96+y),(x+34,116+y),P(32,9)],8,6); lamp(206,104)
        elif row==1:
            q=s*7; torso(86,80,26,96,25); head(90,58+co,14.5,1); dot(77,46+co,9.5); limb([(98,94),(122,104+q*.4),(146+q,92-q)],7,4.5); limb([(74,94),(90,122),(128,118)],7,4.5)
            limb([(146+q,92-q),(156+q,88-q)],1.4); curve((160,70),(150,66,146,76,150,92),(156,110),(146,140),(194,140),(184,110),(190,92),(194,76,190,66,180,70),(178,60),(162,60)); limb([(170,60),(170,52)],3); limb([(170,140),(170,172)],2.4); dot(170,51,5); limb([(128,118),(152,112)],1.2)
        elif row==2:
            x=92; poly([(x-16,82),(x-54-4*s,172),(x+46+4*s,172),(x+16,82)]); torso(x,80,29,94,28); head(x+2,58,15,1); poly([(x-22,49),(x+27,47),(x+27,43),(x-22,45)]); poly([(x-13,46),(x-15,12),(x+19,10),(x+17,45)]); curve((x+14,66),(x+24,82),(x+8,74))
            hx,hy=x+58+10*co,72+14*s; limb([(x+18,92),(x+40,100+5*s),(hx,hy)],8,5); limb([(hx,hy),(hx+22+4*co,hy-16+7*s)],1.7); [dot(hx+30+12*math.cos(t+q),hy-24+12*math.sin(t*2+q),1.9) for q in (0,2.1,4.2)]
            poly([(176,142),(226,142),(226,172),(176,172)]); poly([(182,140),(214,140),(211,114),(185,114)]); dot(198,140,24,2.6); up=max(0,s)*17; dot(198,112-up*.6,8,7); dot(194,101-up,2.6,9,-.15); dot(202,101-up,2.6,9,.15)
        elif row==3:
            x=84; torso(x,82,37,90,40); head(x+3,60,15.5,1); [dot(x+3+15*math.cos(q),58+15*math.sin(q),6.2) for q in (-2.9,-2.4,-1.9,-1.4,-.95)]; b=4*s; limb([(x+22,98),(x+46,112),(x+66,88+b)],9,5)
            px,py=x+72,72+b; dot(px,py,8,12.5,.25); dot(px+3,py-14,7); curve((px+9,py-17),(px+17,py-13),(px+10,py-9)); poly([(px-4,py+8),(px-13,py+34),(px-3,py+12)]); fl=s if f%2 else -.2; curve((px-4,py-6),(px-26,py-18*fl-6),(px-18,py+8))
            limb([(206,0),(206,34)],1); c.set_line_width(1.7); [(c.new_path(),c.move_to(206+q*20,112),c.curve_to(206+q*20,30,206+q*7,34,206,34),c.stroke()) for q in (-1,-.6,-.2,.2,.6,1)]; poly([(184,110),(228,110),(228,116),(184,116)]); limb([(192,88),(220,88)],1.4)
        elif row==4:
            x=78; nod=2*s; torso(x,84,32,90,30); head(x+5,62+nod,15.5,1); curve((x+2,72+nod),(x+18,96+nod),(x+24,70+nod)); dot(x+16,55+nod,5.6,4.6); dot(x-9,54+nod,8,12)
            poly([(116,136),(222,136),(222,142),(116,142)]); limb([(170,142),(170,172)],4); poly([(136,130),(204,130),(204,136),(136,136)])
            for q,h in ((144,14),(154,20),(166,12),(184,22),(196,15)): poly([(q-4,130),(q+4,130),(q+1.6,130-h*.7),(q-1.6,130-h*.7)]); dot(q,130-h,3.3)
            k=max(0,s); hx,hy=150+22*(.5-.5*co),112-22*k; limb([(x+18,98),(x+40,122),(hx,hy)],8,4.8); poly([(hx-1,hy+12),(hx+7,hy+12),(hx+5,hy),(hx+1,hy)]); limb([(x+22,75+nod),(x+33,82+nod)],1.5); poly([(x+30,76+nod),(x+39,76+nod),(x+37,87+nod),(x+32,87+nod)]); [dot(x+36+3*math.sin(t+j),68-j*9+nod,2+j*.7) for j in range(3)]
        elif row==5:
            jab=[0,.45,1,.5,0,.2,.1,0][f]; swing=[0,0,.1,.2,.13,.02,-.06,-.03][f]; x=84+jab*6; torso(x,84,37,90,28); head(x+7,60,15,1); limb([(x-20,98),(x-2,122),(x+26,96)],10,7); dot(x+30,92,12,11)
            hx=x+48+jab*30; limb([(x+22,98),(x+36+jab*10,110-jab*12),(hx,90)],10,7); dot(hx+4,89,13,11.5)
            c.save(); c.translate(184,0); c.rotate(-swing); limb([(0,-6),(0,34)],1.6); curve((-15,36),(-19,70,-19,110,-15,138),(15,138),(19,110,19,70,15,36)); c.restore()
        c.restore()
im=Image.frombuffer('RGBA',(CW*F*2,CH*6*2),bytes(sf.get_data()),'raw','BGRA',0,1).getchannel('A').resize((CW*F,CH*6),Image.LANCZOS)
a=np.asarray(im.filter(ImageFilter.GaussianBlur(1.3))).astype(float)*.72+np.asarray(im.filter(ImageFilter.GaussianBlur(4))).astype(float)*.28
Image.fromarray((255-a*.965).clip(0,255).astype('uint8')).save(sys.argv[1])
