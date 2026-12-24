"""The campaign map's island (terrain only). Usage: worldmap.py <scale> <samples> <out.png>. The picture is 1600x720 (a wide phone); level positions count from its middle 1280x720; 100 px = 1 unit."""
import sys; from kit import *
S,SM,OUT=float(sys.argv[1]),int(sys.argv[2]),sys.argv[3]; EL=52; se,ce=math.sin(math.radians(EL)),math.cos(math.radians(EL))
# lands: screen centres; first three numbers are the ground colour, then the second colour
LANDS=dict(green=((230,560),'#6fbf3a','#8ed04c'),grave=((205,275),'#6b7d4c','#59683f'),frost=((520,200),'#eef6ff','#cfe2fb'),sun=((560,520),'#eab46a','#d99a55'),jungle=((835,560),'#2f9444','#46ab4a'),ember=((1095,460),'#6b5058','#54404c'),void=((930,200),'#5a4a74','#483a62'))
EXTRA=[((110,480),'green'),((330,620),'green'),((330,480),'green'),((120,380),'grave'),((320,190),'grave'),((420,260),'frost'),((640,170),'frost'),((500,410),'sun'),((650,610),'sun'),((760,460),'jungle'),((900,640),'jungle'),((1000,590),'ember'),((1160,330),'ember'),((1030,240),'void'),((820,260),'void')]
def noise(X,Y,sc,seed,oct=4):
    r=np.random.RandomState(seed); o=np.zeros_like(X); a=1.;t=0
    for i in range(oct):
        g=r.rand(64,64).astype(np.float32); x=X/sc*2**i%64; y=Y/sc*2**i%64; xi=x.astype(int); yi=y.astype(int); fx=x-xi; fy=y-yi; fx=fx*fx*(3-2*fx); fy=fy*fy*(3-2*fy); x1=(xi+1)%64; y1=(yi+1)%64
        o+=a*((g[xi,yi]*(1-fx)+g[x1,yi]*fx)*(1-fy)+(g[xi,y1]*(1-fx)+g[x1,y1]*fx)*fy); t+=a; a*=.5
    return o/t
x=np.arange(-160,1441,2.6,dtype=np.float32); y=np.arange(-190,900,2.6,dtype=np.float32); X,Y=np.meshgrid(x,y,indexing='ij') # screen px of the ground at sea level
wx=X+70*(noise(X+500,Y+500,95,1)-.5)*2; wy=Y+70*(noise(X+500,Y+500,95,2)-.5)*2
ids=list(LANDS); seeds=[(v[0],k) for k,v in LANDS.items()]+EXTRA; D=np.full((len(ids),)+X.shape,1e9,np.float32)
for (sx,sy),k in seeds: i=ids.index(k); D[i]=np.minimum(D[i],np.hypot(wx-sx,(wy-sy)*1.15))
W=np.exp(-(D-D.min(0))/9.); W/=W.sum(0); w=dict(zip(ids,W))
# coast: an oval with bays
c=1-np.maximum(np.abs((wx-640)/585),np.abs((wy-385)/305)) ; e=1-(np.abs((wx-640)/600)**3.2+np.abs((wy-388)/312)**3.2)**(1/3.2)
coast=e*3.0+.16*(noise(X+500,Y+500,60,3)-.5)*2
def bump(cx,cy,r): return np.exp(-(((X-cx)**2+((Y-cy)*1.25)**2)/r**2))
coast-=.75*bump(700,730,60)+.8*bump(395,55,60)+.9*bump(-10,440,55)+.7*bump(1260,560,60)+.8*bump(770,60,55)+.5*bump(450,725,45)
st=lambda a,b,v: (lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
land=st(0,.10,coast); H=land*.26-.12*(1-land)
n1=noise(X+500,Y+500,42,4); n2=noise(X+500,Y+500,16,5,3); rid=1-np.abs(noise(X+500,Y+500,34,6)-.5)*2; rid=np.clip((rid-.55)/.45,0,1)
PTS=[(120,590),(250,625),(330,515),(170,405),(235,265),(400,305),(540,215),(505,415),(600,590),(830,575),(1010,600),(1130,455),(940,265)]
def spl(p,n=26):
    p=[p[0]]+p+[p[-1]]; o=[]
    for i in range(1,len(p)-2):
        for k in range(n): t=k/n; o.append(tuple(.5*((2*p[i][j])+(-p[i-1][j]+p[i+1][j])*t+(2*p[i-1][j]-5*p[i][j]+4*p[i+1][j]-p[i+2][j])*t*t+(-p[i-1][j]+3*p[i][j]-3*p[i+1][j]+p[i+2][j])*t**3) for j in(0,1)))
    return o+[p[-1]]
road=np.full(X.shape,1e9,np.float32)
for a in spl(PTS): road=np.minimum(road,np.hypot(X-a[0],(Y-a[1])*1.2))
clear=1-st(22,60,road)
for a in PTS: clear=np.maximum(clear,1-st(38,80,np.hypot(X-a[0],(Y-a[1]+14)*1.2)))
hill=(n1-.45)*.34+(n2-.5)*.05
peaks=lambda L_: sum(h*np.clip(1-np.hypot(X-cx,(Y-cy)*1.2)/r,0,1)**1.15 for cx,cy,r,h in L_)
MF=[(455,120,75,1.0),(620,115,80,1.15),(690,200,70,.95),(400,205,48,.55),(610,300,50,.5),(530,95,60,.8)]; ME=[(1185,350,95,1.35),(1075,330,55,.7),(1200,520,55,.65)]; MV=[(850,150,60,.85),(1010,140,75,1.0),(1040,270,50,.6),(830,300,45,.5)]
mt=(peaks(MF)*w['frost']+peaks(ME)*np.maximum(w['ember'],.0)+peaks(MV)*w['void'])*(1-clear)*(.62+.75*rid+.25*n2)
mesa=sum(h*st(0,.35,1-np.hypot(X-cx,(Y-cy)*1.2)/r+(n2-.5)*.5) for cx,cy,r,h in[(455,560,42,.42),(690,520,40,.40),(560,450,30,.30),(480,480,28,.25)])*w['sun']*(1-clear)
cr=np.hypot(X-1185,(Y-350)*1.2); mt=np.where(cr<30,np.minimum(mt,mt*0+.95),mt)
H+=land*(np.clip(hill,-.1,.3)*(1-.8*clear)*(1-.6*w['grave'])+.02*(1-clear))+land*(mt+mesa)
# rivers and ponds
def line(p): 
    d=np.full(X.shape,1e9,np.float32)
    for a in spl(p,30): d=np.minimum(d,np.hypot(X-a[0],(Y-a[1])*1.15))
    return d+(n1-.5)*8
riv=line([(745,430),(770,500),(735,560),(760,640),(700,740)]); pond=np.minimum(np.hypot(X-300,(Y-330)*1.5),np.hypot(X-120,(Y-315)*1.5)+8)+(n1-.5)*26; pond=np.minimum(pond,np.hypot(X-330,(Y-215)*1.5)+10+(n1-.5)*26)
lava=np.minimum(line([(1183,362),(1150,395),(1205,440),(1175,500),(1110,520),(1090,560)]),line([(1205,440),(1250,470),(1300,480)])); rift=np.minimum(line([(870,215),(900,190),(880,150),(930,110)]),line([(1000,300),(1010,240),(990,190)]))
wet=np.maximum((1-st(7,13,riv))*(1-(1-st(9,16,road))),(1-st(20,30,pond))*w['grave']); H=H*(1-wet)+(-.05)*wet
lv=np.maximum((1-st(4,8,lava))*(1-(1-st(9,16,road))),(1-st(16,20,cr))); rf=(1-st(3,6,rift))*(1-(1-st(9,16,road))); H-=.05*np.maximum(lv,rf)*(cr>24)
# colours (linear)
col=np.zeros(X.shape+(3,),np.float32); C=lambda h: np.array(srgb(h),np.float32); m=lambda a,b,t: a*(1-t[...,None])+b*t[...,None]
for k,v in LANDS.items(): col+=w[k][...,None]*m(C(v[1])+0*col,C(v[2]),st(.42,.6,n1))
gy,gx=np.gradient(H,2.6*.01/se,2.6*.01,axis=(1,0)); slope=np.hypot(gx,gy)
col=m(col,C('#9db4d8'),st(.75,1.3,slope)*w['frost']); col=m(col,C('#35262f'),st(.5,1.1,slope)*w['ember']); col=m(col,C('#33284c'),st(.6,1.2,slope)*w['void']); col=m(col,C('#b9623c'),st(.6,1.2,slope)*w['sun']); col=m(col,C('#8a7a5a'),st(1.,1.6,slope)*(w['green']+w['grave']+w['jungle']))
sand=st(.0,.03,coast)*(1-st(.07,.16,coast)); col=m(col,C('#f0d79a'),sand*(1-.8*w['ember']-.7*w['void']-.6*w['frost'])); shore=(1-st(13,19,riv)); col=m(col,C('#d9c98a'),shore*(1-wet)*.8)
col=m(col,C('#d9b67a'),(1-st(6.5,10.5,road))*.9*(1-.35*w['frost']))
emit=np.zeros_like(col); emit=m(emit,C('#ff7a1c')*1.5,lv); emit=m(emit,C('#d94dff')*1.2,rf); col=m(col,C('#3a0a00'),np.maximum(lv,rf))
s=reset((int(1600*S),int(720*S)),16.0,(6.4,0,0),SM,False,EL)
cam=s.camera; # ground point of screen (x,y): X=x/100, Yw=(360-y)/100/sin
nx,ny=X.shape; co=np.stack([X/100,(360-Y)/100/se,H],-1).reshape(-1,3); i=np.arange(nx*ny).reshape(nx,ny); f=np.stack([i[:-1,:-1],i[:-1,1:],i[1:,1:],i[1:,:-1]],-1).reshape(-1,4)
me=bpy.data.meshes.new('t'); me.vertices.add(nx*ny); me.vertices.foreach_set('co',co.ravel()); me.loops.add(f.size); me.loops.foreach_set('vertex_index',f.ravel()); me.polygons.add(len(f)); me.polygons.foreach_set('loop_start',np.arange(0,f.size,4)); me.update(calc_edges=True); me.polygons.foreach_set('use_smooth',[True]*len(f))
for n,cc in(('Col',col),('Em',emit)): a=me.color_attributes.new(n,'FLOAT_COLOR','POINT'); a.data.foreach_set('color',np.concatenate([cc,np.ones(cc.shape[:2]+(1,))],-1).astype(np.float32).ravel())
mt_=bpy.data.materials.new('t'); mt_.use_nodes=True; N=mt_.node_tree.nodes; K=mt_.node_tree.links; b=[q for q in N if q.type=='BSDF_PRINCIPLED'][0]; b.inputs['Roughness'].default_value=.85; b.inputs['Specular IOR Level'].default_value=.15
va=N.new('ShaderNodeVertexColor'); va.layer_name='Col'; ve=N.new('ShaderNodeVertexColor'); ve.layer_name='Em'; ao=N.new('ShaderNodeAmbientOcclusion'); ao.inputs['Distance'].default_value=.25; ao.samples=6; mx=N.new('ShaderNodeMix'); mx.data_type='RGBA'; mx.blend_type='MULTIPLY'
si=[q for q in mx.inputs if q.enabled]; si[0].default_value=.7; K.new(va.outputs[0],si[1]); K.new(va.outputs[0],ao.inputs['Color']); mr=N.new('ShaderNodeMapRange'); K.new(ao.outputs['AO'],mr.inputs[0]); mr.inputs[1].default_value=.3; mr.inputs[2].default_value=.95; mr.inputs[3].default_value=.35; cb=N.new('ShaderNodeCombineColor'); [K.new(mr.outputs[0],cb.inputs[q]) for q in(0,1)]; cb.inputs[2].default_value=1; K.new(cb.outputs[0],si[2]); K.new([q for q in mx.outputs if q.enabled][0],b.inputs['Base Color']); K.new(ve.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=1.
me.materials.append(mt_); link(bpy.data.objects.new('t',me))
# sea: colour from the distance to the coast, painted on a flat sheet
sea=np.zeros_like(col); q=coast+(n2-.5)*.05; sea=m(C('#1f74c8')+0*col,C('#36a8e0'),st(-.62,-.2,q)); sea=m(sea,C('#7fe0ec'),st(-.22,-.03,q)); sea=m(sea,C('#f4ffff'),((q>-.045)&(q<.02)).astype(np.float32)); ring=np.exp(-((q+.17)/.012)**2)*(n1>.45); sea=m(sea,C('#c8f6fa'),ring*.6); inner=np.maximum((1-st(8,20,riv)),(1-st(26,40,pond))*w['grave']); sea=m(sea,C('#3fbcd0'),(1-st(8,20,riv))); sea=m(sea,C('#6f9a4a'),(1-st(26,44,pond))*w['grave'])
co[:,2]=0; ms=me.copy(); ms.vertices.foreach_set('co',co.ravel()); ms.color_attributes['Col'].data.foreach_set('color',np.concatenate([sea,np.ones(sea.shape[:2]+(1,))],-1).astype(np.float32).ravel()); ms.color_attributes['Em'].data.foreach_set('color',np.tile([0,0,0,1.],nx*ny).astype(np.float32)); m2=mt_.copy(); [setattr(q.inputs['Roughness'],'default_value',.25) for q in m2.node_tree.nodes if q.type=='BSDF_PRINCIPLED']; ms.materials.clear(); ms.materials.append(m2); link(bpy.data.objects.new('sea',ms))
l=bpy.data.objects['key']; l.rotation_euler=[math.radians(a) for a in(48,-34,0)]; l.data.energy=3.3; bpy.data.objects['rim'].data.energy=1.2
np.savez_compressed(OUT[:-4]+'.npz',H=H.astype(np.float16),x0=-160,y0=-190,step=2.6,ce=ce)
render(OUT)
