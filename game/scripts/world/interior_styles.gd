extends RefCounted
## 平房室内装修风格。参考用户给的宜家 80/90 年代目录图（2026-12-20）：
## 浅色墙面、白色踢脚线和窗套、浅色木地板或格子地面、白色/浅木家具、鲜艳的靠垫和地毯。
## 7 套，户型编号 = 风格编号（每种户型配一套固定的装修，互相不重样）。
##
## STYLES[i]：通用材质名 → 这套风格的材质名。street_builder._mat() 先查这里再取材质。
##   in_*/house_* 是房子本身（墙、顶、地、窗套、窗帘、地毯……），其余是家具内部用的名字，
##   只在摆家具时（_furnishing）才替换，免得影响屋外。
## 另有几个不是材质的设置：window 窗饰种类，cushions 沙发靠垫颜色，art 墙上挂画配色，plants 盆栽数。

const Assets := preload("res://scripts/world/asset_lib.gd")

const STYLES := [
	{   # 0 暖杏色墙 + 干邑色皮沙发 + 黑色书架 + 紫灰条纹地毯（参考图 1）
		"name": "暖杏皮沙发",
		"in_wall": "w_peach", "house_ceiling": "c_white", "house_floor": "fl_beech", "in_trim": "t_white",
		"in_radiator": "t_white", "in_rug": "rug_purple", "in_curtain": "fab_cream", "in_bedding": "fab_plum",
		"in_seat": "fab_cognac", "wood_dark": "f_black", "wood": "f_black", "wood_plain": "f_white_lacq",
		"cabinet": "f_white_lacq", "counter": "ctr_grey", "leather": "fab_cognac", "fabric_green": "fab_cognac",
		"fabric_beige": "fab_purple", "pillow": "fab_linen", "lamp_shade": "shade_white", "ceiling": "drum", "brass": "chrome",
		"window": "roman", "cushions": ["fab_navy", "fab_purple", "fab_cream"], "art": ["fab_cognac", "fab_navy", "f_white_lacq"], "plants": 2,
	},
	{   # 1 纯白墙 + 亮面黑地砖 + 黑布沙发配钴蓝靠垫 + 白色百叶帘（参考图 7）
		"name": "黑白现代",
		"in_wall": "w_white", "house_ceiling": "c_white", "house_floor": "fl_blacktile", "in_trim": "t_white",
		"in_radiator": "t_white", "in_rug": "", "in_curtain": "t_white", "in_bedding": "fab_grey",
		"in_seat": "fab_black", "wood_dark": "f_black_lacq", "wood": "f_white_lacq", "wood_plain": "f_black_lacq",
		"cabinet": "f_white_lacq", "counter": "ctr_black", "leather": "fab_black", "fabric_green": "fab_black",
		"fabric_beige": "fab_cobalt", "pillow": "fab_white", "lamp_shade": "f_black_lacq", "ceiling": "dome", "brass": "chrome",
		"window": "venetian", "cushions": ["fab_cobalt", "fab_cobalt"], "art": ["fab_red_bright", "fab_yellow", "fab_cobalt"], "plants": 3,
	},
	{   # 2 奶白细条纹墙板 + 黑白格子地 + 白柜黄抽屉 + 彩色靠垫（参考图 2）
		"name": "黄白格子",
		"in_wall": "w_pinstripe", "house_ceiling": "c_white", "house_floor": "fl_checker", "in_trim": "t_white",
		"in_radiator": "t_white", "in_rug": "", "in_curtain": "fab_yellow", "in_bedding": "fab_stripe_bw",
		"in_seat": "fab_yellow", "wood_dark": "f_white_lacq", "wood": "f_white_lacq", "wood_plain": "f_yellow",
		"cabinet": "f_yellow", "counter": "ctr_white", "leather": "fab_yellow", "fabric_green": "fab_stripe_bw",
		"fabric_beige": "fab_orange", "pillow": "fab_white", "lamp_shade": "shade_white", "ceiling": "enamel", "brass": "f_yellow",
		"window": "tab", "cushions": ["fab_pink", "fab_teal", "fab_yellow", "fab_orange"], "art": ["fab_black", "fab_white", "fab_grey"], "plants": 0,
	},
	{   # 3 浅灰绿竖条护墙板 + 水磨石地 + 蓝绿沙发 + 桦木家具 + 蓝色地毯（参考图 3）
		"name": "蓝绿阁楼",
		"in_wall": "w_beadboard", "house_ceiling": "c_white", "house_floor": "fl_terrazzo", "in_trim": "t_white",
		"in_radiator": "t_white", "in_rug": "rug_blue", "in_curtain": "fab_dots", "in_bedding": "fab_navy",
		"in_seat": "fab_teal", "wood_dark": "f_birch", "wood": "f_birch", "wood_plain": "f_birch",
		"cabinet": "f_white_paint", "counter": "f_birch", "leather": "fab_black", "fabric_green": "fab_teal",
		"fabric_beige": "fab_navy", "pillow": "fab_white", "lamp_shade": "shade_white", "ceiling": "globe", "brass": "f_black_lacq",
		"window": "roller", "cushions": ["fab_yellow", "fab_cobalt", "fab_red"], "art": ["fab_teal", "fab_yellow", "fab_navy"], "plants": 2,
	},
	{   # 4 石板蓝墙 + 橡木地 + 樱桃木家具 + 浅桦木书柜 + 印花扶手椅 + 基里姆地毯（参考图 6）
		"name": "樱桃木书房",
		"in_wall": "w_slate", "house_ceiling": "c_cream", "house_floor": "fl_oak", "in_trim": "t_cherry",
		"in_radiator": "t_cream", "in_rug": "rug_kilim", "in_curtain": "fab_rust_velvet", "in_bedding": "fab_burgundy",
		"in_seat": "fab_rust_leather", "wood_dark": "f_cherry", "wood": "f_birch", "wood_plain": "f_cherry",
		"cabinet": "f_cherry", "counter": "ctr_grey", "leather": "fab_rust_leather", "fabric_green": "fab_floral",
		"fabric_beige": "fab_burgundy", "pillow": "fab_cream", "lamp_shade": "shade_cream", "ceiling": "chandelier", "brass": "brass",
		"window": "drape", "cushions": [], "art": ["fab_cream", "fab_rust_leather", "fab_olive"], "plants": 1,
	},
	{   # 5 淡紫护墙裙 + 白色上墙 + 松木地 + 白漆家具 + 半截纱帘 + 很多绿植（参考图 4）
		"name": "白色餐厅",
		"in_wall": "w_wainscot", "house_ceiling": "c_white", "house_floor": "fl_pine", "in_trim": "t_white",
		"in_radiator": "t_white", "in_rug": "rug_rag", "in_curtain": "cur_sheer", "in_bedding": "fab_ticking",
		"in_seat": "fab_ticking", "wood_dark": "f_white_paint", "wood": "f_white_paint", "wood_plain": "f_white_paint",
		"cabinet": "f_white_paint", "counter": "ctr_white", "leather": "fab_ticking", "fabric_green": "fab_dove",
		"fabric_beige": "fab_lilac", "pillow": "fab_white", "lamp_shade": "shade_white", "ceiling": "paper", "brass": "chrome",
		"window": "cafe", "cushions": ["fab_lilac", "fab_lemon"], "art": ["fab_lilac", "fab_lemon", "fab_olive"], "plants": 5,
	},
	{   # 6 淡蓝菱格墙纸 + 满铺米色地毯 + 奶白亮漆家具配铜件 + 淡蓝床品 + 落地纱帘（参考图 5）
		"name": "淡蓝墙纸",
		"in_wall": "w_paper_blue", "house_ceiling": "c_white", "house_floor": "fl_carpet", "in_trim": "t_white",
		"in_radiator": "t_white", "in_rug": "", "in_curtain": "cur_sheer", "in_bedding": "fab_powder",
		"in_seat": "fab_powder", "wood_dark": "f_cream_gloss", "wood": "f_cream_gloss", "wood_plain": "f_cream_gloss",
		"cabinet": "f_cream_gloss", "counter": "ctr_white", "leather": "fab_powder", "fabric_green": "fab_powder",
		"fabric_beige": "fab_white", "pillow": "fab_powder_light", "lamp_shade": "shade_white", "ceiling": "bowl", "brass": "brass",
		"window": "sheer", "cushions": ["fab_powder_light", "fab_white"], "art": ["fab_powder", "fab_cream", "fab_olive"], "plants": 1,
	},
]

# 材质表：c 颜色，r 粗糙度，m 金属度，tex 贴图（pbr:名字 = 下载的真实贴图，其余是程序生成），
# nrm 法线，ns 法线强度，tile 一张贴图几米（Vector2 = 横向/纵向），world 按世界坐标贴（墙地面连续），
# anchor 贴图底边对齐室内地面（护墙裙用），alpha 半透明
const FAB := 0.9
const MATS := {
	# 墙
	"w_peach": {"c": Color(0.93, 0.8, 0.7), "r": 0.85, "nrm": "paint_n", "ns": 0.12, "tile": 1.5, "world": true},
	"w_white": {"c": Color(0.95, 0.95, 0.94), "r": 0.8, "nrm": "paint_n", "ns": 0.1, "tile": 1.5, "world": true},
	"w_pinstripe": {"c": Color(1.0, 0.97, 0.88), "r": 0.6, "tex": "pinstripe", "nrm": "bead_narrow_n", "ns": 0.4, "tile": Vector2(0.48, 1.0), "world": true},
	"w_beadboard": {"c": Color.WHITE, "r": 0.55, "tex": "bead_wide", "nrm": "bead_wide_n", "ns": 0.7, "tile": Vector2(0.88, 1.0), "world": true},
	"w_wainscot": {"c": Color.WHITE, "r": 0.6, "tex": "wainscot", "nrm": "wainscot_n", "ns": 0.6, "tile": Vector2(0.6, 3.0), "world": true, "anchor": true},
	"w_paper_blue": {"c": Color.WHITE, "r": 0.85, "tex": "paper_diamond", "nrm": "paint_n", "ns": 0.08, "tile": 0.32, "world": true},
	"w_slate": {"c": Color(0.37, 0.43, 0.52), "r": 0.9, "tex": "mottle", "tile": 1.4, "world": true},
	# 天花板
	"c_white": {"c": Color(0.95, 0.94, 0.92), "r": 0.95},
	"c_cream": {"c": Color(0.9, 0.86, 0.76), "r": 0.95},
	# 地面
	"fl_beech": {"tex": "pbr:plank_flooring_02", "tile": 2.0, "c": Color(1.22, 1.08, 0.92), "r": 0.85, "sat": 0.5, "bright": 1.08},
	"fl_pine": {"tex": "pbr:plank_flooring_02", "tile": 1.7, "c": Color(1.3, 1.22, 1.02), "r": 0.9, "sat": 0.35, "bright": 1.2},
	"fl_oak": {"tex": "pbr:plank_flooring_02", "tile": 2.3, "c": Color(1.02, 0.82, 0.62), "r": 0.75},
	"fl_carpet": {"c": Color(0.88, 0.8, 0.66), "r": 1.0, "tex": "carpet", "tile": 0.35, "world": true, "nrm": "carpet_n", "ns": 0.9},
	"fl_blacktile": {"tex": "pbr:floor_tiles_06", "tile": 1.2, "c": Color(0.07, 0.07, 0.075), "r": 0.12},
	"fl_checker": {"c": Color.WHITE, "r": 0.2, "tex": "checker", "tile": 0.6, "world": true},
	"fl_terrazzo": {"c": Color.WHITE, "r": 0.22, "tex": "terrazzo", "tile": 0.9, "world": true},
	# 线脚、窗套
	"t_white": {"c": Color(0.93, 0.92, 0.89), "r": 0.35},
	"t_cream": {"c": Color(0.88, 0.84, 0.74), "r": 0.4},
	"t_cherry": {"c": Color(0.52, 0.16, 0.08), "r": 0.3, "tex": "grain", "tile": 0.45},
	# 家具
	"f_black": {"c": Color(0.11, 0.1, 0.095), "r": 0.45, "tex": "grain", "tile": 0.5},
	"f_white_lacq": {"c": Color(0.93, 0.93, 0.91), "r": 0.25},
	"f_yellow": {"c": Color(0.96, 0.7, 0.08), "r": 0.3},
	"f_birch": {"c": Color(0.9, 0.77, 0.57), "r": 0.55, "tex": "grain", "tile": 0.5},
	"f_white_paint": {"c": Color(0.9, 0.9, 0.87), "r": 0.55},
	"f_cream_gloss": {"c": Color(0.93, 0.89, 0.8), "r": 0.3},
	"f_cherry": {"c": Color(0.55, 0.15, 0.07), "r": 0.28, "tex": "grain", "tile": 0.45},
	"f_black_lacq": {"c": Color(0.04, 0.04, 0.045), "r": 0.18},
	"ctr_grey": {"c": Color(0.45, 0.45, 0.44), "r": 0.35},
	"ctr_white": {"c": Color(0.9, 0.9, 0.88), "r": 0.3},
	"ctr_black": {"c": Color(0.05, 0.05, 0.05), "r": 0.15},
	"shade_white": {"c": Color(0.96, 0.94, 0.87), "r": 0.9, "e": Color(1.0, 0.8, 0.55), "ee": 0.55},
	"shade_cream": {"c": Color(0.92, 0.85, 0.68), "r": 0.9, "e": Color(1.0, 0.74, 0.45), "ee": 0.5},
	"lamp_opal": {"c": Color(0.97, 0.95, 0.9), "r": 0.25, "e": Color(1.0, 0.84, 0.62), "ee": 1.1},
	"shade_paper": {"c": Color(0.97, 0.95, 0.9), "r": 0.95, "e": Color(1.0, 0.8, 0.55), "ee": 0.9},
	"lamp_bulb": {"c": Color(1.0, 0.95, 0.85), "r": 0.3, "e": Color(1.0, 0.82, 0.58), "ee": 3.0},
	# 布艺、皮革
	"fab_cognac": {"c": Color(0.66, 0.32, 0.13), "r": 0.42, "nrm": "leather_n", "ns": 0.4, "tile": 0.28},
	"fab_rust_leather": {"c": Color(0.55, 0.2, 0.08), "r": 0.42, "nrm": "leather_n", "ns": 0.4, "tile": 0.28},
	"fab_purple": {"c": Color(0.34, 0.23, 0.6), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_navy": {"c": Color(0.08, 0.1, 0.22), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_linen": {"c": Color(0.9, 0.88, 0.84), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_cream": {"c": Color(0.92, 0.87, 0.74), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_plum": {"c": Color(0.42, 0.3, 0.48), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_white": {"c": Color(0.94, 0.94, 0.92), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_grey": {"c": Color(0.52, 0.52, 0.54), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_black": {"c": Color(0.06, 0.06, 0.07), "r": 0.95, "nrm": "fabric_n", "ns": 0.6, "tile": 0.3},
	"fab_cobalt": {"c": Color(0.13, 0.19, 0.82), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_yellow": {"c": Color(0.96, 0.76, 0.1), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_orange": {"c": Color(0.96, 0.45, 0.08), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_pink": {"c": Color(0.92, 0.25, 0.5), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_teal": {"c": Color(0.1, 0.62, 0.62), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_red": {"c": Color(0.75, 0.08, 0.08), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_red_bright": {"c": Color(0.9, 0.2, 0.12), "r": 0.6},
	"fab_dove": {"c": Color(0.8, 0.78, 0.82), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_lilac": {"c": Color(0.7, 0.62, 0.84), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_lemon": {"c": Color(0.96, 0.9, 0.5), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_olive": {"c": Color(0.4, 0.45, 0.25), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_powder": {"c": Color(0.6, 0.68, 0.86), "r": 0.6, "tex": "satin", "tile": 0.4, "nrm": "fabric_n", "ns": 0.3},
	"fab_powder_light": {"c": Color(0.76, 0.81, 0.93), "r": 0.6, "tex": "satin", "tile": 0.4},
	"fab_burgundy": {"c": Color(0.42, 0.07, 0.1), "r": FAB, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"fab_rust_velvet": {"c": Color(0.52, 0.17, 0.08), "r": 0.95, "nrm": "fabric_n", "ns": 0.6, "tile": 0.3},
	"fab_stripe_bw": {"c": Color.WHITE, "r": FAB, "tex": "stripes_bw", "tile": 0.24},
	"fab_ticking": {"c": Color.WHITE, "r": FAB, "tex": "ticking", "tile": 0.3},
	"fab_dots": {"c": Color.WHITE, "r": FAB, "tex": "dots", "tile": 0.45},
	"fab_floral": {"c": Color.WHITE, "r": FAB, "tex": "floral", "tile": 0.5, "nrm": "fabric_n", "ns": 0.4},
	"cur_sheer": {"c": Color(0.97, 0.97, 0.95), "r": 0.9, "alpha": 0.62},
	# 书脊（书架上的书）
	"books_0": {"c": Color(0.5, 0.14, 0.1), "r": 0.6}, "books_1": {"c": Color(0.13, 0.2, 0.4), "r": 0.6},
	"books_2": {"c": Color(0.85, 0.8, 0.66), "r": 0.7}, "books_3": {"c": Color(0.2, 0.36, 0.22), "r": 0.6},
	"books_4": {"c": Color(0.85, 0.62, 0.15), "r": 0.6}, "books_5": {"c": Color(0.12, 0.12, 0.12), "r": 0.5},
	# 地毯
	"rug_purple": {"c": Color.WHITE, "r": 1.0, "tex": "rug_bands", "tile": 1.4, "nrm": "fabric_n", "ns": 0.8},
	"rug_blue": {"c": Color(0.3, 0.46, 0.74), "r": 1.0, "tex": "flatweave", "tile": 0.5},
	"rug_rag": {"c": Color.WHITE, "r": 1.0, "tex": "rag", "tile": 1.1},
	"rug_kilim": {"c": Color.WHITE, "r": 1.0, "tex": "kilim", "tile": 1.3, "nrm": "fabric_n", "ns": 0.6},

	# ---------------- 写字楼室内（每种楼层一套）
	"of_carpet_teal": {"c": Color(0.24, 0.4, 0.42), "r": 1.0, "tex": "carpet", "tile": 0.35, "world": true, "nrm": "carpet_n", "ns": 0.8},
	"of_carpet_blue": {"c": Color(0.2, 0.25, 0.42), "r": 1.0, "tex": "carpet", "tile": 0.35, "world": true, "nrm": "carpet_n", "ns": 0.8},
	"of_carpet_grey": {"c": Color(0.46, 0.46, 0.47), "r": 1.0, "tex": "carpet", "tile": 0.35, "world": true, "nrm": "carpet_n", "ns": 0.8},
	"of_carpet_green": {"c": Color(0.17, 0.3, 0.22), "r": 1.0, "tex": "carpet", "tile": 0.35, "world": true, "nrm": "carpet_n", "ns": 0.8},
	"of_carpet_worn": {"c": Color(0.5, 0.42, 0.33), "r": 1.0, "tex": "carpet", "tile": 0.5, "world": true, "nrm": "carpet_n", "ns": 0.9},
	"of_carpet_hotel": {"c": Color.WHITE, "r": 1.0, "tex": "hotel_carpet", "tile": 1.2, "world": true, "nrm": "carpet_n", "ns": 0.7},
	"of_lino": {"tex": "vct", "tile": 1.2, "world": true, "c": Color(0.88, 0.86, 0.8), "r": 0.45},
	"of_raised": {"tex": "raised", "tile": 1.2, "world": true, "c": Color(0.62, 0.63, 0.64), "r": 0.6},
	"of_ceiling": {"c": Color(0.9, 0.9, 0.88), "r": 0.95, "tex": "ceiling_grid", "tile": 1.2, "world": true},
	"of_wall_white": {"c": Color(0.86, 0.85, 0.82), "r": 0.85, "nrm": "paint_n", "ns": 0.12, "tile": 1.5},
	"of_wall_beige": {"c": Color(0.8, 0.74, 0.63), "r": 0.85, "nrm": "paint_n", "ns": 0.12, "tile": 1.5},
	"of_wall_grey": {"c": Color(0.6, 0.62, 0.63), "r": 0.85, "nrm": "paint_n", "ns": 0.12, "tile": 1.5},
	"of_walnut": {"c": Color(0.42, 0.26, 0.15), "r": 0.45, "tex": "grain", "tile": 0.9, "world": true, "nrm": "fabric_n", "ns": 0.15},
	"of_partition": {"c": Color(0.52, 0.54, 0.56), "r": 1.0, "nrm": "fabric_n", "ns": 0.7, "tile": 0.3},
	"of_partition_teal": {"c": Color(0.3, 0.42, 0.44), "r": 1.0, "nrm": "fabric_n", "ns": 0.7, "tile": 0.3},
	"of_laminate": {"c": Color(0.82, 0.8, 0.74), "r": 0.5},
	"of_laminate_grey": {"c": Color(0.36, 0.37, 0.38), "r": 0.5},
	"of_beige_plastic": {"c": Color(0.82, 0.78, 0.68), "r": 0.6},
	"of_paper": {"c": Color(0.94, 0.93, 0.9), "r": 0.9},
	"of_hotel_wall": {"c": Color(0.86, 0.79, 0.64), "r": 0.6, "tex": "pinstripe", "nrm": "bead_narrow_n", "ns": 0.25, "tile": Vector2(0.48, 1.0), "world": true},
	"of_glass": {"c": Color(0.75, 0.82, 0.84), "r": 0.05, "m": 0.2, "alpha": 0.14},
	"of_troffer": {"c": Color(0.95, 0.96, 0.98), "r": 0.4, "e": Color(0.95, 0.97, 1.0), "ee": 1.6},
	"of_led_red": {"c": Color(0.2, 0.02, 0.0), "r": 0.5, "e": Color(1.0, 0.2, 0.05), "ee": 2.2},
	"of_screen_green": {"c": Color(0.02, 0.06, 0.03), "r": 0.3, "e": Color(0.25, 0.9, 0.45), "ee": 0.7},
	"of_screen_amber": {"c": Color(0.06, 0.03, 0.0), "r": 0.3, "e": Color(1.0, 0.6, 0.15), "ee": 0.6},
	# ---------------- 写字楼大堂：石材
	"lob_marble_white": {"c": Color(0.95, 0.94, 0.91), "r": 0.12, "tex": "marble", "tile": 2.4, "world": true, "nrm": "slab_n", "ns": 0.5},
	"lob_marble_cream": {"c": Color(0.93, 0.86, 0.72), "r": 0.16, "tex": "marble", "tile": 2.8, "world": true, "nrm": "slab_n", "ns": 0.5},
	"lob_marble_rose": {"c": Color(0.86, 0.66, 0.6), "r": 0.14, "tex": "marble", "tile": 2.2, "world": true, "nrm": "slab_n", "ns": 0.5},
	"lob_marble_green": {"c": Color(0.2, 0.36, 0.3), "r": 0.1, "tex": "marble_dk", "tile": 2.0, "world": true, "nrm": "slab_n", "ns": 0.5},
	"lob_marble_black": {"c": Color(0.5, 0.5, 0.52), "r": 0.08, "tex": "marble_dk", "tile": 2.2, "world": true, "nrm": "slab_n", "ns": 0.5},
	"lob_marble_red": {"c": Color(0.62, 0.22, 0.17), "r": 0.1, "tex": "marble_dk", "tile": 2.0, "world": true, "nrm": "slab_n", "ns": 0.5},
	"lob_granite_pink": {"c": Color(0.85, 0.66, 0.6), "r": 0.2, "tex": "granite", "tile": 1.2, "world": true, "nrm": "slab2_n", "ns": 0.5},
	"lob_granite_grey": {"c": Color(0.62, 0.62, 0.63), "r": 0.22, "tex": "granite", "tile": 1.2, "world": true, "nrm": "slab2_n", "ns": 0.5},
	"lob_granite_black": {"c": Color(0.2, 0.2, 0.22), "r": 0.15, "tex": "granite", "tile": 1.0, "world": true, "nrm": "slab2_n", "ns": 0.5},
	"lob_checker": {"c": Color.WHITE, "r": 0.15, "tex": "checker", "tile": 1.2, "world": true},
	"lob_terrazzo": {"c": Color(0.98, 0.96, 0.92), "r": 0.25, "tex": "terrazzo", "tile": 1.1, "world": true},
	"lob_plaster": {"c": Color(0.9, 0.87, 0.8), "r": 0.8, "nrm": "paint_n", "ns": 0.1, "tile": 2.0},
	"lob_bronze": {"c": Color(0.32, 0.22, 0.13), "r": 0.32, "m": 0.85},
	"lob_brass": {"c": Color(0.78, 0.6, 0.3), "r": 0.22, "m": 0.95},
	"lob_steel": {"c": Color(0.7, 0.71, 0.72), "r": 0.2, "m": 0.95},
	"lob_glow": {"c": Color(1.0, 0.93, 0.78), "r": 0.4, "e": Color(1.0, 0.86, 0.62), "ee": 1.6},
	"lob_glow_cool": {"c": Color(0.95, 0.97, 1.0), "r": 0.4, "e": Color(0.92, 0.95, 1.0), "ee": 1.4},
	"lob_wood": {"c": Color(0.5, 0.3, 0.16), "r": 0.3, "tex": "grain", "tile": 0.9, "world": true},
	# ---------------- 写字楼核心筒：楼梯间、洗手间、机房
	"st_wall": {"c": Color(0.78, 0.8, 0.76), "r": 0.75, "nrm": "paint_n", "ns": 0.15, "tile": 1.5},
	"st_concrete": {"c": Color(0.6, 0.6, 0.58), "r": 0.9, "tex": "mottle", "tile": 1.5, "world": true},
	"st_rail": {"c": Color(0.12, 0.2, 0.16), "r": 0.45, "m": 0.4},
	"st_nosing": {"c": Color(0.75, 0.62, 0.12), "r": 0.5, "m": 0.3},
	"st_door": {"c": Color(0.52, 0.18, 0.14), "r": 0.45, "m": 0.25},
	"st_door_grey": {"c": Color(0.5, 0.52, 0.54), "r": 0.45, "m": 0.25},
	"st_pipe_red": {"c": Color(0.62, 0.06, 0.04), "r": 0.4, "m": 0.2},
	"st_yellow": {"c": Color(0.9, 0.72, 0.08), "r": 0.5},
	"rr_tile_wall": {"c": Color(0.92, 0.92, 0.9), "r": 0.15, "tex": "tile_sq", "tile": 0.6, "world": true},
	"rr_tile_blue": {"c": Color(0.55, 0.68, 0.78), "r": 0.15, "tex": "tile_sq", "tile": 0.6, "world": true},
	"rr_tile_rose": {"c": Color(0.86, 0.7, 0.68), "r": 0.15, "tex": "tile_sq", "tile": 0.6, "world": true},
	"rr_mosaic": {"c": Color(0.9, 0.9, 0.88), "r": 0.3, "tex": "mosaic", "tile": 0.5, "world": true},
	"rr_partition": {"c": Color(0.62, 0.58, 0.5), "r": 0.35, "m": 0.3},
	"rr_partition_blue": {"c": Color(0.32, 0.42, 0.52), "r": 0.35, "m": 0.3},
	"rr_partition_rose": {"c": Color(0.66, 0.46, 0.44), "r": 0.35, "m": 0.3},
	"rr_porcelain": {"c": Color(0.95, 0.95, 0.93), "r": 0.1},
	"rr_mirror": {"c": Color(0.78, 0.8, 0.82), "r": 0.02, "m": 1.0},
	"rr_chrome": {"c": Color(0.8, 0.8, 0.82), "r": 0.12, "m": 1.0},
	"rr_carpet_rose": {"c": Color(0.6, 0.38, 0.4), "r": 1.0, "tex": "carpet", "tile": 0.35, "world": true, "nrm": "carpet_n", "ns": 0.8},
	"rr_velvet": {"c": Color(0.55, 0.22, 0.28), "r": 0.85, "nrm": "fabric_n", "ns": 0.5, "tile": 0.3},
	"mech_green": {"c": Color(0.36, 0.45, 0.4), "r": 0.55, "m": 0.3},
	"mech_grey": {"c": Color(0.55, 0.57, 0.58), "r": 0.5, "m": 0.5},
	"mech_duct": {"c": Color(0.72, 0.74, 0.76), "r": 0.35, "m": 0.85},
	"roof_gravel": {"c": Color(0.55, 0.53, 0.5), "r": 1.0, "tex": "terrazzo", "tile": 0.8, "world": true},
	"copper": {"c": Color(0.45, 0.62, 0.52), "r": 0.5, "m": 0.6},
	"drywall": {"c": Color(0.88, 0.87, 0.84), "r": 0.95},
	# ---------------- 写字楼立面（芝加哥几种代表性的高层外立面）
	"tw_black": {"c": Color(0.055, 0.055, 0.06), "r": 0.38, "m": 0.55},
	"tw_bronze": {"c": Color(0.21, 0.15, 0.1), "r": 0.4, "m": 0.6},
	"tw_alum": {"c": Color(0.16, 0.16, 0.17), "r": 0.42, "m": 0.7},
	"tw_terracotta": {"c": Color(0.88, 0.82, 0.7), "r": 0.5, "tex": "mottle", "tile": 2.0, "world": true, "nrm": "paint_n", "ns": 0.2},
	"tw_terracotta_dk": {"c": Color(0.7, 0.6, 0.48), "r": 0.55, "tex": "mottle", "tile": 2.0, "world": true},
	"tw_limestone": {"c": Color(0.8, 0.76, 0.68), "r": 0.85, "tex": "mottle", "tile": 3.0, "world": true, "nrm": "paint_n", "ns": 0.3},
	"tw_glass": {"c": Color(0.28, 0.33, 0.36), "r": 0.04, "m": 0.65, "alpha": 0.42},
	"tw_glass_bronze": {"c": Color(0.3, 0.25, 0.2), "r": 0.04, "m": 0.65, "alpha": 0.45},
}

static var _mats := {}
static var _tex := {}


static func material(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var s: Dictionary = MATS[key]
	var tex: String = s.get("tex", "")
	var m: StandardMaterial3D
	var tile = s.get("tile", 1.0)
	var tv: Vector2 = tile if tile is Vector2 else Vector2(tile, tile)
	if tex.begins_with("pbr:"):
		m = Assets.pbr(tex.substr(4), tv.x, s.get("c", Color.WHITE), s.get("r", 1.0)).duplicate()
		m.metallic = 0.0
		if s.has("sat"):
			# 下载的木地板偏橙，按参考图调成浅色松木/山毛榉：降饱和、提亮
			var img: Image = m.albedo_texture.get_image()
			if img.is_compressed():
				img.decompress()
			img.adjust_bcs(s.get("bright", 1.0), 1.0, s["sat"])
			img.generate_mipmaps()
			m.albedo_texture = ImageTexture.create_from_image(img)
	else:
		m = StandardMaterial3D.new()
		m.albedo_color = s.get("c", Color.WHITE)
		m.roughness = s.get("r", 0.9)
		m.metallic = s.get("m", 0.0)
		var nrm: String = s.get("nrm", "")
		if tex != "":
			m.albedo_texture = _tx(tex)
		if nrm != "":
			m.normal_enabled = true
			m.normal_texture = _tx(nrm)
			m.normal_scale = s.get("ns", 0.5)
		if tex != "" or nrm != "":
			m.uv1_triplanar = true
			m.uv1_world_triplanar = s.get("world", false)
			m.uv1_scale = Vector3(1.0 / tv.x, 1.0 / tv.y, 1.0 / tv.x)
			if s.get("anchor", false):
				m.uv1_offset = Vector3(0, -1.25 / tv.y, 0)     # 平房室内地面都在 y=1.25
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if s.has("e"):
			m.emission_enabled = true
			m.emission = s["e"]
			m.emission_energy_multiplier = s.get("ee", 1.0)
		if s.has("alpha"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = s["alpha"]
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


# ---------------------------------------------------------------- 程序贴图
static func _tx(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var t: Texture2D
	match name:
		"paint_n": t = Assets._noise_tex("paint_n", 0.004, true, 0, 0, false, 0.5)
		"fabric_n": t = Assets._noise_tex("fabric_n", 0.22, true, 0, 0, false, 2.0)
		"leather_n": t = Assets._noise_tex("leather_n", 0.09, true, 0, 0, true, 1.6)
		"mottle": t = Assets._noise_tex("mottle", 0.006, false, 0.88, 1.0)
		"grain": t = Assets._grain()
		"carpet": t = Assets._noise_tex("carpet_a", 0.35, false, 0.86, 1.0)
		"carpet_n": t = Assets._noise_tex("carpet_n", 0.45, true, 0, 0, false, 3.0)
		_: t = _make(name)
	_tex[name] = t
	return t


static func _done(img: Image, normal := false, bump := 4.0) -> ImageTexture:
	if normal:
		img.bump_map_to_normal_map(bump)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _wrap_disc(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	var n := img.get_width()
	for dy in range(int(-r) - 1, int(r) + 2):
		for dx in range(int(-r) - 1, int(r) + 2):
			if dx * dx + dy * dy <= r * r:
				img.set_pixel(posmod(int(cx) + dx, n), posmod(int(cy) + dy, n), col)


static func _make(name: String) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = name.hash()
	var img: Image
	match name:
		"ceiling_grid":
			# 60 厘米见方的矿棉吸音板，白色龙骨缝，板面有细小的针孔
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var g := 0.86 + rng.randf() * 0.08
					if rng.randf() < 0.04:
						g -= 0.18
					if x % 128 < 3 or y % 128 < 3:
						g = 0.98
					img.set_pixel(x, y, Color(g, g, g * 0.98))
			return _done(img)
		"vct":
			# 30 厘米塑胶地砖（VCT）：米白底带灰色碎斑，相邻砖色差很小，接缝细
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			var tone := []
			for k in 16: tone.append(0.95 + rng.randf() * 0.06)
			for y in 256:
				for x in 256:
					var t: float = tone[(x / 64) + (y / 64) * 4]
					var g := t * (0.9 + rng.randf() * 0.05)
					if rng.randf() < 0.05: g -= 0.25 * rng.randf()
					if x % 64 == 0 or y % 64 == 0: g *= 0.82
					img.set_pixel(x, y, Color(g, g * 0.99, g * 0.95))
			return _done(img)
		"raised":
			# 架空地板：60 厘米灰色防静电板，板缝深，少数板上有出线口盖
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var g := 0.9 + rng.randf() * 0.05
					var u := x % 128
					var v := y % 128
					if u < 2 or v < 2: g = 0.35
					elif u < 4 or v < 4: g *= 0.8
					if x < 128 and y >= 128 and absi(u - 64) < 14 and absi(v - 64) < 9: g *= 0.55 if (absi(u - 64) > 12 or absi(v - 64) > 7) else 0.85
					img.set_pixel(x, y, Color(g, g, g * 1.01))
			return _done(img)
		"hotel_carpet":
			# 酒店走廊地毯：酒红底、金色菱格和小花
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var u := float(x % 64) - 32.0
					var v := float(y % 64) - 32.0
					var c := Color(0.36, 0.08, 0.1)
					var d := absf(u) + absf(v)
					if absf(d - 30.0) < 2.0:
						c = Color(0.72, 0.56, 0.3)
					elif d < 7.0:
						c = Color(0.16, 0.22, 0.3)
					elif d < 10.0:
						c = Color(0.72, 0.56, 0.3)
					c = c * (0.9 + rng.randf() * 0.12)
					img.set_pixel(x, y, c)
			return _done(img)
		"checker":
			# 30 厘米一格的黑白塑胶地砖，格缝一点灰
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var dark := ((x >> 7) + (y >> 7)) & 1 == 1
					var g := 0.07 if dark else 0.9
					if x % 128 < 1 or y % 128 < 1:
						g = 0.45
					img.set_pixel(x, y, Color(g, g, g * 0.98))
			return _done(img)
		"marble", "marble_dk":
			# 大理石：扭曲的分形噪声取等值线做细脉络，脉络两边一圈淡晕；4×4 块石板，每块取纹理的不同位置、颜色略有差别，板缝细
			var dk := name == "marble_dk"
			var nz := FastNoiseLite.new()
			nz.seed = rng.randi()
			nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			nz.frequency = 0.005
			nz.fractal_octaves = 6
			nz.domain_warp_enabled = true
			nz.domain_warp_amplitude = 70.0
			nz.domain_warp_frequency = 0.004
			var a: Image = nz.get_seamless_image(512, 512)
			nz.seed += 11
			nz.frequency = 0.016
			nz.domain_warp_amplitude = 30.0
			var b2: Image = nz.get_seamless_image(512, 512)
			nz.seed += 5
			nz.domain_warp_enabled = false
			nz.frequency = 0.04
			nz.fractal_octaves = 3
			var c3: Image = nz.get_seamless_image(512, 512)
			var offs := []
			for k in 16:
				offs.append([rng.randi() % 512, rng.randi() % 512, rng.randf_range(-0.03, 0.03)])
			img = Image.create(512, 512, false, Image.FORMAT_RGB8)
			for y in 512:
				for x in 512:
					var o: Array = offs[(y >> 7) * 4 + (x >> 7)]
					var sx: int = (x + o[0]) % 512
					var sy: int = (y + o[1]) % 512
					var n1 := a.get_pixel(sx, sy).r
					var n2 := b2.get_pixel(sx, sy).r
					var n3 := c3.get_pixel(sx, sy).r
					var d1 := absf(n1 - 0.5)
					var v1 := 1.0 - smoothstep(0.0, 0.018, d1)
					var v2 := (1.0 - smoothstep(0.0, 0.01, absf(n2 - 0.46))) * 0.55
					var halo := 1.0 - smoothstep(0.0, 0.1, d1)
					var cloud: float = (n1 - 0.5) * 0.08 + (n3 - 0.5) * 0.05 + o[2]
					var g: float
					if dk:
						g = 0.2 + cloud * 1.3 + v1 * 0.5 + v2 * 0.28 + halo * 0.07
					else:
						g = 0.9 + cloud - v1 * 0.26 - v2 * 0.14 - halo * 0.05
					if (x & 127) == 0 or (y & 127) == 0:
						g = lerpf(g, 0.5, 0.45)
					g = clampf(g, 0.0, 1.0)
					img.set_pixel(x, y, Color(g, g * 0.993, g * 0.982))
			return _done(img)
		"slab_n", "slab2_n":
			# 石板缝的法线：缝是一道细凹槽，边上一点倒角（slab_n 4×4 块，slab2_n 2×2 块，和石材贴图对齐）
			var per := 64 if name == "slab_n" else 128
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var dx := mini(x % per, per - x % per)
					var dy := mini(y % per, per - y % per)
					var d := mini(dx, dy)
					var h := 1.0 if d > 1 else (0.55 if d == 1 else 0.0)
					img.set_pixel(x, y, Color(h, h, h))
			return _done(img, true, 2.0)
		"granite":
			# 花岗岩：一颗颗晶粒（深色云母、浅色石英、长石），细小颗粒叠在上面；2×2 块石板带缝
			var cn := FastNoiseLite.new()
			cn.seed = rng.randi()
			cn.noise_type = FastNoiseLite.TYPE_CELLULAR
			cn.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
			cn.cellular_jitter = 1.0
			cn.fractal_type = FastNoiseLite.FRACTAL_NONE
			cn.frequency = 0.38
			var cells: Image = cn.get_seamless_image(256, 256)
			cn.seed += 3
			cn.frequency = 0.9
			var fine: Image = cn.get_seamless_image(256, 256)
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var v := cells.get_pixel(x, y).r
					var f2 := fine.get_pixel(x, y).r
					var g: float
					if v < 0.2: g = 0.22 + v * 0.5
					elif v > 0.86: g = 0.98
					else: g = 0.66 + (v - 0.5) * 0.22
					g = g * 0.78 + (0.55 + (f2 - 0.5) * 0.5) * 0.22
					if f2 < 0.08: g *= 0.5
					if (x & 127) == 0 or (y & 127) == 0:
						g = lerpf(g, 0.4, 0.5)
					img.set_pixel(x, y, Color(g, g, g))
			return _done(img)
		"tile_sq":
			# 15 厘米白瓷砖，灰色勾缝（一张贴图 4×4 块）
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for y in 256:
				for x in 256:
					var g := 0.95 - rng.randf() * 0.03
					if x % 64 < 2 or y % 64 < 2: g = 0.62
					img.set_pixel(x, y, Color(g, g, g))
			return _done(img)
		"mosaic":
			# 洗手间地面的小方块马赛克，偶尔一块深色
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			for ty in 16:
				for tx in 16:
					var g := 0.9 + rng.randf() * 0.06
					if rng.randf() < 0.06: g = 0.4
					for y in 16:
						for x in 16:
							var v := g if (x > 0 and y > 0) else 0.55
							img.set_pixel(tx * 16 + x, ty * 16 + y, Color(v, v, v))
			return _done(img)
		"terrazzo":
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			img.fill(Color(0.74, 0.73, 0.7))
			var chips := [Color(0.35, 0.35, 0.36), Color(0.95, 0.94, 0.9), Color(0.55, 0.3, 0.2), Color(0.75, 0.62, 0.4), Color(0.2, 0.2, 0.22)]
			for k in 900:
				_wrap_disc(img, rng.randf() * 256, rng.randf() * 256, rng.randf_range(0.6, 2.6), chips[rng.randi() % chips.size()])
			return _done(img)
		"pinstripe", "bead_narrow_n":
			# 6 厘米宽的窄条墙板：奶白和白相间，板缝凹下去
			img = Image.create(256, 16, false, Image.FORMAT_RGB8)
			for x in 256:
				var k := x % 32
				var c: float
				if name == "pinstripe":
					c = 0.97 if k < 16 else 0.9
					img.fill_rect(Rect2i(x, 0, 1, 16), Color(c, c * 0.97, c * 0.9))
				else:
					c = 0.2 if k == 0 else (0.6 if k == 1 or k == 31 else 1.0)
					img.fill_rect(Rect2i(x, 0, 1, 16), Color(c, c, c))
			return _done(img, name.ends_with("_n"), 3.0)
		"bead_wide", "bead_wide_n":
			# 11 厘米宽的竖条企口护墙板，板缝是 V 形槽
			img = Image.create(256, 16, false, Image.FORMAT_RGB8)
			for x in 256:
				var k := x % 32
				var d := mini(k, 32 - k)
				var c := 1.0 if d > 3 else 0.35 + d * 0.2
				if name == "bead_wide":
					var a := 0.9 if d > 1 else 0.7
					img.fill_rect(Rect2i(x, 0, 1, 16), Color(0.88 * a, 0.9 * a, 0.85 * a))
				else:
					img.fill_rect(Rect2i(x, 0, 1, 16), Color(c, c, c))
			return _done(img, name.ends_with("_n"), 4.0)
		"wainscot", "wainscot_n":
			# 3 米一个周期（从地面算起）：下面 0.9 米淡紫色竖板墙裙，0.9 米处一道白色腰线，上面暖白
			img = Image.create(64, 512, false, Image.FORMAT_RGB8)
			for y in 512:
				var h := (511.0 - y) / 512.0 * 3.0     # 离地高度（米）
				for x in 64:
					var c: Color
					var b := 1.0
					if h < 0.88:
						var k := x % 32
						c = Color(0.7, 0.69, 0.84) * (0.86 if k < 2 else 1.0)
						b = 0.4 if k < 2 else 1.0
					elif h < 0.95:
						c = Color(0.95, 0.94, 0.9)
						b = 1.4 if h > 0.9 else 1.2
					else:
						c = Color(0.95, 0.94, 0.9)
						b = 1.0
					if name == "wainscot":
						img.set_pixel(x, y, c)
					else:
						img.set_pixel(x, y, Color(b * 0.7, b * 0.7, b * 0.7))
			return _done(img, name.ends_with("_n"), 3.0)
		"paper_diamond":
			# 淡蓝细线菱格墙纸，格子中间一个小点
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			var base := Color(0.95, 0.93, 0.87)
			var line := Color(0.5, 0.62, 0.86)
			for y in 256:
				for x in 256:
					var a := posmod(x + y, 64)
					var b := posmod(x - y, 64)
					var c := base
					if mini(a, 64 - a) < 2 or mini(b, 64 - b) < 2:
						c = line
					elif absi(a - 32) < 3 and absi(b - 32) < 3:
						c = line.lerp(base, 0.3)
					img.set_pixel(x, y, c)
			return _done(img)
		"stripes_bw", "ticking":
			img = Image.create(256, 8, false, Image.FORMAT_RGB8)
			for x in 256:
				var c: Color
				if name == "stripes_bw":
					c = Color(0.05, 0.05, 0.06) if x % 32 < 16 else Color(0.92, 0.92, 0.9)
				else:
					c = Color(0.5, 0.52, 0.58) if x % 32 < 4 else Color(0.93, 0.93, 0.91)
				img.fill_rect(Rect2i(x, 0, 1, 8), c)
			return _done(img)
		"satin":
			# 缎面条纹（亮暗相间的宽条）
			img = Image.create(256, 8, false, Image.FORMAT_RGB8)
			for x in 256:
				var c := 1.0 if x % 64 < 32 else 0.9
				img.fill_rect(Rect2i(x, 0, 1, 8), Color(c, c, c))
			return _done(img)
		"dots":
			# 奶白底上的彩色小花点（卷帘布）
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			img.fill(Color(0.95, 0.93, 0.86))
			var cols := [Color(0.1, 0.55, 0.55), Color(0.85, 0.65, 0.1), Color(0.2, 0.3, 0.7), Color(0.75, 0.2, 0.2)]
			for k in 60:
				var cx := rng.randf() * 256
				var cy := rng.randf() * 256
				_wrap_disc(img, cx, cy, rng.randf_range(4, 7), cols[k % cols.size()])
				_wrap_disc(img, cx, cy + 8, 2.0, Color(0.15, 0.15, 0.18))
			return _done(img)
		"floral":
			# 奶白底的藤蔓印花（参考图里那把扶手椅）
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			img.fill(Color(0.93, 0.89, 0.8))
			var petals := [Color(0.8, 0.3, 0.2), Color(0.25, 0.35, 0.65), Color(0.85, 0.55, 0.45), Color(0.7, 0.2, 0.25)]
			for k in 46:
				var cx := rng.randf() * 256
				var cy := rng.randf() * 256
				var a0 := rng.randf() * TAU
				for j in 7:
					var a := a0 + j * 0.35
					_wrap_disc(img, cx + cos(a) * j * 3.0, cy + sin(a * 1.3) * j * 3.0, 1.2, Color(0.35, 0.45, 0.25))
				var pc: Color = petals[k % petals.size()]
				for j in 5:
					var a := a0 + TAU * j / 5.0
					_wrap_disc(img, cx + cos(a) * 4.0, cy + sin(a) * 4.0, 3.0, pc)
				_wrap_disc(img, cx, cy, 1.6, Color(0.9, 0.75, 0.3))
			return _done(img)
		"rug_bands":
			# 紫、灰、深灰宽窄不一的条纹地毯
			img = Image.create(256, 8, false, Image.FORMAT_RGB8)
			var cols := [Color(0.42, 0.36, 0.55), Color(0.62, 0.6, 0.66), Color(0.25, 0.22, 0.32), Color(0.5, 0.42, 0.66), Color(0.75, 0.73, 0.78)]
			var x := 0
			while x < 256:
				var w := rng.randi_range(10, 40)
				img.fill_rect(Rect2i(x, 0, mini(w, 256 - x), 8), cols[rng.randi() % cols.size()])
				x += w
			return _done(img)
		"flatweave":
			img = Image.create(64, 64, false, Image.FORMAT_RGB8)
			for y in 64:
				for x in 64:
					var c := 0.88 + 0.12 * float((x + (y >> 1)) % 4 < 2) - rng.randf() * 0.06
					img.set_pixel(x, y, Color(c, c, c))
			return _done(img)
		"rag":
			# 碎布地毯：浅灰、白、淡紫、蓝灰细条
			img = Image.create(256, 8, false, Image.FORMAT_RGB8)
			var cols := [Color(0.82, 0.82, 0.84), Color(0.94, 0.94, 0.93), Color(0.72, 0.7, 0.82), Color(0.6, 0.64, 0.72), Color(0.86, 0.84, 0.8)]
			for x in 256:
				if x % 4 == 0:
					rng.seed = x * 13 + 7
				img.fill_rect(Rect2i(x, 0, 1, 8), cols[(x / 4 * 7 + x / 12) % cols.size()])
			return _done(img)
		"kilim":
			# 基里姆风格：阶梯菱形 + 边框，红、藏青、米、赭
			img = Image.create(256, 256, false, Image.FORMAT_RGB8)
			var cream := Color(0.88, 0.82, 0.68)
			var red := Color(0.62, 0.18, 0.12)
			var navy := Color(0.15, 0.2, 0.35)
			var ochre := Color(0.78, 0.55, 0.25)
			for y in 256:
				for x in 256:
					var cx := absi((x % 128) - 64) >> 3
					var cy := absi((y % 128) - 64) >> 3
					var d := cx + cy
					var c := cream
					if d < 2:
						c = ochre
					elif d < 4:
						c = navy
					elif d == 5 or d == 6:
						c = red
					elif d > 11:
						c = red if (x + y) % 16 < 8 else navy
					img.set_pixel(x, y, c)
			return _done(img)
	push_warning("interior_styles: 没有这种贴图 " + name)
	return _done(Image.create(4, 4, false, Image.FORMAT_RGB8))
