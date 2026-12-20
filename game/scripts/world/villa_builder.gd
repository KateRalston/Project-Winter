extends Node3D
## 主角的双层别墅（八十年代美国郊区风格），外观和室内都用代码生成。
## 户型按 v0.2 接手单里用户认可的草图来做。
##
## 本地坐标：x = 进深（0 是朝街的正面，15 是后墙），z = 宽度方向（0 到 20），y 向上。
## 节点本身放在街区里，正面朝向住宅街（世界 -X 方向）。
##
## 一楼：车库（停皮卡）、洗衣间、卫生间、走道、书房、门厅（楼梯）、家庭厅、客厅、厨房、餐厅。
## 二楼：储藏室（车库楼上）、卫生间、主卧、主卫、次卧、客卧、走廊、楼梯井。

signal indoor_changed(is_indoor: bool)

const Door := preload("res://scripts/world/door.gd")
const Assets := preload("res://scripts/world/asset_lib.gd")
const Kit := preload("res://scripts/world/furniture_kit.gd")

const DEPTH := 15.0
const WIDTH := 20.0
const F1_H := 3.0          # 一楼层高（楼板底）
const SLAB := 0.2          # 楼板厚度
const F2_Y := 3.2          # 二楼地面
const F2_H := 2.8          # 二楼墙高
const ROOF_Y := 6.15       # 二楼天花板顶

const DOOR_TOP := 2.12

const DEPOT_WINDOW := [10.5, 1.2, 1.0, 2.0]
var player_spawn := Transform3D.IDENTITY
var doors: Array = []

var _mats := {}
var kit: RefCounted   # 低模家具生成器（furniture_kit.gd）


func build() -> void:
	kit = Kit.new(self, _mat)
	_floors()
	_exterior_walls()
	_interior_walls()
	_stairs()
	_roof()
	_doors()
	_furniture_f1()
	_furniture_f2()
	preload("res://scripts/world/villa_supplies.gd").new(self, _mat).build(F2_Y, DEPOT_WINDOW)
	_lights()
	_porch()
	_indoor_area()
	# 出生点：门前小路上，面朝大门
	player_spawn = global_transform * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-3.2, 0.05, 12.3))


# ================================================================ 楼板

func _floors() -> void:
	# 一楼地面饰面（地面碰撞由街区的大地面负责）
	var f1 := [
		[0, 3, 0, 6.2, "floor_tile"], [3, 6, 0, 6.2, "floor_tile"], [6, 15, 0, 6.2, "floor_concrete"],
		[0, 5, 6.2, 7.4, "floor_wood"], [0, 5, 7.4, 11, "floor_wood"], [0, 5, 11, 15.2, "floor_tile_dark"],
		[5, 10, 6.2, 15.2, "floor_wood"], [0, 10, 15.2, 20, "floor_wood"],
		[10, 15, 6.2, 13.1, "floor_tile"], [10, 15, 13.1, 20, "floor_wood"],
	]
	for r in f1:
		_box(Vector3(r[1] - r[0], 0.03, r[3] - r[2]), Vector3((r[0] + r[1]) * 0.5, 0.015, (r[2] + r[3]) * 0.5), r[4], false)
	# 二楼结构楼板（有碰撞），在楼梯井处留洞：u 0~5，v 13.6~15.2
	var slabs := [[0, 15, 0, 13.6], [5, 15, 13.6, 15.2], [0, 15, 15.2, 20]]
	for s in slabs:
		_box(Vector3(s[1] - s[0], SLAB, s[3] - s[2]), Vector3((s[0] + s[1]) * 0.5, F1_H + SLAB * 0.5, (s[2] + s[3]) * 0.5), "ceiling", true)
	var f2 := [
		[0, 6.49, 0, 6.2, "floor_tile"], [6.49, 15, 0, 6.2, "floor_wood_plain"],
		[0, 5, 6.2, 13.6, "floor_carpet"], [0, 5, 15.2, 20, "floor_tile"],
		[5, 8, 6.2, 20, "floor_wood"], [8, 15, 6.2, 13.1, "floor_carpet_blue"], [8, 15, 13.1, 20, "floor_carpet"],
	]
	for r in f2:
		_box(Vector3(r[1] - r[0], 0.02, r[3] - r[2]), Vector3((r[0] + r[1]) * 0.5, F2_Y + 0.01, (r[2] + r[3]) * 0.5), r[4], false)
	# 二楼天花板
	_box(Vector3(DEPTH, 0.15, WIDTH), Vector3(DEPTH * 0.5, F2_Y + F2_H + 0.075, WIDTH * 0.5), "ceiling", true)


# ================================================================ 墙

## 外墙开口：[中心, 宽, 底, 顶]（底和顶相对本层地面）
func _exterior_walls() -> void:
	var win := [0.9, 2.1]
	# ---- 一楼（砖） ----
	var f1_front := [[1.5, 0.6, 1.4, 2.0], [9.2, 1.4] + win, [12.3, 1.0, 0.0, DOOR_TOP], [17.6, 2.2] + win]
	var f1_back := [[3.1, 4.8, 0.0, 2.4], [8.0, 0.95, 0.0, DOOR_TOP], [11.0, 1.6, 1.1, 2.1], [15.5, 1.4] + win, [18.5, 1.4] + win]
	var f1_left := [[1.5, 0.6, 1.4, 2.0], [4.5, 0.8, 1.3, 2.0], [10.5, 1.2, 1.2, 2.0]]
	var f1_right := [[3.0, 1.6] + win, [7.0, 1.6] + win, [12.5, 1.6] + win]
	var h1 := F2_Y
	_ext_wall(true, 0.0, -1, 0.0, WIDTH, 0.0, h1, f1_front, "brick")
	_ext_wall(true, DEPTH, 1, 0.0, WIDTH, 0.0, h1, f1_back, "brick")
	_ext_wall(false, 0.0, -1, 0.0, DEPTH, 0.0, h1, f1_left, "brick")
	_ext_wall(false, WIDTH, 1, 0.0, DEPTH, 0.0, h1, f1_right, "brick")
	# ---- 二楼（木挂板） ----
	var w2 := [0.9, 2.0]
	var f2_front := [[3.0, 0.7, 1.3, 2.0], [8.5, 1.4] + w2, [11.8, 1.4] + w2, [17.6, 0.8, 1.3, 2.0]]
	var f2_back := [[3.1, 1.0, 1.2, 2.0], [9.6, 1.4] + w2, [16.5, 1.4] + w2]
	var f2_left := [[2.5, 0.7, 1.3, 2.0], DEPOT_WINDOW]
	var f2_right := [[2.5, 0.7, 1.3, 2.0], [6.5, 1.0] + w2, [11.5, 1.4] + w2]
	var h2 := ROOF_Y - F2_Y
	_ext_wall(true, 0.0, -1, 0.0, WIDTH, F2_Y, h2, f2_front, "siding")
	_ext_wall(true, DEPTH, 1, 0.0, WIDTH, F2_Y, h2, f2_back, "siding")
	_ext_wall(false, 0.0, -1, 0.0, DEPTH, F2_Y, h2, f2_left, "siding")
	_ext_wall(false, WIDTH, 1, 0.0, DEPTH, F2_Y, h2, f2_right, "siding")
	# 车库卷帘门（关着，暂时不能开）
	preload("res://scripts/world/shutter.gd").new().build(self)


## 外墙 = 外层（砖/挂板，有碰撞）+ 内层白墙；每个窗洞配玻璃、窗框和窗台
func _ext_wall(const_x: bool, c: float, out_sign: int, a0: float, a1: float, y0: float, h: float, openings: Array, outer_mat: String) -> void:
	_wall(const_x, c + out_sign * 0.1, a0 - (0.2 if const_x else 0.0), a1 + (0.2 if const_x else 0.0), y0, h, 0.2, openings, outer_mat, true)
	_wall(const_x, c - out_sign * 0.03, a0, a1, y0, minf(h, 3.0 if y0 < 1.0 else h - 0.15), 0.06, openings, "plaster", false)
	for o in openings:
		if o[2] > 0.01:
			_window(const_x, c, out_sign, o[0], o[1], y0 + o[2], y0 + o[3])


func _window(const_x: bool, c: float, out_sign: int, center: float, w: float, bottom: float, top: float) -> void:
	var h := top - bottom
	var mid := (bottom + top) * 0.5
	# 玻璃（半透明，能看到屋里的暖光），有碰撞
	_wall_piece(const_x, c, center, w, mid, h, 0.03, "glass", true)
	var floor_y := F2_Y if bottom >= F2_Y else 0.0
	_wall_piece(const_x,c - out_sign*0.03,center,w,floor_y+0.066,0.132,0.106,"wood_dark",false)
	# 室内木窗套、窗台与打褶的侧帘
	var inside := c - out_sign * 0.09
	_wall_piece(const_x, inside, center, w + 0.24, bottom - 0.035, 0.08, 0.24, "wood_dark", false)
	_wall_piece(const_x, inside, center, w + 0.34, top + 0.09, 0.1, 0.13, "wood_dark", false)
	for side in [-1.0, 1.0]:
		_wall_piece(const_x, inside, center + side * (w / 2 + 0.035), 0.08, mid, h, 0.08, "trim", false)
		if h > 1.0:
			for fold in 5:
				_wall_piece(const_x, inside - out_sign * (0.09 + 0.035 * (fold % 2)), center + side * (w / 2 + 0.09 - fold * 0.064), 0.077, mid, h + 0.08, 0.058, "fabric_green" if bottom < 3 else "fabric_beige", false)
	# 外窗框
	var fo := c + out_sign * 0.21
	_wall_piece(const_x, fo, center, w + 0.16, top + 0.055, 0.12, 0.05, "trim", false)
	_wall_piece(const_x, fo, center, w + 0.2, bottom - 0.045, 0.1, 0.12, "trim", false)
	_wall_piece(const_x, fo, center - w * 0.5 - 0.046, 0.1, mid, h, 0.05, "trim", false)
	_wall_piece(const_x, fo, center + w * 0.5 + 0.046, 0.1, mid, h, 0.05, "trim", false)
	# 中间的窗棂
	_wall_piece(const_x, c + out_sign * 0.02, center, 0.04, mid, h, 0.04, "trim", false)
	_wall_piece(const_x, c + out_sign * 0.02, center, w, mid, 0.04, 0.04, "trim", false)
	# 窗台积雪
	_wall_piece(const_x, c + out_sign * 0.26, center, w + 0.1, bottom - 0.0, 0.06, 0.14, "snow", false)


## 内墙开口：[中心, 宽, 底, 顶]
func _interior_walls() -> void:
	var door := func(center: float, w: float) -> Array: return [center, w, 0.0, DOOR_TOP]
	var arch := func(center: float, w: float) -> Array: return [center, w, 0.0, 2.4]
	var h1 := F1_H
	# ---- 一楼 ----
	_wall(true, 3.0, 0.0, 6.2, 0.0, h1, 0.12, [], "plaster", true)
	_wall(true, 6.0, 0.0, 6.2, 0.0, h1, 0.12, [], "plaster", true)
	_wall(false, 6.2, 0.0, 15.0, 0.0, h1, 0.12, [door.call(1.5, 0.8), door.call(4.5, 0.8), door.call(8.0, 0.9)], "plaster", true)
	_wall(false, 7.4, 0.0, 5.0, 0.0, h1, 0.12, [door.call(2.5, 0.85)], "plaster", true)
	_wall(false, 11.0, 0.0, 5.0, 0.0, h1, 0.12, [], "plaster", true)
	_wall(true, 5.0, 7.4, 15.2, 0.0, h1, 0.12, [arch.call(12.3, 1.6)], "plaster", true)
	_wall(true, 10.0, 6.2, 20.0, 0.0, h1, 0.12, [arch.call(8.5, 1.6), arch.call(17.5, 1.6)], "plaster", true)
	_wall(false, 13.1, 10.0, 15.0, 0.0, h1, 0.12, [arch.call(12.5, 1.8)], "plaster", true)
	_wall(false, 15.2, 0.0, 10.0, 0.0, h1, 0.12, [arch.call(7.5, 2.0)], "plaster", true)
	# ---- 二楼 ----
	var y2 := F2_Y
	var h2 := F2_H
	_wall(true, 6.49, 0.0, 6.2, y2, h2, 0.12, [], "plaster", true)
	_wall(false, 6.2, 0.0, 15.0, y2, h2, 0.12, [door.call(5.77, 1.18), door.call(7.21, 1.18)], "plaster", true)
	_wall(true, 5.0, 6.2, 20.0, y2, h2, 0.12, [door.call(10.0, 1.18), [14.4, 1.6, 0.0, h2], door.call(17.6, 1.18)], "plaster", true)
	_wall(false, 13.6, 0.0, 5.0, y2, h2, 0.12, [], "plaster", true)
	_wall(false, 15.2, 0.0, 5.0, y2, h2, 0.12, [], "plaster", true)
	_wall(true, 8.0, 6.2, 20.0, y2, h2, 0.12, [door.call(9.6, 1.18), door.call(16.5, 1.18)], "plaster", true)
	_wall(false, 13.1, 8.0, 15.0, y2, h2, 0.12, [], "plaster", true)


## 一面墙：const_x 为 true 时墙在 x = c 处沿 z 延伸，否则在 z = c 处沿 x 延伸。
func _wall(const_x: bool, c: float, a0: float, a1: float, y0: float, h: float, t: float, openings: Array, mat: String, collide: bool) -> void:
	if mat == "plaster":
		_wall_piece(const_x, c, (a0+a1)/2, a1-a0, y0+h-0.054, 0.1, t+0.09, "trim", false)
	var ops := openings.duplicate()
	ops.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var cursor := a0
	for o in ops:
		var s: float = o[0] - o[1] * 0.5
		var e: float = o[0] + o[1] * 0.5
		if s > cursor:
			_seg(const_x, c, cursor, s, y0, y0 + h, t, mat, collide)
		if o[2] > 0.001:
			_seg(const_x, c, s, e, y0, y0 + o[2], t, mat, collide)
		if o[3] < h - 0.001:
			_seg(const_x, c, s, e, y0 + o[3], y0 + h, t, mat, collide)
		cursor = e
	if cursor < a1:
		_seg(const_x, c, cursor, a1, y0, y0 + h, t, mat, collide)


func _seg(const_x: bool, c: float, p0: float, p1: float, b: float, top: float, t: float, mat: String, collide: bool) -> void:
	_wall_piece(const_x, c, (p0 + p1) * 0.5, p1 - p0, (b + top) * 0.5, top - b, t, mat, collide)


func _wall_piece(const_x: bool, c: float, along: float, length: float, y: float, h: float, t: float, mat: String, collide: bool) -> void:
	if length <= 0.001 or h <= 0.001:
		return
	if mat == "plaster" and h > 2.1:
		_wall_piece(const_x, c, along, length - 0.008, y - h / 2 + 0.066, 0.132, t + 0.046, "wood_dark", false)
		_wall_piece(const_x, c, along, length - 0.008, y - h / 2 + 0.92, 0.046, t + 0.045, "wood", false)
		if length>0.32 and c in [5.0,8.0,11.0,15.2]:
			var foot:=y-h/2
			_wall_piece(const_x,c,along,length-0.022,foot+0.51,0.742,t+0.016,"forest",false)
			var count:=maxi(1,roundi(length/0.76))
			for i in count:
				_wall_piece(const_x,c,along-length/2+(i+0.5)*length/count,0.034,foot+0.51,0.741,t+0.026,"wood",false)
			_wall_piece(const_x,c,along,length-0.019,y+h/2-0.072,0.093,t+0.059,"trim",false)
	if const_x:
		_box(Vector3(t, h, length), Vector3(c, y, along), mat, collide)
	else:
		_box(Vector3(length, h, t), Vector3(along, y, c), mat, collide)


# ================================================================ 楼梯

func _stairs() -> void:
	# 门厅里靠客厅那面墙，从 u=0.9 往后爬到 u=5，到二楼走廊
	var v0 := 13.6
	var v1 := 15.14
	var vc := (v0 + v1) * 0.5
	var steps := 16
	var run := (5.0 - 0.9) / steps
	var rise := F2_Y / steps
	for i in steps:
		var top := (i + 1) * rise
		var u := 0.9 + (i + 0.5) * run
		_box(Vector3(run, top, v1 - v0), Vector3(u, top * 0.5, vc), "stair", false)
		_box(Vector3(run + 0.03, 0.03, v1 - v0), Vector3(u + 0.015, top + 0.015, vc), "wood", false)
	# 碰撞用一整块斜坡（玩家走楼梯更顺）
	var p0 := Vector2(0.9, 0.02)
	var p1 := Vector2(5.0, F2_Y)
	var d := p1 - p0
	var ang := atan2(d.y, d.x)
	var dir := d.normalized()
	var n := Vector2(-dir.y, dir.x)
	var length := d.length() + 0.3
	var mid := (p0 + p1) * 0.5 - dir * 0.15 - n * 0.06
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length, 0.12, v1 - v0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(mid.x, mid.y, vc)
	body.rotation.z = ang
	add_child(body)
	# 朝门厅那一侧的扶手
	Kit.guard(self, Vector3(p0.x, p0.y, v0 + 0.05), Vector3(p1.x, p1.y, v0 + 0.05))
	var rail_len := d.length()
	var rail := _box(Vector3(rail_len, 0.05, 0.06), Vector3((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5 + 0.95, v0 + 0.05), "wood_dark", false)
	rail.rotation.z = ang
	for k in 9:
		var t := (k + 0.5) / 9.0
		var pu := lerpf(p0.x, p1.x, t)
		var py := lerpf(p0.y, p1.y, t)
		_box(Vector3(0.05, 0.97, 0.05), Vector3(pu, py + 0.465, v0 + 0.05), "wood_dark", false)
	_box(Vector3(0.1, 0.98, 0.1), Vector3(4.96, F2_Y + 0.46, v0 + 0.05), "wood_dark", false)
	_box(Vector3(0.1, 1.1, 0.1), Vector3(0.95, 0.55, v0 + 0.05), "wood_dark", true)


# ================================================================ 屋顶

func _roof() -> void:
	# 两坡屋顶，屋脊沿 z 方向；顶上一层厚雪；屋顶上留出将来装风机的位置
	var pitch := deg_to_rad(26.0)
	var over := 0.5
	var half := DEPTH * 0.5 + over
	var rise := half * tan(pitch)
	var slope_len := half / cos(pitch)
	var gable := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(DEPTH, rise - over * tan(pitch), WIDTH)
	gable.mesh = prism
	gable.material_override = _mat("siding")
	gable.position = Vector3(DEPTH * 0.5, ROOF_Y + prism.size.y * 0.5, WIDTH * 0.5)
	add_child(gable)
	for s in [-1, 1]:
		var mid := Vector3(DEPTH * 0.5 + s * half * 0.5, ROOF_Y - over * tan(pitch) + rise * 0.5 + 0.1, WIDTH * 0.5)
		var rot: float = -s * pitch
		var r := _box(Vector3(slope_len, 0.18, WIDTH + 0.8), mid, "roof", true)
		r.rotation.z = rot
		var snow_mid := mid + Vector3.UP * (0.19 / cos(pitch))
		var snow := _box(Vector3(slope_len + 0.12, 0.2, WIDTH + 0.9), snow_mid, "snow", true)
		snow.rotation.z = rot
	# 烟囱（八十年代别墅常见；不生火，只是外观）
	_box(Vector3(1.0, 3.2, 1.2), Vector3(DEPTH * 0.5 + 2.0, ROOF_Y + 1.9, 18.2), "brick", true)
	_box(Vector3(1.1, 0.2, 1.3), Vector3(DEPTH * 0.5 + 2.0, ROOF_Y + 3.6, 18.2), "snow", true)


# ================================================================ 门

func _doors() -> void:
	var wood := preload("res://scripts/world/interior_styles.gd").material("of_walnut")
	var knob := _mat("brass")
	var ext := _mat("door_ext")
	# [是否 x 恒定的墙, 墙位置, 开口中心, 宽, 地面高度, 是否锁]
	var list := [
		[true, 0.0, 12.3, 1.0, 0.0, true, ext],       # 大门
		[true, DEPTH, 8.0, 0.95, 0.0, true, ext],     # 后门
		[false, 6.2, 1.5, 0.8, 0.0, false, wood],     # 卫生间
		[false, 6.2, 4.5, 0.8, 0.0, false, wood],     # 洗衣间
		[false, 6.2, 8.0, 0.9, 0.0, false, wood],     # 车库
		[false, 7.4, 2.5, 0.85, 0.0, false, wood],    # 书房
		[false, 6.2, 5.77, 1.18, F2_Y, false, wood],    # 二楼卫生间
		[false, 6.2, 7.21, 1.18, F2_Y, false, wood],    # 储藏室
		[true, 5.0, 10.0, 1.18, F2_Y, false, wood],    # 主卧
		[true, 5.0, 17.6, 1.18, F2_Y, false, wood],    # 主卫
		[true, 8.0, 9.6, 1.18, F2_Y, false, wood],     # 次卧
		[true, 8.0, 16.5, 1.18, F2_Y, false, wood],    # 客卧
	]
	for d in list:
		var door := Door.new()
		var w: float = d[3] - 0.02
		if d[4]==F2_Y:
			for sign_side in [-1,1]:
				_wall_piece(d[0],d[1],d[2]+sign_side*(d[3]/2+0.038),0.074,F2_Y+1.06,2.12,0.174,"wood",false)
			_wall_piece(d[0],d[1],d[2],d[3]+0.18,F2_Y+2.17,0.097,0.179,"wood",false)
		var hinge_along: float = d[2] - d[3] * 0.5 + 0.01
		if d[0]:
			door.position = Vector3(d[1], d[4] + 0.01, hinge_along)
			door.rotation.y = -PI * 0.5
		else:
			door.position = Vector3(hinge_along, d[4] + 0.01, d[1])
		door.setup(w, DOOR_TOP - 0.03, d[6], knob, d[5])
		if d[6]==wood:
			for face in [-1,1]:
				for u in [0.28,0.72]:
					for z in [0.52,1.55]:
						var field:=MeshInstance3D.new()
						field.mesh=Kit.bevel_mesh(Vector3(w*0.385,0.843,0.032),0.014)
						field.position=Vector3(w*u,z,face*0.036)
						field.material_override=preload("res://scripts/world/interior_styles.gd").material("lob_wood")
						door._body.add_child(field)
		add_child(door)
		doors.append(door)
		# 包住墙洞的门套。内沿比墙洞多出 5 mm，外门跨过砖墙厚度。
		var exterior: bool = d[5]
		var frame_c: float = d[1] + (signf(d[1] - DEPTH / 2) * 0.07 if exterior else 0.0)
		var depth := 0.35 if exterior else 0.196
		_wall_piece(d[0], frame_c, d[2], d[3] + 0.15, d[4] + DOOR_TOP + 0.035, 0.08, depth, "trim", false)
		for side in [-1,1]:
			_wall_piece(d[0], frame_c, d[2] + side * (d[3] * 0.5 + 0.035), 0.08, d[4] + DOOR_TOP * 0.5, DOOR_TOP, depth, "trim", false)


# ================================================================ 家具

## 放一件家具：size（x=进深方向, y, z=宽度方向），底部贴着 floor_y + y_off
func _f(size: Vector3, u: float, v: float, mat: String, floor_y := 0.0, y_off := 0.0, collide := true) -> MeshInstance3D:
	if mat in ["rug", "rug_red"]:
		for inset in [0.09, 0.155]:
			for side in [-1, 1]:
				var ry := floor_y + y_off + size.y + 0.002
				_box(Vector3(size.x - 2 * inset, 0.004, 0.029), Vector3(u, ry, v + side * (size.z / 2 - inset)), "fabric_beige", false)
				_box(Vector3(0.029, 0.004, size.z - 2 * inset), Vector3(u + side * (size.x / 2 - inset), ry, v), "fabric_beige", false)
	var mi := _box(size, Vector3(u, floor_y + y_off + size.y * 0.5, v), mat, collide)
	mi.mesh = Kit.bevel_mesh(size, minf(0.025, minf(size.x, minf(size.y, size.z)) * 0.3))
	return mi


func _furniture_f1() -> void:
	var k := kit
	# ---- 门厅 ----
	_f(Vector3(0.7, 0.01, 1.0), 0.45, 12.3, "rug_dark", 0.0, 0.03, false)
	k.console_table(Vector3(2.6, 0, 11.27), 0.0, 1.2, 0.38)
	_f(Vector3(0.5, 0.6, 0.05), 2.6, 11.1, "mirror", 0.0, 1.3, false)
	# ---- 书房（研究线索的地方）----
	k.desk(Vector3(0.5, 0, 9.2), PI * 0.5, 1.6, 0.75)
	k.office_chair(Vector3(1.3, 0, 9.2), -PI * 0.5)
	k.table_lamp(Vector3(0.4, 0.76, 8.65))
	k.bookshelf(Vector3(1.9, 0, 10.75), PI, 1.3, 2.1, 0.35, "wood_dark", 1)
	k.bookshelf(Vector3(3.3, 0, 10.75), PI, 1.3, 2.1, 0.35, "wood_dark", 2)
	_f(Vector3(0.04, 1.0, 1.6), 4.91, 9.2, "cork", 0.0, 1.2, false)
	for n in 7:
		_f(Vector3(0.01, 0.2, 0.16), 4.88, 8.6 + n * 0.19, "paper", 0.0, 1.3 + (n % 3) * 0.25, false)
	k.filing_cabinet(Vector3(4.65, 0, 7.8), -PI * 0.5, 0.5, 1.3, 0.6)
	# ---- 卫生间 ----
	k.toilet(Vector3(2.6, 0, 1.0), -PI * 0.5)
	k.vanity(Vector3(0.3, 0, 4.0), PI * 0.5, 0.9)
	_f(Vector3(0.02, 0.8, 0.7), 0.08, 4.0, "mirror", 0.0, 1.2, false)
	# ---- 洗衣间 ----
	k.washer(Vector3(3.36, 0, 1.4), PI * 0.5)
	k.washer(Vector3(3.36, 0, 2.1), PI * 0.5)
	_rack(Vector3(0.4, 1.8, 1.6), 5.74, 3.0, 0.0)
	_f(Vector3(0.4, 0.3, 0.5), 3.4, 3.2, "basket")
	# ---- 车库：皮卡、工作台、货架 ----
	preload("res://scripts/world/f150.gd").new(self, _mat).build(Vector3(10.45, 0.01, 3.1))
	k.workbench(Vector3(8.0, 0, 0.4), 0.0, 2.0, 0.6)
	_f(Vector3(2.0, 1.0, 0.03), 8.0, 0.08, "pegboard", 0.0, 1.0, false)
	_rack(Vector3(0.5, 2.0, 2.4), 6.35, 3.0, 0.0)
	k.jerrycan(Vector3(6.9, 0, 5.5), 0.2)
	k.jerrycan(Vector3(7.3, 0, 5.6), -0.15)
	# 家庭厅南墙的木框三联画，分层表现湖面、日落和城市剪影
	for panel in 3:
		var cx := 4.71 + panel * 0.67
		_box(Vector3(0.61, 0.92, 0.055), Vector3(cx, 1.65, 15.110), "wood_dark", false)
		_box(Vector3(0.565, 0.875, 0.01), Vector3(cx, 1.65, 15.078), "paper", false)
		_box(Vector3(0.49, 0.71, 0.01), Vector3(cx, 1.65, 15.070), "cork", false)
		if panel == 1:
			var sun := _cyl(0.12, 0.012, Vector3(cx, 1.83, 15.059), "lamp_shade")
			sun.rotation.x = PI/2
		for j in 7:
			var bh := 0.08 + 0.033 * ((j * 5 + panel * 3) % 7)
			_box(Vector3(0.069, bh, 0.01), Vector3(cx + (j-3)*0.07, 1.51 + bh/2, 15.046), "books_1", false)
		_box(Vector3(0.49, 0.22, 0.012), Vector3(cx, 1.405, 15.043), "fabric_green", false)
	# ---- 家庭厅 ----
	_f(Vector3(3.0, 0.01, 2.4), 7.5, 10.4, "rug", 0.0, 0.03, false)
	k.sofa(Vector3(7.5, 0, 12.3), PI, 2.2, "fabric_green")
	k.coffee_table(Vector3(7.5, 0, 10.5), 0.0, 1.2, 0.6)
	k.armchair(Vector3(5.85, 0, 10.5), PI * 0.5, "fabric_green")
	k.armchair(Vector3(9.15, 0, 10.5), -PI * 0.5, "fabric_green")
	k.bookshelf(Vector3(9.75, 0, 12.5), -PI * 0.5, 1.6, 2.0, 0.35, "wood_dark", 3)
	k.side_table(Vector3(9.4, 0, 14.7), 0.0)
	k.table_lamp(Vector3(9.4, 0.59, 14.7))
	# ---- 客厅 ----
	_f(Vector3(3.4, 0.01, 2.6), 2.8, 17.4, "rug_red", 0.0, 0.03, false)
	k.tv_stand(Vector3(2.8, 0, 15.5), 0.0, 1.8, 0.55, 0.45)
	k.crt_tv(Vector3(2.8, 0.55, 15.45), 0.0)
	k.sofa(Vector3(2.8, 0, 18.95), PI, 2.4, "fabric_beige")
	k.coffee_table(Vector3(2.8, 0, 17.3), 0.0, 1.2, 0.6)
	k.armchair(Vector3(0.85, 0, 17.3), PI * 0.5, "leather")
	k.armchair(Vector3(4.75, 0, 17.3), -PI * 0.5, "leather")
	k.floor_lamp(Vector3(0.45, 0, 19.5))
	k.piano(Vector3(9.62, 0, 19.1), -PI * 0.5, 1.4)
	# ---- 厨房 ----
	_box(Vector3(3.1, 0.72, 0.04), Vector3(12.4, 1.29, 6.28), "fabric_green", false)
	for row in 5:
		for col in 12:
			_box(Vector3(0.249, 0.132, 0.025), Vector3(11.0 + col*0.254, 1.015 + row*0.138, 6.31), "porcelain", false)
	for jar in 3:
		var jh := 0.17 + jar * 0.037
		_cyl(0.075, jh, Vector3(13.2 + jar * 0.19, 0.94 + jh / 2, 6.6), "porcelain")
		_cyl(0.079, 0.026, Vector3(13.2 + jar * 0.19, 0.95 + jh, 6.6), "wood")
	_box(Vector3(0.46, 0.032, 0.31), Vector3(12.4, 0.956, 10.42), "wood", false)
	k.kitchen_run(Vector3(14.62, 0, 10.95), -PI * 0.5, 4.1, 0.62, true, false, false)
	k.kitchen_run(Vector3(12.4, 0, 6.6), 0.0, 3.1, 0.62, false, true, true)
	k.fridge(Vector3(14.55, 0, 6.7), 0.0)
	k.kitchen_run(Vector3(12.4, 0, 10.0), -PI * 0.5, 2.0, 1.0)
	_f(Vector3(0.35, 0.7, 1.0), 14.8, 12.5, "cabinet", 0.0, 1.5, false)
	_f(Vector3(0.4, 0.28, 0.5), 14.6, 12.6, "appliance_dark", 0.96)   # 微波炉
	for n in 3:
		k.bar_stool(Vector3(11.55, 0, 9.4 + n * 0.6), PI * 0.5)
	# ---- 餐厅 ----
	k.dining_table(Vector3(12.5, 0, 16.6), PI * 0.5, 2.0, 1.0)
	for n in 3:
		k.dining_chair(Vector3(11.72, 0, 15.9 + n * 0.7), PI * 0.5)
		k.dining_chair(Vector3(13.28, 0, 15.9 + n * 0.7), -PI * 0.5)
	k.dresser(Vector3(14.72, 0, 17.0), -PI * 0.5, 1.8, 0.85, 0.45)
	_f(Vector3(0.4, 0.15, 0.4), 12.5, 16.6, "lamp_shade", 0.0, 2.2, false)


func _furniture_f2() -> void:
	set_meta("home_prop_space",true)
	var k := kit
	var y := F2_Y
	# 胡桃木床头护板、软包和两侧黄铜壁灯。
	for i in 7:
		var x:=1.42+i*0.36
		_box(Vector3(0.351,1.28,0.067),Vector3(x,y+1.14,6.301),"wood_dark",false)
		_box(Vector3(0.312,0.59,0.092),Vector3(x,y+1.428,6.348),"fabric_green",false)
	_box(Vector3(2.65,0.052,0.18),Vector3(2.5,y+1.8,6.363),"wood",false)
	for x in [0.78,4.21]:
		_box(Vector3(0.17,0.28,0.056),Vector3(x,y+1.51,6.31),"brass",false)
		_box(Vector3(0.036,0.038,0.24),Vector3(x,y+1.45,6.44),"brass",false)
		_cyl(0.145,0.237,Vector3(x,y+1.58,6.55),"lamp_shade")
	# ---- 主卧（床可以睡觉存档；床头柜上有闹钟）----
	_f(Vector3(3.0, 0.01, 2.4), 2.5, 9.0, "rug", y, 0.02, false)
	k.bed(Vector3(2.5, y, 7.4), 0.0, 1.9, 2.1, "bedding")
	preload("res://scripts/world/home_action.gd").new().build(self,Vector3(2.5,y+0.35,7.4),Vector3(1.98,0.62,2.19),true)
	k.nightstand(Vector3(1.05, y, 6.55), 0.0)
	k.nightstand(Vector3(3.95, y, 6.55), 0.0)
	_f(Vector3(0.16, 0.09, 0.07), 3.95, 6.5, "clock", y, 0.57, false)
	k.table_lamp(Vector3(1.05, y + 0.57, 6.5))
	k.wardrobe(Vector3(4.62, y, 12.5), -PI * 0.5, 1.8, 2.1, 0.6)
	k.dresser(Vector3(0.3, y, 10.15), PI * 0.5, 1.4, 0.9, 0.5)
	k.armchair(Vector3(1.2, y, 12.8), PI * 0.75, "fabric_beige")
	# ---- 主卫 ----
	k.bathtub(Vector3(2.5, y, 19.5), 0.0, 1.7, 0.8)
	k.vanity(Vector3(0.3, y, 16.6), PI * 0.5, 1.6)
	_f(Vector3(0.02, 0.8, 1.4), 0.08, 16.6, "mirror", y, 1.2, false)
	k.toilet(Vector3(3.5, y, 15.62), 0.0)
	# ---- 二楼卫生间 ----
	_f(Vector3(1.0, 2.0, 1.0), 0.6, 5.62, "glass", y)
	_f(Vector3(1.0, 0.05, 1.0), 0.6, 5.62, "porcelain", y, 0.0, false)
	k.toilet(Vector3(3.5, y, 0.42), 0.0)
	k.vanity(Vector3(1.4, y, 0.3), 0.0, 1.2)
	# ---- 走廊 ----
	k.console_table(Vector3(7.75, y, 19.0), -PI * 0.5, 1.2, 0.4)
	_f(Vector3(2.0, 0.01, 10.0), 6.5, 12.0, "rug_red", y, 0.02, false)
	# ---- 次卧 ----
	k.bed(Vector3(13.9, y, 7.0), -PI * 0.5, 1.0, 2.0, "bedding_blue", "wood")
	k.desk(Vector3(14.65, y, 11.5), -PI * 0.5, 1.2, 0.6, "wood")
	k.dining_chair(Vector3(14.0, y, 11.5), PI * 0.5, "wood", "fabric_green")
	k.wardrobe(Vector3(10.0, y, 12.75), PI, 1.6, 2.0, 0.6)
	k.bookshelf(Vector3(8.3, y, 7.2), PI * 0.5, 0.9, 1.2, 0.35, "wood", 4)
	# ---- 客卧 ----
	k.bed(Vector3(13.95, y, 18.6), -PI * 0.5, 1.5, 2.0, "bedding")
	k.nightstand(Vector3(14.7, y, 17.4), -PI * 0.5)
	k.dresser(Vector3(10.0, y, 13.4), 0.0, 1.3, 0.9, 0.5)
	# ---- 储藏室（物资仓库）：金属货架 + 纸箱 ----
	var racks := [
		[Vector3(2.4, 2.0, 0.5), 7.96, 0.32], [Vector3(2.4, 2.0, 0.5), 13.3, 0.32],
		[Vector3(0.5, 2.0, 2.4), 6.84, 2.6],
	]
	for r in racks:
		_rack(r[0], r[1], r[2], y)
	var crate_slots:=[Vector3(10.5,y,3.5),Vector3(14.24,y,2.12),Vector3(14.24,y,3.31)]
	for n in crate_slots.size():
		var chest:=preload("res://scripts/world/loot_storage.gd").new()
		add_child(chest)
		chest.build(k,crate_slots[n],n+1)
	for n in 4:
		var jug:=preload("res://scripts/world/products.gd").make("jug",0)
		jug.position=Vector3(8.6+n*.32,y,5.6)
		jug.rotation.y=.18*n
		jug.set_meta("loot_item",preload("res://scripts/world/item_catalog.gd").extra("water_jug"))
		add_child(jug)
	k.jerrycan(Vector3(13.2, y, 5.72), 0.3)
	k.jerrycan(Vector3(13.6, y, 5.72), -0.2)


func _sofa(base: Vector3, length: float, face_neg_v: bool, mat: String) -> void:
	var back_off := 0.38 if face_neg_v else -0.38
	_f(Vector3(length, 0.45, 0.9), base.x, base.z, mat, base.y)
	_f(Vector3(length, 0.5, 0.2), base.x, base.z + back_off, mat, base.y, 0.45, false)
	for s in [-1, 1]:
		_f(Vector3(0.2, 0.25, 0.9), base.x + s * (length * 0.5 - 0.1), base.z, mat, base.y, 0.45, false)


func _rack(size: Vector3, u: float, v: float, y: float) -> void:
	# 四根立柱 + 四层隔板，隔板上放纸箱
	for su in [-1, 1]:
		for sv in [-1, 1]:
			_f(Vector3(0.04, size.y, 0.04), u + su * (size.x * 0.5 - 0.02), v + sv * (size.z * 0.5 - 0.02), "steel", y, 0.0, false)
	for k in 4:
		var sy := 0.1 + k * 0.6
		_f(Vector3(size.x, 0.03, size.z), u, v, "steel", y, sy, false)
		var along_x := size.x > size.z
		var n := int((size.x if along_x else size.z) / 0.6)
		for i in n:
			if (i + k) % 3 == 2:
				continue
			var off := -((size.x if along_x else size.z) * 0.5) + 0.3 + i * 0.6
			var bu := u + (off if along_x else 0.0)
			var bv := v + (0.0 if along_x else off)
			var mat := "cardboard" if (i + k) % 2 == 0 else "can_box"
			_f(Vector3(0.45 if along_x else size.x * 0.8, 0.35, size.z * 0.8 if along_x else 0.45), bu, bv, mat, y, sy + 0.03, false)
	# 整个货架一个碰撞体
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(u, y + size.y * 0.5, v)
	add_child(body)


# ================================================================ 灯

func _lights() -> void:
	var warm := Color(1.0, 0.72, 0.45)
	var list := [
		[Vector3(2.5, 2.7, 12.6), 1.2, 5.0, warm],    # 门厅
		[Vector3(2.5, 2.7, 9.2), 1.0, 5.0, warm],     # 书房
		[Vector3(7.5, 2.7, 10.5), 1.3, 7.0, warm],    # 家庭厅
		[Vector3(3.0, 2.7, 17.5), 1.4, 7.0, warm],    # 客厅
		[Vector3(12.5, 2.7, 9.5), 1.3, 6.5, Color(1.0, 0.85, 0.7)],  # 厨房
		[Vector3(12.5, 2.1, 16.6), 1.2, 6.0, warm],   # 餐厅吊灯
		[Vector3(10.5, 2.8, 3.1), 0.9, 7.0, Color(0.85, 0.9, 1.0)],  # 车库日光灯
		[Vector3(1.5, 2.6, 3.0), 0.6, 3.5, warm],     # 卫生间
		[Vector3(4.5, 2.6, 3.0), 0.6, 3.5, warm],     # 洗衣间
		[Vector3(2.5, 5.7, 9.5), 1.1, 6.0, warm],     # 主卧
		[Vector3(2.5, 5.7, 17.6), 0.8, 4.5, warm],    # 主卫
		[Vector3(6.5, 5.7, 12.0), 0.9, 6.5, warm],    # 走廊
		[Vector3(11.5, 5.7, 9.6), 0.9, 5.5, warm],    # 次卧
		[Vector3(11.5, 5.7, 16.5), 0.9, 5.5, warm],   # 客卧
		[Vector3(10.5, 5.7, 3.1), 0.8, 6.0, Color(0.9, 0.92, 1.0)],  # 储藏室
		[Vector3(3.0, 5.7, 3.1), 0.6, 4.0, warm],     # 二楼卫生间
	]
	for l in list:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_energy = l[1]
		o.omni_range = l[2]
		o.light_color = l[3]
		o.shadow_enabled = true
		o.omni_attenuation = 1.2
		# 17 盏灯都开影子太费（每盏每帧要画 6 遍周围的东西）：只有离镜头近的几盏画影子，远了影子渐隐
		o.distance_fade_enabled = true
		o.distance_fade_begin = 40.0
		o.distance_fade_shadow = 7.0
		o.distance_fade_length = 5.0
		add_child(o)
		# 灯罩
		_box(Vector3(0.35, 0.08, 0.35), l[0] + Vector3(0, 0.2, 0), "lamp_glow", false)
	# 门口的门廊灯
	var porch := OmniLight3D.new()
	porch.position = Vector3(-0.6, 2.6, 12.3)
	porch.light_color = warm
	porch.light_energy = 1.6
	porch.omni_range = 6.0
	porch.shadow_enabled = true
	add_child(porch)


func _porch() -> void:
	var door:=Door.new()
	door.position=Vector3(-2.42,0.045,11.67)
	door.rotation.y=-PI/2
	door.thickness=0.094
	door.setup(1.26,2.14,_mat("door_ext"),_mat("brass"),false)
	add_child(door)
	for s in [-1,1]:
		_box(Vector3(2.45,2.7,0.14),Vector3(-1.225,1.35,12.3+s*1.55),"siding",true)
		_box(Vector3(0.17,2.7,0.91),Vector3(-2.42,1.35,12.3+s*1.105),"brick",true)
		_box(Vector3(0.225,2.21,0.061),Vector3(-2.42,1.1,12.3+s*0.663),"wood_dark",false)
		_box(Vector3(0.04,2.17,0.022),Vector3(-2.35,1.1,12.3+s*0.627),"steel",false)
	_box(Vector3(0.17,0.51,1.3),Vector3(-2.42,2.445,12.3),"brick",true)
	_box(Vector3(2.73,0.15,3.38),Vector3(-1.365,2.75,12.3),"roof",true)
	_box(Vector3(2.78,0.12,3.41),Vector3(-1.39,2.88,12.3),"snow",false)
	_box(Vector3(2.42,0.04,3.04),Vector3(-1.21,0.02,12.3),"wood_dark",false)
	for i in 18:
		_box(Vector3(0.049,0.019,1.17),Vector3(-2.27+i*0.069,0.059,12.3),"steel",false)
	_box(Vector3(1.73,0.08,0.43),Vector3(-1.28,0.46,13.52),"wood",true)
	for x in [-2.0,-0.56]:
		_box(Vector3(0.09,0.41,0.38),Vector3(x,0.245,13.52),"wood_dark",true)
	for x in [-1.87,-1.27,-0.67]:
		_box(Vector3(0.062,0.08,0.17),Vector3(x,1.96,13.71),"brass",false)
		for s in [-1,1]:
			_box(Vector3(0.135,0.14,0.31),Vector3(x+s*0.082,0.12,13.43),"wood_dark",false)
			_box(Vector3(0.129,0.21,0.14),Vector3(x+s*0.082,0.25,13.51),"wood_dark",false)
	var coats:=preload("res://scripts/world/home_action.gd").new()
	coats.build(self,Vector3(-1.27,1.38,13.61),Vector3(1.61,1.16,0.31),false)
	coats.cloth=_mat("fabric_green").duplicate()
	for i in 2:
		var x:float=-1.87+0.6*i
		var fabric:Material=coats.cloth if i==0 else _mat("bedding_blue")
		for j in [-1,0,1]:
			var dims:=Vector3(0.37,1.01,0.17) if j==0 else Vector3(0.126,0.76,0.146)
			var item:=_box(dims,Vector3(x+j*0.21,1.43+absf(j)*0.07,13.58),"fabric_green",false)
			item.mesh=Kit.bevel_mesh(dims,0.053)
			item.material_override=fabric
			item.rotation.z=j*0.095
			item.reparent(coats)
		_box(Vector3(0.016,0.95,0.019),Vector3(x,1.42,13.49),"brass",false)
	_box(Vector3(6.2, 0.03, 1.4), Vector3(-3.1, 0.032, 12.3), "concrete", false)
	_box(Vector3(0.12, 0.25, 0.08), Vector3(-0.6, 2.55, 12.3), "lamp_glow", false)


# ================================================================ 室内判定

func _indoor_area() -> void:
	var area := Area3D.new()
	area.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(DEPTH - 0.3, ROOF_Y, WIDTH - 0.3)
	shape.shape = box
	area.add_child(shape)
	var porch:=CollisionShape3D.new()
	porch.shape=BoxShape3D.new()
	porch.shape.size=Vector3(2.49,2.69,2.99)
	porch.position=Vector3(-1.15,1.345,12.3)-Vector3(DEPTH,ROOF_Y,WIDTH)*0.5
	area.add_child(porch)
	area.position = Vector3(DEPTH * 0.5, ROOF_Y * 0.5, WIDTH * 0.5)
	area.monitorable = false
	area.set_meta("shelter",box.size)
	add_child(area)
	area.body_entered.connect(func(b: Node) -> void:
		if b is CharacterBody3D:
			indoor_changed.emit(true))
	area.body_exited.connect(func(b: Node) -> void:
		if b is CharacterBody3D:
			indoor_changed.emit(false))


# ================================================================ 工具

func _box(size: Vector3, pos: Vector3, mat: String, collide: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(mat)
	mi.position = pos
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		shape.shape = b
		body.add_child(shape)
		mi.add_child(body)
	return mi


func _cyl(r: float, h: float, pos: Vector3, mat: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	mesh.radial_segments = 14
	mesh.rings = 0
	mi.mesh = mesh
	mi.material_override = _mat(mat)
	mi.position = pos
	add_child(mi)
	return mi


func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	# 用下载的真实贴图（Poly Haven）：[贴图名, 一张贴图覆盖几米, 染色]
	var tex := {
		"brick": ["red_brick_03", 2.2, Color(0.95, 0.9, 0.88)],
		"siding": ["weathered_plank_siding", 2.4, Color(0.95, 0.95, 0.92)],
		"wood": ["plank_flooring_02",1.35,Color("c99a68")],
		"door": ["plank_flooring_02",1.95,Color("a9794f")],
		"wood_dark": ["plank_flooring_02",1.55,Color("79583c")],
		"rug": ["dirty_carpet",1.8,Color("435e4c")],
		"rug_red": ["dirty_carpet",1.9,Color("843e39")],
		"forest": ["white_plaster_02",2.1,Color("425c49"),"纯色"],
		"plaster": ["white_plaster_02", 2.0, Color(0.86, 0.84, 0.79), "纯色"],
		"ceiling": ["white_plaster_02", 3.0, Color(0.9, 0.89, 0.86), "纯色"],
		"roof": ["roof_slates_02", 2.0, Color.WHITE],
		"snow": ["snow_02", 1.6, Color(0.9, 0.92, 0.95), "纯色"],
		"floor_wood": ["plank_flooring_02", 2.0, Color.WHITE],
		"floor_wood_plain": ["plank_flooring_02", 2.0, Color(1.15, 1.1, 1.0)],
		"floor_tile": ["floor_tiles_06", 1.4, Color.WHITE],
		"floor_tile_dark": ["floor_tiles_06", 1.4, Color(0.55, 0.5, 0.48)],
		"floor_carpet": ["dirty_carpet", 2.0, Color(1.0, 0.95, 0.88)],
		"floor_carpet_blue": ["dirty_carpet", 2.0, Color(0.6, 0.7, 0.9)],
		"floor_concrete": ["garage_floor", 3.0, Color.WHITE],
	}
	if tex.has(key):
		var e: Array = tex[key]
		_mats[key] = Assets.pbr(e[0], e[1], e[2], 1.0, e.size() < 4)
		if key in ["plaster", "ceiling"]:
			_mats[key].normal_scale = 0.23
			_mats[key].ao_enabled = false
		if key == "snow":
			Assets.dress_snow(_mats[key])
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.85
	var colors := {
		"brick": Color(0.46, 0.27, 0.2), "siding": Color(0.78, 0.76, 0.7), "plaster": Color(0.86, 0.84, 0.79),
		"ceiling": Color(0.9, 0.89, 0.86), "trim": Color(0.92, 0.91, 0.88), "roof": Color(0.17, 0.17, 0.18),
		"snow": Color(0.9, 0.92, 0.95), "concrete": Color(0.55, 0.55, 0.54), "garage_door": Color(0.86, 0.85, 0.82),
		"wood": Color(0.55, 0.38, 0.24), "wood_dark": Color(0.3, 0.19, 0.12), "wood_plain": Color(0.62, 0.5, 0.36),
		"stair": Color(0.85, 0.83, 0.78), "tile": Color(0.82, 0.82, 0.8), "tile_dark": Color(0.35, 0.3, 0.27),
		"carpet": Color(0.62, 0.56, 0.48), "carpet_blue": Color(0.35, 0.42, 0.52),
		"door": Color(0.62, 0.46, 0.3), "door_ext": Color(0.22, 0.26, 0.22), "rug": Color(0.5, 0.4, 0.3),
		"rug_dark": Color(0.2, 0.18, 0.16), "rug_red": Color(0.45, 0.16, 0.13), "leather": Color(0.28, 0.16, 0.1),
		"fabric_green": Color(0.3, 0.38, 0.3), "fabric_beige": Color(0.72, 0.66, 0.55), "lamp_shade": Color(0.95, 0.88, 0.72),
		"books_0": Color(0.45, 0.15, 0.12), "books_1": Color(0.15, 0.25, 0.4), "books_2": Color(0.3, 0.35, 0.2), "books_3": Color(0.8, 0.75, 0.6), "books_4": Color(0.75, 0.55, 0.15), "books_5": Color(0.12, 0.12, 0.12),
		"cork": Color(0.6, 0.45, 0.3), "paper": Color(0.95, 0.94, 0.9), "steel": Color(0.45, 0.46, 0.48),
		"porcelain": Color(0.95, 0.95, 0.94), "appliance": Color(0.9, 0.9, 0.88), "appliance_dark": Color(0.12, 0.12, 0.13),
		"basket": Color(0.7, 0.6, 0.45), "truck": Color(0.18, 0.24, 0.32), "tire": Color(0.06, 0.06, 0.06),
		"pegboard": Color(0.65, 0.55, 0.4), "gas_can": Color(0.7, 0.12, 0.1), "tv": Color(0.1, 0.1, 0.1),
		"piano": Color(0.06, 0.05, 0.05), "cabinet": Color(0.72, 0.62, 0.46), "counter": Color(0.32, 0.3, 0.28),
		"cooktop": Color(0.05, 0.05, 0.05), "bedding": Color(0.85, 0.83, 0.78), "bedding_blue": Color(0.45, 0.55, 0.68),
		"pillow": Color(0.95, 0.94, 0.9), "cardboard": Color(0.6, 0.48, 0.32), "can_box": Color(0.5, 0.42, 0.3),
		"water_jug": Color(0.5, 0.65, 0.8), "brass": Color(0.75, 0.6, 0.3), "chrome": Color(0.7, 0.7, 0.72),
		"glass_dark": Color(0.08, 0.1, 0.12),
	}
	if colors.has(key):
		m.albedo_color = colors[key]
	match key:
		"steel", "chrome", "brass":
			m.metallic = 0.8
			m.roughness = 0.35
		"truck", "appliance", "piano", "tv", "glass_dark":
			m.roughness = 0.25
		"tile", "counter", "porcelain":
			m.roughness = 0.3
		"wood", "wood_dark":
			m.roughness = 0.55
		"mirror":
			m.albedo_color = Color(0.8, 0.82, 0.85)
			m.metallic = 1.0
			m.roughness = 0.05
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.7, 0.78, 0.85, 0.18)
			m.roughness = 0.05
			m.metallic_specular = 0.9
		"lamp_glow", "lamp_bulb":
			m.albedo_color = Color(1.0, 0.9, 0.7)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.8, 0.55)
			m.emission_energy_multiplier = 2.0
		"clock":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.15, 0.1)
			m.emission_energy_multiplier = 1.5
		"snow":
			m.roughness = 0.8
	Assets.dress_interior(m, key)
	_mats[key] = m
	return m
