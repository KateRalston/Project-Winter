extends Node
## 在运行时注册按键映射，省得在 project.godot 里手写序列化的按键事件。
## 想改键位就改这里。

static func testing()->bool:
	return not OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name()=="headless" or OS.get_environment("ICE_TEST")=="1"

static func mouse(mode:int):
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if testing() else mode

func _ready() -> void:
	if testing():mouse(Input.MOUSE_MODE_VISIBLE)
	_add("move_forward", [KEY_W])
	_add("move_back", [KEY_S])
	_add("move_left", [KEY_A])
	_add("move_right", [KEY_D])
	_add("jump", [KEY_SPACE])
	_add("sprint", [KEY_SHIFT])
	_add("crouch", [KEY_C])   # 按住 C 蹲下；冲刺中按 C 滑铲
	_add("toggle_mouse", [KEY_ESCAPE])
	_add("interact", [KEY_E])


func _add(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
