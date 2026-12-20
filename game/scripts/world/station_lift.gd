extends Node3D
const Fonts = preload("res://scripts/world/fonts.gd")

# 西门接街面，东门接站台。门扇和轿厢都由物理步驱动。
var cab := AnimatableBody3D.new()
var leaves := []
var stops := [0.06,0.0]
var floor_index := 0
var target := 0
var phase := "open"
var progress := 0.0
var actor: CharacterBody3D
var material: Callable
var indicators := []

func block(parent: PhysicsBody3D, size: Vector3, p: Vector3, key: String, margin_z := 0.0):
	var mesh := MeshInstance3D.new()
	mesh.mesh=preload("res://scripts/world/furniture_kit.gd").bevel_mesh(size,0.012)
	mesh.material_override=material.call(key)
	mesh.position=p
	parent.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size+Vector3(0,0,margin_z)
	shape.position=p
	parent.add_child(shape)
	return mesh

func build(top: float, mat: Callable):
	material=mat
	stops[1]=top
	var shaft := StaticBody3D.new()
	add_child(shaft)
	var h := top+3.1
	for s in [-1,1]:
		var pane=block(shaft,Vector3(2.55,h,0.11),Vector3(0,h/2,s*1.19),"steel")
		var glass := StandardMaterial3D.new()
		glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color=Color(0.26,0.36,0.34,0.53)
		pane.material_override=glass
		for x in [-1.23,0.0,1.23]:
			block(shaft,Vector3(0.14,h,0.15),Vector3(x,h/2,s*1.19),"trim_white")
		for y in [1.05,2.65,5.1,top,top+1.05,top+2.65]:
			block(shaft,Vector3(2.6,0.13,0.17),Vector3(0,y,s*1.19),"sign_green")
	block(shaft,Vector3(2.72,0.17,2.6),Vector3(0,h,0),"snow")
	for s in [-1,1]:
		# 白色面砖和绿色横带分段包覆井道外壁，避开两层门洞。
		var bottom := 2.75 if s<0 else 0.09
		var end := h-0.04 if s<0 else top-0.12
		var rows := ceili((end-bottom)/0.46)
		var step := (end-bottom)/rows
		for row in rows:
			for j in 5:
				var tile := MeshInstance3D.new()
				tile.mesh=preload("res://scripts/world/furniture_kit.gd").bevel_mesh(Vector3(0.059,step-0.008,0.405),0.005)
				tile.material_override=mat.call("sign_green" if row%8==3 or row%8==4 else "trim_white")
				tile.position=Vector3(s*1.323,bottom+(row+0.5)*step,(j-2)*0.412)
				add_child(tile)
		for y in [3.15,5.42,7.69]:
			if y>h or (s>0 and y>top-0.2):continue
			block(shaft,Vector3(0.065,0.11,2.38),Vector3(s*1.326,y,0),"trim_white")
		for z in [-1.09,1.09]:
			block(shaft,Vector3(0.09,h,0.105),Vector3(s*1.331,h/2,z),"steel")
	for i in 2:
		var side := float(2*i-1)
		var x := side*1.23
		var y: float=stops[i]
		var span := h-y-2.27
		block(shaft,Vector3(0.13,span,2.28),Vector3(x,h-span/2,0),"steel_dark")
		if i==1: block(shaft,Vector3(0.13,y,2.28),Vector3(x,y/2,0),"steel_dark")
		block(shaft,Vector3(0.17,0.36,2.33),Vector3(x,y+2.46,0),"sign_green")
		for s in [-1,1]:
			block(shaft,Vector3(0.15,2.27,0.47),Vector3(x,y+1.135,s*0.91),"trim_white")
			var door := AnimatableBody3D.new()
			door.position=Vector3(x,y+1.135,s*(1.02 if i==0 else 0.34))
			add_child(door)
			# 门缝两侧碰撞略交叠，准星正对中央也可呼梯。
			block(door,Vector3(0.065,2.26,0.679),Vector3.ZERO,"steel",0.003)
			block(door,Vector3(0.075,0.1,0.64),Vector3(0,0.1,0),"stripe_yellow")
			leaves.append(door)
		for face in [-1,1]:
			var label := Label3D.new()
			label.font = Fonts.get_font("transit")
			label.font_size=54
			label.pixel_size=0.0032
			label.position=Vector3(x+face*0.1,y+2.46,0)
			label.rotation.y=face*PI/2
			label.outline_size=0
			add_child(label)
			indicators.append(label)
		block(shaft,Vector3(0.22,0.35,0.18),Vector3(x,y+1.26,0.89),"steel_dark")
		block(shaft,Vector3(0.24,0.09,0.09),Vector3(x,y+1.26,0.89),"stripe_yellow")
	cab.position.y=stops[0]
	add_child(cab)
	block(cab,Vector3(2.35,0.16,2.24),Vector3(0,-0.08,0),"steel_dark")
	block(cab,Vector3(2.28,0.12,2.21),Vector3(0,2.56,0),"trim_white")
	for s in [-1,1]:
		block(cab,Vector3(2.22,0.07,0.08),Vector3(0,1.06,s*1.04),"chrome")
		block(cab,Vector3(0.09,0.01,2.18),Vector3(s*1.08,0,0),"stripe_yellow")
	block(cab,Vector3(1.58,0.029,0.28),Vector3(0,2.488,0),"window_warm")
	var light := OmniLight3D.new()
	light.position.y=2.28
	light.light_color=Color("ffdfa1")
	light.light_energy=1.3
	light.omni_range=3.2
	cab.add_child(light)
	_display()

func _display():
	for label in indicators:
		var stops_text:=["STREET   G","PLATFORM   2"]
		if name=="CiceroLift":stops_text[1]="TICKETS   M"
		if name=="IslandLift":stops_text[0]="TICKETS   M"
		label.text=("LARAMIE" if name=="StationLift" else "CICERO")+"    /    "+("IN TRANSIT" if phase=="travel" else stops_text[floor_index])

func inside(p: Vector3) -> bool:
	return absf(p.x)<0.86 and absf(p.z)<1.1 and absf(p.y-cab.position.y)<1.9

func get_prompt() -> String:
	if phase!="open": return "电梯运行中" if phase=="travel" else "电梯门开合中"
	var p := to_local(get_viewport().get_camera_3d().global_position)
	if inside(p):
		if (name=="CiceroLift" and floor_index==0) or (name=="IslandLift" and floor_index==1):return "E  前往检票夹层"
		return "E  前往站台" if floor_index==0 else "E  返回街面"
	if absf(p.y-cab.position.y)>3: return "E  呼叫电梯"
	return "走进轿厢后按 E"

func interact(player: CharacterBody3D):
	if phase!="open": return
	var p := to_local(player.global_position)
	if not inside(p) and absf(p.y-cab.position.y)<3: return
	actor=player
	target=1-floor_index
	phase="closing"
	progress=0

func _physics_process(dt: float):
	if phase=="open": return
	if phase=="travel":
		progress=minf(1,progress+dt/4.1)
		cab.position.y=lerpf(stops[floor_index],stops[target],smoothstep(0,1,progress))
		if progress>=1:
			floor_index=target
			progress=0
			phase="opening"
			_display()
		return
	var closing := phase=="closing"
	if closing:
		var p := to_local(actor.global_position)
		if absf(p.x-(2*floor_index-1)*1.23)<0.41 and absf(p.z)<1.1 and absf(p.y-cab.position.y)<2.2:
			phase="opening"
			progress=1-progress
			return
	progress=minf(1,progress+dt/0.64)
	var gap := smoothstep(0,1,1-progress if closing else progress)
	for i in 2:
		leaves[floor_index*2+i].position.z=(2*i-1)*(0.34+gap*0.68)
	if progress>=1:
		phase="travel" if closing else "open"
		progress=0
		_display()
