extends Control
# 右下角武器栏：每把枪画一个侧面轮廓，下面写名称。
# 手上拿着这把枪 → 轮廓实心；空手（或拿别的枪）→ 只描边、空心。
# 以后加枪：在 GUNS 里加一条（轮廓多边形 + 名称），slot 编号对应 m14.gd 里的 selected。
var weapon
var info := Label.new()
var slot := 0
var count := 20
var auto := false

const BOX := Vector2(300, 112)   # 每把枪占的格子
const SCALE := 0.9                # 轮廓坐标 → 屏幕像素

# 轮廓坐标：x 向枪口，y 向下，全长 300（M14 实枪 1118 mm）
const GUNS := [
	{
		"slot": 1,
		"name": "M14",
		"shapes": [
			# 枪身：枪托、机匣、护木、枪管、消焰器、准星、照门
			[Vector2(0,17),Vector2(64,20),Vector2(80,24),Vector2(90,16),Vector2(94,16),Vector2(95,8),Vector2(101,8),Vector2(102,15),
			 Vector2(132,14),Vector2(134,12),Vector2(206,12),Vector2(208,15),Vector2(286,15),Vector2(286,13),Vector2(291,13),Vector2(291,7),
			 Vector2(294,7),Vector2(294,13),Vector2(300,13),Vector2(300,21),Vector2(286,21),Vector2(286,19),Vector2(256,19),Vector2(256,27),
			 Vector2(214,27),Vector2(210,31),Vector2(144,33),Vector2(112,33),Vector2(100,34),Vector2(96,52),Vector2(86,53),Vector2(80,40),
			 Vector2(66,39),Vector2(0,55)],
			# 20 发弹匣
			[Vector2(118,33),Vector2(141,33),Vector2(146,66),Vector2(124,68)],
		],
		"lines": [
			# 扳机护圈、扳机、枪托底板、护木前箍
			[Vector2(100,34),Vector2(100,44),Vector2(107,47),Vector2(114,44),Vector2(114,33)],
			[Vector2(106,34),Vector2(105,41)],
			[Vector2(5,18),Vector2(5,54)],
			[Vector2(206,13),Vector2(206,29)],
		],
	},
]

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_RIGHT)
	offset_left=-26-BOX.x
	offset_right=-26
	offset_top=-24-BOX.y*GUNS.size()
	offset_bottom=-24
	info.add_theme_font_size_override("font_size",15)
	info.add_theme_color_override("font_shadow_color",Color.BLACK)
	info.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	info.size=Vector2(BOX.x,20)
	info.position=Vector2(0,-24)
	info.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(info)

func refresh(selected: int, ammo: int, mode: bool):
	slot=selected
	count=ammo
	auto=mode
	info.visible=slot==1
	info.text="%02d / 20   %s" % [count,"连发" if mode else "单发"]
	queue_redraw()

func _draw():
	var font := ThemeDB.fallback_font
	for g in GUNS.size():
		var gun: Dictionary = GUNS[g]
		var held: bool = slot==gun.slot
		var ink := Color("f2ede4") if held else Color("c7d0d5b0")
		var top := g*BOX.y
		var origin := Vector2((BOX.x-300.0*SCALE)*0.5, top+8)
		draw_set_transform(origin,0.0,Vector2.ONE*SCALE)
		for s in gun.shapes:
			var pts := PackedVector2Array(s)
			if held:
				# 先描一圈深色阴影，雪地上也看得清
				draw_colored_polygon(pts,ink)
			var loop := pts.duplicate()
			loop.append(pts[0])
			draw_polyline(loop,Color(0,0,0,.45),3.6/SCALE,true)
			draw_polyline(loop,ink,1.7/SCALE,true)
		for l in gun.lines:
			var w := (2.2 if held else 1.4)/SCALE
			draw_polyline(PackedVector2Array(l),Color(0,0,0,.35) if held else ink,w,true)
		draw_set_transform(Vector2.ZERO)
		var name_y := top+68*SCALE+34
		draw_string(font,Vector2(1,name_y+1),gun.name,HORIZONTAL_ALIGNMENT_CENTER,BOX.x,17,Color(0,0,0,.6))
		draw_string(font,Vector2(0,name_y),gun.name,HORIZONTAL_ALIGNMENT_CENTER,BOX.x,17,ink)
