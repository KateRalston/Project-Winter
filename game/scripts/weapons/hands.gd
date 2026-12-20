extends Node3D
## 第一人称双臂。挂在 M14 模型下（枪模单位），跟着后坐一起动。
## 每条手臂都是 arm_rig.gd 的一整条蒙皮模型（袖子、袖口、手套、手指连成一体），由 IK 摆到肩膀和手之间。
## 手的位置：先按握持方向摆好，再沿掌心法线把手推到刚好贴住枪表面（不插进去）；
## 手指：握持求解，每节弯到碰到表面为止，再用弹簧跟过去，所以换弹时抓弹匣、拍弹匣、拉机柄都是真的"握住"。
## 袖子：着色器里做惯性晃动、肘弯压缩和开枪抖动，弹簧参数在这里每帧算好传过去。

const Rig = preload("res://scripts/weapons/arm_rig.gd")
var gun
var right := Node3D.new()
var left := Node3D.new()
var right_arm = Rig.new()
var left_arm = Rig.new()
var mats := {}
var right_grip: Transform3D
var left_grip: Transform3D
var left_mag: Transform3D
var left_slap: Transform3D
## 肩膀位置在挂载点（镜头）坐标里，每帧换算到枪的坐标。
## 真人比例：上臂 27、前臂 24 单位（约 31cm / 28cm）。镜头=眼睛。肩膀按右手持枪的侧身站姿摆：
## 右肩在眼睛右后下方（枪托抵肩处），右肘向外下方弯；左肩因侧身转体比右肩靠前，左臂接近伸直去托护木，左肘朝下。
var right_shoulder := Vector3(16,-18,10)
var left_shoulder := Vector3(-15,-15,-12)
var right_pole := Vector3(0.7,-1.0,0.2)
var left_pole := Vector3(-0.35,-1.0,0.15)
## 奔跑时的收肘程度（0~1，m14.gd 每帧设）：两肘转向下方、往身体内侧收。
var tuck := 0.0
## 调试视角里枪不在挂载点下，用这个假装枪的挂载变换。
var fake_gun_xf = null
var right_curl := []
var left_curl := []

# ---- 枪的碰撞形状（枪模坐标，圆角盒：[跟随节点, 中心, 尺寸的一半, 圆角]）。握把单独用放样截面算距离。
var boxes := []
var active := []
const GRIP := [
	[-2.46,13.32,1.54,2.33],[-3.18,13.5,1.64,2.12],[-3.83,13.55,1.53,1.92],
	[-4.52,13.82,1.42,1.83],[-5.16,14.13,1.46,1.89],[-6.32,14.61,1.59,2.02],
	[-7.65,15.13,1.67,2.14],[-9.4,15.81,1.62,2.13],[-10.8,16.33,1.56,2.08],
	[-11.54,16.61,1.64,2.19],[-11.95,16.69,1.43,1.98]]

func _box(node, c: Vector3, size: Vector3, r: float):
	boxes.append([node,c,size*0.5,r])

func _colliders():
	_box(null,Vector3(0,-0.49,-24.1),Vector3(4.9,5.62,30.3),0.55)     # 护木（下护木 + 上护盖 + 两侧导轨）
	_box(null,Vector3(0,0.56,1.5),Vector3(4.83,1.92,22.25),0.35)      # 机匣
	_box(null,Vector3(0,-1.52,0.7),Vector3(5.14,4.2,19.5),0.22)       # 匣井
	_box(null,Vector3(0,-1.02,14.9),Vector3(4.44,4.23,4.7),0.46)      # 握把上方的托体
	_box(null,Vector3(0,-1.12,23),Vector3(4.39,3.32,11.43),0.5)       # 托体后段
	_box(null,Vector3(0,0.04,23),Vector3(4.68,1.43,11.87),0.5)
	_box(null,Vector3(0,-4.46,6.91),Vector3(1.2,0.46,7.2),0.1)        # 扳机护圈
	_box(null,Vector3(0,-6.98,7.14),Vector3(0.84,0.38,5.93),0.1)
	_box(null,Vector3(0,-5.68,4.28),Vector3(0.85,2.95,0.37),0.1)
	_box(null,Vector3(0,-5.68,9.98),Vector3(0.85,2.95,0.37),0.1)
	_box(null,Vector3(0,-5.46,7.79),Vector3(0.54,2.43,0.47),0.12)     # 扳机
	_box(gun.bolt,Vector3(3.05,1.2,-3.2),Vector3(2.9,1.86,2.29),0.3)  # 机柄
	for m in [gun.mag,gun.spare]:
		_box(m,Vector3(0,-5.9,0),Vector3(3.68,12.6,7.94),0.3)        # 弹匣

static func _rbox(p: Vector3, half: Vector3, r: float) -> float:
	var q := p.abs()-half+Vector3(r,r,r)
	return Vector3(maxf(q.x,0),maxf(q.y,0),maxf(q.z,0)).length()+minf(maxf(q.x,maxf(q.y,q.z)),0.0)-r

func _grip_sdf(p: Vector3) -> float:
	var top: float = GRIP[0][0]
	var bot: float = GRIP[-1][0]
	var y := clampf(p.y,bot,top)
	var row: Array = GRIP[-1]
	for i in GRIP.size()-1:
		var a: Array = GRIP[i]
		var b: Array = GRIP[i+1]
		if y<=float(a[0]) and y>=float(b[0]):
			var t := (float(a[0])-y)/(float(a[0])-float(b[0]))
			row=[y,lerpf(a[1],b[1],t),lerpf(a[2],b[2],t),lerpf(a[3],b[3],t)]
			break
	var rx: float = row[2]
	var rz: float = row[3]
	var e := Vector2(p.x/rx,(p.z-float(row[1]))/rz).length()
	var d := (e-1.0)*minf(rx,rz)
	var dy := maxf(p.y-top,bot-p.y)
	return maxf(d,dy) if dy>0 else d

## 求解前先挑出手附近的碰撞盒，并缓存跟随节点的逆变换。
func _prepare(center: Vector3, reach: float):
	active.clear()
	for b in boxes:
		var node = b[0]
		var inv := Transform3D.IDENTITY
		if node!=null:
			if not node.visible: continue
			inv=(node as Node3D).transform.affine_inverse()
		var c: Vector3 = inv.affine_inverse()*(b[1] as Vector3)
		var half: Vector3 = b[2]
		if c.distance_to(center)>reach+half.length(): continue
		active.append([inv,b[1],half,b[3]])

func sdf(p: Vector3) -> float:
	var d := _grip_sdf(p)
	for b in active:
		var lp: Vector3 = (b[0] as Transform3D)*p-(b[1] as Vector3)
		d=minf(d,_rbox(lp,b[2],b[3]))
	return d

## 把手沿掌心法线往外推，直到掌面采样点都离表面至少 margin。
func _settle(hand: Transform3D, margin := 0.12) -> Transform3D:
	_prepare(hand.origin,22.0)
	for it in 8:
		var worst := 0.0
		for x in [-2.5,-0.8,0.8,2.5]:
			for y in [-0.5,2.0,4.5,7.0,8.4]:
				var p := hand*Vector3(x,y,1.45)
				worst=maxf(worst,margin-sdf(p))
		if worst<=0.001: break
		hand.origin-=hand.basis.z.normalized()*worst
	return hand

func _basis(y: Vector3, z: Vector3) -> Basis:
	y=y.normalized()
	z=(z-y*z.dot(y)).normalized()
	return Basis(y.cross(z),y,z)

## 以掌面上某点 anchor（手局部坐标）对准 target，然后贴合。
func _place(b: Basis, anchor: Vector3, target: Vector3) -> Transform3D:
	return _settle(Transform3D(b,target-b*anchor))

# ---- 握姿拟合
## 先按真人握法给每根手指一个"摆好的"弯曲（动画师会摆的那种），再在手的位置、朝向、每节弯曲上做小范围搜索：
## 不许插进枪里（重罚），该贴的指腹和掌面要贴上（轻罚离开的距离），弯曲尽量接近摆好的形状（保持握法自然）。
## 右手手枪式握把：食指平放在扳机上（第一节指腹扣扳机），中指、无名指、小指绕过握把前面，拇指从左侧绕过来压住；
## 虎口顶在握把最上端、托体下面，掌心包住握把右后侧。
## 左手护木：掌心朝上托住护木左下角，四指从下面绕上护木右侧，拇指沿左侧往前伸，指腹贴着。
const RIGHT_CURL := [[0.25,0.7,0.4],[1.15,1.2,0.6],[1.15,1.25,0.6],[1.2,1.25,0.6],[0.3,0.4,0.3]]
const RIGHT_TOUCH := [[false,true,true],[false,true,true],[false,true,true],[false,true,true],[false,true,true]]
const LEFT_CURL := [[0.75,0.9,0.45],[0.8,0.95,0.45],[0.85,0.95,0.45],[0.9,0.95,0.45],[0.0,0.05,0.0]]
const LEFT_TOUCH := [[true,true,true],[true,true,true],[true,true,true],[true,true,true],[false,false,false]]

func _fit_cost(arm, hand: Transform3D, a: Array, want: Array, touch: Array, palm_touch: bool, only := -1, skip := -1) -> float:
	var c := 0.0
	if only>=0: return _digit_cost(arm,hand,a,want,touch,only)
	for x in [-2.3,0.0,2.3]:
		for y in [0.8,3.4,6.0]:
			var d := sdf(hand*Vector3(x,y,1.38))
			if d<0.06: c+=80.0*(0.06-d)*(0.06-d)
			elif palm_touch: c+=2.0*(d-0.06)*(d-0.06)
	# 护腕和掌背也不许插进去。
	for p in [Vector3(0,-1.5,0.1),Vector3(0,-4.0,0.1)]:
		var d := sdf(hand*p)-2.6
		if d<0.0: c+=40.0*d*d
	for di in arm.digits.size():
		if di==skip: continue
		c+=_digit_cost(arm,hand,a,want,touch,di)
	return c

func _digit_cost(arm, hand: Transform3D, a: Array, want: Array, touch: Array, di: int) -> float:
	var c := 0.0
	if true:
		var dg: Dictionary = arm.digits[di]
		var fk: Array = arm._fk(hand,dg,a[di])
		for k in 3:
			var t: Transform3D = fk[k]
			var L: float = dg.seg[k]
			var r: float = float(dg.r[k])*0.95
			for sm in [0.35,0.7,1.0]:
				var d := sdf(t*Vector3(0,L*sm,0))-r
				if d<0.0: c+=80.0*d*d
				elif touch[di][k] and sm==0.7: c+=5.0*d*d
			var dw: float = float(a[di][k])-float(want[di][k])
			c+=0.8*dw*dw
	return c

func _palm_cost(hand: Transform3D, pos: Vector3, rot: Vector3) -> float:
	var c := 0.0
	for x in [-2.3,0.0,2.3]:
		for y in [0.8,3.4,6.0]:
			var d := sdf(hand*Vector3(x,y,1.38))
			if d<0.06: c+=80.0*(0.06-d)*(0.06-d)
			else: c+=2.0*(d-0.06)*(d-0.06)
	for p in [Vector3(0,-1.5,0.1),Vector3(0,-4.0,0.1)]:
		var d := sdf(hand*p)-2.6
		if d<0.0: c+=40.0*d*d
	return c+0.08*pos.length_squared()+6.0*rot.length_squared()

## 两步：① 只看手掌和手腕，把掌面贴到表面上（位置、朝向不许离摆好的太远）；
## ② 手掌定住后，每根手指在整个活动范围里网格搜索三节弯曲：不插进去、指腹贴上、形状接近摆好的握法。
func _fit(arm, hand: Transform3D, want: Array, touch: Array, roll_axis: Vector3, roll_lim := 0.4) -> Transform3D:
	_prepare(hand.origin,26.0)
	# 手掌只沿掌心法线前后移、绕 roll_axis（手局部）稍微转：位置由摆好的握法决定，不会滑到别处的平面上去。
	var nrm := hand.basis.z.normalized()
	var ax: Vector3 = (hand.basis*roll_axis).normalized()
	var fdir: Vector3 = (hand.basis*Vector3.UP).normalized()
	var best := 1e9
	var hf := hand
	var wdir: Vector3 = (hand.basis*Vector3.RIGHT).normalized()
	for ci in 729:
		var roll := (-0.4+(ci%9)*0.1)*roll_lim/0.4
		var slide := -2.0+((ci/9)%9)*0.5
		var side_slide := -3.0+(ci/81)*0.5
		var b := Basis(ax,roll)*hand.basis
		if true:
			var h := Transform3D(b,hand.origin+fdir*slide+wdir*side_slide)
			# 沿掌心法线推到掌面刚好贴住（距离场直接给出还差多少，迭代几次就收敛）。
			var ds := []
			for it in 5:
				ds.clear()
				var mind := 1e9
				for x in [-2.3,0.0,2.3]:
					for y in [0.8,2.2,3.6,5.0,6.4]:
						var d := sdf(h*Vector3(x,y,1.38))
						ds.append(d)
						mind=minf(mind,d)
				for p in [Vector3(0,-1.5,0.1),Vector3(0,-4.0,0.1)]:
					mind=minf(mind,sdf(h*p)-2.6+0.06)
				# 指根（手指第一节根部）也不能插进去，否则手指一开始就卡死弯不过来。
				for fx in [2.6,0.86,-0.88,-2.52]:
					for fy in [7.8,9.0]:
						mind=minf(mind,sdf(h*Vector3(fx*arm.side,fy,0.15))-0.95+0.06)
				h.origin+=b.z.normalized()*(mind-0.06)
			var c := 0.6*roll*roll+0.15*slide*slide+0.08*side_slide*side_slide
			for d in ds: c+=minf(float(d)-0.06,3.0)*minf(float(d)-0.06,3.0)*0.4
			# 指根要靠着握持物（手指才能从根部就开始包住它），不许整只手滑到指根悬空。
			for fx in [0.86,-0.88,-2.52]:
				var dk := sdf(h*Vector3(fx*arm.side,7.8,0.15))-0.95
				if dk>0.25: c+=(12.0 if arm.side>0 else 2.0)*(dk-0.25)*(dk-0.25)
			if c<best:
				best=c
				hf=h
	# 手指：所有关节按自然比例一起往里弯，哪节先碰到就停哪节，后面的继续弯，直到贴住。
	var a := []
	for di in arm.digits.size(): a.append(_curl_digit(arm,hf,di,want[di]))
	# touch 全为 false 的手指（右手食指）不去抓东西：用摆好的姿势，只要不插进去。
	for di in a.size():
		if not (touch[di][0] or touch[di][1] or touch[di][2]):
			if arm._hit(hf,arm.digits[di],want[di],sdf,0.05)<0: a[di]=(want[di] as Array).duplicate()
	for di in a.size(): arm.target[di]=a[di]
	arm.snap_to_target()
	return hf

## 最深穿透量（0 = 没碰到）。
func _pen(arm, hand: Transform3D, di: int, c: Array) -> float:
	var dg: Dictionary = arm.digits[di]
	var fk: Array = arm._fk(hand,dg,c)
	var worst := 0.0
	for k in 3:
		var t: Transform3D = fk[k]
		var L: float = dg.seg[k]
		var r: float = float(dg.r[k])*0.9
		for sm in [0.3,0.6,0.85,1.0]:
			worst=maxf(worst,r-sdf(t*Vector3(0,L*sm,0)))
	return worst

## 一根手指的握法：① 三节按自然比例一起弯，从张开弯到刚碰到为止；② 根节定住，后两节继续弯到碰到；③ 最后一节再弯到碰到。
## 每一步都上限在摆好姿势附近，所以碰不到东西的手指停在自然的半握，不会攥成拳头。
func _curl_digit(arm, hand: Transform3D, di: int, want: Array) -> Array:
	var ratio := [1.0,1.15,0.85]
	var cap := [float(want[0])+0.35,float(want[1])+0.45,float(want[2])+0.45]
	# 从摆好的握法开始：插进去了就整根往外张开到刚好不碰（记下穿透最小的那一档）。
	var c := (want as Array).duplicate()
	var best_c := c.duplicate()
	var best_p := _pen(arm,hand,di,c)
	for it in 48:
		if best_p<=0.0: break
		for k in 3: c[k]=float(c[k])-0.025*float(ratio[k])
		var p := _pen(arm,hand,di,c)
		if p<best_p:
			best_p=p
			best_c=c.duplicate()
	c=best_c
	var base_p := _pen(arm,hand,di,c)+0.001
	for stage in 3:
		for it in 120:
			var n := (c as Array).duplicate()
			var moved := false
			for k in range(stage,3):
				var v := minf(float(n[k])+0.025*float(ratio[k]),float(cap[k]))
				if v>float(n[k]):
					n[k]=v
					moved=true
			if not moved: break
			if _pen(arm,hand,di,n)>base_p: break
			c=n
	return c

func setup(model):

	gun=model
	var weave := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.frequency=0.06
	n.fractal_octaves=2
	weave.noise=n
	weave.width=256
	weave.height=256
	weave.seamless=true
	weave.as_normal_map=true
	weave.bump_strength=3.0
	var jacket := ShaderMaterial.new()
	jacket.shader=preload("res://scripts/weapons/sleeve.gdshader")
	jacket.set_shader_parameter("weave",weave)
	mats.jacket=jacket
	var glove := ShaderMaterial.new()
	glove.shader=preload("res://scripts/weapons/glove.gdshader")
	mats.glove=glove
	mats.glove_shader=glove
	_colliders()
	add_child(right)
	add_child(left)
	right_arm.build(1.0,[Vector3(0.45,0.35,0.82),Vector3(0.15,0.75,0.65),Vector3(0.0,0.92,0.4)],mats)
	# 左拇指（用户要求）：手腕放低，拇指不搭在枪上，顺着护木左侧自然朝前伸。
	left_arm.build(-1.0,[Vector3(0.3,0.9,0.15),Vector3(0.15,0.95,0.12),Vector3(0.1,0.97,0.08)],mats)
	# 两条手臂各用一份袖子材质（物理形变参数各算各的）。
	for arm in [right_arm,left_arm]:
		var m: ShaderMaterial = jacket.duplicate()
		m.set_shader_parameter("elbow_v",arm.elbow_v)
		arm.mi.set_surface_override_material(0,m)
		add_child(arm)
	# 右手：手指根部那条线贴在握把右前角，指根以上的手掌平贴握把右侧面；四指往前绕过握把前面到左侧。
	# 手局部 +X（食指、拇指一侧）沿握把往上，+Y（手指方向）朝前略向下，掌心 +Z 朝左。
	var axis := Vector3(0,-9.5,3.4).normalized()
	var rb := Basis(-axis,Vector3(0,-0.337,-0.941),Vector3(-1,0,0))
	right_grip=_place(rb,Vector3(0,7.6,1.4),Vector3(1.75,-6.2,12.7))
	right.transform=right_grip
	# 左手：托在护木下方偏左，掌心朝上，手指往右前方绕上护木右侧，拇指沿左侧往前。
	# 左手：伸到护木前端，掌心贴在护木左下角朝右上，四指从下面绕到右侧，拇指压在护木左上沿朝前（参考真人卡宾枪握法）。
	# 左手 C 形握法（两张参考照片是同一种握法）：掌心贴护木左侧，拇指压在护木顶上朝前，
	# 四指沿左侧往下包住护木；手腕平直，与前臂成一直线。
	# 左手 C 形握法（照两张参考照片）：拇指从护木左上方翻过顶面压住护木，掌心贴护木左侧，
	# 四指从左侧往下绕到护木底下、包到右侧。左肘朝外张开、前臂基本水平接进手腕，手腕只有轻微的尺侧偏，不往上鼓。
	var lb := _basis(Vector3(0.55,0.3,-0.78),Vector3(0.45,0.85,0.1))
	left_grip=_place(lb,Vector3(0,3.4,1.4),Vector3(-1.6,-3.2,-24.0))
	left.transform=left_grip
	# 抓弹匣（弹匣局部）：掌心贴在弹匣左面，手指绕到前面；托弹匣底（弹匣局部）：掌心朝上，手指朝前。
	# 换弹抓弹匣：从两侧捏住——掌心和拇指贴弹匣左侧，四指从前沿绕到右侧扣住（不是从底下托）。
	# 插新匣时也保持这个捏法往上推到位，不再翻手从底下拍。
	left_mag=_place(_basis(Vector3(0,-0.3,-0.95),Vector3(1,0,0)),Vector3(0,4.2,1.4),Vector3(-1.75,-6.8,1.6))
	left_slap=left_mag
	right_grip=_fit(right_arm,right_grip,RIGHT_CURL,RIGHT_TOUCH,Vector3.RIGHT)
	right.transform=right_grip
	right_curl=right_arm.target.duplicate(true)
	left_grip=_fit(left_arm,left_grip,LEFT_CURL,LEFT_TOUCH,Vector3.UP,0.1)
	left.transform=left_grip
	left_curl=left_arm.target.duplicate(true)
	_pose(0.0)

## 面料质感：细密噪声法线贴图模拟织纹。
static func fabric(m: StandardMaterial3D, freq: float, strength: float, uv: float):
	var nz := FastNoiseLite.new()
	nz.frequency=freq
	nz.fractal_octaves=3
	var t := NoiseTexture2D.new()
	t.noise=nz
	t.width=256
	t.height=256
	t.seamless=true
	t.as_normal_map=true
	t.bump_strength=6.0
	m.normal_enabled=true
	m.normal_texture=t
	m.normal_scale=strength
	m.uv1_triplanar=true
	m.uv1_scale=Vector3.ONE*uv

func update_snow(amount: float, damp: float):
	mats.glove.set_shader_parameter("snow",amount)
	mats.glove.set_shader_parameter("wet",damp*0.6)
	for arm in [right_arm,left_arm]:
		var m = arm.mi.get_surface_override_material(0)
		if m: (m as ShaderMaterial).set_shader_parameter("snow",amount*0.7)

# ---- 动态
var trig := 0.0
var shiver := 0.0
var left_pos := Vector3.ZERO
var left_vel := Vector3.ZERO
var left_rot := Quaternion.IDENTITY
var left_started := false
var springs := {}
var was_reloading := false
var grasp:=0.0
var wrist_align:=0.0
var time := 0.0

## 开枪：食指扣下再松开，手指被后坐震得一紧，袖子一阵抖。
var squeeze := 0.0
var regrip := 0.0
var regrip_t := 5.0
func shot():
	squeeze=1.0
	trig=1.0
	shiver=1.0
	right_arm.kick_fingers(2.2)
	left_arm.kick_fingers(1.4)

## 换弹时间线：返回左手目标姿势和抓握力度（手上抓着东西时 1，空中移动时降低，手指半张）。
func _left_target(t: float, empty: bool) -> Array:
	var pose := left_grip
	if t<0.0: return [pose,1.0]
	var on_mag: Transform3D = gun.mag.transform*left_mag
	var on_spare: Transform3D = gun.spare.transform*left_mag
	var w_swap := smoothstep(0.5,0.64,t)
	var carry: Transform3D = on_mag.interpolate_with(on_spare,w_swap)
	var w_slap := smoothstep(0.95,1.04,t)
	carry=carry.interpolate_with(gun.spare.transform*left_slap,w_slap)
	var w_go := smoothstep(0.04,0.21,t)
	pose=left_grip.interpolate_with(carry,w_go)
	var ws := [w_go,w_swap,w_slap]
	if empty:
		# 左手在镜头左侧松开弹匣，右手把机柄翻到掌下。
		var free:=smoothstep(1.145,1.277,t)
		var contact:=smoothstep(1.29,1.432,t)
		var release:=smoothstep(1.677,1.8,t)
		var back:=smoothstep(1.763,1.981,t)
		var inv:Transform3D=gun.transform.affine_inverse()
		var waiting:=inv*Transform3D(_basis(Vector3(0.68,0.38,-0.57),Vector3(0.18,-0.88,-0.45)),Vector3(-15.9,-5.2,-32))
		var hook:=_basis(Vector3(0.51,-0.735,-0.44),Vector3(-0.72,-0.12,-0.85))*Basis(Vector3.UP,-0.62)
		var handle:=Vector3(4.22,1.22,-3.2)
		handle.z+=gun.bolt.position.z if t<=1.68 else 6.5
		var rack:=Transform3D(hook,handle-hook*Vector3(0.6,6.83,3.13))
		pose=pose.interpolate_with(waiting,free).interpolate_with(rack,contact)
		var away:=waiting
		away.origin=inv*Vector3(-16.0,-5.0,-40)
		pose=pose.interpolate_with(away,release).interpolate_with(left_grip,back)
		ws.append_array([free,contact,release,back])
	else:
		var w_back := smoothstep(1.16,1.42,t)
		pose=pose.interpolate_with(left_grip,w_back)
		ws.append(w_back)
	var hold := 1.0
	for w in ws: hold=minf(hold,1.0-3.2*float(w)*(1.0-float(w)))
	return [pose,clampf(hold,0.25,1.0)]

func update(reload_t: float, empty: bool):
	var dt := maxf(get_process_delta_time(),1.0/240.0)
	time+=dt
	var reloading := reload_t>=0.0
	grasp=(smoothstep(1.336,1.438,reload_t)-smoothstep(1.661,1.743,reload_t)) if empty else 0.0
	wrist_align=(smoothstep(1.043,1.16,reload_t)-smoothstep(1.84,1.99,reload_t)) if empty else 0.0
	var tg: Array = _left_target(reload_t,empty)
	var goal: Transform3D = tg[0]
	# 左手跟随：位置用欠阻尼弹簧（拍匣、甩手会有一点过冲和回弹），旋转平滑追随。
	if not left_started:
		left_pos=goal.origin
		left_rot=goal.basis.get_rotation_quaternion()
		left_started=true
	var k := 900.0
	var steps:=clampi(ceili(dt*120),1,16)
	var step:=minf(dt,0.12)/steps
	for i in steps:
		left_vel+=((goal.origin-left_pos)*k-left_vel*2.0*sqrt(k)*0.77)*step
		left_pos+=left_vel*step
	if empty and reloading:
		var contact:=smoothstep(1.16,1.264,reload_t)-smoothstep(1.757,1.89,reload_t)
		left_pos=left_pos.lerp(goal.origin,contact)
		left_vel*=1.0-contact
		left_rot=left_rot.slerp(goal.basis.get_rotation_quaternion(),contact)
	left_rot=left_rot.slerp(goal.basis.get_rotation_quaternion(),1.0-exp(-dt*26.0))
	var lp := Transform3D(Basis(left_rot),left_pos)
	if reloading:
		_prepare(lp.origin,26.0)
		left_arm.solve(lp,sdf,float(tg[1]),0.1)

	elif was_reloading:
		left_arm.target=left_curl.duplicate(true)
	was_reloading=reloading
	left.transform=lp
	right.transform=right_grip
	trig=maxf(0.0,trig-dt*11.0)
	shiver*=exp(-dt*9.0)
	_pose(dt)

func _pose(dt: float):
	var xf: Transform3D = fake_gun_xf if fake_gun_xf!=null else gun.transform
	var inv := xf.affine_inverse()
	if OS.get_environment("ARM_DEBUG")!="" and Engine.get_process_frames()%30==0:
		print("gunxf ",xf.origin," basis_x ",xf.basis.x," | R dist ",(inv*right_shoulder).distance_to(right.transform.origin)," L dist ",(inv*left_shoulder).distance_to(left.transform.origin))
	var rp: Vector3 = right_pole.lerp(Vector3(-0.25,-1.0,0.3),tuck).normalized()
	var lpole: Vector3 = left_pole.lerp(Vector3(0.45,-1.0,0.25),tuck).normalized()
	rp=rp.lerp(Vector3(0.91,-0.72,0.0),wrist_align)
	var rb: float = right_arm.pose_arm(inv*right_shoulder,right.transform,inv.basis*rp,wrist_align,true)
	var shoulder:=left_shoulder.lerp(Vector3(-13.5,-19,6),wrist_align)
	lpole=lpole.lerp(Vector3(-0.84,-0.61,0.04),wrist_align)
	var lb: float = left_arm.pose_arm(inv*shoulder,left.transform,inv.basis*lpole,wrist_align)
	# 手指：右手食指扣扳机（远端两节多弯一点再回来）；平时手指有很轻的呼吸式起伏，不是死的。
	# 手要是活的：每根手指各自有很轻的起伏（不同相位，不会整只手一起动）；
	# 开枪时整只手握紧一下再慢慢松开；左手隔几秒会稍微松开再重新握一下（真人端枪会下意识调整握持）。
	squeeze=maxf(0.0,squeeze-dt*2.2)
	regrip_t-=dt
	if regrip_t<=0.0:
		regrip_t=randf_range(4.5,8.5)
		regrip=1.0
	regrip=maxf(0.0,regrip-dt*1.6)
	var rg: float = sin(regrip*PI)*0.28
	var rx := []
	for i in 5:
		var n: float = sin(time*1.3+i*1.9)*0.022+sin(time*0.47+i*0.8)*0.018
		var sq: float = 0.07*squeeze if i>0 else 0.0
		rx.append([n+sq,n*0.7+sq,n*0.5])
	rx[0]=[sin(time*0.9)*0.02,0.22*trig,0.28*trig]
	rx[4]=[rx[4][0]*0.6,rx[4][1]*0.6+0.05*squeeze,rx[4][2]]
	var lx := []
	for i in 5:
		var n: float = sin(time*1.1+i*2.3+1.0)*0.02+sin(time*0.37+i*1.1)*0.015
		lx.append([n-rg*(1.0 if i<4 else 0.4),n*0.6-rg*0.8,n*0.5-rg*0.5])
	if OS.get_environment("WRIST_DEBUG")!="" and Engine.get_process_frames()%30==0:
		for pair in [["L",left_arm,left],["R",right_arm,right]]:
			var sk: Skeleton3D = pair[1].skel
			var e: Vector3 = sk.global_transform*sk.get_bone_global_pose(1).origin
			var w: Vector3 = sk.global_transform*sk.get_bone_global_pose(2).origin
			var fa: Vector3 = (w-e).normalized()
			var hb: Basis = (pair[2] as Node3D).global_transform.basis.orthonormalized()
			print(pair[0]," forearm·Y ",snappedf(fa.dot(hb.y),0.01)," ·X(侧偏) ",snappedf(fa.dot(hb.x),0.01)," ·Z(屈伸) ",snappedf(fa.dot(hb.z),0.01))
	if dt>0.0:
		right_arm.animate(dt,rx)
		left_arm.animate(dt,lx,grasp)
		_sleeves(dt,right_arm,rb,"r")
		_sleeves(dt,left_arm,lb,"l")

## 袖子惯性：取上臂中点、前臂中点在世界里的加速度，驱动一个欠阻尼弹簧；
## 弹簧位移换算到模型坐标传给着色器，鼓包中间的面料跟着甩、再弹回来。
func _sleeves(dt: float, arm, bend: float, key: String):
	var m: ShaderMaterial = arm.mi.get_surface_override_material(0)
	var sk: Skeleton3D = arm.skel
	var xf: Transform3D = sk.global_transform
	var s: Vector3 = xf*sk.get_bone_global_pose(0).origin
	var e: Vector3 = xf*sk.get_bone_global_pose(1).origin
	var w: Vector3 = xf*sk.get_bone_global_pose(2).origin
	var to_model: Basis = (arm.mi as MeshInstance3D).global_transform.basis.inverse()
	for part in [["u",(s+e)*0.5,"lag_upper"],["f",(e+w)*0.5,"lag_fore"]]:
		var id: String = key+String(part[0])
		var p: Vector3 = part[1]
		if not springs.has(id):
			springs[id]={"p":p,"v":Vector3.ZERO,"x":Vector3.ZERO,"xv":Vector3.ZERO}
		var sp: Dictionary = springs[id]
		# 位置是世界坐标（米）。速度先平滑一下再求加速度，鼠标每帧转动量不均匀，直接二次差分全是噪声。
		var v_raw: Vector3 = (p-(sp.p as Vector3))/dt
		var v: Vector3 = (sp.v as Vector3).lerp(v_raw,1.0-exp(-dt*10.0))
		var a: Vector3 = (v-(sp.v as Vector3))/dt
		if a.length()>20.0: a=a.normalized()*20.0
		sp.p=p
		sp.v=v
		# 羽绒鼓包：约 1.6 Hz、阻尼比 0.7 的弹簧，甩一下晃一两下就停。
		var kk := 110.0
		var xv: Vector3 = sp.xv
		var x: Vector3 = sp.x
		xv+=(-x*kk-xv*2.0*sqrt(kk)*0.7-a)*dt
		x+=xv*dt
		sp.xv=xv
		sp.x=x
		# 米换算到模型单位（to_model 里含缩放），再乘 0.25：转身时鼓包最多偏 1 厘米左右。
		var lag: Vector3 = to_model*x*0.25
		if lag.length()>1.0: lag=lag.normalized()*1.0
		m.set_shader_parameter(String(part[2]),lag)
	m.set_shader_parameter("shiver",shiver)
	m.set_shader_parameter("compress",clampf((bend-0.04)*5.0,0.0,1.0))
