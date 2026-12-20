extends Node3D
var wings:Array[AnimatableBody3D]=[]
var readers:Array[Label3D]=[]
var hold:=0.0
var gap:=0.0
var actor:CharacterBody3D
var entry_side:=0.0
var light:=StandardMaterial3D.new()
var beep:=AudioStreamPlayer3D.new()
func build(train,platform:=true):
	add_to_group("fare_controls")
	light.emission_enabled=true
	light.emission_energy_multiplier=1.5
	var clip:=AudioStreamWAV.new()
	clip.mix_rate=22050
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	var data:=PackedByteArray()
	data.resize(7000)
	for i in 3500:
		var t:=i/22050.0
		data.encode_s16(i*2,int(7500*sin(TAU*1175*t)*sin(PI*i/3500.0)))
	clip.data=data
	beep.stream=clip
	beep.bus="SFX"
	add_child(beep)
	var fixed:=StaticBody3D.new()
	add_child(fixed)
	for s in [-1,1]:
		var z:float=s*0.847
		train.part(fixed,Vector3(0,0.092,z),Vector3(1.03,0.18,0.46),"steel_dark",true)
		train.part(fixed,Vector3(0,0.666,z),Vector3(0.98,1.07,0.436),"train_steel",true)
		train.part(fixed,Vector3(0,1.224,z),Vector3(1.04,0.084,0.46),"appliance_dark",true)
		train.part(fixed,Vector3(0,0.99,z+s*0.31),Vector3(0.095,1.98,0.26),"chainlink",true)
		train.part(fixed,Vector3(0,1,z+s*0.43),Vector3(0.086,2,0.079),"steel",true)
		for end in [-1,1]:
			var p:=Vector3(end*0.5,0,z)
			train.part(fixed,p+Vector3(0,0.76,0),Vector3(0.045,0.78,0.37),"steel_dark")
			for j in 6:train.part(fixed,p+Vector3(end*0.03,0.48+j*0.04,0),Vector3(0.015,0.015,0.254),"steel")
			train.part(fixed,p+Vector3(end*0.032,0.93,0),Vector3(0.029,0.105,0.29),"sign_green").material_override=light
			train.part(fixed,p+Vector3(-end*0.156,1.303,0),Vector3(0.297,0.092,0.34),"steel_dark").rotation.z=-end*0.24
			var text=train.label(fixed,p+Vector3(end*0.043,1.103,0),"TAP",end*PI/2)
			text.pixel_size=0.00135
			readers.append(text)
			var tag=train.label(fixed,p+Vector3(-end*0.15,1.363,0)," ))) ",end*PI/2)
			tag.rotation.x=-1.32
			tag.pixel_size=0.00184
		var wing:=AnimatableBody3D.new()
		add_child(wing)
		wing.position.z=s*0.323
		wings.append(wing)
		train.part(wing,Vector3(0,0.781,0),Vector3(0.066,1.42,0.63),"sign_green",true)
		train.part(wing,Vector3(0,1.52,0),Vector3(0.082,0.065,0.635),"stripe_yellow",true)
		train.part(wing,Vector3(0,0.78,-s*0.305),Vector3(0.082,1.46,0.03),"steel_dark")
		for end in [-1,1]:
			var logo=train.label(wing,Vector3(end*0.037,1.08,0),"CTA",end*PI/2)
			logo.pixel_size=0.0025
			logo.modulate=Color.WHITE
	if platform:
		train.part(fixed,Vector3(-1.92,1,-1.247),Vector3(3.86,2,0.053),"chainlink",true)
		for y in [0.14,1.96]:train.part(fixed,Vector3(-1.92,y,-1.247),Vector3(3.86,0.08,0.088),"steel")
		for x in [-3.8,-2.0]:train.part(fixed,Vector3(x,1,-1.247),Vector3(0.075,2,0.08),"steel")
	status(false)
	set_physics_process(false)
func status(open:bool):
	light.emission=Color("42ff92") if open else Color("fc422c")
	for l in readers:l.text="GO" if open else "TAP"
func get_prompt():
	return "请通行" if hold>0 else "E  刷卡过闸"
func interact(player):
	if hold>0:return
	actor=player
	entry_side=signf(to_local(player.global_position).x)
	hold=3.2
	status(true)
	beep.play()
	set_physics_process(true)
func _physics_process(dt):
	var p:=to_local(actor.global_position)
	hold=maxf(0,hold-dt)
	if p.x*entry_side< -0.66:hold=0
	if absf(p.x)<0.61 and absf(p.z)<1.05 and absf(p.y)<2:hold=maxf(hold,0.23)
	gap=move_toward(gap,1.0 if hold>0 else 0.0,dt*3.2)
	for i in 2:
		wings[i].position.z=(2*i-1)*(0.323+0.636*smoothstep(0,1,gap))
	if gap==0:
		status(false)
		actor=null
		set_physics_process(false)
