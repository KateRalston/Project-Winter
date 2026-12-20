extends RefCounted
## 程序生成的“多边形低模”家具：所有零件都是倒角方块（边角切一刀）或少边数的圆柱，
## 不用外部模型。用法（在 villa_builder.gd 里）：
##   var kit := Kit.new(self, _mat)
##   kit.sofa(Vector3(u, 地面高, v), 朝向, 长度, "fabric_green")
## 朝向 yaw：家具正面朝本地 +Z。0 = 面朝 +v，PI = 面朝 -v，PI/2 = 面朝 +u，-PI/2 = 面朝 -u。
## pos 是家具占地中心在地面上的点。

const Products := preload("res://scripts/world/products.gd")

static var _cache := {}
static var _cylinder_meshes: Dictionary = {}

var host: Node3D
var mat: Callable          # func(key: String) -> Material
var _root: Node3D          # 当前正在拼的家具


func _init(h: Node3D, m: Callable) -> void:
	host = h
	mat = m


# ================================================================ 基础零件

## 倒角方块网格（平直法线，低模质感）。r 是切角大小。
static func bevel_mesh(size: Vector3, r: float) -> ArrayMesh:
	# 圆角方块：6 个平面 + 12 条棱（每条按圆弧分 seg 段）+ 8 个角（三角网），法线平滑。
	# 只在需要弯的地方加三角形：1/2/3 段分别 132/276/468 个顶点（旧的网格拓扑是 324/900/1764）。
	var key := "%s|%.3f" % [str(size.snapped(Vector3.ONE * 0.001)), r]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	var rr := clampf(r, 0.002, minf(h.x, minf(h.y, h.z)) * 0.95)
	var seg := 3 if rr >= 0.06 else (2 if rr >= 0.025 else (1 if rr >= 0.006 else 0))
	if seg == 0:
		rr = 0.0      # 不到 6 毫米的圆角看不出来：直接是方块
	var core := h - Vector3.ONE * rr
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	# 一个三角形：pts 是 [位置, 法线]，按 Godot 顺时针为正面自动排序
	var tri := func(p0: Array, p1: Array, p2: Array) -> void:
		var fn: Vector3 = (p1[0] - p0[0]).cross(p2[0] - p0[0])
		if fn.length_squared() < 1e-16:
			return
		var order := [p0, p1, p2] if fn.dot(p0[1] + p1[1] + p2[1]) < 0.0 else [p0, p2, p1]
		for v in order:
			st.set_normal(v[1])
			st.add_vertex(v[0])
	var pt := func(c: Vector3, n: Vector3) -> Array:
		return [c + n * rr, n]
	for a in 3:
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		var ea: Vector3 = axes[a]
		var eb: Vector3 = axes[b]
		var ec: Vector3 = axes[c]
		for sa in [-1.0, 1.0]:
			# 平面
			var n: Vector3 = ea * sa
			var q := []
			for corner in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				q.append(pt.call(ea * sa * core[a] + eb * corner[0] * core[b] + ec * corner[1] * core[c], n))
			tri.call(q[0], q[1], q[2])
			tri.call(q[0], q[2], q[3])
		if seg == 0:
			continue
		# 沿 a 方向的 4 条棱
		for sb in [-1.0, 1.0]:
			for sc in [-1.0, 1.0]:
				var lo: Vector3 = -ea * core[a] + eb * sb * core[b] + ec * sc * core[c]
				var hi: Vector3 = ea * core[a] + eb * sb * core[b] + ec * sc * core[c]
				for k in seg:
					var d0: Vector3 = (eb * sb * (seg - k) + ec * sc * k).normalized()
					var d1: Vector3 = (eb * sb * (seg - k - 1) + ec * sc * (k + 1)).normalized()
					var v00: Array = pt.call(lo, d0)
					var v01: Array = pt.call(lo, d1)
					var v10: Array = pt.call(hi, d0)
					var v11: Array = pt.call(hi, d1)
					tri.call(v00, v10, v11)
					tri.call(v00, v11, v01)
	if seg > 0:
		# 8 个角：八分之一球面，按 (seg-i-j, i, j) 权重铺三角网，边界和棱的分段一致
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var cc := Vector3(sx * core.x, sy * core.y, sz * core.z)
					var dir := func(i: int, j: int) -> Vector3:
						return Vector3(sx * (seg - i - j), sy * i, sz * j).normalized()
					for i in seg:
						for j in seg - i:
							tri.call(pt.call(cc, dir.call(i, j)), pt.call(cc, dir.call(i + 1, j)), pt.call(cc, dir.call(i, j + 1)))
							if i + j + 2 <= seg:
								tri.call(pt.call(cc, dir.call(i + 1, j)), pt.call(cc, dir.call(i + 1, j + 1)), pt.call(cc, dir.call(i, j + 1)))
	var cpu := st.commit_to_arrays()     # 合批时直接用这份 CPU 数据，不用从显卡读回
	st.index()
	var m := st.commit()
	_cache[key] = m
	preload("res://scripts/world/static_batches.gd").cpu[m] = [cpu[Mesh.ARRAY_VERTEX], cpu[Mesh.ARRAY_NORMAL], null]
	return m


## 开始拼一件家具：建一个根节点，之后的零件都用它的本地坐标
func begin(pos: Vector3, yaw: float) -> Node3D:
	_root = Node3D.new()
	_root.position = pos
	_root.rotation.y = yaw
	host.add_child(_root)
	return _root


## 倒角方块零件。pos 是零件中心（本地坐标）。r < 0 时自动取一个合适的切角。
func part(size: Vector3, pos: Vector3, key: String, r := -1.0, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var rr := r if r >= 0.0 else minf(0.022, minf(size.x, minf(size.y, size.z)) * 0.3)
	mi.mesh = bevel_mesh(size, rr)
	mi.set_meta("box", size)     # 街道物件拼完后按这个尺寸在顶面盖雪（street_kit.finish）
	mi.material_override = mat.call(key)
	mi.position = pos
	mi.rotation = rot
	_root.add_child(mi)
	return mi


## 少边数圆柱（也可以做锥形腿）。pos 是中心。
func cyl(r_top: float, r_bot: float, h: float, pos: Vector3, key: String, sides := 8, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var dimensions := Vector4(r_top, r_bot, h, sides)
	var cm: CylinderMesh = _cylinder_meshes.get(dimensions)
	if cm == null:
		cm = CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bot
		cm.height = h
		cm.radial_segments = sides
		cm.rings = 0
		_cylinder_meshes[dimensions] = cm
	mi.mesh = cm
	mi.material_override = mat.call(key)
	mi.position = pos
	mi.rotation = rot
	_root.add_child(mi)
	return mi


## 整件家具一个碰撞盒
static func guard(parent: Node3D, start: Vector3, end: Vector3, height := 0.98) -> void:
	# 底边随踏步上升，端面竖直，避免斜盒在梯口伸出。
	var across := (end - start).cross(Vector3.UP).normalized() * 0.045
	var corners := PackedVector3Array()
	for point in [start, end]:
		for offset in [-across, across]:
			corners.append(point + offset - Vector3.UP * 0.04)
			corners.append(point + offset + Vector3.UP * height)
	var hull := ConvexPolygonShape3D.new()
	hull.points = corners
	var body := StaticBody3D.new()
	body.add_to_group("guardrails")
	var shape := CollisionShape3D.new()
	shape.shape = hull
	body.add_child(shape)
	parent.add_child(body)


## 在当前 _root 里放一件精细小物件（products.gd：原点底面中心，正面朝本地 +Z）
func _item(kind: String, design: int, lp: Vector3, yaw := 0.0) -> MeshInstance3D:
	var mi := Products.make(kind, design)
	mi.set_meta("loot_item",preload("res://scripts/world/item_catalog.gd").product(kind,design))   # 新鲜食物在 loot_world 里过滤掉
	mi.position = lp
	mi.rotation.y = yaw
	_root.add_child(mi)
	return mi


## 按家具位置定下来的随机数（同一个位置每次生成都一样）
func _prng(pos: Vector3) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(pos.snapped(Vector3.ONE * 0.01))
	return r


func collide(size: Vector3, center: Vector3, rot := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	shape.position = center
	shape.rotation = rot
	body.add_child(shape)
	_root.add_child(body)


## 四条锥形腿。w、d 是腿外沿的跨度，h 是腿高
func _legs(w: float, d: float, h: float, r: float, key: String, sides := 8) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(r, r * 0.65, h, Vector3(sx * (w * 0.5 - r), h * 0.5, sz * (d * 0.5 - r)), key, sides)


## 抽屉/柜门面板：一块稍微凸出的板 + 一个把手
func _drawer(w: float, h: float, center: Vector3, wood: String, knob := "brass", knob_round := false) -> void:
	part(Vector3(w, h, 0.02), center + Vector3(0, 0, 0.01), wood, 0.006)
	if knob_round:
		cyl(0.018, 0.018, 0.025, center + Vector3(0, 0, 0.032), knob, 8, Vector3(PI * 0.5, 0, 0))
	else:
		part(Vector3(minf(w * 0.35, 0.14), 0.018, 0.022), center + Vector3(0, 0, 0.032), knob, 0.006)


# ================================================================ 客厅家具

func sofa(pos: Vector3, yaw: float, length: float, fabric: String, legs := "wood_dark") -> void:
	begin(pos, yaw)
	var d := 0.92
	var arm_w := 0.2
	var inner := length - arm_w * 2.0
	# 底座
	part(Vector3(length, 0.24, d), Vector3(0, 0.22, 0), fabric, 0.03)
	# 坐垫（2~3 块，鼓一点）
	var n := 3 if length > 2.0 else 2
	var cw := inner / n
	for i in n:
		var x := -inner * 0.5 + cw * (i + 0.5)
		part(Vector3(cw - 0.02, 0.16, d - 0.22), Vector3(x, 0.42, 0.08), fabric, 0.06)
		# 靠背垫，往后仰一点
		part(Vector3(cw - 0.02, 0.48, 0.2), Vector3(x, 0.68, -d * 0.5 + 0.2), fabric, 0.07, Vector3(-0.18, 0, 0))
	# 靠背
	part(Vector3(length, 0.55, 0.16), Vector3(0, 0.6, -d * 0.5 + 0.08), fabric, 0.05)
	# 带包边的斜靠枕
	for side in [-1.0, 1.0]:
		var p := Vector3(side * (inner * 0.5 - 0.24), 0.714, -0.025)
		var tilt := Vector3(-0.24, -side * 0.23, side * 0.19)
		part(Vector3(0.416, 0.405, 0.12), p, "wood_dark", 0.052, tilt)
		part(Vector3(0.402, 0.39, 0.18), p, "fabric_beige" if fabric == "fabric_green" else "fabric_green", 0.078, tilt)
	# 扶手：方块 + 顶上一条圆滚
	for s in [-1.0, 1.0]:
		var ax: float = s * (length * 0.5 - arm_w * 0.5)
		part(Vector3(arm_w, 0.36, d), Vector3(ax, 0.46, 0), fabric, 0.05)
		cyl(0.11, 0.11, d, Vector3(ax, 0.64, 0), fabric, 10, Vector3(PI * 0.5, 0, 0))
	_legs(length - 0.1, d - 0.1, 0.1, 0.03, legs)
	collide(Vector3(length, 0.85, d), Vector3(0, 0.42, 0))


func armchair(pos: Vector3, yaw: float, fabric: String, legs := "wood_dark") -> void:
	begin(pos, yaw)
	var w := 0.86
	var d := 0.86
	part(Vector3(w, 0.24, d), Vector3(0, 0.22, 0), fabric, 0.03)
	part(Vector3(w - 0.36, 0.16, d - 0.22), Vector3(0, 0.42, 0.08), fabric, 0.06)
	part(Vector3(w, 0.62, 0.18), Vector3(0, 0.63, -d * 0.5 + 0.09), fabric, 0.06, Vector3(-0.1, 0, 0))
	for s in [-1.0, 1.0]:
		var ax: float = s * (w * 0.5 - 0.09)
		part(Vector3(0.18, 0.32, d), Vector3(ax, 0.46, 0), fabric, 0.05)
		cyl(0.095, 0.095, d, Vector3(ax, 0.62, 0), fabric, 10, Vector3(PI * 0.5, 0, 0))
	_legs(w - 0.08, d - 0.08, 0.1, 0.028, legs)
	collide(Vector3(w, 0.85, d), Vector3(0, 0.42, 0))


func coffee_table(pos: Vector3, yaw: float, w: float, d: float, wood := "wood_dark", h := 0.44) -> void:
	begin(pos, yaw)
	part(Vector3(w, 0.045, d), Vector3(0, h - 0.022, 0), wood, 0.015)
	# 精装书和杯垫
	part(Vector3(0.22, 0.038, 0.28), Vector3(-w * 0.22, h + 0.02, 0), "pillow", 0.004, Vector3(0, 0.13, 0))
	part(Vector3(0.228, 0.007, 0.286), Vector3(-w * 0.22, h + 0.042, 0), "fabric_green", 0.002, Vector3(0, 0.13, 0))
	cyl(0.081, 0.081, 0.009, Vector3(w * 0.22, h + 0.005, 0), "wood", 12)
	_item("mug", 0, Vector3(w * 0.22, h + 0.01, 0), 0.7)
	part(Vector3(0.05, 0.018, 0.17), Vector3(w * 0.05, h + 0.009, d * 0.2), "plastic_black", 0.006, Vector3(0, 0.4, 0))   # 电视遥控器
	for k in 5:
		part(Vector3(0.008, 0.003, 0.008), Vector3(w * 0.05 + (k % 2) * 0.016 - 0.008, h + 0.0185, d * 0.2 - 0.03 + (k / 2) * 0.025), "porcelain", 0.0)
	# 桌裙
	part(Vector3(w - 0.1, 0.07, d - 0.1), Vector3(0, h - 0.08, 0), wood, 0.01)
	# 下层隔板
	part(Vector3(w - 0.16, 0.025, d - 0.16), Vector3(0, 0.12, 0), wood, 0.008)
	_legs(w - 0.06, d - 0.06, h - 0.045, 0.028, wood)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func side_table(pos: Vector3, yaw: float, wood := "wood_dark") -> void:
	begin(pos, yaw)
	cyl(0.27, 0.27, 0.035, Vector3(0, 0.57, 0), wood, 12)
	cyl(0.03, 0.04, 0.5, Vector3(0, 0.3, 0), wood, 8)
	cyl(0.18, 0.2, 0.04, Vector3(0, 0.02, 0), wood, 12)
	collide(Vector3(0.5, 0.6, 0.5), Vector3(0, 0.3, 0))


func table_lamp(pos: Vector3) -> void:
	begin(pos, 0.0)
	cyl(0.07, 0.08, 0.03, Vector3(0, 0.015, 0), "brass", 10)
	cyl(0.06, 0.085, 0.2, Vector3(0, 0.13, 0), "porcelain", 10)
	cyl(0.012, 0.012, 0.12, Vector3(0, 0.29, 0), "brass", 6)
	cyl(0.1, 0.16, 0.2, Vector3(0, 0.42, 0), "lamp_shade", 16)
	# 灯罩底下看得见的灯泡（黑色灯罩也靠它亮）
	cyl(0.028, 0.028, 0.05, Vector3(0, 0.335, 0), "lamp_bulb", 10)
	cyl(0.13, 0.13, 0.002, Vector3(0, 0.318, 0), "lamp_bulb", 16)
	lamp_light(Vector3(0, 0.36, 0), 1.1, 4.2)
	no_shadow()


func floor_lamp(pos: Vector3) -> void:
	begin(pos, 0.0)
	cyl(0.15, 0.17, 0.035, Vector3(0, 0.018, 0), "steel", 12)
	cyl(0.014, 0.014, 1.45, Vector3(0, 0.76, 0), "brass", 6)
	cyl(0.15, 0.24, 0.32, Vector3(0, 1.55, 0), "lamp_shade", 16)
	cyl(0.2, 0.2, 0.002, Vector3(0, 1.388, 0), "lamp_bulb", 16)
	collide(Vector3(0.3, 1.7, 0.3), Vector3(0, 0.85, 0))
	lamp_light(Vector3(0, 1.45, 0), 1.4, 4.8)
	no_shadow()


## 灯具自己不投影（否则灯罩/吊臂挡住自己的光，在天花板上投出大片黑影）
func no_shadow() -> void:
	for c in _root.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 室内灯的真实光源。先关着，由 main.gd 的 _update_room_lamps 按离玩家远近打开，
## 最近的几盏才开影子（否则光会穿墙照到隔壁和屋外的雪地上）。
var panel_lights:Array=[]
func lamp_light(lp: Vector3, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = lp
	l.light_color = Color(1.0, 0.76, 0.5)
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.light_specular = 0.4
	l.shadow_enabled = false
	l.shadow_bias = 0.06
	l.shadow_normal_bias = 1.5
	l.distance_fade_enabled = true
	l.distance_fade_begin = 20.0
	l.distance_fade_length = 4.0
	l.distance_fade_shadow = 12.0
	l.visible = false
	l.add_to_group("room_lamp", true)
	_root.add_child(l)
	panel_lights.append(l)
	return l


func tv_stand(pos: Vector3, yaw: float, w: float, h: float, d: float) -> void:
	begin(pos, yaw)
	part(Vector3(w, h - 0.08, d), Vector3(0, (h - 0.08) * 0.5 + 0.08, 0), "wood_dark", 0.02)
	part(Vector3(w + 0.03, 0.03, d + 0.03), Vector3(0, h - 0.015, 0), "wood_dark", 0.01)
	# 两扇柜门 + 中间开放格
	for s in [-1.0, 1.0]:
		_drawer(w * 0.3, h - 0.2, Vector3(s * w * 0.33, (h + 0.08) * 0.5, d * 0.5), "wood", "brass", true)
	part(Vector3(w * 0.3, h - 0.22, 0.02), Vector3(0, (h + 0.08) * 0.5, d * 0.5 - 0.1), "appliance_dark", 0.005)
	_legs(w - 0.04, d - 0.04, 0.08, 0.025, "wood_dark", 6)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


## 八十年代的显像管电视：前面方，后面收成一个梯形屁股
func crt_tv(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.72, 0.56, 0.16), Vector3(0, 0.28, 0.12), "tv", 0.03)
	cyl(0.2, 0.32, 0.3, Vector3(0, 0.27, -0.1), "tv", 4, Vector3(-PI * 0.5, PI * 0.25, 0))
	part(Vector3(0.52, 0.4, 0.02), Vector3(-0.06, 0.29, 0.205), "glass_dark", 0.04)
	for k in 3:
		cyl(0.018, 0.018, 0.02, Vector3(0.27, 0.42 - k * 0.07, 0.205), "chrome", 8, Vector3(PI * 0.5, 0, 0))


func bookshelf(pos: Vector3, yaw: float, w: float, h: float, d: float, wood := "wood_dark", seed := 0) -> void:
	begin(pos, yaw)
	var t := 0.03
	for s in [-1.0, 1.0]:
		part(Vector3(t, h, d), Vector3(s * (w * 0.5 - t * 0.5), h * 0.5, 0), wood, 0.008)
	part(Vector3(w + 0.03, t, d + 0.02), Vector3(0, h - t * 0.5, 0), wood, 0.01)
	part(Vector3(w, 0.08, d), Vector3(0, 0.04, 0), wood, 0.008)
	part(Vector3(w - 0.02, h - 0.04, 0.01), Vector3(0, h * 0.5, -d * 0.5 + 0.005), wood, 0.003)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 7
	var shelves := maxi(int((h - 0.1) / 0.38), 1)
	var gap := (h - 0.1) / shelves
	for k in shelves:
		var sy := 0.08 + k * gap
		if k > 0:
			part(Vector3(w - t * 2.0, 0.022, d - 0.02), Vector3(0, sy, 0.0), wood, 0.005)
		# 一格一格放书：宽窄高矮不一，偶尔歪一本
		var x := -w * 0.5 + t + 0.01
		while x < w * 0.5 - t - 0.06:
			var bw := rng.randf_range(0.025, 0.06)
			if rng.randf() < 0.12:
				x += rng.randf_range(0.05, 0.15)
				continue
			var bh := minf(rng.randf_range(0.2, 0.3), gap - 0.05)
			var lean := 0.0
			if rng.randf() < 0.08:
				lean = 0.25
			part(Vector3(bw, bh, d * rng.randf_range(0.7, 0.85)), Vector3(x + bw * 0.5, sy + 0.011 + bh * 0.5, 0.0), "books_%d" % rng.randi_range(0, 5), 0.004, Vector3(0, 0, lean))
			x += bw + 0.002
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func piano(pos: Vector3, yaw: float, w: float) -> void:
	begin(pos, yaw)
	var d := 0.6
	part(Vector3(w, 1.25, 0.32), Vector3(0, 0.625, -d * 0.5 + 0.16), "piano", 0.02)
	part(Vector3(w, 0.06, d), Vector3(0, 0.74, 0), "piano", 0.015)
	part(Vector3(w - 0.12, 0.025, 0.15), Vector3(0, 0.78, 0.14), "porcelain", 0.004)
	var n := int((w - 0.16) / 0.06)
	for k in n:
		if k % 7 in [0, 1, 3, 4, 5]:
			part(Vector3(0.022, 0.02, 0.09), Vector3(-w * 0.5 + 0.1 + k * 0.06 + 0.03, 0.8, 0.11), "piano", 0.003)
	for s in [-1.0, 1.0]:
		part(Vector3(0.06, 0.74, 0.08), Vector3(s * (w * 0.5 - 0.04), 0.37, d * 0.5 - 0.06), "piano", 0.015)
	part(Vector3(w * 0.6, 0.48, 0.35), Vector3(0, 0.24, d * 0.5 + 0.35), "piano", 0.02)   # 琴凳
	collide(Vector3(w, 1.25, d), Vector3(0, 0.625, 0))


# ================================================================ 桌椅

func desk(pos: Vector3, yaw: float, w: float, d: float, wood := "wood_dark") -> void:
	begin(pos, yaw)
	var h := 0.76
	part(Vector3(w, 0.04, d), Vector3(0, h - 0.02, 0), wood, 0.012)
	# 右边一个三层抽屉柜，左边两条腿
	var pw := 0.42
	var px := w * 0.5 - pw * 0.5 - 0.02
	part(Vector3(pw, h - 0.06, d - 0.06), Vector3(px, (h - 0.06) * 0.5 + 0.02, 0), wood, 0.012)
	for k in 3:
		_drawer(pw - 0.05, 0.19, Vector3(px, 0.15 + k * 0.22, (d - 0.06) * 0.5), wood)
	for sz in [-1.0, 1.0]:
		cyl(0.025, 0.02, h - 0.04, Vector3(-w * 0.5 + 0.06, (h - 0.04) * 0.5, sz * (d * 0.5 - 0.06)), wood, 8)
	part(Vector3(w - pw - 0.1, 0.25, 0.02), Vector3(-pw * 0.5, h - 0.17, -d * 0.5 + 0.04), wood, 0.005)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func office_chair(pos: Vector3, yaw: float, leather := "leather") -> void:
	begin(pos, yaw)
	part(Vector3(0.5, 0.09, 0.48), Vector3(0, 0.48, 0), leather, 0.035)
	part(Vector3(0.48, 0.6, 0.08), Vector3(0, 0.84, -0.24), leather, 0.04, Vector3(-0.12, 0, 0))
	for s in [-1.0, 1.0]:
		part(Vector3(0.05, 0.03, 0.3), Vector3(s * 0.27, 0.66, -0.02), "steel", 0.01)
		part(Vector3(0.025, 0.16, 0.025), Vector3(s * 0.27, 0.57, -0.02), "steel", 0.008)
	cyl(0.025, 0.025, 0.3, Vector3(0, 0.3, 0), "chrome", 8)
	for k in 5:
		var a := TAU * k / 5.0
		var dir := Vector3(sin(a), 0, cos(a))
		part(Vector3(0.04, 0.03, 0.3), dir * 0.15 + Vector3(0, 0.07, 0), "steel", 0.01, Vector3(0, a, 0))
		cyl(0.025, 0.025, 0.03, dir * 0.29 + Vector3(0, 0.03, 0), "tire", 8, Vector3(0, 0, PI * 0.5))
	collide(Vector3(0.55, 1.1, 0.55), Vector3(0, 0.55, 0))


## home=false：写字楼里的会议桌、阅读桌、茶水间桌子，不铺桌旗、不摆家里的碗碟水果
func dining_table(pos: Vector3, yaw: float, w: float, d: float, wood := "wood_dark", home := true) -> void:
	begin(pos, yaw)
	var h := 0.76
	part(Vector3(w, 0.045, d), Vector3(0, h - 0.022, 0), wood, 0.018)
	part(Vector3(w - 0.14, 0.09, d - 0.14), Vector3(0, h - 0.09, 0), wood, 0.01)
	if home:
		part(Vector3(w + 0.012, 0.008, d * 0.32), Vector3(0, h + 0.005, 0), "fabric_green", 0.002)
		for end in [-1.0, 1.0]:
			part(Vector3(0.015, 0.19, d * 0.32), Vector3(end * w * 0.5, h - 0.09, 0), "fabric_green", 0.004)
	# 车削桌腿：几段粗细不同的八边形
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(sx * (w * 0.5 - 0.1), 0, sz * (d * 0.5 - 0.1))
			cyl(0.035, 0.035, 0.12, p + Vector3(0, h - 0.11, 0), wood, 8)
			cyl(0.045, 0.03, 0.12, p + Vector3(0, h - 0.23, 0), wood, 8)
			cyl(0.025, 0.035, 0.36, p + Vector3(0, h - 0.47, 0), wood, 8)
			cyl(0.035, 0.022, 0.12, p + Vector3(0, 0.06, 0), wood, 8)
	if not home:
		collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))
		return
	# 桌上：中间一个空果盘，有的座位还摆着盘子、碗和水杯（人走得急，没收拾）
	var r := _prng(pos)
	var ty := h + 0.009
	_item("bowl", 0, Vector3(0, ty, 0))
	# 冰封世界没有新鲜水果：碗是空的（随机数照样取，保持后面摆设位置不变）
	for k in r.randi_range(2, 4):
		r.randf(); r.randi_range(0, 2); r.randf(); r.randf_range(-0.4, 0.4)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			if r.randf() < 0.45 or w < 1.0:
				continue
			var c := Vector3(sx * w * 0.24, ty - 0.004, sz * (d * 0.5 - 0.17))
			_item("plate", 0, c)
			if r.randf() < 0.5:
				_item("bowl", 0, c + Vector3(0, 0.012, 0))
			part(Vector3(0.018, 0.004, 0.19), c + Vector3(0.15, 0.002, 0), "chrome", 0.0015)     # 叉子
			part(Vector3(0.016, 0.004, 0.2), c + Vector3(-0.15, 0.002, 0), "chrome", 0.0015)     # 刀
			_item("tumbler", 0, c + Vector3(-0.16, 0, -sz * 0.14))
	if r.randf() < 0.35:
		_item("wine", 0, Vector3(w * 0.12, ty, d * 0.05))
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func dining_chair(pos: Vector3, yaw: float, wood := "wood_dark", seat := "fabric_beige") -> void:
	begin(pos, yaw)
	var w := 0.44
	var d := 0.44
	part(Vector3(w, 0.04, d), Vector3(0, 0.45, 0), wood, 0.012)
	part(Vector3(w - 0.04, 0.05, d - 0.04), Vector3(0, 0.495, 0.01), seat, 0.02)
	for sx in [-1.0, 1.0]:
		cyl(0.02, 0.016, 0.43, Vector3(sx * (w * 0.5 - 0.03), 0.215, d * 0.5 - 0.03), wood, 6)
		# 后腿一直伸上去做靠背立柱
		part(Vector3(0.035, 0.98, 0.035), Vector3(sx * (w * 0.5 - 0.03), 0.49, -d * 0.5 + 0.03), wood, 0.008, Vector3(-0.06, 0, 0))
	part(Vector3(w - 0.03, 0.08, 0.025), Vector3(0, 0.93, -d * 0.5 + 0.0), wood, 0.008, Vector3(-0.06, 0, 0))
	for k in 3:
		part(Vector3(0.03, 0.34, 0.015), Vector3(-0.1 + k * 0.1, 0.72, -d * 0.5 + 0.015), wood, 0.005, Vector3(-0.06, 0, 0))
	collide(Vector3(w, 0.98, d), Vector3(0, 0.49, 0))


func bar_stool(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	cyl(0.18, 0.17, 0.06, Vector3(0, 0.78, 0), "leather", 12)
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		part(Vector3(0.03, 0.78, 0.03), Vector3(sin(a) * 0.14, 0.38, cos(a) * 0.14), "steel", 0.008, Vector3(cos(a) * 0.1, 0, -sin(a) * 0.1))
	cyl(0.17, 0.17, 0.02, Vector3(0, 0.28, 0), "steel", 12)
	collide(Vector3(0.36, 0.8, 0.36), Vector3(0, 0.4, 0))


func console_table(pos: Vector3, yaw: float, w: float, d: float, wood := "wood_dark") -> void:
	begin(pos, yaw)
	var h := 0.85
	part(Vector3(w, 0.035, d), Vector3(0, h - 0.018, 0), wood, 0.012)
	part(Vector3(w - 0.06, 0.12, d - 0.04), Vector3(0, h - 0.095, 0), wood, 0.01)
	for s in [-1.0, 1.0]:
		_drawer(w * 0.4, 0.09, Vector3(s * w * 0.22, h - 0.095, d * 0.5 - 0.02), wood)
	_legs(w - 0.03, d - 0.03, h - 0.035, 0.022, wood, 6)
	part(Vector3(w - 0.08, 0.02, d - 0.06), Vector3(0, 0.18, 0), wood, 0.006)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


# ================================================================ 卧室

func bed(pos: Vector3, yaw: float, w: float, l: float, bedding: String, wood := "wood_dark") -> void:
	## 床头在本地 -Z，床尾朝 +Z
	begin(pos, yaw)
	var top := 0.5
	part(Vector3(w, 0.22, l), Vector3(0, 0.22, 0.03), wood, 0.02)
	# 床垫和被子
	part(Vector3(w - 0.06, 0.2, l - 0.12), Vector3(0, 0.43, 0.04), "pillow", 0.05)
	part(Vector3(w + 0.04, 0.08, l * 0.72), Vector3(0, top + 0.05, l * 0.14 + 0.03), bedding, 0.035)
	# 被子垂下来的两边和床尾
	for s in [-1.0, 1.0]:
		part(Vector3(0.03, 0.22, l * 0.72), Vector3(s * (w * 0.5 + 0.02), top - 0.06, l * 0.14 + 0.03), bedding, 0.012)
	part(Vector3(w + 0.04, 0.2, 0.03), Vector3(0, top - 0.06, l * 0.5 - 0.0), bedding, 0.012)
	# 床尾叠毯
	part(Vector3(w + 0.05, 0.065, 0.47), Vector3(0, 0.62, l * 0.33), "fabric_green", 0.028)
	for stripe in [-0.17, -0.135, 0.135, 0.17]:
		part(Vector3(w, 0.005, 0.015), Vector3(0, 0.654, l * 0.33 + stripe), "fabric_beige", 0.001)
	# 被头翻过来的一道
	part(Vector3(w + 0.02, 0.05, 0.22), Vector3(0, top + 0.1, -l * 0.22 + 0.03), "pillow", 0.02)
	# 枕头
	var pn := 2 if w > 1.3 else 1
	for i in pn:
		var px := 0.0 if pn == 1 else (-w * 0.25 + i * w * 0.5)
		part(Vector3(minf(w * 0.42, 0.62), 0.12, 0.38), Vector3(px, top + 0.08, -l * 0.5 + 0.3), "pillow", 0.055, Vector3(-0.25, 0, 0))
	# 床头板：两根立柱 + 带凹框的面板
	for s in [-1.0, 1.0]:
		part(Vector3(0.07, 1.05, 0.07), Vector3(s * (w * 0.5 + 0.0), 0.525, -l * 0.5 - 0.02), wood, 0.015)
		cyl(0.03, 0.045, 0.06, Vector3(s * w * 0.5, 1.08, -l * 0.5 - 0.02), wood, 8)
		part(Vector3(0.06, 0.6, 0.06), Vector3(s * w * 0.5, 0.3, l * 0.5 + 0.02), wood, 0.012)
	part(Vector3(w - 0.06, 0.6, 0.05), Vector3(0, 0.68, -l * 0.5 - 0.02), wood, 0.012)
	part(Vector3(w - 0.24, 0.42, 0.02), Vector3(0, 0.68, -l * 0.5 + 0.01), wood, 0.008)
	part(Vector3(w - 0.06, 0.12, 0.05), Vector3(0, 0.5, l * 0.5 + 0.02), wood, 0.01)
	collide(Vector3(w, 0.6, l), Vector3(0, 0.3, 0))


func nightstand(pos: Vector3, yaw: float, wood := "wood_dark") -> void:
	begin(pos, yaw)
	var w := 0.5
	var d := 0.42
	part(Vector3(w, 0.42, d), Vector3(0, 0.33, 0), wood, 0.015)
	part(Vector3(w + 0.03, 0.025, d + 0.02), Vector3(0, 0.555, 0), wood, 0.008)
	_drawer(w - 0.06, 0.15, Vector3(0, 0.44, d * 0.5), wood, "brass", true)
	_drawer(w - 0.06, 0.15, Vector3(0, 0.25, d * 0.5), wood, "brass", true)
	_legs(w - 0.02, d - 0.02, 0.12, 0.018, wood, 6)
	# 闹钟、一本倒扣着的书、半杯水
	var r := _prng(pos)
	_item("alarm_clock", 0, Vector3(0.16, 0.568, 0.06), r.randf_range(-0.4, 0.2))
	part(Vector3(0.13, 0.022, 0.19), Vector3(-0.13, 0.579, 0.05), "booth_red" if r.randf() < 0.5 else "stripe_blue", 0.004, Vector3(0, r.randf_range(-0.3, 0.3), 0))
	if r.randf() < 0.6:
		_item("tumbler", 0, Vector3(0.15, 0.568, -0.11))
	collide(Vector3(w, 0.57, d), Vector3(0, 0.285, 0))


func wardrobe(pos: Vector3, yaw: float, w: float, h: float, d: float, wood := "wood") -> void:
	begin(pos, yaw)
	part(Vector3(w, h - 0.1, d), Vector3(0, (h - 0.1) * 0.5 + 0.08, 0), wood, 0.015)
	part(Vector3(w + 0.06, 0.06, d + 0.04), Vector3(0, h - 0.0, 0), wood, 0.015)    # 顶线
	part(Vector3(w - 0.02, 0.08, d - 0.04), Vector3(0, 0.04, -0.02), "wood_dark", 0.01)  # 踢脚
	var n := 2 if w < 1.5 else 3
	var dw := (w - 0.04) / n
	for i in n:
		var x := -w * 0.5 + 0.02 + dw * (i + 0.5)
		part(Vector3(dw - 0.015, h - 0.42, 0.02), Vector3(x, (h - 0.42) * 0.5 + 0.34, d * 0.5 + 0.01), wood, 0.008)
		part(Vector3(dw - 0.14, h - 0.62, 0.012), Vector3(x, (h - 0.42) * 0.5 + 0.34, d * 0.5 + 0.024), wood, 0.004)
		var hx := x + (dw * 0.5 - 0.06) * (1.0 if i % 2 == 0 else -1.0)
		part(Vector3(0.02, 0.16, 0.025), Vector3(hx, h * 0.5 + 0.1, d * 0.5 + 0.035), "brass", 0.006)
	# 底下一排抽屉
	for i in 2:
		_drawer(w * 0.5 - 0.04, 0.18, Vector3(-w * 0.25 + i * w * 0.5, 0.2, d * 0.5), wood)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func dresser(pos: Vector3, yaw: float, w: float, h: float, d: float, wood := "wood_dark") -> void:
	begin(pos, yaw)
	part(Vector3(w, h - 0.08, d), Vector3(0, (h - 0.08) * 0.5 + 0.08, 0), wood, 0.015)
	part(Vector3(w + 0.03, 0.03, d + 0.03), Vector3(0, h - 0.0, 0), wood, 0.01)
	var rows := maxi(int((h - 0.12) / 0.22), 2)
	var rh := (h - 0.14) / rows
	for r in rows:
		var cy := 0.1 + rh * (r + 0.5)
		if r == rows - 1 and w > 1.0:
			for s in [-1.0, 1.0]:
				_drawer(w * 0.5 - 0.05, rh - 0.03, Vector3(s * w * 0.25, cy, d * 0.5), wood)
		else:
			_drawer(w - 0.06, rh - 0.03, Vector3(0, cy, d * 0.5), wood)
	_legs(w - 0.02, d - 0.02, 0.08, 0.02, wood, 6)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func filing_cabinet(pos: Vector3, yaw: float, w: float, h: float, d: float) -> void:
	begin(pos, yaw)
	part(Vector3(w, h, d), Vector3(0, h * 0.5, 0), "steel", 0.012)
	var n := maxi(int(h / 0.32), 2)
	var dh := (h - 0.04) / n
	for k in n:
		_drawer(w - 0.04, dh - 0.03, Vector3(0, 0.02 + dh * (k + 0.5), d * 0.5), "steel", "chrome")
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


# ================================================================ 厨房、卫浴、杂物

## 一排橱柜：踢脚内缩、柜门分格、把手、台面出挑。length 沿本地 X。
func kitchen_run(pos: Vector3, yaw: float, length: float, d := 0.62, sink := false, cooktop := false, uppers := false) -> void:
	begin(pos, yaw)
	var h := 0.9
	part(Vector3(length, 0.1, d - 0.06), Vector3(0, 0.05, -0.04), "wood_dark", 0.005)
	part(Vector3(length, h - 0.1, d - 0.02), Vector3(0, 0.1 + (h - 0.1) * 0.5, -0.01), "cabinet", 0.01)
	var n := maxi(int(round(length / 0.6)), 1)
	var dw := length / n
	for i in n:
		var x := -length * 0.5 + dw * (i + 0.5)
		for edge in [-1.0, 1.0]:
			part(Vector3(0.038, h - 0.37, 0.018), Vector3(x + edge * (dw / 2 - 0.047), h * 0.5 - 0.03, d / 2 + 0.025), "cabinet", 0.004)
			part(Vector3(dw - 0.065, 0.038, 0.018), Vector3(x, h * 0.5 - 0.03 + edge * (h - 0.33) / 2, d / 2 + 0.025), "cabinet", 0.004)
		part(Vector3(dw - 0.012, 0.15, 0.02), Vector3(x, h - 0.1, d * 0.5), "cabinet", 0.006)
		part(Vector3(dw - 0.012, h - 0.3, 0.02), Vector3(x, 0.1 + (h - 0.3) * 0.5 + 0.02, d * 0.5), "cabinet", 0.006)
		part(Vector3(0.12, 0.014, 0.025), Vector3(x, h - 0.1, d * 0.5 + 0.022), "chrome", 0.005)
		part(Vector3(0.014, 0.12, 0.025), Vector3(x + dw * 0.5 - 0.06, h - 0.3, d * 0.5 + 0.022), "chrome", 0.005)
	part(Vector3(length + 0.02, 0.04, d + 0.03), Vector3(0, h + 0.02, 0.0), "counter", 0.01)
	if sink:
		part(Vector3(0.6, 0.02, 0.42), Vector3(length * 0.15, h + 0.045, 0.02), "steel", 0.03)
		cyl(0.015, 0.015, 0.28, Vector3(length * 0.15, h + 0.18, -d * 0.5 + 0.08), "chrome", 6)
		part(Vector3(0.02, 0.02, 0.2), Vector3(length * 0.15, h + 0.31, -d * 0.5 + 0.17), "chrome", 0.008)
	if cooktop:
		part(Vector3(0.6, 0.012, 0.52), Vector3(-length * 0.2, h + 0.046, 0.0), "cooktop", 0.004)
		for k in 4:
			cyl(0.08, 0.08, 0.004, Vector3(-length * 0.2 + (k % 2 - 0.5) * 0.28, h + 0.054, (k / 2 - 0.5) * 0.24), "appliance_dark", 12)
	_counter_clutter(length, d, h, sink, cooktop, pos)
	if uppers:
		var ud := 0.34
		part(Vector3(length, 0.7, ud), Vector3(0, 1.85, -d * 0.5 + ud * 0.5), "cabinet", 0.01)
		for i in n:
			var x := -length * 0.5 + dw * (i + 0.5)
			part(Vector3(dw - 0.012, 0.66, 0.02), Vector3(x, 1.85, -d * 0.5 + ud + 0.01), "cabinet", 0.006)
			part(Vector3(0.014, 0.1, 0.025), Vector3(x + dw * 0.5 - 0.06, 1.6, -d * 0.5 + ud + 0.03), "chrome", 0.005)
	collide(Vector3(length, h + 0.04, d), Vector3(0, (h + 0.04) * 0.5, 0))


func fridge(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.78, 1.8, 0.72), Vector3(0, 0.9, 0), "appliance", 0.04)
	part(Vector3(0.76, 0.012, 0.02), Vector3(0, 1.25, 0.36), "appliance_dark", 0.004)
	part(Vector3(0.025, 0.4, 0.04), Vector3(-0.3, 1.5, 0.38), "chrome", 0.01)
	part(Vector3(0.025, 0.5, 0.04), Vector3(-0.3, 0.9, 0.38), "chrome", 0.01)
	collide(Vector3(0.78, 1.8, 0.72), Vector3(0, 0.9, 0))


## 洗衣机 / 烘干机：方身子 + 圆舷窗
func washer(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.62, 0.86, 0.62), Vector3(0, 0.43, 0), "appliance", 0.03)
	part(Vector3(0.6, 0.12, 0.02), Vector3(0, 0.78, 0.31), "appliance", 0.008)
	cyl(0.04, 0.04, 0.03, Vector3(0.2, 0.78, 0.33), "chrome", 10, Vector3(PI * 0.5, 0, 0))
	cyl(0.2, 0.2, 0.04, Vector3(0, 0.42, 0.32), "chrome", 16, Vector3(PI * 0.5, 0, 0))
	cyl(0.16, 0.16, 0.05, Vector3(0, 0.42, 0.33), "glass_dark", 16, Vector3(PI * 0.5, 0, 0))
	collide(Vector3(0.62, 0.86, 0.62), Vector3(0, 0.43, 0))


## 马桶：正面朝 +Z，水箱在后
func toilet(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	cyl(0.13, 0.1, 0.3, Vector3(0, 0.15, 0.05), "porcelain", 10)
	cyl(0.19, 0.17, 0.1, Vector3(0, 0.35, 0.08), "porcelain", 12)
	cyl(0.2, 0.2, 0.025, Vector3(0, 0.415, 0.08), "porcelain", 12)
	part(Vector3(0.42, 0.38, 0.18), Vector3(0, 0.6, -0.17), "porcelain", 0.03)
	part(Vector3(0.44, 0.04, 0.2), Vector3(0, 0.81, -0.17), "porcelain", 0.015)
	part(Vector3(0.05, 0.015, 0.02), Vector3(0.14, 0.72, -0.07), "chrome", 0.005)
	# 旁边墙上的卷纸架
	part(Vector3(0.02, 0.06, 0.04), Vector3(0.32, 0.7, -0.05), "chrome", 0.005)
	cyl(0.008, 0.008, 0.14, Vector3(0.39, 0.7, -0.05), "chrome", 6, Vector3(0, 0, PI * 0.5))
	var roll := _item("toilet_roll", 0, Vector3(0.33, 0.7, -0.05))
	roll.rotation = Vector3(0, 0, -PI * 0.5)
	roll.position = Vector3(0.33, 0.7, -0.05)
	collide(Vector3(0.42, 0.8, 0.6), Vector3(0, 0.4, -0.02))


## 洗手台：柜子 + 台面 + 盆 + 龙头
func vanity(pos: Vector3, yaw: float, w: float) -> void:
	begin(pos, yaw)
	var d := 0.5
	part(Vector3(w, 0.78, d), Vector3(0, 0.39 + 0.04, 0), "wood", 0.012)
	part(Vector3(w - 0.04, 0.08, d - 0.04), Vector3(0, 0.04, -0.02), "wood_dark", 0.005)
	var n := 2 if w > 0.8 else 1
	for i in n:
		var x := 0.0 if n == 1 else (-w * 0.25 + i * w * 0.5)
		_drawer(w / n - 0.04, 0.6, Vector3(x, 0.44, d * 0.5), "wood", "chrome", true)
	part(Vector3(w + 0.02, 0.04, d + 0.02), Vector3(0, 0.84, 0), "porcelain", 0.01)
	cyl(0.17, 0.14, 0.03, Vector3(0, 0.865, 0.03), "porcelain", 12)
	cyl(0.015, 0.015, 0.15, Vector3(0, 0.93, -0.17), "chrome", 6)
	part(Vector3(0.02, 0.02, 0.1), Vector3(0, 1.0, -0.12), "chrome", 0.008)
	for k in 2:
		part(Vector3(0.03, 0.04, 0.03), Vector3(-0.07 + k * 0.14, 0.88, -0.18), "chrome", 0.008)   # 冷热水把手
	_item("soap_pump", 0, Vector3(w * 0.5 - 0.1, 0.86, -0.14))
	_item("tumbler", 0, Vector3(-w * 0.5 + 0.1, 0.86, -0.15))
	cyl(0.004, 0.004, 0.17, Vector3(-w * 0.5 + 0.1, 0.94, -0.15), "stripe_blue", 4, Vector3(0.15, 0, 0))       # 牙刷
	collide(Vector3(w, 0.88, d), Vector3(0, 0.44, 0))


## 浴缸：长度沿本地 X
func bathtub(pos: Vector3, yaw: float, l: float, w: float) -> void:
	begin(pos, yaw)
	var h := 0.55
	var t := 0.08
	part(Vector3(l, 0.1, w), Vector3(0, 0.05, 0), "porcelain", 0.02)
	for s in [-1.0, 1.0]:
		part(Vector3(l, h, t), Vector3(0, h * 0.5, s * (w * 0.5 - t * 0.5)), "porcelain", 0.035)
		part(Vector3(t, h, w), Vector3(s * (l * 0.5 - t * 0.5), h * 0.5, 0), "porcelain", 0.035)
	part(Vector3(l - t * 2.0, 0.02, w - t * 2.0), Vector3(0, 0.11, 0), "tile", 0.005)
	cyl(0.015, 0.015, 0.15, Vector3(-l * 0.5 + 0.04, h + 0.07, 0), "chrome", 6)
	part(Vector3(0.12, 0.02, 0.02), Vector3(-l * 0.5 + 0.09, h + 0.14, 0), "chrome", 0.008)
	collide(Vector3(l, h, w), Vector3(0, h * 0.5, 0))


func workbench(pos: Vector3, yaw: float, w: float, d: float) -> void:
	begin(pos, yaw)
	var h := 0.9
	part(Vector3(w, 0.06, d), Vector3(0, h - 0.03, 0), "wood", 0.01)
	part(Vector3(w - 0.1, 0.03, d - 0.1), Vector3(0, 0.25, 0), "wood_plain", 0.008)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			part(Vector3(0.07, h - 0.06, 0.07), Vector3(sx * (w * 0.5 - 0.06), (h - 0.06) * 0.5, sz * (d * 0.5 - 0.06)), "wood_plain", 0.01)
	# 台面上的工具：老虎钳、工具箱
	part(Vector3(0.12, 0.1, 0.18), Vector3(w * 0.5 - 0.15, h + 0.05, 0.1), "steel", 0.015)
	part(Vector3(0.45, 0.2, 0.22), Vector3(-w * 0.25, h + 0.1, -0.05), "gas_can", 0.02)
	part(Vector3(0.2, 0.025, 0.04), Vector3(-w * 0.25, h + 0.215, -0.05), "steel", 0.008)
	collide(Vector3(w, h, d), Vector3(0, h * 0.5, 0))


func jerrycan(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	var shell:=part(Vector3(0.17, 0.4, 0.34), Vector3(0, 0.2, 0), "gas_can", 0.025)
	var handle:=part(Vector3(0.04, 0.05, 0.14), Vector3(0, 0.43, -0.06), "gas_can", 0.012)
	var cap:=cyl(0.025, 0.025, 0.05, Vector3(0, 0.43, 0.11), "steel", 8)
	var combined:=ArrayMesh.new()
	for part_mesh in [shell,handle,cap]:
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(part_mesh.material_override)
		builder.append_from(part_mesh.mesh,0,shell.transform.affine_inverse()*part_mesh.transform)
		builder.commit(combined)
	shell.mesh=combined
	shell.material_override=null
	handle.free()
	cap.free()
	collide(Vector3(0.17, 0.45, 0.34), Vector3(0, 0.22, 0))
	var collider:=_root.get_child(_root.get_child_count()-1)
	shell.set_meta("loot_item",preload("res://scripts/world/item_catalog.gd").extra("diesel"))
	shell.set_meta("loot_collider",collider)



## 厨房台面上的日用杂物：挑没被水槽和灶台占的空位摆。本地 X 沿台面，-Z 是靠墙
func _counter_clutter(length: float, d: float, h: float, sink: bool, cooktop: bool, pos: Vector3) -> void:
	var busy: Array = []
	if sink: busy.append([length * 0.15 - 0.36, length * 0.15 + 0.36])
	if cooktop: busy.append([-length * 0.2 - 0.36, -length * 0.2 + 0.36])
	var r := _prng(pos + Vector3(0.3, 0, 0.7))
	var y := h + 0.04
	var back := -d * 0.5 + 0.12
	var stuff := ["canisters", "toaster", "kettle", "rack", "fruit", "knives", "towel", "jar"]
	# 每样东西的宽度
	var widths := {"canisters": 0.42, "toaster": 0.32, "kettle": 0.24, "rack": 0.44, "fruit": 0.2, "knives": 0.14, "towel": 0.14, "jar": 0.12}
	var x := -length * 0.5 + 0.06
	var order: Array = stuff.duplicate()
	for i in order.size():
		var j := r.randi_range(i, order.size() - 1)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	if sink:   # 碗碟架总放在水槽边上
		order.erase("rack")
	for name in order:
		var wdt: float = widths[name]
		# 找下一个放得下的空位
		var ok := false
		while x + wdt < length * 0.5 - 0.04:
			var hit := false
			for bz in busy:
				if x + wdt > bz[0] and x < bz[1]:
					x = bz[1] + 0.02
					hit = true
					break
			if not hit:
				ok = true
				break
		if not ok:
			break
		var cx := x + wdt * 0.5
		match name:
			"canisters":
				for k in 3:
					_item("canister", k, Vector3(cx - 0.14 + k * 0.14, y, back))
			"toaster":
				_item("toaster", 0, Vector3(cx, y, back + 0.03), r.randf_range(-0.15, 0.15))
			"kettle":
				_item("kettle", 0, Vector3(cx, y, back + 0.05), r.randf_range(-0.6, 0.6))
			"fruit":
				_item("bowl", 0, Vector3(cx, y, back + 0.08))
				for k in 3:   # 空果盘（没有新鲜水果），随机数照样取
					r.randi(); r.randf()
			"knives":
				part(Vector3(0.1, 0.2, 0.14), Vector3(cx, y + 0.1, back), "wood", 0.01, Vector3(-0.35, 0, 0))
				for k in 4:
					part(Vector3(0.016, 0.09, 0.02), Vector3(cx - 0.03 + (k % 2) * 0.06, y + 0.24, back - 0.04 + (k / 2) * 0.03), "plastic_black", 0.004, Vector3(-0.35, 0, 0))
			"towel":
				cyl(0.06, 0.06, 0.012, Vector3(cx, y + 0.006, back), "wood", 12)
				cyl(0.006, 0.006, 0.3, Vector3(cx, y + 0.16, back), "wood", 6)
				_item("toilet_roll", 0, Vector3(cx, y + 0.012, back)).scale = Vector3(1.05, 2.6, 1.05)
			"jar":
				_item("jar", 44 + r.randi_range(0, 3), Vector3(cx, y, back + 0.02))
		x += wdt + r.randf_range(0.04, 0.3)
	if sink:
		# 水槽边的碗碟架：铁丝架 + 竖着插的盘子 + 倒扣的杯子
		var sx := length * 0.15 + 0.36 + 0.22
		if sx + 0.22 > length * 0.5:
			sx = length * 0.15 - 0.36 - 0.22
		if absf(sx) + 0.22 < length * 0.5:
			part(Vector3(0.4, 0.012, 0.3), Vector3(sx, y + 0.006, 0.0), "chrome", 0.004)
			for k in 2:
				part(Vector3(0.4, 0.01, 0.01), Vector3(sx, y + 0.08, -0.15 + k * 0.3), "chrome", 0.0)
			for k in 4:
				var pl := _item("plate", 0, Vector3(sx - 0.12 + k * 0.05, y + 0.14, 0.0))
				pl.rotation = Vector3(0, PI * 0.5, PI * 0.5)
				pl.position = Vector3(sx - 0.12 + k * 0.05, y + 0.14, 0.0)
			var mg := _item("tumbler", 0, Vector3(sx + 0.13, y + 0.122, 0.05))
			mg.rotation.x = PI
