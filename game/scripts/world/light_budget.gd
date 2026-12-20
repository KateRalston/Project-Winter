extends Node
## 点光源影子预算：同一时间只让离镜头最近的几盏灯画影子。
## 别墅一层楼就有十几盏开影子的灯，每盏每帧要把周围的东西画 6 遍，站在家门口光影子就要画上千万个三角形。
## 做法：不开关 shadow_enabled（不碰着色器），只改 distance_fade_shadow——排不上号的灯把影子距离设成 0，
## 引擎就不再为它画影子；排上号的恢复原来的距离。每 0.2 秒排一次。

const KEEP := 4          ## 最多几盏灯同时画影子
const REACH := 24.0      ## 超过这个距离的灯不参与排队（反正影子早淡没了）

var lights: Array[Light3D] = []
var _orig := {}
var _t := 0.0

func collect(root: Node) -> void:
	for n in root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l is DirectionalLight3D or not l.shadow_enabled:
			continue
		if not (l is OmniLight3D or l is SpotLight3D):
			continue
		if not l.distance_fade_enabled:
			l.distance_fade_enabled = true
			l.distance_fade_begin = 48.0
			l.distance_fade_shadow = 26.0
			l.distance_fade_length = 10.0
		lights.append(l)
		_orig[l] = l.distance_fade_shadow

func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or lights.is_empty():
		return
	_t = 0.2
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var near: Array = []
	for l in lights:
		if not is_instance_valid(l):
			continue
		var d := l.global_position.distance_squared_to(at)
		if d < REACH * REACH and l.is_visible_in_tree():
			near.append([d, l])
		elif l.distance_fade_shadow != 0.0:
			l.distance_fade_shadow = 0.0
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in near.size():
		var l: Light3D = near[i][1]
		var want: float = _orig[l] if i < KEEP else 0.0
		if l.distance_fade_shadow != want:
			l.distance_fade_shadow = want
