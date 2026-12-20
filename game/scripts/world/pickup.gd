extends CharacterBody3D
var brake:=StandardMaterial3D.new()
var reverse:=StandardMaterial3D.new()
var doors:Array[Node3D]=[]
var lights:Array[SpotLight3D]=[]
var wheels:Array[Node3D]=[]
var actor
var speed:=0.0
var steer:=0.0
var entering:=false
var elapsed:=0.0
var reach:=3.5
var chase:=Camera3D.new()
var meter:=preload("res://scripts/ui/speedometer.gd").new()
var crank:=AudioStreamPlayer3D.new()
var engine:=AudioStreamPlayer3D.new()
var shutter
var blocked:=false
var orbit:=0.0
var pitch:=0.308
var home_yaw:=0.0
var old_mask:int
func configure(hud):
	brake.albedo_color=Color("9a1414")
	reverse.albedo_color=Color("c8c6b9")
	for lens in [brake,reverse]:
		lens.emission_enabled=true
		lens.emission=lens.albedo_color
		lens.roughness=0.23
		lens.emission_energy_multiplier=0
	var batches=preload("res://scripts/world/mobile_mesh.gd")
	for hub in wheels:batches.combine(hub)
	for door in doors:batches.combine(door)
	batches.combine(self)
	shutter=get_parent().get_node("Shutter")
	hud.add_child(meter)
	add_child(chase)
	chase.top_level=true
	chase.near=0.06
	chase.fov=73
	for sound in [crank,engine]:
		sound.bus="SFX"
		add_child(sound)
		sound.position.x=-1.8
		sound.max_distance=50
		sound.unit_size=7.0
		sound.volume_db=-9
		var clip:=AudioStreamWAV.load_from_file("res://sounds/engine_"+("start" if sound==crank else "run")+".wav")
		if clip and sound==engine:
			clip.loop_end=roundi(clip.get_length()*clip.mix_rate)
			clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		sound.stream=clip
func get_prompt():
	return "E  驾驶  /  F-150"
func interact(p):
	if actor or p._busy:return
	actor=p
	p._busy=true
	p._focus=null
	p.velocity=Vector3.ZERO
	p.is_sprinting=false
	p.set_physics_process(false)
	old_mask=p.collision_mask
	p.collision_mask=0
	if p._hud:p._hud.set_prompt("")
	entering=true
	elapsed=0
	blocked=false
	reach=3.5
	orbit=0
	pitch=0.308
	home_yaw=global_rotation.y
	chase.global_transform=p.camera.global_transform
	chase.make_current()
	var side:=1 if to_local(p.global_position).z>=0 else -1
	var hinge:=doors[1 if side==1 else 0]
	var swing:=create_tween().set_trans(Tween.TRANS_SINE)
	swing.tween_property(hinge,"rotation:y",-side*0.83,0.39)
	swing.tween_interval(0.4)
	swing.tween_property(hinge,"rotation:y",0.0,0.31)
	var seat:=to_global(Vector3(-0.21,1.54,0.46))
	var view:=Transform3D(Basis(Vector3.UP,home_yaw+PI/2),seat)
	var tween:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(chase,"global_transform",Transform3D(view.basis,to_global(Vector3(0.01,1.68,side*1.43))),0.4)
	tween.tween_property(chase,"global_transform",view,0.39)
	await tween.finished
	for beam in lights:beam.visible=true
	crank.play()
	actor.global_position=global_position
	await get_tree().create_timer(0.38).timeout
	if not actor:return
	entering=false
	meter.show()
func _unhandled_input(e):
	if not actor or entering:return
	if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED and not ("--transitshots" in OS.get_cmdline_user_args() and e is InputEventMouseMotion):
		if e is InputEventMouseButton and e.pressed:preload("res://autoload/input_setup.gd").mouse(Input.MOUSE_MODE_CAPTURED)
		return
	if e is InputEventMouseMotion:
		orbit=wrapf(orbit-e.relative.x*actor.mouse_sensitivity,-PI,PI)
		pitch=clampf(pitch+e.relative.y*actor.mouse_sensitivity,-0.095,1.23)
		return
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_MIDDLE:
		orbit=0
		pitch=0.308
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_G and global_position.distance_to(shutter.global_position)<12:
		shutter.interact(actor)
	if e.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if absf(speed)<0.35:leave()
func leave():
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=CapsuleShape3D.new()
	q.shape.height=actor.standing_height
	q.shape.radius=actor.body_shape.shape.radius+0.04
	q.collision_mask=5
	for side in [1,-1]:
		for x in [-0.3,1.1,-1.6]:
			var p:=to_global(Vector3(x,0.14,side*1.66))
			if not preload("res://scripts/world/perimeter.gd").contains(Vector2(p.x,p.z)):continue
			q.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*actor.standing_height*0.5)
			if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():continue
			actor.global_position=p
			actor.collision_mask=old_mask
			actor.set_physics_process(true)
			actor._busy=false
			actor.camera.make_current()
			actor._set_pitch(0)
			actor=null
			speed=0
			meter.hide()
			for beam in lights:beam.visible=false
			brake.emission_energy_multiplier=0
			reverse.emission_energy_multiplier=0
			engine.stop()
			crank.stop()
			return
	blocked=true
func _physics_process(dt):
	if not actor or entering:return
	elapsed+=dt
	var input:=Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or "--drivetest" in OS.get_cmdline_user_args() or "--mobility" in OS.get_cmdline_user_args()
	var throttle:=Input.get_axis("move_back","move_forward") if input else 0.0
	var turn:=Input.get_axis("move_right","move_left") if input else 0.0
	var braking:=not input or Input.is_key_pressed(KEY_SPACE)
	brake.emission_energy_multiplier=4.0 if braking or throttle*speed<0 else 0.62
	reverse.emission_energy_multiplier=1.6 if speed< -0.1 else 0.0
	if braking or throttle*speed<0:
		speed=move_toward(speed,0,dt*10.0)
	else:
		speed=move_toward(speed,throttle*(21 if throttle>0 else 6),dt*(4.4 if throttle else 1.9))
	steer=move_toward(steer,turn,dt*3.6)
	var yaw:float=steer*speed*dt*0.19/(1+absf(speed)*0.075)
	var trial:=global_transform
	trial.basis=trial.basis.rotated(Vector3.UP,yaw)
	if yaw!=0 and not test_move(trial,Vector3.ZERO,null,0.001,true):global_transform=trial
	if speed:
		var hit_car:=move_and_collide(-global_basis.x*speed*dt)
		if hit_car:
			var obj=hit_car.get_collider()
			if obj and obj.has_method("knock_down") and absf(speed)>2.2:
				obj.knock_down(-global_basis.x*signf(speed))
				speed*=0.79
				move_and_collide(hit_car.get_remainder()*0.79)
			else:speed=0
	for w in wheels:
		w.rotation.y=steer*0.44 if w.position.x<0 else 0.0
		w.rotation.z+=speed*dt/0.385
	actor.global_position=global_position
	actor.global_rotation.y=global_rotation.y+PI/2
	if not engine.playing and elapsed>2.95:engine.play()
	var rpm:=absf(speed)
	engine.pitch_scale=lerpf(engine.pitch_scale,0.79+rpm*0.032+fmod(rpm,7)*0.068+absf(throttle)*0.16,dt*5)
	engine.volume_db=-13+absf(throttle)*4
	meter.speed=speed
	meter.hint="W/S 油门    A/D 转向    空格 刹车    中键 回正    E 下车"
	if global_position.distance_to(shutter.global_position)<12:meter.hint+="    G 卷帘门"
	if blocked:meter.hint="两侧空间不足，移动车辆后再下车"
	if absf(speed)>0.5:blocked=false
	meter.queue_redraw()
	home_yaw=lerp_angle(home_yaw,global_rotation.y,1-exp(-dt*7))
	var back:=Vector3.RIGHT.rotated(Vector3.UP,home_yaw+orbit)
	var target:=global_position+Vector3.UP*1.41
	var offset:=(back*cos(pitch)+Vector3.UP*sin(pitch))*8.08
	var ray:=PhysicsRayQueryParameters3D.create(target,target+offset,1,[get_rid(),$Tailgate.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	var limit:=target.distance_to(hit.position)-0.22 if hit else offset.length()
	reach=minf(reach+dt*5.5,maxf(0.5,limit))
	chase.global_position=target+offset.normalized()*reach
	chase.look_at(target-back*1.2)

