extends "res://scripts/world/furniture_kit.gd"
## 2004 F-150 SuperCab 4x4，局部 -X 为车头，+Z 为驾驶员侧。
const SIDE := Vector3(PI/2,0,0)
const FACE := Vector3(0,0,PI/2)

class Tailgate extends AnimatableBody3D:
	var opened := false
	var moving := false
	var blocked := false
	func get_prompt() -> String:
		if blocked:
			return "后退一步再放下尾门"
		return "E  收起尾门" if opened else "E  放下尾门"
	func interact(player: Node3D) -> void:
		if moving:
			return
		var p := get_parent_node_3d().to_local(player.global_position)
		if not opened and p.x < 3.76 and absf(p.z) < 1.16 and p.y < 1.4:
			blocked = true
			await get_tree().create_timer(0.8).timeout
			blocked = false
			return
		moving = true
		opened = not opened
		var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.tween_property(self, "rotation:z", -PI/2 if opened else 0.0, 0.52).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tween.finished
		moving = false

func collide(size: Vector3, center: Vector3, rot := Vector3.ZERO) -> void:
	var cs:=CollisionShape3D.new()
	cs.shape=BoxShape3D.new()
	cs.shape.size=size
	cs.position=center
	cs.rotation=rot
	_root.add_child(cs)

func build(pos: Vector3) -> void:
	var car:=preload("res://scripts/world/pickup.gd").new()
	_root=car
	car.position=pos
	car.rotation.y=PI
	host.add_child(car)
	car.name = "F150"
	part(Vector3(5.5,0.23,1.48),Vector3(0,0.47,0),"tire")
	part(Vector3(5.48,0.1,1.91),Vector3(0,0.782,0),"truck")
	collide(Vector3(5.65,0.64,1.98),Vector3(0,0.5,0))
	collide(Vector3(1.47,0.45,1.94),Vector3(-2.03,1.02,0))
	collide(Vector3(2.07,1.08,1.88),Vector3(-0.34,1.36,0))
	part(Vector3(1.58,0.44,1.97),Vector3(-2.025,1.0,0),"truck",0.078)
	part(Vector3(1.56,0.105,1.89),Vector3(-2.03,1.23,0),"truck",0.045)
	part(Vector3(1.69,0.113,1.84),Vector3(-0.085,1.848,0),"truck",0.05)
	part(Vector3(0.035,0.8,1.78),Vector3(-1.125,1.525,0),"glass",0.01,Vector3(0,0,-0.63))
	part(Vector3(0.05,0.58,1.76),Vector3(0.69,1.53,0),"glass")
	part(Vector3(0.09,0.45,1.93),Vector3(0.69,1.03,0),"truck")
	for sign_side in [-1,1]:
		var s := float(sign_side)
		# 风挡胶条、雨刷和反光镜下的转向灯。
		part(Vector3(0.056,0.034,0.69),Vector3(-1.387,1.248,0.42*s),"tire",0.009,Vector3(0.08,0,-0.63))
		part(Vector3(0.138,0.028,0.23),Vector3(-1.174,1.326,1.12*s),"cork",0.009)
		part(Vector3(0.31,0.085,0.022),Vector3(-1.61,1.032,0.99*s),"chrome",0.009)
		for j in 4:
			part(Vector3(0.047,0.041,0.014),Vector3(-1.71+0.064*j,1.032,1.005*s),"tire",0.004)
		for x in [-1.946,1.729]:
			var hub:=Node3D.new()
			hub.position=Vector3(x,0.392,0.867*s)
			car.add_child(hub)
			car.wheels.append(hub)
			var start:=car.get_child_count()
			_wheel(x,s)
			for j in range(car.get_child_count()-1,start-1,-1):
				car.get_child(j).position-=hub.position
				car.get_child(j).reparent(hub,false)
		for section in [[-2.62,0.39],[-0.11,2.74],[2.48,0.54]]:
			part(Vector3(section[1],0.38,0.23),Vector3(section[0],0.605,s*0.855),"truck",0.035)
		var hinge:=Node3D.new()
		car.add_child(hinge)
		car.doors.append(hinge)
		hinge.position=Vector3(-1.365,0,0.918*s)
		part(Vector3(0.603,0.47,0.115),Vector3(0.402,1.035,s*0.923),"truck",0.021)
		part(Vector3(0.503,0.54,0.021),Vector3(0.365,1.534,s*0.902),"glass")
		var panel_start:=car.get_child_count()
		part(Vector3(1.459,0.47,0.115),Vector3(-0.644,1.035,s*0.923),"truck",0.021)
		part(Vector3(1.025,0.54,0.021),Vector3(-0.376,1.534,s*0.902),"glass")
		part(Vector3(0.959,0.028,0.072),Vector3(-0.429,1.282,s*0.931),"tire")
		part(Vector3(0.429,0.062,0.062),Vector3(-0.361,1.129,s*0.847),"leather",0.017)
		for j in range(car.get_child_count()-1,panel_start-1,-1):
			car.get_child(j).position-=hinge.position
			car.get_child(j).reparent(hinge,false)
		part(Vector3(2.15,0.08,0.18),Vector3(-0.31,0.364,s*0.984),"tire")
		part(Vector3(2.1,0.035,0.04),Vector3(-0.31,0.335,s*1.06),"chrome")
		part(Vector3(0.095,0.81,0.105),Vector3(-1.125,1.525,s*0.895),"truck",0.019,Vector3(0,0,-0.63))

		for x in [0.07,0.64]:
			part(Vector3(0.108,0.6,0.106),Vector3(x,1.53,s*0.9),"truck")
		part(Vector3(0.015,0.8,0.018),Vector3(0.07,0.866,s*0.981),"tire")
		panel_start=car.get_child_count()
		part(Vector3(0.2,0.045,0.043),Vector3(-0.1,1.159,s*0.989),"chrome")
		part(Vector3(0.13,0.061,0.27),Vector3(-1.174,1.26,s*1.029),"tire")
		part(Vector3(0.125,0.18,0.235),Vector3(-1.17,1.368,s*1.121),"tire",0.035)
		part(Vector3(0.01,0.14,0.206),Vector3(-1.104,1.37,s*1.12),"chrome")
		for j in range(car.get_child_count()-1,panel_start-1,-1):
			car.get_child(j).position-=hinge.position
			car.get_child(j).reparent(hinge,false)
		part(Vector3(0.12,0.275,0.349),Vector3(-2.798,1.02,s*0.771),"porcelain",0.035)
		part(Vector3(0.126,0.064,0.328),Vector3(-2.807,0.926,s*0.772),"cork")
		part(Vector3(2.04,0.49,0.169),Vector3(1.765,1.038,s*0.907),"truck",0.025)
		collide(Vector3(2.04,0.49,0.169),Vector3(1.765,1.038,s*0.907))
		part(Vector3(2.08,0.045,0.18),Vector3(1.765,1.294,s*0.91),"tire")
		part(Vector3(0.154,0.39,0.18),Vector3(2.761,1.042,s*0.907),"rug_red")
		part(Vector3(0.16,0.07,0.181),Vector3(2.765,1.02,s*0.907),"porcelain")
		part(Vector3(0.88,0.22,0.24),Vector3(1.73,0.905,s*0.717),"tire",0.075)
	for x in [-2.8,2.8]:
		part(Vector3(0.24,0.208,1.998),Vector3(x,0.632,0),"chrome",0.054)
		part(Vector3(0.24,0.063,1.94),Vector3(x,0.75,0),"tire")
	part(Vector3(0.08,0.443,1.25),Vector3(-2.82,1.008,0),"chrome",0.034)
	part(Vector3(0.032,0.354,1.151),Vector3(-2.862,1.008,0),"tire")
	for j in 5:
		part(Vector3(0.035,0.019,1.155),Vector3(-2.882,0.877+j*0.064,0),"steel")
	part(Vector3(0.03,0.101,0.23),Vector3(-2.902,1.009,0),"books_1",0.014)
	for j in range(-7,8):
		part(Vector3(1.96,0.036,0.048),Vector3(1.768,0.838,j*0.107),"tire")
	part(Vector3(2,0.024,1.68),Vector3(1.765,0.827,0),"tire")
	# 拖车方口、后保险杠防滑踏面、轮毂螺母和上车扶手。
	part(Vector3(0.34,0.105,0.122),Vector3(2.795,0.448,0),"tire",0.013)
	part(Vector3(0.033,0.158,0.174),Vector3(2.954,0.448,0),"steel",0.012)
	part(Vector3(0.022,0.091,0.098),Vector3(2.98,0.448,0),"tire",0.003)
	for s in [-1,1]:
		for j in 9: part(Vector3(0.109,0.013,0.021),Vector3(2.857,0.787,s*(0.36+j*0.06)),"steel",0.003)
		part(Vector3(0.23,0.03,0.025),Vector3(-0.37,1.772,s*0.782),"leather")
		for x in [-0.47,-0.27]: part(Vector3(0.031,0.07,0.025),Vector3(x,1.804,s*0.782),"leather")
		part(Vector3(0.06,0.49,0.034),Vector3(-0.046,1.266,s*0.722),"tire",0.008,Vector3(0,0,0.18))
	for s in [-1,1]:
		for y in [0.919,1.15]:
			part(Vector3(0.023,0.119,0.163),Vector3(2.841,y,0.907*s),"rug_red",0.011).material_override=car.brake
			for i in 3:
				part(Vector3(0.009,0.006,0.153),Vector3(2.854,y-0.03+0.03*i,0.907*s),"chrome")
		part(Vector3(0.019,0.066,0.161),Vector3(2.849,1.02,0.907*s),"porcelain",0.007).material_override=car.reverse
		var beam:=SpotLight3D.new()
		car.add_child(beam)
		beam.position=Vector3(-2.9,1.04,s*0.76)
		beam.rotation=Vector3(-0.157,PI/2,0)
		beam.spot_angle=25
		beam.spot_range=23
		beam.light_color=Color("ffe3bc")
		beam.light_energy=3.7
		beam.visible=false
		car.lights.append(beam)
	part(Vector3(0.036,0.052,0.39),Vector3(0.735,1.8,0),"rug_red",0.011).material_override=car.brake
	part(Vector3(0.05,0.181,0.37),Vector3(2.927,0.633,0),"tire",0.014)
	part(Vector3(0.008,0.153,0.335),Vector3(2.955,0.633,0),"porcelain")
	_inscription("IL   842  76",Vector3(2.961,0.624,0),0.00086,Color("203148"))
	_cabin()
	var gate := Tailgate.new()
	gate.name = "Tailgate"
	gate.position = Vector3(2.795,0.847,0)
	car.add_child(gate)
	car.add_collision_exception_with(gate)
	gate.sync_to_physics=false
	_root = gate
	_inscription("F-150",Vector3(0.051,0.174,0.562),0.0012,Color.SILVER)
	_inscription("4×4",Vector3(0.051,0.174,-0.62),0.001,Color.SILVER)
	part(Vector3(0.088,0.455,1.62),Vector3(0,0.227,0),"truck")
	part(Vector3(0.03,0.073,0.235),Vector3(0.052,0.371,0),"tire")
	part(Vector3(0.018,0.043,1.57),Vector3(0.05,0.081,0),"chrome")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.1,0.46,1.62)
	cs.shape = box
	cs.position.y = 0.23
	gate.add_child(cs)
	_root = car

func _inscription(words:String,pos:Vector3,unit:float,ink:Color):
	var tag:=Label3D.new()
	tag.position=pos
	tag.font=preload("res://scripts/world/fonts.gd").get_font("road")
	tag.text=words
	tag.rotation.y=PI/2
	tag.pixel_size=unit
	tag.font_size=52
	tag.outline_size=0
	tag.modulate=ink
	tag.shaded=true
	tag.visibility_range_end=25
	_root.add_child(tag)

func _wheel(x: float,s: float) -> void:
	var p := Vector3(x,0.392,0.867*s)
	cyl(0.385,0.385,0.254,p,"tire",32,SIDE)
	cyl(0.247,0.247,0.264,p,"steel",28,SIDE)
	cyl(0.201,0.201,0.269,p,"glass_dark",24,SIDE)
	cyl(0.085,0.085,0.29,p,"chrome",16,SIDE)
	for i in 28:
		var a := TAU*i/28
		part(Vector3(0.061,0.021,0.247),p+Vector3(-sin(a),cos(a),0)*0.384,"tire",0.005,Vector3(0,0,a))
	for i in 6:
		var a := TAU*i/6
		cyl(0.014,0.014,0.027,p+Vector3(-sin(a)*0.057,cos(a)*0.057,s*0.151),"steel",6,SIDE)
		part(Vector3(0.068,0.178,0.024),p+Vector3(-sin(a)*0.14,cos(a)*0.14,s*0.14),"chrome",0.009,Vector3(0,0,a))

func _cabin() -> void:
	for z in [-0.47,0.47]:
		part(Vector3(0.5,0.15,0.53),Vector3(-0.33,0.963,z),"leather",0.065)
		part(Vector3(0.152,0.55,0.543),Vector3(-0.083,1.224,z),"leather",0.063,Vector3(0,0,-0.15))
		part(Vector3(0.131,0.183,0.31),Vector3(-0.03,1.57,z),"leather",0.044)
		part(Vector3(0.37,0.27,0.38),Vector3(-1.11,1.15,z),"appliance_dark")
	part(Vector3(0.49,0.29,1.79),Vector3(-1.133,1.158,0),"tire",0.055)
	part(Vector3(0.53,0.31,0.32),Vector3(-0.33,0.989,0),"appliance_dark")
	part(Vector3(0.036,0.18,0.28),Vector3(-0.87,1.18,0),"steel")
	part(Vector3(0.04,0.07,0.226),Vector3(-0.86,1.207,0),"glass_dark")
	for z in [-0.1,0.0,0.1]:
		cyl(0.026,0.026,0.047,Vector3(-0.839,1.131,z),"tire",12,FACE)
	for z in [0.39,0.55]:
		cyl(0.077,0.077,0.047,Vector3(-0.912,1.292,z),"steel",20,FACE)
		cyl(0.066,0.066,0.053,Vector3(-0.907,1.292,z),"tire",20,FACE)
		part(Vector3(0.009,0.053,0.006),Vector3(-0.878,1.29,z),"rug_red",0.001,Vector3(0.6,0,0))
	cyl(0.046,0.046,0.22,Vector3(-0.788,1.243,0.47),"tire",12,FACE)
	var wheel := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.158
	ring.outer_radius = 0.191
	wheel.mesh = ring
	wheel.material_override = mat.call("tire")
	wheel.rotation = FACE
	wheel.position = Vector3(-0.677,1.243,0.47)
	_root.add_child(wheel)
	part(Vector3(0.045,0.054,0.345),wheel.position,"tire")
	part(Vector3(0.074,0.123,0.171),wheel.position,"appliance_dark")
	part(Vector3(0.036,0.065,0.235),Vector3(-0.837,1.69,0),"tire")
