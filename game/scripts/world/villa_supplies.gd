extends "res://scripts/world/furniture_kit.gd"
const Fonts = preload("res://scripts/world/fonts.gd")

func build(up: float, window: Array) -> void:
	# 只封下半扇，留出视线和采光。木板朝本地 +Z 的室内。
	for w in [[Vector3(0,0,17.6), PI/2, 2.2], [Vector3(3,0,20), PI,1.6],
			[Vector3(0,0,9.2), PI/2,1.4], [Vector3(7,0,20),PI,1.6],
			[Vector3(window[0],up,0),0,window[1]]]:
		begin(w[0], w[1])
		_brace(w[2], w[0].y > 0.0)
	# 玄关和客厅留下没用完的料
	for p in [Vector3(1.03,0.03,11.51), Vector3(0.59,0.03,15.88), Vector3(9.36,0.03,7.02), Vector3(14.25,0.03,19.29)]:
		begin(p,0)
		_carton(Vector3.ZERO)
		_carton(Vector3(-0.045,0.364,0.04))
		collide(Vector3(0.65,0.74,0.48),Vector3(0,0.37,0))
		for i in 3:
			var base := Vector3(0.44,0.0,-0.15+i*0.155)
			cyl(0.064,0.064,0.156,base+Vector3.UP*0.078,"books_0" if i==1 else "can_box",14)
			cyl(0.066,0.066,0.012,base+Vector3.UP*0.16,"steel",14)
	begin(Vector3(0.1,0.03,16.07),0)
	for i in 3:
		var h := 1.47+i*0.22
		part(Vector3(0.045,h,0.135),Vector3(0.12,h/2,i*0.16),"wood_plain" if i!=1 else "wood",0.005,Vector3(0,0,0.13))
	begin(Vector3(1.03,0.76,11.51),0)
	part(Vector3(0.42,0.16,0.23),Vector3(0,0.08,0),"gas_can")
	part(Vector3(0.43,0.045,0.24),Vector3(0,0.177,0),"tire")
	part(Vector3(0.17,0.04,0.035),Vector3(0,0.217,0),"steel")
	for s in [-1,1]:
		part(Vector3(0.032,0.075,0.014),Vector3(s*0.133,0.142,0.12),"chrome")
	_depot(up+0.02)


func _brace(width: float, level: bool) -> void:
	var x := width/2 + 0.23
	for s in [-1,1]:
		part(Vector3(0.105,1.54,0.18),Vector3(s*x,1.37,0.15),"wood_dark",0.008)
		for y in [0.69,2.05]:
			part(Vector3(0.155,0.108,0.026),Vector3(s*x,y,0.25),"steel",0.005)
			for side in [-1,1]:
				cyl(0.016,0.016,0.018,Vector3(s*x+side*0.045,y,0.27),"tire",6,Vector3(PI/2,0,0))
	for row in 2:
		var angle := 0.0 if level else (-0.037 if row==0 else 0.092)
		var y := 0.99+row*0.39
		part(Vector3(width+0.68,0.177,0.052),Vector3(0,y,0.265),"wood_plain" if row==0 else "wood",0.006,Vector3(0,0,angle))
		for side in [-1,1]:
			for dy in [-0.043,0.043]:
				cyl(0.014,0.014,0.014,Vector3(side*x,y+side*x*tan(angle)+dy,0.296),"tire",8,Vector3(PI/2,0,0))


func _carton(p: Vector3) -> void:
	part(Vector3(0.59,0.36,0.43),p+Vector3.UP*0.18,"cardboard",0.009)
	part(Vector3(0.067,0.364,0.436),p+Vector3.UP*0.182,"can_box",0.003)
	part(Vector3(0.143,0.082,0.006),p+Vector3(0.154,0.21,0.218),"paper",0.001)
	for i in 4:
		part(Vector3(0.006+i*0.002,0.045,0.003),p+Vector3(0.116+i*0.021,0.21,0.223),"tire",0)


func _label(title: String, p: Vector3) -> void:
	var tag := Label3D.new()
	tag.font = Fonts.get_font("sign")
	tag.text = title
	tag.position = p
	tag.font_size = 52
	tag.pixel_size = 0.00185
	tag.outline_size = 0
	tag.modulate = Color(0.94,0.85,0.62)
	tag.double_sided = false
	_root.add_child(tag)


func _depot(y: float) -> void:
	# 沿东墙分为枪架和弹药架，朝房间中心。
	begin(Vector3(14.88,y,3.12),-PI/2)
	for side in [-1,1]:
		var x: float = side*1.21
		part(Vector3(2.34,2.18,0.105),Vector3(x,1.09,0.04),"appliance_dark")
		part(Vector3(2.24,1.84,0.046),Vector3(x,1.025,0.112),"pegboard")
		part(Vector3(2.31,0.2,0.053),Vector3(x,2.06,0.12),"fabric_green")
		_label("01   /   FIREARMS" if side<0 else "02   /   AMMUNITION",Vector3(x,2.06,0.153))
		for edge in [-1,1]:
			part(Vector3(0.052,2.18,0.475),Vector3(x+edge*1.13,1.09,0.23),"steel")
		part(Vector3(2.32,0.11,0.46),Vector3(x,0.065,0.23),"appliance_dark")
		collide(Vector3(2.33,2.18,0.48),Vector3(x,1.09,0.23))
	var source:=preload("res://scripts/weapons/m14_model.gd").new()
	var rack:=source.rack_copy()
	source.free()
	for i in 6:
		var gun:Node3D=rack if i==0 else rack.duplicate(0)
		gun.position=Vector3(-2.027+i*0.33,0.856,0.265)
		gun.basis=Basis(Vector3.RIGHT,PI/2)*Basis(Vector3.BACK,PI/2)
		gun.scale=Vector3.ONE*0.01
		_root.add_child(gun)
	part(Vector3(2.24,0.065,0.32),Vector3(-1.21,0.367,0.23),"wood_dark")
	part(Vector3(2.24,0.065,0.09),Vector3(-1.21,1.18,0.166),"wood_dark")
	for i in 6:
		for side in [-1,1]:
			part(Vector3(0.021,0.045,0.136),Vector3(-2.027+i*0.33+side*0.055,1.18,0.265),"steel",0.004)
	for j in 4:
		var h := 0.17+j*0.452
		part(Vector3(2.29,0.042,0.43),Vector3(1.21,h,0.242),"steel")
		for i in 4:
			if j==3 and i==2: continue
			var p := Vector3(0.423+i*0.526,h+0.023,0.256)
			part(Vector3(0.456,0.245,0.313),p+Vector3.UP*0.124,"fabric_green" if (i+j)%3 else "can_box")
			part(Vector3(0.47,0.041,0.334),p+Vector3.UP*0.264,"appliance_dark")
			part(Vector3(0.095,0.05,0.025),p+Vector3(0,0.224,0.169),"steel")
			part(Vector3(0.17,0.054,0.008),p+Vector3(-0.067,0.108,0.16),"lamp_shade")
	begin(Vector3(7.96,y,0.62),0)
	part(Vector3(2.35,0.19,0.04),Vector3(0,2.11,0),"fabric_green")
	_label("03   /   PROVISIONS",Vector3(0,2.11,0.026))
