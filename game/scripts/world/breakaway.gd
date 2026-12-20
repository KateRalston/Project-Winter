extends StaticBody3D
var fallen:=false
static func fit(root:Node3D):
	for child in root.get_children():
		if child is StaticBody3D:
			child.set_script(load("res://scripts/world/breakaway.gd"))
			for piece in root.get_children():
				if piece is MeshInstance3D:piece.reparent(child,false)
			child.add_to_group("breakaway")
			return
func knock_down(direction:Vector3):
	if fallen:return
	fallen=true
	collision_layer=0
	collision_mask=0
	var axis:=Vector3.UP.cross(direction).normalized()
	var initial:=global_basis
	var tw:=create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(func(angle:float):
		global_basis=initial.rotated(axis,angle)
		global_position.y=0.12*sin(angle),0.0,PI*0.5,0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(t:float):global_basis=initial.rotated(axis,PI/2-0.078*sin(t*PI)*(1-t)),0.0,1.0,0.31)
