extends SceneTree
## 工具脚本：打印每个 Poly Haven 模型的尺寸（包围盒）。用法：godot --headless --path . -s tools/measure_assets.gd

func _init() -> void:
	var dir := DirAccess.open("res://assets/polyhaven/models")
	for name in dir.get_directories():
		var path := "res://assets/polyhaven/models/%s/%s_1k.gltf" % [name, name]
		var ps: PackedScene = load(path)
		if ps == null:
			print(name, " LOAD FAIL")
			continue
		var n: Node3D = ps.instantiate()
		var box := _aabb(n, Transform3D.IDENTITY)
		var tris := _tris(n)
		print("%-34s size %s  min %s  tris %d" % [name, str(box.size.snapped(Vector3.ONE * 0.01)), str(box.position.snapped(Vector3.ONE * 0.01)), tris])
		n.free()
	quit()


func _aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		out = t * (n as MeshInstance3D).get_aabb()
		first = false
	for c in n.get_children():
		var b := _aabb(c, t)
		if b.size != Vector3.ZERO:
			out = b if first else out.merge(b)
			first = false
	return out


func _tris(n: Node) -> int:
	var c := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var m: Mesh = (n as MeshInstance3D).mesh
		for i in m.get_surface_count():
			var arr := m.surface_get_arrays(i)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			c += idx.size() / 3
	for ch in n.get_children():
		c += _tris(ch)
	return c
