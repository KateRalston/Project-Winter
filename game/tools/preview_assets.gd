extends SceneTree
## 工具脚本：把几个模型排成一排（都不旋转），镜头从 +Z 往 -Z 看，用来确认模型正面朝哪边。
## 用法：godot --path . --write-movie out/f.png --fixed-fps 30 --quit-after 5 -s tools/preview_assets.gd -- 名字1 名字2 ...
const Assets := preload("res://scripts/world/asset_lib.gd")

func _init() -> void:
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	var names := OS.get_cmdline_user_args()
	var x := 0.0
	for n in names:
		var node := Assets.spawn(root, n, Vector3(x, 0, 0), 0.0, false, false)
		var lbl := Label3D.new()
		lbl.text = n
		lbl.pixel_size = 0.004
		lbl.position = Vector3(x, -0.2, 0.8)
		root.add_child(lbl)
		x += maxf(Assets.local_aabb(node).size.x, 0.6) + 0.5
	var cam := Camera3D.new()
	cam.position = Vector3(x * 0.5 - 0.5, 1.6, maxf(x * 0.7, 3.0))
	cam.rotation.x = -0.3
	root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.4, 0.45, 0.5)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
