extends RefCounted
## 素材工具（Poly Haven 下载的模型和贴图）。全部是静态函数，用法：
##   const Assets := preload("res://scripts/world/asset_lib.gd")
##   Assets.spawn(self, "Sofa_01", Vector3(1, 0, 2), PI * 0.5)
##   mat = Assets.pbr("red_brick_03", 2.0)
##
## 室外物件放置时传 outdoor = true：会加一层“积雪覆盖层”材质，
## 所有朝上的面自动变白（用户要求：雪必须无处不在）。

const MODEL_DIR := "res://assets/polyhaven/models/%s/%s_1k.gltf"
const TEX_DIR := "res://assets/polyhaven/textures/%s/%s_%s.jpg"

static var _scenes := {}
static var _pbr := {}
static var _snow_overlay: ShaderMaterial
static var _ice_tex: Array = []



## 真实贴图材质。tile_m：一张贴图覆盖多少米；用三平面投影，所以方块怎么拉伸都不会变形。
## use_albedo = false：只用法线和粗糙度（凹凸质感），颜色用 tint 纯色。贴图本身颜色太脏时用。
static func pbr(name: String, tile_m: float, tint := Color.WHITE, rough_mul := 1.0, use_albedo := true) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [name, tile_m, tint, rough_mul, use_albedo]
	if _pbr.has(key):
		return _pbr[key]
	var m := StandardMaterial3D.new()
	if use_albedo:
		m.albedo_texture = load(TEX_DIR % [name, name, "diff"])
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(TEX_DIR % [name, name, "nor"])
	var arm: Texture2D = load(TEX_DIR % [name, name, "arm"])
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = rough_mul
	m.metallic_texture = arm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	var s := 1.0 / tile_m
	m.uv1_scale = Vector3(s, s, s)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_pbr[key] = m
	return m


## 放一个模型。
##   child：只要文件里的某个子节点（有些文件并排放了好几个变体），按名字找，"" 表示整个文件
##   collide：按包围盒加一个碰撞体
##   outdoor：加积雪覆盖层
static func spawn(parent: Node3D, name: String, pos: Vector3, yaw := 0.0, outdoor := false, collide := true, child := "", scale := 1.0) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load(MODEL_DIR % [name, name])
	var ps: PackedScene = _scenes[name]
	var inst: Node3D = ps.instantiate()
	var node: Node3D = inst
	if child != "":
		var found := inst.find_child(child, true, false)
		if found is Node3D:
			node = found
			node.get_parent().remove_child(node)
			node.transform = Transform3D.IDENTITY
			inst.free()
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale
	parent.add_child(node)
	if outdoor:
		_apply_overlay(node, snow_overlay())
	# 下载的模型每个零件自带材质，合不了批：按整件大小给个可见距离，远了就不画
	var whole := local_aabb(node).size.length() * scale
	var far := 45.0 if whole < 1.2 else (75.0 if whole < 3.5 else (130.0 if whole < 8.0 else 0.0))
	if not outdoor and far > 0.0:
		far = minf(far, 55.0)    # 屋里的东西只能隔着窗户看见
	if far > 0.0:
		for g in node.find_children("*", "GeometryInstance3D", true, false):
			var gi := g as GeometryInstance3D
			if gi.visibility_range_end == 0.0:
				gi.visibility_range_end = far
				gi.visibility_range_end_margin = 5.0
	if collide:
		var box := local_aabb(node)
		if box.size.length() > 0.01:
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = box.size
			shape.shape = bs
			shape.position = box.get_center()
			body.add_child(shape)
			node.add_child(body)
	return node


## 节点（含子节点）在它自己坐标系里的包围盒
static func local_aabb(n: Node3D) -> AABB:
	return _aabb(n, Transform3D.IDENTITY, true)


static func _aabb(n: Node, xf: Transform3D, is_root: bool) -> AABB:
	var out := AABB()
	var first := true
	var t := xf
	if n is Node3D and not is_root:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		out = t * (n as MeshInstance3D).get_aabb()
		first = false
	for c in n.get_children():
		var b := _aabb(c, t, false)
		if b.size != Vector3.ZERO:
			out = b if first else out.merge(b)
			first = false
	return out


static func _apply_overlay(n: Node, mat: Material) -> void:
	if n is GeometryInstance3D and not (n is Label3D):
		(n as GeometryInstance3D).material_overlay = mat
	for c in n.get_children():
		_apply_overlay(c, mat)


## 积雪覆盖层：朝上的面盖上雪，边缘用噪声打散，侧面和底面不受影响
static func snow_overlay() -> ShaderMaterial:
	if _snow_overlay:
		return _snow_overlay
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float coverage = 0.45;
varying vec3 world_n;
varying vec3 world_p;
void vertex() {
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * 0.004;
}
void fragment() {
	float n = texture(noise_tex, world_p.xz * 0.35).r;
	float fine = texture(noise_tex, world_p.xz * 3.1 + world_p.y * 1.7).r;
	float grain = texture(noise_tex, world_p.xz * 11.0 + world_p.y * 5.0).r;
	// 顶面：法线越朝上积得越满，边缘只轻微打散
	float top = smoothstep(0.62, 0.8, world_n.y + (n - 0.5) * 0.12);
	// 侧面：迎风面挂一层很淡的霜，靠上的地方多一点
	// 侧面按竖直平面取噪声（不用 xz，否则会拉成一道道竖条纹）
	float sfine = texture(noise_tex, vec2(world_p.x + world_p.z, world_p.y) * 2.3).r;
	float side = (1.0 - abs(world_n.y)) * smoothstep(0.55, 0.8, sfine) * 0.14;
	float a = max(top, side * 0.0);   // 侧面霜先关掉：低模面太大，霜会拉成条纹
	vec3 snow = vec3(0.86, 0.89, 0.94) * (0.95 + grain * 0.05);
	// 背光处偏冷蓝，像真雪那样
	snow = mix(snow * vec3(0.82, 0.88, 1.0), snow, clamp(dot(NORMAL, VIEW) * 1.5, 0.0, 1.0));
	ALBEDO = snow;
	ROUGHNESS = mix(0.55, 0.85, grain);
	SPECULAR = 0.35;
	// 雪晶闪光：随视角变化的小亮点
	float cell = fract(sin(dot(floor(world_p * 55.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALPHA = a;
}
"""
	_snow_overlay = ShaderMaterial.new()
	_snow_overlay.shader = sh
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	_snow_overlay.set_shader_parameter("noise_tex", nt)
	return _snow_overlay


static func dress_snow(m: StandardMaterial3D) -> StandardMaterial3D:
	m.albedo_color = Color(0.88, 0.91, 0.96)
	m.roughness = 0.72
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	m.next_pass = null
	return m


## 一条被铲雪车推出来的雪堆：不规则的山脊截面，两头逐渐矮下去融进地面，表面坑坑洼洼。
## 本地 Z 是长度方向，宽 w，高 h。
static func snow_ridge_mesh(length: float, w: float, h: float, seed: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.7
	noise.fractal_octaves = 3
	var nz := maxi(6, int(length / 0.35))
	var nx := 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for j in nz + 1:
		var row: Array = []
		var t := float(j) / nz
		var z := (t - 0.5) * length
		var taper := smoothstep(0.0, 0.18, t) * smoothstep(1.0, 0.82, t)
		var ridge_off := noise.get_noise_2d(z * 0.6, 50.0) * w * 0.12
		for i in nx + 1:
			var u := float(i) / nx * 2.0 - 1.0
			var x := u * w * 0.5 * (0.85 + 0.3 * (noise.get_noise_2d(z, 9.0) * 0.5 + 0.5))
			var prof := pow(maxf(0.0, 1.0 - pow(absf(u - ridge_off / w), 1.6)), 0.8)
			var bump := noise.get_noise_2d(x * 2.0, z * 2.0) * 0.18 + noise.get_noise_2d(x * 6.0, z * 6.0) * 0.05
			var y := h * taper * prof * (0.85 + bump)
			if i == 0 or i == nx:
				y = -0.02
			row.append(Vector3(x, y, z))
		pts.append(row)
	for j in nz:
		for i in nx:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][i + 1]
			for v in [a, b, c, b, d, c]:
				st.set_uv(Vector2(v.x, v.z))
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## 地上的一片薄冰（Decal 贴花投在地面上）：边缘自然过渡，有裂纹和光泽变化
static func ice_decal(parent: Node3D, pos: Vector3, size: Vector2, yaw: float, variant: int) -> Decal:
	if _ice_tex.is_empty():
		for v in 3:
			_ice_tex.append(_make_ice_textures(v * 17 + 3))
	var texs: Array = _ice_tex[variant % _ice_tex.size()]
	var d := Decal.new()
	d.size = Vector3(size.x, 0.6, size.y)
	d.position = pos
	d.rotation.y = yaw
	d.texture_albedo = texs[0]
	d.texture_normal = texs[1]
	d.texture_orm = texs[2]
	d.albedo_mix = 1.0
	d.normal_fade = 0.3
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.cull_mask = 1
	parent.add_child(d)
	return d


## 程序生成冰面贴图：[颜色+透明度, 法线, ORM(粗糙度很低)]
static func _make_ice_textures(seed: int) -> Array:
	var w := 256
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var crack := FastNoiseLite.new()
	crack.seed = seed + 1
	crack.noise_type = FastNoiseLite.TYPE_CELLULAR
	crack.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	crack.frequency = 0.035
	var col := Image.create_empty(w, w, false, Image.FORMAT_RGBA8)
	var hgt := Image.create_empty(w, w, false, Image.FORMAT_RGB8)
	var orm := Image.create_empty(w, w, false, Image.FORMAT_RGB8)
	for y in w:
		for x in w:
			var u := (x - w * 0.5) / (w * 0.5)
			var v := (y - w * 0.5) / (w * 0.5)
			var r := sqrt(u * u + v * v)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			# 不规则的边缘：半径被噪声扰动
			var edge := clampf((1.0 - r + (n - 0.5) * 0.7) * 2.2, 0.0, 1.0)
			var c := absf(crack.get_noise_2d(x, y))
			var is_crack := 1.0 - smoothstep(0.0, 0.06, c)
			# 冰面发暗发青；裂纹和边缘的霜是白的，这样在灰色路面上看得清
			var frost := clampf(is_crack * 0.9 + (1.0 - edge) * 0.6, 0.0, 1.0)
			var dark := lerpf(0.11 + n * 0.08, 0.8, frost)
			col.set_pixel(x, y, Color(dark * 0.9, dark * 0.97, dark * 1.08, edge * (0.9 + n * 0.1)))
			var h := n * 0.4 + (1.0 - is_crack) * 0.6
			hgt.set_pixel(x, y, Color(h, h, h))
			var rough := 0.02 + is_crack * 0.5 + (1.0 - n) * 0.06
			orm.set_pixel(x, y, Color(1.0, rough, 0.0))
	col.generate_mipmaps()
	hgt.bump_map_to_normal_map(2.0)
	hgt.generate_mipmaps()
	orm.generate_mipmaps()
	return [ImageTexture.create_from_image(col), ImageTexture.create_from_image(hgt), ImageTexture.create_from_image(orm)]


# ---------------------------------------------------------------- 室内材质细节
## 纯色的室内材质按种类补上程序生成的细节贴图：木纹、布纹、皮纹、墙面灰泥、金属拉丝。
## 改的是同一个材质对象，材质数量不变，静态合批照样合并。用物体本地三平面映射，门和能推动的东西不会“滑纹理”。
static var _detail := {}

static func _noise_tex(key: String, freq: float, normal: bool, lo: float, hi: float, cellular := false, bump := 1.5) -> NoiseTexture2D:
	if _detail.has(key):
		return _detail[key]
	var n := FastNoiseLite.new()
	n.seed = key.hash()
	n.frequency = freq
	n.fractal_octaves = 3
	if cellular:
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = bump
	else:
		var g := Gradient.new()
		g.set_color(0, Color(lo, lo, lo))
		g.set_color(1, Color(hi, hi, hi))
		t.color_ramp = g
	_detail[key] = t
	return t


## 木纹：沿 U 方向的长纹理，年轮被噪声扭曲；两个方向都无缝
static func _grain() -> ImageTexture:
	if _detail.has("grain"):
		return _detail["grain"]
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.9
	n.fractal_octaves = 4
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		var v := float(y) / size
		for x in size:
			var u := float(x) / size
			var cu := cos(TAU * u) * 1.2
			var su := sin(TAU * u) * 1.2
			var warp := n.get_noise_3d(cu, su, cos(TAU * v) * 0.6) * 1.6 + n.get_noise_3d(cu + 40.0, su, sin(TAU * v) * 0.6) * 0.8
			var ring := 0.5 + 0.5 * sin(TAU * (v * 14.0 + warp * 0.55))
			var fine := n.get_noise_3d(cu * 6.0, su * 6.0, v * 40.0) * 0.5 + 0.5
			var c := 0.84 + 0.1 * pow(ring, 3.0) + 0.06 * fine
			img.set_pixel(x, y, Color(c, c * 0.985, c * 0.97))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_detail["grain"] = t
	return t


static func dress_interior(m: StandardMaterial3D, key: String) -> void:
	if m.albedo_texture or m.normal_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.emission_enabled:
		return
	var tile := 0.0
	if key.begins_with("wood") or key in ["cabinet", "pegboard", "plywood", "tool_handle", "pallet", "stair"]:
		m.albedo_texture = _grain()
		m.albedo_color = (m.albedo_color * 1.1).clamp(Color.BLACK, Color.WHITE)
		m.normal_enabled = true
		m.normal_texture = _noise_tex("wood_n", 0.035, true, 0, 0, false, 1.0)
		m.normal_scale = 0.35
		m.roughness = clampf(m.roughness, 0.4, 1.0)
		tile = 0.45
	elif key.begins_with("fabric") or key.begins_with("bedding") or key.begins_with("curtain") or key.begins_with("rug") \
			or key.begins_with("carpet") or key in ["pillow", "booth_red", "lamp_shade", "basket", "tarp_green", "tarp_blue", "tarp_grey"]:
		m.albedo_texture = _noise_tex("fabric_a", 0.012, false, 0.8, 1.0)
		m.albedo_color = (m.albedo_color * 1.12).clamp(Color.BLACK, Color.WHITE)
		m.normal_enabled = true
		m.normal_texture = _noise_tex("fabric_n", 0.22, true, 0, 0, false, 2.0)
		m.normal_scale = 0.55
		m.roughness = maxf(m.roughness, 0.88)
		tile = 0.3
	elif key == "leather":
		m.albedo_texture = _noise_tex("leather_a", 0.02, false, 0.78, 1.0)
		m.albedo_color = (m.albedo_color * 1.15).clamp(Color.BLACK, Color.WHITE)
		m.normal_enabled = true
		m.normal_texture = _noise_tex("leather_n", 0.09, true, 0, 0, true, 1.6)
		m.normal_scale = 0.45
		m.roughness_texture = _noise_tex("leather_r", 0.03, false, 0.55, 1.0)
		m.roughness = 0.6
		tile = 0.28
	elif key.begins_with("house_wall") or key in ["house_ceiling", "shop_wall", "ceiling_tile", "wainscot"]:
		# 刷了漆的灰泥墙：干净的平涂，只有极轻的抹灰起伏，不要水泥毛坯感
		m.normal_enabled = true
		m.normal_texture = _noise_tex("paint_n", 0.004, true, 0, 0, false, 0.5)
		m.normal_scale = 0.12
		m.roughness = 0.82
		tile = 1.5
	elif key in ["steel", "chrome", "appliance", "shelf_metal", "cooler_frame", "fixture", "steel_dark", "cart_metal"]:
		m.roughness_texture = _noise_tex("brushed", 0.05, false, 0.7, 1.0)
		m.roughness = clampf(m.roughness * 1.2, 0.2, 1.0)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(6.0, 0.4, 6.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		return
	elif key in ["porcelain", "tile", "counter", "counter_top", "formica"]:
		m.normal_enabled = true
		m.normal_texture = _noise_tex("glaze_n", 0.01, true, 0, 0, false, 0.6)
		m.normal_scale = 0.25
		tile = 0.6
	else:
		return
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE / tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
