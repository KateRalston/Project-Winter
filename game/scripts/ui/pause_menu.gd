extends CanvasLayer
## ESC 暂停界面：继续 / 设置 / 退出。打开时整棵树暂停、鼠标放开；关上时恢复原来的鼠标状态。

const AMBER := Color("ff983e")
const PAPER := Color("eee9df")
const DIM := Color(0.62, 0.64, 0.66)

var prior_mouse := Input.MOUSE_MODE_CAPTURED
var dim := ColorRect.new()
var main_page := VBoxContainer.new()
var settings_page := VBoxContainer.new()
var quit_button: Button
var _quit_armed := false

func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	dim.color = Color(0.02, 0.025, 0.03, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.075, 0.085, 0.96)
	box.border_color = AMBER
	box.border_width_left = 4
	box.content_margin_left = 34
	box.content_margin_right = 34
	box.content_margin_top = 26
	box.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.add_child(main_page)
	stack.add_child(settings_page)
	_build_main()
	_build_settings()
	settings_page.visible = false

func _label(words: String, size := 18, color := PAPER) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _button(words: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = words
	b.custom_minimum_size = Vector2(300, 46)
	b.add_theme_font_size_override("font_size", 20)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b

func _build_main() -> void:
	main_page.add_theme_constant_override("separation", 12)
	main_page.add_child(_label("暂停", 30))
	main_page.add_child(_label("ALPS-SYNC · CHICAGO", 13, DIM))
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	main_page.add_child(gap)
	main_page.add_child(_button("继续游戏", close))
	main_page.add_child(_button("设置", func(): _page(true)))
	quit_button = _button("退出游戏", _quit)
	main_page.add_child(quit_button)
	main_page.add_child(_label("F11  切换全屏", 13, DIM))

func _section(words: String) -> void:
	var l := _label(words, 15, AMBER)
	l.custom_minimum_size.y = 30
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	settings_page.add_child(l)

func _row(words: String, control: Control, readout: Label = null) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := _label(words, 17)
	l.custom_minimum_size.x = 130
	row.add_child(l)
	control.custom_minimum_size.x = 300
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	if readout:
		readout.custom_minimum_size.x = 60
		row.add_child(readout)
	settings_page.add_child(row)

func _slider(words: String, key: String, lo: float, hi: float, step: float, shown: Callable) -> void:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	s.value = Settings.values[key]
	var readout := _label(shown.call(s.value), 16, DIM)
	s.value_changed.connect(func(v):
		readout.text = shown.call(v)
		Settings.set_value(key, v))
	_row(words, s, readout)

func _choice(words: String, key: String, items: Array) -> void:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.add_theme_font_size_override("font_size", 16)
	for it in items:
		o.add_item(str(it))
	o.selected = int(Settings.values[key])
	o.item_selected.connect(func(i): Settings.set_value(key, i))
	o.set_meta("key", key)
	_row(words, o)

func _check(words: String, key: String) -> void:
	var c := CheckButton.new()
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = Settings.values[key]
	c.toggled.connect(func(on): Settings.set_value(key, on))
	_row(words, c)

func _build_settings() -> void:
	settings_page.add_theme_constant_override("separation", 8)
	settings_page.add_child(_label("设置", 30))
	var pct := func(v): return "%d%%" % roundi(v * 100)
	_section("声音")
	_slider("总音量", "master", 0.0, 1.0, 0.01, pct)
	_slider("音效", "sfx", 0.0, 1.0, 0.01, pct)
	_slider("环境声", "ambient", 0.0, 1.0, 0.01, pct)
	_section("画面")
	_slider("亮度", "brightness", 0.6, 1.5, 0.01, pct)
	_choice("显示模式", "window", Settings.WINDOW_MODES)
	_choice("画质", "quality", Settings.QUALITY)
	_check("垂直同步", "vsync")
	_choice("帧率上限", "fps", Settings.FPS_CAPS.map(func(f): return "不限" if f == 0 else str(f)))
	_section("操作")
	_slider("鼠标灵敏度", "sensitivity", 0.3, 2.5, 0.05, func(v): return "%.2f" % v)
	_slider("视野角度", "fov", 60.0, 100.0, 1.0, func(v): return "%d°" % roundi(v))
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	settings_page.add_child(gap)
	settings_page.add_child(_button("返回", func(): _page(false)))

func _page(settings: bool) -> void:
	main_page.visible = not settings
	settings_page.visible = settings
	if settings:
		# F11 可能在外面改过显示模式，打开时对齐
		for row in settings_page.get_children():
			for c in row.get_children():
				if c is OptionButton and c.has_meta("key"):
					c.selected = int(Settings.values[c.get_meta("key")])

func open() -> void:
	var bag:=get_tree().get_first_node_in_group("inventory_panel") as CanvasLayer
	if bag and bag.visible:return
	if visible or get_tree().paused:
		return
	prior_mouse = Input.mouse_mode
	_quit_armed = false
	quit_button.text = "退出游戏"
	_page(false)
	get_tree().paused = true
	preload("res://autoload/input_setup.gd").mouse(Input.MOUSE_MODE_VISIBLE)
	show()

func close() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = false
	preload("res://autoload/input_setup.gd").mouse(prior_mouse)

func _quit() -> void:
	if not _quit_armed:
		_quit_armed = true
		quit_button.text = "再按一次确认退出"
		return
	get_tree().quit()

func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE):
		return
	get_viewport().set_input_as_handled()
	if not visible:
		open()
	elif settings_page.visible:
		_page(false)
	else:
		close()
