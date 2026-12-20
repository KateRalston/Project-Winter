extends SubViewport
## 电子表的液晶屏画面：七段数码管自己画（不用字体文件），大号 HH:MM，上面一行小字是第几天。
## 没熄灭的段有一点点“鬼影”，像真的液晶屏。只在分钟变化、冒号闪烁、背光开关时重画一次。

const W := 320
const H := 244
## 七段：a 上 b 右上 c 右下 d 下 e 左下 f 左上 g 中
const DIGITS := {
	0: "abcdef", 1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc",
	5: "afgcd", 6: "afgedc", 7: "abc", 8: "abcdefg", 9: "abcdfg",
}

var light := false
var colon := true
var text := "08:30"
var day := 1
var _face := Face.new()


class Face extends Control:
	var lcd

	func _draw() -> void:
		var bg := Color(0.66, 0.71, 0.62) if not lcd.light else Color(0.55, 0.95, 0.86)
		var ink := Color(0.02, 0.03, 0.03)
		var ghost := bg.darkened(0.045)
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		# 屏幕四周一圈稍暗的边，像液晶玻璃下的边框
		draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)), bg.darkened(0.16), false, 3.0)
		# 上排：DAY 和天数（小号七段）
		var small := 34.0
		_word(Vector2(22, 18), 32.0, ink, ghost)
		var dd := "%02d" % (lcd.day % 100)
		_digit(Vector2(118, 17), small, int(dd[0]), ink, ghost)
		_digit(Vector2(148, 17), small, int(dd[1]), ink, ghost)
		# 右上角：24H 小标
		_bars(Vector2(220, 22), ink)
		# 下排：大号 HH:MM
		var big := 100.0
		var x := 14.0
		var y := 96.0
		var t: String = lcd.text
		_digit(Vector2(x, y), big, int(t[0]), ink, ghost)
		_digit(Vector2(x + 70, y), big, int(t[1]), ink, ghost)
		var cc := ink if lcd.colon else ghost
		draw_rect(Rect2(x + 141, y + 22, 13, 13), cc)
		draw_rect(Rect2(x + 137, y + 64, 13, 13), cc)
		_digit(Vector2(x + 158, y), big, int(t[3]), ink, ghost)
		_digit(Vector2(x + 228, y), big, int(t[4]), ink, ghost)

	## 一个数字。h 是高度；段稍微往右斜（液晶表的样子）
	func _digit(o: Vector2, h: float, n: int, ink: Color, ghost: Color) -> void:
		var on: String = DIGITS.get(n, "")
		for s in "abcdefg":
			_seg(o, h, s, ink if on.contains(s) else ghost)

	func _seg(o: Vector2, h: float, s: String, c: Color) -> void:
		var w := h * 0.5
		var t := maxf(h * 0.15, 5.0)
		var half := h * 0.5
		var slant := h * 0.08
		var a: Vector2
		var b: Vector2
		match s:
			"a": a = Vector2(0, 0); b = Vector2(w, 0)
			"g": a = Vector2(0, half); b = Vector2(w, half)
			"d": a = Vector2(0, h); b = Vector2(w, h)
			"f": a = Vector2(0, 0); b = Vector2(0, half)
			"b": a = Vector2(w, 0); b = Vector2(w, half)
			"e": a = Vector2(0, half); b = Vector2(0, h)
			"c": a = Vector2(w, half); b = Vector2(w, h)
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x) * t * 0.5
		var gap := t * 0.22
		var p0 := a + dir * gap
		var p1 := b - dir * gap
		var pts := PackedVector2Array([p0, p0 + dir * t * 0.5 + nrm, p1 - dir * t * 0.5 + nrm, p1, p1 - dir * t * 0.5 - nrm, p0 + dir * t * 0.5 - nrm])
		for i in pts.size():
			var p := pts[i]
			pts[i] = o + Vector2(p.x + slant * (1.0 - p.y / h), p.y)
		draw_colored_polygon(pts, c)

	## "DAY" 三个字母用简单的线段画
	func _word(o: Vector2, h: float, ink: Color, _ghost: Color) -> void:
		var w := h * 0.55
		var t := 4.0
		# D
		draw_line(o, o + Vector2(0, h), ink, t)
		draw_polyline(PackedVector2Array([o, o + Vector2(w * 0.6, 0), o + Vector2(w, h * 0.3), o + Vector2(w, h * 0.7), o + Vector2(w * 0.6, h), o + Vector2(0, h)]), ink, t)
		# A
		var a := o + Vector2(w + 10, 0)
		draw_polyline(PackedVector2Array([a + Vector2(0, h), a + Vector2(w * 0.5, 0), a + Vector2(w, h)]), ink, t)
		draw_line(a + Vector2(w * 0.22, h * 0.6), a + Vector2(w * 0.78, h * 0.6), ink, t)
		# Y
		var y := a + Vector2(w + 10, 0)
		draw_line(y, y + Vector2(w * 0.5, h * 0.5), ink, t)
		draw_line(y + Vector2(w, 0), y + Vector2(w * 0.5, h * 0.5), ink, t)
		draw_line(y + Vector2(w * 0.5, h * 0.5), y + Vector2(w * 0.5, h), ink, t)

	## 右上角的小电量格
	func _bars(o: Vector2, ink: Color) -> void:
		draw_rect(Rect2(o, Vector2(70, 26)), ink, false, 3.0)
		draw_rect(Rect2(o + Vector2(70, 8), Vector2(5, 10)), ink)
		for i in 3:
			draw_rect(Rect2(o + Vector2(6 + i * 21, 5), Vector2(16, 16)), ink)


func _init() -> void:
	size = Vector2i(W, H)
	transparent_bg = false
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_face.lcd = self
	_face.size = Vector2(W, H)
	add_child(_face)


## 时间、冒号、背光有变化才重画
func refresh(t: String, d: int, blink: bool, lit: bool) -> void:
	if t == text and d == day and blink == colon and lit == light:
		return
	text = t
	day = d
	colon = blink
	light = lit
	_face.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE
