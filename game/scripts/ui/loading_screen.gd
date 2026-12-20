extends CanvasLayer
## 进游戏时的加载画面：街区、写字楼、室内全部在这里一次建好，进去以后不再边走边建（那就是卡顿的来源）。

var bar := ColorRect.new()
var fill := ColorRect.new()
var status := Label.new()
var root := ColorRect.new()

func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS   # 地图打开会暂停整棵树，淡出不能跟着停
	root.color = Color(0.035, 0.04, 0.05)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var title := Label.new()
	title.text = "ALPS-SYNC  ·  CHICAGO"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.86, 0.88, 0.9))
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.position = Vector2(-220, -70)
	title.size = Vector2(440, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	bar.color = Color(0.16, 0.17, 0.19)
	bar.set_anchors_preset(Control.PRESET_CENTER)
	bar.position = Vector2(-260, 0)
	bar.size = Vector2(520, 6)
	root.add_child(bar)
	fill.color = Color(0.78, 0.84, 0.9)
	fill.size = Vector2(0, 6)
	bar.add_child(fill)
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Color(0.6, 0.63, 0.66))
	status.set_anchors_preset(Control.PRESET_CENTER)
	status.position = Vector2(-260, 18)
	status.size = Vector2(520, 24)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(status)

func set_progress(f: float, words: String) -> void:
	fill.size.x = 520.0 * clampf(f, 0.0, 1.0)
	status.text = words

## 等这一帧真的画到屏幕上（进度条才会动）
func show_frame() -> void:
	if DisplayServer.get_name()=="headless":
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw

func finish() -> void:
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.6)
	tw.tween_callback(queue_free)
