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
