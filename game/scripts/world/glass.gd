extends RefCounted
## 能被子弹打碎的玻璃。场景建完、合并静态网格之前调用 register(street)：
## 找出所有薄片状的玻璃网格（透明玻璃、深色窗玻璃、车窗），给每块加一个只给子弹检测用的碰撞体（第 8 层），
## 并打上 "glass" 标记，static_batches 会跳过它们，这样每块玻璃都能单独碎掉。

const LAYER := 1 << 7


static func is_glass_material(m: Material) -> bool:
	var s := m as StandardMaterial3D
	if not s:
		return false
	if s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and s.albedo_color.a < 0.5:
		return true
	# 深色、光滑、带点金属反光的窗玻璃（平房窗、车窗、橱窗）
	var c := s.albedo_color
	return maxf(c.r, maxf(c.g, c.b)) < 0.16 and s.roughness <= 0.12 and s.metallic >= 0.25 and s.metallic < 0.9


static func register(root: Node) -> int:
	var n := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh or not is_glass_material(mi.material_override):
			continue
		var box := mi.get_aabb()
		var d := [box.size.x, box.size.y, box.size.z]
		d.sort()
		if d[0] > 0.08 or d[1] < 0.2:
			continue                     # 地上的碎片、细条之类不算
		var body := StaticBody3D.new()
		body.collision_layer = LAYER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = box.size.max(Vector3.ONE * 0.02)
		shape.shape = b
		shape.position = box.get_center()
		body.add_child(shape)
		body.set_meta("glass", mi)
		mi.add_child(body)
		mi.set_meta("glass", true)
		# 能打碎的玻璃每块单独画一次：普通窗户大小的，110 米外不画（那么远透明玻璃本来就看不出来）
		if d[1] * d[2] < 6.0 and mi.visibility_range_end == 0.0:
			mi.visibility_range_end = 110.0
			mi.visibility_range_end_margin = 8.0
		n += 1
	return n
