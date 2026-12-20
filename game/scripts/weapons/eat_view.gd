extends Node3D
## 第一人称吃东西（结构照 drink_view.gd）：收枪，左手拿着食物。
## 袋装 / 盒装（薯片、糖果、麦片）：右手捏住袋口一角撕开（撕下的封口条掉出画面；麦片盒是掀开盒盖），
##   然后右手三次伸进袋里拿一把送到嘴边，吃光后把空袋子攥扁、收走。
## 整件食物（面包、三明治、奶酪）：左手送到嘴边咬三口。每口从靠嘴那头咬掉一块（留下缺口和齿痕，切面露出里面的颜色），
##   剩下的部分大小不变，第三口把剩下的吃完。缺口用着色器按“咬痕球”丢弃像素做，不改网格。
## 整件一次吃完，从背包里拿掉。声音先不放（等用户给素材）。

const Rig=preload("res://scripts/weapons/arm_rig.gd")
const Products=preload("res://scripts/world/products.gd")
const OPEN_HAND := [[.1,.18,.13],[.12,.22,.16],[.15,.24,.18],[.22,.28,.2],[.04,.12,.12]]
const PINCH := [[.49,.69,.32],[.68,.80,.36],[.70,.87,.40],[.81,.93,.49],[.43,.64,.49]]
const MOUTH := Vector3(2.5,-9.5,-22.0)
const BITE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform bool use_tex = false;
uniform vec4 inner : source_color = vec4(0.9, 0.82, 0.62, 1.0);
uniform float rough = 0.65;
uniform vec4 bites[9];
uniform int count = 0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	for (int i = 0; i < count; i++) {
		vec3 d = lp - bites[i].xyz;
		float jag = 0.9 + 0.1 * sin(lp.x * 700.0 + lp.z * 530.0) * sin(lp.y * 610.0);
		if (length(d) < bites[i].w * jag) discard;
	}
	vec4 c = albedo;
	if (use_tex) c *= texture(tex, UV);
	if (!FRONT_FACING) { c.rgb = inner.rgb; NORMAL = -NORMAL; }
	ALBEDO = c.rgb;
	ROUGHNESS = rough;
}
"""
var weapon
var left
var right
var item:Dictionary={}
var bag
var prop:=Node3D.new()
var body:=Node3D.new()
var strip:=Node3D.new()
var piece:=MeshInstance3D.new()
var active:=false
var time:=0.0
var lead:=0.0
var pack:=false
var box:=false
var eaten:=false
var size:=Vector3.ONE*.1
var model_scale:=1.0
var grip_local:=Vector3.ZERO
var left_curl:Array=[]
var pinch_anchor:=Vector3.ZERO
var strip_drop:=Transform3D.IDENTITY
var duration:=3.0
var bite_mats:Array=[]   # [MeshInstance3D, ShaderMaterial]
var bites:Array=[]       # 咬痕球（body 空间）：Vector4(x,y,z,半径)
var food_box:=AABB()
var bites_done:=0
static var _bite_shader:Shader

func setup(gun) -> void:
	weapon=gun
	add_child(prop)
	prop.add_child(body)
	prop.add_child(strip)
	piece.layers=2
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	hide()
	set_process(false)

func _build_arms():
	if left:return
	left=Rig.new()
	right=Rig.new()
	left.build(-1.0,[Vector3(.3,.9,.15),Vector3(.15,.95,.12),Vector3(.1,.97,.08)],weapon.hands.mats)
	right.build(1.0,[Vector3(.45,.35,.82),Vector3(.15,.75,.65),Vector3(0,.92,.4)],weapon.hands.mats)
	for arm in [left,right]:
		var jacket:ShaderMaterial=weapon.hands.mats.jacket.duplicate()
		jacket.set_shader_parameter("elbow_v",arm.elbow_v)
		arm.mi.set_surface_override_material(0,jacket)
		add_child(arm)

func start(source:Dictionary, from) -> bool:
	if active or weapon.player._busy or weapon.player.drinking:return false
	_build_arms()
	item=source
	bag=from
	lead=.33 if weapon.selected else .0
	time=0.0
	eaten=false
	var kind:String=item.get("product_kind","")
	pack=kind in ["bag","candy","cereal"]
	box=kind=="cereal"
	duration=3.5 if pack else 3.0
	_make_prop()
	weapon.watch.want=false
	weapon.watch.t=0.0
	weapon.cancel()
	weapon.held=false
	weapon.tap=false
	weapon.player.drinking=true
	active=true
	show()
	prop.hide()
	piece.hide()
	left.hide()
	right.hide()
	set_process(true)
	return true

func _mesh_into(parent:Node3D,mesh:Mesh,mat:Material,xf:=Transform3D.IDENTITY) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	node.transform=xf
	node.layers=2
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## 把包装顶上那一截（y ≥ cut）单独切出来，做撕下来的封口条 / 掀开的盒盖
func _split_top(mesh:ArrayMesh, cut:float) -> Array:
	var arrays:=mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var uvs:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	var lower:=Products.Builder.new()
	var upper:=Products.Builder.new()
	for i in range(0,verts.size(),3):
		var top:=true
		for j in 3:top=top and verts[i+j].y>=cut-.0005
		var b=upper if top else lower
		for j in 3:
			b.v.append(verts[i+j])
			b.n.append(normals[i+j])
			b.uv.append(uvs[i+j])
	return [lower.finish(),upper.finish() if upper.v.size()>0 else null]

func _make_prop():
	for node in [body,strip]:
		for child in node.get_children():child.free()
	bite_mats.clear()
	bites.clear()
	bites_done=0
	body.transform=Transform3D.IDENTITY
	strip.transform=Transform3D.IDENTITY
	var parts:Array=item.get("parts",[])
	if item.has("product_kind") and parts.is_empty():
		var data:=Products.hero(item.product_kind,item.design)   # 手持精细版模型 + 高清包装
		size=data[2]
		var mat:Material=data[1]
		if pack:
			var halves:=_split_top(data[0],size.y*(.86 if not box else .97))
			_mesh_into(body,halves[0],mat)
			if halves[1]:_mesh_into(strip,halves[1],mat)
		else:
			_mesh_into(body,data[0],mat)
	else:
		var aabb:=AABB()
		var first:=true
		if not _bite_shader:
			_bite_shader=Shader.new()
			_bite_shader.code=BITE_SHADER
		for part in parts:
			var src=part[1]
			var mat:=ShaderMaterial.new()
			mat.shader=_bite_shader
			var col:=Color("c8a070")
			if src is StandardMaterial3D:
				col=src.albedo_color
				if src.albedo_texture:
					mat.set_shader_parameter("tex",src.albedo_texture)
					mat.set_shader_parameter("use_tex",true)
				mat.set_shader_parameter("rough",src.roughness)
			mat.set_shader_parameter("albedo",col)
			mat.set_shader_parameter("inner",col.lerp(Color("f0e0b8"),.55))
			var node:=_mesh_into(body,part[0],mat,part[2])
			bite_mats.append([node,mat])
			var bb:AABB=part[2]*(part[0] as Mesh).get_aabb()
			aabb=bb if first else aabb.merge(bb)
			first=false
		size=aabb.size if not first else Vector3.ONE*.1
		food_box=aabb
		body.position=-Vector3(aabb.get_center().x,aabb.position.y,aabb.get_center().z)
	# 和瓶子、手同一个比例（1 米 ≈ 173 单位），东西多大就画多大；大袋子略缩一点免得挡满屏幕
	model_scale=173.0 if not pack else 125.0
	prop.scale=Vector3.ONE*model_scale
	# 一小把吃的（薯片是薄片，糖果 / 麦片是小块）
	var chip:=CylinderMesh.new()
	chip.radial_segments=7
	chip.rings=0
	chip.height=.25
	chip.top_radius=1.25
	chip.bottom_radius=1.05
	piece.mesh=chip
	var food:=StandardMaterial3D.new()
	food.albedo_color=Color("e2b45a") if item.get("product_kind","")=="bag" else (Color("c99a52") if box else Color("5a2e16"))
	food.roughness=.55
	piece.material_override=food
	# 左手：手掌贴着食物左侧偏下，手指包过去
	var half:=size*.5*model_scale
	var left_palm:=Vector3(-half.x-.8,size.y*model_scale*.32,half.z*.4) if pack else Vector3(-half.x+1.6,size.y*model_scale*.15,half.z*.15)
	var b:=_basis(Vector3(.15,.75,-.64),Vector3(1,0,.05))
	grip_local=left_palm-b*Vector3(0,4.6,1.5)
	var hy:=size.y*model_scale
	var sdf:=func(p:Vector3)->float:
		var q:=Vector3(absf(p.x)-half.x,absf(p.y-hy*.5)-hy*.5,absf(p.z)-half.z)
		return Vector3(maxf(q.x,0),maxf(q.y,0),maxf(q.z,0)).length()+minf(maxf(q.x,maxf(q.y,q.z)),0.0)
	left.solve(Transform3D(b,grip_local),sdf,1.0,.065)
	left_curl=left.target.duplicate(true)
	left.snap_to_target()
	right.target=OPEN_HAND.duplicate(true)
	right.snap_to_target()
	pinch_anchor=(_tip(right,0,PINCH[0])+_tip(right,4,PINCH[4]))*.5

func _tip(arm,di:int,angles:Array)->Vector3:
	var digit:Dictionary=arm.digits[di]
	var bones:Array=arm._fk(Transform3D.IDENTITY,digit,angles)
	return bones[2]*Vector3(0,digit.seg[2]*.80,0)

func _basis(fingers:Vector3,palm:Vector3)->Basis:
	var y:=fingers.normalized()
	var z:=(palm-y*palm.dot(y)).normalized()
	return Basis(y.cross(z),y,z)

func _drive_arm(arm,shoulder:Vector3,pose:Transform3D,pole:Vector3,dt:float):
	var bend:float=arm.pose_arm(shoulder,pose,pole,.68)
	arm.animate(dt)
	var jacket:ShaderMaterial=arm.mi.get_surface_override_material(0)
	jacket.set_shader_parameter("compress",clampf((bend-.04)*5.0,0,1))
	jacket.set_shader_parameter("snow",weapon.snow*.65)

func _consume():
	if not bag.contains(item):return
	var nourishment:float=clampf(float(item.get("kg",.3))*.5,.10,.48)
	weapon.player.satiety=minf(1.0,weapon.player.satiety+nourishment)
	bag.remove(item)

## 第 i 口在 [0,1] 内的进度：0-.35 伸过去，.35-.7 送到嘴边，.7-1 收回
func _phase(t:float,start:float,length:float)->float:
	return clampf((t-start)/length,0.0,1.0)

func _process(dt:float):
	if item.has("product_kind") and not Products.hero_ready(item.product_kind,item.design):return
	var prev:=time-lead
	time+=dt
	var t:=time-lead
	if t<0.0:return
	if t>=duration:
		_finish()
		return
	if prev<0.0 or not prop.visible:
		prop.show()
		left.show()
	var run:float=weapon.player._bob_weight
	var phase:float=weapon.player._step_phase
	var sway:=Vector3(sin(phase*.5)*run*1.05,sin(phase)*run*.85,0.0)
	var lift:=smoothstep(.01,.36,t)
	var fall:=smoothstep(duration-.3,duration,t)
	if pack:
		_pack(t,lift,fall,sway,dt)
	else:
		_hand_food(t,lift,fall,sway,dt)
	if not eaten and t>=duration-.75:
		eaten=true
		_consume()

func _pack(t:float,lift:float,fall:float,sway:Vector3,dt:float):
	var crumple:=smoothstep(duration-.62,duration-.36,t)
	var feed:=smoothstep(1.0,1.3,t)*(1-crumple)
	# 袋子：撕的时候竖着拿在胸前，吃的时候稍往前倾、袋口朝向自己
	var tilt:=Basis(Vector3.RIGHT,lerpf(-.10,.50,feed))*Basis(Vector3.FORWARD,.16-.02*feed)
	var target:=Vector3(-7,-25,-50).lerp(Vector3(-7,-29,-50),feed)
	target+=Vector3(-7,-32,4)*(1-lift)+Vector3(-9,-35,6)*fall+sway*(1-feed*.5)
	var squash:=Vector3(1.0-.32*crumple,1.0-.42*crumple,1.0+.15*crumple)
	prop.basis=tilt.scaled(squash*model_scale)
	prop.position=target
	var top:=Vector3(0,size.y,0)
	# 撕口：右手捏住右上角往右下撕，封口条转开后丢出画面；麦片盒是盒盖往后翻开并留着
	var tear:=smoothstep(.56,.92,t)
	var toss:=smoothstep(.95,1.25,t)
	if box:
		strip.transform=Transform3D(Basis(Vector3.RIGHT,-1.9*tear),Vector3(0,size.y,-size.z*.5))*Transform3D(Basis.IDENTITY,Vector3(0,-size.y,size.z*.5))
	else:
		var hinge:=Vector3(-size.x*.5,size.y*.93,0)
		var torn:=Transform3D(Basis(Vector3.FORWARD,-.9*tear),hinge)*Transform3D(Basis.IDENTITY,-hinge)
		strip.transform=torn.translated(Vector3(size.x*.25,-.06,.03)*toss)
		strip.visible=toss<.98
	var corner_local:=Vector3(size.x*.36,size.y*.93,size.z*.3)
	var corner:Vector3=prop.transform*(strip.transform*corner_local)
	var opening:Vector3=prop.transform*(top+Vector3(0,-.01,0))
	var shoulder:Vector3=weapon.hands.left_shoulder+Vector3(0,-2,0)
	var left_basis:=tilt*_basis(Vector3(.15,.75,-.64),Vector3(1,0,.05))
	left.target=left_curl
	_drive_arm(left,shoulder,Transform3D(left_basis,prop.position+tilt*(grip_local*squash)),Vector3(-1,-.78,.1),dt)
	# 右手
	var rb:=_basis(Vector3(-.62,-.09,-.78),Vector3(.35,-1,-.15))
	var rest:=Vector3(16.0,-39.0,-16.0)
	var approach:=smoothstep(.30,.56,t)
	var pinch:=smoothstep(.44,.6,t)*(1-toss)
	var pos:=rest.lerp(corner-rb*pinch_anchor,approach)
	var bite_in:=0.0
	var piece_on:=false
	if t>=1.0:
		# 三次伸手进袋子拿吃的
		var span:=(duration-.62-1.0)/3.0
		var k:=clampi(int((t-1.0)/span),0,2)
		var b:=_phase(t,1.0+k*span,span)
		var to_bag:=smoothstep(0.0,.3,b)*(1-smoothstep(.38,.62,b))
		var to_mouth:=smoothstep(.38,.62,b)*(1-smoothstep(.8,1.0,b))
		var open_pos:=opening-rb*pinch_anchor+Vector3(0,-1.5,0)
		var mouth_pos:=MOUTH-rb*pinch_anchor
		var idle:=Vector3(11,-30,-30)
		pos=idle.lerp(open_pos,to_bag).lerp(mouth_pos,to_mouth)
		bite_in=smoothstep(.2,.34,b)*(1-smoothstep(.9,1.0,b))
		piece_on=b>.3 and b<.72
		if crumple>0.0:
			pos=idle.lerp(prop.position+tilt*Vector3(size.x*.6*model_scale,size.y*.5*model_scale,0)-rb*pinch_anchor,crumple)
			bite_in=crumple
	var grip:=maxf(pinch,bite_in)
	var curls:Array=[]
	for i in 5:
		curls.append([])
		for j in 3:curls[i].append(lerpf(OPEN_HAND[i][j],PINCH[i][j],grip))
	right.visible=approach>.04 and fall<.6
	right.target=curls
	_drive_arm(right,weapon.hands.right_shoulder+Vector3(1,-2,0),Transform3D(rb,pos+sway*.5),Vector3(1,-.8,.45),dt)
	piece.visible=piece_on
	if piece_on:
		piece.transform=Transform3D(rb*Basis(Vector3.RIGHT,1.2),pos+sway*.5+rb*pinch_anchor)

func _hand_food(t:float,lift:float,fall:float,sway:Vector3,dt:float):
	# 三口：每口把食物送到嘴边，咬下去那一下变小一截
	var span:=(duration-.75)/3.0
	var mouth:=0.0
	var bitten:=0
	for k in 3:
		var b:=_phase(t,.35+k*span,span)
		mouth=maxf(mouth,smoothstep(.15,.45,b)*(1-smoothstep(.62,.9,b)))
		if b>=.5:bitten+=1
	var tilt:=Basis(Vector3.RIGHT,lerpf(-.05,.75,mouth))*Basis(Vector3.FORWARD,.15)
	var target:=Vector3(-5,-19,-42).lerp(MOUTH+Vector3(-1,-4,-5),mouth)
	target+=Vector3(-7,-32,4)*(1-lift)+Vector3(-9,-35,6)*fall+sway*(1-mouth*.7)
	prop.basis=tilt.scaled(Vector3.ONE*model_scale)
	prop.position=target
	while bites_done<bitten:
		_bite(bites_done)
		bites_done+=1
	prop.visible=bites_done<3
	var shoulder:Vector3=weapon.hands.left_shoulder+Vector3(0,-2,0)
	var left_basis:=tilt*_basis(Vector3(.15,.75,-.64),Vector3(1,0,.05))
	left.target=left_curl
	_drive_arm(left,shoulder,Transform3D(left_basis,prop.position+tilt*grip_local),Vector3(-1,-.78,.1),dt)
	right.visible=false
	piece.visible=false

## 第 k 口：在食物朝嘴的那一头咬掉一块。主咬痕球 + 两侧两个小球做出门牙的弧形齿痕；第三口把剩下的全部吃掉
func _bite(k:int):
	var c:=food_box.get_center()
	var local_mouth:Vector3=(prop.transform*body.transform).affine_inverse()*MOUTH
	# 只取水平方向：从食物朝嘴那一侧的边上咬，不从顶面中间挖
	var dir:=local_mouth-c
	dir.y=0.0
	dir=dir.normalized() if dir.length()>.0001 else Vector3.BACK
	var h:=food_box.size*.5
	var reach:=absf(dir.x)*h.x+absf(dir.y)*h.y+absf(dir.z)*h.z
	if k>=2:
		bites.append(Vector4(c.x,c.y,c.z,food_box.size.length()))
	else:
		var r:=maxf(reach*.55,h.y*1.4)
		var at:=c+dir*(reach*(1.15-.48*k))
		var side:=dir.cross(Vector3.UP).normalized()
		bites.append(Vector4(at.x,at.y,at.z,r))
		for sgn in [-1.0,1.0]:
			var tooth:Vector3=at+side*sgn*r*.78-dir*r*.18
			bites.append(Vector4(tooth.x,tooth.y,tooth.z,r*.5))
	for pair in bite_mats:
		var node:MeshInstance3D=pair[0]
		var inv:=node.transform.affine_inverse()
		var scale_inv:=1.0/maxf(node.transform.basis.get_scale().x,.0001)
		var packed:=PackedVector4Array()
		for bt in bites:
			var p:Vector3=inv*Vector3(bt.x,bt.y,bt.z)
			packed.append(Vector4(p.x,p.y,p.z,bt.w*scale_inv))
		while packed.size()<9:packed.append(Vector4.ZERO)
		pair[1].set_shader_parameter("bites",packed)
		pair[1].set_shader_parameter("count",bites.size())

func _finish():
	hide()
	set_process(false)
	weapon.player.drinking=false
	active=false
	item={}
	bag=null
