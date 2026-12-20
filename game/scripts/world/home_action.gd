extends StaticBody3D
var bed:=false
var indoor_coat:=false
var weapon
var weather
var cloth:Material
func build(v,pos:Vector3,size:Vector3,sleeping:bool):
	bed=sleeping
	name="Rest" if bed else "Coats"
	position=pos
	v.add_child(self)
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	add_child(shape)
func get_prompt():
	if bed:return "E  上床休息"
	return "E  穿上防寒外套" if indoor_coat else "E  拍掉积雪 · 换上室内衣物"
func interact(p):
	if not weapon or p._busy:return
	p._busy=true
	p._focus=null
	p.velocity=Vector3.ZERO
	p.set_physics_process(false)
	p.set_process(false)
	var hud=get_tree().get_first_node_in_group("hud")
	hud.set_prompt("")
	var hours:=0
	if bed:
		# 上床前先选睡多久
		var picker=preload("res://scripts/ui/sleep_picker.gd").new()
		hud.add_child(picker)
		hours=await picker.chosen
		if hours<=0:
			p.set_process(true)
			p.set_physics_process(true)
			p._busy=false
			return
	var before:Transform3D=p.camera.global_transform
	var tween:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if bed:
		var pillow:=global_position+Vector3(0,0.55,-0.62)
		var pose:=Transform3D(Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,0.31)*Basis(Vector3.BACK,0.14),pillow)
		tween.tween_property(p.camera,"global_transform",pose,1.05)
		var fade:=ColorRect.new()
		hud.add_child(fade)
		fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fade.color=Color(0,0,0,0)
		var label:=Label.new()
		label.text="休息中     ·     %d 小时"%hours
		fade.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		label.modulate.a=0
		tween.tween_property(fade,"color:a",1.0,0.72)
		tween.tween_property(label,"modulate:a",1.0,0.33)
		tween.tween_interval(0.9)
		tween.tween_callback(func():
			# 睡满 7 小时完全恢复，睡得少只恢复一部分
			p.fatigue=maxf(0.0,p.fatigue-hours/7.0)
			Clock.advance(hours)
			weapon.snow=0
			weapon.damp=0
			label.text="休息完毕     ·     第 %d 天  %s  %s"%[Clock.day(),Clock.hhmm(),Clock.phase()])
		tween.tween_interval(0.65)
		tween.tween_property(fade,"modulate:a",0.0,0.65)
		tween.tween_callback(fade.queue_free)
	else:
		tween.tween_property(p.camera,"global_transform",before.rotated_local(Vector3.RIGHT,-0.26),0.36)
		tween.tween_callback(func():
			indoor_coat=not indoor_coat
			weapon.snow=0
			weapon.damp=0
			var dark:=Color("232937")
			var green:=Color("525338")
			cloth.albedo_color=dark if indoor_coat else green
			for arm in [weapon.hands.left_arm,weapon.hands.right_arm]:
				arm.mi.get_surface_override_material(0).set_shader_parameter("albedo",green if indoor_coat else dark))
		tween.tween_interval(0.28)
	tween.tween_property(p.camera,"global_transform",before,0.72 if bed else 0.3)
	await tween.finished
	p.set_process(true)
	p.set_physics_process(true)
	p._busy=false
