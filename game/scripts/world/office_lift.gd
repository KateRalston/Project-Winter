extends Node3D
const Fonts = preload("res://scripts/world/fonts.gd")

var number:int
var stops: Array[float]=[]
var names: Array[String]=[]
var current:=0
var destination:=0
var phase:="open"
var elapsed:=0.0
var duration:=0.0
var openness:=1.0
var cab:=AnimatableBody3D.new()
var doors: Array[AnimatableBody3D]=[]
var indicator:=Label3D.new()
var panel:CanvasLayer
var player: CharacterBody3D
var mat: Callable
var hw := 1.65        # 井道外皮半宽：中间那部大电梯 1.65，旁边两部小电梯 1.35
var broken := false   # 停用：每层门都关着、没有轿厢、指示灯不亮，大堂门上贴告示
var halls: Array[Label3D] = []   # 大堂门头上方的楼层指示灯（office.gd 建好以后登记进来，跟着轿厢跳）
var ow := 0.88        # 开门半宽
var cw := 1.39        # 轿厢内壁半宽

func piece(body: PhysicsBody3D, p: Vector3, size: Vector3, key: String, solid:=true):
	var m:=MeshInstance3D.new()
	m.mesh=preload("res://scripts/world/furniture_kit.gd").bevel_mesh(size,0.012)
	m.material_override=mat.call(key)
	m.position=p
	if size.y<8.0: m.visibility_range_end=48.0   # 每层的门和门头只有在楼里才看得见，远了不画（整根井道墙中心在半空，不能加）
	body.add_child(m)
	if solid:
		var cs:=CollisionShape3D.new()
		cs.shape=BoxShape3D.new()
		cs.shape.size=size
		cs.position=p
		body.add_child(cs)

func build(materials: Callable, heights: Array[float], layouts: Array[String]):
	mat=materials
	stops=heights
	names=layouts
	ow=hw*0.5333
	cw=hw-0.26
	var jc:=(ow+hw-0.18)*0.5   # 门边那条钢板的中心
	var jw:=hw-0.18-ow
	var frame:=StaticBody3D.new()
	add_child(frame)
	var roof: float=stops.back()+3.4
	piece(frame,Vector3(0,roof/2,-1.56),Vector3(hw*2,roof,0.18),"steel_dark")
	for s in [-1,1]:
		piece(frame,Vector3(s*(hw-0.09),roof/2,0),Vector3(0.18,roof,3.1),"steel_dark")
		piece(frame,Vector3(s*jc,roof/2,1.535),Vector3(jw,roof,0.18),"steel")   # 往里收 2.5 厘米，正面落在墙面后面
	for i in stops.size():
		var y:=stops[i]
		var gap: float=(stops[i+1] if i+1<stops.size() else roof)-y-2.34
		piece(frame,Vector3(0,y+2.34+gap/2,1.535),Vector3(ow*2,gap,0.18),"steel_dark")
		for s in [-1,1]:
			var door:=AnimatableBody3D.new()
			door.position=Vector3(s*(_door_x(1.0) if i==0 and not broken else _door_x(0.0)),y+1.17,1.53)
			add_child(door)
			doors.append(door)
			piece(door,Vector3.ZERO,Vector3(ow+0.002,2.338,0.078),"steel")
			piece(door,Vector3(-s*(ow*0.5-0.022),0,0.042),Vector3(0.027,2.32,0.014),"brass",false)
		piece(frame,Vector3(jc-0.015,y+1.29,1.678),Vector3(0.26,0.49,0.07),"appliance_dark")
		piece(frame,Vector3(jc-0.015,y+1.31,1.725),Vector3(0.092,0.092,0.028),"appliance_dark" if broken else "window_warm",false)
		var label:=Label3D.new()
		label.font = Fonts.get_font("sign")
		label.text="L" if i==0 else str(i+1)   # 电梯厅墙上只写楼层号（大堂写 L），不写中文用途
		label.font_size=48
		label.pixel_size=0.0044
		label.outline_size=0
		label.position=Vector3(0,y+2.63,1.68)
		label.visibility_range_end=48.0
		frame.add_child(label)
	if broken:
		_out_of_order()
		phase="broken"
		set_physics_process(false)
		return
	cab.position.y=stops[0]
	add_child(cab)
	piece(cab,Vector3(0,-0.085,0),Vector3(cw*2+0.14,0.17,3.0),"shop_tile")
	piece(cab,Vector3(0,2.58,0),Vector3(cw*2+0.12,0.13,2.9),"trim_cream")
	piece(cab,Vector3(0,2.49,0),Vector3(cw*1.35,0.045,1.26),"window_warm",false)
	piece(cab,Vector3(0,1.27,-1.38),Vector3(cw*2+0.08,2.54,0.12),"wood_dark")
	var r0:=ow-0.015
	var r1:=cw-0.047
	for s in [-1,1]:
		piece(cab,Vector3(s*cw,1.27,0),Vector3(0.115,2.54,2.91),"steel")
		piece(cab,Vector3(s*(cw-0.13),1,0),Vector3(0.075,0.062,2.56),"brass",false)
		piece(cab,Vector3(s*(r0+r1)*0.5,1.28,1.376),Vector3(r1-r0,2.56,0.11),"steel_dark")
		piece(cab,Vector3(s*cw*0.568,1.18,-1.303),Vector3(0.035,2.32,0.032),"brass",false)
	piece(cab,Vector3(0,1.57,-1.304),Vector3(minf(1.31,cw),0.77,0.048),"appliance_dark",false)
	indicator.position=Vector3(0,1.57,-1.265)
	indicator.pixel_size=0.005 if hw>1.5 else 0.0042
	indicator.font_size=60
	indicator.font=Fonts.get_font("sign")
	indicator.outline_size=0
	indicator.modulate=Color("ffb55a")
	cab.add_child(indicator)
	var light:=OmniLight3D.new()
	light.position.y=2.21
	light.light_color=Color("ffe0ae")
	light.omni_range=3.1
	light.light_energy=1.9
	light.distance_fade_enabled=true
	light.distance_fade_begin=40.0
	light.distance_fade_length=8.0
	cab.add_child(light)
	_display()

## 门板中心离井道中线的距离：openness 0 关、1 开
func _door_x(openness: float) -> float:
	return ow*0.5+ow*1.0227*smoothstep(0,1,openness)

## 停用的电梯：大堂这层门上贴一张打字机打的告示，再拉一条黄黑警示带；楼上随机几层也贴
func _out_of_order():
	var pick:=RandomNumberGenerator.new()
	pick.seed=number*31+int(hw*100)
	for i in stops.size():
		if i!=0 and pick.randf()>0.25: continue
		var door: AnimatableBody3D=doors[2*i]
		var x:=ow*0.5-0.32
		piece(door,Vector3(x,0.32,0.042),Vector3(0.216,0.279,0.003),"of_paper",false)
		for k in 2:
			piece(door,Vector3(x+(k*2-1)*0.09,0.455,0.0445),Vector3(0.05,0.018,0.002),"trim_cream",false)
		var note:=Label3D.new()
		note.font=Fonts.get_font("mono")
		note.text="OUT OF ORDER\n\nSORRY FOR ANY\nINCONVENIENCE\n\n- MANAGEMENT"
		note.font_size=32
		note.pixel_size=0.00075
		note.outline_size=0
		note.modulate=Color("262626")
		note.position=Vector3(x,0.30,0.0445)
		note.visibility_range_end=30.0
		door.add_child(note)
		if i==0:
			for s in [-1,1]:
				piece(doors[2*i+(0 if s<0 else 1)],Vector3(0,-0.05,0.05),Vector3(ow+0.002,0.07,0.004),"stripe_yellow",false)
	indicator.text=""

func configure(actor: CharacterBody3D,gun):
	player=actor
	if broken: return
	panel=preload("res://scripts/ui/lift_picker.gd").new()
	add_child(panel)
	panel.setup(self,gun)

func level(y: float) -> int:
	return 0 if y<stops[1]-1.6 else clampi(1+roundi((y-stops[1])/3.45),1,stops.size()-1)

func inside(p: Vector3) -> bool:
	return absf(p.y-stops[current])<1.65 and absf(p.x)<cw-0.13 and p.z<1.02 and p.z> -1.31

func get_prompt() -> String:
	if not player: return ""
	if broken: return "电梯停用"
	var p:=to_local(player.global_position)
	if phase!="open": return "电梯  %02d  →  %02d"%[level(cab.position.y)+1,destination+1]
	if inside(p): return "E  选择楼层"
	return "走进轿厢按 E 选层" if level(p.y)==current else "E  呼叫电梯"

func interact(actor: CharacterBody3D):
	if phase!="open" or broken: return
	var p:=to_local(actor.global_position)
	if inside(p):
		panel.choose()
	elif p.z>=1.02 and absf(p.x)<hw+0.4:
		request(level(p.y))

func request(i: int):
	if phase!="open" or i==current or i<0 or i>=stops.size(): return
	destination=i
	phase="closing"
	elapsed=0
	duration=1.35+absf(stops[current]-stops[i])/5.4
	_display()

func _display():
	var lv:=level(cab.position.y)
	indicator.text="%02d    %s"%[lv+1,("↑" if destination>current else "↓") if destination!=current else "—"]
	for h in halls: h.text="L" if lv==0 else str(lv+1)

func _physics_process(dt: float):
	if phase=="open": return
	if phase=="travel":
		elapsed=minf(duration,elapsed+dt)
		cab.position.y=lerpf(stops[current],stops[destination],smoothstep(0,duration,elapsed))
		if elapsed>=duration:
			current=destination
			phase="opening"
		_display()
		return
	if phase=="closing" and player:
		var p:=to_local(player.global_position)
		if absf(p.x)<cw-0.13 and absf(p.z-1.53)<0.46 and absf(p.y-stops[current])<2.5:
			destination=current
			phase="opening"
			_display()
	openness=move_toward(openness,0.0 if phase=="closing" else 1.0,dt/0.72)
	for j in 2:
		doors[2*current+j].position.x=(2*j-1)*_door_x(openness)
	if openness==0 and phase=="closing": phase="travel"
	elif openness==1 and phase=="opening": phase="open"

