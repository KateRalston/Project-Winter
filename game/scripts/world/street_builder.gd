extends Node3D
const Fonts = preload("res://scripts/world/fonts.gd")
const LOAD_LOG := false   # true = 打印加载各阶段耗时（"T ..."）
## 用代码生成第一个区的白模：芝加哥“平房住宅带 + 商业街”。
## v0.1 只是白模（方块和简单形状），模型精度不是重点，重点是氛围。
##
## 坐标约定（单位：米）：
##   - 住宅街沿 Z 轴，路中心 x = 0，从 z = 0 往 +Z 延伸。
##   - 商业街（主干道）沿 X 轴，路中心 z = -20，上方架着一段高架轻轨。
##   - 每排平房背后是小巷（x = ±50 附近），小巷边是车库。
##   - 主角的家：东侧占两块地的双层别墅（villa_builder.gd），屋里亮着暖光，是整条街唯一的灯。
## 随机数用固定种子，所以每次生成的街区都一样。

const LOT_WIDTH := 11.0         # 地块放宽，房子之间更空旷（用户要求周围平房少一些）
const LOT_COUNT := 6            # 每侧的地块数量（东侧有两块给别墅，共 10 栋平房）
const ROAD_HALF := 5.0          # 住宅街半宽
const LOT_FRONT := 9.5          # 地块前沿到路中心的距离（中间是路边草带和人行道）
const LOT_DEPTH := 38.0         # 地块进深，约 125 英尺
const HOUSE_SETBACK := 6.0      # 房子离地块前沿的距离
const ARTERIAL_Z := -20.0       # 商业街路中心
const VILLA_LOTS := [1, 2]     # 东侧这两块地是别墅
const Drift := preload("res://scripts/world/vehicle_snow.gd")
const Villa := preload("res://scripts/world/villa_builder.gd")
const Assets := preload("res://scripts/world/asset_lib.gd")
const Styles := preload("res://scripts/world/interior_styles.gd")
const StreetKit := preload("res://scripts/world/street_kit.gd")
const ShopKit := preload("res://scripts/world/shop_kit.gd")
const Door := preload("res://scripts/world/door.gd")

## 玩家进出任何一栋能进的楼（商店、平房）时发出
signal indoor_changed(is_indoor: bool)

const SHOP_KINDS := {
	"FOODS":"grocery","BAKERY":"bakery","DELI":"deli","CLEANERS":"cleaners","FURNITURE":"showroom","AUTO PARTS":"parts",
	"MARKET": "grocery", "LAUNDROMAT": "laundromat", "HARDWARE": "hardware",
	"PHARMACY": "pharmacy", "FOR LEASE": "empty", "OUTDOOR SUPPLIES": "outfitters",
	"DINER": "diner", "GUN SHOP": "arms", "CURRENCY EXCHANGE": "exchange",
	"LIQUOR": "grocery", "TAQUERIA": "diner",
}
var map_shapes: Array = []
const USES:={"FOODS":"食品店 · 食材","BAKERY":"面包房 · 烘焙","DELI":"熟食店 · 简餐","CLEANERS":"干洗店 · 衣物清洁","FURNITURE":"家具展厅","AUTO PARTS":"汽配店 · 零件","MARKET":"超市 · 日用品","LAUNDROMAT":"自助洗衣房","HARDWARE":"五金店 · 工具","PHARMACY":"药房 · 药品","FOR LEASE":"空置商铺","OUTDOOR SUPPLIES":"户外装备店","DINER":"餐馆 · 简餐","GUN SHOP":"枪店 · 武器弹药","CURRENCY EXCHANGE":"货币兑换所","LIQUOR":"酒类专卖店","TAQUERIA":"墨西哥餐馆"}
var map_counts:={}
func _map_rect(center: Vector3, w: float, d: float, kind: String, title:="", use:=""):
	if title=="":
		match kind:
			"home":
				title="Haven"
				use="安全屋 · 休息补给"
			"station":
				title="Laramie" if center.x<200 else ("Cicero" if w>20 else "Cicero Hall")
				use="绿线 · 乘车" if w>20 else "站厅 · 检票"
			"building":
				title="Lake Service"
				use="车辆维修厂"
	if title!="":
		var count:int=map_counts.get(title,0)+1
		map_counts[title]=count
		if kind=="building" and (use.begins_with("独栋") or title=="Garage" or count>1): title+=" %02d"%count
	map_shapes.append([Rect2(center.x-w/2,center.z-d/2,w,d),kind,title,use])

var villa: Node3D
const LOTS_START_Z := 4.0     # 第一块地的起点（前面留给街角店铺）

var player_spawn := Transform3D.IDENTITY

var _rng := RandomNumberGenerator.new()
var _mats := {}
var _ground_mats := {}
var _box_meshes: Dictionary = {}
var district: RefCounted
var sk: RefCounted    # 街道物件生成器（street_kit.gd）
var shop: RefCounted  # 店铺生成器（shop_kit.gd）
var _inside_n := 0    # 玩家现在在几个室内区域里（区域可能挨着）
var _plan_i := 0      # 平房户型轮换计数


func build() -> void:
	_rng.seed = 19870214
	sk = StreetKit.new(self, _mat)
	district=preload("res://scripts/world/district.gd").new(self)
	shop = ShopKit.new(self, _mat)
	var t := Time.get_ticks_msec()
	_build_ground()
	_build_residential_street()
	if LOAD_LOG: print("  T res ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	for side in [-1, 1]:
		for i in LOT_COUNT:
			_build_lot(side, i)
		_build_alley(side)
	if LOAD_LOG: print("  T lots ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_arterial()
	if LOAD_LOG: print("  T arterial ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_elevated_track()
	_build_bounds()
	if LOAD_LOG: print("  T el ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_lake_extension()
	if LOAD_LOG: print("  T lake ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	district.build()
	if LOAD_LOG: print("  T district ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()


# ---------------------------------------------------------------- 地面与道路

func _build_ground() -> void:
	# 雪地：整块大地面，带碰撞
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(860, 560)
	plane.subdivide_width = 1
	ground.mesh = plane
	ground.material_override = _mat("snow_ground")
	ground.position = Vector3(0, 0, -120)
	add_child(ground)

	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)


func _build_residential_street() -> void:
	# 住宅街从商业街路边一直通到最后一块地
	var z_start := ARTERIAL_Z + 5.0
	var z_end := LOTS_START_Z + LOT_COUNT * LOT_WIDTH + 2.0
	var length := z_end - z_start
	var center_z := (z_start + z_end) * 0.5
	# 结冰的路面（只是视觉，碰撞用地面）
	_box(Vector3(ROAD_HALF * 2, 0.02, length), Vector3(0, 0.01, center_z), "road_ice", false)
	var walk_start := ARTERIAL_Z + 8.0
	for side in [-1, 1]:
		# 人行道上被雪盖住的部分略高一点，视觉上做出路沿
		_box(Vector3(2.0, 0.06, z_end - walk_start), Vector3(side * 8.5, 0.03, (walk_start + z_end) * 0.5), "sidewalk", false)
		# 被铲到路边堆起来的雪堤，中间有缺口
		var z := LOTS_START_Z
		while z < z_end - 4.0:
			var seg := _rng.randf_range(6.0, 14.0)
			_snow_bank(Vector3(side * (ROAD_HALF + 0.6), 0, z + seg * 0.5), seg, _rng.randf_range(0.5, 0.9))
			z += seg + _rng.randf_range(1.5, 4.0)
		# 路灯（没电，不亮）和行道树
		var lz := LOTS_START_Z + 2.0
		while lz < z_end - 4.0:
			_street_lamp(Vector3(side * 6.4, 0, lz), side)
			lz += 30.0
		var tz := LOTS_START_Z + 8.0
		while tz < z_end - 4.0:
			_bare_tree(Vector3(side * 6.6, 0, tz + _rng.randf_range(-1.0, 1.0)))
			tz += LOT_WIDTH * 2.0
	# 废弃车辆：大多数停在路边，几辆横七竖八地停在路中间
	var cz := LOTS_START_Z + 4.0
	while cz < z_end - 8.0:
		if _rng.randf() < 0.55:
			var side := -1 if _rng.randf() < 0.5 else 1
			_car(Vector3(side * 3.4, 0, cz), _rng.randf_range(-0.08, 0.08))
		if _rng.randf() < 0.18:
			_car(Vector3(3.65, 0, cz + 3.0), 0.04)
		cz += _rng.randf_range(7.0, 12.0)
	# 芝加哥冬天的老习惯：自己铲干净的路边车位，放把椅子、路锥或者旧洗衣篮占着
	for i in 7:
		var side := -1 if _rng.randf() < 0.5 else 1
		var dz := _rng.randf_range(LOTS_START_Z + 4.0, z_end - 8.0)
		_dibs(Vector3(side * 3.3, 0, dz), side)
	# 车辙里压实后结成的薄冰（四条车辙），再加几片大一点的冻水洼
	_rut_ice(Vector3(0, 0, center_z), length, false)
	for i in 45:
		var side := -1 if _rng.randf() < 0.5 else 1
		_debris(Vector3(side * _rng.randf_range(5.6, 9.5), 0, _rng.randf_range(LOTS_START_Z, z_end - 4)))
	_residential_props(z_start, z_end)


# ---------------------------------------------------------------- 住宅地块

func _build_lot(side: int, index: int) -> void:
	var z0 := LOTS_START_Z + index * LOT_WIDTH
	var zc := z0 + LOT_WIDTH * 0.5
	var front_x := side * (LOT_FRONT + HOUSE_SETBACK)
	if side == 1 and index in VILLA_LOTS:
		if index == VILLA_LOTS[0]:
			villa = Villa.new()
			villa.name = "Villa"
			villa.position = Vector3(LOT_FRONT + HOUSE_SETBACK, 0, z0 + 1.0)
			_map_rect(villa.position+Vector3(Villa.DEPTH/2,0,Villa.WIDTH/2),Villa.DEPTH,Villa.WIDTH,"home")
			add_child(villa)
			villa.build()
			_map_rect(villa.position+Vector3(0,0,12.3),0.4,1.2,"entry")
			player_spawn = villa.player_spawn
		return
	var is_home := false
	_bungalow(front_x, zc, side, is_home)
	if is_home:
		# 玩家出生在家门口的人行道上，面朝商业街方向
		player_spawn = Transform3D(Basis.IDENTITY, Vector3(side * 8.5, 0.1, zc))
	# 芝加哥前院常见的矮铁丝网围栏，门前小路处留出院门
	var door_z := zc - 1.85
	var walk_x0 := side * (LOT_FRONT + 0.1)
	var walk_x1 := front_x - side * 2.95
	_box(Vector3(absf(walk_x1 - walk_x0), 0.03, 1.2), Vector3((walk_x0 + walk_x1) * 0.5, 0.025, door_z), "sidewalk", false)
	if _rng.randf() < 0.7:
		var fx := side * (LOT_FRONT + 0.3)
		_chainlink(fx, z0 + 0.2, door_z - 0.65)
		_chainlink(fx, door_z + 0.65, z0 + LOT_WIDTH - 0.2)


var _cur_finish := "house_wall_0"
var _cur_brick := "brick_0"
var _cur_wall_key := "in_wall"
var shop_log := []           # 每家店 [种类, 楼的变换, 宽度]，检查用
var house_log := []          # 每栋平房 [户型, front_x, zc, side]，检查用
var _style := {}            # 当前这栋平房的装修风格（interior_styles.gd）
var _furnishing := false    # 正在摆家具：家具内部的材质名也按风格替换


func _bungalow(front_x: float, zc: float, side: int, is_home: bool) -> void:
	# 芝加哥砖砌平房：石材地基架高一层、前面带凸窗或平窗、台阶上去是正门
	var depth := 14.0
	var width := 6.4
	var wall_h := _rng.randf_range(3.7, 4.1)
	var cx := front_x + side * depth * 0.5
	_map_rect(Vector3(cx,0,zc),depth,width,"building",["Elm","Ash","Pine","Oak","Birch","Willow","Cedar"][_plan_i%7],"独栋住宅")
	var out := -side                         # 正面朝街的方向（x 轴上的符号）
	var brick := "brick_%d" % _rng.randi_range(0, 3)
	if is_home:
		brick = "brick_home"
	_cur_brick = brick
	var trim: String = ["trim_white", "trim_cream", "trim_green"][_rng.randi_range(0, 2)]
	var base_h := 1.05
	# 地基（浅色石材）和砖墙主体
	_box(Vector3(depth + 0.1, base_h, width + 0.1), Vector3(cx, base_h * 0.5, zc), "limestone", true)
	_bungalow_shell(front_x, zc, side, depth, width, base_h, wall_h, brick)
	# 窗台高度的石材腰线、屋檐下的饰带
	var sill_y := wall_h - 2.2
	# 只围外墙一圈（房子是空心的，整块板会挡住屋里）
	for band in [[0.1, 0.08, sill_y, "limestone"], [0.28, 0.06, wall_h - 0.146, trim]]:
		var bh: float = band[0]
		var bo: float = band[1]
		var by: float = band[2]
		var bk: String = band[3]
		for sv in [-1.0, 1.0]:
			var svv: float = sv
			_box(Vector3(depth + bo, bh, 0.1), Vector3(cx, by, zc + svv * (width + bo) * 0.5), bk, false)
			if bk == "limestone" and svv * side < 0.0:
				continue                     # 正面的腰线等凸窗定了再画（凸窗那段要断开）
			_box(Vector3(0.1, bh, width + bo), Vector3(cx + svv * (depth + bo) * 0.5, by, zc), bk, false)

	# 屋顶：两片斜面加三角山墙，屋脊沿前后方向；斜面上盖一层积雪
	var pitch := deg_to_rad(_rng.randf_range(26.0, 34.0))
	var half := width * 0.5 + 0.4
	var slope_len := half / cos(pitch)
	var rise := (width * 0.5) * tan(pitch)
	var gable := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(width, rise, depth)
	gable.mesh = prism
	gable.material_override = _mat(brick)
	gable.position = Vector3(cx, wall_h + rise * 0.5, zc)
	gable.rotation.y = PI * 0.5
	add_child(gable)
	for s in [-1, 1]:
		var mid := Vector3(cx, wall_h + (width * 0.5 - half * 0.5) * tan(pitch) + 0.08, zc + s * half * 0.5)
		var rot := Vector3(s * pitch, 0, 0)
		_box_rot(Vector3(depth + 0.7, 0.16, slope_len), mid, "roof", rot, true)
		var snow_mid := mid + Vector3.UP * (0.15 / cos(pitch))
		_box_rot(Vector3(depth + 0.75, 0.16, slope_len + 0.12), snow_mid, "snow", rot, true)
		# 屋檐封檐板和排水槽，槽里挂着冰
		var eave_y := wall_h + (width * 0.5 - half) * tan(pitch)
		_box(Vector3(depth + 0.7, 0.2, 0.05), Vector3(cx, eave_y, zc + s * (half + 0.02)), trim, false)
		_box(Vector3(depth + 0.7, 0.12, 0.14), Vector3(cx, eave_y - 0.06, zc + s * (half + 0.1)), "gutter", false)
		for k in 6:
			var ice_len := _rng.randf_range(0.15, 0.55)
			_box(Vector3(0.04, ice_len, 0.04), Vector3(cx + _rng.randf_range(-depth * 0.5, depth * 0.5), eave_y - 0.12 - ice_len * 0.5, zc + s * (half + 0.12)), "ice", false)
		# 落水管（屋子四角）
		for e in [-1, 1]:
			_box(Vector3(0.09, eave_y, 0.09), Vector3(cx + e * (depth * 0.5 + 0.06), eave_y * 0.5, zc + s * (width * 0.5 + 0.08)), "gutter", false)
	# 烟囱（伸出屋顶，顶上有雪）
	var ch_z := zc + (1 if _rng.randf() < 0.5 else -1) * width * 0.22
	var ch_h := rise + 1.3
	var ch_x := front_x + side * depth * _rng.randf_range(0.55, 0.8)
	_box(Vector3(0.75, ch_h - 0.3, 0.9), Vector3(ch_x, wall_h + (ch_h - 0.3) * 0.5, ch_z), brick, true)   # 从天花板上面起，不会戳进屋里
	_box(Vector3(0.85, 0.1, 1.0), Vector3(ch_x, wall_h + ch_h - 0.27, ch_z), "limestone", true)
	_box(Vector3(0.8, 0.14, 0.95), Vector3(ch_x, wall_h + ch_h - 0.15, ch_z), "snow", true)

	# ---- 正面 ----
	var win_y := sill_y + 0.72
	var floor_y := 1.25
	var bay_front := _rng.randf() < 0.6
	if OS.get_environment("HOUSE_DEBUG") != "":
		print("house fx ", front_x, " zc ", zc, " side ", side, " bay ", bay_front)
	var door_z := zc - 1.85
	if bay_front:
		# 芝加哥平房标志性的多边形凸窗
		var bz := zc + 1.15
		var top_y := wall_h - 0.45
		var bh := top_y - base_h
		var fx := front_x + out * 0.8
		# 凸窗是空心的：正面一堵带窗洞的薄墙，两侧斜墙也开洞，屋里的墙在凸窗那段整个打通
		var wb := win_y - 0.65
		var wt := win_y + 0.65
		_holed_wall(Vector3(front_x + out * 0.68, 0, bz - 0.82), Vector3(front_x + out * 0.68, 0, bz + 0.82), base_h, top_y, 0.24, [[0.82, 1.2, wb, wt]], brick, true, "in_trim")
		_holed_wall(Vector3(front_x + out * 0.554, 0, bz - 0.72), Vector3(front_x + out * 0.554, 0, bz + 0.72), floor_y, top_y - 0.06, 0.012, [[0.72, 1.2, wb, wt]], "in_wall", false)
		_box(Vector3(0.85, base_h, 1.65), Vector3(front_x + out * 0.42, base_h * 0.5, bz), "limestone", false)
		_box(Vector3(0.8, 0.2, 1.6), Vector3(front_x + out * 0.4, floor_y - 0.103, bz), "house_floor", true)
		_box(Vector3(0.8, 0.06, 1.6), Vector3(front_x + out * 0.4, top_y - 0.03, bz), "house_ceiling", false)
		_framed_window(Vector3(fx, win_y, bz), Vector3(out, 0, 0), 1.2, 1.3, trim)
		for s in [-1, 1]:
			var p1 := Vector3(front_x, 0, bz + s * 1.5)
			var p2 := Vector3(fx, 0, bz + s * 0.8)
			var dir := p2 - p1
			var yaw := atan2(dir.x, dir.z)
			var mid := (p1 + p2) * 0.5
			var n := Vector3(dir.z, 0, -dir.x).normalized()
			if n.x * out + n.z * s < 0.0:
				n = -n
			_holed_wall(p1 - n * 0.1, p2 - n * 0.1, base_h, top_y, 0.24, [[dir.length() * 0.5, 0.6, wb, wt]], brick, true, "in_trim")
			_holed_wall(p1 - n * 0.226, p2 - n * 0.226, floor_y, top_y - 0.06, 0.012, [[dir.length() * 0.5, 0.6, wb, wt]], "in_wall", false)
			# 斜墙内侧那块三角形的地板和顶
			_box(Vector3(0.53, 0.2, dir.length()), mid + Vector3(0, floor_y - 0.103, 0) - n * 0.265, "house_floor", true, yaw)
			_box(Vector3(0.53, 0.06, dir.length()), mid + Vector3(0, top_y - 0.03, 0) - n * 0.265, "house_ceiling", false, yaw)
			_box(Vector3(0.26, base_h, dir.length()), mid + Vector3(0, base_h * 0.5, 0) - n * 0.1, "limestone", false, yaw)
			_framed_window(mid + Vector3(0, win_y, 0) + n * 0.03, n, 0.6, 1.3, trim)
		# 凸窗顶上的小屋檐和雪
		_box(Vector3(1.05, 0.14, 3.3), Vector3(front_x + out * 0.48, top_y + 0.07, bz), "roof", true)
		_box(Vector3(1.016, 0.16, 3.2), Vector3(front_x + out * 0.48, top_y + 0.224, bz), "snow", true)
		_front_wall(front_x, zc, side, base_h, wall_h, [[1.15, 2.76, base_h, top_y]])
		_box(Vector3(0.25, 0.2, 2.76), Vector3(front_x - out * 0.125, floor_y - 0.1, bz), "house_floor", true)   # 门槛那段铺上地板
		_indoor_zone(Vector3(front_x + out * 0.45, (floor_y + top_y) * 0.5, bz), Vector3(0.8, top_y - floor_y, 2.6), 0.0)
		for seg in [[-width * 0.5 - 0.04, -2.48], [-1.22, -0.35], [2.65, width * 0.5 + 0.04]]:
			var z0: float = seg[0]
			var z1: float = seg[1]
			_box(Vector3(0.1, 0.1, z1 - z0), Vector3(front_x + out * 0.04, sill_y, zc + (z0 + z1) * 0.5), "limestone", false)
	else:
		# 平的正面，一扇大的三联窗
		_framed_window(Vector3(front_x + out * 0.02, win_y, zc + 0.6), Vector3(out, 0, 0), 1.0, 1.4, trim)
		_framed_window(Vector3(front_x + out * 0.02, win_y, zc + 1.8), Vector3(out, 0, 0), 1.0, 1.4, trim)
		_framed_window(Vector3(front_x + out * 0.02, win_y, zc + 3.0 - 0.15), Vector3(out, 0, 0), 0.6, 1.4, trim)
		var wb := win_y - 0.7
		var wt := win_y + 0.7
		_front_wall(front_x, zc, side, base_h, wall_h, [[0.6, 1.0, wb, wt], [1.8, 1.0, wb, wt], [2.85, 0.6, wb, wt]])
		for seg in [[-width*0.5-0.04,-2.48],[-1.22,width*0.5+0.04]]:
			_box(Vector3(0.1,0.1,seg[1]-seg[0]),Vector3(front_x+out*0.04,sill_y,zc+(seg[0]+seg[1])*0.5),"limestone",false)
	# 正门、门框、门上的雨棚
	# 门框（门本身是能开的 Door，在 _bungalow_shell 里）
	_box(Vector3(0.12, 0.14, 1.25), Vector3(front_x + out * 0.03, floor_y + 2.27, door_z), trim, false)
	for s in [-1, 1]:
		_box(Vector3(0.12, 2.2, 0.1), Vector3(front_x + out * 0.03, floor_y + 1.1, door_z + s * 0.56), trim, false)
	_box(Vector3(1.1, 0.1, 1.7), Vector3(front_x + out * 0.55, floor_y + 2.55, door_z), "roof", true)
	_box(Vector3(1.05, 0.14, 1.65), Vector3(front_x + out * 0.55, floor_y + 2.67, door_z), "snow", true)
	for s in [-1, 1]:
		_box_rot(Vector3(0.06, 0.6, 0.06), Vector3(front_x + out * 0.3, floor_y + 2.3, door_z + s * 0.75), trim, Vector3(0, 0, out * 0.7))
	# 门前平台和台阶（台阶是看的，人走的是一块隐形斜坡）
	_box(Vector3(1.3, floor_y, 1.6), Vector3(front_x + out * 0.65, floor_y * 0.5, door_z), "concrete", true)
	_box(Vector3(1.314, 0.1, 1.614), Vector3(front_x + out * 0.65, floor_y + 0.046, door_z), "snow", false)
	var steps := 6
	var run := 0.28
	var rise_s := floor_y / steps
	for k in steps:
		var h := rise_s * (k + 1)
		var d := 1.3 + (steps - 1 - k + 0.5) * run
		_box(Vector3(run, h, 1.45), Vector3(front_x + out * d, h * 0.5, door_z), "concrete", false)
		_box(Vector3(run * 0.9, 0.06, 1.4), Vector3(front_x + out * (d + 0.02), h + 0.02, door_z), "snow", false)
	var ramp_len := steps * run
	var ang := atan2(floor_y, ramp_len)
	var ramp := StaticBody3D.new()
	var rs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(sqrt(ramp_len * ramp_len + floor_y * floor_y), 0.1, 1.4)
	rs.shape = rb
	ramp.add_child(rs)
	ramp.position = Vector3(front_x + out * (1.3 + ramp_len * 0.5), floor_y * 0.5, door_z)
	ramp.rotation.z = ang * out * -1.0
	add_child(ramp)
	# 台阶两侧的铁扶手
	for s in [-1, 1]:
		var rz: float = door_z + s * 0.74
		for d2 in [1.3, 1.3 + ramp_len]:
			var post_h := 0.95 + (floor_y if d2 < 1.4 else 0.0)
			_box(Vector3(0.04, post_h, 0.04), Vector3(front_x + out * d2, post_h * 0.5, rz), "steel_dark", false)
			_box(Vector3(0.13, 0.055, 0.13), Vector3(front_x + out * d2, post_h - 0.93, rz), "steel_dark", false)
		StreetKit.guard(self, Vector3(front_x + out * 1.3, floor_y, rz), Vector3(front_x + out * (1.3 + ramp_len), 0, rz))
		for j in range(1,7):
			var f := j/7.0
			_cylinder(0.014,0.016,0.955,Vector3(front_x+out*(1.3+ramp_len*f),floor_y*(1-f)+0.47,rz),"steel_dark",Vector3.ZERO)
		var rail := _box(Vector3(rb.size.x + 0.1, 0.045, 0.045), Vector3(front_x + out * (1.3 + ramp_len * 0.5), floor_y * 0.5 + 0.95, rz), "steel_dark", false)
		rail.rotation.z = ang * out * -1.0

	# ---- 两侧的窗户和地下室小窗 ----
	for s in [-1, 1]:
		var n := Vector3(0, 0, s)
		for k in 3:
			var wx := cx + side * (k - 1) * 3.8
			_framed_window(Vector3(wx, win_y, zc + s * (width * 0.5 + 0.02)), n, 1.1, 1.3, trim)
			_box(Vector3(0.7, 0.35, 0.06), Vector3(wx + 0.6, 0.55, zc + s * (width * 0.5 + 0.06)), "window", false)
	# 房子周围被风吹起来的雪堆
	_snow_bank(Vector3(front_x + out * 0.6, 0, zc + 1.6), 3.0, 0.5)
	_snow_bank(Vector3(cx, 0, zc + width * 0.5 + 0.5), depth * 0.8, 0.45, true)
	if is_home:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.68, 0.38)
		light.light_energy = 2.2
		light.omni_range = 7.0
		light.shadow_enabled = true
		light.position = Vector3(front_x - side * 0.6, wall_h - 1.6, zc + 1.1)
		add_child(light)


## 平房做成空心的：外墙、地板、天花板、能开的正门，里面按户型隔房间、摆家具。
## 户型三套轮换：A 前厅-卧室-后厨；B 开放客餐厅-两间卧室；C 和 A 一样但被翻得乱七八糟。
## 坐标：u 是从正面往里的深度（0~depth），v 是横向（世界 z 相对 zc 的偏移）。
func _bungalow_shell(front_x: float, zc: float, side: int, depth: float, width: float, base_h: float, wall_h: float, brick: String) -> void:
	var floor_y := 1.25
	var t := 0.25
	var hw := width * 0.5
	var door_v := -1.85
	# 户型和装修：7 种户型，每种配一套自己的装修风格（参考用户给的宜家目录图）
	var plan := _plan_i % 7
	_plan_i += 1
	var st: Dictionary = Styles.STYLES[plan]
	_style = st
	house_log.append([plan, front_x, zc, side])
	_map_rect(Vector3(front_x,0,zc+door_v),0.35,1.05,"entry")
	var H := wall_h - base_h
	var U := func(u: float, v: float, y := 0.0) -> Vector3:
		return Vector3(front_x + side * u, y, zc + v)
	# 外墙：背面、两侧整面；正面在门那里留洞
	_box(Vector3(t, H, width), U.call(depth - t * 0.5, 0.0, base_h + H * 0.5), brick, true)
	# 两侧外墙：每边三个真窗洞（和外面的窗框对齐）
	var win_y := wall_h - 2.2 + 0.72
	var side_holes := []
	for k in 3:
		side_holes.append([depth * 0.5 + (k - 1) * 3.8 - t, 1.1, win_y - 0.65, win_y + 0.65])
	for sv in [-1.0, 1.0]:
		var svv: float = sv
		_holed_wall(U.call(t, svv * (hw - t * 0.5)), U.call(depth - t, svv * (hw - t * 0.5)), base_h, wall_h, t, side_holes, brick, true, "in_trim")
	var d0 := door_v - 0.5
	var d1 := door_v + 0.5
	_box(Vector3(t, H, d0 + hw), U.call(t * 0.5, (-hw + d0) * 0.5, base_h + H * 0.5), brick, true)
	# 门右边那段正面墙由 _front_wall 按窗户布局开洞后再砌
	var top := floor_y + 2.2
	_box(Vector3(t, wall_h - top, 1.0), U.call(t * 0.5, door_v, (wall_h + top) * 0.5), brick, true)
	_box(Vector3(t, floor_y - base_h, 1.0), U.call(t * 0.5, door_v, (floor_y + base_h) * 0.5), brick, true)
	# 地板、天花板、室内墙面
	_box(Vector3(depth - t * 2.0, 0.2, width - t * 2.0), U.call(depth * 0.5, 0.0, floor_y - 0.1), "house_floor", true)
	_box(Vector3(depth - t * 2.0, 0.08, width - t * 2.0), U.call(depth * 0.5, 0.0, wall_h - 0.04), "house_ceiling", false)
	_rng.randi_range(0, 2)    # 保持随机序列不变
	var wall_key := "in_wall"
	_cur_wall_key = wall_key
	_cur_finish=wall_key
	for sv in [-1.0, 1.0]:
		var svv: float = sv
		_holed_wall(U.call(t, svv * (hw - t - 0.01)), U.call(depth - t, svv * (hw - t - 0.01)), floor_y, wall_h - 0.08, 0.02, side_holes, wall_key, false)
	_box(Vector3(0.02, wall_h - floor_y - 0.08, width - t * 2.0 - 0.04), U.call(depth - t - 0.01, 0.0, (wall_h + floor_y - 0.08) * 0.5), wall_key, false)
	# 室内的踢脚线、窗套、窗台和窗饰（窗饰种类按装修风格）
	for sv in [-1.0, 1.0]:
		var svv: float = sv
		_box(Vector3(depth - 2*t, 0.13, 0.04), U.call(depth/2, svv*(hw-t-0.04), floor_y+0.065), "in_trim", false)
		for k in 3:
			var wu := depth * 0.5 + (k - 1) * 3.8
			var edge := svv * (hw - t - 0.075)
			_box(Vector3(1.36, 0.04, 0.17), U.call(wu, svv * (hw - t - 0.085), win_y - 0.63), "in_trim", false)    # 窗台板
			_box(Vector3(1.22, 0.09, 0.025), U.call(wu, svv * (hw - t - 0.03), win_y - 0.7), "in_trim", false)     # 窗台下的裙板
			_box(Vector3(1.36, 0.1, 0.03), U.call(wu, svv * (hw - t - 0.03), win_y + 0.7), "in_trim", false)       # 窗套上框
			for e in [-1.0, 1.0]:
				_box(Vector3(0.08, 1.36, 0.03), U.call(wu + e * 0.62, svv * (hw - t - 0.03), win_y + 0.01), "in_trim", false)
			_box(Vector3(1.12, 0.045, 0.05), U.call(wu, edge, win_y), "in_trim", false)
			_window_dress(U, st["window"], wu, svv, win_y, floor_y, not (svv < 0.0 and k != 1))
	# 能开的正门（没锁）
	var door := Door.new()
	door.position = U.call(t * 0.5, door_v - 0.48, floor_y + 0.01)
	door.rotation.y = -PI * 0.5
	door.setup(0.96, 2.16, _mat("door"), _mat("steel"), false)
	add_child(door)
	_indoor_zone(U.call(depth * 0.5, 0.0, (floor_y + wall_h) * 0.5), Vector3(depth - 0.7, wall_h - floor_y, width - 0.7), 0.0)
	# ---- 户型
	var inner_h := wall_h - floor_y - 0.08
	var face_front := -side * PI * 0.5     # 家具正面朝房子正面
	var face_back := side * PI * 0.5
	var mounts: Array=[]
	var strip:=func(a:Vector3,b:Vector3,n:Vector3):
		var count:=maxi(1,floori(a.distance_to(b)/0.33))
		for i in count:
			mounts.append([a.lerp(b,(i+0.5)/count)+n*0.043+Vector3.UP*(floor_y+1.3),n])
	strip.call(U.call(depth-t,-2.7),U.call(depth-t,2.7),Vector3.LEFT*side)
	for sign_z in [-1,1]:
		for span in [[0.6,2.4],[4.0,6.2],[7.8,10.0],[11.6,13.4]]:
			strip.call(U.call(span[0],sign_z*(hw-t)),U.call(span[1],sign_z*(hw-t)),Vector3.FORWARD*sign_z)
	var iw := func(u0: float, u1: float, v0: float, v1: float) -> void:
		var normal:=Vector3.RIGHT if is_equal_approx(u0,u1) else Vector3.BACK
		for n in [normal,-normal]:
			strip.call(U.call(u0,v0)+n*0.06,U.call(u1,v1)+n*0.06,n)
		_map_rect(U.call((u0+u1)/2,(v0+v1)/2),maxf(0.16,absf(u1-u0)),maxf(0.16,absf(v1-v0)),"partition")
		var trim_size := Vector3(absf(u1-u0)+0.018,0.12,0.161)
		if is_equal_approx(u0,u1): trim_size=Vector3(0.161,0.12,absf(v1-v0)+0.018)
		_box(trim_size,U.call((u0+u1)/2,(v0+v1)/2,floor_y+0.061),"in_trim",false)
		# 一段隔墙：u0==u1 时横着隔（沿 v），否则竖着隔（沿 u）
		if is_equal_approx(u0, u1):
			_box(Vector3(0.12, inner_h, absf(v1 - v0)), U.call(u0, (v0 + v1) * 0.5, floor_y + inner_h * 0.5), wall_key, true)
		else:
			_box(Vector3(absf(u1 - u0), inner_h, 0.12), U.call((u0 + u1) * 0.5, v0, floor_y + inner_h * 0.5), wall_key, true)
	var fy := floor_y
	# 入户壁面、门内收口和隔墙底部踢脚线。
	_box(Vector3(0.022,inner_h,0.6),U.call(t+0.011,-2.65,fy+inner_h/2),wall_key,false)
	_box(Vector3(0.022, wall_h - 0.08 - (fy + 2.2), 1.1), U.call(t + 0.011, door_v + 0.03, (wall_h - 0.08 + fy + 2.2) * 0.5), wall_key, false)   # 门洞上方也刷墙
	for dz in [-0.54,0.54]:
		_box(Vector3(0.049,2.22,0.075),U.call(t+0.027,door_v+dz,fy+1.11),"in_trim",false)
	_box(Vector3(0.05,0.076,1.16),U.call(t+0.028,door_v,fy+2.216),"in_trim",false)
	if plan == 1 or plan == 2:    # 后墙挂衣钩（其他户型后墙靠着床头或柜子）
		_box(Vector3(0.09,0.14,0.52),U.call(depth-t-0.06,0,fy+1.32),"in_trim",false)
		for j in 3:
			_box(Vector3(0.05,0.11,0.036),U.call(depth-t-0.13,-0.16+j*0.16,fy+1.31),"steel",false)
	# 窗下暖气、阀门和回水管。
	for u in [3.2,10.8]:
		_box(Vector3(1.15,0.36,0.12),U.call(u,-2.82,fy+0.28),"steel",true)
		for j in 11:
			_box(Vector3(0.074,0.43,0.17),U.call(u-0.5+j*0.1,-2.79,fy+0.29),"in_radiator",false)
		for end in [-1,1]:
			_box(Vector3(0.04,0.35,0.04),U.call(u+end*0.53,-2.78,fy+0.175),"steel_dark",false)
	if plan == 0:
		iw.call(5.2, 5.2, -hw + t, -2.3)
		iw.call(5.2, 5.2, -1.3, hw - t)
		iw.call(5.2, 7.0, -1.2, -1.2)
		iw.call(8.0, 10.0, -1.2, -1.2)
		iw.call(10.0, 10.0, -1.5, hw - t)
		iw.call(10.0, 10.0, -hw + t, -2.6)
	elif plan==2:
		iw.call(4.55,4.55,-0.98,hw-t)
		iw.call(9.48,9.48,-hw+t,-2.43)
		iw.call(9.48,9.48,-1.21,hw-t)
	elif plan==3:
		iw.call(1.55,4.62,-0.82,-0.82)
		iw.call(4.62,4.62,-0.82,0.29)
		iw.call(4.62,4.62,1.61,hw-t)
		iw.call(8.85,8.85,-hw+t,-0.78)
		iw.call(8.85,8.85,0.61,hw-t)
	elif plan == 1:
		iw.call(7.88,7.88,-hw+t,-0.63)
		iw.call(7.88,7.88,0.63,hw-t)
		for edge in [-0.63,0.63]:
			iw.call(7.88,8.83,edge,edge)
			iw.call(10.03,depth-t,edge,edge)
	elif plan == 4:
		# 长廊式：门这一侧一条走廊通到底，另一侧前厅、餐厅、卧室一字排开
		iw.call(4.6, 4.6, -1.45, hw - t)
		iw.call(9.4, 9.4, -1.45, hw - t)
		iw.call(4.6, 5.6, -1.45, -1.45)
		iw.call(6.6, 11.0, -1.45, -1.45)
		iw.call(12.0, depth - t, -1.45, -1.45)
	elif plan == 5:
		# 前面一整间开放的客厅+餐厅+厨房，后面卫生间和卧室各一个门洞
		iw.call(9.5, 9.5, -hw + t, -1.9)
		iw.call(9.5, 9.5, -1.0, 1.0)
		iw.call(9.5, 9.5, 1.9, hw - t)
		iw.call(9.5, depth - t, 0.0, 0.0)
	else:
		# 三间正对着打通：起居 | 餐厨 | 卧室
		iw.call(4.6, 4.6, -hw + t, -1.0)
		iw.call(4.6, 4.6, 1.0, hw - t)
		iw.call(9.3, 9.3, -hw + t, -0.5)
		iw.call(9.3, 9.3, 0.5, hw - t)
	var ceil_y := wall_h - 0.08
	var furnish:=func():
		_style = st
		_furnishing = true
		sk.panel_lights.clear()
		var wild := plan == 2
		var chairs := func(c: Vector3, du: float, dv: float) -> void:
			# 餐桌两长边各两把椅子（桌子长边沿 u）
			for a in [-du, du]:
				for b in [-1.0, 1.0]:
					sk.dining_chair(c + Vector3(side * a, 0, b * dv), 0.0 if b < 0.0 else PI, "wood_dark", "in_seat")
		if plan == 0:
			# 暖杏皮沙发：前厅客厅、中间卧室、后面厨房餐桌
			_rug(U.call(3.0, 1.35, fy), 0.0, 2.5, 1.9)
			sk.sofa(U.call(3.0, 2.4, fy), PI, 2.0, "fabric_green")
			_cushions(U.call(3.0, 2.4, fy), PI, 0.7, 0.72, -0.08, -0.25)
			sk.coffee_table(U.call(3.0, 1.2, fy), 0.0, 1.1, 0.6, "wood_plain")
			sk.tv_stand(U.call(4.45, -2.6, fy), 0.0, 1.0, 0.55, 0.45)
			sk.crt_tv(U.call(4.45, -2.6, fy + 0.55), 0.0)
			sk.armchair(U.call(1.2, 1.9, fy), PI * 0.75 if side > 0 else -PI * 0.75, "leather")
			sk.floor_lamp(U.call(0.6, 2.7, fy))
			sk.bookshelf(U.call(4.95, 1.55, fy), face_front, 1.3, 2.0, 0.34, "wood_dark", _rng.randi())
			_art(U.call(1.6, 2.92, fy + 1.6), PI, 0.6, 0.75)
			_plant(U.call(0.6, -0.6, fy))
			_plant(U.call(4.85, 0.3, fy))
			sk.bed(U.call(8.3, 1.2, fy), face_front, 1.5, 2.0, "in_bedding")
			_cushions(U.call(8.3, 1.2, fy), face_front, 1.0, 0.76, -0.66, -0.35)
			sk.nightstand(U.call(9.6, 2.5, fy), face_front)
			sk.table_lamp(U.call(9.6, 2.5, fy + 0.57))
			sk.dresser(U.call(5.95, 2.6, fy), PI, 1.0, 0.85, 0.45)
			_art(U.call(9.93, 1.2, fy + 1.55), face_front, 0.9, 0.6)
			sk.kitchen_run(U.call(13.4, 0.6, fy), face_front, 3.6, 0.62, true, true, true)
			sk.fridge(U.call(13.35, -2.3, fy), face_front)
			sk.dining_table(U.call(11.6, 1.2, fy), 0.0, 1.2, 0.8, "wood_plain")
			for dv in [0.5, 1.9]:
				var dvv: float = dv
				sk.dining_chair(U.call(11.6, dvv, fy), 0.0 if dvv < 1.0 else PI, "wood_dark", "in_seat")
			_pendant(U.call(11.6, 1.2, ceil_y), 0.9)
		elif plan == 2:
			# 黄白格子：前店式修理间、通透餐厨和后卧。正门至后门洞留直通走道。
			sk.desk(U.call(2.1,2.49,fy),PI,1.7,0.72)
			sk.office_chair(U.call(2.15,1.56,fy),0.35)
			_art(U.call(1.4, 2.92, fy + 1.65), PI, 0.6, 0.8)
			sk.bookshelf(U.call(4.27,1.3,fy),face_front,1.82,2.04,0.38,"wood",47)
			sk.kitchen_run(U.call(4.98,0.94,fy),face_back,3.56,0.64,true,true,true)
			sk.dining_table(U.call(7.45,1.15,fy),0,1.54,0.83)
			for z in [0.41,1.89]:
				sk.dining_chair(U.call(7.45,z,fy),0 if z<1 else PI, "wood_dark", "in_seat")
			sk.bed(U.call(12.35,1.52,fy),face_front,1.6,2.05,"in_bedding")
			_cushions(U.call(12.35,1.52,fy), face_front, 1.2, 0.76, -0.7, -0.35)
			sk.dresser(U.call(10.04,1.58,fy),face_back,1.55,0.92,0.55,"wood_plain")
			sk.table_lamp(U.call(10.04,1.1,fy+0.92))
			sk.wardrobe(U.call(13.37,-1.55,fy),face_front,1.7,2.06,0.6)
		elif plan == 3:
			# 蓝绿阁楼：前厅厨房、带储物壁的起居室和后部双床休息间。
			sk.kitchen_run(U.call(2.55,2.53,fy),PI,3.36,0.6,true,true,false)
			sk.console_table(U.call(2.89,-0.54,fy),0,1.85,0.4)
			_rug(U.call(6.65, 1.3, fy), 0.0, 2.4, 1.8)
			sk.sofa(U.call(6.62,2.4,fy),PI,2.18,"fabric_green")
			_cushions(U.call(6.62,2.4,fy), PI, 0.9, 0.72, -0.08, -0.25)
			sk.coffee_table(U.call(6.65,1.33,fy),0,1.32,0.56)
			sk.armchair(U.call(7.95, 0.9, fy), face_front, "leather")
			sk.floor_lamp(U.call(5.2, 2.6, fy))
			sk.bookshelf(U.call(8.52,-1.94,fy),face_front,1.62,1.9,0.4,"wood_dark",22)
			_art(U.call(4.69, 2.25, fy + 1.5), face_back, 0.7, 0.5)
			_plant(U.call(4.9, -0.4, fy))
			_plant(U.call(8.5, 2.7, fy))
			for z in [-1.79,1.79]:
				sk.bed(U.call(11.94,z,fy),face_front,1.12,2.07,"in_bedding")
				_cushions(U.call(11.94,z,fy), face_front, 0.6, 0.76, -0.7, -0.35)
				sk.nightstand(U.call(13.34,z,fy),face_front)
			sk.desk(U.call(13.31,0,fy),face_front,1.64,0.62)
			sk.office_chair(U.call(12.5,0,fy),face_back)
		elif plan == 1:
			# 黑白现代：前面开放的客厅 + 餐厅 + 靠墙的厨房，后面两间卧室
			sk.sofa(U.call(2.2, 2.4, fy), PI, 2.2, "fabric_green")
			_cushions(U.call(2.2, 2.4, fy), PI, 0.8, 0.72, -0.08, -0.25)
			sk.coffee_table(U.call(2.2, 1.2, fy), 0.0, 1.0, 0.55)
			sk.tv_stand(U.call(2.2, -0.3, fy), 0.0, 1.1, 0.5, 0.42)
			sk.crt_tv(U.call(2.2, -0.3, fy + 0.5), 0.0)
			sk.floor_lamp(U.call(0.6, 1.4, fy))
			sk.bookshelf(U.call(4.6, 2.75, fy), PI, 1.0, 1.9, 0.32, "wood", _rng.randi())
			sk.dining_table(U.call(5.6, -0.6, fy), PI * 0.5, 1.4, 0.85)
			for du in [-0.65, 0.65]:
				for dv in [-0.35, 0.35]:
					sk.dining_chair(U.call(5.6 + du, -0.6 + dv, fy), face_back if du < 0.0 else face_front, "wood_dark", "in_seat")
			_pendant(U.call(5.6, -0.6, ceil_y), 0.9)
			sk.kitchen_run(U.call(5.6, -2.65, fy), 0.0, 2.8, 0.6, true, true, false)
			_art(U.call(7.81, 1.8, fy + 1.45), face_front, 1.1, 0.8)
			_plant(U.call(0.6, 2.6, fy))
			_plant(U.call(3.9, 2.6, fy))
			_plant(U.call(8.3, 2.6, fy))
			sk.bed(U.call(11.5, 1.7, fy), face_back, 1.4, 2.0, "in_bedding")
			sk.nightstand(U.call(13.2, 2.7, fy), face_front)
			sk.bed(U.call(11.0, -2.15, fy), face_back, 1.0, 1.9, "in_bedding")
			sk.wardrobe(U.call(13.4, -1.6, fy), face_front, 1.0, 1.9, 0.55)
		elif plan == 4:
			# 樱桃木书房：走廊一侧通到底；前厅是书房起居，中间樱桃木餐厅，后面卧室，走廊尽头小厨房
			_rug(U.call(2.3, 0.75, fy), 0.0, 2.4, 2.0)
			sk.coffee_table(U.call(2.3, 0.75, fy), 0.0, 1.0, 0.55)
			sk.armchair(U.call(2.3, 2.15, fy), PI, "fabric_green")
			sk.armchair(U.call(2.3, -0.65, fy), 0.0, "fabric_green")
			sk.floor_lamp(U.call(1.1, 2.55, fy))
			for vv in [0.15, 1.85]:
				sk.bookshelf(U.call(4.33, vv, fy), face_front, 1.5, 2.0, 0.36, "wood", _rng.randi())
			_art(U.call(1.5, 2.92, fy + 1.6), PI, 0.75, 0.55)
			_plant(U.call(0.6, 2.6, fy))
			_rug(U.call(7.0, 0.75, fy), 0.0, 2.7, 2.2)
			sk.dining_table(U.call(7.0, 0.75, fy), 0.0, 1.6, 0.9)
			chairs.call(U.call(7.0, 0.75, fy), 0.4, 0.72)
			_pendant(U.call(7.0, 0.75, ceil_y), 1.0)
			sk.bookshelf(U.call(9.15, 1.6, fy), face_front, 1.0, 1.95, 0.36, "wood_dark", _rng.randi())
			sk.console_table(U.call(4.86, 1.6, fy), face_back, 1.2, 0.4)
			_art(U.call(4.67, 1.6, fy + 1.55), face_back, 0.8, 0.6)
			sk.bed(U.call(12.7, 0.9, fy), face_front, 1.5, 2.0, "in_bedding")
			sk.nightstand(U.call(13.45, 1.95, fy), face_front)
			sk.nightstand(U.call(13.45, -0.15, fy), face_front)
			sk.table_lamp(U.call(13.45, 1.95, fy + 0.57))
			sk.wardrobe(U.call(9.76, 2.25, fy), face_back, 1.2, 2.0, 0.6, "wood_dark")
			_art(U.call(13.72, 0.9, fy + 1.55), face_front, 0.9, 0.55)
			sk.kitchen_run(U.call(12.55, -2.62, fy), 0.0, 2.1, 0.6, true, true, false)
		elif plan == 5:
			# 白色餐厅：前面开放的客厅+餐厅+厨房，后面卫生间和卧室
			_rug(U.call(1.3, 1.5, fy), 0.0, 2.2, 1.6)
			sk.sofa(U.call(1.25, 2.45, fy), PI, 2.0, "fabric_green")
			_cushions(U.call(1.25, 2.45, fy), PI, 0.6, 0.72, -0.08, -0.25)
			sk.coffee_table(U.call(1.3, 1.45, fy), 0.0, 1.0, 0.55)
			sk.armchair(U.call(1.3, -0.15, fy), 0.0, "fabric_green")
			sk.console_table(U.call(5.1, 2.72, fy), PI, 1.4, 0.4)
			_art(U.call(5.1, 2.92, fy + 1.6), PI, 0.8, 0.6)
			_rug(U.call(6.8, 0.4, fy), 0.0, 2.4, 2.0)
			sk.dining_table(U.call(6.8, 0.4, fy), 0.0, 1.3, 0.85)
			chairs.call(U.call(6.8, 0.4, fy), 0.35, 0.68)
			_pendant(U.call(6.8, 0.4, ceil_y), 0.95)
			sk.kitchen_run(U.call(9.13, 0.0, fy), face_front, 1.9, 0.62, true, true, true)
			sk.fridge(U.call(9.1, -2.45, fy), face_front)
			_plant(U.call(0.6, -0.9, fy))
			_plant(U.call(3.0, 2.7, fy))
			_plant(U.call(4.3, -2.55, fy))
			_plant(U.call(8.4, 2.6, fy))
			_plant(U.call(13.3, 0.45, fy))
			sk.bathtub(U.call(13.37, -1.95, fy), PI * 0.5, 1.6, 0.72)
			sk.toilet(U.call(11.6, -0.42, fy), PI)
			sk.vanity(U.call(12.4, -2.66, fy), 0.0, 0.8)
			sk.bed(U.call(12.7, 1.55, fy), face_front, 1.4, 2.0, "in_bedding")
			_cushions(U.call(12.7, 1.55, fy), face_front, 0.9, 0.76, -0.66, -0.35)
			sk.nightstand(U.call(13.45, 2.6, fy), face_front)
			sk.table_lamp(U.call(13.45, 2.6, fy + 0.57))
			sk.wardrobe(U.call(10.8, 0.4, fy), 0.0, 1.2, 1.9, 0.6)
			_art(U.call(13.72, 1.55, fy + 1.55), face_front, 0.8, 0.5)
		else:
			# 淡蓝墙纸：起居（钢琴） | 餐厨 | 卧室，三间正对着打通
			sk.sofa(U.call(4.07, -1.95, fy), face_front, 1.8, "fabric_green")
			_cushions(U.call(4.07, -1.95, fy), face_front, 0.5, 0.72, -0.08, -0.25)
			sk.coffee_table(U.call(3.0, -1.95, fy), face_front, 1.0, 0.55)
			sk.piano(U.call(4.24, 1.8, fy), face_front, 1.4)
			sk.floor_lamp(U.call(4.3, 2.75, fy))
			_art(U.call(4.53, -1.95, fy + 1.55), face_front, 1.0, 0.6)
			_plant(U.call(0.6, 2.6, fy))
			sk.kitchen_run(U.call(5.55, -2.62, fy), 0.0, 1.5, 0.6, true, false, true)
			sk.kitchen_run(U.call(8.4, -2.62, fy), 0.0, 1.4, 0.6, false, true, true)
			sk.fridge(U.call(8.9, 2.5, fy), face_front)
			sk.dining_table(U.call(7.0, 1.5, fy), 0.0, 1.3, 0.8)
			chairs.call(U.call(7.0, 1.5, fy), 0.35, 0.65)
			_pendant(U.call(7.0, 1.5, ceil_y), 0.95)
			sk.bed(U.call(12.7, 0.0, fy), face_front, 1.5, 2.0, "in_bedding")
			_cushions(U.call(12.7, 0.0, fy), face_front, 1.0, 0.76, -0.66, -0.35)
			for vv in [-1.05, 1.05]:
				sk.nightstand(U.call(13.45, vv, fy), face_front)
				sk.table_lamp(U.call(13.45, vv, fy + 0.57))
			sk.wardrobe(U.call(9.67, 2.3, fy), face_back, 1.2, 2.0, 0.6)
			sk.dresser(U.call(9.6, -2.0, fy), face_back, 1.2, 0.85, 0.45)
			_art(U.call(13.72, 0.0, fy + 1.6), face_front, 0.9, 0.6)
		# 每个房间的顶灯（餐桌上方的吊灯在上面各户型里单独挂）
		var ceil_lights := [
			[[2.7, 0.0, ""], [7.6, 0.9, ""], [7.6, -2.1, "flush"], [12.0, -1.5, "flush"]],
			[[2.8, 1.2, ""], [10.9, 1.8, ""], [10.9, -1.8, ""], [11.4, 0.0, "flush"], [9.4, 0.0, "flush"]],
			[[2.4, 0.9, ""], [7.0, -0.8, ""], [11.6, 0.0, ""], [2.4, -2.0, "flush"]],
			[[3.1, 1.0, ""], [2.4, -1.9, "flush"], [6.7, 0.0, ""], [11.3, 0.0, ""]],
			[[2.4, 0.75, ""], [11.6, 0.75, ""], [2.6, -2.2, "flush"], [7.0, -2.2, "flush"], [11.6, -2.2, "flush"]],
			[[2.4, 0.0, ""], [11.6, -1.5, "flush"], [11.6, 1.5, ""], [8.4, -1.9, "flush"]],
			[[2.4, 0.0, ""], [7.0, -1.7, "flush"], [11.5, 0.0, ""]],
		]
		for cl in ceil_lights[plan]:
			_room_light(U.call(cl[0], cl[1], ceil_y), fy, cl[2])
		if wild:
			# 被翻过的屋子：抽屉里的东西撒了一地，椅子倒了，纸箱乱扔
			for k in 6:
				var p: Vector3 = U.call(_rng.randf_range(5.55,8.82), _rng.randf_range(-2.69,-2.35), fy)
				sk.begin(p, _rng.randf() * TAU)
				if _rng.randf() < 0.5:
					sk.box_open(Vector3(0.45, 0.32, 0.4), Vector3.ZERO, 0.0, _rng.randf() < 0.5)
				else:
					sk.part(Vector3(0.3, 0.02, 0.22), Vector3(0, 0.02, 0), "goods_4", 0.004)
			sk.dining_chair(U.call(1.55, -0.21, fy), 1.3, "wood_dark", "in_seat")
			var tipped: Node3D = sk._root
			tipped.rotation.z = PI * 0.5
			tipped.position.y += 0.25
		for index in sk.panel_lights.size():
			var sw:=preload("res://scripts/world/lamp_switch.gd").new()
			sw.mounts=mounts
			sw.position=U.call(0,0,-10-index)
			sk.host.add_child(sw)
			sw.setup(self,sk.panel_lights[index],index)
		sk.panel_lights.clear()
		_furnishing = false
	district.schedule(Vector3(front_x,0,zc),furnish)


## 一堵带矩形洞口的墙：从 a 到 b（世界坐标，y 忽略），高度 y0~y1，厚 thick。
## holes：[离 a 的距离(洞口中心), 洞宽, 洞底 y, 洞顶 y]，互相不重叠。
func _holed_wall(a: Vector3, b: Vector3, y0: float, y1: float, thick: float, holes: Array, mat: String, collide := true, lining := "") -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := d.length()
	var pivot := Node3D.new()
	pivot.position = Vector3((a.x + b.x) * 0.5, 0, (a.z + b.z) * 0.5)
	pivot.rotation.y = atan2(-d.z, d.x)       # 本地 X 沿着墙
	add_child(pivot)
	var sorted := holes.duplicate()
	sorted.sort_custom(func(p, q): return p[0] < q[0])
	var cur := -length * 0.5
	var piece := func(x0: float, x1: float, b0: float, b1: float) -> void:
		if x1 - x0 > 0.005 and b1 - b0 > 0.005:
			_box(Vector3(x1 - x0, b1 - b0, thick), Vector3((x0 + x1) * 0.5, (b0 + b1) * 0.5, 0), mat, collide, 0.0, pivot)
	for h in sorted:
		var hx: float = h[0] - length * 0.5
		var hw: float = h[1] * 0.5
		var hb: float = h[2]
		var ht: float = h[3]
		piece.call(cur, hx - hw, y0, y1)
		piece.call(hx - hw, hx + hw, y0, hb)
		piece.call(hx - hw, hx + hw, ht, y1)
		cur = hx + hw
		if lining != "":
			# 窗洞四周包木套（芝加哥老平房的深色橡木），不露砖
			for e in [-1.0, 1.0]:
				_box(Vector3(0.025, ht - hb, thick + 0.004), Vector3(hx + e * (hw - 0.0125), (hb + ht) * 0.5, 0), lining, false, 0.0, pivot)
			_box(Vector3(hw * 2.0, 0.025, thick + 0.004), Vector3(hx, ht - 0.0125, 0), lining, false, 0.0, pivot)
			if hb > y0 + 0.01:
				_box(Vector3(hw * 2.0, 0.03, thick + 0.004), Vector3(hx, hb + 0.015, 0), lining, false, 0.0, pivot)
	piece.call(cur, length * 0.5, y0, y1)


## 侧墙窗户的室内窗饰，种类按装修风格。U 是 _bungalow_shell 的坐标换算，wu 窗中心，svv 哪面侧墙（±1）。
## long：窗下没有暖气片，窗帘可以垂到地面。
func _window_dress(U: Callable, kind: String, wu: float, svv: float, win_y: float, fy: float, long: bool) -> void:
	var P := func(du: float, off: float, y: float) -> Vector3:
		return U.call(wu + du, svv * (2.93 - off), y)     # off：离墙面多远
	var top := win_y + 0.65
	var bot := win_y - 0.65
	var c := "in_curtain"
	match kind:
		"roman":
			# 罗马帘：拉到上面三分之一，下沿叠成三道褶
			_box(Vector3(1.24, 0.05, 0.07), P.call(0, 0.06, top + 0.06), "in_trim", false)
			_box(Vector3(1.18, 0.36, 0.012), P.call(0, 0.05, top - 0.15), c, false)
			for k in 3:
				_box(Vector3(1.18, 0.08, 0.05), P.call(0, 0.07, top - 0.36 + k * 0.075), c, false)
		"venetian":
			# 白色铝百叶，全放下，叶片之间透光
			_box(Vector3(1.16, 0.045, 0.055), P.call(0, 0.05, top + 0.03), "in_trim", false)
			for k in 23:
				_box(Vector3(1.1, 0.005, 0.046), P.call(0, 0.05, top - 0.03 - k * 0.056), c, false)
			for du in [-0.38, 0.38]:
				_box(Vector3(0.005, 1.3, 0.005), P.call(du, 0.05, win_y - 0.01), "in_trim", false)
		"roller":
			# 印花卷帘，放下一半
			_box(Vector3(1.2, 0.065, 0.065), P.call(0, 0.06, top + 0.05), "in_trim", false)
			_box(Vector3(1.12, 0.6, 0.006), P.call(0, 0.06, top - 0.28), c, false)
			_box(Vector3(1.14, 0.025, 0.02), P.call(0, 0.06, top - 0.59), "in_trim", false)
			_box(Vector3(0.012, 0.25, 0.012), P.call(0.3, 0.06, top - 0.72), "in_trim", false)
		"tab":
			# 鲜黄色吊环帘，两边各一幅，垂到窗台下
			var ry := top + 0.13
			var low := bot - 0.1
			_box(Vector3(1.72, 0.022, 0.022), P.call(0, 0.15, ry), "in_trim", false)
			for e in [-1.0, 1.0]:
				_box(Vector3(0.03, 0.03, 0.03), P.call(e * 0.87, 0.15, ry), "in_trim", false)
				for j in 4:
					var du: float = e * (0.52 + j * 0.075)
					_box(Vector3(0.078, ry - low - 0.03, 0.02), P.call(du, 0.14 + 0.02 * (j % 2), (ry - 0.03 + low) * 0.5), c, false)
					_box(Vector3(0.03, 0.06, 0.03), P.call(du, 0.15, ry - 0.005), c, false)
		"cafe":
			# 半截纱帘（只挡下半扇）+ 顶上一道短帷幔
			_box(Vector3(1.12, 0.012, 0.012), P.call(0, 0.04, win_y + 0.02), "in_trim", false)
			for j in 10:
				var du := -0.5 + j * 0.111
				_box(Vector3(0.115, 0.64, 0.01), P.call(du, 0.035 + 0.012 * (j % 2), win_y - 0.3), c, false)
				_box(Vector3(0.115, 0.17, 0.01), P.call(du, 0.035 + 0.012 * (j % 2), top - 0.08), c, false)
		"sheer", "drape":
			var heavy := kind == "drape"
			var ry := top + 0.14
			var low := fy + 0.02 if long else bot - 0.12
			var th := 0.034 if heavy else 0.012
			_box(Vector3(1.7, 0.025, 0.025), P.call(0, 0.17, ry), "brass" if heavy else "in_trim", false)
			for e in [-1.0, 1.0]:
				if heavy:
					_box(Vector3(0.05, 0.05, 0.05), P.call(e * 0.87, 0.17, ry), "brass", false)
				for j in 5:
					_box(Vector3(0.072, ry - low, th), P.call(e * (0.47 + j * 0.068), 0.16 + th * (j % 2), (ry + low) * 0.5), c, false)
				if heavy:
					_box(Vector3(0.36, 0.04, 0.07), P.call(e * 0.62, 0.2, win_y - 0.25), "brass", false)   # 绑带
			if heavy:
				_box(Vector3(1.86, 0.24, 0.09), P.call(0, 0.2, ry + 0.02), c, false)   # 帘头盒
			else:
				for j in 22:
					_box(Vector3(0.078, 0.2, 0.012), P.call(-0.8 + j * 0.0762, 0.18 + 0.012 * (j % 2), ry - 0.08), c, false)


## 地毯（这套风格没有地毯就不铺）
func _rug(c: Vector3, yaw: float, w: float, d: float) -> void:
	if _style.get("in_rug", "") == "":
		return
	_box(Vector3(w, 0.012, d), c + Vector3(0, 0.006, 0), "in_rug", false, yaw)


## 沙发或床上的一排彩色靠垫（颜色来自风格的 cushions）。本地坐标同家具：+Z 朝前。
func _cushions(pos: Vector3, yaw: float, span: float, y: float, z: float, lean: float) -> void:
	var keys: Array = _style.get("cushions", [])
	if keys.is_empty():
		return
	sk.begin(pos, yaw)
	var n := keys.size()
	for i in n:
		var x := -span * 0.5 + span * (i + 0.5) / n
		sk.part(Vector3(0.4, 0.4, 0.12), Vector3(x, y, z), keys[i], 0.06, Vector3(lean, 0, _rng.randf_range(-0.15, 0.15)))


## 墙上的装饰画：画框（家具木色）+ 卡纸 + 几块风格配色的色块构图。pos 是画的中心，+Z 朝屋里。
func _art(pos: Vector3, yaw: float, w: float, h: float) -> void:
	var cols: Array = _style.get("art", [])
	sk.begin(pos, yaw)
	sk.part(Vector3(w, h, 0.03), Vector3(0, 0, 0.015), "wood_dark", 0.004)
	sk.part(Vector3(w - 0.07, h - 0.07, 0.01), Vector3(0, 0, 0.032), "fab_linen", 0.002)
	var cw := w - 0.16
	var ch := h - 0.16
	for i in cols.size():
		var rw := cw * _rng.randf_range(0.25, 0.6)
		var rh := ch * _rng.randf_range(0.25, 0.6)
		var x := _rng.randf_range(-cw + rw, cw - rw) * 0.5
		var y := _rng.randf_range(-ch + rh, ch - rh) * 0.5
		sk.part(Vector3(rw, rh, 0.006), Vector3(x, y, 0.039 + i * 0.001), cols[i], 0.002)


## 吊灯：餐桌上方垂下来，造型按装修风格（STYLES 里的 "ceiling"）
func _pendant(ceiling: Vector3, drop: float) -> void:
	_ceiling_light(ceiling, str(_style.get("ceiling", "drum")), drop)


## 房间中央的顶灯：吊杆长度按层高自动缩短，灯底离地至少 2.1 米，不碰头
func _room_light(ceiling: Vector3, floor_y: float, kind := "") -> void:
	if kind == "":
		kind = str(_style.get("ceiling", "drum"))
	var room := ceiling.y - floor_y
	var body := {"drum": 0.24, "dome": 0.2, "enamel": 0.22, "globe": 0.36, "chandelier": 0.42, "paper": 0.46, "bowl": 0.16, "flush": 0.1}
	var drop := clampf(room - 2.0 - float(body.get(kind, 0.25)), 0.0, 0.45)
	if room - float(body.get(kind, 0.25)) < 1.95:
		kind = "flush"     # 层高实在太低挂不下才换吸顶灯
		drop = 0.0
	_ceiling_light(ceiling, kind, drop)


func _sphere(r: float, pos: Vector3, key: String, h := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 if h < 0.0 else h
	sm.radial_segments = 24
	sm.rings = 12
	mi.mesh = sm
	mi.material_override = _mat(key)
	mi.position = pos
	sk._root.add_child(mi)
	return mi


## 七种顶灯 + 吸顶灯。原点在天花板，往下是 -y；drop = 吊杆/吊链长度
func _ceiling_light(ceiling: Vector3, kind: String, drop: float) -> void:
	sk.begin(ceiling, _rng.randf() * TAU)
	var metal := "brass"       # 风格里 brass 会换成镀铬/黑漆/黄漆
	var y := -drop
	if kind != "flush":
		# 吸顶盘 + 吊杆
		sk.cyl(0.06, 0.065, 0.025, Vector3(0, -0.0125, 0), metal, 16)
		if drop > 0.03:
			sk.cyl(0.006, 0.006, drop, Vector3(0, -drop * 0.5, 0), metal if kind != "paper" else "plastic_black", 6)
	match kind:
		"drum":
			# 布艺鼓形灯罩，底部乳白扩散板
			sk.cyl(0.018, 0.018, 0.04, Vector3(0, y - 0.02, 0), metal, 8)
			sk.cyl(0.25, 0.25, 0.22, Vector3(0, y - 0.15, 0), "lamp_shade", 32)
			sk.cyl(0.252, 0.252, 0.012, Vector3(0, y - 0.044, 0), metal, 32)
			sk.cyl(0.252, 0.252, 0.012, Vector3(0, y - 0.256, 0), metal, 32)
			sk.cyl(0.235, 0.235, 0.004, Vector3(0, y - 0.24, 0), "lamp_opal", 32)
			sk.lamp_light(Vector3(0, y - 0.32, 0), 2.0, 6.0)
		"dome":
			# 黑色金属锥形罩，下面露灯泡
			sk.cyl(0.03, 0.03, 0.05, Vector3(0, y - 0.025, 0), "f_black_lacq", 12)
			sk.cyl(0.03, 0.1, 0.06, Vector3(0, y - 0.08, 0), "f_black_lacq", 24)
			sk.cyl(0.1, 0.24, 0.1, Vector3(0, y - 0.16, 0), "f_black_lacq", 32)
			sk.cyl(0.24, 0.245, 0.01, Vector3(0, y - 0.215, 0), "chrome", 32)
			_sphere(0.045, Vector3(0, y - 0.17, 0), "lamp_bulb")
			sk.cyl(0.22, 0.22, 0.002, Vector3(0, y - 0.2, 0), "lamp_bulb", 32)
			sk.lamp_light(Vector3(0, y - 0.3, 0), 2.0, 6.0)
		"enamel":
			# 黄色搪瓷工厂罩：圆顶 + 外翻的边
			_sphere(0.045, Vector3(0, y - 0.03, 0), "f_yellow")
			sk.cyl(0.04, 0.12, 0.09, Vector3(0, y - 0.1, 0), "f_yellow", 28)
			sk.cyl(0.12, 0.27, 0.08, Vector3(0, y - 0.185, 0), "f_yellow", 32)
			sk.cyl(0.27, 0.28, 0.012, Vector3(0, y - 0.23, 0), "f_white_lacq", 32)
			_sphere(0.05, Vector3(0, y - 0.18, 0), "lamp_bulb")
			sk.cyl(0.25, 0.25, 0.002, Vector3(0, y - 0.222, 0), "lamp_bulb", 32)
			sk.lamp_light(Vector3(0, y - 0.32, 0), 2.0, 6.0)
		"globe":
			# 乳白玻璃球 + 灯座
			sk.cyl(0.035, 0.05, 0.05, Vector3(0, y - 0.025, 0), metal, 16)
			sk.cyl(0.055, 0.055, 0.02, Vector3(0, y - 0.06, 0), metal, 16)
			_sphere(0.17, Vector3(0, y - 0.22, 0), "lamp_opal")
			sk.lamp_light(Vector3(0, y - 0.24, 0), 2.1, 6.0)
		"chandelier":
			# 黄铜五臂吊灯，每臂一个奶油色小灯罩
			sk.cyl(0.014, 0.014, 0.18, Vector3(0, y - 0.09, 0), "brass", 8)
			_sphere(0.05, Vector3(0, y - 0.22, 0), "brass")
			sk.cyl(0.03, 0.012, 0.08, Vector3(0, y - 0.3, 0), "brass", 12)
			_sphere(0.018, Vector3(0, y - 0.35, 0), "brass")
			for i in 5:
				var a := TAU * i / 5.0
				var dir := Vector3(cos(a), 0, sin(a))
				var tip := dir * 0.3 + Vector3(0, y - 0.2, 0)
				# 臂从中心球斜向上伸到灯座
				var a0 := Vector3(0, y - 0.24, 0)
				var a1 := tip + Vector3(0, -0.05, 0)
				var arm: MeshInstance3D = sk.cyl(0.008, 0.008, a0.distance_to(a1), (a0 + a1) * 0.5, "brass", 6)
				arm.basis = Basis(Quaternion(Vector3.UP, (a1 - a0).normalized()))
				sk.cyl(0.03, 0.022, 0.03, tip + Vector3(0, -0.035, 0), "brass", 12)
				sk.cyl(0.008, 0.008, 0.05, tip + Vector3(0, 0.0, 0), "lamp_bulb", 6)
				sk.cyl(0.045, 0.07, 0.09, tip + Vector3(0, 0.035, 0), "shade_cream", 16)
			sk.lamp_light(Vector3(0, y - 0.3, 0), 2.4, 6.5)
		"paper":
			# 纸灯笼：大纸球 + 几道竹骨
			var r := 0.22
			var c := Vector3(0, y - 0.03 - r, 0)
			_sphere(r, c, "shade_paper")
			for k in 5:
				var hy := (k - 2) * r * 0.36
				var rr := sqrt(maxf(r * r - hy * hy, 0.0)) + 0.002
				sk.cyl(rr, rr, 0.005, c + Vector3(0, hy, 0), "f_white_paint", 32)
			sk.cyl(0.05, 0.05, 0.03, c + Vector3(0, r - 0.005, 0), "f_white_paint", 16)
			sk.lamp_light(c + Vector3(0, -0.1, 0), 2.0, 6.0)
		"bowl":
			# 三根黄铜吊杆挂一只乳白玻璃碗
			for i in 3:
				var a := TAU * i / 3.0
				var p := Vector3(cos(a) * 0.17, 0, sin(a) * 0.17)
				var r0 := Vector3(0, y, 0)
				var r1 := Vector3(p.x, y - 0.115, p.z)
				var rod: MeshInstance3D = sk.cyl(0.004, 0.004, r0.distance_to(r1), (r0 + r1) * 0.5, "brass", 4)
				rod.basis = Basis(Quaternion(Vector3.UP, (r1 - r0).normalized()))
			sk.cyl(0.26, 0.24, 0.012, Vector3(0, y - 0.12, 0), "brass", 32)
			sk.cyl(0.24, 0.1, 0.09, Vector3(0, y - 0.17, 0), "lamp_opal", 32)
			_sphere(0.022, Vector3(0, y - 0.225, 0), "brass")
			sk.lamp_light(Vector3(0, y - 0.28, 0), 2.1, 6.0)
		_:
			# 吸顶灯：金属圈托着一只磨砂玻璃盘
			sk.cyl(0.17, 0.17, 0.02, Vector3(0, -0.01, 0), metal, 32)
			sk.cyl(0.16, 0.1, 0.07, Vector3(0, -0.055, 0), "lamp_opal", 32)
			_sphere(0.014, Vector3(0, -0.095, 0), metal)
			sk.lamp_light(Vector3(0, -0.2, 0), 1.6, 5.0)
	sk.no_shadow()


## 盆栽（风格里 plants = 0 的不放）
func _plant(pos: Vector3) -> void:
	if int(_style.get("plants", 1)) <= 0:
		return
	Assets.spawn(self, "potted_plant_01", pos, _rng.randf() * TAU, false, false)


## 平房正面门右边那段墙（门洞在 v=-1.85，宽 1m），按窗户布局开洞。holes 用 v 坐标：[中心 v, 宽, 底, 顶]
func _front_wall(front_x: float, zc: float, side: int, base_h: float, wall_h: float, holes: Array) -> void:
	var t := 0.25
	var d1 := -1.35
	var hw := 3.2
	var local := []
	for h in holes:
		local.append([h[0] - d1, h[1], h[2], h[3]])
	var x := front_x + side * t * 0.5
	_holed_wall(Vector3(x, 0, zc + d1), Vector3(x, 0, zc + hw), base_h, wall_h, t, local, _cur_brick, true, "in_trim")
	# 室内这一面刷墙（门框右边到侧墙），窗洞照样留着
	var floor_y := 1.25
	var v0 := -1.27
	var v1 := hw - t
	var inner := []
	for h in holes:
		inner.append([h[0] - v0, h[1], maxf(h[2], floor_y), h[3]])
	var xi := front_x + side * (t + 0.011)
	_holed_wall(Vector3(xi, 0, zc + v0), Vector3(xi, 0, zc + v1), floor_y, wall_h - 0.08, 0.022, inner, _cur_wall_key, false)


## 带窗框、十字窗棂、石窗台和窗台积雪的窗户。normal 是窗户朝外的方向。
func _framed_window(center: Vector3, normal: Vector3, w: float, h: float, trim: String) -> void:
	var pivot := Node3D.new()
	pivot.position = center
	pivot.rotation.y = atan2(normal.x, normal.z)
	add_child(pivot)
	# 透明玻璃，挡人（碰撞体挂在玻璃下面，玻璃被打碎时一起删掉，碎了就能钻过去）
	_box(Vector3(w, h, 0.05), Vector3(0, 0, 0.0), "window_clear", true, 0.0, pivot)
	_box(Vector3(w + 0.18, 0.09, 0.08), Vector3(0, h * 0.5 + 0.045, 0.03), trim, false, 0.0, pivot)
	_box(Vector3(w + 0.18, 0.06, 0.08), Vector3(0, -h * 0.5 - 0.03, 0.041), trim, false, 0.0, pivot)
	for sx in [-1, 1]:
		_box(Vector3(0.09, h, 0.08), Vector3(sx * (w * 0.5 + 0.045), 0, 0.03), trim, false, 0.0, pivot)
	_box(Vector3(0.045, h, 0.05), Vector3(0, 0, 0.03), trim, false, 0.0, pivot)
	_box(Vector3(w, 0.045, 0.05), Vector3(0, h * 0.18, 0.037), trim, false, 0.0, pivot)
	_box(Vector3(w + 0.32, 0.08, 0.2), Vector3(0, -h * 0.5 - 0.1, 0.08), "limestone", false, 0.0, pivot)
	_box(Vector3(w + 0.26, 0.07, 0.17), Vector3(0, -h * 0.5 - 0.019, 0.08), "snow", false, 0.0, pivot)
	# 玻璃下沿积的一点雪
	_box(Vector3(w, 0.06, 0.04), Vector3(0, -h * 0.5 + 0.03, 0.04), "snow", false, 0.0, pivot)


# ---------------------------------------------------------------- 小巷与车库

func _build_alley(side: int) -> void:
	var alley_x := side * (LOT_FRONT + LOT_DEPTH + 2.75)
	var length := LOT_COUNT * LOT_WIDTH
	_box(Vector3(5.5, 0.02, length), Vector3(alley_x, 0.01, LOTS_START_Z + length * 0.5), "road_ice", false)
	for i in LOT_COUNT:
		var zc := LOTS_START_Z + i * LOT_WIDTH + LOT_WIDTH * 0.5
		# 自家这一侧的车库
		var gx := alley_x - side * 5.75
		if not (side == 1 and i in VILLA_LOTS):
			_garage(Vector3(gx, 0, zc), side)
		# 小巷对面：另一排房子的车库
		_garage(Vector3(alley_x + side * 5.75, 0, 80.0 if side==1 and i==1 else zc), -side)
		if _rng.randf() < 0.3:
			_debris(Vector3(alley_x + side*2.21, 0, zc))
		if _rng.randf() < 0.25:
			_trash_can(Vector3(alley_x - side * 2.4, 0, zc + 2.5))
	# 小巷上方的电线杆
	var z := LOTS_START_Z + 2.0
	var prev: Array = []
	var k := 0
	while z < LOTS_START_Z + length + 4.0:
		var tops: Array = sk.utility_pole(Vector3(alley_x - side * 2.4, 0, z), PI * 0.5, k % 2 == 1)
		if not prev.is_empty():
			for w in 2:
				sk.line(prev[w], tops[w], 0.55, 0.012, "plastic_black", 10)
		prev = tops
		k += 1
		z += 22.0
	# 小巷里的油桶和木托盘
	for i in 6:
		var p := Vector3(alley_x + _rng.randf_range(-2.3, 2.3), 0, _rng.randf_range(LOTS_START_Z, LOTS_START_Z + length))
		if side==1:p.x=alley_x+2.32
		if _rng.randf() < 0.5:
			sk.oil_drum(p, "drum_rust", _rng.randf() < 0.3)
		else:
			sk.pallet(p, _rng.randf() * TAU)


func _garage(pos: Vector3, facing: int) -> void:
	district.garage(pos,facing)
	_map_rect(pos+Vector3(3*facing,0,0),0.35,4.6,"entry")
	_snow_bank(pos + Vector3(-facing * 3.5, 0, 0), 5.0, 0.6)


# ---------------------------------------------------------------- 商业街

func _build_arterial() -> void:
	var half_len := 158.0
	_box(Vector3(half_len + 149, 0.02, 10.0), Vector3(4.5, 0.012, ARTERIAL_Z), "road_ice", false)
	_rut_ice(Vector3(0, 0, ARTERIAL_Z), half_len * 2.0, true)

	# Laramie 南北贯通，北侧留出路口，西北角让给弯道。
	for side in [-1.0, 1.0]:
		for bank in [-1.0, 1.0]:
			if side>0 and bank>0:
				# 井道和新路口处断开，避免人行道与轿厢地板重叠。
				for segment in [[5,9.4],[12,85.5],[94.5,half_len]]:
					_box(Vector3(segment[1]-segment[0],0.06,3),Vector3((segment[0]+segment[1])/2,0.03,-13.5),"sidewalk",false)
				_box(Vector3(2.6,0.06,1.9),Vector3(10.7,0.03,-14.05),"sidewalk",false)
				continue
			_box(Vector3(half_len - 5, 0.06, 3), Vector3(bank * (half_len + 5) * 0.5, 0.03, ARTERIAL_Z + side * 6.5), "sidewalk", false)
		_box(Vector3(3, 0.06, 48), Vector3(side * 6.5, 0.03, ARTERIAL_Z - 32), "sidewalk", false)
	_box(Vector3(10, 0.02, 51), Vector3(0, 0.012, ARTERIAL_Z - 30.5), "road_ice", false)
	_storefront(Vector3(-43, 0, ARTERIAL_Z + 9.5), 22, 6.5, "MARKET", -1)
	_storefront(Vector3(-60, 0, ARTERIAL_Z + 9.5), 8, 7.5, "LAUNDROMAT", -1)
	var shops := [
		["HARDWARE", 12.0, 8.0], ["PHARMACY", 11.0, 7.0],
		["FOR LEASE", 8.0, 9.5], ["OUTDOOR SUPPLIES", 13.0, 8.5],
		["DINER", 9.0, 7.0], ["GUN SHOP", 10.0, 7.5], ["CURRENCY EXCHANGE", 8.0, 8.0],
	]
	var x := -31.0
	for s in shops:
		if is_zero_approx(x + 8.0):
			x = 8.0
		var w: float = s[1]
		var h: float = s[2]
		var cx := x + w * 0.5
		_storefront(Vector3(cx, 0, ARTERIAL_Z - 8.0), w, h, s[0], 1)
		# 高一点的楼外面挂消防梯，二楼窗口挂空调外机
		if h >= 7.5 and _rng.randf() < 0.75:
			sk.fire_escape(Vector3(cx + w * 0.5 - 1.7, 0, ARTERIAL_Z - 7.96), 0.0, 2 if h < 9.0 else 2, 2.4, 4.6)
		if h > 6.0 and _rng.randf() < 0.6:
			sk.ac_unit(Vector3(cx - w * 0.3, h - 3.2, ARTERIAL_Z - 7.8), 0.0)
		x += w
	# 住宅区两个街角的店铺（离路口近的这一侧）
	_storefront(Vector3(side_corner_x(1), 0, ARTERIAL_Z + 9.5), 14.0, 7.0, "LIQUOR", -1)
	_storefront(Vector3(side_corner_x(-1), 0, ARTERIAL_Z + 9.5), 14.0, 8.0, "TAQUERIA", -1)
	# 主干道上的废弃车辆
	var cx := -67.0
	while cx < 67.0:
		if absf(cx + 30.0) > 9.0 and absf(cx - 4.0) > 7.0 and _rng.randf() < 0.65:
			_car(Vector3(cx, 0, ARTERIAL_Z + 3.6), PI * 0.5)
		cx += _rng.randf_range(6.0, 11.0)
	# 公交车和事故车移至路肩
	_bus(Vector3(-30.0, 0, ARTERIAL_Z - 3.5), PI * 0.5)
	_car(Vector3(12.5, 0, ARTERIAL_Z - 3.6), PI * 0.5)
	_car(Vector3(18.5, 0, ARTERIAL_Z - 3.6), PI * 0.5)
	_car(Vector3(24.5, 0, ARTERIAL_Z - 3.6), PI * 0.5)
	# 倒在人行道和马路上的路灯杆
	_fallen_lamp(Vector3(-46.0, 0, ARTERIAL_Z + 7.0), -0.9)
	_fallen_lamp(Vector3(26.0, 0, ARTERIAL_Z - 6.6), 2.6)
	for i in 40:
		_debris(Vector3(_rng.randf_range(-half_len, half_len), 0, ARTERIAL_Z + (-6.0 if i%2 else 6.0)))
	# 店门口堆着没人收的垃圾
	for i in 18:
		sk.trash_pile(Vector3(_rng.randf_range(-half_len + 5, half_len - 5), 0, ARTERIAL_Z - 7.2), _rng.randf() * TAU, _rng.randi_range(3, 9), _rng)
	_checkpoint()


## 商业街路口西边的临时检查站：隔离墩挡住车道、沙袋工事、帐篷、物资箱、探照灯。
## 人早就撤了，只留下这些东西和一桶快灭的火。
func _checkpoint() -> void:
	var z0 := ARTERIAL_Z
	# 设施靠北侧路肩布置，保留中间通道。
	for x in [-10,-16]:
		sk.jersey_barrier(Vector3(x,0,z0-3.35),0,true)
	sk.tent(Vector3(-13,0,z0-5.3),0,"tarp_green",3.4,2.6,2.0)
	sk.floodlight(Vector3(-9,0,z0-4.6),PI)
	sk.crate(Vector3(-16,0,z0-5),0)
	sk.notice_sign(Vector3(-8,0,z0-4),PI*0.5,"SLOW")
	# 公交站和停车计时器（检查站东边，商业街正常的样子）
	sk.bus_shelter(Vector3(6.6, 0, z0 - 13.0), -PI * 0.5)
	for k in 6:
		if k >= 2 and k < 5:
			sk.parking_meter(Vector3(12.0 + k * 6.5, 0, z0 + 5.4), PI)
		sk.parking_meter(Vector3(-40.0 + k * 5.5, 0, z0 - 5.4), 0.0)


## 沿路的车辙结冰。along_x 为 true 时路沿 X 方向（商业街）
func _rut_ice(center: Vector3, length: float, along_x: bool) -> void:
	for lane in [-3.3, -1.7, 1.7, 3.3]:
		var t := -length * 0.5 + _rng.randf_range(0.0, 3.0)
		while t < length * 0.5 - 2.0:
			var seg := _rng.randf_range(1.5, 6.0)
			if _rng.randf() < 0.7:
				var off: float = lane + _rng.randf_range(-0.15, 0.15)
				var pos := center + (Vector3(t + seg * 0.5, 0.02, off) if along_x else Vector3(off, 0.02, t + seg * 0.5))
				var yaw := (PI * 0.5 if along_x else 0.0) + _rng.randf_range(-0.06, 0.06)
				Assets.ice_decal(self, pos, Vector2(_rng.randf_range(0.7, 1.1), seg), yaw, _rng.randi())
			t += seg + _rng.randf_range(0.5, 4.0)
	for i in int(length / 12.0):
		var a := _rng.randf_range(-length * 0.5, length * 0.5)
		var b := _rng.randf_range(-3.8, 3.8)
		var pos := center + (Vector3(a, 0.02, b) if along_x else Vector3(b, 0.02, a))
		var sz := Vector2(_rng.randf_range(1.2, 2.8), _rng.randf_range(1.5, 3.5))
		Assets.ice_decal(self, pos, sz, _rng.randf() * TAU, _rng.randi())


func side_corner_x(side: int) -> float:
	return side * (LOT_FRONT + 10.0)


func _storefront(base: Vector3, width: float, height: float, sign_text: String, facing: int) -> void:
	# facing = 1 表示店面朝 +Z（朝向住宅区），-1 表示朝 -Z。一楼能开门进去（shop_kit.gd）
	var kind: String = SHOP_KINDS.get(sign_text, "empty")
	var brick := "brick_%d" % _rng.randi_range(0, 3)
	_map_rect(base-Vector3(0,0,facing*ShopKit.DEPTH/2),width,ShopKit.DEPTH,"building",sign_text,USES[sign_text])
	var info: Dictionary = shop.build(base, facing, width, height, sign_text, kind, _rng, brick)
	_indoor_zone(info["zone_center"], info["zone_size"], info["yaw"])
	shop_log.append([kind, Transform3D(Basis(Vector3.UP, info["yaw"]), base), width])
	# 门口被风吹来的积雪：只堆在没门的那半边
	var door_x: float = info["door_x"]
	_map_rect(base+Vector3(door_x*facing,0,0),1.2,0.42,"entry")
	var off := -signf(door_x) * width * 0.25 * facing
	_snow_bank(Vector3(base.x + off, 0, base.z + facing * 0.8), width * 0.35, 0.45, true)


## 室内区域：玩家进去后关掉室外的雾和风声
func _indoor_zone(center: Vector3, size: Vector3, yaw: float) -> void:
	var area := Area3D.new()
	area.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	area.position = center
	area.rotation.y = yaw
	area.monitorable = false
	area.set_meta("shelter",size)
	add_child(area)
	area.body_entered.connect(func(b: Node) -> void:
		if b is CharacterBody3D:
			_inside_n += 1
			if _inside_n == 1:
				indoor_changed.emit(true))
	area.body_exited.connect(func(b: Node) -> void:
		if b is CharacterBody3D:
			_inside_n = maxi(0, _inside_n - 1)
			if _inside_n == 0:
				indoor_changed.emit(false))


# ---------------------------------------------------------------- 高架轻轨

func _build_elevated_track() -> void:
	# 芝加哥的高架轻轨：工字钢立柱、带加劲肋的钢板梁、双线轨道。
	# 东边有一座车站（两侧站台、雨棚、从人行道上去的楼梯），西边停着一列跑不动的列车。
	var deck_y := 6.8
	var top := deck_y + 1.08          # 轨道面（积雪上面）的高度
	var z0 := ARTERIAL_Z
	sk.begin(Vector3(0, 0, z0), 0.0)
	var x := -36.0
	var bay := 0
	while x <= 402.0:
		if is_zero_approx(x) or x in [90.0,171.0,243.0,279.0,288.0,315.0]:
			x += 9.0
			continue
		for zoff in [-4.6, 4.6]:
			var zz: float = zoff
			# 拼接夹板、铆钉和加劲角板。
			for y in [0.35,3.85,5.89]:
				for sign_x in [-1,1]:
					sk.part(Vector3(0.038,0.43,0.44),Vector3(x+sign_x*0.232,y,zz),"steel_dark",0.006)
					for row in [-1,1]:
						for flank in [-1,1]:
							sk.cyl(0.035,0.035,0.047,Vector3(x+sign_x*0.261,y+row*0.138,zz+flank*0.132),"steel",8,Vector3(0,0,PI/2))
			# 工字钢立柱：两片翼缘 + 腹板 + 底板 + 柱头托架
			for f in [-0.2, 0.2]:
				var fx: float = f
				sk.part(Vector3(0.04, deck_y, 0.42), Vector3(x + fx, deck_y * 0.5, zz), "steel", 0.008)
			sk.part(Vector3(0.38, deck_y, 0.04), Vector3(x, deck_y * 0.5, zz), "steel", 0.008)
			sk.part(Vector3(0.7, 0.08, 0.7), Vector3(x, 0.04, zz), "steel", 0.01)
			sk.part(Vector3(0.6, 0.35, 0.6), Vector3(x, deck_y - 0.75, zz), "steel", 0.01)
			sk.collide(Vector3(0.45, deck_y, 0.45), Vector3(x, deck_y * 0.5, zz))
		# 横梁和隔一跨一道的交叉斜撑
		sk.part(Vector3(0.45, 0.65, 10.2), Vector3(x, deck_y - 0.3, 0), "steel", 0.01)
		if bay % 2 == 0 and (x<270 or x>297):
			var diag := sqrt(9.2 * 9.2 + 4.0 * 4.0)
			for sgn in [-1.0, 1.0]:
				var sg: float = sgn
				sk.part(Vector3(0.08, 0.14, diag), Vector3(x, deck_y - 2.7, 0), "steel", 0.008, Vector3(sg * atan2(4.0, 9.2), 0, 0))
		x += 9.0
		bay += 1
	# 两条纵向钢板梁，每 1.5 米一道竖加劲肋
	for zoff in [-4.2,4.2]:
		var length:=441.0 if zoff>0 else 309.0
		var center:=length*0.5-36
		sk.part(Vector3(length,1.2,0.08),Vector3(center,deck_y+0.3,zoff),"steel",0.01)
		for y in [0.92,-0.28]:
			sk.part(Vector3(length,0.06,0.45),Vector3(center,deck_y+y,zoff),"steel",0.01)
		var sx:=-35.5
		while sx<length-36:
			for sd in [-1,1]:sk.part(Vector3(0.05,1.1,0.12),Vector3(sx,deck_y+0.3,zoff+sd*0.08),"steel",0.006)
			sx+=1.5
	# 西端共用桥面。东端分成两座独立钢桥，中间留出岛台、楼梯和井道。
	for section in [[-36,245,0,8.8],[245,405,2.39,4.02],[245,275,-2.04,4.84],[275,405,-5.61,3.72]]:
		var l:float=section[1]-section[0]
		var cx:float=section[0]+l/2
		var z:float=section[2]
		var w:float=section[3]
		sk.part(Vector3(l,0.25,w),Vector3(cx,deck_y+0.95,z),"steel_dark",0.01)
		sk.part(Vector3(l,0.06,w-0.06),Vector3(cx,deck_y+1.1,z),"snow",0.01)
		sk.collide(Vector3(l,0.4,w),Vector3(cx,deck_y+0.95,z))
	sk.part(Vector3(130,1.1,0.18),Vector3(340,deck_y+0.32,-7.22),"steel")
	for i in range(279,404,9):
		if i>295:sk.part(Vector3(0.44,0.52,12.3),Vector3(i,deck_y-0.32,-1.55),"steel")
	for track in [-2.0,2.0]:
		for n in 32:
			var a:float=-36 if n==0 else 244+n
			var b:float=245 if n==0 else (405 if n==31 else a+1)
			var za:float=track-(3.61*smoothstep(245,275,a) if track<0 else 0.0)
			var zb:float=track-(3.61*smoothstep(245,275,b) if track<0 else 0.0)
			var rot:=Vector3(0,-atan2(zb-za,b-a),0)
			var length:=Vector2(b-a,zb-za).length()
			if track<0 and n>0 and n<31:
				sk.part(Vector3(length+0.2,0.27,2.7),Vector3((a+b)/2,deck_y+0.926,(za+zb)/2),"steel_dark",0.01,rot)
			for rz in [-0.72,0.72,1.15]:
				sk.part(Vector3(length,0.14,0.08),Vector3((a+b)/2,top+0.07,(za+zb)/2+rz),"rail" if rz!=1.15 else "steel_dark",0.008,rot)
	sk.finish()
	_west_curve(top)
	_l_station(deck_y, top)
	preload("res://scripts/world/cicero.gd").new().build(self)
	var train=preload("res://scripts/world/shuttle.gd").new()
	train.name="GreenShuttle"
	add_child(train)
	train.build(self)
	_l_train(Vector3(-16.0, top, z0 - 2.0))


const WALKWAY_END := 26.2

## 高架车站：两侧站台（伸出钢梁外面）、雨棚、栏杆、站名牌，入口在路口东南角
func _l_station(deck_y: float, top: float, shift:=0.0) -> void:
	var z0 := ARTERIAL_Z
	var x0 := 24.0+shift
	var x1 := 124.0+shift
	_map_rect(Vector3((x0+x1)/2,0,z0),x1-x0,12,"station")
	var pl := x1 - x0
	var cx := (x0 + x1) * 0.5
	sk.begin(Vector3(0, 0, z0), 0.0)
	for side in [-1.0, 1.0]:
		var sd: float = side
		var pz := sd * 5.7
		sk.part(Vector3(pl, 0.2, 2.6), Vector3(cx, top - 0.1, pz), "concrete", 0.02)
		sk.collide(Vector3(pl, 0.2, 2.6), Vector3(cx, top - 0.1, pz))
		sk.part(Vector3(pl, 0.05, 0.25), Vector3(cx, top + 0.01, pz - sd * 1.15), "stripe_yellow", 0.005)   # 黄色警示边
		# 南侧的栈道开口与栏杆碰撞共用同一个终点。
		var start := WALKWAY_END+shift if sd > 0 else x0
		var span := x1 - start
		var center := (start + x1) / 2
		_guard_posts(start, x1, top, pz + sd * 1.25, 1.05)
		sk.part(Vector3(span, 0.05, 0.05), Vector3(center, top + 1.05, pz + sd * 1.25), "steel", 0.01)
		sk.part(Vector3(span, 0.9, 0.02), Vector3(center, top + 0.55, pz + sd * 1.27), "chainlink", 0.0)
		sk.collide(Vector3(span, 1.1, 0.1), Vector3(center, top + 0.55, pz + sd * 1.27))
		# 双坡通长雨棚，纵向檩条和横向三角桁架。
		var slope := atan2(1.92,7.28)
		var pitch := Vector3(sd*slope,0,0)
		var sheet := Vector3(pl+0.6,0.115,7.28/cos(slope))
		var ridge := Vector3(cx,top+4.96,sd*3.64)
		sk.part(sheet,ridge,"steel_dark",0.014,pitch)
		sk.part(Vector3(pl+0.62,0.095,sheet.z),ridge+Vector3.UP*0.097,"snow",0.012,pitch)
		sk.collide(Vector3(sheet.x,0.2,sheet.z),ridge+Vector3.UP*0.042,pitch)
		sk.part(Vector3(pl+0.6,0.29,0.17),Vector3(cx,top+3.96,sd*7.26),"sign_green",0.018)
		for j in 5:
			var off := 0.35+1.56*j
			sk.part(Vector3(pl+0.5,0.15,0.083),Vector3(cx,top+5.8-off*tan(slope),sd*off),"trim_white",0.009,pitch)
		for j in 25:
			var px := x0+2+j*4.0
			if j==24: px=x1-0.1
			if sd>0 and j==0: px=26.35
			var post := Vector3(px,top+2.06,sd*6.3)
			sk.cyl(0.102,0.135,4.12,post,"trim_white",16)
			sk.collide(Vector3(0.21,4.12,0.21),post)
			for height in [0.12,3.87]:
				sk.part(Vector3(0.34,0.17,0.34),Vector3(px,top+height,sd*6.3),"sign_green",0.018)
			sk.part(Vector3(0.16,0.17,6.42),Vector3(px,top+4.05,sd*3.21),"trim_white",0.012)
			sk.part(Vector3(0.14,0.14,7.38),Vector3(px,top+4.77,sd*3.57),"trim_white",0.009,pitch)
			for k in 8:
				var z := k*0.78
				var dz := 0.78
				var rise := 1.63-(z+(dz if k%2==0 else 0.0))*tan(slope)
				var a := -sd*atan2(rise,dz)*(1.0 if k%2==0 else -1.0)
				sk.part(Vector3(0.084,0.083,Vector2(dz,rise).length()),Vector3(px,top+4.05+rise/2,sd*(z+0.39)),"trim_white",0.007,Vector3(a,0,0))
			sk.part(Vector3(0.1,1.66,0.09),Vector3(px,top+4.88,sd*0.05),"steel",0.007)
			sk.part(Vector3(0.19,0.09,1.1),Vector3(px,top+3.93,sd*5.37),"window_warm" if j%3==0 else "trim_white",0.014)
		# 长椅和站名牌
		for b in 16:
			for foot in [-0.58, 0.58]:
				var leg_x: float = x0 + 4.0 + b * 6.0 + foot
				sk.part(Vector3(0.075, 0.46, 0.36), Vector3(leg_x, top + 0.23, pz + sd * 0.8), "steel", 0.008)
				sk.part(Vector3(0.07, 0.5, 0.07), Vector3(leg_x, top + 0.58, pz + sd * 1.05), "steel", 0.006)
			sk.part(Vector3(1.6, 0.06, 0.45), Vector3(x0 + 4.0 + b * 6.0, top + 0.45, pz + sd * 0.8), "wood", 0.01)
			sk.part(Vector3(1.6, 0.4, 0.05), Vector3(x0 + 4.0 + b * 6.0, top + 0.7, pz + sd * 1.0), "wood", 0.01)
		for nx in [30,46,62,78,94,110,120]:
			var nxx: float = nx
			sk.part(Vector3(2.2, 0.45, 0.06), Vector3(nxx, top + 2.4, pz + sd * 0.6), "sign_green", 0.01)
			var lbl := Label3D.new()
			lbl.font = Fonts.get_font("road")
			lbl.text = "Laramie" if shift==0 else "Cicero"
			lbl.font_size = 64
			lbl.pixel_size = 0.0035
			lbl.outline_size = 0
			lbl.modulate = Color(0.95, 0.95, 0.95)
			lbl.position = Vector3(nxx, top + 2.4, pz + sd * 0.6 - sd * 0.035)
			lbl.rotation.y = 0.0 if sd < 0 else PI
			lbl.double_sided = false
			sk._root.add_child(lbl)
	sk.finish()
	if shift==0:
		_laramie_access(top,x0,x1)
	else:
		var first:=get_child_count()
		_laramie_access(top,24,42,true)
		for j in range(first,get_child_count()):
			var piece:=get_child(j) as Node3D
			if piece and piece.name!="CiceroLift": piece.position.x+=shift
		_box(Vector3(0.1,1.12,2.55),Vector3(x1,top+0.56,z0+5.7),"steel",true)



# 西行双线向北偏移，再汇入路堤。用同一路径计算轨道、桥面和碰撞。
func _west_curve(top: float) -> void:
	var prev := Vector3(-36, top, ARTERIAL_Z)
	for i in range(1, 17):
		var t := i / 16.0
		var point := Vector3(-36 - 36 * t, top, ARTERIAL_Z - 12 * smoothstep(0, 1, t))
		var delta := prev - point
		var length := delta.length()
		sk.begin((prev + point) * 0.5, -atan2(delta.z, delta.x))
		sk.part(Vector3(length + 0.6, 0.5, 8.8), Vector3(0, -0.2, 0), "steel_dark", 0.01)
		sk.collide(Vector3(length + 0.6, 0.4, 8.8), Vector3(0, -0.13, 0))
		for offset in [-2.0, 2.0]:
			for gauge in [-0.72, 0.72]:
				sk.part(Vector3(length + 0.36, 0.14, 0.08), Vector3(0, 0.07, offset + gauge), "rail", 0.005)
			sk.part(Vector3(length + 0.4, 0.1, 0.12), Vector3(0, 0.05, offset + 1.15), "steel_dark", 0.005)
			sk.part(Vector3(length + 0.6, 1.1, 0.18), Vector3(0, -0.84, offset * 2.1), "steel", 0.01)
		if i % 4 == 0 and i < 13:
			var far:=10.0 if i==8 else 4.6
			sk.part(Vector3(0.65, 0.6, far+5.4), Vector3(0, -1.5, (far-4.6)/2), "steel", 0.02)
			for side in [-4.6, far]:
				sk.part(Vector3(0.5, top - 1.7, 0.5), Vector3(0, -(top + 1.7) / 2, side), "steel", 0.02)
				sk.collide(Vector3(0.5, top, 0.5), Vector3(0, -top / 2, side))
		sk.finish()
		prev = point
	_box(Vector3(37, top - 0.42, 10), Vector3(-82, (top - 0.42) / 2, ARTERIAL_Z - 12), "concrete", true)
	_box(Vector3(29, 0.46, 10), Vector3(-86.5, top - 0.19, ARTERIAL_Z - 12), "snow", true)


func _laramie_access(top: float, west: float, east: float, cicero:=false) -> void:
	var south := ARTERIAL_Z + 5.7
	_stair_run(Vector3(8.4, 0, south), Vector3(15.4, top / 2, south), 1.65)
	_stair_run(Vector3(17, top / 2, south), Vector3(west, top, south), 1.65)
	sk.begin(Vector3(0, 0, south), 0.0)
	sk.part(Vector3(1.6, 0.2, 1.8), Vector3(16.2, top / 2 - 0.1, 0), "steel_dark", 0.01)
	sk.collide(Vector3(1.6, 0.2, 1.8), Vector3(16.2, top / 2 - 0.1, 0))
	for z in [-0.8, 0.8]:
		var edge_z := signf(z) * 0.825
		StreetKit.guard(sk._root, Vector3(15.4, top/2, edge_z), Vector3(17, top/2, edge_z))
		sk.part(Vector3(1.63, 0.05, 0.055), Vector3(16.2, top / 2 + 0.95, edge_z), "steel", 0.008)
		sk.part(Vector3(0.22, top / 2, 0.22), Vector3(16.2, top / 4, z), "steel", 0.01)
		sk.part(Vector3(0.12, 3.2, 0.12), Vector3(8.4, 1.6, z), "trim_white", 0.01)
	sk.part(Vector3(2.1, 0.62, 0.15), Vector3(8.4, 2.95, 0), "sign_green", 0.02, Vector3(0, PI / 2, 0))
	var entry := Label3D.new()
	entry.font = Fonts.get_font("transit")
	entry.text = ("Cicero" if cicero else "Laramie")+"\nGreen Line"
	entry.font_size = 54
	entry.pixel_size = 0.0035
	entry.outline_size = 0
	entry.position = Vector3(8.31, 2.95, 0)
	entry.rotation.y = -PI / 2
	sk._root.add_child(entry)
	# 白色钢框、玻璃和绿色腰线。电梯底层西门进，上层东门出。
	var shaft := Vector3(10.7, 0, 2.45)
	var deck := Vector3(WALKWAY_END - 12.0, 0.26, 2.35)
	var deck_pos := Vector3((12.0 + WALKWAY_END) / 2, top - 0.13, 2.475)
	sk.part(deck, deck_pos, "concrete", 0.01)
	sk.collide(deck, deck_pos)
	# 南侧站厅与电梯连廊共享地板，转向站台的最后一跨留空。
	var hall_x := 18.0
	sk.part(Vector3(12.2,0.17,2.67),Vector3(hall_x,top+2.96,2.45),"trim_white",0.015)
	sk.collide(Vector3(12.2,0.17,2.67),Vector3(hall_x,top+2.96,2.45))
	for edge in [1.28,3.62]:
		for k in 7:
			sk.part(Vector3(0.12,2.92,0.12),Vector3(12+k*2,top+1.46,edge),"trim_white",0.007)
			if k<6:
				var center := Vector3(13+k*2,top+1.93,edge)
				sk.part(Vector3(1.91,1.78,0.043),center,"shaft_glass",0.004)
				sk.collide(Vector3(1.91,1.78,0.043),center)
		for y in [1.11,2.69]:
			sk.part(Vector3(12,0.16,0.13),Vector3(hall_x,top+y,edge),"sign_green",0.012)
	for x in [14,19,23]:
		sk.part(Vector3(1.68,0.05,0.19),Vector3(x,top+2.84,2.45),"window_warm",0.008)
	var end_pos := Vector3(WALKWAY_END, top + 0.53, 2.435)
	sk.part(Vector3(0.05, 1.05, 2.37), end_pos, "chainlink", 0.0)
	sk.part(Vector3(0.07, 0.055, 2.37), end_pos + Vector3.UP * 0.52, "steel", 0.008)
	sk.collide(Vector3(0.08, 1.05, 2.37), end_pos)
	_rail_post(Vector3(WALKWAY_END, top, 2.435), 1.05)
	for rail_z in [1.28, 3.62]:
		var length := (west if rail_z < 2.0 else WALKWAY_END) - 12.0
		_guard_posts(12, 12 + length, top, rail_z, 1.05)
		sk.part(Vector3(length, 0.055, 0.07), Vector3(12 + length/2, top+1.05, rail_z), "steel", 0.008)
		var rail_pos := Vector3(12 + length / 2, top + 0.53, rail_z)
		sk.part(Vector3(length, 1.05, 0.05), rail_pos, "chainlink", 0.0)
		sk.collide(Vector3(length, 1.05, 0.05), rail_pos)
	sk.finish()
	var lift := preload("res://scripts/world/station_lift.gd").new()
	lift.name="CiceroLift" if cicero else "StationLift"
	lift.position=shaft+Vector3(270 if cicero else 0,0,south)
	add_child(lift)
	lift.build(top,_mat)
	if cicero: return
	# 东端跨轨换乘。按游戏尺度缩短两侧引道。
	var bridge := top + 4.7
	for side in [-1.0, 1.0]:
		var z: float = ARTERIAL_Z + side * 5.7
		_stair_run(Vector3(east, top, z), Vector3(161, bridge, z), 1.8,true)
		for dx in [-0.74, 0.74]:
			_box(Vector3(0.17, bridge, 0.17), Vector3(162.1 + dx, bridge / 2, z), "trim_white", true)
	sk.begin(Vector3(162.1, bridge, ARTERIAL_Z), 0.0)
	sk.part(Vector3(2.2, 0.26, 13.6), Vector3(0, -0.13, 0), "concrete", 0.02)
	sk.collide(Vector3(2.2, 0.26, 13.6), Vector3(0, -0.13, 0))
	for side in [-1.0, 1.0]:
		var span := 9.25 if side < 0 else 13.6
		var edge := Vector3(side * 1.06, 0.6, 0)
		sk.part(Vector3(0.05, 1.2, span), edge, "chainlink", 0.0)
		sk.collide(Vector3(0.08, 1.2, span), edge)
		sk.part(Vector3(0.08, 0.09, span), edge + Vector3.UP * 0.6, "sign_green", 0.01)
		for k in 7:
			sk.part(Vector3(0.08, 2.65, 0.08), Vector3(side * 1.06, 1.325, (k - 3) * 1.53), "trim_white", 0.008)
		for x in [-1.06, 1.06]:
			_rail_post(Vector3(x, 0, side * 6.72), 1.2)
		sk.part(Vector3(2.2, 0.075, 0.075), Vector3(0, 1.2, side * 6.72), "sign_green", 0.008)
		var end := Vector3(0, 0.6, side * 6.72)
		sk.part(Vector3(2.2, 1.2, 0.06), end, "chainlink", 0.0)
		sk.collide(Vector3(2.2, 1.2, 0.06), end)
	sk.part(Vector3(2.6, 0.15, 13.7), Vector3(0, 2.7, 0), "sign_green", 0.01)
	sk.collide(Vector3(2.6, 0.15, 13.7), Vector3(0, 2.7, 0))
	sk.finish()

# 支柱以栏杆所在的局部坐标为准，底板贴住承重面，不占通行宽度。
func _rail_post(foot: Vector3, height: float) -> void:
	sk.part(Vector3(0.065, height, 0.065), foot + Vector3.UP * height * 0.5, "steel", 0.006)
	sk.part(Vector3(0.15, 0.05, 0.15), foot + Vector3.UP * 0.02, "steel_dark", 0.006)


func _guard_posts(start: float, end: float, y: float, z: float, height: float) -> void:
	var bays := maxi(1, ceili((end - start) / 1.6))
	for i in bays + 1:
		_rail_post(Vector3(lerpf(start, end, float(i) / bays), y, z), height)


## 一段直跑楼梯（沿 X 方向）：看得见的台阶 + 斜坡碰撞（玩家走斜坡更顺）+ 两侧扶手
func _stair_run(a: Vector3, b: Vector3, width: float, ramp := false) -> void:
	sk.begin(Vector3.ZERO, 0.0)
	var run := absf(b.x - a.x)
	var rise := b.y - a.y
	var n := 0 if ramp else int(rise / 0.19)
	var dir := signf(b.x - a.x)
	for k in n:
		var t := (k + 0.5) / n
		var p := a.lerp(b, t)
		sk.part(Vector3(run / n + 0.02, 0.05, width), Vector3(p.x, a.y + rise * (k + 1) / n - 0.025, a.z), "steel_dark", 0.005)
	var ln := sqrt(run * run + rise * rise)
	var ang := atan2(rise, run)
	var mid := (a + b) * 0.5
	if ramp:
		sk.part(Vector3(ln,0.14,width),mid-Vector3.UP*0.04,"concrete",0.012,Vector3(0,0,dir*ang))
		for k in range(1,5):
			var p := a.lerp(b,k*0.2)
			sk.part(Vector3(0.23,p.y-a.y,0.23),Vector3(p.x,(p.y+a.y)/2,p.z),"trim_white",0.014)
			sk.part(Vector3(0.25,0.3,2.34),Vector3(p.x,a.y,p.z),"steel",0.012)
			sk.part(Vector3(0.31,a.y,0.31),Vector3(p.x,a.y/2,p.z),"steel",0.016)
			sk.collide(Vector3(0.31,a.y,0.31),Vector3(p.x,a.y/2,p.z))
	# 斜梁（两侧）和扶手
	for s in [-1.0, 1.0]:
		var sd: float = s
		var edge := Vector3(0, 0, sd * width / 2)
		StreetKit.guard(sk._root, a + edge, b + edge)
		if ramp:
			sk.part(Vector3(ln,0.89,0.035),mid+edge+Vector3.UP*0.48,"chainlink",0,Vector3(0,0,dir*ang))
		var bays := ceili(run / 1.35)
		for i in bays + 1:
			_rail_post(a.lerp(b, float(i) / bays) + Vector3(0, 0, sd * width / 2), 0.95)
		sk.part(Vector3(ln, 0.25, 0.06), mid + Vector3(0, 0, sd * width * 0.5), "steel", 0.008, Vector3(0, 0, dir * ang))
		sk.part(Vector3(ln, 0.05, 0.05), mid + Vector3(0, 0.95, sd * width * 0.5), "steel", 0.008, Vector3(0, 0, dir * ang))
	# 斜坡碰撞
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(ln, 0.1, width)
	shape.shape = box
	body.add_child(shape)
	body.position = mid + Vector3(0, -0.02, 0)
	body.rotation.z = dir * ang
	sk._root.add_child(body)
	sk.finish()


## 停在高架上跑不动的两节列车：不锈钢车身、蓝红色腰线、车窗、车门、车顶积雪
func _l_train(pos: Vector3) -> void:
	for car in 6:
		var c := pos + Vector3(car * 14.9 - 7.45, 0, 0)
		sk.begin(c, 0.0)
		var L := 14.6
		sk.part(Vector3(L, 2.6, 2.8), Vector3(0, 2.15, 0), "train_steel", 0.08)
		sk.part(Vector3(L - 0.2, 0.35, 2.6), Vector3(0, 3.55, 0), "train_steel", 0.12)
		for s in [-1.0, 1.0]:
			var sd: float = s
			sk.part(Vector3(L - 0.1, 0.12, 0.02), Vector3(0, 1.55, sd * 1.405), "stripe_blue", 0.005)
			sk.part(Vector3(L - 0.1, 0.06, 0.02), Vector3(0, 1.42, sd * 1.405), "stripe_red", 0.005)
			for w in 8:
				var wx := -L * 0.5 + 1.0 + w * (L - 2.0) / 7.0
				if w == 2 or w == 5:
					sk.part(Vector3(1.3, 2.0, 0.03), Vector3(wx, 1.95, sd * 1.423), "door_train", 0.01)
					sk.part(Vector3(0.45, 0.8, 0.02), Vector3(wx - 0.3, 2.4, sd * 1.43), "glass_dark", 0.005)
					sk.part(Vector3(0.45, 0.8, 0.02), Vector3(wx + 0.3, 2.4, sd * 1.43), "glass_dark", 0.005)
				else:
					sk.part(Vector3(1.1, 0.8, 0.02), Vector3(wx, 2.45, sd * 1.41), "glass_dark", 0.005)
		for e in [-1.0, 1.0]:
			var ex: float = e
			sk.part(Vector3(0.02, 0.9, 1.4), Vector3(ex * (L * 0.5 + 0.01), 2.5, 0), "glass_dark", 0.005)
			# 转向架和轮子
			sk.part(Vector3(2.4, 0.4, 2.0), Vector3(ex * (L * 0.5 - 2.2), 0.55, 0), "steel_dark", 0.02)
			for wz in [-0.72, 0.72]:
				var wzz: float = wz
				for wx2 in [-0.8, 0.8]:
					var wxx: float = wx2
					sk.cyl(0.38, 0.38, 0.1, Vector3(ex * (L * 0.5 - 2.2) + wxx, 0.38, wzz), "steel_dark", 12, Vector3(PI * 0.5, 0, 0))
		for s in [-1,1]:
			for j in 4:
				sk.part(Vector3(L-0.19,0.021,0.026),Vector3(0,1.02+j*0.105,s*1.41),"chrome")
			sk.part(Vector3(3.2,0.22,1.53),Vector3(s*3.9,3.81,0),"steel",0.031)
			var mark:=Label3D.new()
			mark.text="%04d     /     OUT OF SERVICE"%(5160+car)
			mark.font=Fonts.get_font("transit")
			mark.position=Vector3(0,3.12,s*1.43)
			mark.rotation.y=PI if s<0 else 0
			mark.pixel_size=0.0027
			mark.outline_size=0
			mark.modulate=Color("242831")
			sk._root.add_child(mark)
		if car<5:sk.part(Vector3(0.34,2.3,1.34),Vector3(7.45,2.03,0),"tire")
		sk.collide(Vector3(L, 3.6, 2.8), Vector3(0, 1.9, 0))
		sk.finish()


# ---------------------------------------------------------------- 边界

func _repair_yard():
	# 参照 5125 W Lake 的两层砌体维修楼、四道卷门和两处装卸台。游戏内压缩进深。
	var origin := Vector3(46,0,-5.8)
	_map_rect(origin+Vector3(0,0,4.5),35,9,"building")
	district.repair(origin)
	sk.begin(origin,0)
	for y in [5.18,7.91,8.22]:
		sk.part(Vector3(35.22,0.14,0.42),Vector3(0,y,-0.075),"limestone",0.026)
	sk.part(Vector3(35.25,0.21,9.36),Vector3(0,8.32,4.41),"snow",0.07)
	sk.collide(Vector3(35.25,0.21,9.36),Vector3(0,8.32,4.41))
	for i in 6:
		var x := -14.5+5.8*i
		var sill := 0.92 if i>=4 else 0.06
		var shutter := "steel" if i%3 else "steel_dark"
		var base := 3.14 if i==1 or i==3 else 0.0
		sk.part(Vector3(4.64,4.62-base,0.12),Vector3(x,(4.62+base)/2,-0.064),shutter,0.018)
		sk.collide(Vector3(4.64,4.62-base,0.12),Vector3(x,(4.62+base)/2,-0.064))
		for j in 19:
			if sill+0.12+j*(4.5-sill)/19<base: continue
			sk.part(Vector3(4.56,0.042,0.055),Vector3(x,sill+0.12+j*(4.5-sill)/19,-0.136),"steel_dark",0.009)
		for s in [-1,1]:
			sk.part(Vector3(0.23,4.66,0.32),Vector3(x+s*2.33,2.33,-0.09),"limestone",0.016)
			sk.cyl(0.081,0.103,1.0,Vector3(x+s*2.37,0.5,-0.54),"stripe_yellow",14)
			sk.collide(Vector3(0.19,1,0.19),Vector3(x+s*2.37,0.5,-0.54))
			var wx: float = x+s*1.21
			sk.part(Vector3(2.13,1.55,0.096),Vector3(wx,6.52,-0.06),"glass_dark",0.008)
			for k in 5:
				sk.part(Vector3(0.046,1.61,0.08),Vector3(wx-1.06+0.53*k,6.52,-0.134),"steel",0.004)
			for k in 3:
				sk.part(Vector3(2.16,0.056,0.095),Vector3(wx,5.75+k*0.77,-0.135),"steel",0.006)
			sk.part(Vector3(2.31,0.113,0.39),Vector3(wx,5.67,-0.12),"limestone",0.014)
		if i>=4:
			sk.part(Vector3(4.4,0.91,1.48),Vector3(x,0.455,-0.74),"concrete",0.04)
			sk.collide(Vector3(4.4,0.91,1.48),Vector3(x,0.455,-0.74))
		sk.part(Vector3(4.91,0.37,0.37),Vector3(x,4.83,-0.12),"steel_dark",0.023)
		var sign := Label3D.new()
		sign.font = Fonts.get_font("transit")
		sign.text=("SERVICE   0" if i<4 else "LOADING   0")+str(i+1)
		sign.position=Vector3(x,4.83,-0.319)
		sign.rotation.y=PI
		sign.font_size=56
		sign.outline_size=0
		sign.pixel_size=0.0042
		sk._root.add_child(sign)
	sk.finish()
	for x in [29,62]:
		sk.pallet(Vector3(x,0,-8.7),0.08)
		sk.oil_drum(Vector3(x+0.9,0,-8.4),"drum_rust",false)

func _lake_extension():
	_repair_yard()
	# 东端沿钢架走，西行接既有路堤。保留原路口的随机布局。
	_box(Vector3(37,7.46,10),Vector3(-119,3.73,-32),"concrete",true)
	_box(Vector3(37,0.46,10),Vector3(-119,7.69,-32),"snow",true)
	for z in [-34,-30]:
		for offset in [-0.72,0.72]:
			_box(Vector3(65.5,0.14,0.08),Vector3(-104.75,8.0,z+offset),"rail",false)
	for site in [[75,12,"HARDWARE"],[109,15,"FOODS"],[-76,15,"AUTO PARTS"],[-109,13,"CLEANERS"]]:
		_storefront(Vector3(site[0],0,-10.5),site[1],7.6,site[2],-1)
	for site in [[69,16,"BAKERY"],[90,13,"DELI"],[108,16,"FURNITURE"]]:
		_storefront(Vector3(site[0],0,-28),site[1],8.2,site[2],1)
	# 保持通往站台的通路。路障退至两侧，仍在供电的灯照着分拣区。
	for side in [-1,1]:
		for x in [74,94,116]:
			_street_lamp(Vector3(x*side,0,-13.7),side)
		for x in [80,102]:
			sk.jersey_barrier(Vector3(side*x,0,-15.36),0,true)
		for x in [78.5,83,97]:
			sk.pallet(Vector3(side*x,0,-15.8),0)
			sk.crate(Vector3(side*x,0.14,-15.8),0)
		var post := Vector3(side*78,0,-16)
		sk.floodlight(post,PI,true)
		var light := OmniLight3D.new()
		light.position=post+Vector3(0,4.82,-0.61)
		light.light_color=Color("ffcc86")
		light.light_energy=7.0
		light.omni_range=8
		light.distance_fade_enabled=true
		light.distance_fade_begin=36
		light.distance_fade_length=15
		add_child(light)
		var board := Vector3(side*75,1.55,-17.6)
		_box(Vector3(2.85,0.66,0.1),board,"sign_green",true)
		for dx in [-1,1]:
			_box(Vector3(0.07,1.3,0.07),board+Vector3(dx,-0.9,0),"steel",true)
		var sign := Label3D.new()
		sign.font = Fonts.get_font("road")
		sign.text="KEEP CLEAR   /   CTA" + ("   ←" if side<0 else "   →")
		sign.rotation.y=PI
		sign.position=board-Vector3(0,0,0.058)
		sign.pixel_size=0.0046
		sign.font_size=46
		sign.outline_size=0
		add_child(sign)
		_car(Vector3(side*106,0,-23.6),side*1.63)
		_car(Vector3(side*114,0,-16.7),side*1.53)
		for z in [-23.5,-20,-16.5]:
			_snow_bank(Vector3((401 if side>0 else -154),0,z),4.5,1.85)

	# 西侧闲置堆场及截断的装卸车道。
	_box(Vector3(9,0.02,87),Vector3(90,0.011,28.5),"road_ice",false)
	for side in [-1,1]:
		_box(Vector3(2,0.06,67),Vector3(90+side*6.0,0.03,37.5),"sidewalk",false)
		for i in 4:
			var z := 12.0+i*15
			_bungalow(90+side*11.5,z,side,false)
			_box(Vector3(1.84,0.04,1.25),Vector3(90+side*7.92,0.022,z-1.85),"sidewalk",false)
			_bare_tree(Vector3(90+side*7.9,0,z+4.2))
			if i%2==0: _car(Vector3(90+side*3.2,0,z-3.2),0.04*side)
	for x in [-68,-83,-99,-114]:
		for z in [14,36,59]:
			district.depot(Vector3(x,0,z),absi(x+z))

func _build_bounds() -> void:
	preload("res://scripts/world/perimeter.gd").build(self)

# ---------------------------------------------------------------- 小物件

func _car(pos: Vector3, yaw: float) -> void:
	var paint := "car_%d" % _rng.randi_range(0, 4)
	var kind := _rng.randi_range(0, 2)
	var length := _rng.randf_range(4.5, 5.0) if kind == 0 else _rng.randf_range(4.7, 5.4)
	district.schedule(pos,_parked_car.bind(pos,yaw,paint,kind,length))

## 车底下的机械：大梁、前后桥、差速器、螺旋弹簧和减震器（皮卡后面是钢板弹簧）、传动轴、
## 发动机油底壳和变速箱、油箱、排气管和消声器、刹车盘和卡钳。三款车都是前置后驱的老美式车。
func _car_chassis(root: Node3D, length: float, wheel_r: float, bottom: float, kind: int) -> void:
	var L2 := length * 0.5
	var fz := length * 0.31
	var rz := -length * 0.31
	var ay := wheel_r
	var frame_y := bottom - 0.1          # 大梁挂在车身地板下面，离地大约 30 厘米
	# 车身地板底面：深色防锈底漆（不然车壳底面反着地上雪的光，看起来是一块白板）
	_part(root, Vector3(1.22, 0.012, length - 0.24), Vector3(0, bottom - 0.004, 0), "under_dark", Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 两根纵梁和几根横梁
	for sx in [-1.0, 1.0]:
		_part(root, Vector3(0.07, 0.11, length * 0.86), Vector3(sx * 0.48, frame_y, -0.05), "under_dark", Vector3.ZERO)
	for z in [fz + 0.35, 0.0, rz - 0.3, -L2 + 0.35]:
		_part(root, Vector3(0.9, 0.07, 0.07), Vector3(0, frame_y, z), "under_dark", Vector3.ZERO)
	# 前悬挂：上下摆臂、转向节、螺旋弹簧 + 减震器、转向横拉杆
	for sx in [-1.0, 1.0]:
		for dy in [-0.09, 0.1]:
			var a := Vector3(sx * 0.45, ay + dy, fz)
			var b := Vector3(sx * 0.72, ay + dy * 0.8, fz)
			_part(root, Vector3(b.distance_to(a), 0.035, 0.12), (a + b) * 0.5, "under_dark", Vector3(0, 0, 0))
		_part(root, Vector3(0.05, 0.24, 0.07), Vector3(sx * 0.73, ay, fz), "under_steel", Vector3.ZERO)
		_spring(root, Vector3(sx * 0.58, ay - 0.08, fz), bottom + 0.04 - (ay - 0.08), 0.065, 6)
		_cyl_part(root, 0.022, 0.25, Vector3(sx * 0.58, ay + 0.12, fz - 0.1), "under_dark", Vector3.ZERO)
		# 刹车盘和卡钳（从轮毂缝里看得见）
		_cyl_part(root, wheel_r * 0.5, 0.025, Vector3(sx * 0.76, ay, fz), "under_steel", Vector3(0, 0, PI * 0.5))
		_part(root, Vector3(0.05, 0.1, 0.12), Vector3(sx * 0.77, ay + wheel_r * 0.32, fz - 0.06), "taillight", Vector3.ZERO)
	_cyl_part(root, 0.016, 1.3, Vector3(0, ay - 0.02, fz - 0.16), "under_steel", Vector3(0, 0, PI * 0.5))
	# 后桥：整体桥壳 + 中间的差速器
	_cyl_part(root, 0.045, 1.45, Vector3(0, ay, rz), "under_dark", Vector3(0, 0, PI * 0.5))
	var diff := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.13
	dm.height = 0.24
	dm.radial_segments = 20
	dm.rings = 10
	diff.mesh = dm
	diff.position = Vector3(0, ay, rz)
	diff.material_override = _mat("under_dark")
	root.add_child(diff)
	_cyl_part(root, 0.06, 0.08, Vector3(0, ay, rz + 0.13), "under_dark", Vector3(PI * 0.5, 0, 0))
	for sx in [-1.0, 1.0]:
		if kind == 2:
			# 皮卡：钢板弹簧（一叠弯钢板）+ 骑马螺栓
			for leaf in 4:
				_part(root, Vector3(0.06, 0.012, 1.1 - leaf * 0.18), Vector3(sx * 0.48, ay + 0.06 + leaf * 0.014, rz), "under_dark", Vector3.ZERO)
			for dz in [-0.05, 0.05]:
				_cyl_part(root, 0.008, 0.16, Vector3(sx * 0.48, ay + 0.02, rz + dz), "under_steel", Vector3.ZERO)
		else:
			_spring(root, Vector3(sx * 0.5, ay + 0.02, rz), bottom + 0.04 - (ay + 0.02), 0.07, 5)
		# 减震器斜着装
		_cyl_part(root, 0.022, 0.32, Vector3(sx * 0.4, ay + 0.12, rz + 0.12), "under_dark", Vector3(0.35, 0, 0))
		_cyl_part(root, wheel_r * 0.48, 0.03, Vector3(sx * 0.7, ay, rz), "under_rust", Vector3(0, 0, PI * 0.5))
	# 发动机油底壳、变速箱、传动轴（带万向节）
	_part(root, Vector3(0.42, 0.16, 0.55), Vector3(0, bottom - 0.17, fz - 0.05), "under_dark", Vector3.ZERO)
	var gear_z := fz - 0.55
	_cyl_part(root, 0.12, 0.6, Vector3(0, bottom - 0.13, gear_z), "under_steel", Vector3(PI * 0.5, 0, 0))
	var shaft_a := Vector3(0, bottom - 0.14, gear_z - 0.3)
	var shaft_b := Vector3(0, ay, rz + 0.17)
	var mid := (shaft_a + shaft_b) * 0.5
	var tilt := atan2(shaft_a.y - shaft_b.y, shaft_a.z - shaft_b.z)
	_cyl_part(root, 0.035, shaft_a.distance_to(shaft_b), mid, "under_dark", Vector3(PI * 0.5 - tilt, 0, 0))
	for e in [shaft_a, shaft_b]:
		_part(root, Vector3(0.08, 0.08, 0.06), e, "under_steel", Vector3.ZERO)
	# 油箱（后桥前面，皮卡挂在大梁外侧）
	if kind == 2:
		_part(root, Vector3(0.22, 0.24, 0.75), Vector3(0.62, frame_y - 0.04, -0.15), "under_dark", Vector3.ZERO).mesh = StreetKit.bevel_mesh(Vector3(0.22, 0.24, 0.75), 0.04)
	else:
		_part(root, Vector3(0.8, 0.18, 0.5), Vector3(0, frame_y - 0.02, rz - 0.55), "under_dark", Vector3.ZERO).mesh = StreetKit.bevel_mesh(Vector3(0.8, 0.18, 0.5), 0.04)
	# 排气：从发动机下来的排气管 → 三元催化 → 消声器 → 尾管伸出后保险杠
	var ex := -0.3
	var ey := bottom - 0.19
	_cyl_part(root, 0.028, fz - 0.4 - (-0.1), Vector3(ex, ey, (fz - 0.4 - 0.1) * 0.5), "under_rust", Vector3(PI * 0.5, 0, 0))
	_cyl_part(root, 0.07, 0.3, Vector3(ex, ey, -0.1 - 0.15), "under_rust", Vector3(PI * 0.5, 0, 0))
	var muff_z := rz + 0.5 if kind == 2 else -0.85
	_cyl_part(root, 0.028, absf(-0.4 - muff_z), Vector3(ex, ey, (-0.4 + muff_z) * 0.5), "under_rust", Vector3(PI * 0.5, 0, 0))
	var muff := _cyl_part(root, 0.11, 0.6, Vector3(ex, ey + 0.02, muff_z - 0.3), "under_rust", Vector3(PI * 0.5, 0, 0))
	muff.scale = Vector3(1.3, 1.0, 0.8)
	var tail_start := muff_z - 0.6
	_cyl_part(root, 0.028, tail_start + L2 + 0.12, Vector3(ex - 0.1, ey + 0.04, (tail_start - L2 - 0.12) * 0.5), "under_rust", Vector3(PI * 0.5, 0, 0))
	_cyl_part(root, 0.034, 0.08, Vector3(ex - 0.1, ey + 0.04, -L2 - 0.1), "chrome", Vector3(PI * 0.5, 0, 0))

func _cyl_part(root: Node3D, r: float, h: float, pos: Vector3, mat: String, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16 if r > 0.05 else 10
	cm.rings = 0
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = _mat(mat)
	root.add_child(mi)
	return mi

## 螺旋弹簧：一根钢丝绕成的螺旋管，按 (高度, 半径, 圈数) 缓存
static var _springs := {}
func _spring(root: Node3D, base: Vector3, h: float, r: float, turns: int) -> void:
	h = maxf(h, 0.08)
	var key := "%.3f|%.3f|%d" % [h, r, turns]
	if not _springs.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wire := 0.011
		var steps := turns * 14
		var sides := 6
		for i in steps + 1:
			var t := float(i) / steps
			var a := t * turns * TAU
			var c := Vector3(cos(a) * r, t * h, sin(a) * r)
			var tan := Vector3(-sin(a) * r * turns * TAU, h, cos(a) * r * turns * TAU).normalized()
			var nrm := Vector3(cos(a), 0, sin(a))
			var bin := tan.cross(nrm).normalized()
			for k in sides:
				var b := TAU * k / sides
				var d := nrm * cos(b) + bin * sin(b)
				st.set_normal(d)
				st.add_vertex(c + d * wire)
		for i in steps:
			for k in sides:
				var a0 := i * sides + k
				var a1 := i * sides + (k + 1) % sides
				var b0 := a0 + sides
				var b1 := a1 + sides
				st.add_index(a0); st.add_index(a1); st.add_index(b0)
				st.add_index(a1); st.add_index(b1); st.add_index(b0)
		_springs[key] = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _springs[key]
	mi.position = base
	mi.material_override = _mat("under_spring")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## 车身下半部分的曲面车壳（原点在车身盒子中心）。沿车长切 N 个截面，每个截面是一圈超椭圆：
## 平面上前后四角收圆，侧面上引擎盖往前微微下压、前后端上下沿倒圆，轮子处底边拱起成轮拱。
## holes：灯腔开口 [[端(1 前 / -1 后), 内侧 x, 外侧 x, 下沿 y, 上沿 y], ...]（y 是离地高度，左右对称各开一个）。
## 端面在开口处挖空，返回 [网格, 修正后的开口]——外侧 x 会收进车壳轮廓里，免得灯腔从侧面穿出来。
static var _shells := {}
func _car_shell(length: float, bottom: float, body_h: float, wheel_r: float, wheel_z: Array, holes: Array = []) -> Array:
	var key := "%.2f|%.2f|%.2f|%.2f|%s" % [length, bottom, body_h, wheel_r, str(holes)]
	if _shells.has(key):
		return _shells[key]
	var L2 := length * 0.5
	var cy := bottom + body_h * 0.5
	var top := bottom + body_h
	var rc := 0.42          # 平面四角圆角
	var rv := 0.13          # 前后端上下沿圆角
	var R := wheel_r + 0.07 # 轮拱半径
	# 截面位置：均匀分布，再在轮拱和两端加密
	var zs := []
	for i in 41:
		zs.append(-L2 + length * i / 40.0)
	for wz in wheel_z:
		for k in range(-6, 7):
			zs.append(float(wz) + R * k / 6.0)
	for e in [-1.0, 1.0]:
		for k in 6:
			zs.append(e * (L2 - rc * k / 6.0 * 0.5))
	zs.sort()
	var clean := []
	for z in zs:
		if clean.is_empty() or z - clean[-1] > 0.012:
			clean.append(clampf(z, -L2, L2))
	var M := 32
	var grid := []
	for z: float in clean:
		var t := clampf((absf(z) - (L2 - rc)) / rc, 0.0, 1.0)
		var w := 0.88 * (0.86 + 0.14 * sqrt(1.0 - t * t))
		var tv := clampf((absf(z) - (L2 - rv)) / rv, 0.0, 1.0)
		var rnd := rv * (1.0 - sqrt(1.0 - tv * tv))
		var yt := top - rnd * 0.8
		if z > 0.0:
			yt -= 0.03 * smoothstep(0.0, L2, z)        # 引擎盖往前微微下压
		var yb := bottom - 0.03 + rnd * 0.6
		for wz in wheel_z:
			var d := absf(z - float(wz))
			if d < R:
				yb = maxf(yb, wheel_r + sqrt(R * R - d * d))
		var ring := []
		for j in M:
			var a := TAU * j / M
			var ca := cos(a)
			var sa := sin(a)
			var ex := signf(ca) * pow(absf(ca), 2.0 / 5.0)
			var ey := signf(sa) * pow(absf(sa), 2.0 / 5.0)
			var x := w * ex * (1.0 - 0.07 * maxf(ey, 0.0))   # 上半截往里收（车门内倾）
			var y := lerpf(yb, yt, ey * 0.5 + 0.5)
			ring.append(Vector3(x, y - cy, z))
		grid.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := grid.size()
	for i in n:
		for j in M:
			var p: Vector3 = grid[i][j]
			var dz: Vector3 = grid[mini(i + 1, n - 1)][j] - grid[maxi(i - 1, 0)][j]
			var da: Vector3 = grid[i][(j + 1) % M] - grid[i][(j - 1 + M) % M]
			var nr := da.cross(dz).normalized()
			if nr.dot(Vector3(p.x, p.y - ((grid[i][M / 4] as Vector3).y + (grid[i][3 * M / 4] as Vector3).y) * 0.5, 0.0)) < 0.0:
				nr = -nr
			st.set_normal(nr)
			st.set_uv(Vector2(float(j) / M, (p.z + L2) / length))
			st.add_vertex(p)
	for i in n - 1:
		for j in M:
			var a0 := i * M + j
			var a1 := i * M + (j + 1) % M
			var b0 := (i + 1) * M + j
			var b1 := (i + 1) * M + (j + 1) % M
			st.add_index(a0); st.add_index(b0); st.add_index(a1)
			st.add_index(a1); st.add_index(b0); st.add_index(b1)
	# 前后两端的端面：平的竖直面，按灯腔开口切成几块分别三角化，开口处留空
	var next := n * M
	var fixed := []
	for e in [0, n - 1]:
		var sgn := -1.0 if e == 0 else 1.0
		var face := Vector3(0, 0, sgn)
		var ring2 := PackedVector2Array()
		for j in M:
			var q: Vector3 = grid[e][j]
			ring2.append(Vector2(q.x, q.y))
		var end_holes := []
		var ymax := -INF
		for v in ring2:
			ymax = maxf(ymax, v.y)
		for h in holes:
			if float(h[0]) == sgn:
				var y0: float = float(h[3]) - cy
				var y1: float = float(h[4]) - cy
				# 开口不能高过端面上沿（圆角那一圈留 4 厘米），高了整体往下挪
				var over := y1 - (ymax - 0.04)
				if over > 0.0:
					y0 -= over
					y1 -= over
					h = [h[0], h[1], h[2], y0 + cy, y1 + cy]
				var x1 := minf(float(h[2]), minf(_ring_half(ring2, y0), _ring_half(ring2, y1)) - 0.03)
				var x0 := float(h[1])
				if sgn < 0.0:
					x0 = minf(x0, x1 - 0.16)       # 尾灯至少 16 厘米宽，往里收
				end_holes.append([x0, x1, y0, y1])
				fixed.append([sgn, x0, x1, float(h[3]), float(h[4])])
		var pieces := []
		var big := 5.0
		if end_holes.is_empty():
			pieces.append(Rect2(-big, -big, big * 2, big * 2))
		else:
			var hh: Array = end_holes[0]
			var x0: float = hh[0]
			var x1: float = hh[1]
			pieces.append(Rect2(-big, -big, big * 2, hh[2] + big))                  # 灯下面
			pieces.append(Rect2(-big, hh[3], big * 2, big - hh[3]))                  # 灯上面
			pieces.append(Rect2(-big, hh[2], big - x1, hh[3] - hh[2]))               # 左灯外侧
			pieces.append(Rect2(-x0, hh[2], x0 * 2, hh[3] - hh[2]))                  # 两灯之间
			pieces.append(Rect2(x1, hh[2], big - x1, hh[3] - hh[2]))                 # 右灯外侧
		for r: Rect2 in pieces:
			var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
			for poly: PackedVector2Array in Geometry2D.intersect_polygons(ring2, rp):
				var tris := Geometry2D.triangulate_polygon(poly)
				var start := next
				for v in poly:
					st.set_normal(face); st.set_uv(Vector2(v.x, v.y)); st.add_vertex(Vector3(v.x, v.y, sgn * L2))
					next += 1
				for t in range(0, tris.size(), 3):
					var a := start + tris[t]
					var b := start + tris[t + 1]
					var c := start + tris[t + 2]
					# 朝外的一面是正面（Godot 顺时针为正面）
					var pa := poly[tris[t]]
					var pb := poly[tris[t + 1]]
					var pc := poly[tris[t + 2]]
					var ccw := (pb - pa).cross(pc - pa) > 0.0
					if ccw == (sgn > 0.0):
						st.add_index(a); st.add_index(c); st.add_index(b)
					else:
						st.add_index(a); st.add_index(b); st.add_index(c)
	var mesh := st.commit()
	_shells[key] = [mesh, fixed]
	return _shells[key]

## 车壳端面轮廓在某个高度的半宽
static func _ring_half(ring: PackedVector2Array, y: float) -> float:
	var best := 0.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if (a.y - y) * (b.y - y) <= 0.0 and absf(b.y - a.y) > 0.00001:
			best = maxf(best, absf(lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))))
	return best

## 灯腔：一个只有四壁和后壁、口朝外的小盒子（镀铬反光碗），里面一颗灯泡，外面一片和车壳端面齐平的灯罩
static var _housings := {}
func _car_lamp(root: Node3D, ctr: Vector3, size: Vector2, sgn: float, rear: bool, amber := false) -> void:
	var depth := 0.1
	var hk := "%.3f|%.3f" % [size.x, size.y]
	if not _housings.has(hk):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hx := size.x * 0.5
		var hy := size.y * 0.5
		# 口在 z=0，往 -z 凹进去；法线朝盒子里面
		var c := [Vector3(-hx, -hy, 0), Vector3(hx, -hy, 0), Vector3(hx, hy, 0), Vector3(-hx, hy, 0)]
		var b := [Vector3(-hx * 0.8, -hy * 0.75, -depth), Vector3(hx * 0.8, -hy * 0.75, -depth), Vector3(hx * 0.8, hy * 0.75, -depth), Vector3(-hx * 0.8, hy * 0.75, -depth)]
		for i in 4:
			var j := (i + 1) % 4
			var quad := [c[i], c[j], b[j], b[i]]
			var nr: Vector3 = (quad[1] - quad[0]).cross(quad[3] - quad[0]).normalized()
			if nr.dot(-(quad[0] + quad[1]) * 0.5 * Vector3(1, 1, 0)) < 0.0:
				nr = -nr
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(nr); st.add_vertex(quad[k])
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(Vector3(0, 0, 1)); st.add_vertex(b[k])
		var m := st.commit()
		# 正反两面都朝里：翻一下绕序保证从开口看进去是正面
		_housings[hk] = m
	var cup := MeshInstance3D.new()
	cup.mesh = _housings[hk]
	cup.material_override = _mat("lamp_cup")
	cup.position = ctr
	cup.rotation.y = 0.0 if sgn > 0.0 else PI
	cup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(cup)
	# 灯泡 / LED 条
	var bulb_mat := "taillight" if rear else ("stripe_yellow" if amber else "headlight")
	_part(root, Vector3(size.x * 0.45, size.y * 0.3, 0.03), ctr + Vector3(0, 0, -sgn * depth * 0.7), bulb_mat, Vector3.ZERO)
	# 灯罩：贴着端面，略微凸出 3 毫米
	_part(root, Vector3(size.x, size.y, 0.008), ctr + Vector3(0, 0, sgn * 0.003), "lens_red" if rear else "lens_clear", Vector3.ZERO)

func _badging(root:Node3D,at:Vector3,text:String,px:float,front:bool):
	var emblem:=Label3D.new()
	emblem.font=Fonts.get_font("road")
	emblem.text=text
	emblem.pixel_size=px
	emblem.shaded=true
	emblem.font_size=48
	emblem.outline_size=0
	emblem.position=at
	emblem.rotation.y=0 if front else PI
	emblem.visibility_range_end=27
	root.add_child(emblem)

func _parked_car(pos:Vector3,yaw:float,paint:String,kind:int,length:float):
	# 被雪埋了一半的车：轿车 / SUV / 皮卡三种。车头朝本地 +Z。
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	var wheel_r := 0.33 if kind == 0 else 0.4
	var bottom := wheel_r * 1.1
	var body_h := 0.5 if kind == 0 else 0.62
	var body_top := bottom + body_h
	var L2 := length * 0.5
	# 车身下半部分（碰撞也用它）：圆润的曲面车壳，四角收圆、两侧微微内倾、四个真正的轮拱。
	# 前后端面上挖出灯腔，灯装在车身里面，外面盖灯罩。
	var grille_h: float = [0.235, 0.262, 0.308][kind]
	var grille_half: float = [0.447, 0.464, 0.52][kind]
	var face_y := body_top - 0.134 - 0.012 - grille_h * 0.5     # 车头端面上沿往下，格栅和前灯的中线
	var tail: Array = [[0.19, 0.13, 0.46], [0.235, 0.24, 0.56], [0.2, 0.2, 0.6]][kind]
	var holes := [
		[1.0, grille_half + 0.025, 0.72, face_y - 0.055, face_y + 0.055],
		[-1.0, tail[2], 0.72, body_top - tail[0] - tail[1] * 0.5, body_top - tail[0] + tail[1] * 0.5],
	]
	var shell := _car_shell(length, bottom, body_h, wheel_r, [length * 0.31, -length * 0.31], holes)
	_box(Vector3(1.76, body_h, length), Vector3(0, bottom + body_h * 0.5, 0), paint, true, 0.0, root).mesh = shell[0]
	for h in shell[1]:
		var hw: float = h[2] - h[1]
		for sx in [-1.0, 1.0]:
			var c := Vector3(sx * (h[1] + h[2]) * 0.5, (h[3] + h[4]) * 0.5, h[0] * L2)
			var sz := Vector2(hw, h[4] - h[3])
			if h[0] > 0.0:
				# 前灯里面靠外的一小段是琥珀色转向灯
				_car_lamp(root, c + Vector3(-sx * hw * 0.14, 0, 0), Vector2(hw * 0.72, sz.y), 1.0, false)
				_car_lamp(root, c + Vector3(sx * hw * 0.36, 0, 0), Vector2(hw * 0.28, sz.y), 1.0, false, true)
			else:
				_car_lamp(root, c, sz, -1.0, true)
	# 车身底下的黑色裙边（两个轮子之间）
	_box(Vector3(1.7, 0.2, length * 0.62 - wheel_r * 2.0), Vector3(0, bottom - 0.08, 0), "plastic_black", false, 0.0, root)
	# 车身腰线、保险杠、格栅、车灯、车牌
	_box(Vector3(1.86, 0.04, length - 0.3), Vector3(0, bottom + body_h * 0.62, 0), "plastic_black", false, 0.0, root)
	for e in [-1, 1]:
		_box(Vector3(1.9, 0.22, 0.16), Vector3(0, bottom + 0.08, e * (L2 + 0.04)), "plastic_black", false, 0.0, root)
		_box(Vector3(0.32, 0.1, 0.04), Vector3(0, bottom + 0.26, e * (L2 + 0.11)), "plate", false, 0.0, root)
	for sx in [-1, 1]:
		# 后保险杠上的反光片和泊车探头
		_part(root,Vector3(0.126,0.044,0.014),Vector3(sx*0.767,bottom+0.077,-L2-0.124),"taillight",Vector3.ZERO)
		for off in [0.28,0.593]:
			_part(root,Vector3(0.037,0.037,0.017),Vector3(sx*off,bottom+0.099,-L2-0.122),"steel",Vector3.ZERO)
		_part(root,Vector3(0.044,0.091,0.076),Vector3(sx*0.839,bottom+0.11,L2+0.1),"steel_dark",Vector3.ZERO)
	_part(root,Vector3(0.36,0.035,0.081),Vector3(0,bottom+0.33,-L2-0.051),"steel",Vector3.ZERO)
	_car_chassis(root, length, wheel_r, bottom, kind)
	# 轮子（轮胎 + 轮毂），一半埋在雪里
	for sx in [-1, 1]:
		for e in [-1, 1]:
			var wp := Vector3(sx * 0.82, wheel_r, e * length * 0.31)
			_wheel(root, wp, wheel_r, sx)

	# 车舱：车窗、斜的前后挡风玻璃、车顶、A 柱、后视镜
	var cab_len: float
	var cab_z: float
	var glass_h := 0.46 if kind == 0 else 0.55
	var ws_tilt := 0.58 if kind == 0 else 0.42
	var rear_tilt := -0.8 if kind == 0 else -1.34
	match kind:
		0:
			cab_len = length * 0.34
			cab_z = -length * 0.06
		1:
			cab_len = length * 0.55
			cab_z = -length * 0.1
		_:
			cab_len = length * 0.24
			cab_z = length * 0.08
	# 前灯分腔、进气格栅、门缝、B 柱及侧窗密封条。
	var face:=Vector3(0,face_y,L2+0.03)
	var rear:=Vector3(0,body_top-0.13,-L2-0.006)
	match kind:
		0: # Ford Crown Victoria
			_part(root,Vector3(0.893,0.235,0.049),face,"rim",Vector3.ZERO).mesh=StreetKit.bevel_mesh(Vector3(0.893,0.235,0.049),0.021)
			_part(root,Vector3(0.835,0.19,0.033),face+Vector3.BACK*0.024,"plastic_black",Vector3.ZERO)
			for i in 14:
				_part(root,Vector3(0.013,0.18,0.023),face+Vector3(i*0.059-0.384,0,0.044),"rim",Vector3.ZERO)
			_part(root,Vector3(0.211,0.093,0.046),face+Vector3.BACK*0.071,"sign_blue",Vector3.ZERO).mesh=StreetKit.bevel_mesh(Vector3(0.211,0.093,0.046),0.021)
			_badging(root,face+Vector3.BACK*0.097,"Ford",0.00131,true)
			_badging(root,rear,"CROWN   VICTORIA",0.00106,false)
		1: # Jeep Grand Cherokee
			_part(root,Vector3(0.928,0.262,0.072),face,paint,Vector3.ZERO)
			for i in range(-3,4):
				var at:=face+Vector3(i*0.124,0,0.045)
				_part(root,Vector3(0.107,0.227,0.036),at,"rim",Vector3.ZERO).mesh=StreetKit.bevel_mesh(Vector3(0.107,0.227,0.036),0.017)
				_part(root,Vector3(0.077,0.197,0.025),at+Vector3.BACK*0.018,"plastic_black",Vector3.ZERO)
			_badging(root,face+Vector3(0,0.098,0.065),"Jeep",0.00156,true)
			_badging(root,rear,"Jeep",0.002,false)
		2: # Chevrolet Silverado
			_part(root,Vector3(0.978,0.308,0.067),face,"steel_dark",Vector3.ZERO)
			for i in [-1,0,1]:
				_part(root,Vector3(1.04,0.063 if i==0 else 0.025,0.064),face+Vector3(0,i*0.14,0.038),"rim",Vector3.ZERO)
			for at in [face+Vector3.BACK*0.083,rear]:
				_part(root,Vector3(0.245,0.056,0.027),at,"stripe_yellow",Vector3.ZERO)
				_part(root,Vector3(0.105,0.109,0.032),at,"stripe_yellow",Vector3.ZERO)
			_badging(root,rear+Vector3(0.375,-0.052,0),"SILVERADO",0.000915,false)
	for s in [-1,1]:
		_part(root,Vector3(0.71,0.025,0.033),Vector3(s*0.37,body_top+0.134,cab_z+cab_len/2+glass_h/tan(ws_tilt)*0.8),"tire",Vector3(0,s*0.041,s*0.074))
		for h in [-0.33,0.08]:
			if kind==2 and h<0:continue
			_part(root,Vector3(0.05,0.053,0.204),Vector3(s*0.891,body_top-0.095,cab_z+h*cab_len),"rim",Vector3.ZERO)
	for s in [-1,1]:
		_part(root,Vector3(0.125,0.054,0.04),Vector3(s*0.66,bottom+0.08,L2+0.13),"headlight",Vector3.ZERO)
		_part(root,Vector3(0.035,0.029,cab_len),Vector3(s*0.797,body_top+0.019,cab_z),"rim",Vector3.ZERO)
		for z in [-0.48,0.0,0.48]:
			if z==0 and kind==2: continue
			var at: float = cab_z+z*cab_len
			_part(root,Vector3(0.061,glass_h,0.076),Vector3(s*0.797,body_top+glass_h/2,at),"plastic_black",Vector3.ZERO)
			_part(root,Vector3(0.011,body_h*0.93,0.013),Vector3(s*0.881,body_top-body_h/2,at),"tire",Vector3.ZERO)
		if kind==1:
			for z in [-0.4,0.4]:
				_part(root,Vector3(0.08,0.16,0.24),Vector3(s*0.686,body_top+glass_h+0.11,cab_z+z*cab_len),"plastic_black",Vector3.ZERO)
			_part(root,Vector3(0.083,0.064,cab_len*0.91),Vector3(s*0.686,body_top+glass_h+0.21,cab_z),"rim",Vector3.ZERO)
	# 从侧窗能看到方向盘、仪表遮光罩、门内板和安全带。
	var steering:=MeshInstance3D.new()
	var rim_mesh:=TorusMesh.new()
	rim_mesh.inner_radius=0.14
	rim_mesh.outer_radius=0.163
	rim_mesh.rings=20
	rim_mesh.ring_segments=6
	steering.mesh=rim_mesh
	steering.position=Vector3(0.4,body_top+0.138,cab_z+cab_len*0.35)
	steering.rotation.x=1.18
	steering.material_override=_mat("tire")
	root.add_child(steering)
	_part(root,Vector3(0.32,0.047,0.038),steering.position,"plastic_black",Vector3.ZERO)
	_part(root,Vector3(0.115,0.102,0.23),steering.position+Vector3(0,-0.03,0.093),"tire",Vector3(0.39,0,0))
	_part(root,Vector3(0.38,0.116,0.18),Vector3(0.4,body_top+0.15,cab_z+cab_len/2),"plastic_black",Vector3.ZERO)
	for side in [-1,1]:
		_part(root,Vector3(0.04,glass_h*0.76,0.044),Vector3(side*0.598,body_top+0.18,cab_z+0.09),"tire",Vector3(0,0,-side*0.46))
		_part(root,Vector3(0.042,0.09,cab_len*0.94),Vector3(side*0.745,body_top+0.034,cab_z),"leather",Vector3.ZERO)
		_part(root,Vector3(0.045,0.028,0.31),Vector3(side*0.724,body_top+0.085,cab_z+0.28),"rim",Vector3.ZERO)
		if kind!=2:
			_part(root,Vector3(0.037,0.037,0.15),Vector3(side*0.886,body_top-0.13,cab_z-cab_len*0.33),"chrome",Vector3.ZERO)
	var roof_y := body_top + glass_h
	var panes := 1 if kind==2 else 2
	for s in [-1,1]:
		for j in panes:
			var pane_z := cab_z+cab_len*((j+0.5)/panes-0.5)
			_box(Vector3(0.031,glass_h-0.046,cab_len/panes-0.065),Vector3(s*0.781,body_top+glass_h/2,pane_z),"auto_glass",false,0,root)
		var seat_z := cab_z+cab_len*0.08
		_part(root,Vector3(0.48,0.32,0.155),Vector3(s*0.41,body_top+0.085,seat_z),"tire",Vector3(-0.17,0,0)).mesh=StreetKit.bevel_mesh(Vector3(0.48,0.32,0.155),0.064)
		_part(root,Vector3(0.29,0.155,0.13),Vector3(s*0.41,body_top+0.31,seat_z-0.04),"plastic_black",Vector3.ZERO).mesh=StreetKit.bevel_mesh(Vector3(0.29,0.155,0.13),0.048)
		_part(root,Vector3(0.065,0.056,0.17),Vector3(s*0.72,roof_y-0.023,cab_z),"plastic_black",Vector3.ZERO)
		_part(root,Vector3(0.09,0.08,0.21),Vector3(s*0.845,body_top+0.114,cab_z+cab_len/2+0.09),"plastic_black",Vector3.ZERO)
	_box(Vector3(1.48,0.11,0.39),Vector3(0,body_top+0.049,cab_z+cab_len/2),"tire",false,0,root)
	_box(Vector3(1.47,0.15,0.13),Vector3(0,body_top+0.065,cab_z-cab_len*0.41),"tire",false,0,root)
	_box(Vector3(0.24,0.047,0.063),Vector3(0,body_top-0.124,-L2-0.034),"chrome",false,0,root)
	_box(Vector3(1.62, 0.07, cab_len + 0.08), Vector3(0, roof_y + 0.03, cab_z), paint, true, 0.0, root).mesh=StreetKit.bevel_mesh(Vector3(1.62,0.07,cab_len+0.08),0.032)
	# 车窗密封胶条、前后围、雨刷及侧镜外壳。
	for s in [-1,1]:
		_part(root,Vector3(0.045,0.041,cab_len),Vector3(s*0.79,roof_y-0.022,cab_z),"tire",Vector3.ZERO)
		_part(root,Vector3(0.146,0.067,length-0.16),Vector3(s*0.794,body_top-0.014,0),paint,Vector3.ZERO).mesh=StreetKit.bevel_mesh(Vector3(0.146,0.067,length-0.16),0.031)
		_part(root,Vector3(0.17,0.093,0.04),Vector3(s*0.99,body_top+0.12,cab_z+cab_len/2+0.057),"rim",Vector3.ZERO)
		for end in [-1,1]:
			_part(root,Vector3(0.29,0.145,0.12),Vector3(s*0.78,bottom-0.012,end*L2),"tire",Vector3.ZERO).mesh=StreetKit.bevel_mesh(Vector3(0.29,0.145,0.12),0.056)
	var ws_len := glass_h / sin(ws_tilt)
	var ws_z := cab_z + cab_len * 0.5 + ws_len * cos(ws_tilt) * 0.5
	_part(root, Vector3(1.56, 0.05, ws_len), Vector3(0, body_top + glass_h * 0.5, ws_z), "auto_glass", Vector3(ws_tilt, 0, 0))
	for sx in [-1, 1]:
		_part(root, Vector3(0.07, 0.07, ws_len), Vector3(sx * 0.79, body_top + glass_h * 0.5, ws_z), paint, Vector3(ws_tilt, 0, 0))
		_box(Vector3(0.18, 0.11, 0.07), Vector3(sx * 0.99, body_top + 0.12, cab_z + cab_len * 0.5 + 0.1), paint, false, 0.0, root)
		# 门把手
		_box(Vector3(0.03, 0.03, 0.14), Vector3(sx * 0.89, bottom + body_h * 0.75, cab_z + 0.25), "chrome", false, 0.0, root)
	if kind == 2:
		# 皮卡：后窗竖直，后面是装满雪的货斗
		_box(Vector3(1.56, glass_h, 0.05), Vector3(0, body_top + glass_h * 0.5, cab_z - cab_len * 0.5), "auto_glass", false, 0.0, root)
		var bed_len := L2 + cab_z - cab_len * 0.5 - 0.1
		var bed_z := -L2 + bed_len * 0.5 + 0.02
		for sx in [-1, 1]:
			_box(Vector3(0.07, 0.42, bed_len), Vector3(sx * 0.885, body_top + 0.21, bed_z), paint, false, 0.0, root)
		_box(Vector3(1.84, 0.42, 0.07), Vector3(0, body_top + 0.21, -L2 + 0.035), paint, false, 0.0, root)
		_box(Vector3(1.69,0.24,bed_len-0.1),Vector3(0,body_top+0.12,bed_z),"snow",false,0,root)
		Drift.drift(root,_mat("snow"),Vector3(0,body_top+0.24,bed_z),1.72,bed_len,0.23)
	else:
		var rr_len := glass_h / maxf(sin(-rear_tilt), 0.2)
		var rr_z := cab_z - cab_len * 0.5 - rr_len * cos(rear_tilt) * 0.5
		_part(root, Vector3(1.56, 0.05, rr_len), Vector3(0, body_top + glass_h * 0.5, rr_z), "auto_glass", Vector3(rear_tilt, 0, 0))
		# 后备箱 / 尾门上的雪
		var trunk := rr_z-rr_len*cos(rear_tilt)*0.5+L2
		Drift.drift(root,_mat("snow"),Vector3(0,body_top,-L2+trunk/2),1.72,trunk,0.095)
	var snow := _mat("snow")
	Drift.drift(root,snow,Vector3(0,roof_y+0.065,cab_z),1.63,cab_len+0.09,0.135+0.052*sin(pos.x+pos.z),0.0,kind==1)
	var hood_len := L2-(ws_z+ws_len*cos(ws_tilt)*0.5)
	Drift.drift(root,snow,Vector3(0,body_top,L2-hood_len/2),1.74,hood_len+0.13,0.113)
	for offset in [-0.36,0.36]:
		var pivot := Vector3(offset,body_top+glass_h/2,ws_z)+Vector3(0,0.039,ws_len*0.31).rotated(Vector3.RIGHT,ws_tilt)
		_part(root,Vector3(0.61,0.028,0.031),pivot,"tire",Vector3(ws_tilt,0.13,-0.071))
	var base := Vector3(0,body_top+glass_h/2,ws_z)+Vector3(0,0.026,ws_len*0.24).rotated(Vector3.RIGHT,ws_tilt)
	Drift.drift(root,snow,base,1.57,ws_len*0.58,0.066,ws_tilt)
	# 风吹起的雪堆在轮子周围积得最多，车底中间被车身挡着积得少，能看见底盘
	for sx in [-1, 1]:
		for wz in [length * 0.31, -length * 0.31]:
			_snow_bank_local(root, Vector3(sx * 1.0, 0, wz + sx * 0.08), 1.15, wheel_r * 0.62)


func _wheel(parent: Node3D, pos: Vector3, r: float, sx: int) -> void:
	var tire := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = r
	tm.bottom_radius = r
	tm.height = 0.24
	tm.radial_segments = 36
	tm.rings = 0
	tire.mesh = tm
	tire.material_override = _mat("tire")
	tire.position = pos
	tire.rotation.z = PI * 0.5
	parent.add_child(tire)
	var rim := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = r * 0.6
	rm.bottom_radius = r * 0.6
	rm.height = 0.05
	rm.radial_segments = 32
	rm.rings = 0
	rim.mesh = rm
	rim.material_override = _mat("rim")
	rim.position = pos + Vector3(sx * 0.11, 0, 0)
	rim.rotation.z = PI * 0.5
	parent.add_child(rim)
	var lip := TorusMesh.new()
	lip.outer_radius=r*0.635
	lip.inner_radius=r*0.552
	lip.rings=32
	lip.ring_segments=6
	var bead := MeshInstance3D.new()
	bead.mesh=lip
	bead.material_override=_mat("chrome")
	bead.rotation.z=PI/2
	bead.position=pos+Vector3(sx*0.131,0,0)
	parent.add_child(bead)
	for lug in 5:
		var theta:=TAU*lug/5
		_part(parent,Vector3(0.029,0.026,0.026),pos+Vector3(sx*0.146,cos(theta)*0.067,sin(theta)*0.067),"chrome",Vector3(theta,0,0))
	for i in 8:
		var a := TAU*i/8
		_part(parent,Vector3(0.018,r*0.29,r*0.17),pos+Vector3(sx*0.138,cos(a)*r*0.38,sin(a)*r*0.38),"tire",Vector3(a,0,0))
		var b := PI*(i-3.5)/8
		_part(parent,Vector3(0.087,0.059,r*0.46),pos+Vector3(sx*0.085,cos(b)*r*1.07,sin(b)*r*1.07),"plastic_black",Vector3(b,0,0))


## 带旋转的部件（挂在 parent 下）
func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: String, rot: Vector3) -> MeshInstance3D:
	var mi := _box(size, pos, mat, false, 0.0, parent)
	mi.rotation = rot
	return mi


## 芝加哥公交大巴：白车身、蓝色腰线、一排车窗、车顶积雪，轮子陷在雪里
func _bus(pos: Vector3, yaw: float) -> void:
	sk.begin(pos, yaw)
	var L := 12.0
	sk.part(Vector3(2.55, 2.6, L), Vector3(0, 1.75, 0), "bus_white", 0.12)
	sk.part(Vector3(2.57, 0.25, L - 0.2), Vector3(0, 1.05, 0), "stripe_blue", 0.01)
	Drift.drift(sk._root,_mat("snow"),Vector3(0,3.05,0),2.53,L,0.155)
	for sd in [-1.0, 1.0]:
		var sx: float = sd
		for w in 6:
			sk.part(Vector3(0.02, 0.95, 1.5), Vector3(sx * 1.28, 2.25, -L * 0.5 + 1.6 + w * 1.75), "glass_dark", 0.005)
		for wz in [-L * 0.5 + 2.4, L * 0.5 - 2.6]:
			var wzz: float = wz
			sk.cyl(0.5, 0.5, 0.3, Vector3(sx * 1.1, 0.45, wzz), "tire", 14, Vector3(0, 0, PI * 0.5))
	sk.part(Vector3(2.3, 1.2, 0.02), Vector3(0, 2.3, L * 0.5 + 0.01), "glass_dark", 0.005)     # 前风挡
	sk.part(Vector3(1.6, 0.25, 0.03), Vector3(0, 2.98, L * 0.5 + 0.02), "glass_dark", 0.005)  # 路牌屏（灭了）
	sk.part(Vector3(0.9, 1.9, 0.02), Vector3(1.28, 1.45, L * 0.5 - 1.2), "door_train", 0.01, Vector3(0, PI * 0.5, 0))
	sk.collide(Vector3(2.55, 3.1, L), Vector3(0, 1.55, 0))
	sk.finish()
	_snow_bank(pos + Vector3(0, 0, 0).rotated(Vector3.UP, yaw) + Vector3(-1.8, 0, 0).rotated(Vector3.UP, yaw), 8.0, 0.55)


## 被撞倒的路灯：杆子斜躺在地上，灯头砸碎了，底座翻起来
func _fallen_lamp(pos: Vector3, yaw: float) -> void:
	sk.begin(pos, yaw)
	sk.part(Vector3(0.5, 0.3, 0.5), Vector3(0, 0.15, 0), "concrete", 0.03, Vector3(0.3, 0, 0))
	sk.cyl(0.1, 0.13, 7.4, Vector3(0, 0.25, 3.7), "steel_dark", 10, Vector3(PI * 0.5 - 0.04, 0, 0))
	sk.part(Vector3(0.14, 0.12, 1.8), Vector3(0.9, 0.42, 7.3), "steel_dark", 0.01, Vector3(0, 1.4, 0.2))
	sk.part(Vector3(0.6, 0.2, 0.35), Vector3(1.7, 0.18, 7.5), "lamp_off", 0.02, Vector3(0.3, 1.4, 0.5))
	for k in 6:
		sk.part(Vector3(0.12, 0.01, 0.09), Vector3(_rng.randf_range(1.0, 2.4), 0.02, _rng.randf_range(7.0, 8.2)), "glass_dark", 0.0, Vector3(0, _rng.randf() * TAU, 0))
	sk.collide(Vector3(0.3, 0.4, 7.4), Vector3(0, 0.2, 3.7))
	sk.finish()


func _street_lamp(pos: Vector3, side: int) -> void:
	sk.begin(pos,0)
	sk.cyl(0.075,0.129,7.47,Vector3(0,3.735,0),"steel_dark",16)
	sk.collide(Vector3(0.225,7.48,0.225),Vector3(0,3.74,0))
	sk.cyl(0.145,0.24,0.68,Vector3(0,0.34,0),"steel",12)
	for y in [0.67,6.46,7.37]:
		sk.cyl(0.15,0.15,0.082,Vector3(0,y,0),"rim",12)
	sk.cyl(0.055,0.069,2.18,Vector3(-side*1.05,7.51,0),"steel",12,Vector3(0,0,side*1.44))
	sk.cyl(0.036,0.04,1.55,Vector3(-side*0.54,7.0,0),"steel",10,Vector3(0,0,side*0.78))
	sk.part(Vector3(0.79,0.22,0.39),Vector3(-side*2.11,7.6,0),"steel_dark",0.105)
	sk.part(Vector3(0.52,0.1,0.31),Vector3(-side*2.18,7.478,0),"lamp_off",0.048)
	sk.part(Vector3(0.72,0.086,0.34),Vector3(-side*2.11,7.711,0),"snow",0.041)
	sk.finish()
	preload("res://scripts/world/breakaway.gd").fit(sk._root)

func _twig(st: SurfaceTool, a: Vector3, dir: Vector3, length: float, radius: float, level: int, rng: RandomNumberGenerator):
	var count := 7 if level>1 else 4
	var axis := dir.cross(Vector3.RIGHT).normalized()
	var end := a+dir*length
	for i in count:
		var n := axis.rotated(dir,TAU*i/count)
		var next := axis.rotated(dir,TAU*(i+1)/count)
		for k in [0,1,2,2,1,3]:
			var normal := n if k<2 else next
			st.set_normal(normal)
			st.add_vertex((a+normal*radius) if k%2==0 else (end+normal*radius*0.41))
	if level==0: return
	for i in 3:
		var turn := rng.randf_range(0.28,0.85) if i!=0 else 0.22
		var growth := (dir.rotated(axis.rotated(dir,i*2.094+rng.randf_range(-0.4,0.4)),turn)+Vector3.UP*0.17).normalized()
		_twig(st,a.lerp(end,1.0-0.21*i),growth,length*rng.randf_range(0.44,0.72),radius*0.52,level-1,rng)

func _bare_tree(pos: Vector3) -> void:
	_map_rect(pos,2.6,2.6,"tree")
	var h := _rng.randf_range(5.0,7.5)
	var rng := RandomNumberGenerator.new()
	rng.seed=hash(pos)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := _cylinder(0.083,0.237,h,pos+Vector3.UP*h*0.5,"bark",Vector3.ZERO)
	trunk.mesh.radial_segments=16
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape=CylinderShape3D.new()
	collision.shape.radius=0.21
	collision.shape.height=h
	body.add_child(collision)
	trunk.add_child(body)
	for k in 5:
		var ang := _rng.randf()*TAU
		var tilt := _rng.randf_range(0.5,0.9)
		var blen := _rng.randf_range(1.8,3.2)
		var start_y := h*_rng.randf_range(0.55,0.9)
		var dir := Vector3(sin(ang)*sin(tilt),cos(tilt),cos(ang)*sin(tilt))
		_twig(st,Vector3.UP*start_y,dir,blen*0.77,0.09,3,rng)
	_twig(st,Vector3.UP*(h-0.14),Vector3.UP,1.36,0.084,3,rng)
	var twigs := MeshInstance3D.new()
	twigs.mesh=st.commit()
	twigs.material_override=_mat("bark")
	twigs.position=pos
	twigs.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(twigs)

func _debris(pos: Vector3) -> void:
	# 城市被遗弃后的杂物：没人收的垃圾堆、丢下的行李、购物车、油桶
	var r := _rng.randf()
	var yaw := _rng.randf() * TAU
	if r < 0.45:
		sk.trash_pile(pos, yaw, _rng.randi_range(2, 7), _rng)
	elif r < 0.6:
		var keys := ["suit_red", "suit_blue", "suit_black", "suit_tan"]
		sk.suitcase(pos, yaw, keys[_rng.randi() % 4], _rng.randf() < 0.7)
	elif r < 0.7:
		sk.shopping_cart(pos, yaw, _rng.randf() < 0.5)
	elif r < 0.8:
		sk.oil_drum(pos, "drum_rust", _rng.randf() < 0.4)
	elif r < 0.9:
		sk.trash_pile(pos, yaw, 1, _rng)
	else:
		_trash_can(pos)


## 住宅街上的固定设施和“临时封锁”的痕迹
func _residential_props(z_start: float, z_end: float) -> void:
	# 消防栓、停车计时器
	for side in [-1, 1]:
		var z := LOTS_START_Z + 6.0 + (8.0 if side > 0 else 0.0)
		while z < z_end - 4.0:
			sk.hydrant(Vector3(side * 6.1, 0, z), PI * 0.5 * side)
			z += 33.0
	# 路口：路牌、报箱、邮筒、红绿灯
	sk.street_sign(Vector3(-6.4, 0, ARTERIAL_Z + 7.6), "W LAKE ST", "N LARAMIE AVE")
	sk.newspaper_box(Vector3(6.6, 0, ARTERIAL_Z + 7.2), PI, "news_blue")
	sk.newspaper_box(Vector3(7.2, 0, ARTERIAL_Z + 7.2), PI, "news_red")
	sk.mailbox(Vector3(-7.4, 0, ARTERIAL_Z + 7.4), PI)
	sk.traffic_light(Vector3(6.4, 0, ARTERIAL_Z + 6.0), PI)
	sk.traffic_light(Vector3(-6.4, 0, ARTERIAL_Z - 6.0), 0.0)
	# 街口留出双向通道。
	sk.sawhorse(Vector3(-4.38,0,-9),PI/2)
	sk.notice_sign(Vector3(-4.4,0,-10.4),PI,"SLOW")
	# 一户人家前院里有人搭过帐篷、烧过火（现在没人了，桶里还有余烬）
	var tz := LOTS_START_Z + 3.0 * LOT_WIDTH + 5.0
	sk.tent(Vector3(-LOT_FRONT - 2.8, 0, tz), PI * 0.5 + 0.2, "tarp_blue", 2.6, 2.0, 1.5)
	sk.burn_barrel(Vector3(-LOT_FRONT - 0.6, 0, tz + 2.2), true)
	sk.pallet(Vector3(-LOT_FRONT - 1.0, 0, tz - 2.2), 0.4)
	sk.trash_pile(Vector3(-LOT_FRONT - 3.5, 0, tz + 2.6), 0.0, 5, _rng)


func _trash_can(pos: Vector3) -> void:
	# 芝加哥的带轮塑料垃圾桶：黑色是垃圾，蓝色是回收
	var color := "cart_blue" if _rng.randf() < 0.35 else "cart_black"
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = _rng.randf() * TAU
	add_child(root)
	if _rng.randf() < 0.3:
		# 被风吹倒了
		root.rotation.x = PI * 0.5
		root.position.y = 0.35
	_box(Vector3(0.6, 1.0, 0.7), Vector3(0, 0.52, 0), color, false, 0.0, root)
	_box(Vector3(0.66, 0.06, 0.78), Vector3(0, 1.05, 0.02), color, false, 0.0, root)
	_box(Vector3(0.62, 0.1, 0.72), Vector3(0, 1.12, 0.02), "snow", false, 0.0, root)
	_box(Vector3(0.5, 0.05, 0.05), Vector3(0, 0.98, -0.38), color, false, 0.0, root)
	for sx in [-1, 1]:
		_part(root, Vector3(0.06, 0.2, 0.2), Vector3(sx * 0.3, 0.1, -0.3), "tire", Vector3.ZERO)


	StreetKit.Loose.attach(root, Vector3(0.63,1.1,0.7), Vector3(0,0.55,0), 5.0)


## 铁丝网围栏：沿 z 方向从 z_a 到 z_b，立在 x
func _chainlink(x: float, z_a: float, z_b: float) -> void:
	var length := z_b - z_a
	if length < 0.5:
		return
	var zc := (z_a + z_b) * 0.5
	_box(Vector3(0.02, 1.0, length), Vector3(x, 0.5, zc), "chainlink", true)
	_box(Vector3(0.04, 0.04, length), Vector3(x, 1.0, zc), "steel", false)
	_box(Vector3(0.05, 0.03, length), Vector3(x, 1.04, zc), "snow", false)
	var n := int(length / 2.4) + 1
	for i in n + 1:
		var z := z_a + length * float(i) / float(n)
		_cylinder(0.025, 0.025, 1.05, Vector3(x, 0.52, z), "steel", Vector3.ZERO)
		_box(Vector3(0.08, 0.05, 0.08), Vector3(x, 1.07, z), "snow", false)


## 占车位：路边铲出一块没雪的地，摆一把椅子 / 路锥 / 洗衣篮
func _dibs(pos: Vector3, side: int) -> void:
	_box(Vector3(2.0, 0.015, 4.5), pos + Vector3(0, 0.02, 0), "road_dark", false)
	var kind := _rng.randi_range(0, 2)
	var root := Node3D.new()
	root.position = pos + Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-1.0, 1.0))
	root.rotation.y = _rng.randf_range(-0.5, 0.5) + (PI * 0.5 if side > 0 else -PI * 0.5)
	add_child(root)
	match kind:
		0:
			# 旧折叠椅 / 餐椅
			var c := "chair_metal" if _rng.randf() < 0.5 else "chair_wood"
			_box(Vector3(0.45, 0.04, 0.45), Vector3(0, 0.46, 0), c, false, 0.0, root)
			_box(Vector3(0.45, 0.5, 0.04), Vector3(0, 0.72, -0.21), c, false, 0.0, root)
			for lx in [-1, 1]:
				for lz in [-1, 1]:
					_box(Vector3(0.03, 0.46, 0.03), Vector3(lx * 0.2, 0.23, lz * 0.2), c, false, 0.0, root)
			_box(Vector3(0.42, 0.06, 0.42), Vector3(0, 0.5, 0), "snow", false, 0.0, root)
		1:
			# 橙色路锥
			for k in 2:
				var cone := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.03
				cm.bottom_radius = 0.16
				cm.height = 0.7
				cm.radial_segments = 12
				cm.rings = 0
				cone.mesh = cm
				cone.material_override = _mat("cone")
				cone.position = Vector3(0, 0.37, (k - 0.5) * 1.4)
				root.add_child(cone)
				_box(Vector3(0.38, 0.03, 0.38), Vector3(0, 0.015, (k - 0.5) * 1.4), "plastic_black", false, 0.0, root)
		_:
			# 旧洗衣篮压着一块砖
			_box(Vector3(0.55, 0.35, 0.4), Vector3(0, 0.18, 0), "basket", false, 0.0, root)
			_box(Vector3(0.22, 0.07, 0.1), Vector3(0, 0.39, 0), "brick_0", false, 0.0, root)


func _snow_bank(pos: Vector3, length: float, height: float, along_x := false) -> void:
	# 铲雪车推出来的雪堆：不规则山脊，两头融进地面
	var mi := MeshInstance3D.new()
	mi.mesh = Assets.snow_ridge_mesh(maxf(length, 1.5), _rng.randf_range(1.3, 1.9), height * 1.15, _rng.randi())
	mi.material_override = _mat("snow")
	mi.position = pos
	mi.rotation.y = PI * 0.5 if along_x else 0.0
	add_child(mi)


func _snow_bank_local(parent: Node3D, pos: Vector3, length: float, height: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Assets.snow_ridge_mesh(length, 1.1, height * 1.2, _rng.randi())
	mi.material_override = _mat("snow")
	mi.position = pos
	parent.add_child(mi)


# ---------------------------------------------------------------- 基础工具

## 不为空时，_box 默认建到这个（还没进场景树的）节点下，省掉事后整批搬家的开销
var _into: Node3D = null
func _box(size: Vector3, pos: Vector3, mat: String, collide: bool, yaw := 0.0, parent: Node3D = null) -> MeshInstance3D:
	if mat=="road_ice": _map_rect(pos,size.x,size.z,"road")
	if mat=="sidewalk" and parent==null: _map_rect(pos,size.x,size.z,"walk")
	var mi := MeshInstance3D.new()
	var mesh: BoxMesh = _box_meshes.get(size)
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		_box_meshes[size] = mesh
	mi.mesh = mesh
	if mat in ["road_ice", "sidewalk"]:
		if not _ground_mats.has(mat):
			var surface := ShaderMaterial.new()
			surface.shader = preload("res://scripts/world/winter_ground.gdshader")
			surface.set_shader_parameter("walkway", mat == "sidewalk")
			surface.set_shader_parameter("pavement", _mat(mat).albedo_texture)
			surface.set_shader_parameter("relief", _mat(mat).normal_texture)
			surface.set_shader_parameter("powder", _mat("snow_ground").normal_texture)
			_ground_mats[mat] = surface
		mi.material_override = _ground_mats[mat]
	else:
		mi.material_override = _mat(mat)
	mi.position = pos
	mi.rotation.y = yaw
	(parent if parent else (_into if _into else self)).add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		shape.shape = b
		body.add_child(shape)
		mi.add_child(body)
	return mi


func _box_rot(size: Vector3, pos: Vector3, mat: String, rot: Vector3, collide := false) -> MeshInstance3D:
	var mi := _box(size, pos, mat, collide)
	mi.rotation = rot
	return mi


func _cylinder(top_r: float, bottom_r: float, h: float, pos: Vector3, mat: String, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = h
	mesh.radial_segments = 8
	mesh.rings = 0     # 直筒/锥筒不需要横向分段（默认 4 道，顶点多 5 倍）
	mi.mesh = mesh
	mi.material_override = _mat(mat)
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi


func _mat(key: String) -> StandardMaterial3D:
	if _style.has(key) and (_furnishing or key.begins_with("in_") or key.begins_with("house_")):
		key = _style[key]
	if _mats.has(key):
		return _mats[key]
	if Styles.MATS.has(key):
		_mats[key] = Styles.material(key)
		return _mats[key]
	# 用下载的真实贴图（Poly Haven）：[贴图名, 一张贴图覆盖几米, 染色]
	var tex := {
		"house_floor": ["plank_flooring_02", 2.0, Color(0.82, 0.74, 0.64)],
		"shop_tile": ["floor_tiles_06", 1.4, Color(0.85, 0.83, 0.8)],
		"shop_wood": ["plank_flooring_02", 2.0, Color(0.8, 0.72, 0.62)],
		"snow_ground": ["snow_02", 2.5, Color(0.9, 0.92, 0.95), "纯色"],
		"snow": ["snow_02", 1.6, Color(0.9, 0.92, 0.95), "纯色"],
		"road_ice": ["asphalt_snow", 4.0, Color.WHITE],
		"road_dark": ["asphalt_snow", 4.0, Color(0.7, 0.72, 0.75)],
		"sidewalk": ["concrete_floor_01", 2.0, Color(1.05, 1.06, 1.1)],
		"brick_0": ["red_brick_03", 2.2, Color(0.95, 0.88, 0.85)],
		"brick_1": ["brown_brick_02", 2.2, Color.WHITE],
		"brick_2": ["red_brick_03", 2.2, Color(0.75, 0.72, 0.72)],
		"brick_3": ["yellow_brick", 2.2, Color.WHITE],
		"brick_home": ["brown_brick_02", 2.2, Color(1.05, 0.95, 0.9)],
		"roof": ["grey_roof_01", 2.0, Color.WHITE],
	}
	if tex.has(key):
		var e: Array = tex[key]
		_mats[key] = Assets.pbr(e[0], e[1], e[2], 1.0, e.size() < 4)
		if key == "shop_tile":
			_mats[key].roughness = 0.4      # 店里打过蜡的瓷砖地，能映出货架和灯
		if key.begins_with("snow"):
			Assets.dress_snow(_mats[key])
		if key == "snow":
			_mats[key].set_meta("snow_grow", true)   # 方块积雪随雪量变厚，见 snow_grow.gd
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	# 街道物件（street_kit.gd）用的纯色材质：[颜色, 粗糙度, 金属度]
	var plain := {
		"hydrant": [Color(0.1, 0.1, 0.11), 0.55, 0.4], "porcelain": [Color(0.85, 0.84, 0.8), 0.3, 0.0],
		"news_blue": [Color(0.1, 0.25, 0.5), 0.5, 0.2], "news_red": [Color(0.55, 0.1, 0.08), 0.5, 0.2],
		"mailbox": [Color(0.08, 0.18, 0.42), 0.45, 0.3], "glass_dark": [Color(0.065, 0.079, 0.092), 0.072, 0.35],
		"sign_green": [Color(0.05, 0.3, 0.18), 0.4, 0.3], "snow_plain": [Color(0.9, 0.92, 0.95), 0.8, 0.0],
		"signal": [Color(0.12, 0.12, 0.1), 0.5, 0.4], "lens_0": [Color(0.3, 0.05, 0.04), 0.1, 0.0],
		"lens_1": [Color(0.32, 0.22, 0.04), 0.1, 0.0], "lens_2": [Color(0.04, 0.22, 0.12), 0.1, 0.0],
		"trash_bag_white": [Color(0.7, 0.7, 0.66), 0.35, 0.0], "cart_metal": [Color(0.55, 0.56, 0.57), 0.35, 0.8],
		"cart_red": [Color(0.6, 0.08, 0.06), 0.5, 0.0], "pallet": [Color(0.48, 0.38, 0.26), 0.9, 0.0],
		"drum_rust": [Color(0.32, 0.17, 0.1), 0.8, 0.5], "char": [Color(0.04, 0.035, 0.03), 1.0, 0.0],
		"barrier": [Color(0.62, 0.61, 0.58), 0.9, 0.0], "stripe_orange": [Color(0.85, 0.35, 0.05), 0.6, 0.0],
		"stripe_red": [Color(0.65, 0.08, 0.06), 0.6, 0.0], "barricade_white": [Color(0.85, 0.84, 0.8), 0.7, 0.0],
		"sandbag": [Color(0.45, 0.41, 0.32), 1.0, 0.0], "tarp_green": [Color(0.22, 0.28, 0.2), 0.7, 0.0],
		"tarp_blue": [Color(0.12, 0.25, 0.48), 0.5, 0.0], "tarp_grey": [Color(0.4, 0.41, 0.4), 0.7, 0.0],
		"crate_green": [Color(0.22, 0.26, 0.17), 0.8, 0.1], "generator_yellow": [Color(0.75, 0.55, 0.08), 0.5, 0.2],
		"appliance": [Color(0.8, 0.8, 0.77), 0.4, 0.2], "fire_escape": [Color(0.1, 0.1, 0.1), 0.6, 0.6],
		"suit_red": [Color(0.5, 0.1, 0.1), 0.5, 0.0], "suit_blue": [Color(0.12, 0.18, 0.35), 0.5, 0.0],
		"suit_black": [Color(0.06, 0.06, 0.06), 0.5, 0.0], "suit_tan": [Color(0.55, 0.45, 0.3), 0.6, 0.0],
		"glass": [Color(0.6, 0.72, 0.76, 0.34), 0.05, 0.0],
		# 店铺
		"shop_wall": [Color(0.66, 0.65, 0.6), 0.9, 0.0], "ceiling_tile": [Color(0.62, 0.62, 0.6), 0.95, 0.0],
		"wainscot": [Color(0.33, 0.36, 0.33), 0.7, 0.0], "fixture": [Color(0.85, 0.85, 0.82), 0.4, 0.2],
		"aisle_sign": [Color(0.12, 0.3, 0.45), 0.5, 0.0],
		"bus_white": [Color(0.82, 0.82, 0.8), 0.45, 0.3],
		"house_ceiling": [Color(0.88, 0.86, 0.81), 0.95, 0.0], "house_wall_0": [Color(0.8, 0.76, 0.66), 0.9, 0.0],
		"house_wall_1": [Color(0.7, 0.74, 0.66), 0.9, 0.0], "house_wall_2": [Color(0.8, 0.72, 0.64), 0.9, 0.0],
		"pillow": [Color(0.85, 0.84, 0.8), 0.9, 0.0], "lamp_shade": [Color(0.85, 0.8, 0.65), 0.9, 0.0],
		"tv": [Color(0.05, 0.06, 0.06), 0.2, 0.0], "tile": [Color(0.8, 0.8, 0.78), 0.4, 0.0], "piano": [Color(0.05, 0.04, 0.04), 0.2, 0.0],
		"gas_can": [Color(0.6, 0.1, 0.08), 0.5, 0.0],
		"rail": [Color(0.35, 0.3, 0.27), 0.45, 0.8], "stripe_yellow": [Color(0.85, 0.7, 0.1), 0.6, 0.0],
		"sign_blue": [Color(0.08, 0.18, 0.38), 0.5, 0.1], "train_steel": [Color(0.68, 0.7, 0.72), 0.23, 0.85],
		"stripe_blue": [Color(0.1, 0.25, 0.6), 0.4, 0.0], "door_train": [Color(0.6, 0.62, 0.64), 0.3, 0.8],
		"plywood": [Color(0.62, 0.5, 0.34), 0.9, 0.0], "shop_door": [Color(0.15, 0.16, 0.15), 0.5, 0.5],
		"storefront_frame": [Color(0.13, 0.14, 0.13), 0.5, 0.6], "curtain_0": [Color(0.55, 0.5, 0.38), 0.9, 0.0],
		"curtain_1": [Color(0.4, 0.15, 0.12), 0.9, 0.0], "curtain_2": [Color(0.75, 0.73, 0.68), 0.9, 0.0],
		"awning_0": [Color(0.45, 0.1, 0.08), 0.8, 0.0], "awning_1": [Color(0.12, 0.25, 0.16), 0.8, 0.0],
		"awning_2": [Color(0.1, 0.16, 0.3), 0.8, 0.0], "shelf_metal": [Color(0.72, 0.72, 0.7), 0.5, 0.5],
		"cooler_frame": [Color(0.85, 0.85, 0.83), 0.4, 0.3], "counter_top": [Color(0.3, 0.3, 0.3), 0.3, 0.0],
		"formica": [Color(0.7, 0.65, 0.55), 0.5, 0.0], "booth_red": [Color(0.5, 0.08, 0.07), 0.4, 0.0],
		"pegboard": [Color(0.6, 0.48, 0.32), 0.9, 0.0], "tool_handle": [Color(0.6, 0.45, 0.2), 0.7, 0.0],
		"white_box": [Color(0.88, 0.88, 0.85), 0.7, 0.0],
		"goods_0": [Color(0.7, 0.15, 0.1), 0.6, 0.0], "goods_1": [Color(0.85, 0.7, 0.2), 0.6, 0.0],
		"goods_2": [Color(0.15, 0.35, 0.6), 0.6, 0.0], "goods_3": [Color(0.2, 0.5, 0.25), 0.6, 0.0],
		"goods_4": [Color(0.85, 0.8, 0.7), 0.6, 0.0], "goods_5": [Color(0.5, 0.3, 0.15), 0.6, 0.0],
		"white_box_0": [Color(0.9, 0.9, 0.87), 0.7, 0.0], "white_box_1": [Color(0.85, 0.88, 0.92), 0.7, 0.0],
		"white_box_2": [Color(0.9, 0.85, 0.85), 0.7, 0.0], "white_box_3": [Color(0.88, 0.9, 0.85), 0.7, 0.0],
		"white_box_4": [Color(0.95, 0.95, 0.95), 0.7, 0.0], "white_box_5": [Color(0.8, 0.85, 0.9), 0.7, 0.0],
		"hardware_goods_0": [Color(0.8, 0.5, 0.1), 0.6, 0.0], "hardware_goods_1": [Color(0.2, 0.2, 0.22), 0.5, 0.4],
		"hardware_goods_2": [Color(0.7, 0.1, 0.08), 0.6, 0.0], "hardware_goods_3": [Color(0.55, 0.55, 0.5), 0.4, 0.7],
		"hardware_goods_4": [Color(0.15, 0.3, 0.55), 0.6, 0.0], "hardware_goods_5": [Color(0.75, 0.7, 0.2), 0.6, 0.0],
		"bottle_0": [Color(0.2, 0.35, 0.15), 0.15, 0.0], "bottle_1": [Color(0.45, 0.25, 0.1), 0.15, 0.0],
		"bottle_2": [Color(0.6, 0.65, 0.7), 0.15, 0.0],
		"paint_0": [Color(0.75, 0.75, 0.72), 0.4, 0.5], "paint_1": [Color(0.6, 0.15, 0.1), 0.5, 0.2],
		"paint_2": [Color(0.2, 0.3, 0.5), 0.5, 0.2], "paint_3": [Color(0.8, 0.7, 0.3), 0.5, 0.2],
		"jacket_0": [Color(0.15, 0.2, 0.15), 0.8, 0.0], "jacket_1": [Color(0.5, 0.15, 0.1), 0.8, 0.0],
		"jacket_2": [Color(0.12, 0.13, 0.18), 0.8, 0.0], "jacket_3": [Color(0.6, 0.45, 0.2), 0.8, 0.0],
		# furniture_kit 里家具要用的
		"wood": [Color(0.5, 0.36, 0.22), 0.7, 0.0], "wood_dark": [Color(0.28, 0.18, 0.12), 0.6, 0.0],
		"wood_plain": [Color(0.62, 0.5, 0.36), 0.7, 0.0], "appliance_dark": [Color(0.12, 0.12, 0.13), 0.4, 0.3],
		"brass": [Color(0.7, 0.55, 0.25), 0.35, 0.9], "leather": [Color(0.3, 0.18, 0.1), 0.5, 0.0],
		"counter": [Color(0.35, 0.34, 0.32), 0.3, 0.0], "cabinet": [Color(0.75, 0.68, 0.52), 0.6, 0.0],
		"cooktop": [Color(0.08, 0.08, 0.08), 0.2, 0.3], "fabric_beige": [Color(0.7, 0.64, 0.52), 0.9, 0.0],
		"fabric_green": [Color(0.25, 0.35, 0.25), 0.9, 0.0],
	}
	if plain.has(key):
		var e: Array = plain[key]
		m.albedo_color = e[0]
		m.roughness = e[1]
		m.metallic = e[2]
		if key == "glass_dark":
			m.metallic_specular = 0.69
		if key == "glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		Assets.dress_interior(m, key)
		_mats[key] = m
		return m
	if key == "embers":
		m.albedo_color = Color(0.2, 0.05, 0.02)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.35, 0.08)
		m.emission_energy_multiplier = 2.5
		_mats[key] = m
		return m
	match key:
		"snow", "snow_ground":
			m.albedo_color = Color(0.90, 0.92, 0.95)
			m.roughness = 0.8
			m.normal_enabled = true
			m.normal_texture = _noise_tex(true, 0.08)
			m.normal_scale = 0.35
			if key == "snow_ground":
				m.uv1_scale = Vector3(60, 60, 1)
				m.albedo_texture = _noise_tex(false, 0.04, Color(0.84, 0.87, 0.91), Color(0.95, 0.96, 0.98))
			else:
				m.uv1_triplanar = true
				m.uv1_scale = Vector3(0.4, 0.4, 0.4)
		"road_ice":
			m.albedo_texture = _noise_tex(false, 0.05, Color(0.34, 0.37, 0.41), Color(0.88, 0.90, 0.93))
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.12, 0.12, 0.12)
			m.roughness = 0.35
			m.metallic_specular = 0.7
		"black_ice":
			m.albedo_color = Color(0.25, 0.28, 0.32)
			m.roughness = 0.08
			m.metallic_specular = 0.9
		"sidewalk":
			m.albedo_texture = _noise_tex(false, 0.07, Color(0.62, 0.64, 0.67), Color(0.92, 0.93, 0.95))
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.2, 0.2, 0.2)
		"brick_0", "brick_1", "brick_2", "brick_3", "brick_home":
			var base: Color = {
				"brick_0": Color(0.42, 0.24, 0.19), "brick_1": Color(0.50, 0.33, 0.24),
				"brick_2": Color(0.36, 0.27, 0.23), "brick_3": Color(0.55, 0.44, 0.33),
				"brick_home": Color(0.47, 0.30, 0.22)}[key]
			var texs := _brick_textures(base)
			m.albedo_texture = texs[0]
			m.normal_enabled = true
			m.normal_texture = texs[1]
			m.normal_scale = 0.8
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(1.1, 1.1, 1.1)
		"limestone":
			m.albedo_texture = _noise_tex(false, 0.09, Color(0.60, 0.57, 0.51), Color(0.74, 0.71, 0.65))
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
		"trim_white":
			m.albedo_color = Color(0.82, 0.81, 0.78)
		"trim_cream":
			m.albedo_color = Color(0.74, 0.68, 0.56)
		"trim_green":
			m.albedo_color = Color(0.17, 0.25, 0.2)
		"gutter":
			m.albedo_color = Color(0.32, 0.32, 0.31)
			m.metallic = 0.5
			m.roughness = 0.5
		"ice":
			m.albedo_color = Color(0.8, 0.88, 0.95, 0.75)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
		"tire":
			m.albedo_color = Color(0.05, 0.05, 0.05)
		"rim", "chrome":
			m.albedo_color = Color(0.6, 0.6, 0.62)
			m.metallic = 0.85
			m.roughness = 0.3
		"plastic_black":
			m.albedo_color = Color(0.07, 0.07, 0.075)
			m.roughness = 0.6
		"headlight":
			m.albedo_color = Color(0.75, 0.78, 0.82)
			m.roughness = 0.08
			m.metallic = 0.3
		"taillight":
			m.albedo_color = Color(0.45, 0.05, 0.04)
			m.roughness = 0.15
		"under_dark", "under_steel", "under_rust", "under_spring":
			# 车底机械：只有蹲下凑近才看得见，30 米外不画
			var uc: Array = {"under_dark": [Color(0.09, 0.09, 0.1), 0.55, 0.6], "under_steel": [Color(0.42, 0.42, 0.43), 0.45, 0.8],
				"under_rust": [Color(0.33, 0.19, 0.11), 0.85, 0.35], "under_spring": [Color(0.75, 0.6, 0.15), 0.5, 0.3]}[key]
			m.albedo_color = uc[0]
			m.roughness = uc[1]
			m.metallic = uc[2]
			m.set_meta("vis_range", 30.0)
		"lamp_cup":
			# 灯腔里的镀铬反光碗（双面，开口朝哪边都看得见）
			m.albedo_color = Color(0.82, 0.83, 0.85)
			m.metallic = 1.0
			m.roughness = 0.12
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"lens_clear":
			m.set_meta("vis_range", 70.0)
			# 车灯灯罩：透明的聚碳酸酯，光滑反光
			m.albedo_color = Color(0.92, 0.95, 0.97, 0.14)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.03
			m.metallic_specular = 0.9
		"lens_red":
			m.set_meta("vis_range", 70.0)
			m.albedo_color = Color(0.7, 0.04, 0.03, 0.62)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.06
			m.metallic_specular = 0.8
		"chainlink":
			m.albedo_color = Color(0.45, 0.46, 0.47, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.6
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"cart_black":
			m.albedo_color = Color(0.06, 0.06, 0.065)
			m.roughness = 0.55
		"cart_blue":
			m.albedo_color = Color(0.08, 0.2, 0.45)
			m.roughness = 0.55
		"road_dark":
			m.albedo_color = Color(0.3, 0.32, 0.35)
			m.roughness = 0.4
		"chair_metal":
			m.albedo_color = Color(0.5, 0.5, 0.48)
			m.metallic = 0.6
			m.roughness = 0.4
		"chair_wood":
			m.albedo_color = Color(0.35, 0.22, 0.13)
		"cone":
			m.albedo_color = Color(0.9, 0.35, 0.08)
			m.roughness = 0.5
		"basket":
			m.albedo_color = Color(0.75, 0.75, 0.72)
			m.roughness = 0.6
		"plate":
			m.albedo_color = Color(0.85, 0.84, 0.78)
		"roof":
			m.albedo_color = Color(0.15, 0.15, 0.16)
		"door":
			m.albedo_color = Color(0.22, 0.15, 0.10)
		"concrete":
			m.albedo_color = Color(0.55, 0.55, 0.54)
		"window":
			m.albedo_color = Color(0.08, 0.10, 0.12)
			m.roughness = 0.1
			m.metallic = 0.4
		"shaft_glass":
			m.albedo_color=Color(0.54,0.66,0.62,0.5)
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness=0.14
		"auto_glass":
			m.metallic_specular = 0.68
			m.albedo_color=Color(0.15,0.19,0.2,0.42)
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness=0.15
			m.metallic=0.31
		"window_clear":
			# 平房的窗玻璃：几乎透明，带一点冷色和反光，里外都看得见
			m.albedo_color = Color(0.62, 0.7, 0.74, 0.16)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.04
			m.metallic = 0.3
			m.metallic_specular = 0.9
		"screen_on":
			m.albedo_color=Color("293d46")
			m.emission_enabled=true
			m.emission=Color("86bed3")
			m.emission_energy_multiplier=0.58
		"roof_beacon":
			m.albedo_color = Color("b82112")
			m.emission_enabled = true
			m.emission = Color("ff2512")
			m.emission_energy_multiplier = 4.0
		"window_warm":
			m.albedo_color = Color(0.8, 0.5, 0.25)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.62, 0.32)
			m.emission_energy_multiplier = 1.1
		"fence", "steel":
			m.albedo_color = Color(0.22, 0.20, 0.19)
			m.metallic = 0.6
			m.roughness = 0.6
		"steel_dark", "lamp_off":
			m.albedo_color = Color(0.13, 0.13, 0.14)
			m.metallic = 0.5
			m.roughness = 0.6
		"garage":
			m.albedo_color = Color(0.48, 0.45, 0.42)
		"garage_door":
			m.albedo_color = Color(0.62, 0.60, 0.56)
		"wood_pole", "bark":
			m.albedo_color = Color(0.20, 0.17, 0.14)
		"sign_board":
			m.albedo_color = Color(0.12, 0.13, 0.15)
		"trash_bag":
			m.albedo_color = Color(0.06, 0.07, 0.07)
			m.roughness = 0.35
		"cardboard":
			m.albedo_color = Color(0.45, 0.36, 0.25)
		"car_0":
			m.albedo_color = Color(0.35, 0.10, 0.09)
			m.roughness = 0.4
		"car_1":
			m.albedo_color = Color(0.20, 0.24, 0.30)
			m.roughness = 0.4
		"car_2":
			m.albedo_color = Color(0.55, 0.55, 0.53)
			m.roughness = 0.4
		"car_3":
			m.albedo_color = Color(0.12, 0.13, 0.13)
			m.roughness = 0.4
		"car_4":
			m.albedo_color = Color(0.40, 0.36, 0.28)
			m.roughness = 0.4
	Assets.dress_interior(m, key)
	if key.begins_with("car_"):
		m.clearcoat_enabled = true
		m.clearcoat = 0.48
		m.clearcoat_roughness = 0.19
	_mats[key] = m
	return m


## 程序生成砖墙贴图：错缝排列的砖块，每块颜色略有不同，灰色砂浆缝。返回 [颜色贴图, 法线贴图]。
## 一张贴图是 4 块砖宽、12 层高，约 0.9 米见方。
func _brick_textures(base: Color) -> Array:
	var w := 200
	var h := 192
	var bw := 50
	var bh := 16
	var col := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	var hgt := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	var mortar := Color(0.58, 0.56, 0.53)
	var brick_cols := {}
	for y in h:
		var row := y / bh
		var offset := (bw / 2) * (row % 2)
		for x in w:
			var bx := (x + offset) % w
			var idx := row * 10 + (x + offset) / bw
			var in_mortar := (y % bh) < 2 or (bx % bw) < 2
			if in_mortar:
				col.set_pixel(x, y, mortar)
				hgt.set_pixel(x, y, Color(0.0, 0.0, 0.0))
			else:
				if not brick_cols.has(idx):
					brick_cols[idx] = base * _rng.randf_range(0.78, 1.18)
				var c: Color = brick_cols[idx]
				var grain := _rng.randf_range(-0.03, 0.03)
				col.set_pixel(x, y, Color(c.r + grain, c.g + grain, c.b + grain))
				var e := 0.75 + _rng.randf_range(0.0, 0.25)
				hgt.set_pixel(x, y, Color(e, e, e))
	col.generate_mipmaps()
	hgt.bump_map_to_normal_map(3.0)
	hgt.generate_mipmaps()
	return [ImageTexture.create_from_image(col), ImageTexture.create_from_image(hgt)]


func _noise_tex(as_normal: bool, freq: float, c0 := Color.BLACK, c1 := Color.WHITE) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi()
	noise.frequency = freq
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	if as_normal:
		tex.as_normal_map = true
		tex.bump_strength = 4.0
	else:
		var grad := Gradient.new()
		grad.set_color(0, c0)
		grad.set_color(1, c1)
		tex.color_ramp = grad
	return tex
