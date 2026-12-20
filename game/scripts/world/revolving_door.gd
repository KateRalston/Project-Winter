extends Node3D
## 写字楼大门的旋转门：四扇门翼绕中轴转。
## 正常的：玩家走进转门范围、在走动，门就朝固定方向转（靠右通行，进门和出门都顺着转），玩家停下或离开以后慢慢停住。
## 卡死的（jammed）：门翼不动；朝 +X 那扇门翼玻璃碎了、底框掉了、上框弯下来，蹲下能从前右格钻到后右格。

var radius := 1.35
var height := 2.3
var jammed := false
var spin := 0.0
var rotor := Node3D.new()
var player: CharacterBody3D
const SPEED := 1.05


func build(mat: Callable, frame: String, is_jammed: bool, r := 1.35) -> void:
	jammed = is_jammed
	radius = r
	add_child(rotor)
	rotor.rotation.y = 0.0 if jammed else PI / 4
	_box(self, Vector3(0.12, height, 0.12), Vector3(0, height * 0.5, 0), mat.call(frame), true)
	for k in 4:
		var wing := AnimatableBody3D.new()
		wing.sync_to_physics = false
		wing.rotation.y = k * PI / 2
		rotor.add_child(wing)
		var broken := jammed and k == 0
		var r0 := 0.07
		var r1 := radius - 0.04
		var L := r1 - r0
		var cx := (r0 + r1) * 0.5
		_box(wing, Vector3(0.05, height - 0.04, 0.05), Vector3(r1 - 0.025, height * 0.5, 0), mat.call(frame))
		_box(wing, Vector3(0.05, height - 0.04, 0.05), Vector3(r0 + 0.025, height * 0.5, 0), mat.call(frame))
		if broken:
			# 上框被撞弯，玻璃只剩上角几块碎片，地上一片碎玻璃
			var top := _box(wing, Vector3(L, 0.07, 0.05), Vector3(cx, 1.66, 0), mat.call(frame))
			top.rotation.z = 0.24
			_box(wing, Vector3(L, 0.06, 0.05), Vector3(cx, height - 0.04, 0), mat.call(frame))
			_box(wing, Vector3(0.22, 0.4, 0.012), Vector3(r1 - 0.16, 2.0, 0), mat.call("of_glass")).rotation.z = 0.4
			_box(wing, Vector3(0.14, 0.3, 0.012), Vector3(r0 + 0.12, 2.05, 0), mat.call("of_glass")).rotation.z = -0.3
			_box(wing, Vector3(0.05, 0.22, 0.05), Vector3(r1 - 0.05, 0.11, 0.05), mat.call(frame)).rotation.x = 0.8
			for j in 14:
				var shard := _box(self, Vector3(0.04 + j % 3 * 0.04, 0.006, 0.03 + j % 2 * 0.05), Vector3(0.3 + (j * 7 % 10) * 0.09, 0.016, -0.35 + (j * 37 % 13) * 0.055), mat.call("of_glass"))
				shard.rotation.y = j * 1.3
			_shape(wing, Vector3(0.06, height, 0.06), Vector3(r1 - 0.025, height * 0.5, 0))
			_shape(wing, Vector3(0.06, height, 0.06), Vector3(r0 + 0.025, height * 0.5, 0))
			_shape(wing, Vector3(L, height - 1.58, 0.06), Vector3(cx, 1.58 + (height - 1.58) * 0.5, 0))
		else:
			_box(wing, Vector3(L, 0.08, 0.05), Vector3(cx, height - 0.04, 0), mat.call(frame))
			_box(wing, Vector3(L, 0.2, 0.05), Vector3(cx, 0.1, 0), mat.call(frame))
			_box(wing, Vector3(L - 0.06, height - 0.3, 0.014), Vector3(cx, 0.2 + (height - 0.3) * 0.5, 0), mat.call("of_glass"))
			_box(wing, Vector3(L - 0.12, 0.035, 0.08), Vector3(cx, 1.05, 0), mat.call(frame))
			# 门翼外沿的毛刷密封条
			_box(wing, Vector3(0.02, height - 0.1, 0.03), Vector3(r1 + 0.01, height * 0.5, 0), mat.call("appliance_dark"))
			_shape(wing, Vector3(L + 0.04, height, 0.06), Vector3(cx + 0.02, height * 0.5, 0))


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, round := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if round:
		var c := CylinderMesh.new()
		c.top_radius = size.x * 0.5
		c.bottom_radius = size.x * 0.5
		c.height = size.y
		mi.mesh = c
	else:
		var b := BoxMesh.new()
		b.size = size
		mi.mesh = b
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _shape(body: AnimatableBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = pos
	body.add_child(cs)


func _physics_process(dt: float) -> void:
	if jammed or player == null or not is_visible_in_tree():
		return
	var rel := player.global_position - global_position
	var target := 0.0
	if rel.y > -0.5 and rel.y < 2.0:
		rel.y = 0.0
		var hv := Vector2(player.velocity.x, player.velocity.z).length()
		if rel.length() < radius + 0.5 and hv > 0.3:
			target = SPEED
	spin = move_toward(spin, target, dt * (2.5 if target > spin else 0.8))
	if spin > 0.0:
		rotor.rotation.y = wrapf(rotor.rotation.y + spin * dt, -PI, PI)
