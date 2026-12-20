extends "res://scripts/world/furniture_kit.gd"
const Fonts = preload("res://scripts/world/fonts.gd")
## 街道物件：和别墅家具一样的拼装低模（倒角方块 + 多棱柱），每件拼完调用 finish() 自动盖雪。
## 氛围目标：城市刚被遗弃的冬天——没人收的垃圾、临时检查站、沙袋、路障、燃烧桶、
## 撤离时丢下的行李。只参考氛围，不照搬任何现成游戏的素材、标志或名字。
## 用法：var sk := StreetKit.new(self, _mat); sk.hydrant(Vector3(...), 0.0)
## yaw：物件正面朝本地 +Z。

const Loose := preload("res://scripts/world/loose_prop.gd")
const Assets := preload("res://scripts/world/asset_lib.gd")


## 给刚拼好的物件盖上积雪覆盖层（朝上的面变白）
func finish() -> void:
	_snow_tops(_root)
	Assets._apply_overlay(_root, Assets.snow_overlay())


## 真正的积雪（用户要求室外所有东西都要有自然积雪）：每个朝上、上面没被别的零件挡住的顶面
## 盖一块雪（合批时换成中间厚、边缘圆的雪堆，雪大时一起变厚，见 snow_grow.gd），圆柱顶上盖圆雪帽。
## 斜着的零件、鼓包（垃圾袋、沙袋）、玻璃不盖。
func _snow_tops(root: Node3D) -> void:
	var snow: Material = mat.call("snow")
	var items := []          # [零件, 相对 root 的变换, 本地包围盒]
	var boxes := []          # 所有零件在 root 坐标里的包围盒，用来判断顶面有没有被挡住
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh or mi.material_override == snow:
			continue
		var rel := mi.transform
		var p := mi.get_parent()
		while p != root and p != null:
			rel = (p as Node3D).transform * rel
			p = p.get_parent()
		var box := mi.get_aabb()
		boxes.append(rel * box)
		var m := mi.material_override as BaseMaterial3D
		if m and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if not rel.basis.get_scale().is_equal_approx(Vector3.ONE):
			continue
		if mi.mesh is CylinderMesh and absf(rel.basis.y.dot(Vector3.UP)) < 0.01:
			items.append([mi, rel, box, true])     # 横放的圆柱（信箱圆顶、管子）：顶上一道雪脊
			continue
		if rel.basis.y.dot(Vector3.UP) < 0.999:
			continue
		if mi.has_meta("box") or mi.mesh is CylinderMesh:
			items.append([mi, rel, box])
	for it in items:
		var mi: MeshInstance3D = it[0]
		var rel: Transform3D = it[1]
		var box: AABB = it[2]
		if it.size() > 3:
			_snow_ridge(root, mi.mesh as CylinderMesh, rel, boxes, snow)
			continue
		var s := box.size
		var top := box.get_center() + Vector3.UP * s.y * 0.5
		if (rel * top).y < 0.15 or s.x * s.z > 40.0:
			continue
		var covered := false
		for k in 5:
			var probe: Vector3 = rel * (top + [Vector3.ZERO, Vector3(0.3, 0, 0.3), Vector3(-0.3, 0, 0.3), Vector3(0.3, 0, -0.3), Vector3(-0.3, 0, -0.3)][k] * Vector3(s.x, 0, s.z) + Vector3.UP * 0.02)
			for b: AABB in boxes:
				if b.has_point(probe):
					covered = true
					break
			if covered:
				break
		if covered:
			continue
		var cap := MeshInstance3D.new()
		if mi.mesh is CylinderMesh:
			var cm := mi.mesh as CylinderMesh
			if cm.top_radius < 0.015:
				continue
			var t := clampf(cm.top_radius * 0.45, 0.012, 0.06)
			var c := CylinderMesh.new()
			c.top_radius = cm.top_radius * 0.86
			c.bottom_radius = cm.top_radius * 0.99
			c.height = t
			c.radial_segments = maxi(cm.radial_segments, 10)
			c.rings = 0
			cap.mesh = c
			cap.position = top + Vector3.UP * (t * 0.5 - 0.003)
		else:
			if minf(s.x, s.z) < 0.02:
				continue
			var t := clampf(minf(s.x, s.z) * 0.3, 0.012, 0.06)
			var b := BoxMesh.new()
			b.size = Vector3(s.x - 0.008, t, s.z - 0.008)
			cap.mesh = b
			cap.position = top + Vector3.UP * (t * 0.5 - 0.004)
		cap.material_override = snow
		mi.add_child(cap)


## 横放圆柱顶上的雪脊：一块窄长的雪（合批时变成两头圆、中间鼓的雪堆），稍微嵌进圆柱，边缘不悬空
func _snow_ridge(root: Node3D, cm: CylinderMesh, rel: Transform3D, boxes: Array, snow: Material) -> void:
	var r := minf(cm.top_radius, cm.bottom_radius)
	if r < 0.012 or cm.height < 0.15:
		return
	var axis := Vector3(rel.basis.y.x, 0.0, rel.basis.y.z).normalized()
	var top := rel.origin + Vector3.UP * r
	for b: AABB in boxes:
		if b.has_point(top + Vector3.UP * 0.03):
			return
	var t := clampf(r * 0.4, 0.012, 0.07)
	var cap := MeshInstance3D.new()
	var bm := BoxMesh.new()
	# 细管子上的雪会比管子宽一点（雪粘在一起挂着），粗的圆顶上窄一点
	bm.size = Vector3(cm.height * 0.94, t, r * lerpf(1.9, 1.05, clampf(r / 0.2, 0.0, 1.0)))
	cap.mesh = bm
	cap.transform = Transform3D(Basis(axis, Vector3.UP, axis.cross(Vector3.UP)), top + Vector3.UP * (t * 0.5 - r * 0.1))
	cap.material_override = snow
	root.add_child(cap)


## 低多边形的“鼓包”：少分段的球，用来做垃圾袋、沙袋、雪堆
func lump(size: Vector3, pos: Vector3, key: String, rot := Vector3.ZERO, segs := 7) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = segs
	sm.rings = 4
	mi.mesh = sm
	mi.scale = size
	mi.material_override = mat.call(key)
	mi.position = pos
	mi.rotation = rot
	_root.add_child(mi)
	return mi


## 两点之间拉一根线（电线、警戒线），带下垂
func line(a: Vector3, b: Vector3, sag: float, r: float, key: String, segs := 8, flat := false) -> void:
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / segs
		var p := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		var mid := (prev + p) * 0.5
		var seg_len := prev.distance_to(p)
		var mi := MeshInstance3D.new()
		if flat:
			var bm := BoxMesh.new()
			bm.size = Vector3(0.002, 0.06, seg_len)
			mi.mesh = bm
		else:
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = seg_len
			cm.radial_segments = 4
			cm.rings = 0
			mi.mesh = cm
		mi.material_override = mat.call(key)
		host.add_child(mi)
		mi.position = mid
		var dir := (p - prev).normalized()
		if flat:
			mi.look_at_from_position(mid, mid + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		else:
			mi.look_at_from_position(mid, mid + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
			mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		prev = p


# ================================================================ 路边设施

## 芝加哥常见的消防栓：粗短、黑身子、银色帽子
func hydrant(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	cyl(0.17, 0.19, 0.06, Vector3(0, 0.03, 0), "hydrant", 10)
	cyl(0.13, 0.14, 0.55, Vector3(0, 0.33, 0), "hydrant", 10)
	cyl(0.16, 0.16, 0.05, Vector3(0, 0.62, 0), "hydrant", 10)
	cyl(0.08, 0.14, 0.14, Vector3(0, 0.71, 0), "chrome", 10)
	cyl(0.03, 0.04, 0.06, Vector3(0, 0.81, 0), "chrome", 6)
	for s in [-1.0, 1.0]:
		cyl(0.05, 0.05, 0.12, Vector3(s * 0.17, 0.42, 0), "hydrant", 8, Vector3(0, 0, PI * 0.5))
		cyl(0.06, 0.06, 0.03, Vector3(s * 0.235, 0.42, 0), "chrome", 6, Vector3(0, 0, PI * 0.5))
	cyl(0.075, 0.075, 0.1, Vector3(0, 0.38, 0.16), "hydrant", 8, Vector3(PI * 0.5, 0, 0))
	collide(Vector3(0.4, 0.85, 0.4), Vector3(0, 0.42, 0))
	finish()


func utility_pole(pos: Vector3, yaw: float, transformer := false) -> Array:
	## 返回两根横担末端的挂线点（世界坐标），给 line() 拉电线用
	begin(pos, yaw)
	var h := 9.0
	cyl(0.11, 0.16, h, Vector3(0, h * 0.5, 0), "wood_pole", 8)
	part(Vector3(2.4, 0.12, 0.12), Vector3(0, h - 0.5, 0), "wood_pole", 0.02)
	part(Vector3(1.6, 0.1, 0.1), Vector3(0, h - 1.3, 0), "wood_pole", 0.02)
	for x in [-1.1, -0.4, 0.4, 1.1]:
		cyl(0.035, 0.045, 0.14, Vector3(x, h - 0.37, 0), "porcelain", 6)
	if transformer:
		cyl(0.25, 0.25, 0.8, Vector3(0, h - 2.4, 0.3), "steel", 10)
		cyl(0.27, 0.27, 0.05, Vector3(0, h - 1.98, 0.3), "steel", 10)
	part(Vector3(0.08, 0.8, 0.12), Vector3(0, 2.6, 0.16), "steel", 0.01)  # 电表箱
	collide(Vector3(0.35, h, 0.35), Vector3(0, h * 0.5, 0))
	finish()
	var tops: Array = []
	for x in [-1.1, 1.1]:
		tops.append(_root.global_transform * Vector3(x, h - 0.28, 0))
	return tops


func newspaper_box(pos: Vector3, yaw: float, key := "news_blue") -> void:
	begin(pos, yaw)
	part(Vector3(0.45, 0.6, 0.4), Vector3(0, 0.72, 0), key, 0.03)
	part(Vector3(0.36, 0.22, 0.02), Vector3(0, 0.82, 0.2), "glass_dark", 0.01)
	part(Vector3(0.1, 0.03, 0.04), Vector3(0, 0.66, 0.21), "chrome", 0.008)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			part(Vector3(0.03, 0.42, 0.03), Vector3(sx * 0.18, 0.21, sz * 0.15), "steel", 0.008)
	collide(Vector3(0.45, 1.0, 0.4), Vector3(0, 0.5, 0))
	finish()


## 蓝色邮筒（圆顶）
func mailbox(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.5, 0.85, 0.5), Vector3(0, 0.6, 0), "mailbox", 0.03)
	cyl(0.25, 0.25, 0.5, Vector3(0, 1.03, 0), "mailbox", 10, Vector3(PI * 0.5, 0, 0))
	part(Vector3(0.36, 0.05, 0.04), Vector3(0, 0.98, 0.26), "steel", 0.01)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			part(Vector3(0.04, 0.18, 0.04), Vector3(sx * 0.22, 0.09, sz * 0.22), "steel", 0.008)
	collide(Vector3(0.5, 1.3, 0.5), Vector3(0, 0.65, 0))
	finish()


func street_sign(pos: Vector3, a_text: String, b_text: String, yaw := 0.0) -> void:
	begin(pos, yaw)
	cyl(0.035, 0.035, 3.1, Vector3(0, 1.55, 0), "steel", 6)
	for i in 2:
		var y := 2.95 - i * 0.22
		var rot := Vector3(0, PI * 0.5 * i, 0)
		# 芝加哥路牌按街名长度做，长名字（LEAMINGTON）不会冒出牌子
		var words: String = a_text if i == 0 else b_text
		var blade := part(Vector3(maxf(0.95, words.length() * 0.082 + 0.16), 0.18, 0.02), Vector3(0, y, 0), "sign_green", 0.005, rot)
		for s in [-1.0, 1.0]:
			var lbl := Label3D.new()
			lbl.font = Fonts.get_font("road")
			lbl.text = a_text if i == 0 else b_text
			lbl.font_size = 64
			lbl.pixel_size = 0.0022
			lbl.outline_size = 0
			lbl.modulate = Color(0.9, 0.92, 0.9)
			lbl.position = Vector3(0, 0, s * 0.012)
			lbl.rotation.y = 0.0 if s > 0 else PI
			blade.add_child(lbl)
	part(Vector3(0.12, 0.06, 0.12), Vector3(0, 3.12, 0), "snow_plain", 0.03)
	finish()


func traffic_light(pos: Vector3, yaw: float, arm := 4.5) -> void:
	## 立柱在原点，悬臂伸向本地 +X
	begin(pos, yaw)
	cyl(0.1, 0.13, 5.6, Vector3(0, 2.8, 0), "signal", 8)
	cyl(0.06, 0.08, arm, Vector3(arm * 0.5, 5.4, 0), "signal", 6, Vector3(0, 0, PI * 0.5))
	for k in 2:
		var x := arm * (0.55 + k * 0.4)
		part(Vector3(0.32, 0.95, 0.28), Vector3(x, 4.85, 0), "signal", 0.03)
		for j in 3:
			cyl(0.1, 0.1, 0.02, Vector3(x, 5.15 - j * 0.3, 0.145), "lens_%d" % j, 10, Vector3(PI * 0.5, 0, 0))
			part(Vector3(0.24, 0.02, 0.12), Vector3(x, 5.26 - j * 0.3, 0.2), "signal", 0.005)
	part(Vector3(0.3, 0.4, 0.22), Vector3(0, 1.3, 0.16), "signal", 0.02)   # 行人按钮盒
	collide(Vector3(0.3, 5.6, 0.3), Vector3(0, 2.8, 0))
	finish()
	preload("res://scripts/world/breakaway.gd").fit(_root)


func bus_shelter(pos: Vector3, yaw: float) -> void:
	## 背板在本地 -Z，开口朝 +Z
	begin(pos, yaw)
	var w := 3.6
	var d := 1.4
	var h := 2.4
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			part(Vector3(0.07, h, 0.07), Vector3(sx * w * 0.5, h * 0.5, sz * d * 0.5), "steel", 0.012)
	part(Vector3(w + 0.3, 0.1, d + 0.3), Vector3(0, h + 0.05, 0), "steel", 0.02)
	# 背面玻璃：中间那块碎了只剩框
	for i in 3:
		var x := -w * 0.33 + i * w * 0.33
		part(Vector3(w * 0.32, 0.05, 0.05), Vector3(x, h - 0.1, -d * 0.5), "steel", 0.01)
		if i != 1:
			part(Vector3(w * 0.32, h - 0.3, 0.02), Vector3(x, h * 0.5 + 0.05, -d * 0.5), "glass", 0.005)
	part(Vector3(0.02, h - 0.3, d - 0.1), Vector3(-w * 0.5, h * 0.5 + 0.05, 0), "glass", 0.005)
	# 长椅
	part(Vector3(w * 0.7, 0.05, 0.4), Vector3(0, 0.45, -d * 0.5 + 0.3), "steel", 0.01)
	for s in [-1.0, 1.0]:
		part(Vector3(0.05, 0.45, 0.35), Vector3(s * w * 0.3, 0.22, -d * 0.5 + 0.3), "steel", 0.01)
	collide(Vector3(w, h, 0.2), Vector3(0, h * 0.5, -d * 0.5))
	finish()


func parking_meter(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	cyl(0.035, 0.04, 1.15, Vector3(0, 0.57, 0), "steel", 6)
	part(Vector3(0.2, 0.32, 0.16), Vector3(0, 1.3, 0), "steel", 0.04)
	part(Vector3(0.12, 0.08, 0.02), Vector3(0, 1.36, 0.085), "glass_dark", 0.01)
	finish()


# ================================================================ 垃圾和杂物

## 一堆没人收的垃圾：几个垃圾袋 + 纸箱，n 控制大小
func trash_pile(pos: Vector3, yaw: float, n: int, rng: RandomNumberGenerator) -> void:
	begin(pos, yaw)
	for i in n:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.25 + n * 0.08)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		var key := "trash_bag" if rng.randf() < 0.75 else "trash_bag_white"
		var sz := Vector3(rng.randf_range(0.5, 0.75), rng.randf_range(0.32, 0.48), rng.randf_range(0.5, 0.75))
		var y := sz.y * 0.4 + (0.22 if i > 3 and rng.randf() < 0.5 else 0.0)
		var rot := Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))
		var bag := lump(sz, p + Vector3(0, y, 0), key, rot, 9)
		# 扎口歪向一边
		var knot := cyl(0.015, 0.04, 0.08, Vector3.ZERO, key, 5)
		knot.reparent(bag, false)
		knot.position = Vector3(0.3, 0.42, 0.0)
		knot.rotation = Vector3(0, 0, -0.9)
		knot.scale = Vector3(1.0 / sz.x, 1.0 / sz.y, 1.0 / sz.z) * 0.6
		bag.position.y = sz.y * 0.46
		Loose.attach(bag, sz * 0.82)
	for i in n / 3:
		var s := Vector3(rng.randf_range(0.35, 0.6), rng.randf_range(0.25, 0.45), rng.randf_range(0.35, 0.6))
		box_open(s, Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), rng.randf() * TAU, rng.randf() < 0.3)

	finish()


## 纸箱（翻盖打开），tipped = 倒在地上
func box_open(s: Vector3, p: Vector3, yaw: float, tipped := false) -> void:
	var rot := Vector3(0, yaw, PI * 0.5 if tipped else 0.0)
	var c := part(s, p + Vector3(0, (s.x if tipped else s.y) * 0.5, 0), "cardboard", 0.012, rot)
	if not tipped:
		for k in 2:
			var flap := part(Vector3(s.x * 0.5, 0.01, s.z), Vector3((k - 0.5) * s.x * 0.9, s.y * 0.5 + 0.1, 0), "cardboard", 0.003, Vector3(0, 0, (0.5 - k) * 2.0))
			flap.reparent(c, false)
	Loose.attach(c, s)


func suitcase(pos: Vector3, yaw: float, key: String, lying := true) -> void:
	begin(pos, yaw)
	if lying:
		part(Vector3(0.7, 0.22, 0.45), Vector3(0, 0.11, 0), key, 0.04)
		part(Vector3(0.16, 0.03, 0.03), Vector3(0, 0.12, 0.24), "plastic_black", 0.01)
	else:
		part(Vector3(0.45, 0.7, 0.25), Vector3(0, 0.38, 0), key, 0.04)
		part(Vector3(0.03, 0.25, 0.02), Vector3(-0.12, 0.85, -0.1), "steel", 0.006)
		part(Vector3(0.03, 0.25, 0.02), Vector3(0.12, 0.85, -0.1), "steel", 0.006)
		part(Vector3(0.27, 0.03, 0.03), Vector3(0, 0.97, -0.1), "plastic_black", 0.01)
		for s in [-1.0, 1.0]:
			cyl(0.03, 0.03, 0.03, Vector3(s * 0.18, 0.03, -0.1), "tire", 8, Vector3(0, 0, PI * 0.5))
	finish()
	var size := Vector3(0.7,0.22,0.45) if lying else Vector3(0.45,0.73,0.25)
	Loose.attach(_root, size, Vector3.UP * size.y / 2, 3.0)


func shopping_cart(pos: Vector3, yaw: float, tipped: bool) -> void:
	begin(pos, yaw)
	var holder := Node3D.new()
	_root.add_child(holder)
	if tipped:
		holder.rotation.z = PI * 0.5
		holder.position = Vector3(0.45, 0.3, 0)
	var parts: Array = []
	# 篮子：底 + 四面用细条拼的“网”
	parts.append(part(Vector3(0.55, 0.02, 0.85), Vector3(0, 0.45, 0), "cart_metal", 0.005))
	for s in [-1.0, 1.0]:
		for k in 5:
			parts.append(part(Vector3(0.012, 0.42, 0.012), Vector3(s * 0.28, 0.66, -0.4 + k * 0.2), "cart_metal", 0.003))
		parts.append(part(Vector3(0.014, 0.014, 0.88), Vector3(s * 0.28, 0.87, 0), "cart_metal", 0.004))
	for z in [-0.43, 0.43]:
		for k in 4:
			parts.append(part(Vector3(0.012, 0.42, 0.012), Vector3(-0.21 + k * 0.14, 0.66, z), "cart_metal", 0.003))
		parts.append(part(Vector3(0.57, 0.014, 0.014), Vector3(0, 0.87, z), "cart_metal", 0.004))
	parts.append(part(Vector3(0.5, 0.04, 0.04), Vector3(0, 0.98, -0.52), "cart_red", 0.015))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			parts.append(part(Vector3(0.02, 0.4, 0.02), Vector3(sx * 0.22, 0.24, sz * 0.36), "cart_metal", 0.005))
			parts.append(cyl(0.05, 0.05, 0.03, Vector3(sx * 0.22, 0.05, sz * 0.36), "tire", 8, Vector3(0, 0, PI * 0.5)))
	for p in parts:
		(p as Node).reparent(holder, false)
	finish()
	Loose.attach(holder, Vector3(0.57,0.9,0.93), Vector3(0,0.45,0), 6.0)


func pallet(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	for k in 5:
		part(Vector3(1.2, 0.02, 0.14), Vector3(0, 0.13, -0.4 + k * 0.2), "pallet", 0.004)
	for k in 3:
		part(Vector3(0.1, 0.1, 1.0), Vector3(-0.5 + k * 0.5, 0.06, 0), "pallet", 0.006)
	finish()


## 燃烧桶：锈铁桶，桶口有暗红的余烬，lit = 真的放一盏小火光
func burn_barrel(pos: Vector3, lit: bool) -> void:
	begin(pos, 0.0)
	cyl(0.29, 0.29, 0.88, Vector3(0, 0.44, 0), "drum_rust", 12)
	for y in [0.06, 0.3, 0.58, 0.86]:
		cyl(0.305, 0.305, 0.03, Vector3(0, y, 0), "drum_rust", 12)
	cyl(0.26, 0.26, 0.02, Vector3(0, 0.8, 0), "embers" if lit else "char", 12)
	for k in 5:
		var a := TAU * k / 5.0
		part(Vector3(0.05, 0.05, 0.4), Vector3(cos(a) * 0.08, 0.84, sin(a) * 0.08), "char", 0.01, Vector3(0.4, a, 0))
	if lit:
		var l := OmniLight3D.new()
		l.position = Vector3(0, 1.2, 0)
		l.light_color = Color(1.0, 0.45, 0.15)
		l.light_energy = 1.4
		l.omni_range = 6.0
		l.shadow_enabled = true
		_root.add_child(l)
	collide(Vector3(0.6, 0.9, 0.6), Vector3(0, 0.45, 0))
	finish()


func oil_drum(pos: Vector3, key: String, tipped := false) -> void:
	begin(pos, randf() * TAU)
	var rot := Vector3(0, 0, PI * 0.5) if tipped else Vector3.ZERO
	var c := Vector3(0, 0.29, 0) if tipped else Vector3(0, 0.44, 0)
	cyl(0.29, 0.29, 0.88, c, key, 12, rot)
	finish()
	Loose.attach(_root, Vector3(0.58,0.88,0.58) if not tipped else Vector3(0.88,0.58,0.58), c, 8.0)


# ================================================================ 路障和检查站

## 混凝土隔离墩（截面上宽下窄的梯形，用三层倒角块叠出来）
func jersey_barrier(pos: Vector3, yaw: float, painted := false) -> void:
	begin(pos, yaw)
	var l := 3.0
	part(Vector3(l, 0.25, 0.6), Vector3(0, 0.125, 0), "barrier", 0.04)
	part(Vector3(l, 0.35, 0.36), Vector3(0, 0.42, 0), "barrier", 0.04)
	part(Vector3(l, 0.25, 0.22), Vector3(0, 0.72, 0), "barrier", 0.04)
	if painted:
		for k in 4:
			part(Vector3(0.3, 0.2, 0.37), Vector3(-1.2 + k * 0.8, 0.42, 0), "stripe_orange", 0.01, Vector3(0, 0, 0.5))
	collide(Vector3(l, 0.85, 0.6), Vector3(0, 0.42, 0))
	finish()


## 木制路障架：两个 A 字腿 + 两根红白条纹横杆
func sawhorse(pos: Vector3, yaw: float) -> Array:
	begin(pos, yaw)
	var w := 1.8
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			part(Vector3(0.06, 1.15, 0.05), Vector3(s * (w * 0.5 - 0.15), 0.55, t * 0.17), "barricade_white", 0.01, Vector3(-t * 0.3, 0, 0))
	for k in 2:
		var y := 0.95 - k * 0.4
		for i in 6:
			var key := "stripe_orange" if i % 2 == 0 else "barricade_white"
			part(Vector3(w / 6.0, 0.2, 0.03), Vector3(-w * 0.5 + w / 6.0 * (i + 0.5), y, 0.0), key, 0.005)
	collide(Vector3(w, 1.1, 0.4), Vector3(0, 0.55, 0))
	finish()
	return [_root.global_transform * Vector3(-w * 0.5, 0.95, 0), _root.global_transform * Vector3(w * 0.5, 0.95, 0)]


## 一道沙袋墙，length 沿本地 X，rows 层，错缝堆叠
func sandbag_wall(pos: Vector3, yaw: float, length: float, rows: int, rng: RandomNumberGenerator) -> void:
	begin(pos, yaw)
	var bl := 0.62
	for r in rows:
		var n := int(length / bl)
		var off := (bl * 0.5) if r % 2 == 1 else 0.0
		for i in n:
			var x := -length * 0.5 + bl * 0.5 + i * bl + off
			if x > length * 0.5:
				continue
			lump(Vector3(bl * 0.98, 0.17, 0.36), Vector3(x, 0.08 + r * 0.15, rng.randf_range(-0.02, 0.02)), "sandbag", Vector3(0, rng.randf_range(-0.06, 0.06), rng.randf_range(-0.04, 0.04)), 8)
	collide(Vector3(length, rows * 0.15 + 0.05, 0.4), Vector3(0, (rows * 0.15 + 0.05) * 0.5, 0))
	finish()


## 临时帐篷（A 字形防水布 + 拉绳），开口朝 +Z
func tent(pos: Vector3, yaw: float, key := "tarp_green", l := 3.0, w := 2.4, h := 1.8) -> void:
	begin(pos, yaw)
	var half := w * 0.5
	var slope := sqrt(half * half + h * h)
	var ang := atan2(h, half)
	for s in [-1.0, 1.0]:
		part(Vector3(slope, 0.03, l), Vector3(s * half * 0.5, h * 0.5, 0), key, 0.008, Vector3(0, 0, -s * ang))
	# 后墙三角（棱柱）
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(w, h, 0.03)
	mi.mesh = pm
	mi.material_override = mat.call(key)
	mi.position = Vector3(0, h * 0.5, -l * 0.5)
	_root.add_child(mi)
	part(Vector3(0.05, 0.05, l + 0.3), Vector3(0, h + 0.02, 0), "steel", 0.01)
	for z in [-l * 0.5 - 0.1, l * 0.5 + 0.1]:
		part(Vector3(0.04, h, 0.04), Vector3(0, h * 0.5, z), "steel", 0.008)
	collide(Vector3(w, h, l), Vector3(0, h * 0.5, 0))
	finish()


## 军绿色物资箱
func crate(pos: Vector3, yaw: float, size := Vector3(1.0, 0.5, 0.6)) -> void:
	begin(pos, yaw)
	part(size, Vector3(0, size.y * 0.5, 0), "crate_green", 0.02)
	part(Vector3(size.x + 0.02, size.y * 0.25, size.z + 0.02), Vector3(0, size.y * 0.7, 0), "crate_green", 0.01)
	for s in [-1.0, 1.0]:
		part(Vector3(0.06, 0.03, 0.12), Vector3(s * (size.x * 0.5 + 0.02), size.y * 0.6, 0), "steel", 0.008)
	collide(size, Vector3(0, size.y * 0.5, 0))
	finish()


## 探照灯塔（没电，不亮）
func floodlight(pos: Vector3, yaw: float, powered := false) -> void:
	begin(pos, yaw)
	part(Vector3(1.6, 0.25, 1.0), Vector3(0, 0.35, 0), "generator_yellow", 0.04)
	for s in [-1.0, 1.0]:
		cyl(0.18, 0.18, 0.12, Vector3(s * 0.6, 0.18, 0), "tire", 10, Vector3(0, 0, PI * 0.5))
	cyl(0.05, 0.07, 4.6, Vector3(0, 2.7, 0), "steel", 6)
	part(Vector3(1.4, 0.06, 0.06), Vector3(0, 4.95, 0), "steel", 0.01)
	for k in 4:
		var x := -0.6 + k * 0.4
		part(Vector3(0.3, 0.26, 0.16), Vector3(x, 5.15, 0.05), "steel", 0.02, Vector3(0.35, 0, 0))
		part(Vector3(0.25, 0.2, 0.01), Vector3(x, 5.12, 0.14), "window_warm" if powered else "headlight", 0.01, Vector3(0.35, 0, 0))
	collide(Vector3(1.6, 5.3, 1.0), Vector3(0, 2.65, 0))
	finish()


## 铁丝网围栏一段（可以挂防水布）。length 沿本地 X
func fence_panel(pos: Vector3, yaw: float, length: float, tarp: bool) -> void:
	begin(pos, yaw)
	var h := 2.0
	for s in [-1.0, 1.0]:
		cyl(0.03, 0.03, h, Vector3(s * length * 0.5, h * 0.5, 0), "steel", 6)
		part(Vector3(0.12, 0.12, 0.6), Vector3(s * length * 0.5, 0.06, 0), "barrier", 0.02)   # 底座
	part(Vector3(length, 0.03, 0.03), Vector3(0, h - 0.02, 0), "steel", 0.008)
	part(Vector3(length, h - 0.1, 0.01), Vector3(0, h * 0.5, 0), "chainlink", 0.0)
	if tarp:
		part(Vector3(length * 0.9, h * 0.6, 0.015), Vector3(0, h * 0.45, 0.02), "tarp_blue", 0.004, Vector3(0, 0, randf_range(-0.05, 0.05)))
	collide(Vector3(length, h, 0.2), Vector3(0, h * 0.5, 0))
	finish()


func cone(pos: Vector3) -> void:
	begin(pos, 0.0)
	part(Vector3(0.36, 0.03, 0.36), Vector3(0, 0.015, 0), "cone", 0.008)
	cyl(0.025, 0.13, 0.65, Vector3(0, 0.355, 0), "cone", 8)
	cyl(0.08, 0.1, 0.1, Vector3(0, 0.36, 0), "barricade_white", 8)
	finish()


## 空调外机（挂墙或落地）
func ac_unit(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.8, 0.6, 0.32), Vector3(0, 0.3, 0), "appliance", 0.02)
	cyl(0.22, 0.22, 0.02, Vector3(-0.12, 0.3, 0.165), "plastic_black", 12, Vector3(PI * 0.5, 0, 0))
	for k in 4:
		part(Vector3(0.44, 0.012, 0.01), Vector3(-0.12, 0.14 + k * 0.1, 0.18), "steel", 0.003)
	finish()


## 楼外的消防梯：每层一个平台 + 栏杆 + 斜梯，floors 层，贴墙一面在本地 -Z
func fire_escape(pos: Vector3, yaw: float, floors: int, w := 2.6, base_y := 3.2) -> void:
	begin(pos, yaw)
	var d := 0.9
	for f in floors:
		var y := base_y + f * 3.0
		collide(Vector3(w, 0.06, d), Vector3(0, y, d/2))
		guard(_root, Vector3(-w/2, y, d), Vector3(w/2, y, d))
		for side in [-1.0, 1.0]:
			guard(_root, Vector3(side*w/2, y, 0), Vector3(side*w/2, y, d))
		part(Vector3(w, 0.05, d), Vector3(0, y, d * 0.5), "fire_escape", 0.008)
		part(Vector3(w, 0.04, 0.04), Vector3(0, y + 0.95, d), "fire_escape", 0.006)
		for i in 8:
			part(Vector3(0.02, 0.95, 0.02), Vector3(-w * 0.5 + i * w / 7.0, y + 0.47, d), "fire_escape", 0.004)
		for s in [-1.0, 1.0]:
			part(Vector3(0.04, 0.04, d), Vector3(s * w * 0.5, y + 0.95, d * 0.5), "fire_escape", 0.006)
			part(Vector3(0.045, 0.95, 0.045), Vector3(s * w * 0.5, y + 0.475, 0.035), "fire_escape", 0.005)
			part(Vector3(0.055, 1.0, 0.055), Vector3(s * w * 0.4, y - 0.32, 0.36), "fire_escape", 0.006, Vector3(atan2(0.8, 0.6), 0, 0))   # 斜撑
		if f < floors - 1:
			# 斜梯：从这一层右边爬到上一层左边
			var run := w * 0.75
			var ang := atan2(3.0, run)
			var seg_len := sqrt(run * run + 9.0)
			var stair := part(Vector3(seg_len, 0.04, 0.6), Vector3(0, y + 1.5, d * 0.5), "fire_escape", 0.006, Vector3(0, 0, ang))
			var n := int(seg_len / 0.25)
			for k in n:
				var t := (k + 0.5) / n - 0.5
				part(Vector3(0.05, 0.03, 0.56), Vector3(t * run, y + 1.5 + t * 3.0 + 0.04, d * 0.5), "fire_escape", 0.004)
	# 最底下收起来的梯子
	part(Vector3(0.45, 2.4, 0.04), Vector3(w * 0.35, base_y - 1.0, d), "fire_escape", 0.006)
	finish()


## 雪地上的一溜脚印/车辙不做；这里做一块倒在地上的告示牌
## 芝加哥主干道的“雪天紧急路线”牌：积雪两英寸以上时禁止停车，违者拖车。
## 白底，上面一条红底白字 SNOW ROUTE，下面黑字。牌面朝本地 +Z。
func snow_route_sign(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	cyl(0.03, 0.03, 2.9, Vector3(0, 1.45, -0.03), "steel", 6)
	part(Vector3(0.46, 0.76, 0.015), Vector3(0, 2.2, 0), "barricade_white", 0.004)
	part(Vector3(0.44, 0.16, 0.017), Vector3(0, 2.48, 0.001), "stripe_red", 0.003)
	part(Vector3(0.1, 0.05, 0.1), Vector3(0, 2.6, -0.03), "snow_plain", 0.02)
	var lines := [["SNOW ROUTE", 2.48, Color(0.97, 0.97, 0.95), 52], ["NO PARKING\nWHEN 2 INCHES\nOF SNOW\nON STREET", 2.2, Color(0.08, 0.08, 0.09), 34], ["TOW ZONE", 1.91, Color(0.7, 0.06, 0.05), 44]]
	for ln in lines:
		var lbl := Label3D.new()
		lbl.font = Fonts.get_font("road")
		lbl.text = ln[0]
		lbl.font_size = ln[3]
		lbl.pixel_size = 0.0021
		lbl.outline_size = 0
		lbl.modulate = ln[2]
		lbl.position = Vector3(0, ln[1], 0.011)
		_root.add_child(lbl)
	finish()


func notice_sign(pos: Vector3, yaw: float, text: String) -> void:
	begin(pos, yaw)
	part(Vector3(1.2, 0.8, 0.03), Vector3(0, 1.4, 0), "barricade_white", 0.01)
	part(Vector3(1.24, 0.08, 0.035), Vector3(0, 1.82, 0), "stripe_red", 0.01)
	cyl(0.03, 0.03, 1.1, Vector3(0, 0.55, -0.03), "steel", 6)
	var lbl := Label3D.new()
	lbl.font = Fonts.get_font("road")
	lbl.text = text
	lbl.font_size = 64
	lbl.pixel_size = 0.0028
	lbl.modulate = Color(0.12, 0.1, 0.1)
	lbl.outline_size = 0
	lbl.width = 380
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.position = Vector3(0, 1.38, 0.02)
	_root.add_child(lbl)
	finish()
