extends RefCounted


## 物件响应角色和门，角色的扫掠检测不把它当作固定墙。
static func attach(item: Node3D, size: Vector3, center := Vector3.ZERO, weight := 1.0) -> RigidBody3D:
	var body := SlidingBody.new()
	var parent := item.get_parent()
	body.transform = item.transform
	body.collision_layer = 4
	body.collision_mask = 1
	body.mass = weight
	body.lock_rotation = true
	body.linear_damp = 6.0
	body.sleeping = true
	body.add_to_group("loose_props")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)
	parent.add_child(body)
	item.reparent(body, false)
	item.transform = Transform3D.IDENTITY
	return body


class SlidingBody extends RigidBody3D:
	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var v := state.linear_velocity
		var planar := Vector3(v.x, 0, v.z).limit_length(2.8)
		state.linear_velocity = Vector3(planar.x, clampf(v.y, -8, 0.15), planar.z)
