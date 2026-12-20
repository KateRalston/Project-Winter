extends Node3D

const Rig=preload("res://scripts/weapons/arm_rig.gd")
const Products=preload("res://scripts/world/products.gd")
const Sfx=preload("res://scripts/audio/sfx.gd")
const OPEN_HAND := [[.1,.18,.13],[.12,.22,.16],[.15,.24,.18],[.22,.28,.2],[.04,.12,.12]]
const CAP_PINCH := [[.49,.69,.32],[.68,.80,.36],[.70,.87,.40],[.81,.93,.49],[.43,.64,.49]]
const PORTION := 250
var weapon
var left
var right
var item:Dictionary={}
var bag
var prop:=Node3D.new()
var closure:=Node3D.new()
var seal:MeshInstance3D
var opening:MeshInstance3D
var audio:=AudioStreamPlayer.new()
var gulp:=AudioStreamPlayer.new()
var active:=false
var time:=0.0
var lead:=0.0
var is_can:=false
var already_open:=false
var sounded_open:=false
var sounded_sip:=false
var swallowed:=false
var recapped:=false
var cap_rel:=Basis.IDENTITY
var cap_rel_set:=false
var tip_local:=Vector3.ZERO
var grip_local:=Vector3.ZERO
var pinch_anchor:=Vector3.ZERO
var left_curl:Array=[]
var model_scale:=1.0
var isolated_meshes:Dictionary={}

func setup(gun) -> void:
	weapon=gun
	add_child(prop)
	prop.add_child(closure)
	add_child(audio)
	add_child(gulp)
	gulp.bus=&"SFX"
	audio.bus=&"SFX"
	audio.volume_db=-7.0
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
	if active or weapon.player._busy or source.get("ml",0)<=0:return false
	_build_arms()
	item=source
	bag=from
	lead=.33 if weapon.selected else .0
	time=0.0
	is_can=item.get("product_kind","")=="can"
	already_open=is_can and item.get("opened",false)
	sounded_open=false
	sounded_sip=false
	swallowed=false
	recapped=false
	cap_rel_set=false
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
	left.hide()
	right.hide()
	set_process(true)
	return true

func _mesh_into(parent:Node3D,mesh:Mesh,mat:Material,at:=Vector3.ZERO) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	node.position=at
	node.layers=2
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _split(mesh:ArrayMesh, height:float, around:Vector2, can:bool) -> Array:
	var key:=[mesh,height,around,can]
	if isolated_meshes.has(key):return isolated_meshes[key]
	var arrays:=mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var uvs:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	var body:=Products.Builder.new()
	var cap:=Products.Builder.new()
	for i in range(0,verts.size(),3):
		var split:=true
		for j in 3:
			var point:=verts[i+j]
			if can:
				split=split and point.y>=.1204 and Vector2(point.x,point.z).distance_to(around)<=.0263
			else:
				split=split and point.y>=height-.00005 and Vector2(point.x,point.z).distance_to(around)<=.036
		var builder=cap if split else body
		for j in 3:
			builder.v.append(verts[i+j]-(Vector3(around.x,height,around.y) if split else Vector3.ZERO))
			builder.n.append(normals[i+j])
			builder.uv.append(uvs[i+j])
	var result:=[body.finish(),cap.finish() if cap.v.size()>0 else null]
	isolated_meshes[key]=result
	return result

func _solid(color:Color,roughness:=.31,metal:=0.0) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=roughness
	mat.metallic=metal
	return mat

func _disk(radius:float,height:float) -> CylinderMesh:
	var mesh:=CylinderMesh.new()
	mesh.radial_segments=16
	mesh.rings=0
	mesh.height=height
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	return mesh

func _make_prop():
	for child in prop.get_children():
		if child!=closure:child.free()
	for child in closure.get_children():child.free()
	var kind:String=item.get("product_kind","jug")
	var design:int=item.get("design",0)
	var data:=Products.hero(kind,design)   # 手持精细版模型 + 高清包装
	var raw_size:Vector3=data[2]
	var mat:Material=data[1]
	var neck:float={"water":.193,"soda2l":.301,"jug":.258,"wine":.300,"can":.1205}.get(kind,.258)
	var off:=Vector2(.025,.025) if kind=="jug" else Vector2.ZERO
	var radius:float={"water":.014,"soda2l":.014,"jug":.018,"wine":.012,"can":.0255}.get(kind,.018)
	model_scale=minf(173.0,24.5/maxf(raw_size.x,.01))
	prop.scale=Vector3.ONE*model_scale
	tip_local=Vector3(off.x,neck,off.y)
	closure.position=tip_local
	closure.rotation=Vector3.ZERO
	var halves:=_split(data[0],neck,off,is_can)
	_mesh_into(prop,halves[0],mat)
	var metal:=_solid(Color("aeb5b7"),.28,.70)
	var dark:=_solid(Color("292c2c"),.72)
	if is_can:
		_mesh_into(prop,_disk(radius,.0015),metal,tip_local)
		opening=_mesh_into(prop,_disk(.009,.001),dark,tip_local+Vector3(0,.0012,-.012))
		opening.scale.z=.73
		opening.visible=already_open
		var ring:=TorusMesh.new()
		ring.inner_radius=.004
		ring.outer_radius=.0068
		ring.rings=12
		ring.ring_segments=8
		_mesh_into(closure,ring,metal,Vector3(0,.0018,.007)).scale.z=1.32
		seal=_mesh_into(prop,_disk(.0088,.0008),metal,tip_local+Vector3(0,.0013,-.012))
		seal.scale.z=.73
		seal.visible=not already_open
	else:
		var rim:=TorusMesh.new()
		rim.inner_radius=radius*.69
		rim.outer_radius=radius
		rim.rings=16
		rim.ring_segments=8
		_mesh_into(prop,rim,dark,tip_local-Vector3.UP*.0015)
		_mesh_into(prop,_disk(radius*.73,.001),dark,tip_local-Vector3.UP*.004)
		if halves[1]:_mesh_into(closure,halves[1],mat)
		else:_mesh_into(closure,_disk(radius*1.12,.018),_solid(Color("787674")),Vector3.UP*.009)
		seal=null
		opening=null
	closure.show()
	var radial:=raw_size.x*.5*model_scale
	var hold_y:=raw_size.y*.55*model_scale
	var left_palm:=Vector3(-radial-1.0,hold_y,1.7)
	var b:=_basis(Vector3(.15,.75,-.64),Vector3(1,0,.05))
	grip_local=left_palm-b*Vector3(0,4.6,1.5)
	var sdf:=func(p:Vector3)->float:
		var bound:=Vector2(Vector2(p.x,p.z).length()-radial,absf(p.y-raw_size.y*model_scale*.48)-raw_size.y*model_scale*.43)
		return bound.max(Vector2.ZERO).length()+minf(maxf(bound.x,bound.y),0.0)
	left.solve(Transform3D(b,grip_local),sdf,1.0,.065)
	left_curl=left.target.duplicate(true)
	left.target=left_curl.duplicate(true)
	left.snap_to_target()
	right.target=OPEN_HAND.duplicate(true)
	right.snap_to_target()
	pinch_anchor=(_tip(right,0,CAP_PINCH[0])+_tip(right,4,CAP_PINCH[4]))*.5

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
	var ml:=mini(PORTION,int(item.ml))
	item.ml-=ml
	item.kg=maxf(.025,item.kg-ml*.001)
	item.opened=true
	weapon.player.hydration=minf(1.0,weapon.player.hydration+float(ml)/850.0)
	if item.ml<=0:bag.remove(item)

func _play(cue:String,db:float):
	# 开盖 / 拧盖和喝水用两个播放器，喝的声音不会把还没放完的拧盖声切掉
	var player:=gulp if cue.ends_with("_drink") else audio
	player.stream=Sfx.get_stream(cue)
	player.volume_db=db
	player.play()

func _process(dt:float):
	if not Products.hero_ready(item.get("product_kind","jug"),item.get("design",0)):return
	var prev:=time-lead
	time+=dt
	var t:=time-lead
	if t<0.0:return
	if t>=(2.62 if is_can else 2.86):
		_finish()
		return
	if prev<0.0 or not prop.visible:
		prop.show()
		left.show()
		right.show()
	var lift:=smoothstep(.01,.36,t)
	var mouth:=smoothstep(.91,1.33,t)-smoothstep(1.96,2.22,t)
	var fall:=smoothstep(2.60,2.86,t) if not is_can else smoothstep(2.38,2.62,t)
	var run:float=weapon.player._bob_weight
	var phase:float=weapon.player._step_phase
	var sway:=Vector3(sin(phase*.5)*run*1.05,sin(phase)*run*.85,0.0)*(1-mouth*.78)
	var tilt:=Basis(Vector3.RIGHT,lerpf(.08,1.14,mouth))*Basis(Vector3.FORWARD,-.20+mouth*.14)
	var target:=Vector3(3,-7,-37).lerp(Vector3(3,-10,-25),mouth)
	target+=Vector3(-7,-32,4)*(1-lift)+Vector3(-9,-35,6)*fall+sway
	prop.position=target-tilt*tip_local*model_scale
	prop.basis=tilt.scaled(Vector3.ONE*model_scale)
	# 瓶盖：拧开（.52-.94）后一直捏在右手里，右手退到右下方拿着；喝完右手回到瓶口，把盖子拧回去（2.20-2.50）。
	# 罐装汽水：右手拨开拉环就放下。
	var thread:=smoothstep(.52,.94,t)
	var screw_in:=smoothstep(2.20,2.50,t) if not is_can else 0.0
	if not already_open and not sounded_open and t>=.56:
		sounded_open=true
		_play("can_open" if is_can else "bottle_open",-8.0)
	var off_neck:=0.0
	if is_can:
		var tab:=1.0 if already_open else thread
		closure.rotation.x=sin(tab*PI)*-.88
		if opening:opening.visible=tab>.56
		if seal:seal.visible=tab<=.56
	else:
		off_neck=(1.0 if already_open else thread)*(1-screw_in)
	var attached:=prop.transform*Transform3D(Basis(Vector3.UP,off_neck*4.2),tip_local+Vector3.UP*(.019*off_neck))
	var contact:=attached.origin if not is_can else prop.transform*closure.position
	var shoulder:Vector3=weapon.hands.left_shoulder+Vector3(0,-2,0)
	var left_basis:=tilt*_basis(Vector3(.15,.75,-.64),Vector3(1,0,.05))
	var hold:=prop.position+tilt*grip_local
	left.target=left_curl
	_drive_arm(left,shoulder,Transform3D(left_basis,hold),Vector3(-1,-.78,.1),dt)
	var approach:=smoothstep(.30,.55,t)
	var hold_cap:float
	var carry:=0.0
	if is_can:
		hold_cap=approach*(1-smoothstep(.88,1.14,t))
		if already_open:hold_cap=0.0
	else:
		hold_cap=approach*(1-smoothstep(2.52,2.74,t))
		carry=smoothstep(.96,1.25,t)-smoothstep(1.96,2.20,t)
	var f:=Vector3(-.62,-.09,-.78)
	var rb:=_basis(f,Vector3(.35,-1,-.15))
	rb=rb.rotated(Vector3.UP,off_neck*.57*(1-carry))
	var rest:=Vector3(16.0,-39.0,-16.0)
	var aside:=Vector3(12.0,-27.0,-31.0)+sway*.6
	var at_cap:=contact-rb*pinch_anchor
	var pos:=rest.lerp(at_cap.lerp(aside,carry),hold_cap)
	if is_can:pos+=Vector3(5,-9,8)*mouth
	var grip:=smoothstep(.44,.63,t)*(1-smoothstep(2.50,2.66,t)) if not already_open else 0.0
	if is_can:grip=smoothstep(.44,.63,t)*(1-fall) if not already_open else 0.0
	var curls:Array=[]
	for i in 5:
		curls.append([])
		for j in 3:curls[i].append(lerpf(OPEN_HAND[i][j],CAP_PINCH[i][j],grip))
	right.visible=hold_cap>.04
	right.target=curls
	_drive_arm(right,weapon.hands.right_shoulder+Vector3(1,-2,0),Transform3D(rb,pos),Vector3(1,-.8,.45),dt)
	if not is_can:
		# 盖子离开瓶口后跟着右手指尖走：记下刚离开那一刻盖子相对手的朝向
		if carry>0.0 and not cap_rel_set:
			cap_rel_set=true
			cap_rel=rb.inverse()*attached.basis
		var in_hand:=Transform3D(rb*cap_rel,pos+rb*pinch_anchor) if cap_rel_set else attached
		closure.transform=prop.transform.affine_inverse()*attached.interpolate_with(in_hand,carry)
	# 饮用声：用户自己录的（瓶装 / 罐装各一段），瓶口一碰到嘴就开始
	if not sounded_sip and t>=1.02:
		sounded_sip=true
		_play("can_drink" if is_can else "bottle_drink",-6.0)
	if not swallowed and t>=1.86:
		swallowed=true
		_consume()
	if not is_can and not recapped and t>=2.22:
		recapped=true
		_play("bottle_close",-10.0)

func _finish():
	hide()
	set_process(false)
	weapon.player.drinking=false
	active=false
	item={}
	bag=null

