extends RefCounted
## 商店里的小商品：按真实尺寸和轮廓建模（瓶子、罐头是车床旋转体，薯片袋是鼓起来的枕形袋，
## 两头压出锯齿封口），表面印刷图案全部画在一张 2048 的图集上（用真实的九十年代美国 / 芝加哥超市品牌，个人 demo 不发布）。
## 每件商品原点在底面中心，正面朝本地 +Z。所有商品只用三种材质（纸面/亮面塑料/金属罐），合批后绘制次数很少。

const Batches := preload("res://scripts/world/static_batches.gd")
const CELL := 256
const ATLAS := 2048

static var atlas: ImageTexture
static var _mats := {}
static var _meshes := {}
## 手持精细版：hi=true 时车床体分段 ×3、瓶盖压出防滑竖纹、薯片袋网格加密并起皱、
## UV 指向单件商品的 1024 高清贴图（上面 1024² 是包装印刷，下面一条是 16 个纯色块）
static var hi := false
static var _hero := {}

# ---------------------------------------------------------------- 图集上的印刷图案
# [样式, 主名, 副名, 底色, 字色, 点缀色]
const DESIGNS := [
	# 0-5 矿泉水标签（Hinckley Springs 是芝加哥本地桶装水 / 瓶装水牌子）
	["water", "Hinckley Springs", "Natural Spring Water", Color("1d5fa8"), Color.WHITE, Color("8fd3ff")],
	["water", "AQUAFINA", "Purified Drinking Water", Color("f4f7fa"), Color("1a4f9c"), Color("d8262e")],
	["water", "ICE MOUNTAIN", "Natural Spring Water", Color("2e7d4f"), Color.WHITE, Color("bfe8c9")],
	["water", "evian", "Natural Spring Water", Color("f2f6fb"), Color("d0103a"), Color("7fb2e5")],
	["water", "POLAND SPRING", "Natural Spring Water", Color("1f6e43"), Color("fff4c8"), Color("57a8e2")],
	["water", "DASANI", "Purified Water", Color("bfe2f5"), Color("0e3c74"), Color("ffffff")],
	# 6-11 汽水（罐装和 2 升瓶共用）
	["soda", "Coca-Cola", "CLASSIC", Color("d0101b"), Color.WHITE, Color("f4f4f4")],
	["soda", "Sunkist", "ORANGE SODA", Color("f07a10"), Color.WHITE, Color("1d5f2a")],
	["soda", "Sprite", "LEMON-LIME", Color("1f8a3e"), Color("fff7a8"), Color("2a5ea8")],
	["soda", "Canada Dry", "CLUB SODA", Color("e8ecef"), Color("1f5a3a"), Color("c8a24a")],
	["soda", "A&W", "ROOT BEER", Color("5a2a12"), Color("f3a01e"), Color("f3d9a0")],
	["soda", "diet Coke", "NO CALORIES", Color("c9ccd0"), Color("d0101b"), Color("222222")],
	# 12-19 薯片袋（Jays 是芝加哥本地薯片）
	["bag", "Lay's", "Classic Potato Chips", Color("f6c51b"), Color("d0101b"), Color("ffffff")],
	["bag", "Lay's", "Barbecue", Color("a5301c"), Color("f6c51b"), Color("f2d06b")],
	["bag", "Lay's", "Sour Cream & Onion", Color("2f8a3e"), Color("f6c51b"), Color("cfe8b8")],
	["bag", "Cheetos", "Crunchy Cheese Flavored Snacks", Color("f2861c"), Color("1d3f8f"), Color("ffe15a")],
	["bag", "RUFFLES", "Original Potato Chips", Color("1e4fa8"), Color.WHITE, Color("d0101b")],
	["bag", "TOSTITOS", "Restaurant Style", Color("f4efe2"), Color("d23a1e"), Color("f2c230")],
	["bag", "Jays", "Original Potato Chips", Color("f2d21e"), Color("c8211a"), Color("1f3b8f")],
	["bag", "Smartfood", "White Cheddar Popcorn", Color("1a1a1a"), Color("f6d21e"), Color("ffffff")],
	# 20-25 早餐麦片盒
	["box", "Frosted Flakes", "Kellogg's · Sugar Frosted Corn", Color("1f5fc0"), Color.WHITE, Color("f28a1c")],
	["box", "Cheerios", "General Mills · Whole Grain Oats", Color("f6c51b"), Color("1a1a1a"), Color("d0101b")],
	["box", "Raisin Bran", "Kellogg's · Bran Flakes", Color("5a2a8a"), Color("f6e6c8"), Color("f2c230")],
	["box", "Corn Flakes", "Kellogg's · Toasted Corn", Color("f6f1e4"), Color("1f7a33"), Color("d0101b")],
	["box", "Cocoa Puffs", "General Mills · Chocolate", Color("4a2418"), Color("ffcf4a"), Color("e86a2a")],
	["box", "Honey Nut Cheerios", "General Mills", Color("f2a01e"), Color("3a1f0c"), Color("ffffff")],
	# 26-31 罐头
	["can", "Campbell's", "Tomato Soup", Color("d0101b"), Color("fff4dc"), Color("f6f1e4")],
	["can", "Campbell's", "Chicken Noodle Soup", Color("d0101b"), Color("fff4dc"), Color("f6f1e4")],
	["can", "DEL MONTE", "Cut Green Beans", Color("2f8a3b"), Color.WHITE, Color("f2c230")],
	["can", "GREEN GIANT", "Whole Kernel Sweet Corn", Color("1e6b2c"), Color("f6e14a"), Color("ffffff")],
	["can", "DEL MONTE", "Yellow Cling Peach Halves", Color("f39a4a"), Color("1e5a2c"), Color("fff0d0")],
	["can", "BUSH'S BEST", "Original Baked Beans", Color("8a3d22"), Color("fff0c8"), Color("f2c14e")],
	# 32-35 牛奶/果汁加仑壶（Dean's 是芝加哥本地乳业）
	["jug", "DEAN'S", "2% Reduced Fat Milk", Color("ffffff"), Color("1f5fa8"), Color("e0362c")],
	["jug", "DEAN'S", "Vitamin D Whole Milk", Color("ffffff"), Color("c8211a"), Color("1f5fa8")],
	["jug", "Tropicana", "Pure Premium Orange Juice", Color("ffb21e"), Color("1f6b2a"), Color("ffffff")],
	["jug", "Mott's", "100% Apple Juice", Color("c8211a"), Color("fff2c2"), Color("f2c14e")],
	# 36-39 洗衣液
	["jug", "Tide", "Liquid Laundry Detergent", Color("f07a10"), Color("1d3f9a"), Color("f6e14a")],
	["jug", "wisk", "Deep Clean Detergent", Color("1d4fa8"), Color.WHITE, Color("d0101b")],
	["jug", "Palmolive", "Dishwashing Liquid", Color("2fa84a"), Color.WHITE, Color("ffe15a")],
	["jug", "Clorox", "Regular Bleach", Color("f4f4f2"), Color("1d4fa8"), Color("1d4fa8")],
	# 40-43 卫生纸包
	["wrap", "Charmin", "Bath Tissue · 4 Rolls", Color("f6f8fb"), Color("2a6fc2"), Color("f2a7c0")],
	["wrap", "BOUNTY", "Paper Towels · 2 Rolls", Color("f6f8fb"), Color("1f5fc0"), Color("ffd35a")],
	["wrap", "Cottonelle", "Bath Tissue · 4 Rolls", Color("f6f8fb"), Color("1f8aa8"), Color("c9e8f2")],
	["wrap", "Scott", "1000 Sheets · 4 Rolls", Color("f6f8fb"), Color("c8211a"), Color("dddddd")],
	# 44-47 玻璃罐
	["jar", "RAGÚ", "Old World Style Traditional", Color("8c1c12"), Color("f6e2b0"), Color("2c6b3f")],
	["jar", "Sue Bee", "Clover Honey", Color("f6e7c2"), Color("7a4a10"), Color("e0a020")],
	["jar", "Jif", "Creamy Peanut Butter", Color("f6f4ee"), Color("d0101b"), Color("1d4fa8")],
	["jar", "Vlasic", "Kosher Dill Spears", Color("2e6b1f"), Color("fff2c2"), Color("c8211a")],
	# 48-51 药盒
	["med", "BAYER", "Aspirin 325 mg · 100 Tablets", Color("ffffff"), Color("1f4fa8"), Color("2fa84a")],
	["med", "TYLENOL", "Cold Multi-Symptom", Color("ffffff"), Color("d0101b"), Color("f2a020")],
	["med", "BENADRYL", "Allergy · 24 Tablets", Color("ffffff"), Color("d2407a"), Color("7fd0ff")],
	["med", "BAND-AID", "Assorted Sizes · 60 ct", Color("f3e2c8"), Color("c8211a"), Color("1f4fa8")],
	# 52-53 药瓶标签
	["pill", "Advil", "Ibuprofen 200 mg", Color("ffffff"), Color("1f3f9a"), Color("f2c230")],
	["pill", "NATURE MADE", "Vitamin C 500 mg", Color("ffb21e"), Color("1f5a2c"), Color("ffffff")],
	# 54-57 油漆桶
	["paint", "GLIDDEN", "Interior Latex · Eggshell", Color("f6f3ea"), Color("1f3b70"), Color("c8211a")],
	["paint", "GLIDDEN", "Exterior Gloss · White", Color("1f3b70"), Color.WHITE, Color("f2c14e")],
	["paint", "KILZ", "Primer · 1 Gallon", Color("1d4fa8"), Color.WHITE, Color("c8211a")],
	["paint", "THOMPSON'S", "Water Seal · Deck", Color("6b3a1a"), Color("f6e2b0"), Color("f2c14e")],
	# 58-59 喷漆罐
	["spray", "RUST-OLEUM", "Flat Black Enamel", Color("222222"), Color("f2c14e"), Color("c8211a")],
	["spray", "RUST-OLEUM", "Safety Red", Color("c8211a"), Color.WHITE, Color("222222")],
	# 60-61 胶带卷标签
	["tape", "DUCK", "Duct Tape · Heavy Duty", Color("8a8d90"), Color("1f1f1f"), Color("f2c230")],
	["tape", "3M", "Scotch Masking Tape", Color("e6d6a8"), Color("c8211a"), Color("1f4fa8")],
	# 62 糖果
	["bag", "HERSHEY'S", "Milk Chocolate", Color("4a2414"), Color("e6e6e6"), Color("c9ccd0")],
]

## 第 63 格：16 个纯色块（瓶盖、瓶身、罐体……）
const SW := {"cap_blue": 0, "cap_white": 1, "cap_red": 2, "cap_green": 3, "alu": 4, "pet": 5, "cola": 6, "orange": 7,
	"white": 8, "black": 9, "gold": 10, "amber": 11, "cardboard": 12, "lime": 13, "grey": 14, "yellow": 15}
const SW_COLORS := [Color("1d5fc2"), Color("f2f2ef"), Color("c8211a"), Color("2f8a3b"), Color("c9ccd0"), Color("cfe4f0"),
	Color("2a120a"), Color("e8700e"), Color("f4f4f0"), Color("141414"), Color("c9a24a"), Color("8a4a12"),
	Color("a5794a"), Color("b8e05a"), Color("6a6d70"), Color("f2d21e")]


## 加载画面时调用一次：用一个 2D 子视口把所有包装图案画出来，读回成贴图
static func make_atlas(host: Node) -> void:
	if atlas or DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(ATLAS, ATLAS)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var root := Control.new()
	root.size = Vector2(ATLAS, ATLAS)
	vp.add_child(root)
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["Arial Black", "Impact", "Arial"])
	bold.font_weight = 900
	var plain := SystemFont.new()
	plain.font_names = PackedStringArray(["Arial", "Helvetica"])
	plain.font_weight = 700
	for i in DESIGNS.size():
		_draw_cell(root, Vector2((i % 8) * CELL, (i / 8) * CELL), DESIGNS[i], bold, plain, i)
	for k in 16:
		var sw := ColorRect.new()
		sw.color = SW_COLORS[k]
		sw.position = Vector2(7 * CELL + (k % 4) * 64, 7 * CELL + (k / 4) * 64)
		sw.size = Vector2(64, 64)
		root.add_child(sw)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if not img:
		return
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	atlas = ImageTexture.create_from_image(img)
	for m in _mats.values():
		(m as StandardMaterial3D).albedo_texture = atlas
	if OS.get_environment("SHOT_DIR") != "":
		img.save_png(OS.get_environment("SHOT_DIR") + "/atlas.png")


static func _rect(parent: Control, pos: Vector2, size: Vector2, c: Color, radius := 0.0, rot := 0.0) -> Control:
	var r: Control
	if radius > 0.0:
		var pnl := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(int(radius))
		sb.anti_aliasing = true
		pnl.add_theme_stylebox_override("panel", sb)
		r = pnl
	else:
		var cr := ColorRect.new()
		cr.color = c
		r = cr
	r.position = pos
	r.size = size
	r.rotation = rot
	r.pivot_offset = size * 0.5
	parent.add_child(r)
	return r


static func _text(parent: Control, words: String, pos: Vector2, width: float, font: Font, size: int, c: Color, outline := Color(0, 0, 0, 0), osize := 0) -> Label:
	var l := Label.new()
	l.text = words
	l.position = pos
	l.size = Vector2(width, size * 1.3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if osize > 0:
		l.add_theme_color_override("font_outline_color", outline)
		l.add_theme_constant_override("outline_size", osize)
	l.clip_text = true
	parent.add_child(l)
	return l


static func _draw_cell(root: Control, o: Vector2, d: Array, bold: Font, plain: Font, seed: int) -> void:
	var cell := Control.new()
	cell.position = o
	cell.size = Vector2(CELL, CELL)
	cell.clip_contents = true
	root.add_child(cell)
	var kind: String = d[0]
	var bg: Color = d[3]
	var fg: Color = d[4]
	var ac: Color = d[5]
	_rect(cell, Vector2.ZERO, Vector2(CELL, CELL), bg)
	var name_size := 30 if d[1].length() < 9 else (24 if d[1].length() < 12 else 19)
	match kind:
		"water", "soda", "can", "pill", "spray", "tape":
			# 环绕瓶身/罐身的标签：正面（中间一半宽）是品牌，背面是条纹和小字
			_rect(cell, Vector2(-20, 150), Vector2(CELL + 40, 34), ac, 0.0, -0.08)
			_rect(cell, Vector2(-20, 70), Vector2(CELL + 40, 8), ac.darkened(0.2), 0.0, -0.08)
			if kind == "soda" or kind == "can":
				_rect(cell, Vector2(84, 30), Vector2(88, 88), ac.lightened(0.2), 44.0)
			_text(cell, d[1], Vector2(40, 72), 176, bold, name_size, fg, bg.darkened(0.45), 4)
			_text(cell, d[2], Vector2(40, 112), 176, plain, 14, fg)
			_text(cell, {"water": "NET 16.9 FL OZ (500 mL)", "soda": "12 FL OZ (355 mL)", "can": "NET WT 15 OZ (425 g)", "pill": "100 TABLETS", "spray": "NET WT 12 OZ", "tape": "1.88 IN x 20 YD"}[kind], Vector2(40, 200), 176, plain, 11, fg)
			for k in 4:
				_rect(cell, Vector2(6 + k * 7, 210), Vector2(3, 30), fg.lerp(bg, 0.4))
		"bag":
			# 薯片袋正面：上下锯齿封口条，椭圆品牌章，下面一个"透明窗"露出薯片
			_rect(cell, Vector2(0, 0), Vector2(CELL, 22), bg.darkened(0.3))
			_rect(cell, Vector2(0, CELL - 22), Vector2(CELL, 22), bg.darkened(0.3))
			for k in 16:
				_rect(cell, Vector2(k * 16 + 4, 4), Vector2(6, 14), bg.darkened(0.5))
				_rect(cell, Vector2(k * 16 + 4, CELL - 18), Vector2(6, 14), bg.darkened(0.5))
			_rect(cell, Vector2(-30, 120), Vector2(CELL + 60, 26), ac, 0.0, 0.18)
			if d[1] == "Lay's":
				# 乐事：黄色太阳圆盘 + 斜跨的红色飘带，白字品牌
				_rect(cell, Vector2(58, 26), Vector2(140, 140), Color("ffd21e"), 70.0)
				_rect(cell, Vector2(20, 66), Vector2(216, 56), Color("d0101b"), 26.0, -0.12)
				_rect(cell, Vector2(26, 71), Vector2(204, 46), Color("d0101b").lightened(0.08), 22.0, -0.12)
				_text(cell, d[1], Vector2(30, 70), 196, bold, 40, Color.WHITE, Color("8a0a10"), 4)
			else:
				_rect(cell, Vector2(28, 42), Vector2(200, 92), fg, 46.0)
				_rect(cell, Vector2(34, 48), Vector2(188, 80), bg.lightened(0.15), 40.0)
				_text(cell, d[1], Vector2(30, 62), 196, bold, name_size, fg, bg.darkened(0.5), 3)
			_text(cell, d[2], Vector2(16, 140), 224, plain, 15, fg, bg.darkened(0.4), 2)
			var chip := Color("e9c062") if not d[1].begins_with("TOSTITOS") else Color("d9a64a")
			if d[1] == "HERSHEY'S":
				chip = Color("4a2010")
			var rng := RandomNumberGenerator.new()
			rng.seed = seed * 31 + 7
			_rect(cell, Vector2(62, 168), Vector2(132, 62), Color(0.95, 0.95, 0.9) if d[1] != "HERSHEY'S" else Color("6b3a1e"), 30.0)
			for k in 9:
				_rect(cell, Vector2(70 + rng.randf() * 90, 172 + rng.randf() * 34), Vector2(34, 24), chip.darkened(rng.randf() * 0.2), 12.0, rng.randf() * 3.0)
			_text(cell, "NET WT 6.5 OZ (184 g)", Vector2(16, 226), 224, plain, 10, fg)
		"box":
			# 麦片盒正面：顶部品牌，中间一碗麦片，底部净重
			_rect(cell, Vector2(0, 0), Vector2(CELL, 70), ac)
			_text(cell, d[1], Vector2(8, 14), 240, bold, name_size + 4, bg, fg, 0)
			_text(cell, d[2], Vector2(8, 76), 240, plain, 14, fg)
			_rect(cell, Vector2(48, 120), Vector2(160, 90), Color.WHITE, 45.0)
			_rect(cell, Vector2(58, 112), Vector2(140, 40), Color("f6f0e0"), 20.0)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed * 17 + 3
			for k in 14:
				_rect(cell, Vector2(64 + rng.randf() * 120, 112 + rng.randf() * 26), Vector2(16, 12), fg.lerp(Color("e0b050"), 0.6), 7.0, rng.randf() * 3.0)
			_rect(cell, Vector2(170, 92), Vector2(16, 70), Color("c9ccd0"), 4.0, 0.5)
			_text(cell, "NET WT 15 OZ (425 g)", Vector2(8, 226), 240, plain, 11, fg)
		"jug", "wrap", "jar", "med", "paint":
			_rect(cell, Vector2(0, 0), Vector2(CELL, 40), ac)
			_rect(cell, Vector2(0, CELL - 30), Vector2(CELL, 30), ac)
			_rect(cell, Vector2(24, 70), Vector2(208, 96), fg if kind != "med" else ac.lightened(0.6), 18.0)
			_text(cell, d[1], Vector2(24, 92), 208, bold, name_size, bg if kind != "med" else fg)
			_text(cell, d[2], Vector2(8, 178), 240, plain, 15, fg)
			_text(cell, "1 GALLON (3.78 L)" if kind == "jug" or kind == "paint" else "", Vector2(8, 200), 240, plain, 11, fg)


# ---------------------------------------------------------------- 材质

## "paper" 纸盒、"gloss" 塑料瓶和薯片袋（亮面）、"metal" 铝罐和铁罐
static func material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match kind:
		"paper":
			m.roughness = 0.72
		"gloss":
			m.roughness = 0.22
			m.clearcoat_enabled = true
			m.clearcoat = 0.4
			m.clearcoat_roughness = 0.1
		"metal":
			m.roughness = 0.3
			m.metallic = 0.55
	_mats[kind] = m
	return m


# ---------------------------------------------------------------- 网格拼装

class Builder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()

	func tri(p: Array, nn: Array, tt: Array) -> void:
		var fn := (p[1] - p[0]).cross(p[2] - p[0]) as Vector3
		var avg: Vector3 = nn[0] + nn[1] + nn[2]
		var order := [0, 1, 2] if fn.dot(avg) < 0.0 else [0, 2, 1]
		for o in order:
			v.append(p[o])
			n.append(nn[o])
			uv.append(tt[o])

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, ta: Vector2, tb: Vector2, tc: Vector2, td: Vector2) -> void:
		tri([a, b, c], [na, nb, nc], [ta, tb, tc])
		tri([a, c, d], [na, nc, nd], [ta, tc, td])

	func finish() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		Batches.cpu[m] = [v, n, uv]
		return m


static func _cell_uv(cell: int, u: float, vv: float) -> Vector2:
	if hi:
		return Vector2((2.0 + u * (CELL - 4.0)) / CELL, (2.0 + vv * (CELL - 4.0)) / 320.0)
	var cx := cell % 8
	var cy := cell / 8
	return Vector2((cx * CELL + 2.0 + u * (CELL - 4.0)) / ATLAS, (cy * CELL + 2.0 + vv * (CELL - 4.0)) / ATLAS)


static func _sw(name: String) -> Vector2:
	var k: int = SW[name]
	if hi:
		return Vector2((k * 16 + 8.0) / CELL, (CELL + 32.0) / 320.0)
	return Vector2((7 * CELL + (k % 4) * 64 + 32.0) / ATLAS, (7 * CELL + (k / 4) * 64 + 32.0) / ATLAS)


## 车床旋转体。profile: [[半径, 高度, 区域], ...] 从下往上；区域是 "L"（印刷标签）或色块名。
## 相邻两段夹角小于 40° 的点法线平滑，否则是硬边。
static func _lathe(b: Builder, profile: Array, segs: int, cell: int, ly0: float, ly1: float, off := Vector3.ZERO, u0 := 0.0, u1 := 1.0) -> void:
	segs = segs * 3 if hi else maxi(8, roundi(segs * 0.6))    # 货架小商品：法线平滑，10 段左右看不出棱；手持版 ×3
	var cnt := profile.size()
	var segn := []
	for i in cnt - 1:
		var d := Vector2(profile[i + 1][0] - profile[i][0], profile[i + 1][1] - profile[i][1])
		segn.append(Vector2(d.y, -d.x).normalized())   # (r, y) 平面里朝外
	for i in cnt - 1:
		var zone = profile[i][2]
		var r0: float = profile[i][0]
		var y0: float = profile[i][1]
		var r1: float = profile[i + 1][0]
		var y1: float = profile[i + 1][1]
		var sn: Vector2 = segn[i]
		var n0 := sn
		var n1 := sn
		if i > 0 and (segn[i - 1] as Vector2).dot(sn) > 0.76:
			n0 = ((segn[i - 1] as Vector2) + sn).normalized()
		if i < cnt - 2 and (segn[i + 1] as Vector2).dot(sn) > 0.76:
			n1 = ((segn[i + 1] as Vector2) + sn).normalized()
		# 手持版瓶盖侧面：一圈防滑竖纹（相邻顶点半径交替内缩）
		var knurl: bool = hi and zone is String and (zone as String).begins_with("cap") and r0 > 0.012 and absf(r0 - r1) < 0.0004 and absf(y1 - y0) > 0.004
		var n_seg := segs * 2 if knurl else segs
		for k in n_seg:
			var a0 := -PI + TAU * k / n_seg
			var a1 := -PI + TAU * (k + 1) / n_seg
			var d0 := Vector3(sin(a0), 0, cos(a0))
			var d1 := Vector3(sin(a1), 0, cos(a1))
			var f0 := (0.955 if k % 2 == 1 else 1.0) if knurl else 1.0
			var f1 := (0.955 if (k + 1) % 2 == 1 else 1.0) if knurl else 1.0
			var p00 := off + d0 * r0 * f0 + Vector3.UP * y0
			var p10 := off + d1 * r0 * f1 + Vector3.UP * y0
			var p01 := off + d0 * r1 * f0 + Vector3.UP * y1
			var p11 := off + d1 * r1 * f1 + Vector3.UP * y1
			var q00 := (d0 * n0.x + Vector3.UP * n0.y).normalized()
			var q10 := (d1 * n0.x + Vector3.UP * n0.y).normalized()
			var q01 := (d0 * n1.x + Vector3.UP * n1.y).normalized()
			var q11 := (d1 * n1.x + Vector3.UP * n1.y).normalized()
			var t00: Vector2
			var t10: Vector2
			var t01: Vector2
			var t11: Vector2
			if zone is String and zone == "L":
				var ua := lerpf(u0, u1, float(k) / n_seg)
				var ub := lerpf(u0, u1, float(k + 1) / n_seg)
				var va := 1.0 - clampf((y0 - ly0) / (ly1 - ly0), 0.0, 1.0)
				var vb := 1.0 - clampf((y1 - ly0) / (ly1 - ly0), 0.0, 1.0)
				t00 = _cell_uv(cell, ua, va)
				t10 = _cell_uv(cell, ub, va)
				t01 = _cell_uv(cell, ua, vb)
				t11 = _cell_uv(cell, ub, vb)
			else:
				t00 = _sw(zone)
				t10 = t00
				t01 = t00
				t11 = t00
			if r0 < 0.0001:
				b.tri([p00, p11, p01], [q00, q11, q01], [t00, t11, t01])
			elif r1 < 0.0001:
				b.tri([p00, p10, p11], [q00, q10, q11], [t00, t10, t11])
			else:
				b.quad(p00, p10, p11, p01, q00, q10, q11, q01, t00, t10, t11, t01)


## 方盒：正面/背面印整格图案，侧面印图案左边一条，顶底用色块。side_u 给 Vector2.ZERO = 整个盒子都是 top 色块
static func _box(b: Builder, size: Vector3, center: Vector3, cell: int, top := "white", side_u := Vector2(0.0, 0.12)) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), "front"],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0), "front"],
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), "side"],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), "side"],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), "top"],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), "top"],
	]
	for f in faces:
		var nn: Vector3 = f[0]
		var tu: Vector3 = f[1]
		var tv: Vector3 = f[2]
		var c := center + nn * absf(nn.dot(h))
		var eu := tu * absf(tu.dot(h))
		var ev := tv * absf(tv.dot(h))
		var pts := [c - eu - ev, c + eu - ev, c + eu + ev, c - eu + ev]
		var uvs: Array
		var face: String = f[3]
		if side_u == Vector2.ZERO:
			face = "top"
		match face:
			"front":
				uvs = [_cell_uv(cell, 0, 1), _cell_uv(cell, 1, 1), _cell_uv(cell, 1, 0), _cell_uv(cell, 0, 0)]
			"side":
				uvs = [_cell_uv(cell, side_u.x, 1), _cell_uv(cell, side_u.y, 1), _cell_uv(cell, side_u.y, 0), _cell_uv(cell, side_u.x, 0)]
			_:
				var s := _sw(top) if top != "" else _cell_uv(cell, 0.5, 0.5)
				uvs = [s, s, s, s]
		b.quad(pts[0], pts[1], pts[2], pts[3], nn, nn, nn, nn, uvs[0], uvs[1], uvs[2], uvs[3])


## 枕形软包装袋（薯片袋、糖果）：中间鼓、四边压扁，上下两条锯齿热封边
static func _bag(b: Builder, w: float, h: float, d: float, cell: int) -> void:
	var nu := 30 if hi else 8
	var nv := 46 if hi else 12
	var seal := 0.07
	for side in [1.0, -1.0]:
		var grid := []
		for j in nv + 1:
			var row := []
			var t := float(j) / nv
			var yy := t * h
			var s := clampf((minf(t, 1.0 - t)) / seal, 0.0, 1.0)     # 0 = 封口，1 = 袋身
			for i in nu + 1:
				var uu := float(i) / nu * 2.0 - 1.0
				var bulge := sqrt(maxf(0.0, 1.0 - uu * uu)) * pow(s, 0.6) * pow(sin(clampf(t, 0.0, 1.0) * PI), 0.35)
				var pinch := 1.0 - 0.07 * (1.0 - s) - 0.04 * absf(t * 2.0 - 1.0)
				var crimp := (0.004 if i % 2 == 0 else -0.004) * (1.0 - s)
				var wrinkle := 0.0
				if hi:
					# 封口压出细竖纹；袋身有几道横向折痕和靠封口的放射状褶子，四角塌下去
					crimp = 0.0
					wrinkle = (0.0011 if i % 2 == 0 else -0.0011) * (1.0 - s)
					var edge := 1.0 - absf(uu)
					wrinkle += s * (0.0016 * sin(t * 37.0 + uu * 5.0 + side) * sin(uu * 11.0 + 1.3) + 0.0022 * pow(1.0 - minf(1.0, edge * 3.0), 2.0) * sin(t * 53.0 + side * 2.0))
					wrinkle += s * 0.0024 * exp(-pow((t - 0.16) * 18.0, 2.0)) * sin(uu * 17.0) + s * 0.0024 * exp(-pow((t - 0.84) * 18.0, 2.0)) * sin(uu * 15.0 + 2.0)
				row.append(Vector3(uu * w * 0.5 * pinch, yy + crimp, side * (d * 0.5 * bulge + 0.0015 + wrinkle)))
			grid.append(row)
		for j in nv:
			for i in nu:
				var p := [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
				var nrm := []
				for q in [[j, i], [j, i + 1], [j + 1, i + 1], [j + 1, i]]:
					var jj: int = q[0]
					var ii: int = q[1]
					var du: Vector3 = grid[jj][mini(ii + 1, nu)] - grid[jj][maxi(ii - 1, 0)]
					var dv: Vector3 = grid[mini(jj + 1, nv)][ii] - grid[maxi(jj - 1, 0)][ii]
					var nn: Vector3 = du.cross(dv).normalized() * side
					if nn.dot(Vector3(0, 0, side)) < 0.0: nn = -nn
					nrm.append(nn)
				var uf := func(ii: int) -> float: return float(ii) / nu if side > 0 else 1.0 - float(ii) / nu
				b.quad(p[0], p[1], p[2], p[3], nrm[0], nrm[1], nrm[2], nrm[3],
					_cell_uv(cell, uf.call(i), 1.0 - float(j) / nv), _cell_uv(cell, uf.call(i + 1), 1.0 - float(j) / nv),
					_cell_uv(cell, uf.call(i + 1), 1.0 - float(j + 1) / nv), _cell_uv(cell, uf.call(i), 1.0 - float(j + 1) / nv))


# ---------------------------------------------------------------- 具体商品

## 返回 [网格, 材质类型, 尺寸]。design 是图集格子号（见 DESIGNS）。
static func get_mesh(kind: String, design: int) -> Array:
	var key := ("hi|" if hi else "") + "%s|%d" % [kind, design]
	if _meshes.has(key):
		return _meshes[key]
	var b := Builder.new()
	var mat := "gloss"
	var size := Vector3.ONE * 0.1
	var cap: String = ["cap_blue", "cap_white", "cap_green", "cap_blue", "cap_white", "cap_blue"][design % 6]
	match kind:
		"water":
			# 500 毫升矿泉水瓶：瓶底五瓣、瓶身一圈圈加强筋、中间标签、肩部收口、螺纹口和瓶盖
			var pr := [[0.0, 0.0, "pet"], [0.024, 0.0, "pet"], [0.031, 0.006, "pet"], [0.0325, 0.02, "pet"]]
			for k in 4:
				pr.append([0.0325, 0.028 + k * 0.012, "pet"])
				pr.append([0.0305, 0.034 + k * 0.012, "pet"])
			pr.append_array([[0.0325, 0.078, "L"], [0.0325, 0.135, "pet"], [0.0315, 0.142, "pet"], [0.0325, 0.149, "pet"],
				[0.03, 0.163, "pet"], [0.022, 0.18, "pet"], [0.0145, 0.19, "pet"], [0.0145, 0.193, cap], [0.0158, 0.194, cap],
				[0.0158, 0.208, cap], [0.0148, 0.21, cap], [0.0, 0.21, cap]])
			_lathe(b, pr, 16, design, 0.078, 0.135)
			size = Vector3(0.065, 0.21, 0.065)
		"soda2l":
			# 2 升汽水瓶：五瓣花瓣底、直筒、标签、长锥形肩
			var liquid: String = ["cola", "orange", "lime", "pet", "cola", "cola"][design % 6]
			var c2: String = ["cap_red", "cap_white", "cap_green", "cap_blue", "cap_white", "cap_white"][design % 6]
			var pr := [[0.0, 0.002, liquid], [0.03, 0.0, liquid], [0.05, 0.012, liquid], [0.055, 0.035, liquid], [0.055, 0.09, "L"],
				[0.055, 0.2, liquid], [0.052, 0.225, liquid], [0.04, 0.26, liquid], [0.022, 0.288, liquid], [0.0145, 0.298, "pet"],
				[0.0145, 0.301, c2], [0.016, 0.302, c2], [0.016, 0.318, c2], [0.0, 0.318, c2]]
			_lathe(b, pr, 18, design, 0.09, 0.2)
			size = Vector3(0.11, 0.318, 0.11)
		"can":
			# 12 盎司铝罐：凹底、下部收窄、直身全印刷、上部颈缩、卷边和拉环盖
			mat = "metal"
			var pr := [[0.0, 0.006, "alu"], [0.022, 0.002, "alu"], [0.026, 0.0, "alu"], [0.0315, 0.006, "alu"], [0.033, 0.014, "L"],
				[0.033, 0.106, "alu"], [0.031, 0.113, "alu"], [0.0275, 0.119, "alu"], [0.0275, 0.1225, "alu"], [0.0262, 0.1225, "alu"],
				[0.0262, 0.1205, "alu"], [0.0, 0.1205, "alu"]]
			_lathe(b, pr, 16, design, 0.014, 0.106)
			size = Vector3(0.066, 0.1225, 0.066)
		"soup":
			# 铁皮罐头：上下卷边，罐身纸标签
			mat = "metal"
			var pr := [[0.0, 0.002, "alu"], [0.036, 0.002, "alu"], [0.0375, 0.0, "alu"], [0.0378, 0.006, "alu"], [0.0368, 0.008, "L"],
				[0.0368, 0.094, "alu"], [0.0378, 0.096, "alu"], [0.0375, 0.102, "alu"], [0.036, 0.1, "alu"], [0.0, 0.1, "alu"]]
			_lathe(b, pr, 16, design, 0.008, 0.094)
			size = Vector3(0.075, 0.102, 0.075)
		"jar":
			# 玻璃罐：圆肩、金属旋盖、腰部标签
			var fill: String = ["cola", "amber", "orange", "lime"][design % 4]
			var pr := [[0.0, 0.0, fill], [0.036, 0.0, fill], [0.04, 0.006, fill], [0.04, 0.03, "L"], [0.04, 0.1, fill],
				[0.037, 0.118, fill], [0.031, 0.126, fill], [0.031, 0.13, "gold"], [0.033, 0.131, "gold"], [0.033, 0.145, "gold"], [0.0, 0.145, "gold"]]
			_lathe(b, pr, 16, design, 0.03, 0.1)
			size = Vector3(0.08, 0.145, 0.08)
		"pill":
			# 琥珀色药瓶 + 白色防儿童开启盖
			var pr := [[0.0, 0.0, "amber"], [0.024, 0.0, "amber"], [0.026, 0.004, "amber"], [0.026, 0.012, "L"], [0.026, 0.07, "amber"],
				[0.022, 0.078, "amber"], [0.022, 0.08, "cap_white"], [0.0255, 0.081, "cap_white"], [0.0255, 0.1, "cap_white"], [0.0, 0.1, "cap_white"]]
			_lathe(b, pr, 14, design, 0.012, 0.07)
			size = Vector3(0.052, 0.1, 0.052)
		"spray":
			mat = "metal"
			var pr := [[0.0, 0.003, "alu"], [0.031, 0.0, "alu"], [0.033, 0.008, "L"], [0.033, 0.17, "alu"], [0.028, 0.185, "alu"],
				[0.02, 0.19, "black"], [0.03, 0.192, "L"], [0.03, 0.235, "L"], [0.0, 0.235, "black"]]
			_lathe(b, pr, 16, design, 0.008, 0.17)
			size = Vector3(0.066, 0.235, 0.066)
		"paint":
			# 1 加仑油漆桶：卷边、盖子、两侧挂耳和提手
			mat = "metal"
			var pr := [[0.0, 0.0, "alu"], [0.082, 0.0, "alu"], [0.084, 0.006, "alu"], [0.084, 0.012, "L"], [0.084, 0.17, "alu"],
				[0.086, 0.176, "alu"], [0.082, 0.19, "alu"], [0.0, 0.19, "grey"]]
			_lathe(b, pr, 20, design, 0.012, 0.17)
			for s in [-1.0, 1.0]:
				_box(b, Vector3(0.006, 0.02, 0.016), Vector3(s * 0.087, 0.16, 0), design, "grey", Vector2(0.95, 1.0))
			var hp := []
			for k in 9:
				var a := PI * k / 8.0
				hp.append(Vector3(-cos(a) * 0.088, 0.16 + sin(a) * 0.05, 0))
			for k in 8:
				var mid: Vector3 = (hp[k] + hp[k + 1]) * 0.5
				var dd: Vector3 = hp[k + 1] - hp[k]
				_box(b, Vector3(dd.length() + 0.002, 0.004, 0.004), mid, design, "grey", Vector2(0.95, 1.0))
			size = Vector3(0.172, 0.21, 0.172)
		"tape":
			# 胶带卷：外圈印色、内圈纸芯
			var pr := [[0.04, 0.0, "L"], [0.05, 0.0, "L"], [0.05, 0.048, "L"], [0.04, 0.048, "cardboard"], [0.038, 0.048, "cardboard"],
				[0.038, 0.0, "cardboard"], [0.04, 0.0, "cardboard"]]
			_lathe(b, pr, 18, design, 0.0, 0.048)
			size = Vector3(0.1, 0.048, 0.1)
		"bag":
			# 薯片袋：约 20×29 厘米，鼓起 7 厘米
			_bag(b, 0.2, 0.29, 0.075, design)
			size = Vector3(0.2, 0.29, 0.075)
		"candy":
			_bag(b, 0.045, 0.14, 0.014, design)
			size = Vector3(0.045, 0.14, 0.014)
		"cereal":
			mat = "paper"
			_box(b, Vector3(0.19, 0.28, 0.065), Vector3(0, 0.14, 0), design, "", Vector2(0.0, 0.1))
			size = Vector3(0.19, 0.28, 0.065)
		"med":
			mat = "paper"
			_box(b, Vector3(0.09, 0.12, 0.035), Vector3(0, 0.06, 0), design, "white", Vector2(0.0, 0.12))
			size = Vector3(0.09, 0.12, 0.035)
		"jug":
			# 加仑壶：方身圆角（用两段车床近似）、侧面提手、小瓶盖
			var milk := design < 34
			var body := "white" if milk or design >= 36 else ("orange" if design == 34 else "cap_red")
			if design >= 36 and design < 39:
				body = ["orange", "cap_blue", "cap_green"][design - 36]
			_box(b, Vector3(0.15, 0.2, 0.15), Vector3(0, 0.1, 0), design, body, Vector2(0.0, 0.1))
			var pr := [[0.075, 0.2, body], [0.05, 0.24, body], [0.02, 0.255, body], [0.02, 0.258, cap], [0.022, 0.259, cap],
				[0.022, 0.275, cap], [0.0, 0.275, cap]]
			_lathe(b, pr, 12, design, 0.0, 1.0, Vector3(0.025, 0, 0.025))
			for z in [-.051,.015]:
				_box(b,Vector3(.022,.057,.021),Vector3(-.054,.221,z),design,body,Vector2.ZERO)
			_box(b,Vector3(.023,.020,.086),Vector3(-.054,.251,-.018),design,body,Vector2.ZERO)
			size = Vector3(0.15, 0.275, 0.15)
		"wrap":
			# 塑料膜包着的四卷卫生纸（2×2）
			mat = "gloss"
			for q in 4:
				var off := Vector3((q % 2 - 0.5) * 0.11, 0, (q / 2 - 0.5) * 0.11)
				var pr := [[0.0, 0.0, "white"], [0.054, 0.0, "white"], [0.055, 0.005, "L"], [0.055, 0.105, "white"], [0.054, 0.11, "white"], [0.0, 0.11, "white"]]
				_lathe(b, pr, 14, design, 0.005, 0.105, off, 0.25 * q, 0.25 * q + 0.5)
			size = Vector3(0.22, 0.11, 0.22)
		"squeeze":
			# 餐馆桌上的挤压瓶（番茄酱红、芥末黄），尖嘴盖
			var body := "cap_red" if design == 0 else "yellow"
			var pr := [[0.0, 0.0, body], [0.025, 0.0, body], [0.028, 0.008, body], [0.028, 0.13, body], [0.024, 0.145, body],
				[0.018, 0.15, "cap_white"], [0.018, 0.165, "cap_white"], [0.006, 0.19, "cap_white"], [0.003, 0.2, "cap_white"], [0.0, 0.2, "cap_white"]]
			_lathe(b, pr, 12, 0, 0.0, 1.0)
			size = Vector3(0.056, 0.2, 0.056)
		"shaker":
			# 盐瓶/胡椒瓶：玻璃身、不锈钢顶
			var pr := [[0.0, 0.0, "pet"], [0.018, 0.0, "pet"], [0.02, 0.01, "pet"], [0.017, 0.06, "pet" if design == 0 else "black"],
				[0.017, 0.064, "alu"], [0.016, 0.08, "alu"], [0.0, 0.082, "alu"]]
			_lathe(b, pr, 10, 0, 0.0, 1.0)
			size = Vector3(0.04, 0.082, 0.04)
		"sugar":
			# 糖罐：玻璃罐 + 带出糖嘴的不锈钢盖
			var pr := [[0.0, 0.0, "pet"], [0.03, 0.0, "pet"], [0.033, 0.01, "white"], [0.033, 0.08, "white"], [0.03, 0.095, "pet"],
				[0.03, 0.1, "alu"], [0.028, 0.12, "alu"], [0.008, 0.13, "alu"], [0.006, 0.145, "alu"], [0.0, 0.145, "alu"]]
			_lathe(b, pr, 12, 0, 0.0, 1.0)
			size = Vector3(0.066, 0.145, 0.066)
		"coffee_pot":
			# 玻璃咖啡壶（剩了半壶），黑色塑料把手和壶盖
			var pr := [[0.0, 0.0, "cola"], [0.06, 0.0, "cola"], [0.075, 0.03, "cola"], [0.077, 0.06, "pet"], [0.07, 0.1, "pet"],
				[0.045, 0.14, "pet"], [0.045, 0.15, "black"], [0.05, 0.17, "black"], [0.0, 0.18, "black"]]
			_lathe(b, pr, 14, 0, 0.0, 1.0)
			_box(b, Vector3(0.02, 0.12, 0.02), Vector3(0, 0.09, -0.1), 0, "black", Vector2(0.0, 0.0))
			_box(b, Vector3(0.02, 0.02, 0.05), Vector3(0, 0.14, -0.08), 0, "black", Vector2(0.0, 0.0))
			_box(b, Vector3(0.02, 0.02, 0.05), Vector3(0, 0.04, -0.08), 0, "black", Vector2(0.0, 0.0))
			size = Vector3(0.155, 0.18, 0.2)
		"mug":
			# 白瓷咖啡杯
			var pr := [[0.0, 0.004, "white"], [0.03, 0.0, "white"], [0.04, 0.01, "white"], [0.042, 0.09, "white"], [0.038, 0.09, "cola"],
				[0.036, 0.075, "cola"], [0.0, 0.075, "cola"]]
			_lathe(b, pr, 14, 0, 0.0, 1.0)
			_box(b, Vector3(0.012, 0.05, 0.012), Vector3(0.058, 0.045, 0), 0, "white", Vector2(0.0, 0.0))
			_box(b, Vector3(0.02, 0.012, 0.012), Vector3(0.05, 0.072, 0), 0, "white", Vector2(0.0, 0.0))
			_box(b, Vector3(0.02, 0.012, 0.012), Vector3(0.05, 0.018, 0), 0, "white", Vector2(0.0, 0.0))
			size = Vector3(0.12, 0.09, 0.084)
		"plate":
			# 白瓷餐盘：底足、盘心、外翻的盘沿
			var pr := [[0.0, 0.002, "white"], [0.07, 0.0, "white"], [0.075, 0.006, "white"], [0.12, 0.018, "white"], [0.13, 0.024, "white"],
				[0.124, 0.024, "white"], [0.075, 0.012, "white"], [0.0, 0.01, "white"]]
			_lathe(b, pr, 18, 0, 0.0, 1.0)
			size = Vector3(0.26, 0.024, 0.26)
		"bowl":
			var pr := [[0.0, 0.0, "white"], [0.04, 0.0, "white"], [0.07, 0.03, "white"], [0.08, 0.065, "white"], [0.074, 0.066, "white"],
				[0.06, 0.03, "white"], [0.0, 0.012, "white"]]
			_lathe(b, pr, 16, 0, 0.0, 1.0)
			size = Vector3(0.16, 0.066, 0.16)
		"tumbler":
			# 玻璃水杯（底厚）
			var pr := [[0.0, 0.0, "pet"], [0.03, 0.0, "pet"], [0.036, 0.11, "pet"], [0.033, 0.11, "pet"], [0.027, 0.012, "pet"], [0.0, 0.012, "pet"]]
			_lathe(b, pr, 12, 0, 0.0, 1.0)
			size = Vector3(0.072, 0.11, 0.072)
		"wine":
			# 酒瓶：深绿玻璃、长瓶颈、金色封帽
			var pr := [[0.0, 0.008, "cap_green"], [0.03, 0.0, "cap_green"], [0.037, 0.006, "cap_green"], [0.037, 0.2, "cap_green"], [0.03, 0.235, "cap_green"],
				[0.013, 0.26, "cap_green"], [0.013, 0.3, "gold"], [0.0145, 0.302, "gold"], [0.0145, 0.33, "gold"], [0.0, 0.33, "gold"]]
			_lathe(b, pr, 12, 0, 0.0, 1.0)
			size = Vector3(0.074, 0.33, 0.074)
		"kettle":
			# 不锈钢烧水壶：鼓肚、壶嘴、黑色提手
			mat = "metal"
			var pr := [[0.0, 0.0, "alu"], [0.08, 0.0, "alu"], [0.095, 0.03, "alu"], [0.09, 0.12, "alu"], [0.06, 0.17, "alu"], [0.04, 0.18, "black"],
				[0.02, 0.2, "black"], [0.0, 0.205, "black"]]
			_lathe(b, pr, 16, 0, 0.0, 1.0)
			for k in 4:
				var p := Vector3(0, 0.07 + k * 0.025, 0.09 + k * 0.022)
				_box(b, Vector3(0.024 - k * 0.003, 0.03, 0.03), p, 0, "alu", Vector2(0.0, 0.0))
			_box(b, Vector3(0.025, 0.025, 0.14), Vector3(0, 0.25, -0.01), 0, "black", Vector2(0.0, 0.0))
			_box(b, Vector3(0.025, 0.06, 0.025), Vector3(0, 0.215, -0.07), 0, "black", Vector2(0.0, 0.0))
			_box(b, Vector3(0.025, 0.06, 0.025), Vector3(0, 0.215, 0.05), 0, "black", Vector2(0.0, 0.0))
			size = Vector3(0.19, 0.26, 0.25)
		"canister":
			# 厨房密封罐（面粉/糖/咖啡）：白瓷罐身 + 木盖 + 小把手
			var hh: float = [0.2, 0.16, 0.12][design % 3]
			var rr: float = [0.065, 0.055, 0.047][design % 3]
			var pr := [[0.0, 0.0, "white"], [rr - 0.005, 0.0, "white"], [rr, 0.006, "white"], [rr, hh, "white"], [rr + 0.003, hh, "cardboard"],
				[rr + 0.003, hh + 0.02, "cardboard"], [0.012, hh + 0.022, "cardboard"], [0.012, hh + 0.04, "cardboard"], [0.0, hh + 0.042, "cardboard"]]
			_lathe(b, pr, 14, 0, 0.0, 1.0)
			size = Vector3(rr * 2, hh + 0.042, rr * 2)
		"toaster":
			# 双槽面包机：镀铬外壳、两条黑槽、侧面压杆
			mat = "metal"
			_box(b, Vector3(0.28, 0.18, 0.16), Vector3(0, 0.1, 0), 0, "alu", Vector2(0.0, 0.0))
			_box(b, Vector3(0.29, 0.02, 0.17), Vector3(0, 0.01, 0), 0, "black", Vector2(0.0, 0.0))
			for k in 2:
				_box(b, Vector3(0.2, 0.004, 0.028), Vector3(0, 0.1905, -0.035 + k * 0.07), 0, "black", Vector2(0.0, 0.0))
			_box(b, Vector3(0.012, 0.03, 0.025), Vector3(0.146, 0.16, 0.0), 0, "black", Vector2(0.0, 0.0))
			_box(b, Vector3(0.004, 0.12, 0.008), Vector3(0.141, 0.11, 0.0), 0, "black", Vector2(0.0, 0.0))
			size = Vector3(0.29, 0.19, 0.17)
		"apple":
			var col := "cap_red" if design == 0 else ("lime" if design == 1 else "orange")
			var pr := [[0.0, 0.004, col], [0.02, 0.0, col], [0.036, 0.016, col], [0.04, 0.035, col], [0.036, 0.056, col], [0.02, 0.068, col],
				[0.006, 0.062, "cola"], [0.002, 0.078, "cola"], [0.0, 0.078, "cola"]]
			_lathe(b, pr, 10, 0, 0.0, 1.0)
			size = Vector3(0.08, 0.078, 0.08)
		"toilet_roll":
			var pr := [[0.02, 0.0, "cardboard"], [0.055, 0.0, "white"], [0.057, 0.005, "white"], [0.057, 0.095, "white"], [0.055, 0.1, "white"],
				[0.02, 0.1, "cardboard"], [0.02, 0.0, "cardboard"]]
			_lathe(b, pr, 14, 0, 0.0, 1.0)
			size = Vector3(0.114, 0.1, 0.114)
		"soap_pump":
			var pr := [[0.0, 0.0, "pet"], [0.03, 0.0, "pet"], [0.033, 0.01, "lime"], [0.033, 0.11, "lime"], [0.02, 0.13, "pet"], [0.012, 0.135, "white"],
				[0.008, 0.17, "white"], [0.0, 0.172, "white"]]
			_lathe(b, pr, 12, 0, 0.0, 1.0)
			_box(b, Vector3(0.012, 0.012, 0.05), Vector3(0, 0.165, 0.025), 0, "white", Vector2(0.0, 0.0))
			size = Vector3(0.066, 0.172, 0.1)
		"alarm_clock":
			# 老式双铃闹钟：圆钟身、两个铃铛、四只脚
			mat = "metal"
			var pr := [[0.0, 0.0, "white"], [0.055, 0.0, "white"], [0.06, 0.01, "cap_red"], [0.06, 0.035, "cap_red"], [0.055, 0.045, "cap_red"], [0.0, 0.045, "cap_red"]]
			var b2 := Builder.new()
			_lathe(b2, pr, 16, 0, 0.0, 1.0)
			for i in b2.v.size():   # 车床体横过来当表盘朝前
				var p: Vector3 = b2.v[i]
				b.v.append(Vector3(p.x, -p.z + 0.075, p.y - 0.02))
				var nn: Vector3 = b2.n[i]
				b.n.append(Vector3(nn.x, -nn.z, nn.y))
				b.uv.append(b2.uv[i])
			for sx in [-1.0, 1.0]:
				_lathe(b, [[0.0, 0.0, "gold"], [0.025, 0.0, "gold"], [0.02, 0.02, "gold"], [0.0, 0.026, "gold"]], 10, 0, 0.0, 1.0, Vector3(sx * 0.04, 0.125, 0.0))
				_box(b, Vector3(0.008, 0.02, 0.008), Vector3(sx * 0.035, 0.01, 0.0), 0, "gold", Vector2(0.0, 0.0))
			size = Vector3(0.13, 0.15, 0.05)
	var res := [b.finish(), mat, size]
	_meshes[key] = res
	return res


## 每种货架类别对应的商品和图案号
const CATEGORY := {
	"water": [["water", 0, 6]],
	"soda": [["can", 6, 6], ["soda2l", 6, 6]],
	"chips": [["bag", 12, 8]],
	"cereal": [["cereal", 20, 6]],
	"cans": [["soup", 26, 6]],
	"jars": [["jar", 44, 4]],
	"household": [["jug", 36, 4], ["wrap", 40, 4]],
	"dairy": [["jug", 32, 4]],
	"pharmacy": [["med", 48, 4], ["pill", 52, 2]],
	"hardware": [["paint", 54, 4], ["spray", 58, 2], ["tape", 60, 2]],
	"candy": [["candy", 62, 1]],
}


## 从某个类别里随机挑一种商品：返回 [kind, design]
static func pick(category: String, rng: RandomNumberGenerator) -> Array:
	var opts: Array = CATEGORY[category]
	var o: Array = opts[rng.randi() % opts.size()]
	return [o[0], o[1] + rng.randi() % int(o[2])]


## 做一个商品节点（MeshInstance3D），原点底面中心，正面朝 +Z
static func make(kind: String, design: int) -> MeshInstance3D:
	var info := get_mesh(kind, design)
	var mi := MeshInstance3D.new()
	mi.mesh = info[0]
	mi.material_override = material(info[1])
	return mi


static func size_of(kind: String, design: int) -> Vector3:
	return get_mesh(kind, design)[2]


## 手持精细版：[网格, 材质, 尺寸]。贴图是这一件商品单独画的 1024 高清包装（字体用 MSDF，放大不糊）
static func hero(kind: String, design: int) -> Array:
	var key := "%s|%d" % [kind, design]
	if _hero.has(key):
		return _hero[key][0]
	hi = true
	var data := get_mesh(kind, design)
	hi = false
	var mat: StandardMaterial3D = material(data[1]).duplicate()
	mat.albedo_texture = _hero_texture(design)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var res := [data[0], mat, data[2]]
	_hero[key] = [res, Engine.get_process_frames() + 3]
	return res


## 高清贴图画好了没有（子视口要渲染一两帧）
static func hero_ready(kind: String, design: int) -> bool:
	var key := "%s|%d" % [kind, design]
	return not _hero.has(key) or Engine.get_process_frames() >= _hero[key][1] or DisplayServer.get_name() == "headless"


static func _hero_texture(design: int) -> Texture2D:
	var tree := Engine.get_main_loop() as SceneTree
	if DisplayServer.get_name() == "headless" or not tree:
		return atlas
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1280)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var root := Control.new()
	root.size = Vector2(CELL, 320)
	root.scale = Vector2(4, 4)
	vp.add_child(root)
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["Arial Black", "Impact", "Arial"])
	bold.font_weight = 900
	bold.multichannel_signed_distance_field = true
	var plain := SystemFont.new()
	plain.font_names = PackedStringArray(["Arial", "Helvetica"])
	plain.font_weight = 700
	plain.multichannel_signed_distance_field = true
	_draw_cell(root, Vector2.ZERO, DESIGNS[clampi(design, 0, DESIGNS.size() - 1)], bold, plain, design)
	for k in 16:
		var sw := ColorRect.new()
		sw.color = SW_COLORS[k]
		sw.position = Vector2(k * 16, CELL)
		sw.size = Vector2(16, 64)
		root.add_child(sw)
	tree.root.add_child(vp)
	return vp.get_texture()
