"""Turns simple solid models into pixel art in the field's manner: seen from
the game's side, lit from the upper left, each surface in the few tones of its
own colour, a dark line round the whole and its shadow on the ground.
make_ground_textures.py draws the howitzer, the shells and the tents with it.

A model is a function of points (x to the right, y toward the viewer, z up, in
map units) giving a list of (distance to a part's surface, its colour's name[,
lighter or darker]).
"""
import numpy as np

# A pixel (GroundStyle.PIXEL), samples across it, and how steeply it is seen:
# between the ground's 52 degrees and the men, who are drawn side-on.
CELL = 0.55
SUP = 3
E = np.radians(42)
v=lambda *a:np.array(a,float)
def noise(p,s,seed=0):
    q=p/s; i=np.floor(q); f=q-i; f=f*f*(3-2*f); out=0
    for a in range(8):
        o=np.array([a&1,a>>1&1,a>>2&1]); c=i+o
        h=np.modf(np.abs(np.sin(c@v(127.1,311.7,74.7)+seed)*43758.5453))[0]
        out=out+h*np.prod(np.where(o,f,1-f),-1)
    return out
def cap(p,a,b,r0,r1=None):
    a,b=v(*a),v(*b); r1=r0 if r1 is None else r1; ab=b-a
    t=np.clip((p-a)@ab/(ab@ab),0,1); return np.linalg.norm(p-a-t[...,None]*ab,axis=-1)-(r0+(r1-r0)*t)
def cyl(p,a,b,r0,r1=None):
    a,b=v(*a),v(*b); r1=r0 if r1 is None else r1; L=np.linalg.norm(b-a); d=(b-a)/L
    t=(p-a)@d; q=np.linalg.norm(p-a-t[...,None]*d,axis=-1)-(r0+(r1-r0)*np.clip(t/L,0,1)); e=np.abs(t-L/2)-L/2
    return np.minimum(np.maximum(q,e),0)+np.hypot(np.maximum(q,0),np.maximum(e,0))
def box(p,c,h,rot=0.):
    q=p-v(*c)
    if rot: q=np.stack([q[...,0]*np.cos(rot)+q[...,2]*np.sin(rot),q[...,1],-q[...,0]*np.sin(rot)+q[...,2]*np.cos(rot)],-1)
    q=np.abs(q)-v(*h); return np.linalg.norm(np.maximum(q,0),axis=-1)+np.minimum(q.max(-1),0)
def beam(p,a,b,hy,hz):
    a,b=v(*a),v(*b); m=(a+b)/2; d=b-a; return box(p,m,(np.linalg.norm(d)/2,hy,hz),np.arctan2(d[2],d[0]))
def wheel(p,y,r,n,tw):
    q=p-v(0,y,r); rad=np.hypot(q[...,0],q[...,2]); out=[]
    ring=lambda ri,ro,w:np.maximum(np.maximum(ri-rad,rad-ro),np.abs(q[...,1])-w)
    out+= [(ring(r-1.2,r,tw),"iron"),(ring(r-3.0,r-1.2,tw*.8),"wood")]
    a=np.arctan2(q[...,2],q[...,0]); k=2*np.pi/n; a=(a+.2)%k-k/2
    out.append((np.maximum(np.hypot(rad*np.sin(a),q[...,1])-.62,rad-r+2),"wood"))
    out+= [(cyl(p,(0,y-1.7,r),(0,y+1.7,r),2.3),"wood"),(cyl(p,(0,y,r),(0,y+2.3,r),1.1),"gunmetal")]
    return out
def shells(p):
    """Three heavy shells stood on end, brass fuzes up."""
    o=[]
    for i in range(3): o+= [(cyl(p,(i*5-5,0,0),(i*5-5,0,6),2.0),"olive"),(cap(p,(i*5-5,0,6),(i*5-5,0,9.5),1.9,.3),"brass")]
    return o
def howitzer(p):
    """A heavy howitzer: short barrel raised over its recoil gear, broad
    wheels, an open box trail with a spade. The barrel runs along +x."""
    o=wheel(p,-10.5,11.5,10,1.7)+wheel(p,10.5,11.5,10,1.7)
    d=v(np.cos(.62),0,np.sin(.62)); P=v(-1,0,14); n=v(-d[2],0,d[0]); at=lambda t,k=0.:tuple(P+d*t+n*k)
    o+= [(cyl(p,(0,-10,11.5),(0,10,11.5),1.4),"gunmetal"),(cyl(p,at(-9),at(9),4.2,3.8),"olive"),(cyl(p,at(9),at(27),3.5,3.1),"olive"),(cyl(p,at(25.5),at(28),3.9),"olive"),
     (cyl(p,at(28),at(28.3),2.2),"shade"),(cyl(p,at(-11.5),at(-8),4.7),"gunmetal"),(cyl(p,at(-5,-5),at(16,-5),1.9),"olive"),(cyl(p,at(-3,5),at(12,5),1.5),"olive"),
     (box(p,(0,-5.2,14.5),(4.5,.8,5)),"olive"),(box(p,(0,5.2,14.5),(4.5,.8,5)),"olive")]
    for s in(-1,1): o.append((beam(p,(3,s*5.2,10.5),(-35,s*3.4,2),1.1,2.1),"olive"))
    o+= [(box(p,(-20,0,5.6),(1,4,1)),"gunmetal"),(box(p,(-36,0,2.4),(1.1,6,3.2),.35),"gunmetal"),(cyl(p,(-3,11,17),(-3,14,17),2.4),"gunmetal")]
    return o
def ropes(p,L): return [(cap(p,a,b,.33),"rope") for a,b in L]+[(cap(p,(b[0],b[1],0),(b[0]*1.02,b[1]*1.02,1.8),.42),"rope") for a,b in L]
def bell(p,hosp=False):
    """A bell tent: low wall, gored cone on one pole, guy ropes, open door."""
    x,y,z=np.moveaxis(p,-1,0); r=np.hypot(x,y); a=np.arctan2(y,x)
    n=14; w=np.cos(a*n)*(1-np.exp(-(((a-np.radians(128)+np.pi)%(2*np.pi)-np.pi)/.42)**4) if hosp else 1); W=8; H=47; RR=27
    t=np.clip((z-W)/(H-W),0,1); prof=np.where(z<W,RR+1-.05*z, (RR+1.6)*(1-t)+1.0-3.2*np.sin(np.pi*t)*(1-.25*w)) 
    d=np.maximum((r-prof-.35*w)*.7,z-H)
    door=np.radians(72); da=(a-door+np.pi)%(2*np.pi)-np.pi; half=6.8*(1-np.clip(z/25,0,1)); side=r*np.sin(da); fr=np.cos(da)>0
    hole=fr&(np.abs(side)<half)&(z<25)
    m=np.where(hole,"shade","canvas")
    seam=(np.abs(np.sin(a*n/2))*r<.45)&(z>W)
    flap=fr&~hole&(np.abs(side)<half+2.2)&(z<26)
    if hosp:
        c=np.radians(128); dc=(a-c+np.pi)%(2*np.pi)-np.pi; s=r*np.sin(dc); q=(z-20)*1.15; f=(np.cos(dc)>0)&(np.abs(dc)<.47)
        m=np.where(f&(np.abs(s)<7.2)&(np.abs(q)<7.8),"cloth",m); m=np.where(f&(np.maximum(np.abs(s),np.abs(q))<5.6)&(np.minimum(np.abs(s),np.abs(q))<1.9),"red",m)
    o=[(d,m,np.where(seam|(np.abs(z-W)<.5),-1.1,0.)-np.where(hole,0,np.where(z<W-.5,.5,0))+np.where(flap,1.1,0))]
    o.append((cyl(p,(0,0,44),(0,0,49.5),1.1),"wood"))
    L=[]
    for k in range(10):
        g=k*2*np.pi/10+.1; 
        if abs((g-door+np.pi)%(2*np.pi)-np.pi)<.3: continue
        L.append(((28*np.cos(g),28*np.sin(g),W),(38*np.cos(g),38*np.sin(g),0)))
    return o+ropes(p,L)
# ---------- ruined houses ----------
# Half the ground a house stands on, along the map and down it (Ruins.HALF).
HOUSE=(36.,22.)
def near(p,lo,hi,part):
    """A part worked out only close to the box it lies in; farther off, how far
    that box is does as well and costs little."""
    lo,hi=v(*lo),v(*hi); far=box(p,(lo+hi)/2,(hi-lo)/2); i=far<4.
    d=np.maximum(far,3.); m=np.full(d.shape,"brick",object); add=np.zeros(d.shape)
    if i.any(): d[i],m[i],add[i]=part(p[i])
    return d,m,add
def heap(p,x,y,rx,ry,h,seed=0):
    return near(p,(x-rx*1.6,y-ry*1.6,0),(x+rx*1.6,y+ry*1.6,h*1.3+3),lambda q:mound(q,x,y,rx,ry,h,seed))
def mound(p,x,y,rx,ry,h,seed=0,what=("brick","spoil")):
    """Fallen masonry: a mound of lumps."""
    q=v(1,1,.6)*p; r=((p[...,0]-x)/rx)**2+((p[...,1]-y)/ry)**2
    lump=noise(q,2.6,seed); top=h*np.exp(-1.6*r)*(.75+.5*noise(q,6.,seed+2))+(lump-.45)*2.6*np.exp(-1.2*r)-.5
    return (np.maximum((p[...,2]-top)*.55,(np.sqrt(r)-1.25)*min(rx,ry)*.5),np.where(noise(q,3.1,seed+5)>.5,what[0],what[1]),(lump-.5)*3.4)
def masonry(p,a,b,tops,holes=(),plaster=0.,seed=0):
    lo,hi=np.minimum(a,b),np.maximum(a,b)
    return near(p,(lo[0]-2,lo[1]-2,0),(hi[0]+2,hi[1]+2,max(t[1] for t in tops)+4),lambda q:brickwork(q,a,b,tops,holes,plaster,seed))
def brickwork(p,a,b,tops,holes=(),plaster=0.,seed=0,thick=1.6):
    """A broken wall from a to b (x, y): `tops` its height along it as (share,
    height), `holes` its openings as (middle, half width, sill, head), all in
    map units, and how much of its plaster is left on it."""
    a,b=v(*a),v(*b); L=np.linalg.norm(b-a); d=(b-a)/L; q=p[...,:2]-a
    u=q@d; w=q@v(-d[1],d[0]); z=p[...,2]
    course=np.floor(z/2.2); jag=noise(np.stack([np.floor(u/2.6),course*0,course*0+seed],-1),1.4,seed)
    top=np.interp(u/L,[t[0] for t in tops],[t[1] for t in tops])+(jag-.5)*np.minimum(5.,1.+np.interp(u/L,[t[0] for t in tops],[t[1] for t in tops])*.16)
    s=np.maximum(np.maximum(np.abs(u-L/2)-L/2,np.abs(w)-thick),np.maximum(-z,(z-top)*.5))
    frame=np.zeros(z.shape,bool)
    for m,h,lo,hi in holes:
        o=np.maximum(np.abs(u-m)-h,np.abs(z-(lo+hi)/2)-(hi-lo)/2); s=np.maximum(s,-o); frame|=(o<1.3)&(lo>0)
    joint=(np.mod(z,2.2)<.5)|(np.abs(np.mod(u+np.mod(course,2)*2.4,4.8)-.3)<.3)
    kept=noise(np.stack([u,z,u*0],-1),7.,seed+4)<plaster
    return (s,np.where(frame,"stone",np.where(kept&(z<top-2.),"plaster","brick")),np.where(frame,.4,np.where(kept,0.,np.where(joint,-1.2,.2)))+np.where(z>top-1.4,.8,0.))
def remains(kind):
    """What is left of a small house (see wall_ruin): low, and no more than 36 wide."""
    def f(p):
        W=lambda a,b,tops,holes=(),pl=.3: masonry(p,a,b,tops,holes,pl,kind*9+3)
        if kind==0: return [W((-15,-6),(13,-6),[(0,22),(.3,17),(.55,9),(1,3)]),W((-15,-6),(-15,7),[(0,22),(.5,13),(1,4)]),heap(p,2,0,10,6,4,1)]
        if kind==1: return [W((-16,0),(16,0),[(0,5),(.2,15),(.45,18),(.6,7),(.8,11),(1,4)],[(13,3.2,6,15)],.5),heap(p,9,3,8,4,3.5,2)]
        if kind==2: return [(np.maximum(box(p,(0,-2,15),(4.6,3.6,15)),(p[...,2]-27-(noise(p,2.4,4)-.5)*7)*.5),"brick",np.where(np.mod(p[...,2],2.2)<.5,-1.2,0.)),W((4,-2),(16,-2),[(0,11),(.5,6),(1,3)]),heap(p,-6,3,9,5,4.5,3)]
        if kind==3: return [W((15,-6),(15,6),[(0,13),(.5,10),(1,4)]),W((-10,-6),(15,-6),[(0,3),(.3,7),(.7,5),(1,13)],(),.55),heap(p,-3,2,8,4,3,4)]
        return [heap(p,-4,0,12,7,8,5),heap(p,9,2,8,5,5,6),(cyl(p,(-14,4,1.4),(6,-2,8),1.2),"bark")]
    return f
def house(kind,state,front):
    """A ruined house: kind 0 a farm, 1 a cottage, 2 a chapel; state 0 its
    walls standing, 1 broken down, 2 a heap. Its walls lie along the map and
    down it, with a doorway in either end. `front` is the near wall alone, for
    the men inside stand between it and the rest."""
    X,Y=HOUSE; k=(1.6,.8,.0)[state]; up=lambda t:[(u,max(h*k,2.5+2.*((u*7)%1))) for u,h in t]
    white=(.42,.66,.2)[kind]; sd=kind*7+state*3
    def f(p):
        o=[]
        if front:
            low={0:[(0,15),(.12,9),(.3,8),(.42,4),(.6,3),(.7,8),(.88,9),(1,17)],1:[(0,8),(.2,9),(.4,5),(.75,3),(.9,7),(1,6)],2:[(0,17),(.1,10),(.35,7),(.5,3),(.62,3),(.8,9),(1,8)]}[kind]
            o.append(masonry(p,(-X,Y),(X,Y),[(u,h*(1.25,.9,0.)[state]+(0 if state<2 else 2.5+2.*((u*7)%1))) for u,h in low],(),white,sd+1))
            o+=[heap(p,-8+kind*9,Y+1,12,5,5+state*1.5,sd),heap(p,X-6,Y+2,8,5,4.5,sd+1)]
            return o
        rear={0:[(0,30),(.2,28),(.34,31),(.5,24),(.62,27),(.74,17),(.88,24),(1,29)],1:[(0,22),(.25,25),(.42,24),(.55,12),(.68,10),(.8,20),(1,23)],2:[(0,46),(.24,45),(.27,31),(.45,33),(.62,28),(.74,16),(.9,19),(1,24)]}[kind]
        hole={0:[(15,3.6,10,21),(45,3.6,10,21)],1:[(17,3.4,8,17)],2:[(28,3.2,8,24),(43,3.2,8,24)]}[kind] if state<2 else []
        o.append(masonry(p,(-X,-Y),(X,-Y),up(rear),[(m*1.2,h*1.35,lo*1.3,min(hi*1.6,lo*1.3+10) if state else hi*1.6) for m,h,lo,hi in hole],white,sd+2))
        door=[(Y,6.,-1,30 if state==0 else 90)]
        west={0:[(0,30),(.22,38),(.5,49),(.68,40),(.86,26),(1,15)],1:[(0,22),(.3,24),(.5,27),(.7,17),(1,8)],2:[(0,46),(.38,44),(.44,30),(.7,22),(1,16)]}[kind]
        east={0:[(0,29),(.2,31),(.4,22),(.62,20),(.8,22),(1,17)],1:[(0,23),(.25,31),(.5,38),(.66,27),(.85,14),(1,6)],2:[(0,24),(.3,20),(.6,22),(1,9)]}[kind]
        o.append(masonry(p,(-X,-Y),(-X,Y),up(west),door,white,sd+3)); o.append(masonry(p,(X,-Y),(X,Y),up(east),door,white,sd+4))
        o.append(heap(p,-15+kind*12,-Y+5,13,8,(4.5,9,11)[state],sd+5)); o.append(heap(p,X-9,-Y+7,10,7,(3.5,7,8.5)[state],sd+6))
        if state==2: o.append(heap(p,-X+6,1,11,13,8,sd+7))
        if state==1: o.append(heap(p,X+2,-6,8,9,6,sd+7))
        # The floor, and what fell of the roof.
        x,y,z=np.moveaxis(p,-1,0); o.append((np.maximum(np.maximum(np.abs(x)-X,np.abs(y)-Y),z-.5)*.8,np.where(noise(p,5.,sd)>.55,"spoil","brick"),(noise(p,1.8,sd)-.5)*3-2.2))
        beams={0:[((-22,-10,27),(-4,8,1)),((8,-15,24),(20,6,1)),((-2,-14,1.6),(24,3,1.6))],1:[((-20,-14,20),(-6,5,1)),((4,-12,1.6),(22,-2,1.6))],2:[((2,-15,26),(12,7,1)),((-18,4,1.6),(4,10,1.6))]}[kind]
        for a,b in beams: o.append((cyl(p,(a[0],a[1],max(1.4,a[2]*k)),b,1.25),"bark"))
        if kind==0 and state==0: o.append((np.maximum(box(p,(X-7,-Y+1,38),(5,3.6,34)),(p[...,2]-66-(noise(p,2.4,4)-.5)*7)*.5),"brick",np.where(np.mod(p[...,2],2.2)<.5,-1.2,0.)))
        return o
    return f
def scene(f,p):
    ds=f(p); D=np.stack([o[0] for o in ds]); k=D.argmin(0); d=np.take_along_axis(D,k[None],0)[0]; return ds,k,d
def render(f, colours, size, below, yaw=0.0):
    """The model as pixels: size (wide, high), its middle at the middle of the
    width and so many rows above the bottom edge."""
    names = list(colours)
    PAL = np.array([[[int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in (colours[n] + [colours[n][-1]] * 6)[:6]] for n in names], np.uint8)
    W, H = size
    ox, oy = W / 2 * CELL, (H - below) * CELL
    gw,gh=W*SUP,H*SUP; X,Y=np.meshgrid((np.arange(gw)+.5)/SUP*CELL-ox,oy-(np.arange(gh)+.5)/SUP*CELL)
    out=v(0,np.cos(E),np.sin(E)); up=v(0,-np.sin(E),np.cos(E)); c,s=np.cos(yaw),np.sin(yaw); M=np.array([[c,s,0],[-s,c,0],[0,0,1]])
    L=v(-.55,.38,.85); L/=np.linalg.norm(L)
    M=M.T; O=(X[...,None]*v(1,0,0)+Y[...,None]*up+out*90).reshape(-1,3)@M.T; dr=-(M@out); Ll=M@L
    def march(o,dv,T,n=90):
        t=np.zeros(len(o)); live=np.ones(len(o),bool); hit=np.zeros(len(o),bool)
        for _ in range(n):
            i=np.where(live)[0]
            if not len(i): break
            d=scene(f,o[i]+t[i,None]*dv)[2]; h=d<.06; hit[i[h]]=1; t[i]+=np.where(h,0,np.maximum(d*.9,.05)); live[i[h]]=0; live[i[t[i]>T]]=0
        return t,hit
    t,hit=march(O,dr,170)
    tg=O[:,2]/-dr[2]; hit&=t<tg+.1
    mat=np.full(len(O),-1); lev=np.zeros(len(O)); dep=np.where(hit,t,1e3)
    i=np.where(hit)[0]; P=O[i]+t[i,None]*dr; ds,k,_=scene(f,P)
    e=.12; g=np.stack([scene(f,P+e*ax)[2]-scene(f,P-e*ax)[2] for ax in np.eye(3)],-1); g/=np.linalg.norm(g,axis=1)[:,None]+1e-9
    m=np.empty(len(i),object); add=np.zeros(len(i))
    for j,o in enumerate(ds):
        w=k==j; m[w]=o[1][w] if isinstance(o[1],np.ndarray) else o[1]
        if len(o)>2: add[w]=o[2][w]
    _,sh=march(P+g*.5,Ll,70,60)
    lam=np.clip(g@Ll,0,1)*np.where(sh,.35,1)
    l=.7+4.0*lam+add+(noise(P,5.,3)-.5)*1.5+(noise(P,1.6,8)-.5)*1.0
    # Mud splashed up from the ground.
    md=P[:,2]+ (noise(P,3.2,5)-.5)*9 < (3.4 if f in (howitzer, shells) else 3.6)
    md&=~np.isin(m.astype(str),["shade","brass"]); m[md]="mud"
    mat[i]=[names.index(q) for q in m]; lev[i]=l
    G=O+tg[:,None]*dr; _,gs=march(G+v(0,0,.1),Ll,90,70); gs&=~hit
    r=lambda a:a.reshape(H,SUP,W,SUP).transpose(0,2,1,3).reshape(H,W,-1)
    mat,lev,dep,gs=r(mat),r(lev),r(dep),r(gs); img=np.zeros((H,W,4),np.uint8)
    cnt=np.stack([(mat==j).sum(-1) for j in range(len(names))],-1); solid=cnt.sum(-1)>=4; b=cnt.argmax(-1)
    w=mat==b[...,None]; lv=(lev*w).sum(-1)/np.maximum(w.sum(-1),1); dd=np.where(mat>=0,dep,0).sum(-1)/np.maximum((mat>=0).sum(-1),1); dd=np.where(solid,dd,1e3)
    # A darker line where something nearer passes in front.
    for ax,sg in((0,1),(0,-1),(1,1),(1,-1)):
        o=np.roll(dd,sg,ax); lv-=np.where(solid&(o<dd-3.2),1.3,0)
    solid[[0,-1]]=0; solid[:,[0,-1]]=0
    q=np.clip(np.floor(lv),0,5).astype(int); shd=gs.mean(-1)>.5
    img[shd]=(24,18,13,84); img[solid]=np.concatenate([PAL[b[solid],q[solid]],np.full((solid.sum(),1),255,np.uint8)],1)
    thin=np.isin(b,[names.index("rope")])&solid; body=solid&~thin; n=np.zeros_like(solid)
    for ax,sg in((0,1),(0,-1),(1,1),(1,-1)): n|=np.roll(body,sg,ax)
    img[n&~solid]=(29,27,17,255)
    return img
