extends "res://scripts/world/street_kit.gd"
## 商业街的店铺：两三层红砖商住楼（楼下开店、楼上住人），一楼是能开门进去的空心店面，
## 里面按店的种类摆东西。城市被遗弃后店都被抢过，货架半空、东西掉一地、有的橱窗碎了或钉了木板。
## 用法：var shop := ShopKit.new(self, _mat); var info := shop.build(base, facing, 宽, 高, 店名, 种类, rng)
## 店面正面朝本地 +Z，店身往 -Z 延伸 DEPTH 米。

const Door := preload("res://scripts/world/door.gd")
const AISLES := [["water", "soda"], ["chips", "candy"], ["cereal"], ["cans", "jars"], ["household", "dairy"]]

const DEPTH := 14.0
const CEIL := 3.8        # 一楼店面的天花板高度
const WT := 0.22         # 墙厚

var _xf: Transform3D     # 当前这栋楼：本地 → 世界
var _yaw := 0.0
var _bld: Node3D         # 当前这栋楼的根节点
var _rng: RandomNumberGenerator


func _stock_envelope(size:Vector3,center:Vector3) -> void:
	collide(size,center)
	_root.get_child(_root.get_child_count()-1).set_meta("shelf_envelope",true)

func _small_loot(mesh:MeshInstance3D,key:String) -> void:
	mesh.set_meta("loot_item",preload("res://scripts/world/item_catalog.gd").extra(key))

func _g(lp: Vector3) -> Vector3:
	return _xf * lp


## 在楼里放一件东西：lp 是楼的本地坐标，lyaw 是楼本地的朝向
func _put(lp: Vector3, lyaw: float) -> void:
	begin(_g(lp), _yaw + lyaw)


## 楼体零件（挂在楼根节点上），outdoor=true 会盖雪
func _b(size: Vector3, lp: Vector3, key: String, outdoor := false, solid := false, rot := Vector3.ZERO) -> MeshInstance3D:
	var saved := _root
	_root = _bld
	var mi := part(size, lp, key, minf(0.02, minf(size.x, minf(size.y, size.z)) * 0.3), rot)
	if solid:
		collide(size, lp, rot)
	_root = saved
	if outdoor:
		mi.material_overlay = Assets.snow_overlay()
	return mi


## 沿本地 Z 的一堵墙（x 固定），z0>z1，开矩形洞：holes = [[中心 z, 宽, 底 y, 顶 y]]
func _holed_x(x: float, thick: float, z0: float, z1: float, y0: float, y1: float, holes: Array, key: String, solid: bool) -> void:
	var cur := z0
	var piece := func(za: float, zb: float, ya: float, yb: float) -> void:
		if za - zb > 0.005 and yb - ya > 0.005:
			_b(Vector3(thick, yb - ya, za - zb), Vector3(x, (ya + yb) * 0.5, (za + zb) * 0.5), key, false, solid)
	for hl in holes:
		var hz: float = hl[0]
		var hh: float = hl[1] * 0.5
		piece.call(cur, hz + hh, y0, y1)
		piece.call(hz + hh, hz - hh, y0, hl[2])
		piece.call(hz + hh, hz - hh, hl[3], y1)
		cur = hz - hh
	piece.call(cur, z1, y0, y1)


## 盖一栋店。kind：grocery / pharmacy / diner / hardware / outfitters / laundromat / exchange / arms / empty
## 返回 {"zone_center": 世界坐标, "zone_size": Vector3, "yaw": float, "door_x": 门在本地 X 的位置}
func build(base: Vector3, facing: int, w: float, h: float, sign_text: String, kind: String, rng: RandomNumberGenerator, brick: String) -> Dictionary:
	_rng = rng
	_yaw = 0.0 if facing > 0 else PI
	_xf = Transform3D(Basis(Vector3.UP, _yaw), base)
	_bld = Node3D.new()
	_bld.transform = _xf
	host.add_child(_bld)
	var hw := w * 0.5
	var dw := 1.6 if kind == "grocery" else 1.0
	var door_x := hw - 1.4 - dw * 0.5 if rng.randf() < 0.5 else -hw + 1.4 + dw * 0.5
	if w < 9.0:
		door_x = hw - 1.0 - dw * 0.5

	# 街角露出的侧墙：石质勒脚、檐带、分格窗和窗台。一楼的窗是真窗洞，能看见店里。
	var corner := absf(base.x) - hw < 13.0
	var face := -signf(base.x) * facing
	var win_holes := []
	for bay in 4:
		win_holes.append([-2.0 - 3.25 * bay, 1.46, 1.15, 2.65])
	if corner:
		var edge := face * hw
		for level in [0.25, CEIL, h - 0.16]:
			_b(Vector3(0.2, 0.22, DEPTH), Vector3(edge, level, -DEPTH / 2), "limestone", true)
		for bay in 4:
			var z := -2.0 - 3.25 * bay
			for y in [1.9, CEIL + 1.28]:
				if y < CEIL:
					# 一楼：窗框只是四根边框，中间通透；玻璃挡人，打碎了能钻
					for e in [-1.0, 1.0]:
						_b(Vector3(0.08, 1.68, 0.08), Vector3(edge, y, z + e * 0.77), "storefront_frame", true)
						_b(Vector3(0.08, 0.09, 1.62), Vector3(edge, y + e * 0.795, z), "storefront_frame", true)
					var pane := _b(Vector3(0.03, 1.5, 1.46), Vector3(edge + face * 0.055, y, z), "glass")
					var body := StaticBody3D.new()
					var shape := CollisionShape3D.new()
					var bs := BoxShape3D.new()
					bs.size = Vector3(0.03, 1.5, 1.46)
					shape.shape = bs
					body.add_child(shape)
					pane.add_child(body)
				else:
					_b(Vector3(0.08, 1.68, 1.62), Vector3(edge, y, z), "storefront_frame", true)
					_b(Vector3(0.04, 1.5, 1.46), Vector3(edge + face * 0.055, y, z), "glass_dark")
				_b(Vector3(0.1, 1.52, 0.06), Vector3(edge + face * 0.05, y, z), "storefront_frame", true)
				_b(Vector3(0.1, 0.07, 1.52), Vector3(edge + face * 0.05, y + 0.27, z), "storefront_frame", true)
				_b(Vector3(0.34, 0.13, 1.86), Vector3(edge, y - 0.86, z), "limestone", true)
	# ---------- 楼体
	for s in [-1.0, 1.0]:
		var sx: float = s
		if corner and is_equal_approx(sx, face):
			_holed_x(sx * (hw - WT * 0.5), WT, 0.0, -DEPTH, 0.0, h, win_holes, brick, true)
			_holed_x(sx * (hw - WT - 0.01), 0.02, -WT, -DEPTH + WT, 0.0, CEIL, win_holes, "shop_wall", false)
		else:
			_b(Vector3(WT, h, DEPTH), Vector3(sx * (hw - WT * 0.5), h * 0.5, -DEPTH * 0.5), brick, false, true)
			_b(Vector3(0.02, CEIL, DEPTH - WT * 2.0), Vector3(sx * (hw - WT - 0.01), CEIL * 0.5, -DEPTH * 0.5), "shop_wall")
	_b(Vector3(w - 2*WT, h, WT), Vector3(0, h * 0.5, -DEPTH + WT * 0.5), brick, false, true)
	_b(Vector3(w - WT * 2.0, CEIL, 0.02), Vector3(0, CEIL * 0.5, -DEPTH + WT + 0.01), "shop_wall")
	# 天花板（吊顶板）和楼上的体量
	_b(Vector3(w - WT * 2.0, 0.12, DEPTH - WT - 0.3), Vector3(0, CEIL + 0.06, -(DEPTH - WT + 0.3) * 0.5), "ceiling_tile", false, true)
	_b(Vector3(w - WT * 2.0, h - CEIL - 0.12, DEPTH - WT - 0.3), Vector3(0, (h + CEIL + 0.12) * 0.5, -(DEPTH - WT + 0.3) * 0.5), brick, false, true)
	# 屋顶积雪和女儿墙
	_b(Vector3(w - 0.1, 0.18, DEPTH - 0.3), Vector3(0, h + 0.09, -DEPTH * 0.5), "snow", true, true)
	# 地面
	var floor_key := "shop_wood" if kind in ["diner", "outfitters", "arms"] else "shop_tile"
	_b(Vector3(w - WT * 2.0, 0.05, DEPTH - WT - 0.1), Vector3(0, 0.025, -DEPTH * 0.5), floor_key)

	# ---------- 正面
	# 楼上的正面墙
	_b(Vector3(w - 2*WT, h - CEIL, 0.3), Vector3(0, (h + CEIL) * 0.5, -0.15), brick, true, true)
	# 两端的砖柱
	for s in [-1.0, 1.0]:
		var sx: float = s
		_b(Vector3(0.45, CEIL, 0.4), Vector3(sx * (hw - 0.225), CEIL * 0.5, -0.1), brick, true, true)
		_b(Vector3(0.52, 0.26, 0.5), Vector3(sx * (hw - 0.265), 0.15, -0.06), "limestone", true)
		_b(Vector3(0.55, 0.16, 0.52), Vector3(sx * (hw - 0.28), CEIL - 0.09, -0.06), "limestone", true)
	# 门两边的橱窗
	var segs := [[-hw + 0.45, door_x - dw * 0.5 - 0.06], [door_x + dw * 0.5 + 0.06, hw - 0.45]]
	for sg in segs:
		var a: float = sg[0]
		var b: float = sg[1]
		var ln := b - a
		if ln < 0.3:
			continue
		var cx := (a + b) * 0.5
		_b(Vector3(ln, 0.55, 0.3), Vector3(cx, 0.275, -0.12), brick, true, true)            # 窗台下的矮墙
		_b(Vector3(ln + 0.1, 0.06, 0.4), Vector3(cx, 0.58, -0.08), "limestone", true)       # 窗台
		_b(Vector3(ln, 0.9, 0.25), Vector3(cx, 3.35, -0.12), "storefront_frame", true, true) # 招牌下的楣板
		var state := rng.randf()
		if state < 0.2:
			# 钉了木板
			_b(Vector3(ln - 0.1, 2.25, 0.04), Vector3(cx, 1.75, 0.05), "plywood", true, true)
			for k in 3:
				_b(Vector3(ln - 0.05, 0.08, 0.03), Vector3(cx, 1.0 + k * 0.75, 0.08), "plywood", true)
		elif state < 0.45:
			# 碎了：只剩框，地上一堆碎玻璃
			for k in 8:
				_b(Vector3(rng.randf_range(0.08, 0.3), 0.01, rng.randf_range(0.06, 0.2)), Vector3(cx + rng.randf_range(-ln * 0.4, ln * 0.4), 0.06, rng.randf_range(-1.2, 0.6)), "glass", false, false, Vector3(0, rng.randf() * TAU, 0))
			_b(Vector3(ln * 0.3, 0.5, 0.012), Vector3(a + ln * 0.15, 0.85, -0.12), "glass", true, false, Vector3(0, 0, 0.3))
		else:
			_b(Vector3(ln, 2.3, 0.02), Vector3(cx, 1.75, -0.12), "glass", false, true)
		# 橱窗上沿的分格气窗和外凸金属压条
		_b(Vector3(ln, 0.065, 0.14), Vector3(cx, 2.43, -0.1), "storefront_frame", true)
		if state >= 0.45:
			var panes := maxi(2, ceili(ln / 0.82))
			for j in range(1, panes):
				_b(Vector3(0.035, 0.44, 0.08), Vector3(a + ln * j / panes, 2.67, -0.1), "storefront_frame")
		# 窗框竖梃
		var n := maxi(1, int(ln / 1.8))
		for k in n + 1:
			_b(Vector3(0.07, 2.3, 0.1), Vector3(a + ln * k / n, 1.75, -0.12), "storefront_frame", true)
	# 门框和门头
	_b(Vector3(dw + 0.2, CEIL - 2.3, 0.25), Vector3(door_x, (CEIL + 2.3) * 0.5, -0.12), "storefront_frame", true, true)
	for s in [-1.0, 1.0]:
		var sx: float = s
		_b(Vector3(0.08, 2.3, 0.2), Vector3(door_x + sx * (dw * 0.5 + 0.03), 1.15, -0.12), "storefront_frame", true)
	var door := Door.new()
	door.position = _g(Vector3(door_x - dw * 0.5, 0.01, -0.12))
	door.rotation.y = _yaw
	door.setup(dw - 0.02, 2.26, mat.call("shop_door"), mat.call("chrome"), false)
	host.add_child(door)

	# 招牌
	if sign_text != "":
		_b(Vector3(w * 0.82, 0.75, 0.12), Vector3(0, CEIL + 0.5, 0.06), "sign_board", true)
		var lbl := Label3D.new()
		lbl.font = Fonts.get_font("shop")
		lbl.text = sign_text
		lbl.font_size = 96
		lbl.pixel_size = 0.0042
		lbl.modulate = Color(0.85, 0.82, 0.74)
		lbl.outline_size = 0
		lbl.position = Vector3(0, CEIL + 0.5, 0.13)
		_bld.add_child(lbl)
	# 楼上的窗户（公寓）：石材窗台、窗楣，有的拉着窗帘
	var floors := maxi(0,int((h - CEIL - 0.05) / 2.9))
	var nwin := maxi(1, int(w / 2.6))
	for f in floors:
		var wy := CEIL + 1.42 + f * 2.9
		for k in nwin:
			var wx := -hw + (k + 0.5) * w / nwin
			for s in [-1,1]:
				_b(Vector3(0.087,1.59,0.128),Vector3(wx+s*0.575,wy,0.059),"storefront_frame")
				_b(Vector3(0.11,0.127,0.19),Vector3(wx+s*0.63,wy+0.806,0.079),"limestone")
			_b(Vector3(0.048,1.5,0.082),Vector3(wx,wy,0.051),"storefront_frame")
			_b(Vector3(1.13,0.063,0.093),Vector3(wx,wy+0.17,0.067),"storefront_frame")
			_b(Vector3(1.26,0.044,0.16),Vector3(wx,wy-0.741,0.108),"snow")
			if k%3==0:
				for blind in 5:
					_b(Vector3(1.04,0.049,0.021),Vector3(wx,wy+0.695-blind*0.075,0.034),"steel",false,false,Vector3(0.24,0,0))
			_b(Vector3(1.1, 1.5, 0.04), Vector3(wx, wy, 0.0), "glass_dark", false)
			_b(Vector3(1.3, 0.08, 0.2), Vector3(wx, wy - 0.8, 0.06), "limestone", true)
			_b(Vector3(1.3, 0.16, 0.1), Vector3(wx, wy + 0.83, 0.03), "limestone", true)
			if h-CEIL-0.6>=(f+1)*2.9 and rng.randf() < 0.5:
				var ck := "curtain_%d" % rng.randi_range(0, 2)
				_b(Vector3(0.5, 1.4, 0.02), Vector3(wx - 0.28, wy, 0.033), ck)
	# 檐口：凸出的石材线脚 + 小托架（芝加哥老商业楼的样子）
	_b(Vector3(w + 0.1, 0.3, 0.55), Vector3(0, h - 0.2, 0.15), "limestone", true, true)
	_b(Vector3(w + 0.1, 0.12, 0.35), Vector3(0, h - 0.45, 0.05), "limestone", true)
	for s in [-1,1]:
		_b(Vector3(0.18,h-CEIL,0.19),Vector3(s*(hw-0.19),(h+CEIL)/2,0.079),"limestone",true)
		for j in 5:
			_b(Vector3(0.32,0.075,0.26),Vector3(s*(hw-0.19),CEIL+0.25+j*0.42,0.094),"limestone",true)
	var nb := int(w / 1.1)
	for k in nb:
		_b(Vector3(0.12, 0.25, 0.3), Vector3(-hw + (k + 0.5) * w / nb, h - 0.62, 0.1), "limestone", true)
	# 雨棚（一半的店有）
	if rng.randf() < 0.5 and sign_text != "":
		var ak := "awning_%d" % rng.randi_range(0, 2)
		_b(Vector3(w * 0.75, 0.04, 1.3), Vector3(0, 2.95, 0.6), ak, true, true, Vector3(0.38, 0, 0))
		_b(Vector3(w * 0.75, 0.22, 0.03), Vector3(0, 2.62, 1.22), ak, true)
		for s in [-1.0, 1.0]:
			var sx: float = s
			_b(Vector3(0.025, 0.025, 1.3), Vector3(sx * w * 0.37, 2.95, 0.6), "steel", false, false, Vector3(0.38, 0, 0))
	# 竖着挑出去的招牌（芝加哥街上很多）
	if rng.randf() < 0.4 and sign_text != "":
		var bx := -hw + 0.6
		_b(Vector3(0.14, 2.4, 0.75), Vector3(bx, CEIL + 1.9, 0.5), "sign_board", true)
		var word := sign_text.split(" ")[0]
		for side in [-1.0, 1.0]:
			var sd: float = side
			var v := Label3D.new()
			v.font = Fonts.get_font("shop")
			v.text = "\n".join(word.split(""))
			v.font_size = 72
			v.pixel_size = 0.0036
			v.line_spacing = -8
			v.modulate = Color(0.9, 0.86, 0.7)
			v.outline_size = 0
			v.position = Vector3(bx + sd * 0.08, CEIL + 1.9, 0.5)
			v.rotation.y = sd * PI * 0.5
			_bld.add_child(v)

	# ---------- 室内
	# 墙裙（下半截颜色深一点）和天花板上一排排断了电的日光灯，有的掉下来吊着
	for s2 in [-1.0, 1.0]:
		var sx2: float = s2
		_b(Vector3(0.025, 1.1, DEPTH - WT * 2.0 - 0.1), Vector3(sx2 * (hw - WT - 0.02), 0.55, -DEPTH * 0.5), "wainscot")
	_b(Vector3(w - WT * 2.0 - 0.1, 1.1, 0.025), Vector3(0, 0.55, -DEPTH + WT + 0.03), "wainscot")
	var band: String = {"pharmacy":"sign_green", "grocery":"stripe_red", "diner":"stripe_red", "laundromat":"stripe_blue", "hardware":"stripe_yellow", "outfitters":"fabric_green"}.get(kind, "wood_dark")
	for side in [-1.0, 1.0]:
		var x: float = side * (hw - WT - 0.046)
		for y in [1.12, 3.32]:
			_b(Vector3(0.045, 0.115, DEPTH - 2*WT), Vector3(x, y, -DEPTH/2), band)
		_b(Vector3(0.06, 0.16, DEPTH - 2*WT), Vector3(x, 0.1, -DEPTH/2), "storefront_frame")
	for j in range(1, 12):
		_b(Vector3(w - WT*2, 0.026, 0.025), Vector3(0, CEIL - 0.012, -j * DEPTH/12), "steel")
	for i in range(1, ceili(w / 1.2)):
		_b(Vector3(0.025, 0.024, DEPTH - WT), Vector3(-hw + i * w / ceili(w / 1.2), CEIL - 0.011, -DEPTH/2), "steel")
	_b(Vector3(2.15, 0.015, 1.25), Vector3(door_x, 0.06, -0.95), "storefront_frame")
	for j in 8:
		_b(Vector3(2.02, 0.006, 0.028), Vector3(door_x, 0.07, -0.47 - j * 0.14), "steel")
	var lx := w - 1.6
	var nlx := maxi(1, int(lx / 3.0))
	for i in nlx:
		for j in 4:
			var fx := -lx * 0.5 + (i + 0.5) * lx / nlx
			var fz := -2.2 - j * 3.2
			if rng.randf() < 0.12:
				_b(Vector3(0.3, 0.06, 1.2), Vector3(fx, CEIL - 0.6, fz), "fixture", false, false, Vector3(0.9, 0, 0.2))
			else:
				_b(Vector3(0.3, 0.06, 1.2), Vector3(fx, CEIL - 0.03, fz), "fixture")
	if kind in ["grocery", "pharmacy"]:
		# 货架上方吊着的通道牌
		var aisles := ["1  DRINKS", "2  SNACKS", "3  CEREAL", "4  CANNED", "5  HOUSEHOLD"] if kind == "grocery" else ["COLD & FLU", "VITAMINS", "FIRST AID"]
		var na := mini(aisles.size(), maxi(2, int((w - 3.0) / 2.6)))
		for i in na:
			var ax := -hw + WT + 1.8 + i * (w - 3.6) / maxf(1.0, na - 1.0) if kind == "grocery" else -hw + WT + 2.2 + i * 2.6
			_b(Vector3(0.05, 0.4, 1.4), Vector3(ax, CEIL - 0.7, -7.5), "aisle_sign")
			for sd in [-1.0, 1.0]:
				var sgn: float = sd
				var al := Label3D.new()
				al.font = Fonts.get_font("transit")
				al.text = aisles[i]
				al.font_size = 48
				al.pixel_size = 0.0035
				al.outline_size = 0
				al.modulate = Color(0.95, 0.95, 0.92)
				al.position = Vector3(ax + sgn * 0.03, CEIL - 0.7, -7.5)
				al.rotation.y = sgn * PI * 0.5
				_bld.add_child(al)
	_interior(kind, w, door_x)
	_fixtures(kind, w, door_x, dw)
	return {
		"zone_center": _g(Vector3(0, CEIL * 0.5, -DEPTH * 0.5)),
		"zone_size": Vector3(w - 0.6, CEIL, DEPTH - 0.6),
		"yaw": _yaw,
		"door_x": door_x,
	}


# ================================================================ 室内布置

func _interior(kind: String, w: float, door_x: float) -> void:
	var hw := w * 0.5 - WT
	var back := -DEPTH + WT
	match kind:
		"grocery":
			# 一排排双面货架 + 后墙冷柜 + 门口收银台
			var rows := maxi(2, int((w - 3.0) / 2.6))
			for i in rows:
				var x := -hw + 1.8 + i * (w - 3.6) / maxf(1.0, rows - 1.0)
				if absf(x - door_x) < 1.0 and i == rows - 1:
					x -= 1.0
				var tipped := i>0 and i<rows-1 and _rng.randf() < 0.09
				_put(Vector3(x, 0, -7.5), PI * 0.5 + (0.0 if not tipped else 0.0))
				gondola(5.5, 1.6, tipped, "goods", AISLES[i % AISLES.size()])
			_put(Vector3(0, 0, back + 0.45), 0.0)
			cooler_wall(minf(w - 1.0, 10.0))
			_put(Vector3(door_x + (1.6 if door_x < 0 else -1.6), 0, -2.6), PI * 0.5 * (1.0 if door_x < 0 else -1.0))
			checkout()
			_department("CHECKOUT",Vector3(door_x+1.6*signf(-door_x),2.43,-2.6))
			for s in [-1,1]:
				_put(Vector3(s*(hw-0.37),0,-11.06),-s*PI/2)
				wall_shelf(3.58,1.85,"goods",["cans","jars","cereal"])
			_floor_litter(w, 25)
		"pharmacy":
			for i in 2:
				_put(Vector3(-hw + 2.2 + i * 2.6, 0, -6.0), PI * 0.5)
				gondola(4.5, 1.5, _rng.randf() < 0.2, "goods", ["pharmacy", "candy"] if i == 0 else ["pharmacy", "household"])
			_put(Vector3(hw - 0.3, 0, -6.0), -PI * 0.5)
			wall_shelf(6.0, 2.0, "goods", ["household", "jars", "pharmacy"])
			_put(Vector3(0, 0, back + 2.2), 0.0)
			pharmacy_counter(minf(w - 1.2, 7.0))
			_department("Rx    DROP OFF       /       PICK UP",Vector3(0,2.57,-11.56))
			for j in 3:
				_put(Vector3(-hw+0.52,0,-9.11-j*0.63),PI/2)
				_plastic_chair()
			_b(Vector3(0.13,2.26,2.22),Vector3(hw-2.32,1.18,-9.55),"shop_wall",false,true)
			desk(_g(Vector3(hw-1.23,0.05,-10.32)),_yaw,1.66,0.63)
			office_chair(_g(Vector3(hw-1.21,0.05,-9.41)),_yaw+PI)
			_floor_litter(w, 22, "white_box")
		"diner":
			# 一边是卡座，另一边是吧台和高脚凳，后面是厨房
			var n := int((DEPTH - 6.0) / 1.9)
			for i in n:
				_put(Vector3(-hw + 0.75, 0, -1.8 - i * 1.9), PI * 0.5)
				booth()
			_put(Vector3(hw - 1.6, 0, -6.0), -PI * 0.5)
			diner_counter(7.0)
			for i in 6:
				bar_stool(_g(Vector3(hw - 2.45, 0, -3.2 - i * 1.1)), _yaw)
			kitchen_run(_g(Vector3(0, 0, back + 0.35)), _yaw, minf(w - 1.0, 6.0), 0.7, true, true, false)
			_put(Vector3(-1.0, 0, back + 2.6), 0.0)
			part(Vector3(w - 2.6, 1.1, 0.12), Vector3(0, 0.55, 0), "shop_wall")   # 厨房隔断矮墙
			part(Vector3(w - 2.5, 0.05, 0.4), Vector3(0, 1.125, 0), "counter_top", 0.01)   # 出菜台
			for k in 3:
				part(Vector3(0.012, 0.3, 0.012), Vector3(-1.2 + k * 1.2, 1.3, 0), "chrome", 0.0)
			part(Vector3(3.0, 0.015, 0.015), Vector3(0, 1.44, 0), "chrome", 0.0)   # 挂单子的铁轨
			for k in 4:
				part(Vector3(0.08, 0.12, 0.002), Vector3(-1.0 + k * 0.55, 1.37, 0.012), "white_box_4", 0.0, Vector3(0, 0, _rng.randf_range(-0.2, 0.2)))
			# 后墙菜单板（白底黑字的老式字母板）
			_diner_menu(Vector3(0, 0, back + 0.04))
			# 吧台上方三盏吊灯、两台吊扇、墙上挂钟
			_put(Vector3.ZERO, 0.0)
			for i in 3:
				var lz := -3.5 - i * 2.2
				part(Vector3(0.008, 0.9, 0.008), (Vector3(hw - 1.6, CEIL - 0.45, lz)), "plastic_black", 0.0)
				cyl(0.06, 0.2, 0.18, (Vector3(hw - 1.6, CEIL - 0.99, lz)), "booth_red", 14)
				cyl(0.05, 0.05, 0.04, (Vector3(hw - 1.6, CEIL - 0.88, lz)), "chrome", 10)
			for i in 2:
				_ceiling_fan((Vector3(-hw + 2.2, CEIL, -3.5 - i * 4.5)))
			_put(Vector3(-hw + 0.03, 0, -2.6), PI * 0.5)
			cyl(0.17, 0.17, 0.05, Vector3(0, 2.6, 0.03), "chrome", 16, Vector3(PI * 0.5, 0, 0))
			cyl(0.15, 0.15, 0.052, Vector3(0, 2.6, 0.035), "porcelain", 16, Vector3(PI * 0.5, 0, 0))
			part(Vector3(0.008, 0.11, 0.005), Vector3(0, 2.64, 0.065), "plastic_black", 0.0, Vector3(0, 0, 0.5))
			part(Vector3(0.01, 0.08, 0.005), Vector3(0, 2.62, 0.067), "plastic_black", 0.0, Vector3(0, 0, -1.9))
			# 后厨台面上的咖啡机和两壶咖啡
			_put(Vector3(hw - 1.4, 0, back + 0.35), 0.0)
			part(Vector3(0.45, 0.55, 0.4), Vector3(0, 1.2, 0), "steel", 0.02)
			part(Vector3(0.45, 0.04, 0.45), Vector3(0, 0.93, 0.02), "steel", 0.01)
			for k in 2:
				_item("coffee_pot", 0, Vector3(-0.12 + k * 0.24, 0.95, 0.06), PI)
			_floor_litter(w, 10)
		"hardware", "outfitters":
			_put(Vector3(-hw + 0.08, 0, -6.0), PI * 0.5)
			pegboard(10.0)
			if kind == "outfitters":
				# 后墙货架：保温壶、营地灯、胶带、喷漆（户外用品店卖的那些）
				_put(Vector3(-1.0, 0, back + 0.25), 0.0)
				wall_shelf(4.0, 2.0, "hardware_goods", ["hardware", "water"])
			for i in 2:
				_put(Vector3(-hw + 3.0 + i * 2.8, 0, -7.0), PI * 0.5)
				gondola(5.0, 1.8, false, "hardware_goods")
			if kind == "outfitters":
				for i in 3:
					_put(Vector3(hw - 1.5, 0, -3.0 - i * 2.4), 0.0)
					clothes_rack()
			else:
				for i in 4:
					_put(Vector3(hw - 0.9, 0, -2.5 - i * 1.0), 0.0)
					paint_stack()
			_put(Vector3(0, 0, back + 1.4), 0.0)
			plain_counter(4.0)
			_floor_litter(w, 15)
		"laundromat":
			# 一侧是大号商用前开门洗衣机（台座上，带投币盒），另一侧是两层叠放的烘干机
			for i in int((DEPTH - 3.0) / 0.95):
				_coin_washer(_g(Vector3(-hw + WT + 0.5, 0, -1.8 - i * 0.95)), _yaw + PI * 0.5)
			for i in int((DEPTH - 3.0) / 0.95):
				_stack_dryer(_g(Vector3(hw - WT - 0.48, 0, -1.8 - i * 0.95)), _yaw - PI * 0.5)
			_put(Vector3(1.0, 0, -6.5), 0.0)
			# 中间叠衣台：复合板台面 + 方钢腿，下面一层搁板
			part(Vector3(1.2, 0.04, 7.0), Vector3(0, 0.9, 0), "formica", 0.01)
			part(Vector3(1.1, 0.025, 6.8), Vector3(0, 0.2, 0), "steel", 0.005)
			for k in 5:
				for sx in [-0.55, 0.55]:
					part(Vector3(0.04, 0.88, 0.04), Vector3(sx, 0.44, -3.4 + k * 1.7), "steel", 0.004)
			for k in 4:
				if _rng.randf() < 0.7:
					_item("jug", 36 + _rng.randi_range(0, 3), Vector3(_rng.randf_range(-0.4, 0.4), 0.92, -3.0 + k * 1.9), _rng.randf() * TAU)
				if _rng.randf() < 0.5:
					_small_loot(lump(Vector3(0.4, 0.08, 0.35), Vector3(_rng.randf_range(-0.3, 0.3), 0.96, -2.5 + k * 1.7), "curtain_%d" % _rng.randi_range(0, 2), Vector3(0, _rng.randf(), 0), 6),"cloth")   # 叠好的衣服
			collide(Vector3(1.2, 0.92, 7.0), Vector3(0, 0.46, 0))
			# 铁丝洗衣篮推车
			for i in 2:
				_laundry_cart(_g(Vector3(-0.6 + i * 2.6, 0, -2.6 - i * 6.5)), _yaw + _rng.randf_range(-0.5, 0.5))
			# 后墙：洗衣粉自动售货机 + 换币机 + 一排塑料椅
			_put(Vector3(-hw + 2.0, 0, back + 0.4), 0.0)
			part(Vector3(0.8, 1.8, 0.7), Vector3(0, 0.9, 0), "stripe_blue", 0.03)
			part(Vector3(0.55, 1.0, 0.02), Vector3(-0.08, 1.15, 0.355), "glass_dark", 0.005)
			for r in 4:
				for c in 3:
					_item("med", 48 + (r + c) % 4, Vector3(-0.25 + c * 0.17, 0.72 + r * 0.24, 0.27))
			part(Vector3(0.1, 0.3, 0.03), Vector3(0.3, 1.2, 0.36), "steel", 0.005)
			collide(Vector3(0.8, 1.8, 0.7), Vector3(0, 0.9, 0))
			_put(Vector3(-hw + 3.0, 0, back + 0.25), 0.0)
			part(Vector3(0.45, 0.75, 0.35), Vector3(0, 1.2, 0), "steel", 0.02)
			part(Vector3(0.3, 0.1, 0.02), Vector3(0, 1.4, 0.18), "glass_dark", 0.004)
			for i in 4:
				_put(Vector3(0.0 + i * 0.55, 0, back + 0.45), 0.0)
				_plastic_chair()
			_floor_litter(w, 8)
		"showroom":
			# 两套客厅样板间，中间一条通道通向订货台。
			for s in [-1,1]:
				var x:float=s*w*0.24
				_b(Vector3(w*0.39,0.025,4.54),Vector3(x,0.067,-5.55),"of_carpet_teal" if s<0 else "of_carpet_blue")
				_b(Vector3(w*0.39,2.32,0.12),Vector3(x,1.21,-7.9),"house_wall_1",false,true)
				sofa(_g(Vector3(x,0.08,-6.95)),_yaw,2.6,"fabric_green" if s<0 else "leather")
				coffee_table(_g(Vector3(x,0.08,-5.37)),_yaw,1.54,0.72)
				armchair(_g(Vector3(x+s*1.96,0.08,-4.53)),_yaw-s*PI/2,"fabric_beige")
				floor_lamp(_g(Vector3(x-s*1.79,0.08,-7.13)))
				bookshelf(_g(Vector3(x,0.05,-12.96)),_yaw,3.14,2.2,0.47,"wood",3+s)
			_put(Vector3(0,0,-10.5),0)
			plain_counter(3.2)
			_department("ORDERS",Vector3(0,2.67,-10.5))
		"bakery","deli":
			var hot:=kind=="bakery"
			_b(Vector3(w-3.0,3.7,0.14),Vector3(-1,1.9,-9.6),"shop_wall",false,true)
			_department("BAKERY   /   BREAD & ROLLS" if hot else "DELI   /   SANDWICHES",Vector3(-0.6,2.75,-9.4))
			kitchen_run(_g(Vector3(-0.65,0.05,-12.98)),_yaw,w-4.5,0.69,true,true,true)
			fridge(_g(Vector3(hw-0.86,0.05,-12.91)),_yaw)
			_put(Vector3(-1.1,0,-7.7),0)
			plain_counter(w-4.6)
			_put(Vector3(-1.05,0,-7.7),0)
			for j in 3:
				part(Vector3(4.25,0.039,0.67),Vector3(0,1.1+j*0.29,0),"rim")
				# 面包 / 三明治展柜早就空了：冰封世界里不可能有新鲜食物（用户 2026-12-20），只留空搁板
			for s in [-1,1]: part(Vector3(0.043,0.8,0.65),Vector3(2.1*s,1.39,0),"steel")
			part(Vector3(4.18,0.58,0.025),Vector3(0,1.39,0.33),"window_clear")
			_put(Vector3(1.45,0,-3.91),0)
			gondola(2.61,1.21,false,"goods",["jars","candy","chips"])
			for j in 3:
				var at:=Vector3(-hw+1.72,0.05,-2.35-j*1.73)
				dining_table(_g(at),_yaw,1.12,0.82,"wood",false)
				for s in [-1,1]: dining_chair(_g(at+Vector3(0.95*s,0,0)),_yaw-s*PI/2)
			_put(Vector3(hw-0.45,0,-5.13),-PI/2)
			cooler_wall(4.75)
		"parts":
			_put(Vector3(0,0,-9.8),0)
			plain_counter(w-3.3)
			for x in [-2.55,2.55]:
				_put(Vector3(x,0,-5.75),PI/2)
				gondola(3.45,1.36,false,"hardware_goods")
			_department("PARTS   /   SERVICE",Vector3(0,2.82,-9.8))
			_put(Vector3(0,0,-13.25),0)
			pegboard(w-1.7)
			_put(Vector3(-hw+0.42,0,-5.82),PI/2)
			wall_shelf(6.2,2.22,"goods",["hardware"])
			for j in 4:
				_put(Vector3(hw-1.03,0,-3-j*1.42),0)
				for k in 3+j%2:
					_small_loot(cyl(0.45,0.45,0.21,Vector3(0,0.12+k*0.22,0),"tire",24),"tire")
				_stock_envelope(Vector3(0.91,0.72,0.91),Vector3(0,0.36,0))
		"cleaners":
			_put(Vector3(-1,0,-5),0)
			plain_counter(w-4)
			_department("PICK UP   /   DROP OFF",Vector3(0,2.63,-5))
			for j in 3:
				for s in [-1,1]:
					_put(Vector3(s*2.85,0,-7.1-j*1.78),0)
					clothes_rack()
			for j in 4: _coin_washer(_g(Vector3(-2.3+j*1.05,0,-13.09)),_yaw)
		"exchange", "arms":
			# 柜台 + 上面的防弹玻璃隔断；arms 的后墙是空了的枪架
			_put(Vector3(0, 0, -6.5), 0.0)
			glass_counter(w - 1.0)
			if kind == "arms":
				_put(Vector3(0, 0, back + 0.1), 0.0)
				empty_racks(w - 1.5)
			_floor_litter(w, 12)
		_:
			_b(Vector3(w-2.8,3.68,0.12),Vector3(-0.92,1.89,-9.72),"shop_wall",false,true)
			workbench(_g(Vector3(0,0.05,-12.86)),_yaw,2.4,0.74)
			_floor_litter(w, 18)


## 店里墙上、天花板上的小字（Label3D 挂在楼根节点上，lp 是楼本地坐标）
func _tag(words: String, lp: Vector3, size: int, color: Color, lyaw := 0.0) -> void:
	var t := Label3D.new()
	t.font = Fonts.get_font("transit")
	t.text = words
	t.font_size = size
	t.pixel_size = 0.0025
	t.outline_size = 0
	t.modulate = color
	t.position = lp
	t.rotation.y = lyaw
	_bld.add_child(t)


## 每家店都有的真实设施（美国商铺消防和保险规范要求的那些）：门上方的出口灯、门边落地灭火器架、
## 天花板上的烟感 / 喷淋头 / 空调出风口、后墙电箱和员工通道门；
## 超市、药店、五金店这类再加门口防盗门禁、角落监控球机和防盗凸面镜、购物篮；超市门口还有冰柜和 ATM。
func _fixtures(kind: String, w: float, door_x: float, dw: float) -> void:
	if kind == "showroom":
		return
	var hw := w * 0.5 - WT
	var back := -DEPTH + WT
	var outer := 1.0 if door_x >= 0.0 else -1.0       # 门靠哪一侧墙
	# 出口灯：门内上方的白色灯箱，红字（灯箱面朝店里）
	_put(Vector3(door_x, 0, -0.36), PI)
	part(Vector3(0.34, 0.17, 0.06), Vector3(0, 2.62, 0), "porcelain", 0.01)
	part(Vector3(0.05, 0.12, 0.05), Vector3(0, 2.77, 0.02), "porcelain", 0.005)
	_tag("EXIT", Vector3(door_x, 2.62, -0.40), 46, Color(0.95, 0.1, 0.07), PI)
	# 门边落地灭火器架：红色灭火器 + 黑色喷管 + 架子上的小牌
	_put(Vector3(door_x + outer * (dw * 0.5 + 0.42), 0, -0.5), PI)
	part(Vector3(0.3, 0.02, 0.3), Vector3(0, 0.01, 0), "steel", 0.005)
	part(Vector3(0.03, 1.5, 0.03), Vector3(0, 0.75, 0.12), "steel", 0.005)
	cyl(0.075, 0.075, 0.46, Vector3(0, 0.33, 0), "booth_red", 14)
	cyl(0.05, 0.075, 0.06, Vector3(0, 0.59, 0), "booth_red", 14)
	part(Vector3(0.05, 0.06, 0.08), Vector3(0, 0.65, 0.01), "plastic_black", 0.005)
	part(Vector3(0.025, 0.3, 0.025), Vector3(0.06, 0.5, -0.06), "plastic_black", 0.005, Vector3(0.15, 0, 0))
	part(Vector3(0.22, 0.28, 0.008), Vector3(0, 1.32, 0.138), "booth_red", 0.003)
	collide(Vector3(0.3, 1.5, 0.3), Vector3(0, 0.75, 0))
	_tag("FIRE\nEXTINGUISHER", _g_local(Vector3(door_x + outer * (dw * 0.5 + 0.42), 1.32, -0.5 + 0.145 * -1.0)), 22, Color(0.97, 0.95, 0.9), PI)
	# 天花板：两个烟感、一排喷淋头、两个方形空调出风口
	_put(Vector3.ZERO, 0.0)
	for k in 2:
		var z := -3.0 - k * 6.5
		cyl(0.065, 0.065, 0.035, Vector3(-hw * 0.35, CEIL - 0.02, z), "porcelain", 14)
		part(Vector3(0.6, 0.03, 0.6), Vector3(hw * 0.4, CEIL - 0.015, z - 2.0), "trim_white", 0.004)
		for g in 4:
			part(Vector3(0.52, 0.006, 0.02), Vector3(hw * 0.4, CEIL - 0.033, z - 2.2 + g * 0.13), "plastic_black", 0.0)
	for k in 4:
		for x in [-hw * 0.5, hw * 0.5]:
			cyl(0.012, 0.012, 0.06, Vector3(x, CEIL - 0.03, -2.0 - k * 3.2), "chrome", 6)
			cyl(0.03, 0.03, 0.006, Vector3(x, CEIL - 0.065, -2.0 - k * 3.2), "chrome", 10)
	# 后墙：灰色电箱（配电柜）+ 员工通道门
	# 后墙上已经被占用的宽度（从中线算起的半宽），员工门得躲开冷柜、洗衣机、椅子这些
	var used := {"grocery": minf(w - 1.0, 10.0) * 0.5, "laundromat": 1.9, "cleaners": 1.25, "outfitters": 1.05,
		"pharmacy": 0.0, "hardware": 0.0, "exchange": 0.0}
	var free_back: bool = used.has(kind) and hw - 2.3 > float(used.get(kind, 99.0))
	if free_back:
		var px := hw - 0.55
		_put(Vector3(px, 0, back + 0.07), 0.0)
		part(Vector3(0.5, 0.78, 0.12), Vector3(0, 1.55, 0), "steel", 0.01)
		part(Vector3(0.012, 0.6, 0.006), Vector3(0.2, 1.55, 0.064), "plastic_black", 0.0)
		part(Vector3(0.06, 0.035, 0.02), Vector3(0.18, 1.6, 0.07), "chrome", 0.005)
		part(Vector3(0.07, 1.8, 0.05), Vector3(0, 2.84, 0.02), "steel", 0.005)      # 往上走的电线管
		var dx := hw - 1.75
		_put(Vector3(dx, 0, back + 0.03), 0.0)
		part(Vector3(1.04, 2.16, 0.04), Vector3(0, 1.08, 0), "storefront_frame", 0.005)
		part(Vector3(0.92, 2.08, 0.05), Vector3(0, 1.04, 0.005), "shop_door", 0.01)
		part(Vector3(0.75, 0.05, 0.05), Vector3(0, 1.0, 0.05), "chrome", 0.012)      # 推杆
		part(Vector3(0.36, 0.12, 0.006), Vector3(0, 1.62, 0.033), "porcelain", 0.002)
		_tag("EMPLOYEES ONLY", _g_local(Vector3(dx, 1.62, back + 0.07)), 18, Color(0.08, 0.08, 0.09), 0.0)
		_put(Vector3(dx, 0, back + 0.05), 0.0)
		part(Vector3(0.3, 0.15, 0.05), Vector3(0, 2.35, 0), "porcelain", 0.01)
		_tag("EXIT", _g_local(Vector3(dx, 2.35, back + 0.08)), 34, Color(0.95, 0.1, 0.07), 0.0)
	if not kind in ["grocery", "pharmacy", "hardware", "outfitters", "parts", "exchange", "arms"]:
		return
	# 监控球机：门对角的天花板角落；凸面镜：后墙另一角，斜着朝向店里
	_put(Vector3(-outer * (hw - 0.4), 0, -0.8), 0.0)
	cyl(0.1, 0.1, 0.03, Vector3(0, CEIL - 0.015, 0), "porcelain", 16)
	cyl(0.085, 0.06, 0.08, Vector3(0, CEIL - 0.07, 0), "glass_dark", 16)
	_put(Vector3(-outer * (hw - 0.35), 0, back + 0.35), outer * PI * 0.25)
	part(Vector3(0.03, 0.03, 0.3), Vector3(0, 2.75, -0.15), "steel", 0.005)
	cyl(0.3, 0.3, 0.03, Vector3(0, 2.75, 0.0), "plastic_black", 24, Vector3(PI * 0.5, 0, 0))
	cyl(0.28, 0.24, 0.05, Vector3(0, 2.75, 0.03), "chrome", 24, Vector3(PI * 0.5, 0, 0))
	if not kind in ["grocery", "pharmacy", "outfitters"]:
		return
	# 门口防盗门禁：一对白色立柱，底座灰色
	for s in [-1.0, 1.0]:
		_put(Vector3(door_x + s * (dw * 0.5 + 0.12), 0, -0.95), 0.0)
		part(Vector3(0.1, 0.05, 0.62), Vector3(0, 0.025, 0), "steel", 0.01)
		part(Vector3(0.05, 1.45, 0.56), Vector3(0, 0.77, 0), "trim_white", 0.02)
		part(Vector3(0.055, 0.04, 0.5), Vector3(0, 1.3, 0), "glass_dark", 0.005)
		collide(Vector3(0.1, 1.5, 0.62), Vector3(0, 0.75, 0))
	# 购物篮：门内侧摞着一叠红色塑料篮
	var bx := clampf(door_x - outer * (dw * 0.5 + 0.55), -hw + 0.35, hw - 0.35)
	_put(Vector3(bx, 0, -0.55), _rng.randf_range(-0.2, 0.2))
	part(Vector3(0.42, 0.06, 0.32), Vector3(0, 0.03, 0), "plastic_black", 0.01)
	var stack := _rng.randi_range(3, 8)
	for k in stack:
		part(Vector3(0.46, 0.05, 0.34), Vector3(0, 0.09 + k * 0.045, 0), "booth_red", 0.012)
	part(Vector3(0.36, 0.2, 0.32), Vector3(0, 0.09 + stack * 0.045 - 0.12, 0), "booth_red", 0.03)
	for s in [-1.0, 1.0]:
		part(Vector3(0.015, 0.015, 0.3), Vector3(s * 0.12, 0.2 + stack * 0.045, 0), "chrome", 0.0, Vector3(0, 0, s * 0.6))
	collide(Vector3(0.46, 0.2 + stack * 0.045, 0.34), Vector3(0, 0.1 + stack * 0.0225, 0))
	if kind != "grocery":
		return
	# 冰柜（芝加哥街角店门口那种白色 ICE 冷柜）靠门这侧的墙；ATM 在另一侧墙
	_put(Vector3(outer * (hw - 0.42), 0, -1.9), -outer * PI * 0.5)
	part(Vector3(1.25, 1.25, 0.72), Vector3(0, 0.66, 0), "porcelain", 0.03)
	part(Vector3(1.2, 0.04, 0.02), Vector3(0, 1.0, 0.37), "plastic_black", 0.0)
	part(Vector3(0.36, 0.05, 0.04), Vector3(-0.3, 1.2, 0.38), "chrome", 0.01)
	part(Vector3(0.36, 0.05, 0.04), Vector3(0.3, 1.2, 0.38), "chrome", 0.01)
	part(Vector3(1.24, 0.06, 0.7), Vector3(0, 0.03, 0), "plastic_black", 0.005)
	collide(Vector3(1.25, 1.3, 0.72), Vector3(0, 0.65, 0))
	_tag("ICE", _g_local(Vector3(outer * (hw - 0.42 - 0.37), 0.62, -1.9)), 120, Color(0.1, 0.35, 0.75), -outer * PI * 0.5)
	_put(Vector3(-outer * (hw - 0.4), 0, -2.0), outer * PI * 0.5)
	part(Vector3(0.62, 1.55, 0.6), Vector3(0, 0.78, 0), "trim_cream", 0.03)
	part(Vector3(0.5, 0.42, 0.25), Vector3(0, 1.25, 0.32), "plastic_black", 0.02, Vector3(-0.35, 0, 0))
	part(Vector3(0.3, 0.22, 0.01), Vector3(0, 1.3, 0.42), "glass_dark", 0.004, Vector3(-0.35, 0, 0))
	part(Vector3(0.42, 0.18, 0.2), Vector3(0, 0.98, 0.36), "plastic_black", 0.02)
	part(Vector3(0.62, 0.2, 0.62), Vector3(0, 1.66, 0), "sign_blue", 0.02)
	collide(Vector3(0.62, 1.76, 0.6), Vector3(0, 0.88, 0))
	_tag("ATM", _g_local(Vector3(-outer * (hw - 0.4 - 0.315), 1.66, -2.0)), 60, Color(0.97, 0.97, 0.97), outer * PI * 0.5)


## 楼本地坐标原样返回（_tag 用楼本地坐标，这里只是让调用处读起来清楚）
func _g_local(lp: Vector3) -> Vector3:
	return lp


func _department(words:String,at:Vector3):
	_b(Vector3(3.65,0.44,0.085),at,"sign_green")
	for s in [-1,1]:
		var length:=CEIL-at.y-0.22
		_b(Vector3(0.023,length,0.023),at+Vector3(s*1.51,0.22+length/2,0),"steel")
	var tag:=Label3D.new()
	tag.font=Fonts.get_font("transit")
	tag.text=words
	tag.font_size=52
	tag.pixel_size=0.0038
	tag.outline_size=0
	tag.position=at+Vector3(0,0,0.049)
	_bld.add_child(tag)

## 双面超市货架，长度沿本地 X。tipped = 被推倒了
func gondola(ln: float, h: float, tipped: bool, goods := "goods", cats: Array = []) -> void:
	if cats.is_empty():
		cats = ["hardware"] if goods == "hardware_goods" else ["chips", "cereal", "cans"]
	var holder := Node3D.new()
	_root.add_child(holder)
	if tipped:
		holder.rotation.x = 1.35
		holder.position = Vector3(0, 0.25, 0.1)
	var saved := _root
	_root = holder
	part(Vector3(ln, 0.12, 0.9), Vector3(0, 0.06, 0), "shelf_metal", 0.01)
	part(Vector3(ln, h, 0.05), Vector3(0, h * 0.5, 0), "shelf_metal", 0.01)
	for s in [-1.0, 1.0]:
		var sz: float = s
		part(Vector3(0.05, h, 0.9), Vector3(sz * ln * 0.5, h * 0.5, 0), "shelf_metal", 0.01)
	var levels := 4
	for l in levels:
		var y := 0.2 + l * (h - 0.25) / levels
		for side in [-1.0, 1.0]:
			var sd: float = side
			part(Vector3(ln - 0.06, 0.025, 0.4), Vector3(0, y, sd * 0.24), "shelf_metal", 0.005)
			part(Vector3(ln - 0.055, 0.045, 0.015), Vector3(0, y - 0.008, sd * 0.444), "storefront_frame", 0.003)
			for label in 4:
				part(Vector3(0.13, 0.034, 0.009), Vector3(ln * (label - 1.5) / 4, y - 0.008, sd * 0.455), "porcelain", 0.002)
			_stock(-ln * 0.5 + 0.06, ln * 0.5 - 0.06, y + 0.0125, sd * 0.44, 0.4, (h - 0.25) / levels - 0.03, sd, cats)
	if not tipped:
		# 面朝横向通道的端架，留出转弯空间。
		for level in 3:
			var h0:=0.24+0.36*level
			part(Vector3(0.32,0.042,0.88),Vector3(-ln/2-0.18,h0,0),"shelf_metal")
			part(Vector3(0.022,0.058,0.88),Vector3(-ln/2-0.346,h0,0),"sign_green")
			for k in 4:
				var good:=Products.pick(cats[0],_rng)
				if Products.size_of(good[0],good[1]).y<=0.33:
					_item(good[0],good[1],Vector3(-ln/2-0.19,h0+0.023,-0.31+k*0.205),-PI/2)
		_stock_envelope(Vector3(0.34,1.07,0.88),Vector3(-ln/2-0.18,0.54,0))
	collide(Vector3(ln,h,.045),Vector3(0,h*.5,0))
	_root = saved
	if tipped:
		_stock_envelope(Vector3(ln, 0.9, 1.6), Vector3(0, 0.45, 0.6))
	else:
		_stock_envelope(Vector3(ln, h, 0.9), Vector3(0, h * 0.5, 0))


## 靠墙的单面货架，长度沿本地 X，背靠本地 -Z
func wall_shelf(ln: float, h: float, goods: String, cats: Array = []) -> void:
	if cats.is_empty():
		cats = ["pharmacy"] if goods == "white_box" else (["hardware"] if goods == "hardware_goods" else ["cans", "jars"])
	part(Vector3(ln, h, 0.04), Vector3(0, h * 0.5, -0.2), "shelf_metal", 0.01)
	for l in 5:
		var y := 0.15 + l * (h - 0.2) / 5.0
		part(Vector3(ln, 0.025, 0.4), Vector3(0, y, 0), "shelf_metal", 0.005)
		_stock(-ln * 0.5 + 0.05, ln * 0.5 - 0.05, y + 0.0125, 0.2, 0.38, (h - 0.2) / 5.0 - 0.03, 1.0, cats, 0.5)
	_stock_envelope(Vector3(ln, h, 0.45), Vector3(0, h * 0.5, -0.05))
	collide(Vector3(ln,h,0.04),Vector3(0,h*.5,-.2))


## 后墙一排带玻璃门的冷柜（断电了，有几扇门开着）
func cooler_wall(ln: float) -> void:
	var n := int(ln / 0.8)
	var h := 2.1
	part(Vector3(ln, 0.25, 0.8), Vector3(0, 0.125, 0), "cooler_frame", 0.01)
	part(Vector3(ln, 0.35, 0.8), Vector3(0, h + 0.175, 0), "cooler_frame", 0.01)
	part(Vector3(ln, h, 0.05), Vector3(0, h * 0.5, -0.38), "cooler_frame", 0.01)
	for k in n:
		var x := -ln * 0.5 + (k + 0.5) * ln / n
		part(Vector3(0.05, h - 0.25, 0.8), Vector3(x - ln / n * 0.5, h * 0.5 + 0.1, 0), "cooler_frame", 0.005)
		for l in 4:
			var y := 0.4 + l * 0.42
			part(Vector3(ln / n - 0.06, 0.02, 0.6), Vector3(x, y, -0.05), "shelf_metal", 0.004)
			_stock(x - (ln / n - 0.08) * 0.5, x + (ln / n - 0.08) * 0.5, y + 0.01, 0.24, 0.58, 0.39, 1.0, [["water", "soda"], ["soda"], ["dairy"], ["water"]][l], 0.5)
		var open := _rng.randf() < 0.3
		var door := part(Vector3(ln / n - 0.04, h - 0.3, 0.03), Vector3(x, h * 0.5 + 0.12, 0.41), "glass", 0.004)
		if open:
			door.position = Vector3(x - ln / n * 0.25, h * 0.5 + 0.12, 0.7)
			door.rotation.y = -1.2
	_stock_envelope(Vector3(ln, h + 0.35, 0.8), Vector3(0, (h + 0.35) * 0.5, 0))


func checkout() -> void:
	part(Vector3(2.2, 0.9, 0.7), Vector3(0, 0.45, 0), "formica", 0.02)
	part(Vector3(2.3, 0.04, 0.8), Vector3(0, 0.92, 0), "counter_top", 0.01)
	part(Vector3(1.4, 0.03, 0.45), Vector3(-0.3, 0.95, 0), "plastic_black", 0.005)   # 传送带
	part(Vector3(0.4, 0.22, 0.35), Vector3(0.75, 1.06, -0.1), "appliance_dark", 0.02)  # 收银机
	part(Vector3(0.38, 0.03, 0.3), Vector3(0.75, 0.97, 0.22), "appliance_dark", 0.01, Vector3(0, 0, 0.0))  # 钱箱拉开了
	part(Vector3(0.5, 1.3, 0.04), Vector3(-1.2, 0.65, 0.37), "shelf_metal", 0.01)       # 糖果架
	for l in 4:
		part(Vector3(0.5, 0.015, 0.26), Vector3(-1.2, 0.3 + l * 0.27, 0.52), "shelf_metal", 0.004, Vector3(-0.2, 0, 0))
		_stock(-1.44, -0.96, 0.31 + l * 0.27, 0.64, 0.22, 0.2, 1.0, ["candy"], 0.4)
	collide(Vector3(2.3, 1.0, 0.8), Vector3(0, 0.5, 0))


func pharmacy_counter(ln: float) -> void:
	part(Vector3(ln, 1.0, 0.7), Vector3(0, 0.5, 0), "formica", 0.02)
	part(Vector3(ln + 0.1, 0.04, 0.8), Vector3(0, 1.02, 0), "counter_top", 0.01)
	collide(Vector3(ln, 1.05, 0.8), Vector3(0, 0.52, 0))
	# 后面一排药架
	var saved := _root
	var lbl := Label3D.new()
	lbl.font = Fonts.get_font("transit")
	lbl.text = "PHARMACY"
	lbl.font_size = 72
	lbl.pixel_size = 0.004
	lbl.modulate = Color(0.75, 0.15, 0.12)
	lbl.outline_size = 0
	lbl.position = Vector3(0, 3.0, -1.85)
	_root.add_child(lbl)
	var r2 := Node3D.new()
	r2.position = Vector3(0, 0, -1.65)
	_root.add_child(r2)
	_root = r2
	wall_shelf(ln, 2.2, "white_box")
	_root = saved


func booth() -> void:
	## 卡座：本地 X 朝墙外（卡座沿墙），两条长椅夹一张桌子
	part(Vector3(0.75, 0.05, 0.75), Vector3(0.05, 0.74, 0), "formica", 0.01)
	cyl(0.04, 0.05, 0.72, Vector3(0.05, 0.36, 0), "chrome", 8)
	for s in [-1.0, 1.0]:
		var sz: float = s
		part(Vector3(0.9, 0.45, 0.5), Vector3(0, 0.225, sz * 0.62), "booth_red", 0.04)
		part(Vector3(0.9, 0.75, 0.16), Vector3(0, 0.72, sz * 0.82), "booth_red", 0.05)
		part(Vector3(0.92, 0.03, 0.18), Vector3(0, 1.1, sz * 0.82), "chrome", 0.01)          # 靠背顶的镀铬压条
		part(Vector3(0.92, 0.03, 0.5), Vector3(0, 0.03, sz * 0.62), "chrome", 0.008)          # 踢脚
	part(Vector3(0.76, 0.012, 0.76), Vector3(0.05, 0.772, 0), "chrome", 0.004)              # 桌边包边
	part(Vector3(0.5, 0.03, 0.5), Vector3(0.05, 0.015, 0), "chrome", 0.01)                   # 桌脚底盘
	# 桌上靠墙一头：纸巾盒、番茄酱和芥末挤压瓶、盐和胡椒、糖罐；有的桌上还剩杯子
	var ty := 0.778
	part(Vector3(0.09, 0.12, 0.07), Vector3(0.3, ty + 0.06, 0.0), "chrome", 0.008)
	part(Vector3(0.07, 0.006, 0.055), Vector3(0.3, ty + 0.12, 0.0), "white_box_4", 0.0)
	_item("squeeze", 0, Vector3(0.32, ty, 0.11))
	_item("squeeze", 1, Vector3(0.28, ty, 0.17))
	_item("shaker", 0, Vector3(0.33, ty, -0.1))
	_item("shaker", 1, Vector3(0.29, ty, -0.15))
	_item("sugar", 0, Vector3(0.22, ty, -0.22))
	if _rng.randf() < 0.5:
		_item("mug", 0, Vector3(_rng.randf_range(-0.15, 0.1), ty, _rng.randf_range(-0.25, 0.25)), _rng.randf() * TAU)
	collide(Vector3(0.9, 1.1, 1.8), Vector3(0, 0.55, 0))


func diner_counter(ln: float) -> void:
	part(Vector3(0.7, 1.0, ln), Vector3(0, 0.5, 0), "formica", 0.02)
	part(Vector3(0.85, 0.05, ln + 0.1), Vector3(-0.05, 1.03, 0), "counter_top", 0.01)
	part(Vector3(0.05, 0.12, ln), Vector3(-0.36, 0.1, 0), "chrome", 0.01)
	part(Vector3(0.86, 0.02, ln + 0.11), Vector3(-0.05, 1.065, 0), "chrome", 0.004)   # 台面镀铬包边
	part(Vector3(0.04, 0.9, ln), Vector3(-0.355, 0.55, 0), "booth_red", 0.01)          # 客人那面贴红色人造革
	for k in 3:
		cyl(0.12, 0.1, 0.03, Vector3(0, 1.07, -2.0 + k * 1.6), "porcelain", 10)
	# 玻璃罩蛋糕架（派早就没了，只剩个盘子）
	cyl(0.02, 0.05, 0.12, Vector3(0.05, 1.12, 1.6), "chrome", 10)
	cyl(0.16, 0.16, 0.012, Vector3(0.05, 1.185, 1.6), "porcelain", 14)
	cyl(0.02, 0.15, 0.22, Vector3(0.05, 1.3, 1.6), "glass", 14)
	cyl(0.015, 0.015, 0.03, Vector3(0.05, 1.425, 1.6), "chrome", 8)
	# 收银机、纸巾盒、杯子、糖罐
	part(Vector3(0.34, 0.2, 0.32), Vector3(0.05, 1.16, -ln * 0.5 + 0.35), "appliance_dark", 0.02)
	part(Vector3(0.3, 0.08, 0.12), Vector3(0.05, 1.3, -ln * 0.5 + 0.28), "appliance_dark", 0.01, Vector3(0.5, 0, 0))
	for k in 4:
		var z := -ln * 0.5 + 1.2 + k * 1.4
		part(Vector3(0.07, 0.12, 0.09), Vector3(-0.15, 1.12, z), "chrome", 0.008)
		_item("sugar", 0, Vector3(-0.15, 1.055, z + 0.15))
		if _rng.randf() < 0.6:
			_item("mug", 0, Vector3(-0.25, 1.055, z + 0.5), _rng.randf() * TAU)
	collide(Vector3(0.85, 1.06, ln), Vector3(0, 0.53, 0))


## 挂工具的洞洞板墙，长度沿本地 X，背靠本地 -Z
func pegboard(ln: float) -> void:
	part(Vector3(ln, 2.2, 0.03), Vector3(0, 1.4, 0), "pegboard", 0.005)
	for i in int(ln / 0.25):
		if _rng.randf() < 0.45:
			var x := -ln * 0.5 + 0.15 + i * 0.25
			var y := _rng.randf_range(0.6, 2.2)
			cyl(0.006, 0.006, 0.12, Vector3(x, y + 0.08, 0.06), "steel", 4, Vector3(PI * 0.5, 0, 0))
			var tool := _rng.randi_range(0, 2)
			if tool == 0:
				var handle:=part(Vector3(0.04, 0.3, 0.03), Vector3(x, y - 0.1, 0.080), "tool_handle", 0.008)
				var head:=part(Vector3(0.12, 0.05, 0.03), Vector3(x, y + 0.05, 0.080), "steel", 0.008)
				var tool_mesh:=ArrayMesh.new()
				for piece in [handle,head]:
					var tool_surface:=SurfaceTool.new()
					tool_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
					tool_surface.set_material(piece.material_override)
					tool_surface.append_from(piece.mesh,0,handle.transform.affine_inverse()*piece.transform)
					tool_surface.commit(tool_mesh)
				handle.mesh=tool_mesh
				handle.material_override=null
				head.free()
				_small_loot(handle,"hammer")
			elif tool == 1:
				_small_loot(part(Vector3(0.08, 0.14, 0.04), Vector3(x, y - 0.05, 0.073), "hardware_goods_%d" % _rng.randi_range(0, 5), 0.008),"fasteners")
			else:
				_small_loot(cyl(0.07, 0.07, 0.02, Vector3(x, y - 0.05, 0.084), "plastic_black", 10, Vector3(PI * 0.5, 0, 0)),"seal")
	collide(Vector3(ln, 2.2, 0.1), Vector3(0, 1.4, 0))


func clothes_rack() -> void:
	part(Vector3(0.6, 0.04, 0.6), Vector3(0, 0.02, 0), "chrome", 0.01)
	cyl(0.015, 0.015, 1.5, Vector3(0, 0.75, 0), "chrome", 6)
	cyl(0.012, 0.012, 1.4, Vector3(0, 1.45, 0), "chrome", 6, Vector3(0, 0, PI * 0.5))
	var n := _rng.randi_range(2, 7)   # 大部分衣服被拿走了
	for k in n:
		var x := -0.6 + k * 0.18
		_small_loot(lump(Vector3(0.12, 0.8, 0.5), Vector3(x, 1.05, 0), "jacket_%d" % _rng.randi_range(0, 3), Vector3.ZERO, 6),"jacket")
	collide(Vector3(1.4, 1.5, 0.6), Vector3(0, 0.75, 0))


func paint_stack() -> void:
	## 木托盘上码着的一加仑油漆桶（3×3 一层，上面一层不满），旁边滚落一桶
	part(Vector3(0.62, 0.11, 0.62), Vector3(0, 0.055, 0), "pallet", 0.004)
	for k in 3:
		part(Vector3(0.62, 0.02, 0.1), Vector3(0, 0.12, -0.26 + k * 0.26), "pallet", 0.003)
	var d := 54 + _rng.randi_range(0, 3)
	for layer in 2:
		for k in 9:
			if layer == 1 and _rng.randf() < 0.55:
				continue
			if layer == 0 and _rng.randf() < 0.12:
				continue
			_item("paint", d, Vector3((k % 3 - 1) * 0.19, 0.13 + layer * 0.21, (k / 3 - 1) * 0.19), _rng.randf_range(-0.4, 0.4))
	if _rng.randf() < 0.5:
		var it := _item("paint", d, Vector3(0.55, 0.086, 0.3), 0.0)
		it.rotation = Vector3(0.0, 0.6, PI * 0.5)
		it.position = Vector3(0.62, 0.086, 0.3)
	collide(Vector3(0.62, 0.55, 0.62), Vector3(0, 0.27, 0))


func plain_counter(ln: float) -> void:
	part(Vector3(ln, 1.0, 0.65), Vector3(0, 0.5, 0), "wood", 0.02)
	part(Vector3(ln + 0.1, 0.04, 0.75), Vector3(0, 1.02, 0), "counter_top", 0.01)
	part(Vector3(0.4, 0.22, 0.35), Vector3(ln * 0.3, 1.15, 0), "appliance_dark", 0.02)
	collide(Vector3(ln, 1.05, 0.75), Vector3(0, 0.52, 0))


## 柜台 + 上面的防弹玻璃隔断，长度沿本地 X
func glass_counter(ln: float) -> void:
	part(Vector3(ln, 1.05, 0.6), Vector3(0, 0.525, 0), "formica", 0.02)
	part(Vector3(ln, 0.04, 0.7), Vector3(0, 1.07, 0), "counter_top", 0.01)
	part(Vector3(ln, 1.5, 0.03), Vector3(0, 1.85, -0.1), "glass", 0.004)
	part(Vector3(ln, 0.12, 0.12), Vector3(0, 2.65, -0.1), "storefront_frame", 0.01)
	for k in int(ln / 1.4) + 1:
		part(Vector3(0.06, 1.5, 0.08), Vector3(-ln * 0.5 + k * 1.4, 1.85, -0.1), "storefront_frame", 0.008)
	collide(Vector3(ln, 2.7, 0.7), Vector3(0, 1.35, 0))


## 空了的墙架（东西早被拿光了）
func empty_racks(ln: float) -> void:
	part(Vector3(ln, 2.0, 0.05), Vector3(0, 1.5, 0), "pegboard", 0.005)
	for k in int(ln / 0.35):
		part(Vector3(0.04, 0.06, 0.12), Vector3(-ln * 0.5 + 0.2 + k * 0.35, 1.2, 0.08), "wood_dark", 0.006)
		part(Vector3(0.04, 0.06, 0.12), Vector3(-ln * 0.5 + 0.2 + k * 0.35, 2.1, 0.08), "wood_dark", 0.006)


## 地上散落的东西：倒下的纸箱、商品、罐头
func _floor_litter(w: float, n: int, goods := "goods") -> void:
	for i in n:
		var lp := Vector3(_rng.randf_range(-w * 0.5 + 0.6, w * 0.5 - 0.6), 0, _rng.randf_range(-DEPTH + 1.0, -1.0))
		_put(lp + Vector3.UP * 0.05, _rng.randf() * TAU)
		var r := _rng.randf()
		if r < 0.35:
			var s := Vector3(_rng.randf_range(0.3, 0.55), _rng.randf_range(0.2, 0.4), _rng.randf_range(0.3, 0.5))
			box_open(s, Vector3.ZERO, 0.0, _rng.randf() < 0.4)
		else:
			# 掉在地上的商品：躺倒的瓶子罐头、扁平的薯片袋和纸盒
			var cats := ["pharmacy"] if goods == "white_box" else (["hardware"] if goods == "hardware_goods" else ["water", "soda", "chips", "cereal", "cans", "household", "candy"])
			var pk := Products.pick(cats[_rng.randi() % cats.size()], _rng)
			var sz := Products.size_of(pk[0], pk[1])
			var item := _item(pk[0], pk[1], Vector3.ZERO, 0.0)
			if sz.z < sz.y * 0.5:
				item.rotation.x = -PI * 0.5     # 扁的（袋子、盒子）正面朝上平躺
				item.position = Vector3(0, sz.z * 0.5, sz.y * 0.5)
			else:
				item.rotation.z = PI * 0.5      # 圆的侧躺
				item.position = Vector3(sz.y * 0.5, sz.x * 0.5, 0)


		if r >= 0.35:
			var piece := _root.get_child(0) as MeshInstance3D
			var box := piece.get_aabb()
			Loose.attach(piece, box.size, box.get_center(), 0.3)


## 自助洗衣店的商用洗衣机：0.9 宽、台座加高，大圆舷窗门，上面一排投币盒
func _coin_washer(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.9, 0.3, 0.85), Vector3(0, 0.15, 0), "steel_dark", 0.02)        # 台座
	part(Vector3(0.88, 1.05, 0.82), Vector3(0, 0.83, 0), "appliance", 0.04)
	part(Vector3(0.86, 0.2, 0.05), Vector3(0, 1.25, 0.41), "steel", 0.01)          # 投币面板
	for k in 3:
		part(Vector3(0.08, 0.1, 0.02), Vector3(-0.25 + k * 0.12, 1.25, 0.445), "chrome", 0.005)
	part(Vector3(0.14, 0.06, 0.02), Vector3(0.28, 1.25, 0.445), "glass_dark", 0.005)
	cyl(0.33, 0.33, 0.05, Vector3(0, 0.78, 0.42), "chrome", 20, Vector3(PI * 0.5, 0, 0))
	cyl(0.27, 0.27, 0.06, Vector3(0, 0.78, 0.43), "glass_dark", 20, Vector3(PI * 0.5, 0, 0))
	part(Vector3(0.05, 0.16, 0.04), Vector3(0.3, 0.78, 0.46), "chrome", 0.01)      # 门把
	if _rng.randf() < 0.3:
		# 门被撬开了
		cyl(0.33, 0.33, 0.05, Vector3(0.36, 0.78, 0.7), "chrome", 20, Vector3(PI * 0.5, 0, 1.2))
	collide(Vector3(0.9, 1.4, 0.85), Vector3(0, 0.7, 0))


## 两层叠放的投币烘干机：上下各一个大圆门，总高快到 1.9 米
func _stack_dryer(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	part(Vector3(0.88, 1.9, 0.85), Vector3(0, 0.95, 0), "appliance", 0.04)
	part(Vector3(0.9, 0.04, 0.86), Vector3(0, 0.96, 0), "steel", 0.01)              # 上下两台的分缝
	for y in [0.5, 1.42]:
		var yy: float = y
		cyl(0.3, 0.3, 0.05, Vector3(0, yy, 0.43), "chrome", 20, Vector3(PI * 0.5, 0, 0))
		cyl(0.25, 0.25, 0.06, Vector3(0, yy, 0.44), "glass_dark", 20, Vector3(PI * 0.5, 0, 0))
		part(Vector3(0.2, 0.08, 0.02), Vector3(0.28, yy + 0.33, 0.43), "steel", 0.005)
	collide(Vector3(0.88, 1.9, 0.85), Vector3(0, 0.95, 0))


# ================================================================ 商品



## 一层货架上货：沿本地 X 从 x0 到 x1，层板面高 y，前沿在 zf，正面朝 face（+1 = +Z），可用深度 depth、净高 max_h。
## 像真的超市一样一种商品连续摆几个排面、前后两排；被抢过的地方整段空掉，剩下的也缺三缺四、有的歪了倒了。
func _stock(x0: float, x1: float, y: float, zf: float, depth: float, max_h: float, face: float, cats: Array, loot := 0.45) -> void:
	var x := x0
	var yaw := 0.0 if face > 0 else PI
	while x < x1 - 0.04:
		var pk: Array = Products.pick(cats[_rng.randi() % cats.size()], _rng)
		var sz: Vector3 = Products.size_of(pk[0], pk[1])
		if sz.y > max_h or sz.x > x1 - x0:
			pk = Products.pick(cats[0], _rng)
			sz = Products.size_of(pk[0], pk[1])
			if sz.y > max_h:
				x += 0.12
				continue
		if x + sz.x > x1:
			break
		var empty := _rng.randf() < loot
		var rows := clampi(int(depth / (sz.z + 0.012)), 1, 2)
		for k in _rng.randi_range(2, 7):
			if x + sz.x > x1:
				break
			if not empty:
				for rw in rows:
					if _rng.randf() < (0.25 if rw == 0 else 0.1):
						continue          # 前排先被拿走
					var cx := x + sz.x * 0.5 + _rng.randf_range(-0.004, 0.004)
					var cz := zf - face * (sz.z * 0.5 + 0.012 + rw * (sz.z + 0.012))
					var it := _item(pk[0], pk[1], Vector3(cx, y, cz), yaw + _rng.randf_range(-0.07, 0.07))
					if rw == 0 and _rng.randf() < 0.05 and sz.y < depth:
						# 倒下的：朝后仰躺在层板上
						it.rotation = Vector3(-PI * 0.5, yaw, 0.0)
						it.position = Vector3(cx, y + sz.z * 0.5, zf - face * 0.01)
						if face < 0:
							it.rotation = Vector3(PI * 0.5, 0.0, 0.0)
							it.position = Vector3(cx, y + sz.z * 0.5, zf - face * 0.01)
			x += sz.x + 0.008


## 老式白底字母菜单板（餐馆后墙）
func _diner_menu(lp: Vector3) -> void:
	_put(lp, 0.0)
	part(Vector3(3.2, 1.0, 0.05), Vector3(0, 2.75, 0.025), "plastic_black", 0.01)
	part(Vector3(3.1, 0.9, 0.01), Vector3(0, 2.75, 0.055), "white_box_4", 0.0)
	var cols := [["BREAKFAST", "2 EGGS ANY STYLE  1.95", "PANCAKES (3)  1.75", "HASH BROWNS  .85", "COFFEE  .45"],
		["LUNCH", "CHEESEBURGER  2.95", "CHILI MAC  2.50", "TUNA MELT  2.75", "SLICE OF PIE  1.25"]]
	for c in 2:
		var l := Label3D.new()
		l.font = Fonts.get_font("menu")
		l.text = "\n".join(cols[c])
		l.font_size = 40
		l.pixel_size = 0.0025
		l.modulate = Color(0.08, 0.08, 0.08)
		l.outline_size = 0
		l.line_spacing = 2
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.position = Vector3(-1.48 + c * 1.5, 2.75, 0.062)
		l.width = 520
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.offset = Vector2(260, 0)
		_root.add_child(l)


## 吊扇：吸顶座、短杆、电机壳、五片木叶片
func _ceiling_fan(lp: Vector3) -> void:
	cyl(0.06, 0.06, 0.05, lp + Vector3(0, -0.025, 0), "porcelain", 10)
	cyl(0.012, 0.012, 0.35, lp + Vector3(0, -0.2, 0), "porcelain", 6)
	cyl(0.1, 0.12, 0.12, lp + Vector3(0, -0.42, 0), "porcelain", 12)
	for k in 5:
		var a := TAU * k / 5.0 + 0.3
		part(Vector3(0.55, 0.01, 0.13), lp + Vector3(cos(a) * 0.38, -0.46, sin(a) * 0.38), "wood_dark", 0.0, Vector3(0.06, -a, 0))


## 洗衣店的铁丝篮推车：四个脚轮、铁丝篮、上面挂衣杆
func _laundry_cart(pos: Vector3, yaw: float) -> void:
	begin(pos, yaw)
	for sx in [-0.3, 0.3]:
		for sz in [-0.22, 0.22]:
			part(Vector3(0.02, 0.85, 0.02), Vector3(sx, 0.48, sz), "chrome", 0.0)
			cyl(0.03, 0.03, 0.025, Vector3(sx, 0.035, sz), "plastic_black", 8, Vector3(0, 0, PI * 0.5))
	for k in 4:
		var y := 0.5 + k * 0.1
		part(Vector3(0.62, 0.008, 0.008), Vector3(0, y, 0.22), "chrome", 0.0)
		part(Vector3(0.62, 0.008, 0.008), Vector3(0, y, -0.22), "chrome", 0.0)
		part(Vector3(0.008, 0.008, 0.45), Vector3(0.3, y, 0), "chrome", 0.0)
		part(Vector3(0.008, 0.008, 0.45), Vector3(-0.3, y, 0), "chrome", 0.0)
	for k in 7:
		part(Vector3(0.008, 0.008, 0.45), Vector3(-0.27 + k * 0.09, 0.5, 0), "chrome", 0.0)
	part(Vector3(0.62, 0.015, 0.015), Vector3(0, 1.62, 0), "chrome", 0.0)
	for sx in [-0.3, 0.3]:
		part(Vector3(0.015, 0.7, 0.015), Vector3(sx, 1.27, 0), "chrome", 0.0)
	if _rng.randf() < 0.6:
		lump(Vector3(0.5, 0.18, 0.38), Vector3(0, 0.6, 0), "curtain_%d" % _rng.randi_range(0, 2), Vector3.ZERO, 6)
	collide(Vector3(0.65, 0.95, 0.5), Vector3(0, 0.48, 0))


## 洗衣店等候区的硬塑料椅（一体成型的壳 + 镀铬腿）
func _plastic_chair() -> void:
	part(Vector3(0.44, 0.04, 0.42), Vector3(0, 0.45, 0.02), "stripe_orange", 0.015)
	part(Vector3(0.44, 0.4, 0.04), Vector3(0, 0.68, -0.18), "stripe_orange", 0.015, Vector3(-0.12, 0, 0))
	for sx in [-0.19, 0.19]:
		for sz in [-0.16, 0.18]:
			part(Vector3(0.018, 0.45, 0.018), Vector3(sx, 0.225, sz), "chrome", 0.0)
	collide(Vector3(0.45, 0.9, 0.45), Vector3(0, 0.45, 0))
