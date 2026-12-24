import json,sys; sys.path.insert(0,'.'); G=sys.argv[1]; p=G+'/assets/sprites/units/manifest.json'; m=json.load(open(p)); CELLS=json.load(open(G+'/assets/sprites/units/hq/cells.json'))
V=dict(mage=(80,1.),priest=(80,1.),warlock=(80,1.),goblin_shaman=(80,1.),goblin_axe_warrior=(104,.68),goblin_boss=(84,.8),giant_rat=(118,.45),villager=(110,.6)); 
A=lambda f,fps,loop,c: dict(frames=f,frame_size=240,fps=fps,loop=loop,cell=c)
def ent(n,S,cs,anims):
    ppu,up=V.get(n,(96,.8));
    if not all(a['cell'] in CELLS.get(n,{}) for a in anims.values()): print('skip',n); return
    m[n]=dict(anims=anims,feet_y=(160+up*ppu)*.75,center_x=120,rel=S/(ppu*.75*cs),sheet=n)
C=lambda att,fps=20,run=17: {'idle':A(12,12,True,'idle'),'run':A(12,run,True,'run'),att:A(14,fps,False,'attack')}
for n,S,att,fps in(('paladin',36,'attack1',20),('rogue',37,'attack1',20),('archer',37,'shoot',18),('mage',37,'heal',17),('priest',37,'heal',17),('warlock',37,'heal',17),('treant',42,'attack',18)): ent(n,S,.55,C(att,fps))
for n,S,cs,att in(('goblin_axe_warrior',40,.5,'attack1'),('goblin_shaman',37,.5,'attack1'),('goblin_boss',60,.58,'attack1')): ent(n,S,cs,C(att,20,19))
ent('giant_rat',34,.5,{**C('attack1',20,20),'death':A(10,14,False,'death')})
v={'idle':A(12,12,True,'idle'),'run':A(12,17,True,'run')}
for t in('axe','hammer','knife','pickaxe'): v['idle_'+t]=v['idle']; v['run_'+t]=v['run']; v['interact_'+t]=A(14,15,True,{'axe':'attack','pickaxe':'hitpick'}.get(t,'hit'+t))
for l in('wood','gold','stone','meat'): v['idle_'+l]=A(12,12,True,'idle'+l); v['run_'+l]=A(12,17,True,'run'+l)
ent('villager',36,.5,v)
import cast, horde; V.update(horde.VIEW)
S=dict(zombie=38,zombie_ghoul=37,zombie_spitter=38,zombie_brute=45,zombie_lord=57,minotaur_warrior=41,minotaur_charger=44,minotaur_hurler=39,minotaur_shaman=39,minotaur_king=58,lizard_guard=39,lizard_dart=37,lizard_seer=38,croc_brute=44,croc_king=58,kobold=36,wyrmling=41,flamecaller=37,fire_drake=47,elder_dragon=62,
 frost_raider=40,frost_hunter=38,frost_witch=39,frost_yeti=46,frost_titan=60,shade=39,shade_stalker=39,void_caller=40,dread_knight=45,shadow_king=62)
BOSS=('zombie_lord','minotaur_king','croc_king','elder_dragon','frost_titan','shadow_king'); SLOW=('zombie','zombie_spitter','zombie_brute')
for n,z in S.items(): ent(n,z,.58 if n in BOSS else .5,C('attack1',20,13 if n in SLOW else 19))
json.dump(m,open(p,'w'),indent=1)
