extends StaticBody3D
var mounts:Array
var stance:Vector3
func _physics_process(_dt):
	set_physics_process(false)
	var space:=get_world_3d().direct_space_state
	var light:=lamp.global_position
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=CapsuleShape3D.new()
	q.shape.radius=0.36
	q.shape.height=1.8
	q.collision_mask=1
	var ranked:=[]
	for seat in mounts:
		var delta:Vector3=light-seat[0]
		if delta.dot(seat[1])<0:continue
		ranked.append([delta.length_squared(),seat])
	ranked.sort_custom(func(a,b):return a[0]<b[0])
	for pair in ranked:
		var seat:Array=pair[1]
		var at:Vector3=seat[0]
		var n:Vector3=seat[1]
		var high:=at+Vector3.UP*0.7
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(high,Vector3(light.x,high.y,light.z),1)):continue
		for d in [0.95,1.4,0.65,1.8]:
			var eye:Vector3=at+n*d+Vector3.UP*0.28
			q.transform.origin=eye-Vector3.UP*0.65
			if not space.intersect_shape(q,1).is_empty():continue
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,at,1)):continue
			stance=eye-Vector3.UP*1.58
			global_position=at
			rotation.y=atan2(n.x,n.z)
			mounts.erase(seat)
			mounts=[]
			return
	push_error("No switch mount for "+str(light))

var lamp:OmniLight3D
var bulbs:=[]
var rocker:MeshInstance3D
var location:String
func setup(street,source:OmniLight3D,n:int):
	lamp=source
	add_to_group("lamp_buttons")
	location=("顶灯" if source.get_parent().position.y>2.6 else ("台灯" if source.position.y<0.8 else "落地灯"))+" %02d"%(n+1)
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(0.158,0.19,0.065)
	add_child(shape)
	street._box(Vector3(0.156,0.186,0.03),Vector3.ZERO,"trim_cream",false,0,self)
	rocker=street._box(Vector3(0.078,0.114,0.031),Vector3(0,0,0.036),"steel_dark",false,0,self)
	rocker.rotation.x=-0.24
	for part in get_children():
		if part is MeshInstance3D: part.set_meta("switch_bulb",true)
	for mesh in lamp.get_parent().find_children("*","MeshInstance3D",true,false):
		var m:=mesh.material_override as StandardMaterial3D
		if m and m.emission_enabled:
			mesh.set_meta("switch_bulb",true)
			var off:=m.duplicate() as StandardMaterial3D
			off.emission_enabled=false
			off.albedo_color=Color("817b71")
			bulbs.append([mesh,m,off])
func get_prompt():
	return "E  "+("打开" if lamp.get_meta("off",false) else "关闭")+location
func interact(_player):
	var off:=not bool(lamp.get_meta("off",false))
	lamp.set_meta("off",off)
	lamp.visible=not off
	rocker.rotation.x=0.24 if off else -0.24
	for b in bulbs: b[0].material_override=b[2 if off else 1]

