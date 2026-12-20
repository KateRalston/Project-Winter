extends Node
const Model := preload("res://scripts/weapons/m14_model.gd")
const Sound := preload("res://scripts/weapons/m14_audio.gd")
const Slots := preload("res://scripts/weapons/loadout.gd")
var player
var hud
var gun := Model.new()
var sound := Sound.new()
var slots := Slots.new()
var mount := Node3D.new()
var snow := 0.0
var damp := 0.0
var weather
var selected := 0
var ammo := 20
var automatic := false
var reticle:=preload("res://scripts/ui/reticle.gd").new()
var bloom:=0.0
var stance:=0.0
func _spread_slope()->float:
	var moving:=clampf(Vector2(player.velocity.x,player.velocity.z).length()/5.0,0,1)
	var ads:=smoothstep(0,1,aim)
	var cone:=lerpf(0.016,0.0012,ads)+moving*lerpf(0.015,0.005,ads)+bloom
	if not player.is_on_floor(): return cone+0.046
	return cone*lerpf(1.0,0.60,stance)
var aim := 0.0
var aimed := false
var raise := 0.0
var recoil := 0.0
var pitch_kick := 0.0
var impulse := 0.0
var reload_time := -1.0
var inspect_time := -1.0
var empty := false
var elapsed := 0.0
var cooldown := 0.0
var shot_age := 5.0
var sway := Vector2.ZERO
var rest := Vector3(0,-3.39,-0.95)
var indoor := false
var last_snow := -1.0
var last_damp := -1.0
var demo := false
var case_age := 1.0
var demo_aim := false
var demo_fire := false
var held := false
# 力量感：snap 是一瞬间往后砸的快弹簧，recoil 是慢一点的整体后坐，punch 是镜头被顶起来
var snap := 0.0
var snap_v := 0.0
var punch := Vector2.ZERO
var punch_v := Vector2.ZERO
var shot_roll := 0.0
var shot_yaw := 0.0
var smoke := CPUParticles3D.new()
var tap := false
var hands = preload("res://scripts/weapons/hands.gd").new()
var watch = preload("res://scripts/weapons/watch_look.gd").new()
var drink = preload("res://scripts/weapons/drink_view.gd").new()
var eat = preload("res://scripts/weapons/eat_view.gd").new()
var torch_on := false           ## 枪挂手电（F 键）
var torch := SpotLight3D.new()
var watch_w := 0.0              ## 拿枪看表的程度：枪改单手端、放低，不能开火开镜

func setup(actor, ui):
	player=actor
	hud=ui
	add_child(sound)
	player.camera.near=0.01
	player.camera.add_child(mount)
	mount.add_child(gun)
	hands.setup(gun)
	gun.add_child(hands)
	gun.visible=false
	weather=get_parent().get_node("Weather")
	hud.add_child(slots)
	hud.add_child(reticle)
	_build_smoke()
	_build_flash()
	slots.refresh(0,ammo,automatic)
	# 手电光：暖白（白里微微偏黄，约 4300K），比一般游戏的手电照得更宽更远，夜里好用。
	# 灯挂在镜头下（不受第一人称枪模的缩放影响），每帧对准枪挂手电的镜片和枪口方向。
	torch.light_color=Color(1.0,0.91,0.76)
	torch.light_energy=5.5
	torch.spot_range=52.0
	torch.spot_attenuation=0.85
	torch.spot_angle=36.0
	torch.spot_angle_attenuation=0.75
	torch.shadow_enabled=true
	torch.shadow_bias=0.06
	torch.light_volumetric_fog_energy=0.06
	torch.light_specular=0.45
	torch.visible=false
	player.camera.add_child(torch)
	watch.name="Watch"
	add_child(watch)
	watch.setup(self)
	mount.add_child(drink)
	drink.setup(self)
	mount.add_child(eat)
	eat.setup(self)

func select(slot: int):
	if selected==slot: return
	selected=slot
	held=false
	tap=false
	cancel()
	sound.play("up" if slot else "down")
	slots.refresh(selected,ammo,automatic)

func cancel():
	reload_time=-1
	inspect_time=-1
	gun.spare.visible=false
	gun.mag.visible=true
	gun.rounds.visible=true
	gun.mag.position=rest
	gun.mag.rotation=Vector3.ZERO

func _unhandled_input(e: InputEvent):
	if demo or player._busy or player.drinking or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED: return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1: select(0)
			KEY_2: select(1)
			KEY_R: reload()
			KEY_F:
				if selected:
					torch_on=not torch_on
					sound.play("switch",-8)
			KEY_B:
				if selected and reload_time<0:
					automatic=not automatic
					sound.play("switch")
					slots.refresh(selected,ammo,automatic)
			KEY_I:
				if selected and reload_time<0 and inspect_time<0:
					inspect_time=0
					sound.play("up")
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			select(1-selected)
		if e.button_index==MOUSE_BUTTON_LEFT:
			held=e.pressed
			tap=e.pressed
	if e is InputEventMouseMotion:
		sway=(sway+e.relative*0.00046).limit_length(0.065)

func reload():
	if not selected or reload_time>=0 or ammo==20 or player._busy or player.is_sprinting: return
	cancel()
	empty=ammo==0
	reload_time=0
	sound.play("down")

func fire():
	if ammo==0:
		if tap: sound.play("dry")
		return
	ammo-=1
	var cam:Camera3D=player.camera
	var offset:=Vector2.from_angle(randf()*TAU)*sqrt(randf())*_spread_slope()
	var dir:=(cam.global_basis*Vector3(offset.x,offset.y,-1)).normalized()
	bloom=minf(0.055,bloom+lerpf(0.011,0.005,aim))
	shot_age=0
	case_age=0
	cooldown=maxf(cooldown,-0.08)+0.092
	var steady := 1.0 - aim*0.35
	impulse+=(2.3 if automatic else 1.9) * steady
	snap_v+=11.0 * (1.0 - aim*0.4)
	punch_v+=Vector2(randf_range(0.75,0.95) * (1.15 if automatic else 1.0), randf_range(-0.3,0.3)) * steady
	shot_roll=randf_range(-1,1)
	shot_yaw=randf_range(-1,1)
	gun.flash.rotation.z=randf()*TAU
	var fs := randf_range(0.8,1.3)
	gun.flash.scale=Vector3(fs,fs,randf_range(0.7,1.4))
	sound.play(("room" if indoor else "open")+str(randi()%3),-6.5)
	sound.play("cycle",-11.0)
	hands.shot()
	player.kick(0.05,0.07)
	# 枪口上跳：一部分会自己回来，一部分留着要玩家压
	var rise := (0.011 if automatic else 0.0085) * (1.0 - aim*0.25)
	var applied := minf(rise, maxf(0, deg_to_rad(88.0)-player._pitch))
	player._set_pitch(player._pitch+applied)
	pitch_kick+=applied*0.7
	player.rotation.y+=randf_range(-0.0025,0.0035) * steady
	var rids: Array[RID] = [player.get_rid()]
	get_parent().get_node("Ballistics").shoot(cam.global_position,dir,rids)
	smoke.global_position=gun.flash.global_position
	smoke.global_basis=cam.global_basis
	smoke.restart()
	slots.refresh(selected,ammo,automatic)

func _reload_pose(dt: float) -> float:
	var prev := reload_time
	reload_time+=dt
	var t := reload_time
	var end := 2.075 if empty else 1.52
	# 解锁后加速抽离。新匣先对位，最后一段快速压入。
	var pull := pow(clampf((t-0.225)/0.32,0,1),1.55)
	var approach := 1.0-pow(1.0-clampf((t-0.635)/0.36,0,1),1.8)
	var seat := pow(clampf((t-1.058)/0.066,0,1),2.2)
	if prev<0.225 and t>=0.225:
		sound.play("pull",-5.5)
		snap_v+=4.0
		punch_v+=Vector2(-0.22,0.12)
	gun.mag.visible=t<0.55
	gun.rounds.visible=not empty
	gun.mag.position=rest+Vector3(7*pull*pull,-22*pull,6*pull)
	gun.mag.rotation.x=0.36*pull
	if prev<0.65 and t>=0.65: sound.play("up",-13)
	gun.spare.visible=t>=0.635
	gun.spare.position=rest+Vector3(7,-22,6)*(1-approach)+Vector3(0,-4.5,0.28)*(1-seat)
	gun.spare.rotation=Vector3(0.27,0.23,-0.27)*(1-approach)+Vector3(0.07,0,0)*(1-seat)
	if prev<1.124 and t>=1.124:
		sound.play("seat",-3.5)
		player.kick(0.08,0.09)
		snap_v-=6.0
		punch_v+=Vector2(0.5,-0.15)
		ammo=20
		slots.refresh(selected,ammo,automatic)
	if empty:
		if prev<1.45 and t>=1.45:
			sound.play("rack",-6)
			punch_v+=Vector2(-0.2,0.25)
		if prev<1.738 and t>=1.738:
			sound.play("slam",-4)
			snap_v+=7.0
			punch_v+=Vector2(0.35,0.05)
		gun.bolt.position.z=6.5*smoothstep(1.456,1.637,t)*(1.0-pow(clampf((t-1.68)/0.058,0,1),1.6))
	if t>=end: cancel()
	var lift := smoothstep(0,0.24,t)+0.062*sin(PI*smoothstep(0.18,0.34,t))
	return lift-smoothstep(end-0.31,end,t)

func _impact(t: float, rate: float) -> float:
	if t<0: return 0
	return 2.7*exp(-rate*t)*sin(rate*2.6*t)

func _process(dt: float):
	if not player: return
	elapsed+=dt
	if player._busy:
		pitch_kick=0.0
	elif pitch_kick>0.00001 and shot_age+dt>0.045:
		var recovery := pitch_kick*(1.0-exp(-minf(dt,shot_age+dt-0.045)*6.5))
		player._set_pitch(maxf(-deg_to_rad(88.0),player._pitch-recovery))
		pitch_kick-=recovery
	var locked: bool = Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or demo
	if not locked or player._busy or player.drinking:
		held=false
		tap=false
	if player._busy and (reload_time>=0 or inspect_time>=0): cancel()
	raise=move_toward(raise,1.0 if selected and not player._busy and not player.drinking else 0.0,dt*(4.0 if player.drinking else 3.5))
	var visible: bool = raise>0.0 and not player._busy
	gun.visible=visible
	
	if indoor:
		snow=move_toward(snow,0,dt/48.0)
		damp=move_toward(damp,1.0 if snow>0.01 else 0.0,dt*0.12)
	elif visible:
		snow=minf(1.0,snow+dt*lerpf(1.0/110.0,1.0/33.0,weather.storm))
		damp=move_toward(damp,0,dt/16.0)
	if visible and (absf(snow-last_snow)>0.001 or absf(damp-last_damp)>0.005 or (snow==0 and last_snow>0)):
		last_snow=snow
		last_damp=damp
		gun.update_snow(snow,damp)
		hands.update_snow(snow,damp)
	hud._dot.visible=not visible and not player._busy
	stance=move_toward(stance,float(player.is_crouching),dt*6)
	if shot_age>0.065: bloom=move_toward(bloom,0,dt*0.075)
	# 开镜随时可用：冲刺中按下会打断冲刺；跳跃、滑铲中照样开镜（不打断跳跃和滑铲）；检视、换弹会被开镜打断。
	var ready: bool = visible and selected==1 and locked and watch_w<=0.0 and not player.drinking
	var press: bool = demo_aim if demo else Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	player.aiming = ready and press
	if player.aiming and (reload_time>=0 or inspect_time>=0): cancel()
	var want: bool = ready and press and reload_time<0 and inspect_time<0
	if want!=aimed:
		aimed=want
		if visible: sound.play("up" if want else "down",-10)
	slots.visible=not player._busy
	reticle.visible=ready and not press and aim<0.15 and reload_time<0 and inspect_time<0
	if reticle.visible:
		reticle.radius=reticle.size.y*0.5*_spread_slope()/tan(deg_to_rad(player.camera.fov)*0.5)
		reticle.queue_redraw()
	aim=move_toward(aim,1.0 if want else 0.0,dt*4.6)
	var ads := smoothstep(0,1,aim)
	player.camera.fov=lerpf(player.camera.fov,54.0,ads)
	shot_age+=dt
	case_age+=dt
	cooldown=maxf(0.0,cooldown) - dt if cooldown>0 else 0.0
	if ready and not player.is_sprinting and raise>0.95 and reload_time<0 and inspect_time<0 and cooldown<=0 and (tap or (automatic and (held or demo_fire))):
		fire()
	tap=false
	gun.shell.visible=case_age>=0.023 and case_age<0.27
	if gun.shell.visible:
		var t := case_age-0.023
		gun.shell.position=Vector3(3+221*t,2+101*t-480*t*t,1+47*t)
		gun.shell.rotation=Vector3(18*t,35*t,12*t)
	gun.flash.visible=shot_age<0.042
	gun.blast.light_energy=0.36*(1-smoothstep(0,0.069,shot_age))
	gun.bolt.position.z=6.5*(smoothstep(0,0.035,shot_age)-smoothstep(0.04,0.088,shot_age))
	var roll := _reload_pose(dt) if reload_time>=0 else 0.0
	var check := 0.0
	if inspect_time>=0:
		inspect_time+=dt
		check=smoothstep(0,0.54,inspect_time)-smoothstep(2.05,2.55,inspect_time)
		if inspect_time>=2.55: inspect_time=-1
	var steps := maxi(1,ceili(dt*120))
	for i in steps:
		impulse-=(recoil*340+impulse*29)*dt/steps
		recoil+=impulse*dt/steps
		snap_v-=(snap*1900+snap_v*62)*dt/steps
		snap+=snap_v*dt/steps
		punch_v-=(punch*900+punch_v*48)*dt/steps
		punch+=punch_v*dt/steps
	player.view_punch=punch
	sway*=exp(-dt*11)
	torch.visible=false
	# 空手喝水 / 吃东西时枪不显示也要先定好挂点缩放，否则手和食物按 1:1 放大到远处
	mount.scale=Vector3.ONE*tan(deg_to_rad(player.camera.fov*0.5))/tan(deg_to_rad(27.0))*0.0031
	mount.scale.z=0.0031
	if not visible: return
	var sprint: float = clampf((Vector2(player.velocity.x,player.velocity.z).length()-4.6)/3,0,1)*(1-roll)*(1-check)*(1-player.slide_w)*(1-ads)
	var motion: float = player._bob_weight
	var phase: float = player._step_phase
	var low := 1-smoothstep(0,1,raise)
	var pos := Vector3(6,-8,-33).lerp(Vector3(0,-4.35,-27),ads)
	var rot := Vector3(0.045,0.07,-0.03-stance*0.19).lerp(Vector3.ZERO,ads)
	pos+=Vector3(sin(phase/2)*motion*0.64,sin(elapsed*1.9)*0.13+sin(phase)*motion*0.53,0)*(1-ads*0.95)
	rot+=Vector3(sway.y,sway.x,-sway.x*0.8)*(1-ads*0.94)
	# 奔跑（用户要求）：手肘往里收、贴着身体跑。枪收近贴身、往下压，枪口朝前下方，略向内侧倾；肘部朝下朝内（hands.tuck）。
	pos+=Vector3(0.5,-1.5,5.0)*sprint+Vector3(2,-26,4)*low
	# 滑铲：枪略压低、向内侧倾（开镜时不倾）。
	var sl: float = player.slide_w*(1-ads)
	pos+=Vector3(-1,-1.5,2)*sl
	rot+=Vector3(0,0.05,0.2)*sl
	rot+=Vector3(-0.2,0.2,0.32)*sprint+Vector3(-0.55,0.2,0.08)*low
	pos=pos.lerp(Vector3(4.5,-3.0,-38),roll).lerp(Vector3(3,-5,-40),check)
	# 看表：左手离开护木，右手单手端枪，枪口压低、往右偏一点
	pos+=Vector3(4.0,-6.5,4.0)*watch_w
	rot+=Vector3(-0.24,-0.32,-0.22)*watch_w
	rot=rot.lerp(Vector3(0.045,0.48,-0.42),roll).lerp(Vector3(0.12,0.95,0.23*sin(inspect_time*2.4)),check)
	var framing := tan(deg_to_rad(player.camera.fov*0.5))/tan(deg_to_rad(27.0))
	mount.scale=Vector3(framing,framing,1.0)*0.0031
	if reload_time>=0:
		if empty:
			var cant:=smoothstep(1.198,1.409,reload_time)-smoothstep(1.74,1.956,reload_time)
			# 以右掌握把接触点为支点，枪身向左送出，腕部不随机匣画弧。
			var pivot:=Vector3(1.75,-6.2,12.7)
			var anchor:=pos+Basis.from_euler(rot)*pivot
			var pull_back:=smoothstep(1.456,1.637,reload_time)-smoothstep(1.68,1.83,reload_time)
			rot+=Vector3(0.064,-0.021,2.04)*cant
			rot.x+=0.043*pull_back
			pos=anchor-Basis.from_euler(rot)*pivot+Vector3(-8.5,0.26,-8.85)*cant+Vector3(0.25,-0.86,1.58)*pull_back
		var brace := smoothstep(0.31,0.86,reload_time)-smoothstep(0.86,1.15,reload_time)
		pos+=Vector3(-0.85,-1.12,1.32)*brace
		rot+=Vector3(-0.021,0.017,0.026)*brace
		var tug := _impact(reload_time-0.24,14)
		var hit := _impact(reload_time-1.124,18)
		var slam := _impact(reload_time-1.738,21) if empty else 0.0
		pos+=Vector3(-0.48,-1.49,0.91)*tug+Vector3(0.52,1.68,-0.56)*hit+Vector3(0,-0.31,-1.44)*slam
		rot+=Vector3(-0.029,0.014,0.038)*tug+Vector3(0.026,-0.014,-0.042)*hit+Vector3(-0.019,0.012,0.024)*slam
	var hold := 1.0-ads*0.4
	pos=_keep_in_reach(pos,rot,roll)
	gun.position=pos+Vector3(recoil*shot_yaw*20, recoil*6-snap*10, recoil*150+snap*95)*hold
	gun.rotation=rot+Vector3(recoil*1.5+snap*0.12, recoil*shot_yaw*0.25, recoil*0.16+recoil*shot_roll*0.9)
	hands.tuck=sprint
	hands.update(reload_time,empty)
	var lit:=torch_on and selected==1
	gun.torch_lens.emission_energy_multiplier=7.0 if lit else 0.0
	torch.visible=lit
	if lit:
		var g:=gun.global_transform
		var dir:=-g.basis.z.normalized()
		torch.global_transform=Transform3D(Basis.looking_at(dir,Vector3.UP),g*Vector3(Model.TORCH.x,Model.TORCH.y,-40.3))



## 枪不能离开手：算出这一帧枪的位置后，检查右手握把（换弹时左手不算）离肩膀有没有超过手臂长度，
## 超过就把枪往肩膀方向拉回来。检视、换弹、奔跑任何姿势都不会出现枪飞出手的情况。
func _keep_in_reach(pos: Vector3, rot: Vector3, roll: float) -> Vector3:
	var reach := 48.5
	for it in 3:
		var xf := Transform3D(Basis.from_euler(rot),pos)
		var pairs := [[hands.right_shoulder,hands.right_grip.origin]]
		if roll<=0.0: pairs.append([hands.left_shoulder,hands.left_grip.origin])
		for pr in pairs:
			var sh: Vector3 = pr[0]
			var h: Vector3 = xf*(pr[1] as Vector3)
			var d := sh.distance_to(h)
			if d>reach: pos+=(sh-h).normalized()*(d-reach)
	return pos


## 枪口烟：每枪一小团，留在世界里慢慢散开飘走
func _build_smoke():
	smoke.top_level=true
	smoke.one_shot=true
	smoke.emitting=false
	smoke.local_coords=false
	smoke.amount=10
	smoke.lifetime=1.4
	smoke.explosiveness=0.85
	var q := QuadMesh.new()
	q.size=Vector2.ONE*0.07
	var m := StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo=true
	m.albedo_color=Color(0.8,0.8,0.8,0.22)
	m.albedo_texture=preload("res://scripts/weapons/ballistics.gd").soft_texture()
	q.material=m
	smoke.mesh=q
	smoke.direction=Vector3(0,0.3,-1)
	smoke.spread=18.0
	smoke.initial_velocity_min=0.4
	smoke.initial_velocity_max=1.2
	smoke.gravity=Vector3(0,0.35,0)
	smoke.damping_min=1.5
	smoke.damping_max=2.5
	var c := Curve.new()
	c.add_point(Vector2(0,0.6))
	c.add_point(Vector2(1,3.5))
	smoke.scale_amount_curve=c
	var g := Gradient.new()
	g.set_color(0,Color(1,1,1,1))
	g.set_color(1,Color(1,1,1,0))
	smoke.color_ramp=g
	get_parent().add_child(smoke)


## 枪口火焰：换掉原来硬边的几何体，改成加色混合的软光片——
func _build_flash():
	for c in gun.flash.get_children():
		if c is MeshInstance3D: c.visible=false
	gun.blast.light_volumetric_fog_energy=0
	gun.blast.light_cull_mask=2
	gun.blast.omni_range=0.65
