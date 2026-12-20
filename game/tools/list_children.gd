extends SceneTree
## 工具脚本：列出模型文件第一层子节点名字和位置（挑变体用）
func _init() -> void:
	for name in OS.get_cmdline_user_args():
		var n: Node = (load("res://assets/polyhaven/models/%s/%s_1k.gltf" % [name, name]) as PackedScene).instantiate()
		var line := name + ":"
		for c in n.get_children():
			line += " " + c.name + (str((c as Node3D).position.snapped(Vector3.ONE * 0.1)) if c is Node3D else "")
		print(line)
		n.free()
	quit()
