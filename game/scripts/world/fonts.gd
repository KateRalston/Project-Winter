## 全图文字用的字体（都用 Windows 自带字体，不用下载；没有时按列表往后退）
## road     街牌、路障、停车指示：Bahnschrift（DIN 一类，最接近美国路牌的 Highway Gothic）
## transit  高架站、芝加哥交通局标识、装卸口：Arial 粗体（代替 CTA 用的 Helvetica）
## sign     楼里的门牌、出口、楼梯、电梯厅：Arial
## deco     大楼门头、大堂楼名：Engravers MT（那个年代铜字门头的刻字大写），没有就 Georgia
## shop     店招：Georgia 粗体
## menu     餐馆价目板：Arial Narrow
## mono     租户字母板：Courier New 粗体
extends RefCounted

static var _cache := {}

static func get_font(kind: String) -> Font:
	if _cache.has(kind):
		return _cache[kind]
	var f := SystemFont.new()
	var w := 400
	var names: Array = ["Arial"]
	match kind:
		"road":
			names = ["Bahnschrift SemiBold", "Bahnschrift", "Arial Narrow", "Arial"]
			w = 600
		"transit":
			names = ["Helvetica", "Arial"]
			w = 700
		"sign":
			names = ["Helvetica", "Arial"]
			w = 700
		"deco":
			names = ["Engravers MT", "Georgia", "Times New Roman"]
			w = 400
		"shop":
			names = ["Georgia", "Times New Roman"]
			w = 700
		"menu":
			names = ["Arial Narrow", "Arial"]
			w = 700
		"mono":
			names = ["Courier New", "Consolas"]
			w = 700
	f.font_names = PackedStringArray(names)
	f.font_weight = w
	f.allow_system_fallback = true
	_cache[kind] = f
	return f
