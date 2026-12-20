extends RefCounted
const Fonts = preload("res://scripts/world/fonts.gd")
## 北侧写字楼。三层细节：
##   远景替身 proxy（tower.gdshader，150 米外）；
##   近景立面 facade（真实几何，按芝加哥几种代表性高层外立面做）+ 窗后的视差"假室内"盒子；
##   玩家所在楼层上下各一层才实例化真实室内（模板在加载画面里预先建好，走动时只复制，每帧最多一层）。
## 立面参考（真实存在的芝加哥建筑类型，楼本身是虚构的）：
##   0 密斯式黑钢幕墙（IBM 大厦、联邦中心那种黑色工字钢竖梃 + 茶色玻璃）
##   1 芝加哥学派（Reliance / Marquette 那种赤陶墙墩 + "芝加哥窗"：中间大窗两边窄窗）
##   2 装饰艺术石灰岩（芝加哥期货交易所大楼那种通高石墩、退台、深色窗间板）
##   3 七十年代深色铝幕墙 + 外露 X 形斜撑（约翰·汉考克中心那种）

const Lift := preload("res://scripts/world/office_lift.gd")
const Door := preload("res://scripts/world/door.gd")
const Glass := preload("res://scripts/world/glass.gd")
const Batches := preload("res://scripts/world/static_batches.gd")
const FurnitureKit := preload("res://scripts/world/furniture_kit.gd")
const TYPES := ["联合办公", "会议中心", "独立办公室", "档案中心", "律师事务所", "交易大厅", "报社编辑部", "酒店客房"]
const PITCH := 3.45
const NEAR := 150.0
## 四段退台的平面尺寸（米）。芝加哥同年代的写字楼底盘大多在 30～45 米见方
const SIZES := [Vector2(32, 38), Vector2(29, 34), Vector2(26, 31), Vector2(22, 28)]
const LOBBY_H := PITCH * 3  # 大堂三层通高（10.35 米）
const POD := Vector2(33, 42)  # 一楼裙房比塔楼大一圈：前后各多 2 米，左右各多 0.5 米
const CX := 7.7            # 核心筒半宽
const CZ0 := -11.3         # 核心筒后墙外皮
const CZ1 := -4.38         # 核心筒前墙外皮（电梯厅那一面）
## 一排三部电梯：[井道中心 x, 井道外皮半宽]。左边两部小电梯，中间一部大电梯（lift，测试和楼层判断都用它，不会停用）
const LIFTS := [[-6.125, 1.35], [-3.325, 1.35], [0.0, 1.65]]
const SZ := -3.3          # 楼梯间在核心筒后半边：楼梯几何整体往后挪这么多
## 电梯厅：核心筒前面 3.2 米深、核心筒全宽（再各放宽 0.4 米）留空，任何楼层的家具、隔断都不能进来
## （真实写字楼电梯厅进深一般 3 米以上；三部电梯和两个洗手间的门都开在这面墙上）
const HALL := CZ1 + 3.2

var number: int
var host
var kit
var base := Vector3(26, 0, -260)
var lift
var lifts := []
var _halls := [[], [], []]
var proxy: Node3D
var facade: Node3D
var lobby: Node3D
var templates: Dictionary
var layouts: Array[int] = []
var stops: Array[float] = []
var names: Array[String] = []
var floors := {}
var cards: Array[ShaderMaterial] = []
var y := 0.0
var front_door
var rng := RandomNumberGenerator.new()
var cuts: Array[int]
var skin: ShaderMaterial
var style := 0
var _rr := 0
var _zf_done := {}
var ready := false
var built: int:
	get: return floors.size() + (1 if ready else 0)

func p(x: float, z: float, h := 0.0) -> Vector3:
	return base + Vector3(x, y + h, z)

func block(x, z, h, w, d, height, key, solid := false):
	return host._box(Vector3(w, height, d), p(x, z, h), key, solid)

func text(at: Vector3, words: String, scale: float, angle := 0.0, color := Color("ffe2ac"), font := "sign") -> Label3D:
	var label := Label3D.new()
	label.font = Fonts.get_font(font)
	label.position = at
	label.rotation.y = angle
	label.font_size = 56
	label.pixel_size = scale / 56.0
	label.text = words
	label.outline_size = 0
	label.modulate = color
	_add(label)
	return label

## 正在搭的那一层（还没进场景树）。null 时直接加到街区。
var _root: Node3D = null
var _mono: SystemFont = null
func _add(n: Node) -> void:
	(_root if _root else host).add_child(n)

func _begin_detached() -> Node3D:
	_root = Node3D.new()
	host._into = _root
	kit.host = _root
	return _root

func _end_detached() -> Node3D:
	var r := _root
	_root = null
	host._into = null
	kit.host = host
	host.add_child(r)
	return r

func build(street, center: Vector3, count: int, id: int, library: Dictionary):
	templates = library
	base = center
	number = id
	host = street
	kit = host.sk
	rng.seed = id * 7919 + 11
	style = (number + int(base.x < 0)) % 4
	host._map_rect(base, POD.x, POD.y, "tower", ["Monroe","Pierce","Orion","Harbor","Summit","Madison","Granite","Meridian","Sterling","Lakeview","Archer","Fulton","Union","Franklin","Atlas","Crown"][id-1], "写字楼 · %d 层"%count)
	host._map_rect(base + Vector3(0, 0, POD.y / 2 + 0.1), 7.2, 0.5, "entry")
	# 每 8 层一组洗牌：8 种楼层每组都出现一次，组与组之间不连续重复
	var pool: Array[int] = []
	for i in count:
		stops.append(0.045 if i == 0 else 0.045 + LOBBY_H + (i - 1) * PITCH)
		if i == 0:
			layouts.append(-1)
			names.append("大堂")
		else:
			if pool.is_empty():
				pool.assign(range(TYPES.size()))
			var k := rng.randi_range(0, pool.size() - 1)
			if pool.size() == TYPES.size() and pool[k] == layouts.back():
				k = (k + 1) % pool.size()
			var plan := pool.pop_at(k) as int
			layouts.append(plan)
			names.append(TYPES[plan])
	var crown: int = count - [2, 4, 3, 5][style]
	cuts = [0, 2, mini(crown - 2, roundi(count * (0.59 + style * 0.077))), crown]
	_profile()      # 远景替身和室内区域跟着街区一起建（合批时要知道哪里是室内）

func tier(i: int) -> int:
	return 3 if i >= cuts[3] else (2 if i >= cuts[2] else (1 if i >= cuts[1] else 0))

# ================================================================ 加载画面里一次建好

## 一栋楼的分步预建：每次调用做一块，返回 true 表示做完了（让加载画面能刷新进度）
var _stage := 1
func stream_shell_step(player, weapon) -> void:
	match _stage:
		1:
			_facade(false)
			facade.hide()
		2:
			_build_lobby(false)
			lobby.hide()
			revolver.player = player
			for elevator in lifts:
				elevator.configure(player, weapon)
			ready = true
	_stage += 1

func prebuild_step() -> bool:
	match _stage:
		1: _facade()
		2: _build_lobby()
		_:
			# 这栋楼用到的楼层模板（各楼共享，已经有的跳过），一次一个
			for i in range(1, stops.size()):
				var key := layouts[i] * 4 + tier(i)
				if not templates.has(key):
					_template(i)
					return false
			ready = true
			return true
	_stage += 1
	return false

func _profile():
	var count := stops.size()
	proxy = Node3D.new()
	host.add_child(proxy)
	skin = ShaderMaterial.new()
	skin.shader = preload("res://scripts/world/tower.gdshader")
	skin.set_shader_parameter("variant", float(style))
	skin.set_shader_parameter("cladding", [Color("2a2c2e"), Color("c9bba2"), Color("b3a996"), Color("2f3336")][style])
	var trim: String = ["tw_black", "tw_terracotta", "tw_limestone", "tw_alum"][style]
	host._indoor_zone(base + Vector3.UP * (stops[0] + LOBBY_H * 0.5), Vector3(POD.x - 0.18, LOBBY_H, POD.y - 0.18), 0)
	for k in 4:
		var size: Vector2 = SIZES[k]
		var lo := stops[cuts[k]]
		var hi: float = stops[cuts[k + 1]] if k < 3 else stops.back() + PITCH
		var center := base + Vector3.UP * ((lo + hi) / 2)
		host._indoor_zone(center, Vector3(size.x - 0.18, hi - lo, size.y - 0.18), 0)
		var mass = host._box(Vector3(size.x, hi - lo, size.y), center, "steel_dark", false, 0, proxy)
		mass.material_override = skin
		# 远近景共用的压顶和退台积雪。屋面只铺外圈，避开井道。
		y = hi
		var inner: Vector2 = SIZES[k + 1] if k < 3 else Vector2.ZERO
		for s in [-1, 1]:
			for side in [false, true]:
				var w := size.y if side else size.x
				var d := size.x if side else size.y
				var gap: float = (d - (inner.x if side else inner.y)) * 0.5
				var normal := Vector3.RIGHT if side else Vector3.BACK
				var angle := PI / 2 if side else 0.0
				var edge: Vector3 = p(0, 0) + normal * s * d / 2
				host._box(Vector3(w + 0.4, 0.33, 0.39), edge - Vector3.UP * 0.18, trim, false, angle)
				host._box(Vector3(w + 0.44, 0.06, 0.45), edge - Vector3.UP * 0.0, "snow", false, angle)
				if not side or k < 3:
					host._box(Vector3((inner.y if side else w + 0.44), 0.19, gap + 0.22), edge + normal * s * (0.11 - gap / 2) - Vector3.UP * 0.066, "snow", true, angle)
	_rooftop(trim, count)

# 屋面独立于远近景切换，始终与最上层的退台对齐。
func _rooftop(trim: String, count: int):
	var half: Vector2 = SIZES.back() / 2
	for s in [-1, 1]:
		for side in [false, true]:
			var span := half.y * 2 - 0.88 if side else half.x * 2 - 0.32
			var x: float = s * (half.x - 0.3) if side else 0.0
			var z: float = 0.0 if side else s * (half.y - 0.3)
			block(x,z,0.49,0.28 if side else span,span if side else 0.28,0.98,trim,true)
			block(x,z,1.015,0.38 if side else span,span if side else 0.38,0.07,"tw_alum")
		block(s*9.9,12.9,1.46,0.066,0.066,2.92,"steel")
	var cap := 3.3 + style * 0.8
	block(0,-4,cap/2,10,10,cap,trim,true)
	block(0,-4,cap+0.1,10.36,10.36,0.2,"snow",true)
	for s in [-1,1]:
		block(s*2.93,1.06,cap/2,3.5,0.1,cap-1,"tw_black")
		for j in 9:
			block(s*2.93,1.15,0.68+(cap-1.36)*j/8,3.42,0.16,0.075,"tw_alum")
		block(0.48*s,1.065,1.14,0.94,0.12,2.28,"steel")
		block(0.12*s,1.158,1.14,0.045,0.075,0.33,"brass")
	# 装饰艺术楼的机房再收一层；老楼的钢架上保留箍带水箱。
	if style==2:
		block(0,-4,cap+1.5,6.6,6.6,3,trim,true)
		block(0,-4,cap+3.1,6.94,6.94,0.2,"snow",true)
		cap+=3
	if style==1 or number%5==0:
		kit.begin(p(-5.35,7.55),0)
		for x in [-1.45,1.45]:
			for z in [-1.45,1.45]:
				kit.part(Vector3(0.18,3.6,0.18),Vector3(x,1.8,z),"tw_black")
				kit.collide(Vector3(0.18,3.6,0.18),Vector3(x,1.8,z))
				kit.part(Vector3(0.095,4.32,0.095),Vector3(0,1.75,z),"steel",0.01,Vector3(0,0,signf(x)*0.74))
		kit.cyl(2.54,2.54,0.26,Vector3(0,3.61,0),"tw_black",24)
		kit.cyl(2.26,2.26,4.6,Vector3(0,6.04,0),"wood_pole",32)
		for j in 7: kit.cyl(2.31,2.31,0.08,Vector3(0,3.95+j*0.69,0),"steel_dark",32)
		kit.cyl(0.09,2.53,1.65,Vector3(0,9.16,0),"snow",32)
		kit.finish()
	# 双风机冷却机组，冷媒管接回机房。
	for x in ([5.35] if style==1 or number%5==0 else [-5.35,5.35]):
		kit.begin(p(x,7.55),0)
		kit.part(Vector3(4.4,0.38,7.6),Vector3(0,0.19,0),"concrete")
		kit.part(Vector3(4.05,2.52,7.19),Vector3(0,1.64,0),"steel")
		kit.collide(Vector3(4.4,2.9,7.6),Vector3(0,1.45,0))
		for z in [-1.76,1.76]:
			kit.cyl(1.51,1.68,0.67,Vector3(0,3.23,z),"tw_alum",24)
			kit.cyl(1.33,1.33,0.04,Vector3(0,3.57,z),"tw_black",24)
			for j in 4: kit.part(Vector3(2.48,0.06,0.18),Vector3(0,3.64,z),"steel",0.02,Vector3(0,j*PI/4,0))
		for j in 7: kit.part(Vector3(3.74,0.1,0.14),Vector3(0,0.71+j*0.31,3.63),"tw_black")
		for offset in [0.91,1.47]:
			kit.cyl(0.14,0.14,3,Vector3(-offset*signf(x),0.59,-5.1),"tw_alum",12,Vector3(PI/2,0,0))
		kit.finish()
	if style!=0 or count>30:
		var mast:=4.0+count*0.19
		kit.begin(p(0,-4,cap),0)
		kit.cyl(0.08,0.28,mast,Vector3(0,mast/2,0),"steel",12)
		for s in [-1,1]:
			kit.part(Vector3(0.11,4.93,0.11),Vector3(s*1.05,2.4,0),"steel",0.01,Vector3(0,0,s*0.44))
			kit.part(Vector3(0.19,2.7,0.38),Vector3(s*0.59,mast*0.68,0),"trim_cream")
		kit.part(Vector3(1.25,0.16,0.18),Vector3(0,mast*0.68,0),"steel")
		kit.cyl(0.18,0.18,0.39,Vector3(0,mast+0.17,0),"roof_beacon",12)

# ================================================================ 近景立面

func _fb(size: Vector3, pos: Vector3, key: String, collide := false, yaw := 0.0) -> MeshInstance3D:
	return host._box(size, pos, key, collide, yaw, facade)

var _panes := {}
var rows: Array=[]
func _window_strip(len_m:float,center:Vector3,key:String,yaw:float):
	if not _panes.has(key): _panes[key]=[]
	var row:=preload("res://scripts/world/window_row.gd").new()
	row.position=center
	row.rotation.y=yaw
	row.count=maxi(2,roundi(len_m/[1.5,3.0,1.6,1.5][style]))
	row.width=len_m/row.count
	row.start=_panes[key].size()
	row.span(0,row.count)
	facade.add_child(row)
	rows.append(row)
	for j in row.count:
		var pos:=row.transform*Vector3((j+0.5-row.count*0.5)*row.width,0,0)
		_panes[key].append(Transform3D(row.basis.scaled_local(Vector3(row.width-0.016,2.16,0.03)),pos))

func _flush_panes():
	for key in _panes:
		var list: Array = _panes[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = BoxMesh.new()
		mm.instance_count = list.size()
		for j in list.size():
			mm.set_instance_transform(j, list[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		for row in rows: row.panes=mm
		mmi.material_override = host._mat(key)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		facade.add_child(mmi)
	_panes.clear()

## 一整段立面的碰撞墙（代替每块玻璃、每条窗下墙各自的碰撞体）
func _wall_body(size: Vector3, pos: Vector3, yaw: float):
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = pos
	body.rotation.y = yaw
	facade.add_child(body)

func _facade(add_occluders := true):
	facade = Node3D.new()
	host.add_child(facade)
	var n := stops.size()
	var spand: String = ["tw_black", "tw_terracotta_dk", "tw_bronze", "tw_alum"][style]
	var glass: String = ["tw_glass_bronze", "tw_glass", "tw_glass", "tw_glass_bronze"][style]
	var vert: String = ["tw_black", "tw_terracotta", "tw_limestone", "tw_alum"][style]
	for k in 4:
		var f0 := maxi(1, cuts[k])
		var f1: int = (cuts[k + 1] - 1) if k < 3 else n - 1
		if f1 < f0:
			continue
		var size: Vector2 = SIZES[k]
		var ylo := stops[f0] - 0.3
		var yhi := stops[f1] + PITCH
		var H := yhi - ylo
		# 窗后的假室内盒子，比玻璃往里退 0.11 米
		var card := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(size.x - 0.5, H, size.y - 0.5)
		card.mesh = cm
		var cy0 := maxf(ylo, stops[1] - 0.15)      # 别伸到大堂天花底下去
		cm.size.y = yhi - cy0
		card.position = base + Vector3.UP * ((cy0 + yhi) / 2)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://scripts/world/office_interior.gdshader")
		sm.set_shader_parameter("y0", stops[1])
		sm.set_shader_parameter("bay", [1.5, 3.0, 1.6, 1.5][style] * 2.0)
		sm.set_shader_parameter("seed", float(number * 4 + k))
		sm.set_shader_parameter("carpet", [Color(0.24, 0.32, 0.34), Color(0.2, 0.24, 0.36), Color(0.4, 0.36, 0.3), Color(0.3, 0.3, 0.31)][(number + k) % 4])
		sm.set_shader_parameter("wall", Color(0.8, 0.77, 0.7))
		card.material_override = sm
		facade.add_child(card)
		cards.append(sm)
		for side in 4:
			var along := side < 2
			var s := -1.0 if side % 2 == 0 else 1.0
			var L: float = size.x if along else size.y
			var off: float = (size.y if along else size.x) * 0.5
			var nrm := Vector3(0, 0, s) if along else Vector3(s, 0, 0)
			var axis := Vector3.RIGHT if along else Vector3.BACK
			var yaw := 0.0 if along else PI / 2
			var c0 := base + nrm * off
			var back := 0.1 if style == 2 else 0.0      # 装饰艺术：窗间板退在石墩后面
			# ---- 每层：窗下墙（含楼板）、窗上墙、两块玻璃
			for i in range(f0, f1 + 1):
				var gy := stops[i]
				var low := true
				_fb(Vector3(L, 1.01, 0.24), c0 + Vector3.UP * (gy + 0.205) - nrm * (0.12 + back), spand, low, yaw)
				var top_h := 0.58 if i == f1 else 0.28
				_fb(Vector3(L, top_h, 0.24), c0 + Vector3.UP * (gy + PITCH - 0.58 + top_h / 2) - nrm * (0.12 + back), spand, low, yaw)
				_window_strip(L,c0+Vector3.UP*(gy+1.79)-nrm*(0.14+back),glass,yaw)
				if style == 1:
					# 赤陶窗台线脚，上面一条薄雪
					_fb(Vector3(L, 0.09, 0.12), c0 + Vector3.UP * (gy + 0.67) + nrm * 0.05, "tw_terracotta", false, yaw)
					_fb(Vector3(L, 0.025, 0.12), c0 + Vector3.UP * (gy + 0.725) + nrm * 0.05, "snow", false, yaw)
			# ---- 竖向构件：整段通高一根
			var mid := Vector3.UP * (ylo + H / 2)
			match style:
				0:
					var m := maxi(2, roundi(L / 1.5))
					for j in range(1, m):
						var at := c0 + axis * (-L / 2 + j * L / m) + mid
						_fb(Vector3(0.05, H, 0.2), at + nrm * 0.1, vert, false, yaw)
						_fb(Vector3(0.2, H, 0.025), at + nrm * 0.2, vert, false, yaw)
					if along:
						for e in [-1.0, 1.0]:
							_fb(Vector3(0.44, H, 0.44), base + Vector3(e * size.x / 2, 0, s * size.y / 2) + mid, vert, false)
				1:
					var m := maxi(2, roundi(L / 3.0))
					var bw := L / m
					for j in m + 1:
						# 墙墩内侧面比窗下墙/窗上墙内侧面（off-0.24）往外退 1.5 厘米，两个面不能在同一平面上，否则屋里看窗上那条墙会一直闪
						_fb(Vector3(0.62, H, 0.405), c0 + axis * (-L / 2 + j * bw) + mid - nrm * 0.0225, vert, false, yaw)
					for j in m:
						var cx := -L / 2 + (j + 0.5) * bw
						for e in [-1.0, 1.0]:
							_fb(Vector3(0.08, H, 0.12), c0 + axis * (cx + e * (bw - 0.62) * 0.27) + mid - nrm * 0.08, "tw_bronze", false, yaw)
					# 每段顶上的出挑檐口和齿饰，上面积雪
					_fb(Vector3(L + 1.0, 0.45, 0.9), c0 + Vector3.UP * (yhi + 0.3) + nrm * 0.2, "tw_terracotta", false, yaw)
					_fb(Vector3(L + 0.6, 0.14, 0.62), c0 + Vector3.UP * (yhi - 0.0) + nrm * 0.08, "tw_terracotta_dk", false, yaw)
					_fb(Vector3(L + 1.04, 0.09, 0.94), c0 + Vector3.UP * (yhi + 0.57) + nrm * 0.2, "snow", false, yaw)
				2:
					var m := maxi(2, roundi(L / 1.6))
					for j in m + 1:
						var rise := 0.9 + (0.8 if j % 2 == 0 else 0.0)
						var ph := H + rise
						var at := c0 + axis * (-L / 2 + j * L / m) + Vector3.UP * (ylo + ph / 2)
						_fb(Vector3(0.42, ph, 0.4), at, vert, false, yaw)
						_fb(Vector3(0.44, 0.06, 0.42), at + Vector3.UP * (ph / 2 + 0.03), "snow", false, yaw)
				3:
					var m := maxi(2, roundi(L / 1.5))
					for j in range(1, m):
						_fb(Vector3(0.07, H, 0.14), c0 + axis * (-L / 2 + j * L / m) + mid + nrm * 0.03, vert, false, yaw)
					if along:
						for e in [-1.0, 1.0]:
							_fb(Vector3(0.88, H, 0.88), base + Vector3(e * size.x / 2, 0, s * size.y / 2) + mid, "tw_black", false)
					# 外露 X 形斜撑：每个 X 大约和立面一样宽
					var nx := maxi(1, roundi(H / L))
					var hx := H / nx
					var dl := sqrt(L * L + hx * hx)
					var ang := atan2(hx, L)
					for q in nx:
						var cy := ylo + hx * (q + 0.5)
						for e in [-1.0, 1.0]:
							var bar := _fb(Vector3(dl, 0.55, 0.45), c0 + Vector3.UP * cy + nrm * 0.32, "tw_black", false)
							bar.rotation = Vector3(0, yaw, e * ang)
						_fb(Vector3(L, 0.6, 0.45), c0 + Vector3.UP * (ylo + hx * q) + nrm * 0.32, "tw_black", false, yaw)
					_fb(Vector3(L, 0.6, 0.45), c0 + Vector3.UP * yhi + nrm * 0.32, "tw_black", false, yaw)
	_flush_panes()
	Glass.register(facade)
	if OS.get_environment("ZFIGHT_TPL") == "":
		Batches.build(facade, true, true, 1, add_occluders)

func _range(root: Node, d: float):
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		if gi.visibility_range_end == 0.0 or gi.visibility_range_end > d:
			gi.visibility_range_end = d
			gi.visibility_range_end_margin = 8.0

# ================================================================ 大堂
## 四套大堂（每栋楼按编号挑一套，石材颜色再随机换）：
##   0 古典大理石厅：奶白大理石地面、彩色石材镶边、圆柱、藻井天花、铜吊灯、中央服务台
##   1 装饰艺术：黑白棋盘格地面、红/黑大理石墙裙、跌级天花和灯槽、雪花石膏碗灯、保安台、报刊亭
##   2 七十年代现代：花岗岩地面、金属格栅吊顶和方筒灯、花岗岩大花池、红色抽象钢雕塑、皮沙发
##   3 银行大厅式：水磨石地面、绿色大理石、两排方柱、铜灯笼、礼宾台、大钟
const LOBBIES := [
	{"floor": ["lob_marble_cream", "lob_marble_white"], "band": ["lob_marble_rose", "lob_marble_green", "lob_marble_black"], "wall": "lob_plaster", "dado": ["lob_marble_rose", "lob_marble_cream", "lob_marble_white"], "metal": "lob_brass"},
	{"floor": ["lob_checker"], "band": ["lob_marble_black", "lob_marble_red"], "wall": "lob_plaster", "dado": ["lob_marble_red", "lob_marble_black", "lob_marble_green"], "metal": "lob_bronze"},
	{"floor": ["lob_granite_grey", "lob_granite_pink"], "band": ["lob_granite_black"], "wall": "lob_marble_cream", "dado": ["lob_marble_cream", "lob_granite_pink"], "metal": "lob_steel"},
	{"floor": ["lob_terrazzo"], "band": ["lob_marble_green", "lob_marble_red", "lob_marble_black"], "wall": "lob_plaster", "dado": ["lob_marble_green", "lob_marble_rose"], "metal": "lob_bronze"},
]
const DRUM := 1.35          # 旋转门半径
const WH := LOBBY_H - 1.75  # 一楼大窗的窗头高度
const WZ := CZ0 + 0.1       # 大堂和后勤区分界墙的墙面（核心筒后墙那条线）
var lv := 0
var lob := {}
var jammed := false
var revolver: Node3D

func _build_lobby(add_occluders := true):
	y = stops[0]
	# 四种大堂各 4 栋，同一排相邻的楼、街对面的楼都不重样
	lv = [0, 2, 1, 3, 3, 1, 0, 2, 2, 0, 3, 1, 1, 3, 2, 0][(number - 1) % 16]
	var L: Dictionary = LOBBIES[lv]
	var pick := func(list: Array) -> String: return list[rng.randi() % list.size()]
	lob = {"floor": pick.call(L.floor), "band": pick.call(L.band), "wall": L.wall, "dado": pick.call(L.dado), "metal": L.metal}
	jammed = number % 3 == 1
	_begin_detached()
	_lobby_shell()
	_lobby()
	lobby = _end_detached()
	if str(number) in OS.get_environment("ZFIGHT").split(",", false): _zfight_check(lobby)
	Glass.register(lobby)
	Batches.build(lobby, true, false, 1, add_occluders)
	# 有脚本的东西（会转的旋转门、门、灯）合批以后再加
	revolver = preload("res://scripts/world/revolving_door.gd").new()
	revolver.position = p(0, POD.y / 2 - 0.2)
	lobby.add_child(revolver)
	revolver.build(host._mat, ["tw_black", "lob_bronze", "lob_bronze", "lob_steel"][style], jammed, DRUM)
	var live := Node3D.new()
	live.position = base + Vector3.UP * stops[0]
	lobby.add_child(live)
	_core_live(live, 1)
	for k in range(1, roundi(LOBBY_H / PITCH)):
		_lobby_lamps.append([p(-6.9, -6.2 + SZ, k * PITCH + PITCH * 0.5 + 2.0), 1.4, 5.5, Color(0.92, 0.95, 1.0)])
		_lobby_lamps.append([p(-2.6, -6.2 + SZ, k * PITCH + 2.6), 1.3, 5.5, Color(0.92, 0.95, 1.0)])
	# 反射探针：抛光石材地面能映出吊灯、窗户和柱子
	# 室内探针只拍本楼大堂。墙外的街区由天空反射和 SSR 提供。
	const LOBBY_CAPTURE_LAYER := 1 << 19
	for node in lobby.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.layers |= LOBBY_CAPTURE_LAYER
	var probe := ReflectionProbe.new()
	probe.cull_mask = LOBBY_CAPTURE_LAYER
	var pz := (WZ + POD.y / 2) * 0.5
	probe.position = Vector3(0, LOBBY_H * 0.5, pz)
	probe.size = Vector3(POD.x - 0.9, LOBBY_H, POD.y / 2 - WZ - 0.45)
	probe.origin_offset = Vector3(0, 1.6 - LOBBY_H * 0.5, 0)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.max_distance = 45.0
	probe.mesh_lod_threshold = 4.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.55, 0.5, 0.44)
	probe.ambient_color_energy = 0.35
	live.add_child(probe)
	for lp in _lobby_lamps:
		var l := OmniLight3D.new()
		l.position = lp[0] - live.position
		l.light_energy = lp[1]
		l.omni_range = lp[2]
		l.light_color = lp[3]
		l.omni_attenuation = 1.0
		l.light_specular = 0.4
		l.shadow_bias = 0.06
		l.shadow_normal_bias = 1.5
		l.distance_fade_enabled = true
		l.distance_fade_begin = 30.0
		l.distance_fade_length = 6.0
		l.visible = false
		l.add_to_group("room_lamp", true)
		live.add_child(l)
	_lobby_lamps.clear()
	# 一排三部电梯；大约五栋里有两栋有一部小电梯停用
	lifts.clear()
	var dead: int = [-1, 0, -1, 1, -1][number % 5]
	for i in LIFTS.size():
		var l = Lift.new()
		l.name = "OfficeLift%d" % i
		l.position = base + Vector3(LIFTS[i][0], 0, -6)
		l.hw = LIFTS[i][1]
		l.broken = i == dead
		l.number = number
		host.add_child(l)
		l.build(host._mat, stops, names)
		for h in _halls[i]:
			l.halls.append(h)
			if l.broken: h.text = ""
		if not l.broken: l._display()
		lifts.append(l)
	lift = lifts[2]

## 照亮大堂的灯：先记下来，合批以后统一加（交给灯光管理器按距离开关、给最近几盏开阴影）
var _lobby_lamps := []
func _lobby_light(x: float, z: float, h: float, energy: float, reach: float, col := Color("ffe1b2")):
	_lobby_lamps.append([p(x, z, h), energy, reach, col])

## 外墙上的一块：u 沿墙方向，d 从外墙面往里量，h 高度。f = [沿 x?, 朝向符号, 外墙面到中心的距离]
func _pb(f: Array, u0: float, u1: float, d0: float, d1: float, h0: float, h1: float, key: String, solid := false) -> MeshInstance3D:
	var off: float = f[2]
	var s: float = f[1]
	var w0 := s * (off - d0)
	var w1 := s * (off - d1)
	if f[0]:
		return bx(u0, u1, minf(w0, w1), maxf(w0, w1), h0, h1, key, solid)
	return bx(minf(w0, w1), maxf(w0, w1), u0, u1, h0, h1, key, solid)

## 一楼外墙：钢筋混凝土墙外挂石材（花岗岩/石灰岩），开窗洞和入口，窗台、勒脚、檐口上都有积雪；里面贴墙裙、抹灰
func _podium():
	var a: float = POD.x / 2
	var b: float = POD.y / 2
	var H := LOBBY_H + 0.35
	var stone: String = ["lob_granite_black", "lob_granite_pink", "tw_limestone", "lob_granite_grey"][style]
	var plinth: String = "lob_granite_grey" if style == 0 else "lob_granite_black"
	var frame: String = ["tw_black", "tw_bronze", "lob_bronze", "tw_alum"][style]
	var tk: String = ["lob_granite_black", "tw_terracotta", "tw_limestone", "lob_granite_grey"][style]
	for side in 4:
		var along := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var L := (a if along else b) * 2.0
		var f := [along, s, b if along else a]
		var front := along and s > 0
		var back := along and s < 0
		var holes := []
		var w := 2.9
		if front:
			holes.append([-3.6, 3.6, 0.0, WH, "entry"])
			for k in 6:
				var u := (6.45 + 4.4 * (k / 2)) * (1.0 if k % 2 == 0 else -1.0)
				if absf(u) + w / 2 < L / 2 - 1.2:
					holes.append([u - w / 2, u + w / 2, 1.0, WH, "win"])
		else:
			if back:
				holes.append([-a * 0.5 - 0.5, -a * 0.5 + 0.5, 0.0, 2.2, "service"])
				holes.append([a * 0.45 - 1.6, a * 0.45 + 1.6, 0.0, 3.4, "dock"])
			var n := int(L / 4.4)
			var wins := []
			for k in n:
				var u := -L / 2 + (k + 0.5) * L / n
				var ok := absf(u) + w / 2 < L / 2 - 1.2
				for hl in holes:
					if u + w / 2 > hl[0] - 0.9 and u - w / 2 < hl[1] + 0.9: ok = false
				# 后勤区那几扇窗只到吊顶下面（4.2 米吊顶），大堂这边才是三层高的大窗
				if ok: wins.append([u - w / 2, u + w / 2, 1.0, 3.6 if (back or u < WZ) else WH, "win"])
			holes.append_array(wins)
		holes.sort_custom(func(p1, p2): return p1[0] < p2[0])
		var lining := func(u0: float, u1: float, h0: float, h1: float):
			# 大堂一侧贴石材墙裙和抹灰墙，后勤一侧刷漆
			var parts := [[u0, u1]]
			if not along and u0 < WZ and u1 > WZ: parts = [[u0, WZ], [WZ, u1]]
			for c in parts:
				var lobby_side: bool = front or (not along and c[0] >= WZ - 0.01)
				if lobby_side:
					if h0 < 2.6: _pb(f, c[0], c[1], 0.45, 0.48, h0, minf(h1, 2.6), lob.dado)
					if h1 > 2.6: _pb(f, c[0], c[1], 0.45, 0.47, maxf(h0, 2.6), h1, lob.wall)
					# 腰线和踢脚比墙面两头各多伸 5 毫米，端面不和墙面端面平齐
					if h0 < 2.6 and h1 > 2.6: _pb(f, c[0] - 0.005, c[1] + 0.005, 0.44, 0.5, 2.58, 2.66, lob.metal)
					if h0 < 0.01: _pb(f, c[0] - 0.005, c[1] + 0.005, 0.44, 0.5, 0, 0.14, lob.band)
				else:
					_pb(f, c[0], c[1], 0.45, 0.47, h0, h1, "st_wall")
		var cur := -L / 2
		var solids := []
		for hl in holes:
			solids.append([cur, hl[0]])
			cur = hl[1]
		solids.append([cur, L / 2])
		for sd in solids:
			if sd[1] - sd[0] < 0.01: continue
			# 勒脚高度以下石墙从勒脚背后开始，免得两层石材叠在同一个面上
			_pb(f, sd[0], sd[1], 0.0, 0.45, 0, 0.9, stone, true)
			_pb(f, sd[0], sd[1], -0.05, 0.45, 0.9, H, stone, true)
			_pb(f, sd[0], sd[1], -0.11, 0.0, 0, 0.9, plinth, true)
			_pb(f, sd[0], sd[1], -0.11, 0.0, 0.9, 0.95, "snow")
			lining.call(sd[0] - (0.003 if sd[0] > -L / 2 + 0.01 else 0.0), sd[1] + (0.003 if sd[1] < L / 2 - 0.01 else 0.0), 0.0, LOBBY_H - 0.2)
			match style:
				1:
					# 石材横向分缝（粗面石带）
					for k in range(1, int((H - 1.5) / 0.85)):
						_pb(f, sd[0] + 0.004, sd[1] - 0.004, -0.08, -0.05, 0.9 + k * 0.85, 0.94 + k * 0.85, "lob_granite_black")
				2:
					# 竖向凹槽壁柱
					var m := int((sd[1] - sd[0]) / 0.24)
					for k in range(1, m):
						var u: float = sd[0] + k * (sd[1] - sd[0]) / m
						_pb(f, u - 0.035, u + 0.035, -0.1, -0.05, 0.95, H - 0.75, stone)
		if along:
			# 转角：沿 x 的两面墙多伸出一点，把侧墙的外皮包住
			for e in [-1.0, 1.0]:
				var u0: float = minf(e * L / 2, e * (L / 2 + 0.05))
				_pb(f, u0, u0 + 0.05, -0.05, 0.0, 0, H, stone)
				var p0: float = minf(e * L / 2, e * (L / 2 + 0.11))
				_pb(f, p0, p0 + 0.11, -0.11, 0.0, 0, 0.9, plinth)
				_pb(f, p0, p0 + 0.11, -0.11, 0.0, 0.9, 0.95, "snow")
		for hl in holes:
			var u0: float = hl[0]
			var u1: float = hl[1]
			var sill: float = hl[2]
			var head: float = hl[3]
			if sill > 0.0:
				_pb(f, u0, u1, 0.0, 0.45, 0, minf(0.9, sill), stone, true)
				if sill > 0.9: _pb(f, u0, u1, -0.05, 0.45, 0.9, sill, stone, true)
				_pb(f, u0, u1, -0.11, 0.0, 0, minf(0.9, sill), plinth, true)
				lining.call(u0, u1, 0.0, sill - 0.04)
				_pb(f, u0 - 0.06, u1 + 0.06, -0.16, 0.25, sill - 0.08, sill, stone)
				_pb(f, u0 - 0.06, u1 + 0.06, -0.16, 0.2, sill, sill + 0.05, "snow")
				_pb(f, u0, u1, 0.4, 0.6, sill - 0.04, sill + 0.012, "lob_granite_black" if front or not along else "st_concrete")
			_pb(f, u0, u1, -0.05, 0.45, head, H, stone, true)
			lining.call(u0, u1, head, LOBBY_H - 0.2)
			match hl[4]:
				"win":
					# 三层高的大窗：三列三排，窗框两道横档
					_pb(f, u0, u1, 0.18, 0.32, sill, sill + 0.08, frame)
					_pb(f, u0, u1, 0.18, 0.32, head - 0.08, head, frame)
					var bars: Array = [3.46, 6.06] if head > 7.0 else [2.3]
					var rows := []
					var r0: float = sill + 0.08
					for tb in bars:
						_pb(f, u0, u1, 0.16, 0.34, tb, tb + 0.1, frame)
						rows.append([r0, tb])
						r0 = tb + 0.1
					rows.append([r0, head - 0.08])
					for k in 4:
						var u := u0 + k * (u1 - u0) / 3.0
						_pb(f, u - 0.045, u + 0.045, 0.16, 0.34, sill, head, frame)
					for k in 3:
						for r in rows:
							_pb(f, u0 + k * (u1 - u0) / 3.0 + 0.045, u0 + (k + 1) * (u1 - u0) / 3.0 - 0.045, 0.24, 0.27, r[0], r[1], "window_clear", true)
					_pb(f, u0 - 0.1, u1 + 0.1, -0.2, 0.0, head, head + 0.3, stone)
					_pb(f, u0 - 0.1, u1 + 0.1, -0.2, -0.02, head + 0.3, head + 0.34, "snow")
				"entry":
					_entrance(f, frame, stone)
				"service":
					# 员工/送货小门：灰色钢门，门头一块小雨棚
					_pb(f, u0 - 0.06, u0, 0.1, 0.35, 0, head, "st_door_grey")
					_pb(f, u1, u1 + 0.06, 0.1, 0.35, 0, head, "st_door_grey")
					var d := Door.new()
					d.position = p(u0, -(b - 0.22))
					d.setup(1.0, 2.15, host._mat("st_door_grey"), host._mat("rr_chrome"), false)
					_add(d)
					_pb(f, u0 - 0.3, u1 + 0.3, -0.6, -0.05, head + 0.25, head + 0.33, "steel_dark")
					_pb(f, u0 - 0.3, u1 + 0.3, -0.6, -0.05, head + 0.33, head + 0.39, "snow")
				"dock":
					# 卸货口：卷帘门放下来了，两边橡胶防撞块
					_pb(f, u0, u1, 0.1, 0.18, 0.0, head, "steel", true)
					for k in 21:
						_pb(f, u0, u1, 0.07, 0.1, 0.05 + k * 0.16, 0.09 + k * 0.16, "steel_dark")
					_pb(f, u0 - 0.15, u1 + 0.15, -0.05, 0.4, head, head + 0.5, "steel_dark")
					for e in [u0 + 0.3, u1 - 0.3]:
						_pb(f, e - 0.15, e + 0.15, -0.3, -0.05, 0.2, 0.9, "appliance_dark")
		# 檐口（一楼顶上挑出来的那道线脚），上面积雪
		_pb(f, -L / 2 - 0.3, L / 2 + 0.3, -0.38, 0.2, H - 0.5, H - 0.18, tk)
		_pb(f, -L / 2 - 0.28, L / 2 + 0.28, -0.22, 0.0, H - 0.7, H - 0.5, tk)
		_pb(f, -L / 2 - 0.3, L / 2 + 0.3, -0.38, 0.12, H - 0.18, H - 0.12, "snow")
	# 裙房屋面：塔楼外面一圈平屋顶（防水层上铺砾石），上面积雪
	var ta: float = SIZES[0].x / 2
	var tb: float = SIZES[0].y / 2
	var ia := a - 0.45
	var ib := b - 0.45
	for r in [[-ia, ia, tb, ib], [-ia, ia, -ib, -tb], [-ia, -ta, -tb, tb], [ta, ia, -tb, tb]]:
		bx(r[0], r[1], r[2], r[3], H - 0.4, H - 0.12, "roof_gravel", true)
		bx(r[0] + 0.02, r[1] - 0.02, r[2] + 0.02, r[3] - 0.02, H - 0.12, H - 0.03, "snow")

## 正门：中间一樘旋转门，两边各一扇平开门（消防要求）和一块落地玻璃，上面一排气窗；
## 外面是挑出来的石材门套，门楣上刻楼名，再外面是金属雨棚
func _entrance(f: Array, frame: String, stone: String):
	var b: float = POD.y / 2
	var R := DRUM
	var cz := b - 0.2
	# 旋转门的圆筒外罩：左右两段弧形玻璃（能打碎）+ 上下弧形框
	for side in [0.0, PI]:
		var segs := 8
		for k in segs:
			var t0: float = side - deg_to_rad(46) + k * deg_to_rad(92) / segs
			var t1: float = t0 + deg_to_rad(92) / segs
			var tm: float = (t0 + t1) * 0.5
			var chord: float = 2.0 * R * sin((t1 - t0) * 0.5)
			var c: Vector2 = Vector2(cos(tm), sin(tm)) * (R + 0.03)
			for part in [[2.1, 0.02, 1.22, "window_clear"], [0.1, 0.06, 0.08, frame], [0.12, 0.06, 2.3, frame]]:
				var mi: MeshInstance3D = host._box(Vector3(chord + 0.01, part[0], part[1]), p(c.x, cz + c.y, part[2]), part[3], part[3] == "window_clear")
				mi.rotation.y = -(tm + PI / 2)
		for e in [-1.0, 1.0]:
			var t: float = side + e * deg_to_rad(46)
			block(cos(t) * (R + 0.03), cz + sin(t) * (R + 0.03), 1.2, 0.07, 0.07, 2.4, frame, true)
	# 顶上的圆盖（里面藏着转轴的轴承），地上一圈圆形踏垫
	kit.begin(p(0, cz), 0)
	kit.cyl(R + 0.08, R + 0.08, 0.36, Vector3(0, 2.52, 0), frame, 36)
	kit.cyl(R + 0.12, R + 0.12, 0.05, Vector3(0, 2.72, 0), frame, 36)
	kit.cyl(R + 0.03, R + 0.03, 0.012, Vector3(0, 0.006, 0), "steel_dark", 36)
	kit.cyl(R - 0.08, R - 0.08, 0.014, Vector3(0, 0.008, 0), "fabric_green", 36)
	kit.collide(Vector3(2 * R + 0.2, 0.36, 2 * R + 0.2), Vector3(0, 2.52, 0))
	# 竖框、门头横档
	for u in [-3.54, -2.61, -1.44, 1.44, 2.61, 3.54]:
		_pb(f, u - 0.06, u + 0.06, 0.12, 0.32, 0, 4.6, frame, true)
	_pb(f, -3.6, 3.6, 0.1, 0.34, 2.38, 2.5, frame, true)
	for e in [-1.0, 1.0]:
		var lo: float = minf(e * 2.67, e * 3.48)
		var hi: float = maxf(e * 2.67, e * 3.48)
		# 落地玻璃：能打碎，打碎了从这里进去；底框不挡人
		_pb(f, lo, hi, 0.2, 0.23, 0.1, 2.38, "window_clear", true)
		_pb(f, lo, hi, 0.14, 0.3, 0, 0.1, frame)
		# 平开门：正常的楼能开；旋转门卡死的楼，旁边这两扇门被铁链锁死了
		if jammed:
			var d0: float = minf(e * 1.5, e * 2.55)
			var d1: float = maxf(e * 1.5, e * 2.55)
			_pb(f, d0, d1, 0.19, 0.25, 0, 2.36, frame, true)
			_pb(f, d0 + 0.1, d1 - 0.1, 0.18, 0.26, 0.35, 2.2, "of_glass")
			# 推杆上缠了好几圈铁链，挂一把挂锁
			_pb(f, minf(e * 1.56, e * 2.3), maxf(e * 1.56, e * 2.3), 0.26, 0.29, 1.0, 1.05, lob.metal)
			for k in 7:
				var cu: float = e * (1.62 + k * 0.035)
				_pb(f, cu - 0.02, cu + 0.02, 0.28 + (k % 2) * 0.015, 0.31 + (k % 2) * 0.015, 0.92 + (k % 3) * 0.06, 1.15 - (k % 2) * 0.05, "steel")
			_pb(f, e * 1.56 - 0.04, e * 1.56 + 0.04, 0.31, 0.34, 0.82, 0.92, "lob_brass")
		else:
			var d := Door.new()
			d.position = p(e * 2.55, b - 0.22)
			d.rotation.y = PI if e > 0 else 0.0
			d.setup(1.05, 2.36, host._mat(frame), host._mat(lob.metal), false)
			_add(d)
			if e < 0: front_door = d
			var gl := MeshInstance3D.new()
			var gm := BoxMesh.new()
			gm.size = Vector3(0.79, 1.72, 0.07)
			gl.mesh = gm
			gl.position = Vector3(0.525, 1.32, 0)
			gl.material_override = host._mat("of_glass")
			d._body.add_child(gl)
	# 气窗
	for seg in [[-3.48, -2.67], [-2.55, -1.5], [-1.38, 1.38], [1.5, 2.55], [2.67, 3.48]]:
		_pb(f, seg[0], seg[1], 0.2, 0.23, 2.5, 4.54, "window_clear", true)
	_pb(f, -3.6, 3.6, 0.12, 0.32, 4.54, 4.6, frame, true)
	# 门头上面一整片高窗（一直到窗头），竖梃每 1.2 米一根，中间一道横档
	for k in 7:
		var u := -3.6 + k * 1.2
		_pb(f, u - 0.05, u + 0.05, 0.14, 0.32, 4.6, WH, frame, true)
	_pb(f, -3.6, 3.6, 0.14, 0.32, 6.6, 6.7, frame)
	_pb(f, -3.6, 3.6, 0.14, 0.32, WH - 0.08, WH, frame)
	for k in 6:
		for r in [[4.6, 6.6], [6.7, WH - 0.08]]:
			_pb(f, -3.6 + k * 1.2 + 0.05, -3.6 + (k + 1) * 1.2 - 0.05, 0.22, 0.25, r[0], r[1], "window_clear", true)
	# 石材门套和门楣
	for e in [-1.0, 1.0]:
		_pb(f, minf(e * 3.6, e * 4.2), maxf(e * 3.6, e * 4.2), -0.32, -0.05, 0, WH + 0.7, stone, true)
		_pb(f, minf(e * 3.59, e * 4.21), maxf(e * 3.59, e * 4.21), -0.38, -0.05, 0, 0.95, "lob_granite_black")
	_pb(f, -4.2, 4.2, -0.32, -0.05, WH, WH + 0.7, stone, true)
	_pb(f, -4.26, 4.26, -0.4, -0.05, WH + 0.7, WH + 0.82, stone)
	_pb(f, -4.26, 4.26, -0.4, -0.08, WH + 0.82, WH + 0.87, "snow")
	text(p(0, b + 0.33, WH + 0.35), "N O R T H     %02d" % number, 0.36, 0.0, Color("c9a35c") if style != 3 else Color("d8d8d8"), "deco")
	# 雨棚（金属挑檐，两根柱子，底下一排灯，正面一块铜字招牌），上面积雪
	_pb(f, -4.8, 4.8, -3.4, -0.05, 4.75, 5.07, "steel_dark", true)
	_pb(f, -4.82, 4.82, -3.44, -0.05, 5.07, 5.17, "snow", true)
	_pb(f, -4.8, 4.8, -3.44, -3.36, 4.65, 5.15, frame)
	text(p(0, b + 3.45, 4.9), "N O R T H   %02d" % number, 0.2, 0.0, Color("e2c88c"), "deco")
	for e in [-1.0, 1.0]:
		_pb(f, e * 4.4 - 0.12, e * 4.4 + 0.12, -3.2, -2.96, 0, 4.75, "steel_dark", true)
		_pb(f, e * 4.4 - 0.22, e * 4.4 + 0.22, -3.3, -2.86, 0, 0.32, "lob_granite_black")
	for k in 6:
		_pb(f, -3.75 + k * 1.5 - 0.15, -3.75 + k * 1.5 + 0.15, -1.9, -1.6, 4.72, 4.75, "lob_glow")
	var lamp := OmniLight3D.new()
	lamp.position = p(0, b + 1.8, 4.2)
	lamp.light_color = Color("ffd9a6")
	lamp.light_energy = 2.2
	lamp.omni_range = 7.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 40
	lamp.distance_fade_length = 10
	_add(lamp)
	# 门外的踏垫被雪盖了一半
	bx(-3.4, 3.4, b + 1.0, b + 3.0, 0, 0.02, "fabric_green")
	bx(-3.8, 0.8, b + 2.0, b + 3.2, 0, 0.05, "snow")

func _lobby_shell():
	var a: float = POD.x / 2
	var b: float = POD.y / 2
	var slabs := _slabs(a, b)
	for k in slabs.size():
		var r: Array = slabs[k]
		block(r[0], r[1], -0.106, r[2], r[3], 0.212, "st_concrete" if k == 1 else lob.floor, true)
		# 天花底面正好在 LOBBY_H - 0.26（各种大堂布置里的 y0），贴顶的灯片才不会埋进天花里闪
		block(r[0], r[1], LOBBY_H - 0.26 + 0.0365, r[2], r[3], 0.073, "of_ceiling" if k == 1 else lob.wall)
	_core(LOBBY_H, lob.dado, lob.metal, 1, true)
	_podium()
	# 大堂（含核心筒两侧的翼厅）和后勤区之间的墙，顺着核心筒后墙那条线，两边各开一扇员工门
	var wz := WZ - 0.1
	for s in [-1, 1]:
		var L := a - 0.45 - CX
		_cw(s * CX, wz, s * (a - 0.45), wz, 0, LOBBY_H, "st_wall", 0.2, [[1.3, 2.3, 2.15]] if s > 0 else [[L - 2.3, L - 1.3, 2.15]])
		var x0 := minf(s * CX, s * (a - 0.45))
		var x1 := maxf(s * CX, s * (a - 0.45))
		var gap0: float = minf(s * (CX + 1.3), s * (CX + 2.3))
		var gap1: float = maxf(s * (CX + 1.3), s * (CX + 2.3))
		for seg in [[x0, gap0], [gap1, x1]]:
			bx(seg[0], seg[1], WZ, WZ + 0.03, 0, 2.6, lob.dado)
			bx(seg[0], seg[1], WZ, WZ + 0.02, 2.6, LOBBY_H - 0.2, lob.wall)
			bx(seg[0], seg[1], WZ - 0.01, WZ + 0.05, 2.58, 2.66, lob.metal)
			bx(seg[0], seg[1], WZ - 0.01, WZ + 0.05, 0, 0.14, lob.band)
		bx(gap0, gap1, WZ, WZ + 0.03, 2.15, 2.6, lob.dado)
		bx(gap0, gap1, WZ, WZ + 0.02, 2.6, LOBBY_H - 0.2, lob.wall)
		_jamb(s * (CX + 1.8), wz, true, 1.0, 2.15, lob.metal, 0.28)
		var d := Door.new()
		d.position = p(s * (CX + 1.3), wz)
		d.rotation.y = PI if s < 0 else 0.0
		d.setup(1.0, 2.12, host._mat("lob_wood"), host._mat(lob.metal), false)
		_add(d)
		text(p(s * (CX + 1.8), WZ + 0.04, 2.38), "EMPLOYEES  ONLY", 0.07, 0.0, Color("e6dcc4"))
		# 檐口线脚
		bx(x0, x1, WZ, WZ + 0.3, LOBBY_H - 0.55, LOBBY_H - 0.22, lob.wall)
		bx(minf(s * (a - 0.45), s * (a - 0.75)), maxf(s * (a - 0.45), s * (a - 0.75)), WZ, b - 0.45, LOBBY_H - 0.55, LOBBY_H - 0.22, lob.wall)
		bx(minf(s * 7.72, s * 8.0), maxf(s * 7.72, s * 8.0), WZ, CZ1, LOBBY_H - 0.55, LOBBY_H - 0.22, lob.wall)
	bx(-a + 0.45, a - 0.45, b - 0.75, b - 0.45, LOBBY_H - 0.55, LOBBY_H - 0.22, lob.wall)
	bx(-7.72, 7.72, CZ1, CZ1 + 0.3, LOBBY_H - 0.55, LOBBY_H - 0.22, lob.wall)

## 翼厅（核心筒两侧）：靠核心筒墙一排投币电话、饮水器，靠外墙长椅和盆栽，顶上吊灯
func _wing(s: float):
	var a: float = POD.x / 2
	var x := s * 7.72
	if s < 0:
		_directory(x)
	else:
		_phones(x, s)
	# 饮水器
	kit.begin(p(x, -9.9), s * PI / 2)
	kit.part(Vector3(0.45, 0.25, 0.35), Vector3(0, 0.85, 0.18), "steel", 0.03)
	kit.part(Vector3(0.38, 0.03, 0.28), Vector3(0, 0.985, 0.18), "rr_chrome", 0.01)
	kit.part(Vector3(0.3, 0.6, 0.1), Vector3(0, 0.42, 0.05), "steel", 0.02)
	kit.collide(Vector3(0.45, 1.0, 0.35), Vector3(0, 0.5, 0.18))
	_bench(s * (a - 1.3), -7.7, -s * PI / 2, 2.4)
	_plant(s * (a - 1.3), -5.2)
	_plant(s * (a - 1.3), -10.3)
	# 吊灯：铜罩乳白玻璃灯笼
	var y0 := LOBBY_H - 0.26
	for zc in [-6.0, -9.4]:
		var cx := s * 12.0
		kit.begin(p(cx, zc), 0)
		kit.cyl(0.015, 0.015, 3.6, Vector3(0, y0 - 1.8, 0), lob.metal, 6)
		kit.cyl(0.32, 0.22, 0.55, Vector3(0, y0 - 3.9, 0), "lamp_opal", 20)
		kit.cyl(0.36, 0.36, 0.05, Vector3(0, y0 - 3.6, 0), lob.metal, 20)
		kit.cyl(0.08, 0.24, 0.08, Vector3(0, y0 - 4.2, 0), lob.metal, 20)
		kit.no_shadow()
		_lobby_light(cx, zc, y0 - 4.3, 1.8, 9.0)

## 右翼厅：核心筒侧墙上三部投币电话
func _phones(x: float, s: float):
	text(p(x + s * 0.02, -6.7, 2.45), "TELEPHONES", 0.09, s * PI / 2, Color("e6dcc4"))
	for k in 3:
		var zc := -5.6 - k * 1.1
		kit.begin(p(x, zc), s * PI / 2)
		kit.part(Vector3(0.32, 0.56, 0.18), Vector3(0, 1.38, 0.09), "steel", 0.01)
		kit.part(Vector3(0.12, 0.14, 0.012), Vector3(0.05, 1.42, 0.185), "steel_dark", 0.0)
		kit.part(Vector3(0.06, 0.24, 0.07), Vector3(-0.11, 1.42, 0.2), "appliance_dark", 0.02)
		kit.part(Vector3(0.2, 0.06, 0.012), Vector3(0, 1.6, 0.185), "trim_cream", 0.0)
		kit.part(Vector3(0.012, 0.5, 0.012), Vector3(-0.11, 1.05, 0.2), "appliance_dark", 0.0)
		kit.part(Vector3(0.6, 0.03, 0.28), Vector3(0, 0.98, 0.14), "lob_wood", 0.006)
		kit.part(Vector3(0.18, 0.3, 0.05), Vector3(0, 0.75, 0.04), "appliance_dark", 0.01)
		for e in [-1.0, 1.0]:
			kit.part(Vector3(0.03, 1.1, 0.45), Vector3(e * 0.52, 1.35, 0.22), "lob_wood", 0.006)
		kit.collide(Vector3(1.1, 1.0, 0.45), Vector3(0, 1.3, 0.22))

## 左翼厅：核心筒侧墙上的租户索引牌。金属框黑绒字母板，白色塑料字母，按租户名字母顺序排，后面是房间号（租户名都是编的通用名字）
func _directory(x: float):
	var z0 := -7.7
	var z1 := -5.7
	var zc := (z0 + z1) * 0.5
	var yaw := -PI / 2
	bx(x - 0.06, x, z0, z1, 0.55, 3.25, lob.metal)
	bx(x - 0.075, x - 0.06, z0 + 0.07, z1 - 0.07, 0.62, 3.18, "appliance_dark")
	for k in 2:
		bx(x - 0.1, x - 0.06, z0, z1, [0.55, 3.21][k], [0.59, 3.25][k], lob.metal)
	text(p(x - 0.08, zc, 3.02), "N O R T H   %02d" % number, 0.075, yaw, Color("f2f0ea"), "deco")
	text(p(x - 0.08, zc, 2.9), "BUILDING DIRECTORY", 0.04, yaw, Color("f2f0ea"))
	# 字母板上的塑料字母是等宽的：用等宽字体，租户名和房间号之间用点补齐，一行一样长
	var rows := _tenants()
	var W := 34
	var txt := ""
	for r in rows:
		var nm: String = r[0].substr(0, W - 6)
		txt += nm + " " + ".".repeat(W - 6 - nm.length()) + " " + r[1].lpad(4) + "\n"
	var lab := text(p(x - 0.08, zc, 1.7), txt, 0.04, yaw, Color("f2f0ea"), "mono")
	lab.font_size = 32
	lab.line_spacing = 6.0
	# 板子 1.8 米宽、2.2 米高，按行数和字数挑字号（等宽字体字宽约 0.6 倍字号）
	var px_w: float = 1.8 / (W * 32.0 * 0.6)
	var px_h: float = 2.2 / (maxf(rows.size(), 1) * (32.0 * 1.18 + 6.0))
	lab.pixel_size = minf(px_w, px_h)
	# 板子上方一盏小射灯
	bx(x - 0.3, x, zc - 0.05, zc + 0.05, 3.42, 3.47, lob.metal)

## 铜吊灯：吊杆、两圈灯臂、烛台灯罩
func _chandelier(x: float, z: float, drop := 1.7):
	var top := LOBBY_H - 0.26
	var hy := top - drop
	kit.begin(p(x, z), 0)
	kit.cyl(0.14, 0.14, 0.06, Vector3(0, top - 0.03, 0), lob.metal, 16)
	kit.cyl(0.018, 0.018, drop - 0.3, Vector3(0, top - (drop - 0.3) * 0.5, 0), lob.metal, 8)
	kit.cyl(0.12, 0.05, 0.5, Vector3(0, hy + 0.1, 0), lob.metal, 14)
	kit.cyl(0.05, 0.1, 0.2, Vector3(0, hy - 0.25, 0), lob.metal, 14)
	for ring in [[0.75, 12, 0.0], [0.45, 8, 0.38]]:
		var rr: float = ring[0]
		var cnt: int = ring[1]
		var up: float = ring[2]
		kit.cyl(rr, rr, 0.04, Vector3(0, hy + up, 0), lob.metal, 28)
		for k in cnt:
			var t: float = k * TAU / cnt
			var q := Vector3(cos(t) * rr, hy + up, sin(t) * rr)
			kit.cyl(0.035, 0.03, 0.06, q + Vector3(0, 0.05, 0), lob.metal, 8)
			kit.cyl(0.07, 0.1, 0.16, q + Vector3(0, 0.16, 0), "shade_cream", 12)
	kit.no_shadow()

## 一根柱子：圆的或方的，石材柱身，柱础和柱头
func _column(x: float, z: float, round: bool, w: float, body: String):
	if round:
		kit.begin(p(x, z), 0)
		kit.cyl(w * 0.5, w * 0.5, LOBBY_H, Vector3(0, LOBBY_H * 0.5, 0), body, 24)
		kit.cyl(w * 0.62, w * 0.66, 0.35, Vector3(0, 0.175, 0), lob.band, 24)
		kit.cyl(w * 0.7, w * 0.56, 0.4, Vector3(0, LOBBY_H - 0.45, 0), lob.metal, 24)
		kit.collide(Vector3(w, LOBBY_H, w), Vector3(0, LOBBY_H * 0.5, 0))
	else:
		block(x, z, LOBBY_H * 0.5, w, w, LOBBY_H, body, true)
		block(x, z, 0.18, w + 0.12, w + 0.12, 0.36, lob.band)
		block(x, z, LOBBY_H - 0.5, w + 0.16, w + 0.16, 0.3, lob.metal)
		block(x, z, 2.6, w + 0.04, w + 0.04, 0.06, lob.metal)

func _lobby():
	var a: float = POD.x / 2
	var b: float = POD.y / 2
	var fz := CZ1 + 0.02
	# ---- 地面镶边、门口到电梯的走道线、中间的圆形拼花
	# 每一层嵌石高度错开几毫米，互相不叠在同一平面上
	var e := 0.006
	for r in [[-a + 0.9, a - 0.9, b - 1.3, b - 0.9], [-a + 0.9, a - 0.9, CZ1 + 0.9, CZ1 + 1.3], [-a + 0.9, -a + 1.3, CZ1 + 1.3, b - 1.3], [a - 1.3, a - 0.9, CZ1 + 1.3, b - 1.3]]:
		bx(r[0], r[1], r[2], r[3], 0, e, lob.band)
	var mz := (CZ1 + b) * 0.5 + 1.0
	if lv != 1:
		for s in [-1.0, 1.0]:
			# 走道线在拼花那里断开
			var cut := sqrt(2.0 * 2.0 - 1.72 * 1.72)
			bx(s * 1.6 - 0.12, s * 1.6 + 0.12, CZ1 + 1.3, mz - cut, 0, e, lob.band)
			bx(s * 1.6 - 0.12, s * 1.6 + 0.12, mz + cut, b - 1.3, 0, e, lob.band)
	kit.begin(p(0, mz), 0)
	kit.cyl(2.0, 2.0, 0.01, Vector3(0, 0.005, 0), lob.band, 48)
	kit.cyl(1.75, 1.75, 0.014, Vector3(0, 0.007, 0), lob.floor if lv != 1 else "lob_marble_white", 48)
	kit.cyl(0.7, 0.7, 0.022, Vector3(0, 0.011, 0), lob.band, 28)
	for k in 8:
		kit.part(Vector3(0.08, 0.018, 1.0), Vector3(cos(k * PI / 4) * 1.2, 0.009, sin(k * PI / 4) * 1.2), lob.band, 0.0, Vector3(0, -k * PI / 4 + PI / 2, 0))
	# ---- 电梯厅墙面：三部电梯的门套和楼层指示器，中间大电梯门头上面一整条墙板，楼名
	for i in LIFTS.size():
		var cx: float = LIFTS[i][0]
		var o: float = LIFTS[i][1] - 0.18
		bx(cx + o, cx + o + 0.16, fz, fz + 0.08, 0, 3.0, lob.metal)
		bx(cx - o - 0.16, cx - o, fz, fz + 0.08, 0, 3.0, lob.metal)
		bx(cx - o - 0.16, cx + o + 0.16, fz, fz + 0.08, 2.84, 3.0, lob.metal)
		if i != 2:
			# 小电梯门套上面一条金属带托着指示器
			bx(cx - 0.45, cx + 0.45, fz + 0.03, fz + 0.06, 3.0, 3.6, lob.metal)
		if lv == 2:
			bx(cx - 0.5, cx + 0.5, fz + 0.06, fz + 0.08, 3.2, 3.55, "appliance_dark")
			_halls[i].append(text(p(cx, fz + 0.09, 3.37), "L", 0.22, 0.0, Color("ff9a3a")))
		else:
			# 半圆形指针式楼层指示器
			var r := 0.42 if i == 2 else 0.32
			kit.begin(p(cx, fz + 0.08, 3.25), 0)
			kit.cyl(r, r, 0.03, Vector3.ZERO, "trim_cream", 28, Vector3(PI / 2, 0, 0))
			kit.part(Vector3(0.015, r * 0.86, 0.01), Vector3(-r * 0.29, r * 0.4, 0.02), "appliance_dark", 0.0, Vector3(0, 0, 0.5))
			for k in 7:
				var t := PI * (0.1 + 0.8 * k / 6.0)
				block(cx + cos(t) * r * 0.81, fz + 0.1, 3.25 + sin(t) * r * 0.81, 0.03, 0.01, 0.03, "appliance_dark")
	bx(-1.63, 1.63, fz, fz + 0.03, 3.0, LOBBY_H - 0.2, lob.wall)
	bx(-1.4, 1.4, fz + 0.03, fz + 0.06, 3.0, 3.8, lob.metal)
	text(p(0, fz + 0.04, 4.7), "N O R T H     %02d" % number, 0.4, 0.0, Color("caa45e") if lob.metal != "lob_steel" else Color("dcdcdc"), "deco")
	# 铜邮筒和玻璃邮件槽（从顶层一路通下来）
	bx(3.93, 4.07, fz, fz + 0.1, 1.5, LOBBY_H - 0.2, lob.metal)
	bx(3.95, 4.05, fz + 0.1, fz + 0.12, 1.55, LOBBY_H - 0.25, "of_glass")
	bx(3.72, 4.28, fz, fz + 0.24, 0.95, 1.52, lob.metal)
	bx(3.75, 4.25, fz + 0.24, fz + 0.25, 1.3, 1.36, "appliance_dark")
	text(p(4.0, fz + 0.255, 1.15), "U.S. MAIL", 0.06, 0.0, Color("efe0b8"))
	text(p(4.0, fz + 0.255, 1.42), "LETTERS", 0.035, 0.0, Color("efe0b8"))
	# ---- 每套大堂各自的布置
	match lv:
		0: _lobby_classic(a, b)
		1: _lobby_deco(a, b)
		2: _lobby_modern(a, b)
		3: _lobby_bank(a, b)
	# 门里的踏垫、两个铜垃圾桶
	bx(-3.4, 3.4, b - 4.0, b - 1.6, 0, 0.012, "fabric_green")
	for s in [-1.0, 1.0]:
		kit.begin(p(s * 4.4, b - 1.2), 0)
		kit.cyl(0.18, 0.2, 0.62, Vector3(0, 0.31, 0), lob.metal, 16)
		kit.cyl(0.19, 0.19, 0.03, Vector3(0, 0.63, 0), "appliance_dark", 16)
		kit.collide(Vector3(0.4, 0.64, 0.4), Vector3(0, 0.32, 0))
	_wing(-1.0)
	_wing(1.0)
	_back_of_house(a, b)

## 服务台：正面石材加金属线条，台面深色石材，里面一圈办公桌面，两台终端、两把椅子、电话、登记簿
func _desk(x: float, z: float, yaw: float, w: float, front: String):
	kit.begin(p(x, z), yaw)
	kit.part(Vector3(w, 1.08, 0.12), Vector3(0, 0.54, 0.34), front, 0.01)
	kit.part(Vector3(w + 0.1, 0.06, 0.7), Vector3(0, 1.11, 0.12), lob.band, 0.01)
	kit.part(Vector3(w, 0.04, 0.02), Vector3(0, 0.95, 0.41), lob.metal, 0.004)
	kit.part(Vector3(w, 0.12, 0.13), Vector3(0, 0.06, 0.35), lob.band, 0.004)
	kit.part(Vector3(w - 0.1, 0.04, 0.6), Vector3(0, 0.74, 0.0), "lob_wood", 0.01)
	for s in [-1.0, 1.0]:
		kit.part(Vector3(0.1, 1.08, 0.75), Vector3(s * (w * 0.5 - 0.05), 0.54, 0.0), front, 0.01)
	kit.collide(Vector3(w + 0.1, 1.14, 0.8), Vector3(0, 0.57, 0.08))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	for k in [-1.0, 1.0]:
		var c: Vector3 = Vector3(x, 0, z) + right * (k * w * 0.25)
		_crt(c.x - fwd.x * 0.05, c.z - fwd.z * 0.05, 0.76, yaw + PI, "of_screen_green", false)
		var ch: Vector3 = c - fwd * 0.75
		kit.office_chair(p(ch.x, ch.z), yaw + rng.randf_range(-0.4, 0.4), "leather")
	var bk: Vector3 = Vector3(x, 0, z) + fwd * 0.2 + right * 0.3
	var book: MeshInstance3D = block(bk.x, bk.z, 1.15, 0.42, 0.3, 0.03, "of_paper")
	book.rotation.y = yaw
	var ph: Vector3 = Vector3(x, 0, z) - right * (w * 0.35)
	kit.begin(p(ph.x, ph.z, 0.76), yaw)
	kit.part(Vector3(0.2, 0.06, 0.22), Vector3(0, 0.03, 0), "appliance_dark", 0.015)
	kit.part(Vector3(0.21, 0.045, 0.06), Vector3(0, 0.08, -0.05), "appliance_dark", 0.02)

func _bench(x: float, z: float, yaw: float, w := 2.4, seat := "lob_wood"):
	kit.begin(p(x, z), yaw)
	kit.part(Vector3(w, 0.08, 0.46), Vector3(0, 0.44, 0), seat, 0.01)
	for s in [-1.0, 1.0]:
		kit.part(Vector3(0.12, 0.42, 0.42), Vector3(s * (w * 0.5 - 0.15), 0.21, 0), lob.metal, 0.01)
	kit.collide(Vector3(w, 0.48, 0.46), Vector3(0, 0.24, 0))

func _lobby_classic(a: float, b: float):
	for s in [-1.0, 1.0]:
		for zc in [2.52, 9.12, 15.72]:
			_column(s * 7.0, zc, true, 0.95, lob.dado)
		_bench(s * (a - 1.3), 7.1, -s * PI / 2, 2.6)
		_plant(s * (a - 1.3), 4.75)
		_plant(s * (a - 1.3), 9.5)
	_desk(0, 2.6, 0, 4.2, lob.dado)
	# 藻井：纵向主梁 + 横向次梁
	var y0 := LOBBY_H - 0.26
	for x in [-7.0, 0.0, 7.0]:
		bx(x - 0.24, x + 0.24, CZ1, b - 0.45, y0 - 0.55, y0, lob.wall)
		bx(x - 0.28, x + 0.28, CZ1, b - 0.45, y0 - 0.6, y0 - 0.55, lob.metal)
	for x in [-12.0, 12.0]:
		bx(x - 0.24, x + 0.24, WZ, b - 0.45, y0 - 0.55, y0, lob.wall)
		bx(x - 0.28, x + 0.28, WZ, b - 0.45, y0 - 0.6, y0 - 0.55, lob.metal)
	var zz := CZ1 + 0.3 - 3.3 * 2
	while zz < b - 0.5:
		if zz > CZ1 + 0.2:
			bx(-a + 0.45, a - 0.45, zz - 0.2, zz + 0.2, y0 - 0.45, y0, lob.wall)
		elif zz > WZ + 0.2:
			for s in [-1.0, 1.0]:
				bx(minf(s * 7.72, s * (a - 0.45)), maxf(s * 7.72, s * (a - 0.45)), zz - 0.2, zz + 0.2, y0 - 0.45, y0, lob.wall)
		zz += 3.3
	for zc in [-0.8, 5.8, 12.4, 19.0]:
		_chandelier(-3.5, zc, 3.6)
		_chandelier(3.5, zc, 3.6)
		_lobby_light(0, zc, LOBBY_H - 4.5, 3.4, 13.0)
	for s in [-1.0, 1.0]:
		for zc in [4.2, 14.0]:
			_chandelier(s * 12.0, zc, 3.0)
			_lobby_light(s * 12.0, zc, LOBBY_H - 3.9, 2.2, 10.0)

func _lobby_deco(a: float, b: float):
	# 跌级天花：外圈低一截，中间抬高，交接处一圈暖光灯槽
	var y0 := LOBBY_H - 0.26
	var inset := 3.0
	for r in [[-a + 0.45, a - 0.45, b - 0.45 - inset, b - 0.45], [-a + 0.45, a - 0.45, CZ1, CZ1 + inset], [-a + 0.45, -a + 0.45 + inset, CZ1 + inset, b - 0.45 - inset], [a - 0.45 - inset, a - 0.45, CZ1 + inset, b - 0.45 - inset]]:
		bx(r[0], r[1], r[2], r[3], y0 - 0.9, y0, lob.wall)
	for s in [-1.0, 1.0]:
		bx(minf(s * 7.72, s * (a - 0.45)), maxf(s * 7.72, s * (a - 0.45)), WZ, CZ1, y0 - 0.9, y0, lob.wall)
	for r in [[-a + 0.45 + inset, a - 0.45 - inset, b - 0.5 - inset, b - 0.45 - inset], [-a + 0.45 + inset, a - 0.45 - inset, CZ1 + inset, CZ1 + inset + 0.05], [-a + 0.45 + inset, -a + 0.5 + inset, CZ1 + inset, b - 0.45 - inset], [a - 0.5 - inset, a - 0.45 - inset, CZ1 + inset, b - 0.45 - inset]]:
		bx(r[0], r[1], r[2], r[3], y0 - 1.0, y0 - 0.88, "lob_glow")
	# 电梯厅墙上部：竖向铜条和一排彩色石材拼的跌级图案
	for k in 9:
		var x := -6.4 + k * 1.6
		if absf(x) < 1.8: continue
		bx(x - 0.04, x + 0.04, CZ1 + 0.02, CZ1 + 0.08, 3.9, y0 - 1.0, lob.metal)
	for k in 8:
		var x := -5.6 + k * 1.6
		if absf(x) < 1.8 or absf(x - 4.0) < 0.7: continue
		var hgt := 0.8 + (k % 4 if k < 4 else 7 - k) * 0.35
		bx(x - 0.55, x + 0.55, CZ1 + 0.02, CZ1 + 0.05, 3.95, 3.95 + hgt, ["tw_terracotta", "lob_marble_green", "lob_brass", "lob_marble_red"][k % 4])
	# 雪花石膏碗形吊灯
	for s in [-1.0, 0.0, 1.0]:
		for zc in [3.5, 12.0]:
			var x: float = s * 8.5
			kit.begin(p(x, zc), 0)
			var hb := y0 - 4.1
			kit.cyl(0.02, 0.02, 3.2, Vector3(0, y0 - 1.0 - 1.6, 0), lob.metal, 6)
			kit.cyl(0.8, 0.34, 0.36, Vector3(0, hb, 0), "lamp_opal", 28)
			kit.cyl(0.82, 0.82, 0.04, Vector3(0, hb + 0.18, 0), lob.metal, 28)
			for q in 4:
				var t := q * PI / 2
				kit.part(Vector3(0.025, 0.85, 0.025), Vector3(cos(t) * 0.48, hb + 0.55, sin(t) * 0.48), lob.metal, 0.0, Vector3(sin(t) * 0.6, 0, -cos(t) * 0.6))
			kit.no_shadow()
			_lobby_light(x, zc, hb - 0.3, 3.0, 12.0)
	# 保安台在一侧，报刊亭在另一侧
	_desk(-a + 3.0, 11.67, PI / 2, 3.6, lob.dado)
	block(-a + 0.52, 11.67, 1.7, 0.04, 1.3, 0.5, "appliance_dark")
	text(p(-a + 0.55, 11.67, 1.7), "SECURITY", 0.12, PI / 2, Color("e4d4a8"))
	_newsstand(a - 2.6, 11.67)
	for zc in [2.33, 16.33]:
		_bench(-a + 1.3, zc, PI / 2, 2.6, "leather")
	_plant(a - 1.3, 2.33)
	_plant(a - 1.3, 16.33)

## 报刊亭：木柜台、杂志架、报纸堆、头顶招牌
func _newsstand(x: float, z: float):
	kit.begin(p(x, z), -PI / 2)
	kit.part(Vector3(3.0, 1.0, 0.7), Vector3(0, 0.5, 0.4), "lob_wood", 0.01)
	kit.part(Vector3(3.1, 0.05, 0.8), Vector3(0, 1.02, 0.4), lob.band, 0.01)
	kit.part(Vector3(3.0, 2.5, 0.1), Vector3(0, 1.25, -0.6), "lob_wood", 0.01)
	for s in [-1.0, 1.0]:
		kit.part(Vector3(0.1, 2.5, 1.3), Vector3(s * 1.5, 1.25, -0.05), "lob_wood", 0.01)
	kit.part(Vector3(3.2, 0.4, 1.5), Vector3(0, 2.7, -0.05), "appliance_dark", 0.01)
	kit.collide(Vector3(3.2, 1.05, 0.8), Vector3(0, 0.52, 0.4))
	kit.collide(Vector3(3.2, 2.5, 0.12), Vector3(0, 1.25, -0.6))
	for r in 4:
		kit.part(Vector3(2.8, 0.03, 0.22), Vector3(0, 1.3 + r * 0.3, -0.48), "lob_wood", 0.005)
		for k in 9:
			kit.part(Vector3(0.22, 0.28, 0.02), Vector3(-1.3 + k * 0.32, 1.45 + r * 0.3, -0.42), ["stripe_red", "sign_green", "fab_cobalt", "trim_white", "st_yellow", "of_paper"][(k + r * 2) % 6], 0.003, Vector3(-0.2, 0, 0))
	for k in 5:
		kit.part(Vector3(0.36, 0.06 + k % 3 * 0.03, 0.26), Vector3(-1.1 + k * 0.55, 1.07, 0.45), "of_paper", 0.003)
	text(p(x - 0.72, z, 2.7), "NEWS  ·  CIGARS  ·  CANDY", 0.16, -PI / 2, Color("f4d27a"))
	_lobby_light(x - 0.6, z, 2.3, 0.9, 3.5, Color("ffd9a0"))

func _lobby_modern(a: float, b: float):
	# 金属格栅吊顶，方形筒灯
	var y0 := LOBBY_H - 0.26
	var x := -a + 0.45
	while x <= a - 0.45 + 0.01:
		bx(x - 0.03, x + 0.03, CZ1 if absf(x) < 7.75 else WZ, b - 0.45, y0 - 0.25, y0, "steel_dark")
		x += 1.2
	var zz := WZ + 0.6
	while zz < b - 0.45:
		if zz > CZ1:
			bx(-a + 0.45, a - 0.45, zz - 0.03, zz + 0.03, y0 - 0.25, y0, "steel_dark")
		else:
			for s in [-1.0, 1.0]:
				bx(minf(s * 7.72, s * (a - 0.45)), maxf(s * 7.72, s * (a - 0.45)), zz - 0.03, zz + 0.03, y0 - 0.25, y0, "steel_dark")
		zz += 1.2
	# 灯片放在格栅格子正中（格栅 1.2 米一格），离天花 1 厘米
	for ix in range(1, 27, 3):
		var gx := -a + 0.45 + (ix + 0.5) * 1.2
		var iz := 0
		while true:
			var gz := WZ + 0.6 + (iz + 0.5) * 1.2
			iz += 3
			if gz > b - 1.2: break
			if gz < CZ1 + 0.6 and absf(gx) < 8.3: continue
			block(gx, gz, y0 - 0.02, 0.6, 0.6, 0.02, "lob_glow")
	for gx in [-9.0, 0.0, 9.0]:
		for gz in [2.0, 12.0]:
			_lobby_light(gx, gz, y0 - 1.2, 3.2, 13.0, Color("fff0da"))
	# 两个矮花岗岩花池，里面种正常大小的绿植（盆沉在花池里，看上去像直接种在土里）
	for c in [[-8.5, 11.5], [8.5, 11.5]]:
		bx(c[0] - 0.8, c[0] + 0.8, c[1] - 0.8, c[1] + 0.8, 0, 0.5, lob.band, true)
		bx(c[0] - 0.72, c[0] + 0.72, c[1] - 0.72, c[1] + 0.72, 0.5, 0.52, "bark")
		preload("res://scripts/world/asset_lib.gd").spawn(_root, "potted_plant_01", p(c[0], c[1], 0.18), rng.randf() * TAU, false, false, "", 1.35)
	# 红色抽象钢雕塑
	kit.begin(p(0, 11.5), 0.4)
	kit.part(Vector3(1.6, 0.5, 1.6), Vector3(0, 0.25, 0), "lob_granite_black", 0.01)
	kit.part(Vector3(0.35, 2.6, 0.35), Vector3(0.2, 1.6, 0), "stripe_red", 0.02, Vector3(0, 0, 0.35))
	kit.part(Vector3(0.35, 2.2, 0.35), Vector3(-0.3, 1.5, 0.1), "stripe_red", 0.02, Vector3(0.3, 0, -0.4))
	kit.part(Vector3(1.4, 0.3, 0.3), Vector3(0, 2.6, 0), "stripe_red", 0.02, Vector3(0, 0.6, 0.2))
	kit.collide(Vector3(1.6, 3.0, 1.6), Vector3(0, 1.5, 0))
	# 长条低前台，两边皮沙发休息区
	_desk(5.0, 1.2, 0, 4.6, lob.dado)
	for s in [-1.0, 1.0]:
		var cx: float = s * 10.5
		kit.coffee_table(p(cx, 2.8), 0, 1.2, 0.8, "wood_dark", 0.38)
		for k in 4:
			var t := k * PI / 2
			kit.armchair(p(cx + sin(t) * 1.4, 2.8 + cos(t) * 1.2), t + PI, "leather")

func _lobby_bank(a: float, b: float):
	# 两排高大的方柱形成中厅，柱间挂铜灯笼
	var y0 := LOBBY_H - 0.26
	for s in [-1.0, 1.0]:
		for zc in [0.0, 4.6, 9.2, 13.8, 18.4]:
			_column(s * 6.0, zc, false, 0.95, lob.dado)
		for zc in [2.3, 11.5]:
			_bench(s * 10.0, zc, -s * PI / 2, 3.0)
		for zc in [7.1, 16.0]:
			_plant(s * (a - 1.3), zc)
	# 藻井
	for xv in [-6.0, 6.0]:
		bx(xv - 0.4, xv + 0.4, CZ1, b - 0.45, y0 - 0.6, y0, lob.wall)
	for zc in [0.0, 4.6, 9.2, 13.8, 18.4]:
		bx(-a + 0.45, a - 0.45, zc - 0.3, zc + 0.3, y0 - 0.5, y0, lob.wall)
	for zc in [2.3, 6.9, 11.5, 16.1]:
		var hy := y0 - 3.8
		kit.begin(p(0, zc), 0)
		kit.cyl(0.02, 0.02, 3.4, Vector3(0, y0 - 1.7, 0), lob.metal, 6)
		kit.part(Vector3(0.5, 0.7, 0.5), Vector3(0, hy, 0), "lamp_opal", 0.02)
		for q in 4:
			var t := q * PI / 2 + PI / 4
			kit.part(Vector3(0.04, 0.78, 0.04), Vector3(cos(t) * 0.27, hy, sin(t) * 0.27), lob.metal, 0.0)
		kit.part(Vector3(0.62, 0.08, 0.62), Vector3(0, hy + 0.4, 0), lob.metal, 0.01)
		kit.part(Vector3(0.58, 0.06, 0.58), Vector3(0, hy - 0.38, 0), lob.metal, 0.01)
		kit.no_shadow()
		_lobby_light(0, zc, hy - 0.3, 3.0, 12.0)
	for s in [-1.0, 1.0]:
		for zc in [4.6, 13.8]:
			_lobby_light(s * 11.0, zc, y0 - 2.5, 2.4, 11.0)
	# 礼宾台：电梯厅前面，带铜栅栏
	_desk(0, -1.4, 0, 3.6, lob.dado)
	for k in 13:
		block(-1.65 + k * 0.275, -1.03, 1.42, 0.015, 0.015, 0.55, lob.metal)
	block(0, -1.03, 1.7, 3.4, 0.04, 0.04, lob.metal)
	# 电梯上方的大钟
	kit.begin(p(0, CZ1 + 0.12, 5.9), 0)
	kit.cyl(0.62, 0.62, 0.06, Vector3.ZERO, "trim_cream", 36, Vector3(PI / 2, 0, 0))
	kit.cyl(0.7, 0.7, 0.05, Vector3(0, 0, -0.02), lob.metal, 36, Vector3(PI / 2, 0, 0))
	kit.part(Vector3(0.03, 0.42, 0.01), Vector3(0, 0.16, 0.04), "appliance_dark", 0.0, Vector3(0, 0, 0.7))
	kit.part(Vector3(0.035, 0.3, 0.01), Vector3(0, 0.11, 0.045), "appliance_dark", 0.0, Vector3(0, 0, -1.9))

## 后勤区：卸货口旁边的托盘和纸箱、收发室的分拣格和桌子
func _back_of_house(a: float, b: float):
	var dx := a * 0.45
	for k in 3:
		kit.pallet(p(dx - 1.5 + k * 1.4, -b + 2.2), 0)
		kit.crate(p(dx - 1.5 + k * 1.4, -b + 2.2, 0.14), rng.randf() * 0.2)
		if k != 1: kit.crate(p(dx - 1.5 + k * 1.4, -b + 2.2, 0.65), rng.randf() * 0.3)
	# 收发室分拣格（靠核心筒后墙）
	kit.begin(p(-5.0, CZ0 - 0.25), PI)
	kit.part(Vector3(2.4, 1.8, 0.4), Vector3(0, 0.9, 0), "lob_wood", 0.01)
	for r in 6:
		for c in 8:
			kit.part(Vector3(0.26, 0.24, 0.02), Vector3(-1.05 + c * 0.3, 0.2 + r * 0.28, 0.2), "appliance_dark", 0.0)
			if (r * 8 + c) % 3 == 0:
				kit.part(Vector3(0.22, 0.05, 0.3), Vector3(-1.05 + c * 0.3, 0.12 + r * 0.28, 0.1), "of_paper", 0.0)
	kit.collide(Vector3(2.4, 1.8, 0.4), Vector3(0, 0.9, 0))
	kit.dining_table(p(-5.0, CZ0 - 1.8), 0, 2.2, 0.9, "of_laminate", false)
	for k in 6:
		block(-5.8 + k * 0.3, CZ0 - 1.8 + rng.randf_range(-0.2, 0.2), 0.8, 0.3, 0.22, 0.03, "of_paper" if k % 2 else "cardboard")
	# 后勤区吊顶（矿棉板，4.2 米），上面是管道层
	var cy := 4.2
	bx(-a + 0.45, a - 0.45, -b + 0.45, WZ - 0.2, cy, cy + 0.04, "of_ceiling")
	bx(-a + 0.45, a - 0.45, -b + 0.45, WZ - 0.2, cy + 0.04, cy + 0.06, "st_concrete", true)
	# 吸顶日光灯
	for c in [[-a + 4.0, -b + 3.5], [dx, -b + 4.5], [-a + 4.0, -15.0], [a - 4.0, -14.0], [0.0, -16.5], [-a + 10.0, -b + 3.0], [a - 10.0, -16.5]]:
		bx(c[0] - 0.62, c[0] + 0.62, c[1] - 0.16, c[1] + 0.16, cy - 0.06, cy, "steel")
		bx(c[0] - 0.58, c[0] + 0.58, c[1] - 0.12, c[1] + 0.12, cy - 0.065, cy - 0.06, "lob_glow_cool")
		_lobby_light(c[0], c[1], cy - 0.4, 1.3, 8.0, Color(0.92, 0.95, 1.0))

# ================================================================ 楼层：模板、按距离加载

func _template(i: int):
	var key := layouts[i] * 4 + tier(i)
	var prev_y := y
	y = stops[i]
	var _u0 := Time.get_ticks_usec()
	_begin_detached()
	_rr = (layouts[i] * 2 + tier(i)) % 3
	var a: float = SIZES[tier(i)].x / 2
	var b: float = SIZES[tier(i)].y / 2
	match layouts[i]:
		0: _open_office(a, b)
		1: _conference(a, b)
		2: _private_offices(a, b)
		3: _archive(a, b)
		4: _law_firm(a, b)
		5: _trading(a, b)
		6: _newsroom(a, b)
		7: _hotel(a, b)
	var _u1 := Time.get_ticks_usec()
	var source := _end_detached()
	var _u2 := Time.get_ticks_usec()
	var _nodes := source.find_children("*", "MeshInstance3D", true, false).size()
	if OS.get_environment("ZFIGHT_TPL") != "" and str(layouts[i]) in OS.get_environment("ZFIGHT_TPL").split(",", false) and not _zf_done.has(layouts[i]):
		_zf_done[layouts[i]] = true
		_zfight_check(source, lifts + [facade])
	Batches.build(source, true, false, 2, false)
	if OS.get_environment("STREAM_DEBUG") != "":
		print("tpl ", TYPES[layouts[i]], " t", tier(i), " make ", (_u1 - _u0) / 1000, " reparent ", (_u2 - _u1) / 1000, " batch ", (Time.get_ticks_usec() - _u2) / 1000, " meshes ", _nodes)
	host.remove_child(source)
	var origin := p(0, 0)
	for c in source.get_children():
		(c as Node3D).position -= origin
	templates[key] = source
	host.tree_exiting.connect(source.free, CONNECT_ONE_SHOT)
	y = prev_y

func _spawn(i: int):
	var key := layouts[i] * 4 + tier(i)
	if not templates.has(key):
		_template(i)
	var node: Node3D = templates[key].duplicate(0)
	node.position = base + Vector3.UP * stops[i]
	Glass.register(node)
	host.add_child(node)
	preload("res://scripts/world/surface_map.gd").add_root(node, templates[key])
	_core_live(node, i + 1, i == stops.size() - 1)
	floors[i] = node

## 每帧调用：决定哪几层要真实室内，缺的每帧补一层，其余隐藏；窗后假室内挖掉显示真实室内的那几层
var _band := Vector2i(-2,-2)
func update(at: Vector3, allow_neighbor := true) -> void:
	if not ready:
		return
	var dx := at.x - base.x
	var dz := at.z - base.z
	# 远近切换整栋楼一起换（按物体各自的距离切会出现半截楼悬在空中）
	var dist := Vector2(dx, dz).length()
	var far := dist > NEAR + 6.0 if facade.visible else dist > NEAR - 6.0
	if facade.visible == far:
		facade.visible = not far
		lobby.visible = not far
		proxy.visible = far
	var lo := 1
	var hi := 0
	var c := 1
	# 错开沿街楼宇的加载边界，离开时多留 5 米避免在边界反复切换。
	var radius := 60.0 + (number * 7 % 13)
	if dist < radius + (5.0 if _band.x > 0 else 0.0):
		var size: Vector2 = SIZES[0]
		if absf(dx) < size.x * 0.5 + 0.5 and absf(dz) < size.y * 0.5 + 3.0 and at.y > stops[1] - 2.0:
			c = lift.level(at.y)
			lo = maxi(1, c - 1)
			hi = mini(stops.size() - 1, c + 1)
		else:
			hi = mini(2, stops.size() - 1)
	if hi >= lo:
		c = clampi(c, lo, hi)
		var order := [c, c - 1, c + 1]
		for i in order:
			if i >= lo and i <= hi and not floors.has(i) and (allow_neighbor or (i == c and dist < 28.0)):
				_spawn(i)
				break
	for i in floors:
		var node: Node3D = floors[i]
		var want: bool = i >= lo and i <= hi
		if node.visible != want:
			node.visible = want
	var blo := -1
	var bhi := -1
	if hi >= lo and floors.has(c):
		blo = c
		bhi = c
		while blo - 1 >= lo and floors.has(blo - 1): blo -= 1
		while bhi + 1 <= hi and floors.has(bhi + 1): bhi += 1
	if _band == Vector2i(blo,bhi): return
	_band = Vector2i(blo,bhi)
	var b_lo := stops[blo] - 0.2 if blo > 0 else -100.0
	var b_hi := stops[bhi] + PITCH - 0.2 if blo > 0 else -100.0
	for sm in cards:
		sm.set_shader_parameter("band_lo", b_lo)
		sm.set_shader_parameter("band_hi", b_hi)

# ================================================================ 楼层公共部分和小件

## 楼板、吊顶、灯盘、窗台板、窗下暖气罩、柱子、核心筒外墙
func _ishell(a: float, b: float, fl: String, wl: String, ceil_key := "of_ceiling", skirt := "wood_dark"):
	# 楼板和吊顶伸进窗下墙/窗上墙里面就停（离外皮 0.15 米），端面不和立面外皮重叠
	for r in _slabs(a - 0.15, b - 0.15):
		block(r[0], r[1], -0.106, r[2], r[3], 0.212, fl, true)
		block(r[0], r[1], PITCH - 0.256, r[2], r[3], 0.073, ceil_key)
	for side in 4:
		var along := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var L := (a if along else b) * 2.0 - 0.5
		var off := (b if along else a) - 0.24
		var yaw := 0.0 if along else PI / 2
		var c := Vector3(0, 0, s * off) if along else Vector3(s * off, 0, 0)
		var n := Vector3(0, 0, s) if along else Vector3(s, 0, 0)
		var q := c - n * 0.15
		host._box(Vector3(L, 0.03, 0.3), p(q.x, q.z, 0.725), "trim_white", false, yaw)
		q = c - n * 0.11
		host._box(Vector3(L - 0.2, 0.5, 0.2), p(q.x, q.z, 0.27), "trim_cream", true, yaw)
		host._box(Vector3(L - 0.24, 0.012, 0.15), p(q.x, q.z, 0.523), "steel_dark", false, yaw)
	for s in [-1, 1]:
		for z in [-b + 2.2, b - 2.2]:
			block(s * (a - 0.78), z, PITCH / 2, 0.54, 0.54, PITCH, wl, true)
			block(s * (a - 0.78), z, 0.05, 0.58, 0.58, 0.1, skirt)
	_core(PITCH, wl, skirt, _rr)
	# 600×1200 格栅灯盘，避开核心筒
	var x := -a + 2.0
	while x < a - 1.0:
		var z := -b + 1.8
		while z < b - 1.0:
			if not (absf(x) < CX + 0.5 and z > CZ0 - 0.5 and z < CZ1 + 0.5):
				block(x, z, PITCH - 0.3, 0.6, 1.2, 0.016, "of_troffer")
			z += 2.4
		x += 2.4

## 楼板分块：整块平面去掉核心筒
func _slabs(a: float, b: float) -> Array:
	return [[0, (b + CZ1) / 2, a * 2, b - CZ1], [0, (CZ0 - b) / 2, a * 2, b + CZ0], [-(a + CX) / 2, (CZ0 + CZ1) / 2, a - CX, CZ1 - CZ0], [(a + CX) / 2, (CZ0 + CZ1) / 2, a - CX, CZ1 - CZ0]]

# ================================================================ 核心筒：楼梯间、电梯、洗手间、化妆间、后勤房间
## 核心筒平面（楼层本地坐标，+Z 朝大门）：
##   x -7.5..-1.95  前半 两部小电梯（LIFTS 0、1），后半 楼梯间（双跑，两跑并排沿 x 方向，门开在核心筒后墙）
##   x -1.65..1.65  大电梯井（office_lift.gd），井后面是清洁间和弱电间
##   x  1.75..7.7   男洗手间（x 1.95..4.625） / 女洗手间（x 4.775..7.5，前面一间化妆间）
## 前墙（电梯厅那一面）外皮 z = CZ1，后墙外皮 z = CZ0。所有楼层、包括大堂都一样，楼梯和电梯上下对齐。

func bx(x0: float, x1: float, z0: float, z1: float, h0: float, h1: float, key: String, solid := false) -> MeshInstance3D:
	return host._box(Vector3(x1 - x0, h1 - h0, z1 - z0), p((x0 + x1) * 0.5, (z0 + z1) * 0.5, (h0 + h1) * 0.5), key, solid)

## 一段轴对齐的墙（中心线从 (x0,z0) 到 (x1,z1)），gaps 是沿墙方向的 [起, 止, 洞口高]，洞口高以上补墙
func _cw(x0: float, z0: float, x1: float, z1: float, h0: float, h1: float, key: String, t := 0.2, gaps := [], solid := true):
	var along_x := absf(z1 - z0) < 0.001
	var L := absf(x1 - x0) if along_x else absf(z1 - z0)
	var ox := minf(x0, x1)
	var oz := minf(z0, z1)
	var seg := func(s0: float, s1: float, b0: float, b1: float):
		if s1 - s0 < 0.01 or b1 - b0 < 0.01: return
		var m := (s0 + s1) * 0.5
		var cx := ox + m if along_x else x0
		var cz := z0 if along_x else oz + m
		var size := Vector3(s1 - s0, b1 - b0, t) if along_x else Vector3(t, b1 - b0, s1 - s0)
		host._box(size, p(cx, cz, (b0 + b1) * 0.5), key, solid)
	var cur := 0.0
	for g in gaps:
		seg.call(cur, g[0], h0, h1)
		seg.call(g[0], g[1], h0 + g[2], h1)
		cur = g[1]
	seg.call(cur, L, h0, h1)

## 门洞的门框（两根门边 + 门头），洞口中心 (x,z)
func _jamb(x: float, z: float, along_x: bool, w: float, h: float, key: String, depth := 0.26):
	var e := 0.055
	var o := 0.008   # 门套比墙洞往里收 8 毫米，门套和墙洞的面才不会叠在一起闪
	if along_x:
		bx(x - w / 2 - e, x - w / 2 + o, z - depth / 2, z + depth / 2, 0, h - o, key)
		bx(x + w / 2 - o, x + w / 2 + e, z - depth / 2, z + depth / 2, 0, h - o, key)
		bx(x - w / 2 - e, x + w / 2 + e, z - depth / 2, z + depth / 2, h - o, h + e, key)
	else:
		bx(x - depth / 2, x + depth / 2, z - w / 2 - e, z - w / 2 + o, 0, h - o, key)
		bx(x - depth / 2, x + depth / 2, z + w / 2 - o, z + w / 2 + e, 0, h - o, key)
		bx(x - depth / 2, x + depth / 2, z - w / 2 - e, z + w / 2 + e, h - o, h + e, key)

## 斜放的方杆（沿 x 方向的楼梯扶手、斜板）
func _slope_bar(xa: float, ha: float, xb: float, hb: float, z: float, th: float, tw: float, key: String) -> MeshInstance3D:
	var len := Vector2(xb - xa, hb - ha).length()
	var bar: MeshInstance3D = block((xa + xb) * 0.5, z, (ha + hb) * 0.5, len, tw, th, key)
	bar.rotation.z = atan2(hb - ha, xb - xa)
	return bar

func _ramp(xa: float, ha: float, xb: float, hb: float, z: float, w: float):
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var ang := atan2(hb - ha, xb - xa)
	shape.size = Vector3(Vector2(xb - xa, hb - ha).length(), 0.1, w)
	cs.shape = shape
	body.add_child(cs)
	body.position = p((xa + xb) * 0.5, z, (ha + hb) * 0.5 - 0.05 / absf(cos(ang)))
	body.rotation.z = ang
	_add(body)

## 一跑楼梯：10 级踢面、9 级踏步，x0 是下端、x1 是上端；踏步前缘有黄色防滑条，下面是斜板底
func _flight(x0: float, x1: float, z0: float, z1: float, h0: float, h1: float):
	var n := 10
	var dir := signf(x1 - x0)
	var run := absf(x1 - x0)
	var tr := run / (n - 1)
	var rise := (h1 - h0) / n
	var w := z1 - z0
	var zc := (z0 + z1) * 0.5
	for k in n - 1:
		var xa := x0 + dir * tr * k
		var top := h0 + rise * (k + 1)
		block(xa + dir * tr * 0.5, zc, top - 0.16, tr + 0.012, w, 0.32, "st_concrete")
		block(xa + dir * 0.03, zc, top + 0.003, 0.045, w - 0.14, 0.006, "st_nosing")
	# 斜板底面，刷白
	_slope_bar(x0, h0 - 0.3, x1 - dir * tr, h1 - rise - 0.3, zc, 0.12, w, "st_wall")
	# 斜坡碰撞贴着踏步前缘连线
	_ramp(x0 - dir * tr, h0, x1, h1, zc, w)

## 从 h0 往上一层楼高的一段楼梯：第一跑（靠前墙）往西，中间平台，第二跑（靠后墙）往东回到上一层的楼层平台
func _stair_unit(h0: float, top_landing := false):
	var r := PITCH * 0.5
	var xe := -3.25      # 楼层平台西边沿
	var xw := -5.86      # 中间平台东边沿
	_flight(xe, xw, -6.08, -4.58, h0, h0 + r)
	bx(-7.5, xw, -7.8, -4.58, h0 + r - 0.2, h0 + r, "st_concrete", true)
	block(xw + 0.03, -6.19, h0 + r + 0.003, 0.045, 3.0, 0.006, "st_nosing")
	_flight(xw, xe, -7.8, -6.3, h0 + r, h0 + PITCH)
	if top_landing:
		bx(xe, -1.95, -7.8, -4.58, h0 + PITCH - 0.212, h0 + PITCH, "st_concrete", true)
	var tr := 2.61 / 9.0
	var rise := r / 10.0
	# 两跑之间的栏杆：方钢立杆 + 斜扶手，转角在中间平台上拐过去
	for f in 2:
		var xa: float = xe if f == 0 else xw
		var xb: float = xw if f == 0 else xe
		var dir := signf(xb - xa)
		var ha: float = h0 + (0.0 if f == 0 else r)
		var zr: float = -6.14 if f == 0 else -6.24
		_slope_bar(xa, ha + rise + 0.92, xb, ha + r + 0.92, zr, 0.05, 0.05, "st_rail")
		_slope_bar(xa, ha + rise + 0.12, xb, ha + r + 0.12, zr, 0.04, 0.02, "st_rail")
		for k in 9:
			var bxp := xa + dir * tr * (k + 0.5)
			var top := ha + rise * (k + 1)
			var rail := ha + rise + 0.92 + (rise / tr) * tr * (k + 0.5)
			block(bxp, zr, (top + rail) * 0.5, 0.018, 0.018, rail - top, "st_rail")
		FurnitureKit.guard(_root, p(xa, -6.19, ha), p(xb, -6.19, ha + r), 1.0)
		# 墙上的扶手（圆管 + 支架）
		var zw: float = -4.66 if f == 0 else -7.72
		_slope_bar(xa, ha + rise + 0.88, xb, ha + r + 0.88, zw, 0.045, 0.045, "st_rail")
		for k in 3:
			var q := xa + dir * (0.3 + k * 1.0)
			var hq := ha + rise + 0.88 + (q - xa) * dir * rise / tr - 0.05
			block(q, zw + (0.04 if f == 0 else -0.04), hq, 0.03, 0.08, 0.1, "st_rail")
	block(xw - 0.04, -6.19, h0 + r + 0.95, 0.05, 0.14, 0.05, "st_rail")
	block(-7.43, -6.19, h0 + r + 0.88, 0.045, 3.06, 0.045, "st_rail")
	# 中间平台墙上的防爆壁灯（灯罩 + 铁丝护笼），灯光在 _spawn 里加
	block(-7.45, -6.19, h0 + r + 2.1, 0.08, 0.34, 0.2, "steel_dark")
	block(-7.38, -6.19, h0 + r + 2.1, 0.06, 0.28, 0.14, "lob_glow_cool")
	for k in 3:
		block(-7.34, -6.19, h0 + r + 2.04 + k * 0.06, 0.012, 0.3, 0.008, "steel_dark")

## 一层的核心筒。h = 本层墙高（标准层 PITCH，大堂 LOBBY_H）；face = 电梯厅一侧墙面材质；lobby 为真时少一些办公层的东西
func _core(h: float, face: String, skirt: String, rr: int, lobby := false):
	var fz := -4.48
	var bz := -11.2
	# 电梯门洞：标准层门洞一直开到楼板（门头钢板在电梯脚本里），大堂只开到 3 米，上面接着贴墙面
	var lg := 3.0 if lobby else 99.0
	var front := [[0.405, 2.745, lg], [3.205, 5.545, lg], [6.23, 9.17, lg], [9.85, 10.75, 2.1], [12.65, 13.55, 2.1]]
	# ---- 结构墙：刷漆的混凝土砌块
	_cw(-7.7, fz, 7.7, fz, 0, h, "st_wall", 0.2, front)
	_cw(-7.7, bz, 7.7, bz, 0, h, "st_wall", 0.2, [[4.7, 5.6, 2.1], [6.25, 7.1, 2.1], [8.3, 9.15, 2.1]])
	for s in [-1, 1]:
		_cw(s * 7.6, -11.3, s * 7.6, -4.38, 0, h, "st_wall")
		_cw(s * 1.85, -11.1, s * 1.85, -4.58, 0, h, "st_wall")
	_cw(-7.5, -7.78, -1.95, -7.78, 0, h, "st_wall")   # 小电梯井和后面楼梯间之间的墙
	_cw(-1.75, -7.7, 1.75, -7.7, 0, h, "st_wall", 0.1)
	_cw(0, -11.1, 0, -7.75, 0, h, "st_wall", 0.1)
	_cw(4.7, -11.1, 4.7, -4.58, 0, h, "st_wall", 0.15)
	_cw(4.775, -7.0, 7.5, -7.0, 0, h, "st_wall", 0.12, [[0.175, 1.075, 2.1]])
	_cw(3.3, -5.65, 4.625, -5.65, 0, 2.1, "st_wall", 0.1)
	# ---- 核心筒地面（办公层楼板在核心筒范围留空，这里各房间自己铺）
	bx(1.75, 7.7, -11.3, -4.38, -0.212, 0, "rr_mosaic", true)
	bx(-1.75, 1.75, -11.3, -7.8, -0.212, 0, "st_concrete", true)
	bx(-1.75, 1.75, -7.8, -7.65, -0.212, 0, "st_concrete", true)
	bx(-3.25, -1.75, -11.3, -7.68, -0.212, 0, "st_concrete", true)   # 楼梯间门里的楼层平台
	if lobby:
		bx(-7.5, -3.25, -7.8 + SZ, -4.58 + SZ, -0.212, 0, "st_concrete", true)
	# ---- 电梯厅一侧的墙面（贴在结构墙外面）
	_cw(-7.7, -4.37, 7.7, -4.37, 0, h, face, 0.02, front, false)
	if not lobby:
		_cw(-7.7, -11.31, 7.7, -11.31, 0, h, face, 0.02, [[4.7, 5.6, 2.1], [6.25, 7.1, 2.1], [8.3, 9.15, 2.1]], false)
		bx(-7.72, 7.72, -11.34, -11.31, 0, 0.1, skirt)
	# 核心筒两侧的墙面（大堂里这两侧是电梯厅的翼厅）
	for s in [-1, 1]:
		_cw(s * 7.71, -11.32, s * 7.71, -4.36, 0, h, face, 0.02, [], false)
		bx(s * 7.7 + (0.0 if s > 0 else -0.035), s * 7.7 + (0.035 if s > 0 else 0.0), -11.32, -4.36, 0, 0.1, skirt)   # 踢脚比墙面饰面厚，免得两个面重合
	for g in [[-7.7, -7.295], [-4.955, -4.495], [-2.155, -1.47], [1.47, 2.15], [3.05, 4.95], [5.85, 7.7]]:
		bx(g[0], g[1], -4.37, -4.34, 0, 0.1, skirt)
	for d in [[2.6, 0.9], [5.4, 0.9]]:
		_jamb(d[0], fz, true, d[1], 2.1, "st_door_grey" if d[0] < 0 else "wood_dark", 0.27)
	for d in [[-2.55, 0.9], [-1.025, 0.85], [1.025, 0.85]]:
		_jamb(d[0], bz, true, d[1], 2.1, "st_door_grey", 0.27)
	# 楼梯间门（核心筒后墙）：门头上方安全出口灯、门边门牌
	block(-2.55, -11.355, 2.38, 0.36, 0.06, 0.16, "of_led_red")
	text(p(-2.55, -11.387, 2.38), "EXIT", 0.11, PI, Color("ffefe8"))
	block(-3.4, -11.335, 1.55, 0.26, 0.012, 0.18, "st_door_grey")
	text(p(-3.4, -11.343, 1.57), "STAIR", 0.06, PI, Color("f2f2f2"))
	text(p(-3.4, -11.343, 1.5), "1", 0.05, PI, Color("f2f2f2"))
	for sg in [[3.32, "MEN"], [6.12, "WOMEN"]]:
		block(sg[0], -4.355, 1.55, 0.3, 0.012, 0.3, "lob_bronze")
		text(p(sg[0], -4.347, 1.6), sg[1], 0.055, 0.0, Color("efe4c8"))
		block(sg[0], -4.345, 1.49, 0.05, 0.005, 0.08, "lob_brass")
	for sg in [[-1.025, "JANITOR"], [1.025, "ELECTRICAL"]]:
		text(p(sg[0], -11.322, 2.3), sg[1], 0.055, PI, Color("e8e8e8"))
	# ---- 楼梯
	# 楼梯几何按原来"核心筒前半"写的坐标，整体往后挪 SZ（p() 用 base，临时挪一下 base）
	base.z += SZ
	for k in roundi(h / PITCH):
		_stair_unit(k * PITCH, lobby)
	base.z -= SZ
	_restrooms(rr)
	_back_rooms(lobby)

const RR_TILES := ["rr_tile_wall", "rr_tile_blue", "rr_tile_rose"]
const RR_PARTS := ["rr_partition", "rr_partition_blue", "rr_partition_rose"]

## 一排厕位（隔板离地 0.3 米，门半开）
func _stalls(x0: float, x1: float, zb: float, zf: float, n: int, pk: String, bin := false):
	var w := (x1 - x0) / n
	for k in n:
		var xa := x0 + k * w
		var cx := xa + w * 0.5
		kit.toilet(p(cx, zb + 0.37), 0.0)
		if k > 0:
			bx(xa - 0.015, xa + 0.015, zb, zf, 0.3, 2.0, pk)
			bx(xa - 0.05, xa + 0.05, zf - 0.04, zf + 0.04, 0, 2.0, pk)
		if bin:
			bx(xa + 0.08, xa + 0.3, zb + 0.6, zb + 0.75, 0.5, 0.8, "rr_chrome")
		# 门柱和半开的门
		var dw := w - 0.18
		bx(xa + 0.02, xa + 0.11, zf - 0.03, zf + 0.03, 0, 2.0, pk)
		var ang := 0.35 + 0.25 * k
		var door: MeshInstance3D = block(xa + 0.11 + cos(ang) * dw * 0.5, zf - sin(ang) * dw * 0.5, 1.15, dw, 0.025, 1.7, pk)
		door.rotation.y = ang
		bx(xa + 0.15, xa + 0.19, zf + 0.02, zf + 0.05, 1.0, 1.08, "rr_chrome")
	bx(x1 - 0.11, x1 - 0.02, zf - 0.03, zf + 0.03, 0, 2.0, pk)
	bx(x0, x1, zf - 0.02, zf + 0.02, 2.0, 2.04, "rr_chrome")

## 洗手台：石材台面 + 台下盆 + 龙头，墙上一整面镜子。沿 z 方向，face=+1 面朝 +x
func _sinks(x: float, z0: float, z1: float, face: float, n: int, top := "lob_granite_black"):
	var d := 0.56
	var cx := x + face * d * 0.5
	bx(minf(x, x + face * d), maxf(x, x + face * d), z0, z1, 0.82, 0.86, top, true)
	bx(minf(x, x + face * 0.06), maxf(x, x + face * 0.06), z0, z1, 0.86, 0.96, top)
	bx(minf(x, x + face * d), maxf(x, x + face * d), z0, z1, 0.66, 0.82, "st_wall")
	var L := z1 - z0
	for k in n:
		var z := z0 + (k + 0.5) * L / n
		kit.begin(p(cx + face * 0.04, z, 0.86), 0)
		kit.cyl(0.19, 0.19, 0.012, Vector3(0, 0.002, 0), "rr_porcelain", 20)
		kit.cyl(0.15, 0.13, 0.01, Vector3(0, 0.004, 0), "appliance_dark", 18)
		var fx := x + face * 0.1
		kit.begin(p(fx, z, 0.86), 0)
		kit.cyl(0.022, 0.026, 0.2, Vector3(0, 0.1, 0), "rr_chrome", 10)
		kit.part(Vector3(0.16, 0.025, 0.025), Vector3(face * 0.07, 0.19, 0), "rr_chrome", 0.008)
		kit.part(Vector3(0.025, 0.08, 0.025), Vector3(0, 0.12, 0.06), "rr_chrome", 0.006)
		block(x + face * 0.06, z + L / n * 0.35, 1.18, 0.08, 0.1, 0.18, "rr_chrome")
	# 镜子（不锈钢包边）
	bx(minf(x, x + face * 0.025), maxf(x, x + face * 0.025), z0 + 0.05, z1 - 0.05, 1.05, 2.0, "rr_chrome")
	bx(minf(x, x + face * 0.03), maxf(x, x + face * 0.03), z0 + 0.08, z1 - 0.08, 1.08, 1.97, "rr_mirror")

## 挂墙小便斗，沿 x=wall 那面墙，face 为朝向（-1 朝 -x）
func _urinal(wall: float, z: float, face: float, screen := true):
	var c := wall + face * 0.17
	bx(minf(wall, c + face * 0.17), maxf(wall, c + face * 0.17), z - 0.18, z + 0.18, 0.42, 1.05, "rr_porcelain", true)
	bx(minf(c, c + face * 0.17), maxf(c, c + face * 0.17), z - 0.13, z + 0.13, 0.5, 0.95, "white_box_0")
	bx(minf(wall, wall + face * 0.06), maxf(wall, wall + face * 0.06), z - 0.02, z + 0.02, 1.05, 1.35, "rr_chrome")
	bx(minf(wall, wall + face * 0.1), maxf(wall, wall + face * 0.1), z - 0.04, z + 0.04, 1.3, 1.36, "rr_chrome")
	if screen:
		bx(minf(wall, wall + face * 0.5), maxf(wall, wall + face * 0.5), z + 0.37, z + 0.4, 0.35, 1.5, "rr_partition")

## 男女洗手间和女洗手间前面的化妆间。rr 选一套瓷砖配色
func _restrooms(rr: int):
	var tile: String = RR_TILES[rr % 3]
	var part: String = RR_PARTS[rr % 3]
	var tile_h := 2.1
	# 墙面瓷砖（贴在砌块墙里侧），上面刷漆
	for rm in [[1.95, 4.625, -11.1, -4.58], [4.775, 7.5, -11.1, -7.06]]:
		var x0: float = rm[0]
		var x1: float = rm[1]
		var z0: float = rm[2]
		var z1: float = rm[3]
		bx(x0, x0 + 0.015, z0, z1, 0, tile_h, tile)
		bx(x1 - 0.015, x1, z0, z1, 0, tile_h, tile)
		bx(x0, x1, z0, z0 + 0.015, 0, tile_h, tile)
		bx(x0, x1, z0 + 0.015, z0 + 0.02, tile_h - 0.04, tile_h, "rr_chrome")
	bx(1.95, 2.15, -4.6, -4.585, 0, tile_h, tile)
	bx(3.05, 4.625, -4.6, -4.585, 0, tile_h, tile)
	# 吊顶和灯盘（洗手间吊顶比办公区低）
	for rm in [[1.95, 4.625, -11.1, -4.58], [4.775, 7.5, -11.1, -4.58]]:
		bx(rm[0], rm[1], rm[2], rm[3], 2.7, 2.74, "of_ceiling")
	for c in [[3.3, -6.6], [3.3, -9.6], [6.1, -9.0], [6.1, -5.8]]:
		block(c[0], c[1], 2.69, 0.6, 1.2, 0.016, "of_troffer")
	# ---- 男洗手间
	_stalls(1.95, 4.625, -11.1, -9.5, 2, part)
	for z in [-6.2, -7.0, -7.8]:
		_urinal(4.625, z, -1.0, z > -7.5)
	_sinks(1.95, -8.9, -6.6, 1.0, 2)
	block(2.0, -9.15, 1.35, 0.1, 0.3, 0.4, "rr_chrome")
	kit.begin(p(2.15, -9.2), 0)
	kit.cyl(0.16, 0.15, 0.55, Vector3(0, 0.275, 0), "rr_chrome", 14)
	block(3.3, -5.62, 2.0, 1.3, 0.03, 0.04, "rr_chrome")
	block(3.3, -8.2, 0.003, 0.14, 0.14, 0.006, "rr_chrome")
	# ---- 女洗手间里间
	_stalls(4.775, 7.5, -11.1, -9.5, 2, part, true)
	_sinks(7.5, -9.0, -7.3, -1.0, 2)
	block(4.83, -8.2, 1.35, 0.1, 0.3, 0.4, "rr_chrome")
	kit.begin(p(4.98, -8.6), 0)
	kit.cyl(0.16, 0.15, 0.55, Vector3(0, 0.275, 0), "rr_chrome", 14)
	# ---- 化妆间（女洗手间外间）：地毯、带灯泡的化妆镜、软凳、纸巾、花
	bx(4.775, 7.5, -6.94, -4.58, 0, 0.012, "rr_carpet_rose")
	for rm in [[4.775, -6.94, -4.58]]:
		bx(4.775, 4.79, -6.94, -4.58, 0, 1.0, "lob_wood")
		bx(4.775, 4.8, -6.94, -4.58, 1.0, 1.03, "lob_brass")
	bx(7.0, 7.5, -6.85, -4.85, 0.0, 0.72, "lob_wood", true)
	bx(6.98, 7.5, -6.87, -4.83, 0.72, 0.76, "lob_marble_rose")
	bx(7.47, 7.5, -6.7, -5.0, 1.0, 1.9, "lob_brass")
	bx(7.46, 7.48, -6.65, -5.05, 1.05, 1.85, "rr_mirror")
	for k in 7:
		var z := -6.6 + k * 0.25
		var bulb: MeshInstance3D = host._box(Vector3(0.07, 0.07, 0.07), p(7.43, z, 1.93), "lamp_bulb", false)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for e in [-1.0, 1.0]:
		for k in 3:
			var bulb2: MeshInstance3D = host._box(Vector3(0.07, 0.07, 0.07), p(7.43, -5.85 + e * 0.88, 1.2 + k * 0.3), "lamp_bulb", false)
			bulb2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-6.3, -5.4]:
		kit.begin(p(6.55, z), 0)
		kit.cyl(0.2, 0.2, 0.12, Vector3(0, 0.46, 0), "rr_velvet", 18)
		kit.cyl(0.21, 0.21, 0.02, Vector3(0, 0.39, 0), "lob_brass", 18)
		for q in 4:
			var aq := q * PI / 2 + 0.4
			kit.cyl(0.012, 0.012, 0.39, Vector3(cos(aq) * 0.15, 0.195, sin(aq) * 0.15), "lob_brass", 6)
		kit.collide(Vector3(0.4, 0.5, 0.4), Vector3(0, 0.25, 0))
	block(7.25, -6.6, 0.81, 0.22, 0.12, 0.1, "trim_white")
	block(7.25, -6.6, 0.88, 0.05, 0.04, 0.05, "of_paper")
	kit.begin(p(7.25, -5.0, 0.76), 0)
	kit.cyl(0.05, 0.035, 0.2, Vector3(0, 0.1, 0), "of_glass", 12)
	for q in 5:
		kit.part(Vector3(0.06, 0.05, 0.06), Vector3(cos(q * 1.3) * 0.05, 0.27 + (q % 2) * 0.04, sin(q * 1.3) * 0.05), ["paint_red", "trim_white", "rr_velvet"][q % 3], 0.02)
	for k in 4:
		block(7.25 + rng.randf_range(-0.12, 0.08), -5.6 + rng.randf_range(-0.3, 0.3), 0.77, 0.04, 0.04, 0.03 + k * 0.012, ["lob_brass", "paint_red", "trim_white", "appliance_dark"][k])
	# 墙上的装饰画
	bx(4.79, 4.82, -6.4, -5.2, 1.4, 2.1, "lob_brass")
	bx(4.82, 4.83, -6.33, -5.27, 1.47, 2.03, "rr_velvet")

## 设备间、清洁间、弱电间
func _back_rooms(lobby: bool):
	var top := 3.2 if lobby else PITCH
	if lobby:
		bx(-1.75, 1.75, -11.1, -7.75, top, top + 0.04, "st_wall")
	# 设备间搬去了设备层和屋顶机房，原来的位置现在是楼梯间
	# ---- 清洁间：拖把池、黄色拖把桶、货架上的纸巾和清洁剂
	bx(-1.7, -1.05, -8.4, -7.8, 0, 0.3, "st_concrete", true)
	bx(-1.62, -1.13, -8.32, -7.88, 0.29, 0.31, "steel_dark")
	kit.begin(p(-1.38, -7.84, 0.95), 0)
	kit.cyl(0.015, 0.015, 0.4, Vector3(0, 0, 0), "rr_chrome", 6)
	kit.begin(p(-0.6, -8.4), 0.3)
	kit.cyl(0.22, 0.2, 0.32, Vector3(0, 0.2, 0), "st_yellow", 16)
	kit.part(Vector3(0.18, 0.3, 0.14), Vector3(0.12, 0.45, 0), "st_yellow", 0.02)
	kit.cyl(0.012, 0.012, 1.3, Vector3(-0.05, 0.85, 0), "wood", 6, Vector3(0, 0, 0.12))
	for k in 4:
		bx(-1.7, -1.3, -10.9, -9.4, 0.3 + k * 0.45, 0.32 + k * 0.45, "steel")
		for q in 3:
			block(-1.5, -10.7 + q * 0.45, 0.45 + k * 0.45, 0.3, 0.3, 0.26, "white_box_0" if (k + q) % 2 else "cardboard")
	for e in [0.0, 0.08]:
		kit.begin(p(-0.25 - e * 2, -10.95), 0)
		kit.cyl(0.012, 0.012, 1.4, Vector3(0, 0.75, 0.05), "wood", 6, Vector3(-0.12, 0, 0))
	block(-0.9, -9.4, top - 0.05, 0.1, 0.9, 0.04, "lob_glow_cool")
	# ---- 弱电间：配电盘、电话配线架（胶合板上一排排接线块）
	bx(1.7, 1.73, -10.6, -8.2, 0.6, 2.4, "wood")
	for k in 5:
		for q in 3:
			bx(1.66, 1.7, -10.4 + q * 0.7, -10.0 + q * 0.7, 0.9 + k * 0.3, 1.1 + k * 0.3, "trim_white")
	bx(0.1, 0.25, -11.08, -10.4, 0.9, 1.9, "mech_grey")
	bx(0.1, 0.25, -10.2, -9.6, 1.0, 1.7, "mech_grey")
	for k in 4:
		bx(0.4 + k * 0.12, 0.44 + k * 0.12, -11.1, -11.06, 1.9, top, "steel")
	block(0.9, -9.4, top - 0.05, 0.1, 0.9, 0.04, "lob_glow_cool")

## 每层复制模板以后补上的东西：带脚本的门、楼层号、核心筒里的灯
func _core_live(node: Node3D, floor_no: int, top_floor := false):
	for d in [[2.15, -4.48, 0.9, "wood_dark", false], [4.95, -4.48, 0.9, "wood_dark", false],
			[-3.0, -11.2, 0.9, "st_door", true], [-1.45, -11.2, 0.85, "st_door_grey", true], [0.6, -11.2, 0.85, "st_door_grey", true]]:
		_live_door(node, Vector3(d[0], 0, d[1]), 0.0, d[2], d[3], d[4])
	var zone:String=["STUDIO   /   WORKSPACES","MEETING ROOMS","OFFICE SUITES","RECORDS","LEGAL SERVICES","TRADING FLOOR","EDITORIAL","GUEST ROOMS"][layouts[floor_no-1]]
	var sign=host._box(Vector3(3.38,0.32,0.048),Vector3(-3.87,2.88,-4.29),"tw_black",false,0,node)
	_label(node,zone,sign.position+Vector3.BACK*0.03,0,0.131,Color("f9deb2"))
	# 楼层号：电梯厅墙上一块大铜牌，楼梯平台墙上刷的大号数字
	_label(node, "%d" % floor_no, Vector3(7.0, 1.95, -4.345), 0.0, 0.42, Color("e9d5a4"))
	_label(node, "FLOOR", Vector3(7.0, 1.62, -4.345), 0.0, 0.08, Color("e9d5a4"))
	_label(node, "%d" % floor_no, Vector3(-2.6, 1.65, -7.885), PI, 0.55, Color("2a4636"))
	_label(node, "ROOF ACCESS  ↑" if top_floor else "STAIR 1", Vector3(-2.6, 1.22, -7.885), PI, 0.08, Color("2a4636"))
	for lp in [[Vector3(-2.6, 2.6, -6.2 + SZ), 1.5, 6.0, Color(0.92, 0.95, 1.0)], [Vector3(-6.9, PITCH * 0.5 + 2.0, -6.2 + SZ), 1.4, 5.5, Color(0.92, 0.95, 1.0)],
			[Vector3(3.3, 2.5, -8.0), 1.3, 5.0, Color(0.95, 0.96, 1.0)], [Vector3(6.1, 2.5, -9.0), 1.1, 4.0, Color(0.95, 0.96, 1.0)],
			[Vector3(6.2, 2.4, -5.8), 1.2, 4.0, Color(1.0, 0.82, 0.62)]]:
		var l := OmniLight3D.new()
		l.position = lp[0]
		l.light_energy = lp[1]
		l.omni_range = lp[2]
		l.light_color = lp[3]
		l.omni_attenuation = 1.2
		l.light_specular = 0.3
		l.shadow_enabled = false
		l.shadow_bias = 0.06
		l.shadow_normal_bias = 1.5
		l.distance_fade_enabled = true
		l.distance_fade_begin = 20.0
		l.distance_fade_length = 4.0
		l.visible = false
		l.add_to_group("room_lamp", true)
		node.add_child(l)

func _label(node: Node3D, words: String, at: Vector3, yaw: float, size: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font = Fonts.get_font("sign")
	label.text = words
	label.font_size = 56
	label.pixel_size = size / 56.0
	label.outline_size = 0
	label.modulate = color
	label.position = at
	label.rotation.y = yaw
	node.add_child(label)
	return label

## 门：铰链在 hinge，门板沿本地 +X 伸出去。fire = 钢制防火门（推杠、观察窗、闭门器）
func _live_door(node: Node3D, hinge: Vector3, yaw: float, w: float, key: String, fire: bool):
	var door := Door.new()
	door.position = hinge
	door.rotation.y = yaw
	door.setup(w, 2.08, host._mat(key), host._mat("rr_chrome" if fire else "lob_brass"), false)
	node.add_child(door)
	if fire:
		var b: Node3D = door._body
		for part in [[Vector3(w * 0.72, 0.05, 0.04), Vector3(w * 0.5, 1.0, 0.07), "rr_chrome"], [Vector3(0.05, 0.08, 0.06), Vector3(w * 0.16, 1.0, 0.055), "steel_dark"],
				[Vector3(0.05, 0.08, 0.06), Vector3(w * 0.84, 1.0, 0.055), "steel_dark"], [Vector3(0.24, 0.66, 0.062), Vector3(w * 0.68, 1.55, 0), "steel_dark"],
				[Vector3(0.2, 0.62, 0.066), Vector3(w * 0.68, 1.55, 0), "window_clear"], [Vector3(0.36, 0.06, 0.06), Vector3(w * 0.25, 1.98, -0.06), "steel_dark"]]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = part[0]
			mi.mesh = bm
			mi.position = part[1]
			mi.material_override = host._mat(part[2])
			b.add_child(mi)

## 一段直墙，可以开门洞（gaps 是沿墙长度方向的 [起, 止]），门洞有门框和门头
func _wall_line(x0: float, z0: float, x1: float, z1: float, key: String, gaps := [], h := 3.16, t := 0.1, frame := "trim_white", skirt := "wood_dark"):
	var along_x := absf(z1 - z0) < 0.001
	var L := absf(x1 - x0) if along_x else absf(z1 - z0)
	var o := Vector2(minf(x0, x1), minf(z0, z1))
	var cut := [0.0]
	for g in gaps:
		cut.append(g[0])
		cut.append(g[1])
	cut.append(L)
	var seg := func(s0: float, s1: float, h0: float, h1: float, k: String, thick: float):
		var m := (s0 + s1) * 0.5
		var cx := o.x + m if along_x else x0
		var cz := z0 if along_x else o.y + m
		var size := Vector3(s1 - s0, h1 - h0, thick) if along_x else Vector3(thick, h1 - h0, s1 - s0)
		host._box(size, p(cx, cz, (h0 + h1) * 0.5), k, k == key)
	for k in range(0, cut.size(), 2):
		if cut[k + 1] - cut[k] > 0.02:
			seg.call(cut[k], cut[k + 1], 0.0, h, key, t)
			seg.call(cut[k], cut[k + 1], 0.0, 0.1, skirt, t + 0.02)
	for g in gaps:
		seg.call(g[0], g[1], 2.2, h, key, t)
		seg.call(g[0] - 0.05, g[1] + 0.05, 2.14, 2.2, frame, t + 0.04)
		seg.call(g[0] - 0.05, g[0], 0.0, 2.2, frame, t + 0.04)
		seg.call(g[1], g[1] + 0.05, 0.0, 2.2, frame, t + 0.04)

## 玻璃隔断墙：下面一条踢脚，铝框竖梃，上面一截实墙
func _glass_line(x0: float, z0: float, x1: float, z1: float, wall: String, gaps := []):
	var along_x := absf(z1 - z0) < 0.001
	var L := absf(x1 - x0) if along_x else absf(z1 - z0)
	var o := Vector2(minf(x0, x1), minf(z0, z1))
	var cut := [0.0]
	for g in gaps:
		cut.append(g[0])
		cut.append(g[1])
	cut.append(L)
	var at := func(m: float) -> Vector2:
		return Vector2(o.x + m, z0) if along_x else Vector2(x0, o.y + m)
	for k in range(0, cut.size(), 2):
		var s0: float = cut[k]
		var s1: float = cut[k + 1]
		if s1 - s0 < 0.05: continue
		var c: Vector2 = at.call((s0 + s1) * 0.5)
		var sz := Vector3(s1 - s0, 1, 1) if along_x else Vector3(1, 1, s1 - s0)
		host._box(Vector3(sz.x if along_x else 0.025, 2.5, 0.025 if along_x else sz.z), p(c.x, c.y, 1.33), "of_glass", true)
		host._box(Vector3(sz.x if along_x else 0.08, 0.08, 0.08 if along_x else sz.z), p(c.x, c.y, 0.04), "steel", false)
		host._box(Vector3(sz.x if along_x else 0.1, 0.6, 0.1 if along_x else sz.z), p(c.x, c.y, 2.86), wall, true)
		var m := s0
		while m <= s1 + 0.001:
			var q: Vector2 = at.call(m)
			host._box(Vector3(0.05, 2.5, 0.06), p(q.x, q.y, 1.33), "steel", false)
			m += maxf((s1 - s0) / maxf(1.0, roundf((s1 - s0) / 1.2)), 0.3)
	for g in gaps:
		var c: Vector2 = at.call((g[0] + g[1]) * 0.5)
		host._box(Vector3((g[1] - g[0]) if along_x else 0.1, 0.96, 0.1 if along_x else (g[1] - g[0])), p(c.x, c.y, 2.68), wall, true)

## 九十年代的 CRT 显示器 + 键盘，屏幕朝本地 +Z
func _crt(x: float, z: float, h: float, yaw: float, scr := "screen_on", keyboard := true):
	kit.begin(p(x, z, h), yaw)
	kit.part(Vector3(0.26, 0.03, 0.24), Vector3(0, 0.015, -0.02), "of_beige_plastic", 0.01)
	kit.cyl(0.05, 0.07, 0.05, Vector3(0, 0.055, -0.02), "of_beige_plastic", 12)
	kit.part(Vector3(0.38, 0.34, 0.3), Vector3(0, 0.25, -0.05), "of_beige_plastic", 0.03)
	kit.part(Vector3(0.3, 0.26, 0.18), Vector3(0, 0.24, -0.27), "of_beige_plastic", 0.05)
	kit.part(Vector3(0.33, 0.27, 0.02), Vector3(0, 0.255, 0.1), "of_beige_plastic", 0.012)
	kit.part(Vector3(0.28, 0.21, 0.012), Vector3(0, 0.26, 0.108), scr, 0.02)
	kit.part(Vector3(0.012, 0.012, 0.004), Vector3(0.14, 0.135, 0.111), "of_screen_green", 0.002)
	if keyboard:
		kit.part(Vector3(0.45, 0.028, 0.16), Vector3(0, 0.014, 0.34), "of_beige_plastic", 0.006, Vector3(0.06, 0, 0))
		for row in 4:
			kit.part(Vector3(0.39, 0.008, 0.026), Vector3(-0.015, 0.031 + row * 0.002, 0.29 + row * 0.03), "trim_cream", 0.002)
		kit.part(Vector3(0.06, 0.025, 0.1), Vector3(0.32, 0.012, 0.34), "of_beige_plastic", 0.01)

## 一个工位：桌子、椅子、显示器、文件、电话、杯子。yaw = 人坐的那一侧（桌子正面）朝向
func _ws(x: float, z: float, yaw: float, wood := "of_laminate", scr := "screen_on", w := 1.5):
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	kit.desk(p(x, z), yaw, w, 0.78, wood)
	var c := Vector3(x, 0, z)
	var m := c - fwd * 0.08 - right * 0.15
	_crt(m.x, m.z, 0.76, yaw, scr)
	var ch := c + fwd * (0.7 + rng.randf() * 0.25)
	kit.office_chair(p(ch.x, ch.z), yaw + PI + rng.randf_range(-0.5, 0.5), "of_partition")
	var pp := c + right * (w * 0.5 - 0.25) + fwd * 0.05
	for k in rng.randi_range(1, 4):
		var sheet: MeshInstance3D = block(pp.x + rng.randf_range(-0.03, 0.03), pp.z + rng.randf_range(-0.03, 0.03), 0.767 + k * 0.012, 0.22, 0.3, 0.011, "of_paper" if k % 3 else "white_box_0")
		sheet.rotation.y = yaw + rng.randf_range(-0.2, 0.2)
	var ph := c - right * (w * 0.5 - 0.2) - fwd * 0.15
	kit.begin(p(ph.x, ph.z, 0.76), yaw + 0.2)
	kit.part(Vector3(0.2, 0.06, 0.22), Vector3(0, 0.03, 0), "appliance_dark", 0.015)
	kit.part(Vector3(0.21, 0.045, 0.06), Vector3(0, 0.08, -0.05), "appliance_dark", 0.02)
	if rng.randf() < 0.6:
		var mug := c + right * 0.3 + fwd * 0.2
		kit.begin(p(mug.x, mug.z, 0.76), 0)
		kit.cyl(0.04, 0.036, 0.095, Vector3(0, 0.048, 0), ["trim_white", "sign_green", "paint_red", "fab_cobalt"][rng.randi() % 4], 14)

## 隔断屏风板（布面 + 铝压边）
func _panel(x: float, z: float, along_x: bool, length: float, h := 1.35, key := "of_partition"):
	var sz := Vector3(length, h, 0.06) if along_x else Vector3(0.06, h, length)
	host._box(sz, p(x, z, h * 0.5), key, true)
	var cap := Vector3(length, 0.03, 0.07) if along_x else Vector3(0.07, 0.03, length)
	host._box(cap, p(x, z, h + 0.015), "steel", false)

func _plant(x: float, z: float):
	Assets_spawn("potted_plant_01", p(x, z))

func Assets_spawn(name: String, at: Vector3):
	preload("res://scripts/world/asset_lib.gd").spawn(_root if _root else host, name, at, rng.randf() * TAU, false, false)

func _water_cooler(x: float, z: float, yaw := 0.0):
	kit.begin(p(x, z), yaw)
	kit.part(Vector3(0.32, 0.95, 0.32), Vector3(0, 0.475, 0), "trim_white", 0.02)
	kit.part(Vector3(0.08, 0.05, 0.04), Vector3(0, 0.8, 0.17), "fab_cobalt", 0.01)
	kit.cyl(0.13, 0.13, 0.36, Vector3(0, 1.16, 0), "of_glass", 18)
	kit.cyl(0.05, 0.13, 0.08, Vector3(0, 0.99, 0), "of_glass", 18)

func _copier(x: float, z: float, yaw := 0.0):
	kit.begin(p(x, z), yaw)
	kit.part(Vector3(1.0, 0.9, 0.65), Vector3(0, 0.45, 0), "of_beige_plastic", 0.02)
	kit.part(Vector3(0.9, 0.06, 0.55), Vector3(0, 0.93, -0.02), "appliance_dark", 0.01)
	kit.part(Vector3(0.3, 0.04, 0.16), Vector3(0.32, 0.92, 0.28), "trim_cream", 0.008)
	kit.part(Vector3(0.36, 0.03, 0.4), Vector3(-0.6, 0.6, 0), "trim_cream", 0.008)
	for k in 3:
		kit.part(Vector3(0.94, 0.012, 0.02), Vector3(0, 0.2 + k * 0.22, 0.33), "steel_dark", 0.004)

func _clock(x: float, z: float, h: float, yaw: float, label := ""):
	kit.begin(p(x, z, h), yaw)
	kit.cyl(0.17, 0.17, 0.04, Vector3(0, 0, 0.02), "trim_white", 24, Vector3(PI / 2, 0, 0))
	kit.cyl(0.18, 0.18, 0.03, Vector3(0, 0, 0.012), "appliance_dark", 24, Vector3(PI / 2, 0, 0))
	kit.part(Vector3(0.012, 0.12, 0.005), Vector3(0, 0.05, 0.045), "appliance_dark", 0.002, Vector3(0, 0, rng.randf() * TAU))
	kit.part(Vector3(0.01, 0.15, 0.005), Vector3(0, 0.06, 0.047), "appliance_dark", 0.002, Vector3(0, 0, rng.randf() * TAU))
	if label != "":
		var q := p(x, z, h - 0.26) + Vector3(sin(yaw), 0, cos(yaw)) * 0.02
		text(q, label, 0.07, yaw, Color("2a2a2a"))

## 后面（核心筒北侧）的茶水间：橱柜、冰箱、咖啡机、小圆桌
func _pantry(a: float, b: float, cab := "cabinet"):
	if b + CZ0 < 6.0:
		# 核心筒后面只剩一条走廊宽：沿外墙一排橱柜
		kit.kitchen_run(p(-3.2, -b + 0.55), 0, 3.6, 0.6, true, false, true)
		kit.fridge(p(-5.6, -b + 0.6), 0)
		_water_cooler(1.0, -b + 0.5)
		return
	kit.kitchen_run(p(-3.2, -b + 0.55), 0, 5.0, 0.62, true, false, true)
	kit.fridge(p(-6.3, -b + 0.6), 0)
	kit.begin(p(-1.5, -b + 0.5, 0.92), 0)
	kit.part(Vector3(0.24, 0.36, 0.3), Vector3(0, 0.18, 0), "appliance_dark", 0.02)
	kit.cyl(0.07, 0.07, 0.16, Vector3(0, 0.1, 0.12), "of_glass", 14)
	for k in 2:
		var t := Vector3(-4.6 + k * 3.2, 0, -b + 3.2)
		kit.dining_table(p(t.x, t.z), 0, 1.0, 1.0, "of_laminate", false)
		for s in [-1.0, 1.0]:
			kit.dining_chair(p(t.x, t.z + s * 0.75), 0.0 if s < 0 else PI, "steel", "of_partition")
	_water_cooler(3.8, -b + 0.5)
	_copier(6.0, -b + 0.6)

# ================================================================ 8 种楼层

## 0 联合办公：九十年代灰绿色隔断工位，四人一组，中间主通道
func _open_office(a: float, b: float):
	_ishell(a, b, "of_carpet_teal", "of_wall_white")
	var xs := []
	var cx0 := 3.6
	while cx0 + 1.7 < a - 0.9:
		xs.append(cx0)
		cx0 += 3.6
	for s in [-1, 1]:
		for cx in xs:
			var cz := -2.4 if cx - 1.6 > CX + 0.4 else HALL + 1.5
			while cz + 1.6 < b - 1.0:
				var X: float = s * cx
				# 靠窗最后一组改作有屏风的讨论区，入口朝中央通道。
				if s==1 and cx==xs.back() and cz+5.2>=b-1:
					_panel(X,cz-1.48,true,3.24,1.66,"of_partition")
					kit.dining_table(p(X,cz),0,1.86,0.83,"of_laminate",false)
					for dx in [-0.54,0.54]:
						for dz in [-0.92,0.92]: kit.office_chair(p(X+dx,cz+dz),PI if dz>0 else 0.0)
					block(X,cz-1.425,1.23,2.36,0.04,0.69,"trim_cream")
					for j in 6: block(X-0.93+j*0.36,cz-1.399,1.22+0.08*sin(j),0.14,0.01,0.19,"stripe_yellow" if j%2 else "of_paper")
					break
				_panel(X, cz, true, 3.2, 1.35, "of_partition_teal")
				_panel(X, cz, false, 2.9, 1.35, "of_partition_teal")
				for e in [-1.0, 1.0]:
					for f in [-1.0, 1.0]:
						_ws(X + e * 0.8, cz + f * 0.45, 0.0 if f > 0 else PI, "of_laminate", "screen_on", 1.45)
				cz += 3.6
		kit.filing_cabinet(p(s * (CX + 0.4), -6.6), s * PI / 2, 0.9, 1.32, 0.6)
		kit.filing_cabinet(p(s * (CX + 0.4), -5.6), s * PI / 2, 0.9, 1.32, 0.6)
		_plant(s * (CX + 0.55), CZ1 + 0.45)
	_pantry(a, b)
	_copier(-a + 1.4, -4.5, PI / 2)
	_clock(4.0, -4.33, 2.45, 0.0)

## 1 会议中心：两侧玻璃会议室，中间休息区，北侧大会议室
func _conference(a: float, b: float):
	_ishell(a, b, "of_carpet_blue", "of_wall_grey", "of_ceiling", "steel_dark")
	var gx := a - 4.6
	for s in [-1, 1]:
		var z0 := -3.4 if gx > CX + 0.4 else HALL
		var z1 := b - 0.25
		var n := maxi(2, int((z1 - z0) / 4.5))
		var rl := (z1 - z0) / n
		var gaps := []
		for k in n:
			gaps.append([k * rl + 0.3, k * rl + 1.2])
		_glass_line(s * gx, z0, s * gx, z1, "of_wall_grey", gaps)
		for k in n + 1:
			var zz := z0 + k * rl
			if k > 0 and k < n:
				_wall_line(s * gx, zz, s * (a - 0.25), zz, "of_wall_grey")
		for k in n:
			var zc := z0 + (k + 0.5) * rl
			var xc: float = s * (a - 2.4)
			kit.dining_table(p(xc, zc), PI / 2, rl - 1.7, 1.1, "wood_dark", false)
			var m := maxi(1, int((rl - 1.7) / 0.75))
			for j in m:
				var zz := zc - (rl - 1.7) * 0.5 + (j + 0.5) * (rl - 1.7) / m
				for e in [-1.0, 1.0]:
					kit.office_chair(p(xc + e * 0.85, zz), -e * PI / 2, "leather")
			# 白板和会议电话
			var wz := z0 + k * rl + 0.08
			block(xc, wz, 1.5, 1.8, 0.03, 1.1, "trim_white")
			block(xc, wz + 0.02, 0.93, 1.8, 0.06, 0.04, "steel")
			kit.begin(p(xc, zc, 0.76), 0)
			kit.part(Vector3(0.24, 0.04, 0.24), Vector3(0, 0.02, 0), "appliance_dark", 0.02)
			for d in 3:
				block(xc + rng.randf_range(-0.6, 0.6), zc + rng.randf_range(-0.8, 0.8), 0.772, 0.21, 0.3, 0.01, "of_paper")
	# 中间的等候休息区
	for z in [0.5, b - 3.2]:
		kit.sofa(p(-1.8, z), PI / 2, 2.2, "fabric_beige", "steel")
		kit.sofa(p(1.8, z), -PI / 2, 2.2, "fabric_beige", "steel")
		kit.coffee_table(p(0, z), PI / 2, 1.2, 0.6, "of_laminate_grey")
		_plant(0, z + 1.6)
	_water_cooler(CX + 0.35, -6.0, PI / 2)
	# 北侧大会议室
	if b + CZ0 - 1.8 > 4.5:
		# 核心筒后面留一条 1.8 米的走廊（设备间、清洁间的门开在这边），再往后是大会议室
		_glass_line(-a + 0.25, CZ0 - 1.8, a - 0.25, CZ0 - 1.8, "of_wall_grey", [[a - 1.0, a + 0.0]])
		kit.dining_table(p(0, -b + 2.9), 0, minf(6.0, a * 2 - 4.0), 1.4, "wood_dark", false)
		var m := int(minf(6.0, a * 2 - 4.0) / 0.8)
		for j in m:
			var xx := -minf(6.0, a * 2 - 4.0) * 0.5 + (j + 0.5) * minf(6.0, a * 2 - 4.0) / m
			for e in [-1.0, 1.0]:
				kit.office_chair(p(xx, -b + 2.9 + e * 1.0), 0.0 if e > 0 else PI, "leather")
		block(0, -b + 0.27, 1.6, 2.4, 0.06, 1.4, "appliance_dark")
	else:
		_pantry(a, b)

## 2 独立办公室：沿窗一圈带门的小办公室，中间秘书工位和等候区
func _private_offices(a: float, b: float):
	_ishell(a, b, "of_carpet_grey", "of_wall_beige")
	var wx := a - 3.9
	for s in [-1, 1]:
		var z0 := -3.4 if wx > CX + 0.4 else HALL
		var z1 := b - 0.25
		var n := maxi(2, int((z1 - z0) / 3.4))
		var rl := (z1 - z0) / n
		var gaps := []
		for k in n:
			gaps.append([k * rl + 0.25, k * rl + 1.15])
		_wall_line(s * wx, z0, s * wx, z1, "of_wall_beige", gaps)
		for k in range(1, n):
			_wall_line(s * wx, z0 + k * rl, s * (a - 0.25), z0 + k * rl, "of_wall_beige")
		for k in n:
			var zc := z0 + (k + 0.5) * rl
			# 背对窗户、面朝门的办公桌
			kit.desk(p(s * (a - 1.9), zc + 0.2), -s * PI / 2, 1.6, 0.8, "wood_dark")
			_crt(s * (a - 1.75), zc - 0.2, 0.76, s * PI / 2, "screen_on", false)
			kit.office_chair(p(s * (a - 1.15), zc + 0.2), -s * PI / 2, "leather")
			for e in [-0.4, 0.5]:
				kit.dining_chair(p(s * (a - 2.95), zc + e), s * PI / 2, "wood_dark", "fabric_green")
			kit.bookshelf(p(s * (a - 2.0), z0 + (k + 1) * rl - 0.22), PI, 1.2, 1.8, 0.32, "wood_dark", number * 13 + k)
			if k % 2 == 0: _plant(s * (a - 0.7), z0 + k * rl + 0.45)
		# 秘书工位：贴着办公室外墙，面朝通道
		var k2 := 0
		var zz := -2.0 if wx - 1.5 > CX + 0.4 else HALL + 0.8
		while zz < b - 2.0:
			_ws(s * (wx - 0.75), zz, -s * PI / 2, "wood", "screen_on", 1.4)
			kit.filing_cabinet(p(s * (wx - 0.3), zz + 1.1), -s * PI / 2, 0.5, 1.02, 0.6)
			zz += 4.0
			k2 += 1
	kit.sofa(p(0, 1.6), PI, 2.4, "leather")
	kit.coffee_table(p(0, 0.4), 0, 1.2, 0.6)
	_pantry(a, b)

## 3 档案中心：塑胶地板、成排钢制档案架装满纸箱，分拣台和推车
func _archive(a: float, b: float):
	_ishell(a, b, "of_lino", "of_wall_grey", "of_ceiling", "steel_dark")
	var xs := []
	var ax := 3.4
	while ax + 0.5 < a - 1.0:
		xs.append(ax)
		ax += 2.0
	for s in [-1, 1]:
		for x in xs:
			var X: float = s * x
			for seg in [[-3.4 if x - 0.45 > CX + 0.4 else HALL + 0.2, 3.0], [4.0, b - 1.2]]:
				var len: float = seg[1] - seg[0]
				var zc: float = (seg[0] + seg[1]) * 0.5
				# 开放式钢货架：角钢立柱每 0.9 米一对，层板带折边，两端有 X 形拉条
				var np := maxi(2, int(len / 0.9) + 1)
				for q in np:
					var pz: float = seg[0] + q * len / (np - 1)
					for e in [-1.0, 1.0]:
						block(X + e * 0.43, pz, 1.1, 0.04, 0.04, 2.2, "steel")
				for e in [-1.0, 1.0]:
					var ez: float = seg[0] if e < 0 else seg[1]
					for d in [-1.0, 1.0]:
						var br: MeshInstance3D = block(X, ez, 1.1, 0.012, 0.012, 2.4, "steel")
						br.rotation.z = d * 0.37
				for j in 5:
					block(X, zc, 0.12 + j * 0.47, 0.9, len, 0.02, "steel")
					for e in [-1.0, 1.0]:
						block(X + e * 0.44, zc, 0.1 + j * 0.47, 0.02, len, 0.05, "steel_dark")
				var body := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(0.9, 2.2, len)
				cs.shape = bs
				body.add_child(cs)
				body.position = p(X, zc, 1.1)
				_add(body)
				var nb := int(len / 0.42)
				for j in 4:
					for q in nb:
						if rng.randf() < 0.12: continue
						var bz: float = seg[0] + (q + 0.5) * len / nb
						var bh := 0.28 + rng.randf() * 0.06
						block(X + rng.randf_range(-0.04, 0.04), bz, 0.135 + j * 0.47 + bh * 0.5, 0.8, 0.36, bh, "cardboard" if rng.randf() < 0.7 else "white_box_0")
	for t in [[0, 1.0], [0, b - 3.0]]:
		kit.dining_table(p(t[0], t[1]), 0, 2.4, 0.9, "of_laminate_grey", false)
		for k in 5:
			block(rng.randf_range(-1.0, 1.0), t[1] + rng.randf_range(-0.3, 0.3), 0.82, 0.38, 0.3, 0.26, "cardboard")
	kit.box_open(Vector3(0.4, 0.3, 0.35), p(1.8, 0.0), 0.4, false)
	_ws(-a + 1.6, -2.6, PI / 2, "of_laminate_grey", "of_screen_amber")
	_ws(a - 1.6, -2.6, -PI / 2, "of_laminate_grey", "of_screen_amber")
	_pantry(a, b)

## 4 律师事务所：胡桃木护墙、绿地毯、沿窗独立办公室，中间法律图书馆和阅读桌
func _law_firm(a: float, b: float):
	_ishell(a, b, "of_carpet_green", "of_walnut", "of_ceiling", "wood_dark")
	var wx := a - 4.2
	for s in [-1, 1]:
		var z0 := -3.4 if wx > CX + 0.4 else HALL
		var z1 := b - 0.25
		var n := maxi(2, int((z1 - z0) / 4.0))
		var rl := (z1 - z0) / n
		var gaps := []
		for k in n:
			gaps.append([k * rl + 0.3, k * rl + 1.2])
		_wall_line(s * wx, z0, s * wx, z1, "of_walnut", gaps, 3.16, 0.12, "brass")
		for k in range(1, n):
			_wall_line(s * wx, z0 + k * rl, s * (a - 0.25), z0 + k * rl, "of_walnut")
		for k in n:
			var zc := z0 + (k + 0.5) * rl
			kit.desk(p(s * (a - 2.0), zc), -s * PI / 2, 1.8, 0.9, "wood_dark")
			kit.office_chair(p(s * (a - 1.2), zc), -s * PI / 2, "leather")
			kit.table_lamp(p(s * (a - 2.1), zc - 0.6, 0.76))
			for e in [-0.45, 0.45]:
				kit.armchair(p(s * (a - 3.3), zc + e * 1.6), s * PI / 2, "leather")
			kit.bookshelf(p(s * (a - 2.2), z0 + (k + 1) * rl - 0.22), PI, 1.8, 2.2, 0.34, "wood_dark", number * 7 + k)
			block(s * (wx + 0.07), zc + 0.6, 1.6, 0.03, 0.7, 0.55, "fab_linen").rotation.y = 0
	# 中间：两排高书架夹着阅读桌，台灯是绿色的银行家灯
	var lz0 := -1.0
	var lz1 := b - 1.6
	for s in [-1, 1]:
		var z := lz0
		while z < lz1 - 1.0:
			kit.bookshelf(p(s * (wx - 0.3), z + 0.6), -s * PI / 2, 1.2, 2.3, 0.34, "wood_dark", int(z * 10) + s)
			z += 1.3
	var tz := 2.6
	while tz < b - 2.5:
		kit.dining_table(p(0, tz), PI / 2, 2.4, 1.1, "wood_dark", false)
		for e in [-1.0, 1.0]:
			kit.dining_chair(p(e * 0.8, tz - 0.5), -e * PI / 2, "wood_dark", "leather")
			kit.dining_chair(p(e * 0.8, tz + 0.5), -e * PI / 2, "wood_dark", "leather")
		kit.begin(p(0, tz, 0.76), 0)
		kit.cyl(0.07, 0.09, 0.03, Vector3(0, 0.015, 0), "brass", 14)
		kit.cyl(0.012, 0.012, 0.32, Vector3(0, 0.18, 0), "brass", 6)
		kit.part(Vector3(0.36, 0.1, 0.16), Vector3(0, 0.36, 0), "sign_green", 0.04)
		for k in 3:
			block(rng.randf_range(-0.3, 0.3), tz + rng.randf_range(-0.8, 0.8), 0.79, 0.24, 0.32, 0.05, "books_%d" % (k % 6))
		tz += 3.4
	# 前台：电梯出来正对，离电梯门近 4 米，接待员面朝电梯
	kit.begin(p(0, -0.2), PI)
	kit.part(Vector3(2.6, 1.05, 0.7), Vector3(0, 0.525, 0), "of_walnut", 0.02)
	kit.part(Vector3(2.7, 0.05, 0.8), Vector3(0, 1.075, 0), "counter", 0.01)
	kit.part(Vector3(2.4, 0.04, 0.02), Vector3(0, 0.9, 0.36), "brass", 0.005)
	kit.collide(Vector3(2.7, 1.1, 0.8), Vector3(0, 0.55, 0))
	kit.office_chair(p(0, 0.6), PI, "leather")
	# 铜字招牌挂在两部小电梯门头上面那条墙上
	block(-4.725, -4.35, 2.97, 2.4, 0.02, 0.26, "brass")
	text(p(-4.725, -4.335, 2.97), "LAW  OFFICES", 0.16, 0.0, Color("3a2a12"), "deco")
	_plant(-1.8, -3.8)
	_plant(1.8, -3.8)
	_pantry(a, b)

## 5 交易大厅：架空地板、成排交易台，每个座位三台显示器和电话转接盘；核心筒上是报价滚动屏
func _trading(a: float, b: float):
	_ishell(a, b, "of_raised", "of_wall_grey", "of_ceiling", "steel_dark")
	var z := HALL + 0.5
	while z < b - 1.4:
		for s in [-1, 1]:
			var x0 := 2.0
			var x1 := a - 0.9
			var L := x1 - x0
			var cx: float = s * (x0 + L * 0.5)
			block(cx, z, 0.74, L, 0.85, 0.04, "of_laminate_grey", true)
			block(cx, z - 0.4, 0.4, L, 0.04, 0.72, "steel_dark")
			block(cx, z - 0.3, 0.72, L, 0.25, 0.04, "steel_dark")
			var seats := int(L / 1.15)
			for k in seats:
				var sx: float = s * (x0 + (k + 0.5) * L / seats)
				_crt(sx - 0.28, z - 0.1, 0.76, 0.0, "of_screen_amber", k % 2 == 0)
				_crt(sx + 0.28, z - 0.1, 0.76, 0.0, "of_screen_green", false)
				# 架高的第三台
				block(sx, z - 0.3, 1.05, 0.5, 0.3, 0.02, "steel_dark")
				_crt(sx, z - 0.28, 1.06, 0.0, "screen_on", false)
				kit.begin(p(sx + 0.05, z + 0.25, 0.76), 0)
				kit.part(Vector3(0.36, 0.05, 0.2), Vector3(0, 0.025, 0), "appliance_dark", 0.01, Vector3(0.15, 0, 0))
				for r in 3:
					kit.part(Vector3(0.3, 0.006, 0.03), Vector3(0, 0.055, -0.05 + r * 0.05), "of_screen_amber", 0.002)
				kit.office_chair(p(sx, z + 0.75), PI + rng.randf_range(-0.5, 0.5), "of_partition")
				if rng.randf() < 0.4:
					block(sx + 0.3, z + 0.2, 0.78, 0.2, 0.28, 0.02, "of_paper")
		z += 2.6
	# 报价滚动屏和各地时钟
	# 报价屏：一条横贯电梯厅的滚动屏在门头上面，两块小屏在洗手间门之间和核心筒两侧墙上
	block(-0.1, -4.32, 2.95, 14.6, 0.06, 0.3, "appliance_dark")
	text(p(-0.1, -4.28, 2.95), "CORN  +2 1/4    SOYBEANS  -3 1/2    WHEAT  +1    T-BONDS  -4/32    PORK BELLIES  +0.85    S&P  +1.40    GOLD  -0.60", 0.13, 0.0, Color("ff5a28"))
	block(4.0, -4.32, 2.2, 1.7, 0.05, 0.5, "appliance_dark")
	text(p(4.0, -4.28, 2.32), "EURODOLLAR  -0.02", 0.11, 0.0, Color("5aff8a"))
	text(p(4.0, -4.28, 2.12), "CATTLE  +0.35", 0.11, 0.0, Color("ff5a28"))
	# 各地时钟挂在核心筒西侧墙上
	var cities := ["CHICAGO", "NEW YORK", "LONDON", "TOKYO"]
	for k in 4:
		_clock(-7.74, -9.15 + k * 0.9, 1.75, -PI / 2, cities[k])
	_pantry(a, b)

## 6 报社编辑部：旧地毯、面对面拼起来的办公桌岛、打字机和显示器、到处是纸
func _newsroom(a: float, b: float):
	_ishell(a, b, "of_carpet_worn", "of_wall_beige")
	var xs := []
	var cx0 := 4.2
	while cx0 + 1.9 < a - 1.0:
		xs.append(cx0)
		cx0 += 3.8
	for s in [-1, 1]:
		for cx in xs:
			var cz := -2.0 if cx - 1.75 > CX + 0.4 else HALL + 1.4
			while cz + 1.2 < b - 1.0:
				for k in 3:
					var dx: float = s * cx + (k - 1) * 1.15
					for f in [-1.0, 1.0]:
						var yaw := 0.0 if f > 0 else PI
						kit.desk(p(dx, cz + f * 0.42), yaw, 1.1, 0.8, "of_laminate")
						var ch := Vector3(dx, 0, cz + f * 1.1)
						kit.office_chair(p(ch.x, ch.z), yaw + PI + rng.randf_range(-0.6, 0.6), "of_partition")
						if rng.randf() < 0.5:
							_crt(dx - 0.1, cz + f * 0.36, 0.76, yaw, "of_screen_green", true)
						else:
							# 打字机
							kit.begin(p(dx, cz + f * 0.3, 0.76), yaw)
							kit.part(Vector3(0.44, 0.1, 0.36), Vector3(0, 0.05, 0), "appliance_dark", 0.03)
							kit.part(Vector3(0.48, 0.06, 0.06), Vector3(0, 0.15, -0.12), "appliance_dark", 0.02)
							kit.part(Vector3(0.2, 0.15, 0.005), Vector3(0, 0.21, -0.1), "of_paper", 0.001, Vector3(-0.3, 0, 0))
						for q in rng.randi_range(2, 6):
							var sh: MeshInstance3D = block(dx + rng.randf_range(-0.4, 0.4), cz + f * rng.randf_range(0.2, 0.6), 0.77 + q * 0.008, 0.22, 0.3, 0.007, "of_paper")
							sh.rotation.y = rng.randf() * TAU
				cz += 3.0
		# 窗边的排版灯台（斜面）
		for k in 2:
			var tz := 1.0 + k * 4.0
			if tz > b - 2.0: break
			kit.begin(p(s * (a - 1.0), tz), -s * PI / 2)
			kit.part(Vector3(1.4, 0.06, 0.9), Vector3(0, 0.92, 0), "of_screen_amber", 0.01, Vector3(0.25, 0, 0))
			kit.part(Vector3(1.4, 0.8, 0.7), Vector3(0, 0.4, 0.05), "of_laminate_grey", 0.02)
			kit.collide(Vector3(1.4, 0.95, 0.9), Vector3(0, 0.47, 0))
	# 软木板和剪报、各地时钟、悬挂的部门牌
	block(4.0, -4.34, 1.7, 1.6, 0.03, 1.0, "cardboard")
	for k in 9:
		block(4.0 + rng.randf_range(-0.65, 0.65), -4.32, 1.7 + rng.randf_range(-0.38, 0.38), 0.2, 0.01, 0.26, "of_paper")
	# 第二块软木板挂在核心筒西侧墙上
	block(-7.735, -7.8, 1.7, 0.03, 1.6, 1.0, "cardboard")
	for k in 9:
		block(-7.755, -7.8 + rng.randf_range(-0.65, 0.65), 1.7 + rng.randf_range(-0.38, 0.38), 0.01, 0.2, 0.26, "of_paper")
	block(0, 2.0, 2.75, 1.6, 0.04, 0.36, "appliance_dark")
	text(p(0, 2.025, 2.75), "CITY  DESK", 0.16)
	text(p(0, 1.975, 2.75), "CITY  DESK", 0.16, PI)
	_clock(4.0, -4.32, 2.62, 0.0)
	for k in 8:
		var nz := rng.randf_range(-3.0, b - 1.0)
		var sh: MeshInstance3D = block(rng.randf_range(-1.4, 1.4), nz, 0.006, 0.56, 0.4, 0.008, "of_paper")
		sh.rotation.y = rng.randf() * TAU
	_pantry(a, b)

## 7 酒店客房层：中间走廊，两侧客房（卫生间靠走廊、床靠隔墙、书桌靠窗）
func _hotel(a: float, b: float):
	_ishell(a, b, "of_carpet_hotel", "of_hotel_wall", "house_ceiling", "wood_dark")
	var z0 := HALL
	var z1 := b - 0.25
	var n := maxi(2, int((z1 - z0) / 4.2))
	var rl := (z1 - z0) / n
	for s in [-1, 1]:
		var gaps := []
		for k in n:
			gaps.append([k * rl + 2.35, k * rl + 3.3])
		_wall_line(s * 1.3, z0, s * 1.3, z1, "of_hotel_wall", gaps, 3.16, 0.12, "wood_dark")
		_wall_line(s * 1.3, z0, s * (a - 0.25), z0, "of_hotel_wall")
		for k in range(1, n):
			_wall_line(s * 1.3, z0 + k * rl, s * (a - 0.25), z0 + k * rl, "of_hotel_wall")
		for k in n:
			var r0 := z0 + k * rl
			var r1 := r0 + rl
			# 卫生间：靠走廊的一角
			_wall_line(s * 1.3, r0 + 2.25, s * 3.7, r0 + 2.25, "of_wall_white", [[1.5, 2.3]] if s > 0 else [[0.1, 0.9]])
			_wall_line(s * 3.7, r0, s * 3.7, r0 + 2.25, "of_wall_white")
			kit.bathtub(p(s * 2.5, r0 + 0.45), 0, 2.0, 0.72)
			kit.toilet(p(s * 3.3, r0 + 1.55), -s * PI / 2)
			kit.vanity(p(s * 1.62, r0 + 1.6), s * PI / 2, 0.8)
			# 卧室
			var bx: float = s * (a * 0.5 + 1.6)
			kit.bed(p(bx, r1 - 1.15), PI, 1.6, 2.0, "pillow")
			for e in [-1.0, 1.0]:
				kit.nightstand(p(bx + e * 1.12, r1 - 0.3), PI)
				kit.table_lamp(p(bx + e * 1.12, r1 - 0.3, 0.57))
			block(bx, r1 - 0.08, 1.55, 1.9, 0.04, 0.9, "of_walnut")
			kit.dresser(p(bx, r0 + 0.28), 0, 1.4, 0.8, 0.5, "of_walnut")
			kit.crt_tv(p(bx, r0 + 0.25, 0.8), 0)
			kit.desk(p(s * (a - 0.9), r0 + rl * 0.5), -s * PI / 2, 1.2, 0.6, "of_walnut")
			kit.office_chair(p(s * (a - 1.55), r0 + rl * 0.5), s * PI / 2, "fabric_green")
			kit.armchair(p(s * (a - 1.2), r1 - 1.0), -s * PI / 2 + s * 0.6, "fabric_beige")
			kit.floor_lamp(p(s * (a - 0.6), r1 - 0.4))
			# 走廊墙上的房号和壁灯
			var num := "%d%02d" % [number, k * 2 + (1 if s > 0 else 2)]
			var nz := r0 + 3.55
			text(p(s * 1.23, nz, 1.6), num, 0.1, -s * PI / 2, Color("d9b56a"))
			block(s * 1.23, r0 + 1.0, 2.1, 0.06, 0.16, 0.24, "window_warm")
	_water_cooler(CX + 0.35, -6.0, PI / 2)
	if b > 10.5:
		for k in 4:
			kit.bookshelf(p(-6.0 + k * 1.3, -b + 0.4), 0, 1.2, 2.0, 0.45, "steel", 70 + k)

## 调试：找大堂里会闪烁的面（同一平面、同一朝向、互相重叠、材质不同）。环境变量 ZFIGHT=楼号 时运行。
func _zfight_check(root: Node3D, extra := []) -> void:
	var boxes := []
	var stack: Array = [[root, Transform3D.IDENTITY]]
	for r: Node3D in extra:
		stack.append([r, r.transform])
	var y_lo := y - 0.6
	var y_hi := y + PITCH + 0.6
	while stack.size() > 0:
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var t: Transform3D = it[1]
		for c in n.get_children():
			if c is Node3D:
				var ct: Transform3D = t * (c as Node3D).transform
				stack.append([c, ct])
				var mi := c as MeshInstance3D
				if mi and mi.mesh and (mi.mesh is BoxMesh or extra.size() > 0):
					# 只认轴对齐的（转了非 90° 角的件 AABB 不是它的真实面）
					var bs := ct.basis.orthonormalized()
					var aligned := true
					for v in [bs.x, bs.y, bs.z]:
						if maxf(maxf(absf(v.x), absf(v.y)), absf(v.z)) < 0.999: aligned = false
					if not aligned: continue
					var bb: AABB = ct * mi.mesh.get_aabb()
					if extra.size() > 0 and (bb.end.y < y_lo or bb.position.y > y_hi): continue
					var m: Material = mi.material_override
					boxes.append([bb.position - base - Vector3(0, y, 0), bb.end - base - Vector3(0, y, 0), m])
	print("ZF ", "floor" if extra.size() > 0 else "lobby", " ", number, " style ", style, " y ", y, " boxes ", boxes.size())
	var keyof := {}
	var md: Dictionary = host._mats
	for k in md.keys():
		keyof[md[k]] = k
	var tol := 0.0008
	var glass_m: Material = host._mat("window_clear")
	var hits := 0
	boxes.sort_custom(func(a1, b1): return a1[0].x < b1[0].x)
	for i in boxes.size():
		var A: Array = boxes[i]
		for j in range(i + 1, boxes.size()):
			var B: Array = boxes[j]
			if B[0].x > A[1].x + tol: break
			if A[2] == B[2]: continue
			for ax in 3:
				var o1 := (ax + 1) % 3
				var o2 := (ax + 2) % 3
				var ov1: float = minf(A[1][o1], B[1][o1]) - maxf(A[0][o1], B[0][o1])
				var ov2: float = minf(A[1][o2], B[1][o2]) - maxf(A[0][o2], B[0][o2])
				if ov1 < 0.005 or ov2 < 0.005: continue
				for side in 2:
					var va: float = A[side][ax]
					var vb: float = B[side][ax]
					if absf(va - vb) < tol:
						# 有别的实体把这块重叠面整块盖住（看不见）就不算
						var r0 := Vector3(maxf(A[0].x, B[0].x), maxf(A[0].y, B[0].y), maxf(A[0].z, B[0].z))
						var r1 := Vector3(minf(A[1].x, B[1].x), minf(A[1].y, B[1].y), minf(A[1].z, B[1].z))
						var hidden := false
						for C in boxes:
							if C == A or C == B or C[2] == glass_m: continue
							if side == 1:
								if C[0][ax] > va + tol or C[1][ax] < va + 0.001: continue
							else:
								if C[1][ax] < va - tol or C[0][ax] > va - 0.001: continue
							if C[0][o1] <= r0[o1] + 0.001 and C[1][o1] >= r1[o1] - 0.001 and C[0][o2] <= r0[o2] + 0.001 and C[1][o2] >= r1[o2] - 0.001:
								hidden = true
								break
						if hidden: continue
						hits += 1
						if hits <= 400:
							var c: Vector3 = (A[0] + A[1]) * 0.5
							print("ZF ax%d %s=%.3f  A[%s..%s] %s  B[%s..%s] %s" % [ax, "+" if side else "-", va, str(A[0].snapped(Vector3.ONE * 0.01)), str(A[1].snapped(Vector3.ONE * 0.01)), keyof.get(A[2], "?"), str(B[0].snapped(Vector3.ONE * 0.01)), str(B[1].snapped(Vector3.ONE * 0.01)), keyof.get(B[2], "?")])
	print("ZF hits ", hits)


## 大堂索引牌上的租户（全部是编的通用名字，不对应真实公司）。每层按楼层用途配一到三家，按名字排序
func _tenants() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = number * 7919 + 11
	var sur := ["ABBOTT", "BAUER", "CARLSON", "DVORAK", "ELLISON", "FISCHER", "GRADY", "HALVORSEN", "IVERSON", "JANKOWSKI", "KOVAC", "LINDQVIST", "MORROW", "NOVAK", "O'BRIEN", "PETERSEN", "QUINLAN", "RUZICKA", "SORENSEN", "THORNTON", "UNDERWOOD", "VANCE", "WHITAKER", "YATES", "ZIELINSKI", "BRANDT", "COONEY", "HAGEN", "MAREK", "STRAND"]
	var word := ["MIDWEST", "LAKESHORE", "PRAIRIE", "GREAT LAKES", "NORTHERN", "UNION", "CENTRAL", "HARBOR", "CRESTLINE", "MERIDIAN", "KEYSTONE", "BEACON"]
	var S := func() -> String: return sur[r.randi() % sur.size()]
	var Wd := func() -> String: return word[r.randi() % word.size()]
	# 占好几层的单位（报社、酒店、会议中心、档案库、交易所、律所）整栋楼只有一家，牌子上只列一行、写最低那层的房号；
	# 联合办公和小办公室每层换不同的租户
	var whole := {
		"会议中心": "CONFERENCE CENTER",
		"档案中心": Wd.call() + " RECORDS STORAGE",
		"律师事务所": S.call() + ", " + S.call() + " & " + S.call(),
		"交易大厅": Wd.call() + " COMMODITIES CO.",
		"报社编辑部": "THE " + Wd.call() + " DAILY LEDGER",
		"酒店客房": Wd.call() + " ARMS HOTEL",
	}
	var out := []
	var seen := {}
	var names_used := {}
	for i in range(1, stops.size()):
		var fl := i + 1
		var kind: String = names[i]
		if whole.has(kind):
			if not seen.has(kind):
				seen[kind] = true
				out.append([whole[kind], str(fl * 100 + 1)])
			continue
		var list := []
		match kind:
			"联合办公":
				list = [Wd.call() + " MUTUAL INSURANCE", S.call() + " & " + S.call() + " ASSOC.", Wd.call() + " FREIGHT LINES"]
			"独立办公室":
				list = [S.call() + " ACCOUNTING", S.call() + " ARCHITECTS", "DR. " + S.call() + ", DENTIST", S.call() + " TRAVEL BUREAU"]
			_:
				list = [S.call() + " & CO."]
		var n := r.randi_range(1, mini(3, list.size()))
		for k in n:
			# 同名的公司只列一次（随机拼出来的名字可能撞）
			if names_used.has(list[k]): continue
			names_used[list[k]] = true
			out.append([list[k], str(fl * 100 + 1 + k * r.randi_range(2, 6))])
	out.append(["BUILDING MANAGEMENT", "201"])
	out.sort_custom(func(x, y2): return x[0] < y2[0])
	return out
