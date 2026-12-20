extends Node3D
## 左手腕上的电子表（黑色树脂表壳、液晶屏、表带绕在手套护腕外面）。
## 单位和手臂一样（枪模单位，约 1.16 cm）。表的局部坐标：+Z 朝外（手背方向），+Y 沿前臂朝手指。
## follow(rig)：每帧按手腕处的蒙皮权重，在前臂骨和手骨之间插值，贴着手套护腕走，不会和蒙皮错开。
## 液晶屏的画面由 LCD（SubViewport）画出来，几只表共用一张贴图。

const Rig = preload("res://scripts/weapons/arm_rig.gd")
## 表在手臂骨架里的静止位置：手腕往回 3 单位，手背一侧（-Z）贴着护腕
const AT := Vector3(0.0, -3.0, -2.42)

var rig
var screen_mat := StandardMaterial3D.new()
var _w := 0.0
var _fore_local := Transform3D.IDENTITY
var _hand_local := Transform3D.IDENTITY


func build(arm, lcd_texture: Texture2D) -> void:
	rig = arm
	_w = Rig.wrist_w(AT.y)
	# 表的局部 +Z = 骨架 -Z（手背），+Y = 骨架 +Y；X 取叉乘保证右手系
	var b := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))
	var rest := Transform3D(b, AT)
	_fore_local = Transform3D(Basis.IDENTITY, Vector3(0, -Rig.FORE, 0)).affine_inverse() * rest
	_hand_local = rest
	_build_mesh(lcd_texture)
	rig.skel.add_child(self)


func follow() -> void:
	var sk: Skeleton3D = rig.skel
	var fore := sk.get_bone_global_pose(Rig.B_FORE) * _fore_local
	var hand := sk.get_bone_global_pose(Rig.B_HAND) * _hand_local
	var q := fore.basis.get_rotation_quaternion().slerp(hand.basis.get_rotation_quaternion(), _w)
	transform = Transform3D(Basis(q), fore.origin.lerp(hand.origin, _w))


func _process(_dt: float) -> void:
	if is_visible_in_tree():
		follow()


# ---------------- 模型 ----------------

func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## 倒角矩形轮廓（逆时针）
static func _outline(hx: float, hy: float, ch: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(-hx + ch, -hy), Vector2(hx - ch, -hy), Vector2(hx, -hy + ch), Vector2(hx, hy - ch),
		Vector2(hx - ch, hy), Vector2(-hx + ch, hy), Vector2(-hx, hy - ch), Vector2(-hx, -hy + ch)])


static func _inset(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in poly: c += p
	c /= poly.size()
	var out := PackedVector2Array()
	for p in poly: out.append(p + (c - p).normalized() * d)
	return out


## 把轮廓从 z0 挤出到 z1，顶面边缘往里倒一圈斜角（inset），顶面封口。
func _prism(st: SurfaceTool, poly: PackedVector2Array, z0: float, z1: float, inset: float, cap := true) -> void:
	var n := poly.size()
	var top := _inset(poly, inset)
	var zb := z1 - inset * 0.8
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		_quad(st, Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, zb), Vector3(a.x, a.y, zb))
		var ta := top[i]
		var tb := top[(i + 1) % n]
		_quad(st, Vector3(a.x, a.y, zb), Vector3(b.x, b.y, zb), Vector3(tb.x, tb.y, z1), Vector3(ta.x, ta.y, z1))
	if cap:
		var idx := Geometry2D.triangulate_polygon(top)
		for i in range(0, idx.size(), 3):
			for k in [0, 1, 2]:
				var p := top[idx[i + k]]
				st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3(p.x, p.y, z1))


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var nrm := (b - a).cross(d - a).normalized()
	for p in [a, b, c, a, c, d]:
		st.set_normal(nrm)
		st.add_vertex(p)


func _build_mesh(lcd_texture: Texture2D) -> void:
	var resin := _mat(Color(0.045, 0.045, 0.05), 0.55)
	var bezel_m := _mat(Color(0.13, 0.135, 0.14), 0.4, 0.2)
	var strap_m := _mat(Color(0.035, 0.035, 0.04), 0.78)
	var accent := _mat(Color(0.85, 0.42, 0.12), 0.45)

	# 表壳：倒角矩形，4.4 × 4.6，厚 1.3；上面一圈深灰表圈
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(st, _outline(2.05, 2.55, 0.72), 0.0, 1.05, 0.12)
	var case_mi := MeshInstance3D.new()
	case_mi.mesh = st.commit()
	case_mi.material_override = resin
	add_child(case_mi)
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := _outline(1.86, 2.36, 0.6)
	_prism(st2, ring, 1.0, 1.32, 0.16, false)
	# 表圈顶面：外轮廓和屏幕窗口之间的一圈
	var win := _outline(1.22, 1.62, 0.22)
	var top := _inset(ring, 0.16)
	for i in ring.size():
		var a := top[i]
		var b := top[(i + 1) % ring.size()]
		var wa := win[i]
		var wb := win[(i + 1) % win.size()]
		_quad(st2, Vector3(a.x, a.y, 1.32), Vector3(b.x, b.y, 1.32), Vector3(wb.x, wb.y, 1.32), Vector3(wa.x, wa.y, 1.32))
		# 窗口内壁往下到屏幕
		_quad(st2, Vector3(wa.x, wa.y, 1.32), Vector3(wb.x, wb.y, 1.32), Vector3(wb.x, wb.y, 1.12), Vector3(wa.x, wa.y, 1.12))
	var bezel := MeshInstance3D.new()
	bezel.mesh = st2.commit()
	bezel.material_override = bezel_m
	add_child(bezel)

	# 液晶屏：贴图就是 LCD 画面；背光时自发光
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.2, 2.44)
	scr.mesh = q
	scr.position = Vector3(0, 0, 1.121)
	# 屏幕横着沿前臂：画面右边朝手指（+Y），画面上边朝小指一侧（-X，抬腕时离身体远的那边）
	scr.rotation.z = PI / 2
	screen_mat.albedo_texture = lcd_texture
	screen_mat.roughness = 0.32
	screen_mat.metallic_specular = 0.35
	screen_mat.emission_enabled = true
	screen_mat.emission_texture = lcd_texture
	screen_mat.emission = Color.BLACK
	screen_mat.emission_energy_multiplier = 1.0
	scr.material_override = screen_mat
	add_child(scr)

	# 表圈下沿一道橙色细线、四个侧键
	var line := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.07, 1.9, 0.02)
	line.mesh = lb
	line.position = Vector3(1.5, 0, 1.325)
	line.material_override = accent
	add_child(line)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var btn := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 0.36, 0.42)
			btn.mesh = bm
			btn.position = Vector3(sx * 0.95, sy * 2.6, 0.6)
			btn.material_override = bezel_m
			add_child(btn)

	# 表带：绕着护腕一圈的扁带（护腕截面近似椭圆，表带比护腕略松一点）
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cz := -2.42
	var rx := 3.1
	var rz := 2.62
	var segs := 28
	var hw := 1.0
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var o0 := Vector3(sin(a0) * rx, 0, cz + cos(a0) * rz)
		var o1 := Vector3(sin(a1) * rx, 0, cz + cos(a1) * rz)
		var n0 := Vector3(sin(a0) / rx, 0, cos(a0) / rz).normalized()
		var n1 := Vector3(sin(a1) / rx, 0, cos(a1) / rz).normalized()
		var t := 0.32
		var i0 := o0 - n0 * t
		var i1 := o1 - n1 * t
		var up := Vector3(0, hw, 0)
		_quad(sb, o0 - up, o1 - up, o1 + up, o0 + up)
		_quad(sb, i0 + up, i1 + up, i1 - up, i0 - up)
		_quad(sb, o0 + up, o1 + up, i1 + up, i0 + up)
		_quad(sb, i0 - up, i1 - up, o1 - up, o0 - up)
	var strap := MeshInstance3D.new()
	strap.mesh = sb.commit()
	strap.material_override = strap_m
	add_child(strap)

	for mi in find_children("*", "MeshInstance3D", true, false):
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 背光：0 关，1 全亮
func set_backlight(v: float) -> void:
	screen_mat.emission = Color(1, 1, 1) * v
	screen_mat.emission_energy_multiplier = 1.0
