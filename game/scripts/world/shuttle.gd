extends Node3D
const Fonts=preload("res://scripts/world/fonts.gd")
var car:=AnimatableBody3D.new()
var doors: Array[AnimatableBody3D]=[]
var boards: Array[Label3D]=[]
var stops: Array[Label3D]=[]
const SPACING:=16.42
var fleet:Array[AnimatableBody3D]=[]
var station:=0
var phase:="open"
var t:=0.0
var gap:=1.0
var x:=33.0
var mat:Callable
var actor:CharacterBody3D
var last:=""
var last_pose:=Vector3.INF
var rolling:=AudioStreamPlayer3D.new()
var chime:=AudioStreamPlayer3D.new()

func part(body:Node3D,p:Vector3,size:Vector3,key:String,solid:=false):
	var m:=MeshInstance3D.new()
	m.mesh=preload("res://scripts/world/furniture_kit.gd").bevel_mesh(size,0.013)
	m.material_override=mat.call(key)
	m.position=p
	body.add_child(m)
	if solid:
		var cs:=CollisionShape3D.new()
		cs.shape=BoxShape3D.new()
		cs.shape.size=size
		cs.position=p
		body.add_child(cs)
	return m

func label(body,p,words,yaw:=0.0):
	var l:=Label3D.new()
	l.font=Fonts.get_font("transit")
	l.position=p
	l.rotation.y=yaw
	l.font_size=54
	l.pixel_size=0.0036
	l.text=words
	l.outline_size=0
	l.modulate=Color("ffcb77")
	body.add_child(l)
	return l

func build(street):
	mat=street._mat
	car.position=Vector3(x,8.60,-18)
	add_child(car)
	part(car,Vector3(0,-0.115,0),Vector3(15.8,0.23,2.88),"steel_dark",true)
	part(car,Vector3(0,2.59,0),Vector3(15.91,0.18,2.94),"train_steel",true)
	part(car,Vector3(0,2.751,0),Vector3(15.73,0.15,2.82),"snow")
	for s in [-1,1]:
		part(car,Vector3(7.83*s,1.25,0),Vector3(0.14,2.5,2.86),"train_steel",true)
		part(car,Vector3(7.91*s,1.59,0),Vector3(0.04,0.91,2.29),"appliance_dark")
		part(car,Vector3(7.74*s,1.94,0),Vector3(0.07,0.41,2.3),"appliance_dark")
		boards.append(label(car,Vector3(7.69*s,1.94,0),"",-s*PI/2))
		for r in [-1,1]:
			part(car,Vector3(7.925*s,0.68,0.95*r),Vector3(0.045,0.18,0.26),"window_warm")
			part(car,Vector3(5.34*s,2.47,0.58*r),Vector3(4.18,0.04,0.11),"window_warm")
			part(car,Vector3(5.63*s,-0.349,0.79*r),Vector3(2.54,0.28,0.29),"tire")
		for row in [-3.62,3.62]:
			var w:=7.08
			var cx:float=4.30*signf(row)
			part(car,Vector3(cx,0.45,s*1.38),Vector3(w,0.9,0.11),"train_steel",true)
			part(car,Vector3(cx,2.28,s*1.38),Vector3(w,0.44,0.11),"train_steel",true)
			part(car,Vector3(cx,0.72,s*1.445),Vector3(w,0.14,0.026),"stripe_blue")
			part(car,Vector3(cx,0.84,s*1.445),Vector3(w,0.045,0.024),"stripe_red")
			var n:=4
			for j in n:
				var u:float=cx+(j+0.5-n/2.0)*w/n
				part(car,Vector3(u,1.48,1.38*s),Vector3(w/n-0.1,1.16,0.036),"window_clear",true)
				for r in [-1,1]: part(car,Vector3(u+r*(w/n/2-0.025),1.48,1.38*s),Vector3(0.05,1.16,0.12),"train_steel",true)
		for j in range(-6,7):
			if abs(j)<3: continue
			part(car,Vector3(j,0.43,s*1.04),Vector3(0.95,0.13,0.52),"sign_blue",true)
			part(car,Vector3(j,0.76,s*1.26),Vector3(0.95,0.55,0.09),"sign_blue")
			part(car,Vector3(j,0.19,s*1.09),Vector3(0.18,0.36,0.28),"steel")
		for u in [-2.19,2.19]:
			part(car,Vector3(u,1.24,s*0.8),Vector3(0.043,2.48,0.043),"chrome",true)
		part(car,Vector3(0,2.23,s*0.78),Vector3(14.4,0.05,0.05),"chrome")
		var door:=AnimatableBody3D.new()
		door.position=car.position+Vector3(s*1.15,1.07,1.48)
		add_child(door)
		doors.append(door)
		part(door,Vector3.ZERO,Vector3(0.766,2.14,0.065),"train_steel",true)
		for r in [-1,1]:
			part(door,Vector3(0,0.42,0.04*r),Vector3(0.57,0.8,0.021),"appliance_dark")
			part(door,Vector3(-0.34*s,0,0.04*r),Vector3(0.06,2.11,0.018),"stripe_yellow")
		for k in [-6,-4,-2,2,4,6]:
			var strap:=Vector3(k,2.081,s*0.78)
			for end in [-1,1]:
				part(car,strap+Vector3(0.044*end,0.032,0),Vector3(0.026,0.24,0.029),"tire").rotation.z=0.26*end
			part(car,strap-Vector3.UP*0.087,Vector3(0.198,0.033,0.035),"stripe_yellow")
			part(car,Vector3(k,2.371,s*0.78),Vector3(0.066,0.259,0.066),"steel")
		for k in [-5.55,5.55]:
			part(car,Vector3(k,2.27,s*1.303),Vector3(2.52,0.36,0.039),"trim_cream")
			part(car,Vector3(k,2.27,s*1.275),Vector3(2.21,0.046,0.018),"sign_green")
			for r in [-1,1]: part(car,Vector3(k+r*0.95,2.27,s*1.255),Vector3(0.112,0.112,0.028),"sign_green")
			label(car,Vector3(k,2.365,s*1.25),"LARAMIE                  CICERO",PI if s>0 else 0.0).modulate=Color("253830")
	for u in [-5,0,5]:
		var light:=OmniLight3D.new()
		light.position=Vector3(u,2.28,0)
		light.omni_range=3.6
		light.light_energy=1.35
		car.add_child(light)
	_detail(car)
	# 同材质内饰按车厢合批，复制时共享网格，车门和碰撞保持独立。
	preload("res://scripts/world/mobile_mesh.gd").combine(car)
	for n in 6:
		var coach:=car if n==0 else car.duplicate() as AnimatableBody3D
		if n>0:
			coach.position.x=x+n*SPACING
			add_child(coach)
			for item in coach.get_children():
				if item is Label3D and item.text=="":boards.append(item)
		fleet.append(coach)
		for s in [-1,1]:
			var id=label(coach,Vector3(6.81,2.24,s*1.455),str(5322+n),0 if s>0 else PI)
			id.pixel_size=0.0027
			id.modulate=Color("202433")
		if n<5:
			part(coach,Vector3(SPACING/2,0.97,0),Vector3(0.51,2.17,1.42),"tire")
			for i in 4:part(coach,Vector3(8.04+i*0.113,1.08,0),Vector3(0.057,2.08,1.54),"steel_dark")
		if n==0 or n==5:_cab(coach,-1 if n==0 else 1)
		for side in [1,-1]:
			for j in 2:
				if n==0 and side==1:continue
				var leaf:=doors[j].duplicate() as AnimatableBody3D
				leaf.position=coach.position+Vector3((2*j-1)*(1.15 if side==1 else 0.383),1.07,1.48*side)
				add_child(leaf)
				doors.append(leaf)
		var a:=33.0+n*SPACING
		var ramp=street._box(Vector3(3.26,0.12,1.98),Vector3(a,8.18,-15.47),"concrete",true)
		ramp.rotation.x=atan2(0.72,1.84)
		street._box(Vector3(3.26,0.17,0.19),Vector3(a,8.515,-16.45),"stripe_yellow",true)
		for r in [-1,1]:
			street._box(Vector3(0.08,0.66,0.81),Vector3(a+r*1.62,8.18,-16.03),"steel_dark",true)
		_zone(coach)
	for i in 2:
		var p:=Vector3(33,10.99,-15.55) if i==0 else Vector3(303,11.44,-21.5)
		street._box(Vector3(3.84,0.48,0.12),p,"appliance_dark",false)
		for s in [-1,1]:
			street._box(Vector3(0.05,1.78,0.05),p+Vector3(s*1.48,1.12,0),"steel",false)
		stops.append(label(self,p+Vector3(0,0,0.08),""))
		var gate=preload("res://scripts/world/fare_gate.gd").new()
		gate.position=Vector3(27.68,7.88,-14.32) if i==0 else Vector3(281.34,3.54,-10.37)
		add_child(gate)
		gate.build(self,i==0)
		_concourse(street,i)
	_audio()

func _zone(coach):
	var street=get_parent()
	var zone:=Area3D.new()
	zone.set_meta("shelter",Vector3(15.53,2.45,2.64))
	zone.position.y=1.23
	zone.collision_layer=0
	zone.collision_mask=2
	var volume:=CollisionShape3D.new()
	volume.shape=BoxShape3D.new()
	volume.shape.size=Vector3(15.5,2.5,2.7)
	zone.add_child(volume)
	coach.add_child(zone)
	zone.body_entered.connect(func(b):
		if b==actor:
			street._inside_n+=1
			if street._inside_n==1: street.indoor_changed.emit(true))
	zone.body_exited.connect(func(b):
		if b==actor:
			street._inside_n=maxi(0,street._inside_n-1)
			if street._inside_n==0: street.indoor_changed.emit(false))
	
func _audio():
	var clip:=AudioStreamWAV.new()
	clip.mix_rate=22050
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	var samples:=PackedByteArray()
	samples.resize(44100)
	for j in 22050:
		var u:=j/22050.0
		var v:=fmod(u,0.5)
		samples.encode_s16(j*2,int(12000*sin(TAU*(880 if u<0.5 else 660)*v)*exp(-6*v)*minf(1,v*100)))
	clip.data=samples
	chime.stream=clip
	chime.bus="SFX"
	chime.position.y=2.1
	chime.max_distance=26
	car.add_child(chime)
	var engine:=AudioStreamWAV.new()
	engine.format=AudioStreamWAV.FORMAT_16_BITS
	engine.mix_rate=22050
	engine.loop_mode=AudioStreamWAV.LOOP_FORWARD
	engine.loop_end=22050
	var noise:=RandomNumberGenerator.new()
	noise.seed=145
	var buffer:=PackedByteArray()
	buffer.resize(44100)
	for j in 22050:
		var u:=j/22050.0
		var pulse:=exp(-29*fmod(u,0.5))+0.67*exp(-35*fmod(u+0.385,0.5))
		var sound:float=sin(TAU*u*74)*3400+sin(TAU*u*148)*1400+sin(TAU*u*412)*420
		sound+=noise.randf_range(-1,1)*(620+pulse*5200)+sin(TAU*u*132)*pulse*4800
		buffer.encode_s16(j*2,int(sound))
	engine.data=buffer
	rolling.stream=engine
	rolling.bus="SFX"
	rolling.max_distance=43
	rolling.unit_size=6
	rolling.volume_db=-42
	car.add_child(rolling)
	rolling.play()

func _physics_process(dt):
	if not actor: return
	t+=dt
	var local:=actor.global_position-car.position
	var blocked:=local.x> -1.02 and local.x<5*SPACING+1.02 and absf(wrapf(local.x,-SPACING/2,SPACING/2))<1.02 and absf(local.z-(1.45 if station==0 else -1.45))<0.51 and absf(local.y)<2.1
	match phase:
		"open":
			if t>=14 and not blocked:
				phase="closing"
				chime.play()
				t=0
		"closing":
			if blocked:
				phase="opening"
				t=0
			elif t>=1:
				gap=move_toward(gap,0,dt/1.1)
				if gap==0:
					phase="travel"
					t=0
		"travel":
			x=lerpf(33+station*270,303-station*270,smoothstep(0,28,t))
			if t>=28:
				station=1-station
				phase="opening"
				chime.play()
				t=0
		"opening":
			gap=move_toward(gap,1,dt/1.1)
			if gap==1:
				phase="open"
				t=0
	var speed:=sin(PI*minf(1.0,t/28.0)) if phase=="travel" else 0.0
	rolling.pitch_scale=0.61+speed*0.96
	rolling.volume_db=linear_to_db(0.03+0.73*speed)
	var pose:=Vector3(x,gap,station)
	if pose!=last_pose:
		last_pose=pose
		_move_cars()
	_update_signs()

func _move_cars():
	for n in fleet.size():
		var cx:=x+n*SPACING
		fleet[n].position.x=cx
		for side in 2:
			for j in 2:
				doors[n*4+side*2+j].position.x=cx+(2*j-1)*(0.383+(0.77*gap if side==station else 0.0))

func _update_signs():
	var dest:String=["CICERO","LARAMIE"][station]
	var msg:=("NEXT   " if phase=="travel" else "TO   ")+dest
	if phase=="open": msg+="   %02d"%maxi(0,ceili(14-t))
	var signature:=msg+phase+str(ceili(t))
	if last==signature: return
	last=signature
	for b in boards: b.text=msg
	for i in 2:
		stops[i].text=msg if station==i and phase!="travel" else ("ARRIVING   %02d"%ceili(28-t) if phase=="travel" and i!=station else "GREEN   /   WAIT")


func _detail(coach):
	for s in [-1,1]:
		for k in [-1,1]:
			for j in 5:
				part(coach,Vector3(k*4.3,0.162+j*0.079,s*1.451),Vector3(6.96,0.028,0.032),"chrome")
			part(coach,Vector3(k*4.3,2.492,s*1.46),Vector3(6.84,0.053,0.045),"chrome")
			part(coach,Vector3(k*2.07,2.263,s*1.452),Vector3(2.19,0.32,0.05),"appliance_dark")
			var tag=label(coach,Vector3(k*2.07,2.263,s*1.489),"GREEN LINE",0 if s>0 else PI)
			tag.pixel_size=0.0028
			tag.modulate=Color("7ffca0")
			for dx in [-0.79,0.79]:
				var axle:=Vector3(5.63*k+dx,-0.36,s*0.86)
				for radius in [0.342,0.23,0.09]:
					var wheel:=MeshInstance3D.new()
					var shape:=CylinderMesh.new()
					shape.top_radius=radius
					shape.bottom_radius=radius
					shape.height=0.14
					shape.radial_segments=24
					shape.rings=0
					wheel.mesh=shape
					wheel.rotation.x=PI/2
					wheel.position=axle+Vector3(0,0,s*(0.34-radius)*0.32)
					wheel.material_override=mat.call("steel_dark" if radius!=0.23 else "steel")
					coach.add_child(wheel)
		part(coach,Vector3(s*3.45,2.86,0),Vector3(3.13,0.28,2.16),"steel")
		for j in 13:part(coach,Vector3(s*3.45-1.28+0.21*j,3.01,0),Vector3(0.085,0.053,1.82),"steel_dark")
		part(coach,Vector3(s*2.28,-0.29,0),Vector3(2.5,0.44,1.96),"steel_dark")
func _cab(coach,s):
	var yaw:float=s*PI/2
	part(coach,Vector3(7.959*s,1.48,0),Vector3(0.09,1.4,2.74),"appliance_dark")
	for j in [-1,1]:
		part(coach,Vector3(8.016*s,1.49,j*0.89),Vector3(0.052,0.98,0.786),"glass_dark")
		part(coach,Vector3(8.058*s,1.31,j*0.9),Vector3(0.024,0.038,0.67),"steel",false).rotation.x=0.56*j
		part(coach,Vector3(8.011*s,0.654,j*1.06),Vector3(0.11,0.285,0.415),"window_warm" if s>0 else "taillight")
		part(coach,Vector3(8.013*s,2.32,j*1.14),Vector3(0.087,0.14,0.19),"taillight")
	part(coach,Vector3(8.02*s,1.207,0),Vector3(0.11,2.013,0.798),"train_steel")
	part(coach,Vector3(8.084*s,1.51,0),Vector3(0.034,0.81,0.62),"glass_dark")
	part(coach,Vector3(8.023*s,2.356,0),Vector3(0.1,0.29,1.78),"appliance_dark")
	for s2 in [-1,1]:
		for j in 5:
			part(coach,Vector3(7.967*s,0.324+j*0.055,s2*0.655),Vector3(0.047,0.026,0.346),"chrome")
		part(coach,Vector3(8.025*s,0.384,s2*1.08),Vector3(0.085,0.135,0.18),"stripe_red")
		part(coach,Vector3(8.06*s,1.282,s2*1.193),Vector3(0.048,0.51,0.044),"steel_dark").rotation.x=0.42*s2
		part(coach,Vector3(8.068*s,2.11,s2*0.9),Vector3(0.078,0.051,0.82),"steel")
		part(coach,Vector3(8.042*s,0.915,s2*0.85),Vector3(0.065,0.18,0.5),"appliance_dark")
		var number=label(coach,Vector3(8.082*s,0.915,s2*0.85),"5322" if s<0 else "5327",yaw)
		number.pixel_size=0.00255
		number.modulate=Color.WHITE
	part(coach,Vector3(8.102*s,0.7,0),Vector3(0.038,0.34,0.383),"sign_blue")
	var logo=label(coach,Vector3(8.124*s,0.695,0),"cta",yaw)
	logo.pixel_size=0.00355
	logo.modulate=Color.WHITE
	var head=label(coach,Vector3(8.082*s,2.356,0),"",yaw)
	head.pixel_size=0.00205
	head.modulate=Color("98ff8c")
	boards.append(head)
	part(coach,Vector3(8.021*s,0.142,0),Vector3(0.24,0.15,2.7),"steel_dark")
	part(coach,Vector3(8.178*s,-0.193,0),Vector3(0.57,0.255,0.48),"tire")

func _concourse(street,stop:int):
	var island:=stop==1
	var base:=Vector3(303,8.6,-21.71) if island else Vector3(33,7.88,-13.57)
	var frame:=StaticBody3D.new()
	add_child(frame)
	# 立柱背靠站牌布置照明、求助按钮和方向标；留出车门中线。
	for i in 6:
		var post:=base+Vector3(i*SPACING+3.5,0,0)
		if island:post.x=296.8+6.48*(2+i*2) if i<5 else 380
		else:post.x=38+16*i
		if island and i==5:
			part(frame,post+Vector3.UP*1.63,Vector3(0.159,3.26,0.159),"steel",true)
		var s:=1 if island else -1
		var board:=post+Vector3(0,2.08,s*0.216)
		part(frame,board,Vector3(2.94,0.39,0.089),"appliance_dark")
		var text=label(frame,board+Vector3(0,0,s*0.052),"←  Exit    /    Laramie" if island else "Cicero    /    Exit  →",0 if island else PI)
		text.modulate=Color("f4f2e5")
		text.pixel_size=0.00295
		if i%2==0:
			var at:=post+Vector3(0,1.32,s*0.194)
			part(frame,at,Vector3(0.263,0.604,0.155),"stripe_red")
			part(frame,at+Vector3(0,0.06,s*0.084),Vector3(0.211,0.381,0.034),"appliance_dark")
			for k in 5:part(frame,at+Vector3(0,0.161-0.025*k,s*0.113),Vector3(0.137,0.012,0.018),"chrome")
			part(frame,at+Vector3(0,-0.068,s*0.115),Vector3(0.092,0.082,0.022),"stripe_yellow")
			var help=label(frame,at+Vector3(0,-0.213,s*0.086),"HELP",0 if island else PI)
			help.pixel_size=0.00143
			help.modulate=Color.WHITE
		var lamp:=OmniLight3D.new()
		lamp.position=post+Vector3(0,3.26,s*0.82)
		lamp.omni_range=6.8
		lamp.light_color=Color("ffecd1")
		lamp.light_energy=1.65
		lamp.light_volumetric_fog_energy=0.15
		lamp.distance_fade_enabled=true
		lamp.distance_fade_begin=28
		lamp.distance_fade_length=8
		street.add_child(lamp)
	# 闸机上方吊装的检票指示
	var checkpoint:=Vector3(281.34,3.54,-10.37) if island else Vector3(27.68,7.88,-14.32)
	var overhead:=checkpoint+Vector3.UP*2.54
	part(frame,overhead,Vector3(0.14,0.43,2.24),"sign_green")
	for side in [-1,1]:
		var l=label(frame,overhead+Vector3(side*0.078,0,0),"↑  Green Line" if side<0 else "↑  Exit",side*PI/2)
		l.modulate=Color.WHITE
		l.pixel_size=0.00367
		var h:=0.39 if island else 1.29
		part(frame,overhead+Vector3(0,0.21+h/2,side*0.81),Vector3(0.048,h,0.048),"steel")
	preload("res://scripts/world/mobile_mesh.gd").combine(frame)
