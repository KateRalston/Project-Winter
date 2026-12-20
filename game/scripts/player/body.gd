extends Node3D
## 主角身体（米为单位，挂在 Player 下，原点在脚底）：长款深色羽绒服、深色裤子、雪地靴。
## 低头能看到胸口、衣摆、腿和靴子，走路时腿会摆、蹲下膝盖会弯，并且投影子。
## 不做头（镜头就在头的位置）。拿着枪时身体手臂隐藏，第一人称手臂由 hands.gd 负责。

var armed := false
var mats := {}
var pelvis := Node3D.new()
var thighs: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
var arms := Node3D.new()
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var hem := Node3D.new()
const BACK := 0.1
const THIGH := 0.43
const SHIN := 0.41
const HIP := 0.93

func _mat(key: String, c: String, rough: float, metal := 0.0):
	var m := StandardMaterial3D.new()
	m.albedo_color=Color(c)
	m.roughness=rough
	m.metallic=metal
	mats[key]=m

func _blob(parent: Node3D, p: Vector3, size: Vector3, key: String) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius=0.5
	m.height=1.0
	m.radial_segments=18
	m.rings=9
	var mi := MeshInstance3D.new()
	mi.mesh=m
	mi.material_override=mats[key]
	mi.position=p
	mi.scale=size
	parent.add_child(mi)
	return mi

func _mesh(parent: Node3D, mesh: Mesh, key: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh=mesh
	mi.material_override=mats[key]
	parent.add_child(mi)
	return mi

func _limb(parent: Node3D, length: float, r0: float, r1: float, key: String) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius=r0
	m.bottom_radius=r1
	m.height=length
	m.radial_segments=14
	var mi := MeshInstance3D.new()
	mi.mesh=m
	mi.material_override=mats[key]
	mi.position=Vector3(0,-length*0.5,0)
	parent.add_child(mi)
	_blob(parent,Vector3.ZERO,Vector3.ONE*r0*2.05,key)
	return mi

func _box(parent: Node3D, p: Vector3, size: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size=size
	var mi := MeshInstance3D.new()
	mi.mesh=m
	mi.material_override=mats[key]
	mi.position=p
	mi.rotation=rot
	parent.add_child(mi)
	return mi

func _ready():
	var H = preload("res://scripts/weapons/hands.gd")
	mats.jacket=preload("res://scripts/player/puffer.gd").nylon("232937",22.0)
	_mat("seam","141821",0.7)
	_mat("zip","0c0d0f",0.4,0.5)
	_mat("pants","34332f",0.9)
	H.fabric(mats.pants,0.9,0.6,4.0)
	_mat("boot","2c241d",0.75)
	_mat("sole","141414",0.95)
	_mat("felt","8b857a",1.0)
	_mat("glove","1c1d1f",0.82)
	H.fabric(mats.glove,1.2,0.6,5.0)
	_mat("knit","303236",1.0)
	add_child(pelvis)
	pelvis.position=Vector3(0,HIP,BACK)
	# 羽绒服：一圈圈横向绗缝的鼓包，从大腿中段一直到肩膀，前面一条拉链和两个带盖口袋。
	var P = preload("res://scripts/player/puffer.gd")
	# 上半身只投影子（镜头就在胸口上方，直接画出来会挡住视线）；腰以下的衣摆、腿和靴子正常可见。
	var upper := _mesh(pelvis,P.tube(0.49,0.1,Vector2(0.212,0.148),Vector2(0.22,0.153),0.105,0.1,5,true,false),"jacket")
	upper.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_mesh(pelvis,P.tube(0.12,-0.31,Vector2(0.218,0.152),Vector2(0.226,0.158),0.105,0.1,6,true,false),"jacket")
	_box(pelvis,Vector3(0,-0.1,-0.158),Vector3(0.016,0.4,0.01),"zip")
	_box(pelvis,Vector3(0,-0.1,-0.154),Vector3(0.04,0.4,0.012),"seam")
	for s in [-1,1]:
		_blob(pelvis,Vector3(s*0.115,-0.09,-0.128),Vector3(0.13,0.12,0.04),"jacket")
		_blob(pelvis,Vector3(s*0.115,-0.04,-0.13),Vector3(0.135,0.03,0.045),"seam")
	# 衣领和背后卷起来的帽子。
	for b in [_blob(pelvis,Vector3(0,0.5,0.02),Vector3(0.2,0.12,0.19),"jacket"),_blob(pelvis,Vector3(0,0.52,0.1),Vector3(0.26,0.12,0.12),"jacket"),_box(pelvis,Vector3(0,0.05,0),Vector3(0.34,0.6,0.22),"jacket")]:
		b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	# 衣摆单独一层，走路时轻轻跟着晃。
	pelvis.add_child(hem)
	hem.position=Vector3(0,-0.3,0)
	_mesh(hem,P.tube(0.01,-0.07,Vector2(0.226,0.158),Vector2(0.236,0.168),0.08,0.06,9,false,false),"jacket")
	# 腿：大腿、小腿、雪地靴（毡边靴口 + 粗齿鞋底）。
	for s in [-1,1]:
		var th := Node3D.new()
		pelvis.add_child(th)
		th.position=Vector3(s*0.1,-0.02,0)
		_limb(th,THIGH,0.085,0.07,"pants")
		var kn := Node3D.new()
		th.add_child(kn)
		kn.position=Vector3(0,-THIGH,0)
		_limb(kn,SHIN,0.068,0.056,"pants")
		var an := Node3D.new()
		kn.add_child(an)
		an.position=Vector3(0,-SHIN,0)
		var shaft := CylinderMesh.new()
		shaft.top_radius=0.072
		shaft.bottom_radius=0.068
		shaft.height=0.2
		var sm := MeshInstance3D.new()
		sm.mesh=shaft
		sm.material_override=mats.boot
		sm.position=Vector3(0,0.03,0)
		an.add_child(sm)
		_blob(an,Vector3(0,0.13,0),Vector3(0.16,0.05,0.16),"felt")
		_blob(an,Vector3(0,-0.035,-0.06),Vector3(0.12,0.11,0.29),"boot")
		_blob(an,Vector3(0,-0.07,-0.07),Vector3(0.125,0.07,0.3),"boot")
		_blob(an,Vector3(0,-0.098,-0.06),Vector3(0.135,0.035,0.32),"sole")
		for i in 4:
			_blob(an,Vector3(0,-0.022-i*0.006,-0.13+i*0.03),Vector3(0.08,0.008,0.012),"seam")
		thighs.append(th)
		knees.append(kn)
		ankles.append(an)
	# 空手时的手臂（拿枪时隐藏）。
	pelvis.add_child(arms)
	for s in [-1,1]:
		var sh := Node3D.new()
		arms.add_child(sh)
		sh.position=Vector3(s*0.23,0.42,0)
		_limb(sh,0.29,0.072,0.065,"jacket")
		var el := Node3D.new()
		sh.add_child(el)
		el.position=Vector3(0,-0.29,0)
		_limb(el,0.25,0.062,0.055,"jacket")
		_blob(el,Vector3(0,-0.25,0),Vector3(0.1,0.05,0.1),"knit")
		_blob(el,Vector3(0,-0.33,-0.005),Vector3(0.085,0.15,0.045),"glove")
		_blob(el,Vector3(s*-0.03,-0.3,-0.03),Vector3(0.03,0.08,0.03),"glove")
		for c in sh.get_children():
			if c is MeshInstance3D: c.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shoulders.append(sh)
		elbows.append(el)
	for mi in find_children("*","MeshInstance3D",true,false):
		mi.layers=4

func _process(dt: float):
	var p = get_parent()
	if p==null or not ("_step_phase" in p): return
	var drop: float = p.eye_height-p.head.position.y
	var hip_h: float = HIP-drop
	var w: float = clampf(p._bob_weight,0.0,1.2)
	var phase: float = p._step_phase*0.5
	var speed: float = Vector2(p.velocity.x,p.velocity.z).length()
	var stride: float = clampf(speed/4.5,0.0,1.6)
	# 蹲下：用大小腿长度反推膝盖角度，保证脚还踩在地上。
	var reach := clampf((hip_h-0.04)/(THIGH+SHIN),0.2,1.0)
	var bend := acos(reach)
	var air: bool = not p.is_on_floor()
	# 低头时身体顺势往后收一点（真实第一人称常用做法），这样能越过胸口看到腿和靴子。
	var look: float = clampf(-p._pitch,0.0,1.4)
	pelvis.position=Vector3(0,hip_h,BACK+look*0.05)
	pelvis.rotation.x=-drop*0.35
	for i in 2:
		var s := 1.0 if i==0 else -1.0
		var swing := sin(phase+(0.0 if i==0 else PI))
		var lift := maxf(0.0,cos(phase+(0.0 if i==0 else PI)))
		var th := bend+drop*0.35+swing*0.42*w*stride
		var kn := -2.0*bend-(0.12+lift*0.75)*w*stride
		if air:
			th+=0.35
			kn-=0.55
		thighs[i].rotation.x=th
		knees[i].rotation.x=kn
		ankles[i].rotation.x=-(th+kn)*0.85
		var arm := -swing*0.35*w*stride
		shoulders[i].rotation=Vector3(arm,0,s*0.09)
		elbows[i].rotation.x=0.25+maxf(0.0,-arm)*0.6
	hem.rotation.x=sin(phase*2.0)*0.04*w*stride
	arms.visible=not armed
