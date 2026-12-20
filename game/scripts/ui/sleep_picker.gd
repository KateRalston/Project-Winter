extends Control
## 上床前选睡多久：1~12 小时。A / D、← / →、滚轮调整；E、空格、回车确认；Esc 取消。
## 选的时候能看到醒来是第几天几点、什么时段。确认后发出 chosen(小时)，取消发 chosen(0)。

signal chosen(hours: int)

const AMBER := Color("ff983e")
const PAPER := Color("eee9df")
const DIM := Color(0.62, 0.64, 0.66)

var hours := 8
var _num := Label.new()
var _wake := Label.new()
var _bar := Control.new()


func _ready() -> void:
	add_to_group("sleep_picker")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.075, 0.085, 0.94)
	box.border_color = Color(1, 1, 1, 0.08)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 34
	box.content_margin_right = 34
	box.content_margin_top = 24
	box.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(420, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	col.add_child(_label("睡多久？", 18, DIM))
	_num.add_theme_font_size_override("font_size", 46)
	_num.add_theme_color_override("font_color", PAPER)
	_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_num)
	_bar.custom_minimum_size = Vector2(352, 16)
	_bar.draw.connect(_draw_bar)
	col.add_child(_bar)
	_wake.add_theme_font_size_override("font_size", 17)
	_wake.add_theme_color_override("font_color", AMBER)
	_wake.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_wake)
	var hint := _label("A / D 或滚轮调整　　E 确认　　Esc 取消", 14, DIM)
	col.add_child(hint)
	_refresh()


func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _draw_bar() -> void:
	var w := _bar.size.x / 12.0
	for i in 12:
		var on := i < hours
		_bar.draw_rect(Rect2(i * w + 2, 3, w - 4, 10), AMBER if on else Color(1, 1, 1, 0.12))


func _refresh() -> void:
	_num.text = "%d 小时" % hours
	var at: float = Clock.total + hours
	var h := fposmod(at, 24.0)
	var m := int(floor(h * 60.0))
	var d := int(floor(at / 24.0)) + 1
	_wake.text = "醒来：第 %d 天  %02d:%02d  ·  %s" % [d, m / 60, m % 60, Clock.phase_at(h)]
	_bar.queue_redraw()


func step(d: int) -> void:
	hours = clampi(hours + d, 1, 12)
	_refresh()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed:
		match e.physical_keycode:
			KEY_A, KEY_LEFT: step(-1)
			KEY_D, KEY_RIGHT: step(1)
			KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if not e.echo: _done(hours)
			KEY_ESCAPE:
				if not e.echo: _done(0)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: step(1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: step(-1)
		elif e.button_index == MOUSE_BUTTON_LEFT: _done(hours)
		get_viewport().set_input_as_handled()


func _done(h: int) -> void:
	set_process_input(false)
	chosen.emit(h)
	queue_free()
