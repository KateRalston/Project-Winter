extends CanvasLayer
## 开局的操作提示（十几秒后淡出）、屏幕中间的小准星，以及互动提示（如“E 用钥匙开门”）。

var _label: Label
var _prompt: Label
var _dot: ColorRect
var _time := 0.0


func _ready() -> void:
	add_to_group("hud")
	_label = Label.new()
	_label.text = "WASD 移动    Shift 冲刺    C 切换蹲下（冲刺中按 C 滑铲）    空格 跳跃    E 互动／拾取    Tab 背包    O 看表    F 手电    Esc 暂停与设置    F11 全屏"
	_label.position = Vector2(226, 20)
	_label.text += "\n1 空手   2 M14   左键开火   右键瞄准（随时可开）   R 换弹   B 切换射击模式   I 检视    M 地图"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(0.9, 0.92, 0.95, 0.9))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	add_child(_label)

	_dot = ColorRect.new()
	_dot.color = Color(1, 1, 1, 0.55)
	_dot.size = Vector2(4, 4)
	_dot.set_anchors_preset(Control.PRESET_CENTER)
	_dot.position = Vector2(-2, -2)
	# 鼠标锁定时光标停在屏幕正中间，正好压在准星上；准星不能拦截鼠标，否则转不了视角
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dot)

	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.size = Vector2(400, 30)
	_prompt.position = Vector2(-200, 40)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 0.95))
	_prompt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	add_child(_prompt)


func set_prompt(text: String) -> void:
	_prompt.text = text
	_dot.color.a = 0.9 if text != "" else 0.5


func _process(delta: float) -> void:
	_time += delta
	if _time > 12.0:
		_label.modulate.a = max(0.0, 1.0 - (_time - 12.0) / 2.0)
