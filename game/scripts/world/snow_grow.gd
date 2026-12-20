extends RefCounted
## 积雪随雪量变厚（用户要求："在建筑上增加积雪。随着雪更大，上面的雪也更厚。"）
## 所有用街道 "snow" 材质的方块（楼顶、窗台、檐口、雨棚、车顶、长椅……）换成 snow_grow.gdshader：
## 天气（weather.gd）按暴风雪强度慢慢攒雪 cover（0~1），这里把它换算成额外厚度，统一改一个材质参数，不重建网格。
## 地面雪堆（Drift、雪脊）不是方块，原点在底部，保持原来的材质不长。
## 用户嫌平板一样的雪"像铺了层地毯"，所以方块积雪在合批时换成 pillow() 生成的自然雪堆：
## 中间厚、边缘薄而且是圆的，表面按世界坐标的噪声高低不平，靠墙一侧堆得高一点。

const MAX_EXTRA := 0.08          ## 暴风雪攒满时，每块积雪最多额外长高 8 厘米（用户要求：有上限，不能夸张）
static var _mat: ShaderMaterial
static var _depth := -1.0


## 这个材质的方块该不该长（street_builder._mat("snow") 打了标记）
static func grows(m: Material) -> bool:
	return m != null and m.has_meta("snow_grow")


static func material(src: StandardMaterial3D) -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://scripts/world/snow_grow.gdshader")
		_mat.set_shader_parameter("tex_normal", src.normal_texture)
		_mat.set_shader_parameter("tex_arm", src.roughness_texture)
		_mat.set_shader_parameter("tile_scale", src.uv1_scale.x)
		_mat.set_shader_parameter("depth", maxf(_depth, 0.0))
	return _mat


## cover：0 = 平时的雪，1 = 暴风雪攒满
static func set_cover(cover: float) -> void:
	var d := snappedf(clampf(cover, 0.0, 1.0) * MAX_EXTRA, 0.002)
	if d == _depth:
		return
	_depth = d
	if _mat:
		_mat.set_shader_parameter("depth", d)


static var _noise: FastNoiseLite
static var _wind := 0.0            ## 三角形绕向：和 BoxMesh 一致（运行时从方块网格里量出来）


## 一块自然积雪：底面贴着原来方块的底，顶面是起伏的雪堆。
##   size：原来方块的尺寸（y 是平均厚度）
##   xf：方块中心 → 输出坐标（合批坐标）的变换，不带缩放
##   wxf：方块中心 → 世界坐标，用来取噪声，相邻的雪块花纹接得上
##   wall：方块本地坐标里靠墙那一侧的方向（±X 或 ±Z），没墙就是零向量
## 返回 [顶点, 法线, 顶点色]；顶点色 r 是这个顶点跟着雪量往上长的比例（底面是 0）
static func pillow(size: Vector3, xf: Transform3D, wxf: Transform3D, wall := Vector3.ZERO) -> Array:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 31
		_noise.frequency = 0.55
		_noise.fractal_octaves = 3
	if _wind == 0.0:
		var c := BoxMesh.new().get_mesh_arrays()
		var v: PackedVector3Array = c[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = c[Mesh.ARRAY_INDEX]
		var nv: PackedVector3Array = c[Mesh.ARRAY_NORMAL]
		_wind = signf((v[ix[1]] - v[ix[0]]).cross(v[ix[2]] - v[ix[0]]).dot(nv[ix[0]]))
	var t := size.y
	var y0 := -t * 0.5
	# 不靠墙的边稍微探出去一点（雪会挂出边缘），靠墙那边不动
	var ov := clampf(t * 0.5, 0.004, 0.03)
	var xa := -size.x * 0.5 - (0.0 if wall.x < -0.5 else ov)
	var xb := size.x * 0.5 + (0.0 if wall.x > 0.5 else ov)
	var za := -size.z * 0.5 - (0.0 if wall.z < -0.5 else ov)
	var zb := size.z * 0.5 + (0.0 if wall.z > 0.5 else ov)
	var a := (xb - xa) * 0.5
	var b := (zb - za) * 0.5
	var cx := (xa + xb) * 0.5
	var cz := (za + zb) * 0.5
	# 格子数控制在每边 3~14（格点往边上挤，圆边够圆；中间大片靠噪声和法线就够了）
	var nx := clampi(ceili(size.x / 0.35), 3, 14)
	var nz := clampi(ceili(size.z / 0.35), 3, 14)
	var r := clampf(t * 3.0, 0.01, minf(a, b) * 0.95)      # 边缘圆角的宽度
	var big := clampf(minf(size.x, size.z) / 3.0, 0.0, 1.0)   # 大片的（屋顶）起伏更明显
	var hs := []                                     # 每个格点的厚度
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	# 格点往边上挤一点（边缘的圆弧要更密才圆）
	for i in nx + 1:
		var u := float(i) / nx * 2.0 - 1.0
		xs.append(cx + a * signf(u) * (1.0 - pow(1.0 - absf(u), 1.6)))
	for j in nz + 1:
		var u := float(j) / nz * 2.0 - 1.0
		zs.append(cz + b * signf(u) * (1.0 - pow(1.0 - absf(u), 1.6)))
	for i in nx + 1:
		var row := PackedFloat32Array()
		for j in nz + 1:
			var x := xs[i] - cx
			var z := zs[j] - cz
			# 到边的距离：靠墙那条边不算（雪顶着墙，不会在墙根那里变薄）
			var d := INF
			if wall.x <= 0.5: d = minf(d, a - x)
			if wall.x >= -0.5: d = minf(d, a + x)
			if wall.z <= 0.5: d = minf(d, b - z)
			if wall.z >= -0.5: d = minf(d, b + z)
			var q := clampf(d / r, 0.0, 1.0)
			var prof := 0.06 + 0.94 * sqrt(q * (2.0 - q))    # 四分之一圆弧的截面
			if wall != Vector3.ZERO:
				var k := (x * wall.x / a) if absf(wall.x) > 0.5 else (z * wall.z / b)
				prof *= 1.0 + 0.45 * pow(clampf(k, 0.0, 1.0), 2.0)
			var w := wxf * Vector3(xs[i], y0, zs[j])
			var n := _noise.get_noise_2d(w.x, w.z)
			row.append(t * prof * (1.0 + n * lerpf(0.22, 0.4, big)))
		hs.append(row)
	var verts := []                  # lambda 里要往里加，用引用类型的 Array（Packed 数组会被按值捕获）
	var norms := []
	var cols := []
	var basis := xf.basis
	var top := func(i: int, j: int) -> Vector3:
		return Vector3(xs[i], y0 + hs[i][j], zs[j])
	var nrm := func(i: int, j: int) -> Vector3:
		var i0 := maxi(i - 1, 0)
		var i1 := mini(i + 1, nx)
		var j0 := maxi(j - 1, 0)
		var j1 := mini(j + 1, nz)
		var dx: float = (hs[i1][j] - hs[i0][j]) / (xs[i1] - xs[i0])
		var dz: float = (hs[i][j1] - hs[i][j0]) / (zs[j1] - zs[j0])
		return Vector3(-dx, 1.0, -dz).normalized()
	var emit := func(p: Array, n: Array, g: Array, out: Vector3) -> void:
		# 按 BoxMesh 的绕向输出，保证正面朝外
		if signf((p[1] - p[0]).cross(p[2] - p[0]).dot(out)) != _wind:
			p = [p[0], p[2], p[1]]
			n = [n[0], n[2], n[1]]
			g = [g[0], g[2], g[1]]
		for q in 3:
			verts.append(xf * (p[q] as Vector3))
			norms.append(basis * (n[q] as Vector3))
			cols.append(Color(g[q], 0.0, 0.0, 0.0))
	# 顶面
	for i in nx:
		for j in nz:
			var p00: Vector3 = top.call(i, j)
			var p10: Vector3 = top.call(i + 1, j)
			var p01: Vector3 = top.call(i, j + 1)
			var p11: Vector3 = top.call(i + 1, j + 1)
			var n00: Vector3 = nrm.call(i, j)
			var n10: Vector3 = nrm.call(i + 1, j)
			var n01: Vector3 = nrm.call(i, j + 1)
			var n11: Vector3 = nrm.call(i + 1, j + 1)
			var g00: float = hs[i][j] / t
			var g10: float = hs[i + 1][j] / t
			var g01: float = hs[i][j + 1] / t
			var g11: float = hs[i + 1][j + 1] / t
			emit.call([p00, p10, p11], [n00, n10, n11], [g00, g10, g11], Vector3.UP)
			emit.call([p00, p11, p01], [n00, n11, n01], [g00, g11, g01], Vector3.UP)
	# 四周的边（从雪顶边缘垂到底面）
	var ring := []                     # [起点 i, j, 终点 i, j, 朝外方向]
	for i in nx: ring.append([i, 0, i + 1, 0, Vector3(0, 0, -1)])
	for j in nz: ring.append([nx, j, nx, j + 1, Vector3(1, 0, 0)])
	for i in range(nx, 0, -1): ring.append([i, nz, i - 1, nz, Vector3(0, 0, 1)])
	for j in range(nz, 0, -1): ring.append([0, j, 0, j - 1, Vector3(-1, 0, 0)])
	for e in ring:
		var i: int = e[0]
		var j: int = e[1]
		var i2: int = e[2]
		var j2: int = e[3]
		var out: Vector3 = e[4]
		var p: Vector3 = top.call(i, j)
		var q: Vector3 = top.call(i2, j2)
		var pb := Vector3(p.x, y0, p.z)
		var qb := Vector3(q.x, y0, q.z)
		var gp: float = hs[i][j] / t
		var gq: float = hs[i2][j2] / t
		emit.call([p, q, qb], [out, out, out], [gp, gq, 0.0], out)
		emit.call([p, qb, pb], [out, out, out], [gp, 0.0, 0.0], out)
	# 底面
	var c0 := Vector3(xa, y0, za)
	var c1 := Vector3(xb, y0, za)
	var c2 := Vector3(xb, y0, zb)
	var c3 := Vector3(xa, y0, zb)
	var dn := Vector3.DOWN
	emit.call([c0, c1, c2], [dn, dn, dn], [0.0, 0.0, 0.0], dn)
	emit.call([c0, c2, c3], [dn, dn, dn], [0.0, 0.0, 0.0], dn)
	return [PackedVector3Array(verts), PackedVector3Array(norms), PackedColorArray(cols)]
