extends Node
## 游戏设置：读写 user://settings.cfg，并把数值应用到声音、画面和玩家身上。
## 暂停界面（scripts/ui/pause_menu.gd）改值后调用 set_value()，这里负责生效和存盘。

const PATH := "user://settings.cfg"
const WINDOW_MODES := ["窗口", "无边框全屏", "独占全屏"]
const QUALITY := ["低", "中", "高"]
const FPS_CAPS := [0, 60, 120, 144]

var values := {
	"master": 0.8, "sfx": 1.0, "ambient": 0.8,
	"brightness": 1.0, "window": 0, "vsync": true, "fps": 0, "quality": 1,
	"sensitivity": 1.0, "fov": 75.0,
}
var player: Node = null          # main.gd 建好玩家后填进来
var _last_full := 1              # F11 从窗口切回的全屏方式

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["SFX", "Ambient"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in values:
			values[k] = cfg.get_value("game", k, values[k])
	if values.window > 0:
		_last_full = values.window
	apply_all()

func set_value(key: String, v) -> void:
	values[key] = v
	if key == "window" and v > 0:
		_last_full = v
	apply_all()
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("game", k, values[k])
	if not preload("res://autoload/input_setup.gd").testing():   # 自动测试不改玩家的存档
		cfg.save(PATH)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F11:
		set_value("window", 0 if values.window > 0 else _last_full)
		get_viewport().set_input_as_handled()

static func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))

func apply_all() -> void:
	AudioServer.set_bus_volume_db(0, _db(values.master))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), _db(values.sfx))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), _db(values.ambient))
	# 自动测试窗口一律保持窗口模式，免得全屏盖住屏幕
	var testing: bool = preload("res://autoload/input_setup.gd").testing()
	if DisplayServer.get_name() != "headless":
		var mode: int = [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][0 if testing else int(values.window)]
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[int(values.fps)]
	var vp := get_viewport()
	var q := int(values.quality)
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.scaling_3d_scale = [0.8, 1.0, 1.0][q]
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q == 0 else Viewport.SCALING_3D_MODE_BILINEAR
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][q], true)
	vp.positional_shadow_atlas_size = [2048, 4096, 8192][q]
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = we.environment
		if env == null:
			continue
		if not env.has_meta("base_brightness"):
			env.set_meta("base_brightness", env.adjustment_brightness)
			env.set_meta("base_ssao", env.ssao_enabled)
		env.adjustment_brightness = env.get_meta("base_brightness") * values.brightness
		env.ssao_enabled = env.get_meta("base_ssao") and q > 0
	if is_instance_valid(player):
		player.mouse_sensitivity = 0.0022 * values.sensitivity
		player.base_fov = values.fov
		player.sprint_fov = values.fov + 8.0
