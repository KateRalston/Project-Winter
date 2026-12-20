extends Node3D
## 可以开关的门。这个节点就是门轴（铰链），门板沿本地 +X 方向伸出去。
## 门锁着时，按 E 会让玩家播放钥匙开门动画（player.start_key_unlock）。
## 门总是往远离玩家的方向开。

const Sfx := preload("res://scripts/audio/sfx.gd")

var width := 0.9
var height := 2.08
var thickness := 0.05
var locked := false
var is_open := false
var busy := false
var open_angle := deg_to_rad(100.0)

var _body: AnimatableBody3D


func setup(w: float, h: float, mat: Material, knob_mat: Material, is_locked: bool) -> void:
	width = w
	height = h
	locked = is_locked
	_body = AnimatableBody3D.new()
	# 门轴节点转动时碰撞体要跟着走；开启同步时，父节点转动不会带动碰撞体，门开了却留下一堵看不见的墙
	_body.sync_to_physics = false
	add_child(_body)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, height, thickness)
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(width * 0.5, height * 0.5, 0)
	_body.add_child(mi)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = mesh.size
	shape.shape = box
	shape.position = mi.position
	_body.add_child(shape)
	# 门两面的把手
	for s in [-1, 1]:
		var knob := MeshInstance3D.new()
		var km := BoxMesh.new()
		km.size = Vector3(0.12, 0.035, 0.05)
		knob.mesh = km
		knob.material_override = knob_mat
		knob.position = Vector3(width - 0.1, 1.0, s * (thickness * 0.5 + 0.03))
		_body.add_child(knob)
		if locked:
			# 锁孔面板
			var plate := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.05, 0.08, 0.012)
			plate.mesh = pm
			plate.material_override = knob_mat
			plate.position = Vector3(width - 0.1, 1.12, s * (thickness * 0.5 + 0.006))
			_body.add_child(plate)


func get_prompt() -> String:
	if busy:
		return ""
	if locked:
		return "E  用钥匙开门"
	return "E  关门" if is_open else "E  开门"


func interact(player: Node) -> void:
	if busy:
		return
	if locked:
		player.start_key_unlock(self)
		return
	if is_open:
		close()
	else:
		open_away_from(player.global_position, false)


## 玩家在门的哪一面：+1 或 -1（以关门状态的本地 Z 为准）
func side_of(pos: Vector3) -> float:
	var local := global_transform.affine_inverse() * pos
	return 1.0 if local.z >= 0.0 else -1.0


## 锁孔的世界坐标（玩家那一面）
func get_lock_point(player_pos: Vector3) -> Vector3:
	var s := side_of(player_pos)
	return global_transform * Vector3(width - 0.1, 1.12, s * (thickness * 0.5 + 0.015))


## 门面朝玩家那一侧的法线
func get_normal(player_pos: Vector3) -> Vector3:
	return global_transform.basis.z.normalized() * side_of(player_pos)


## 开锁时玩家应该站的位置
func get_stand_point(player_pos: Vector3) -> Vector3:
	var s := side_of(player_pos)
	var p := global_transform * Vector3(width - 0.32, 0.0, s * 0.85)
	p.y = player_pos.y
	return p


## 推门时手按在门板上的位置
func get_push_point(player_pos: Vector3) -> Vector3:
	var s := side_of(player_pos)
	return global_transform * Vector3(width - 0.25, 1.15, s * (thickness * 0.5 + 0.01))


func open_away_from(pos: Vector3, heavy: bool) -> void:
	busy = true
	is_open = true
	Sfx.play_at(self,"door_open",global_transform*Vector3(width*.75,1.0,0),-9.0 if heavy else -11.0)
	var target := open_angle * side_of(pos)
	var tw := create_tween()
	if heavy:
		# 先顶开一条缝（有阻力），再顺势荡开
		tw.tween_property(self, "rotation:y", rotation.y + target * 0.07, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_property(self, "rotation:y", rotation.y + target, 1.0).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(self, "rotation:y", rotation.y + target, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.finished.connect(func() -> void: busy = false)


func close() -> void:
	busy = true
	is_open = false
	var tw := create_tween()
	tw.tween_property(self, "rotation:y", _closed_yaw, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.finished.connect(func() -> void:
		busy = false
		Sfx.play_at(self, "door_close", global_transform * Vector3(width * 0.8, 1.0, 0.0), -8.0))


var _closed_yaw := 0.0

func _ready() -> void:
	_closed_yaw = rotation.y
