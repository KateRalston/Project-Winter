extends StaticBody3D
var opening:=false
var height:=0.0
var slats:Array[MeshInstance3D]=[]
var curtain:=CollisionShape3D.new()
var safety:=PhysicsShapeQueryParameters3D.new()
func get_prompt():
	return "E  降下卷帘门" if opening else "E  升起卷帘门"
func interact(_actor):
	opening=not opening
func build(v):
	name="Shutter"
	position=Vector3(15.11,0,3.1)
	v.add_child(self)
	for i in 12:
		var slat:=v._box(Vector3(0.08,0.198,4.78),position+Vector3.UP*(0.1+i*0.2),"garage_door",false) as MeshInstance3D
		slat.reparent(self)
		slats.append(slat)
	for x in [-0.225,0.21]:
		var p:=Vector3(x,1.36,2.64)
		var pad:=v._box(Vector3(0.15,0.31,0.19),position+p,"steel",false) as MeshInstance3D
		pad.reparent(self)
		v._box(Vector3(0.18,0.112,0.112),position+p,"lamp_glow",false)
		var cs:=CollisionShape3D.new()
		cs.shape=BoxShape3D.new()
		cs.shape.size=Vector3(0.21,0.4,0.28)
		cs.position=p
		add_child(cs)
	for s in [-1,1]:
		v._box(Vector3(0.13,2.4,0.05),position+Vector3(0,1.2,s*2.39),"steel",false)
	v._box(Vector3(0.34,0.26,4.88),position+Vector3(-0.35,2.55,0),"steel",false)
	curtain.shape=BoxShape3D.new()
	curtain.shape.size=Vector3(0.08,2.4,4.78)
	curtain.position.y=1.2
	add_child(curtain)
	safety.shape=BoxShape3D.new()
	safety.shape.size=Vector3(0.58,2.22,4.55)
	safety.collision_mask=3
	safety.exclude=[get_rid()]
func _physics_process(dt):
	var goal:=2.4 if opening else 0.0
	if height==goal:return
	if not opening:
		safety.transform=Transform3D(Basis.IDENTITY,global_position+Vector3.UP*1.2)
		if not get_world_3d().direct_space_state.intersect_shape(safety,1).is_empty():
			opening=true
			return
	height=move_toward(height,goal,dt*1.1)
	curtain.disabled=height>=2.4
	curtain.shape.size.y=maxf(0.001,2.4-height)
	curtain.position.y=1.2+height*0.5
	for i in 12:
		var bottom:=height+i*0.2
		var h:=clampf(2.4-bottom,0.001,0.2)
		slats[i].visible=bottom<2.4
		slats[i].position.y=bottom+h/2
		slats[i].scale.y=h*5
