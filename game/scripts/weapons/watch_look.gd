extends Node3D
## 按 O 抬腕看表（空手、拿枪都能看），再按一次 O（或开枪、开镜、换枪、换弹）放下。
## 空手：一只独立的左臂从画面下方抬起来。
## 拿枪：左手从护木上松开，同一只手（换成这只独立左臂，交接时姿势完全一样）抬到面前看表；
##       枪改右手单手端着，稍微放低、往右偏；看表时不能开火和开镜。
## 抬起来时液晶背光自动点亮，屏幕下方显示“第几天 · 时段 · 天气”的一行小字。

const Rig = preload("res://scripts/weapons/arm_rig.gd")
const Watch = preload("res://scripts/weapons/wristwatch.gd")
const LCD = preload("res://scripts/weapons/watch_lcd.gd")
const Atmosphere = preload("res://scripts/world/atmosphere.gd")
const RAISE_TIME := 0.5
const RELAXED := [[0.55,0.7,0.45],[0.62,0.75,0.45],[0.68,0.78,0.48],[0.74,0.8,0.5],[0.25,0.3,0.15]]

var weapon
var arm = Rig.new()
var lcd := LCD.new()
var watch_free
var watch_gun
var want := false
var t := 0.0
var mode := 0
var _shown := false
var _time := 0.0
var _rest: Transform3D
var _caption := Label.new()
var reach_t := -1.0
var reach_done := Callable()

func start_reach(callback:Callable) -> void:
	if reach_t>=0.0 and not callback.is_valid():return
	want=false
	t=0.0
	weapon.cancel()
	weapon.held=false
	weapon.tap=false
	reach_t=0.0
	reach_done=callback

func _reach_step(dt:float) -> void:
	var hands=weapon.hands
	var armed:bool=weapon.selected==1
	reach_t+=dt
	if reach_t>=.52 or weapon.player._busy:
		var done:=reach_done
		reach_done=Callable()
		reach_t=-1.0
		arm.hide()
		hands.left_arm.show()
		watch_gun.show()
		_shown=false
		weapon.watch_w=0.0
		if done.is_valid() and not weapon.player._busy:done.call()
		return
	var extended:=smoothstep(.0,.19,reach_t)-smoothstep(.30,.52,reach_t)
	var grip:=smoothstep(.15,.29,reach_t)-smoothstep(.31,.49,reach_t)
	var fingers:=Vector3(.17,.15,-.975).normalized()
	var palm:=(Vector3.DOWN-fingers*fingers.dot(Vector3.DOWN)).normalized()
	var goal:=Transform3D(Basis(fingers.cross(palm),fingers,palm),Vector3(-13.0,-8.2,-46.0))
	var start:Transform3D=weapon.gun.transform*hands.transform*hands.left.transform if armed else Transform3D(goal.basis,Vector3(-18,-34,-9))
	arm.visible=true
	hands.left_arm.visible=not armed
	watch_gun.visible=not armed
	_caption.modulate.a=0.0
	_shown=true
	weapon.watch_w=.32*extended if armed else 0.0
	var framing:=tan(deg_to_rad(weapon.player.camera.fov*.5))/tan(deg_to_rad(27.0))
	weapon.mount.scale=Vector3(framing,framing,1.0)*.0031
	var pose:=start.interpolate_with(goal,extended)
	pose.origin+=Vector3(-3,-2,0)*sin(PI*extended)
	var bend:float=arm.pose_arm(hands.left_shoulder,pose,Vector3(-.8,-.9,.08),extended*.7)
	var open_pose:Array=hands.left_curl if armed else RELAXED
	var curls:Array=[]
	for i in 5:
		curls.append([])
		for j in 3:
			var relaxed:=lerpf(open_pose[i][j],.15 if i<4 else .24,extended)
			curls[i].append(lerpf(relaxed,.93 if i<4 else .42,grip))
	arm.target=curls
	arm.animate(dt,[],0.0)
	var jacket:ShaderMaterial=arm.mi.get_surface_override_material(0)
	jacket.set_shader_parameter("compress",clampf((bend-.04)*5.0,0.0,1.0))
	jacket.set_shader_parameter("snow",weapon.snow*.7)


func setup(w) -> void:
	weapon = w
	add_child(lcd)
	var hands = weapon.hands
	arm.build(-1.0, [Vector3(0.3,0.9,0.15),Vector3(0.15,0.95,0.12),Vector3(0.1,0.97,0.08)], hands.mats)
	var m: ShaderMaterial = hands.mats.jacket.duplicate()
	m.set_shader_parameter("elbow_v", arm.elbow_v)
	arm.mi.set_surface_override_material(0, m)
	arm.visible = false
	weapon.mount.add_child(arm)
	arm.target = RELAXED.duplicate(true)
	arm.snap_to_target()
	watch_free = Watch.new()
	watch_free.build(arm, lcd.get_texture())
	watch_gun = Watch.new()
	watch_gun.build(hands.left_arm, lcd.get_texture())
	# 看表的姿势（枪模坐标）：表在镜头前偏左下，前臂从左下横过来，手背朝脸。
	var y := Vector3(0.9, 0.12, -0.42).normalized()
	var toward := Vector3(0.05, 0.4, 1.0).normalized()
	var z := -(toward - y * toward.dot(y)).normalized()
	var b := Basis(y.cross(z), y, z)
	var screen := Vector3(-2.2, -4.4, -24.5)
	_rest = Transform3D(b, screen - b * (Watch.AT + Vector3(0, 0, -1.12)))
	_caption.add_theme_font_size_override("font_size", 17)
	_caption.add_theme_color_override("font_color", Color(0.93, 0.95, 0.97, 0.92))
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_caption.add_theme_constant_override("shadow_offset_x", 1)
	_caption.add_theme_constant_override("shadow_offset_y", 1)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.offset_top = -118
	_caption.offset_bottom = -92
	_caption.offset_left = -260
	_caption.offset_right = 260
	_caption.modulate.a = 0.0
	weapon.hud.add_child(_caption)


func toggle() -> void:
	if weapon.player._busy or weapon.player.drinking: return
	want = not want
	if want and t <= 0.0:
		mode = weapon.selected
		if mode == 1: weapon.cancel()
	weapon.sound.play("down", -15)


func _unhandled_input(e: InputEvent) -> void:
	if weapon.demo or weapon.player._busy or weapon.player.drinking or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_O:
		toggle()
	elif want and e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		want = false


func _process(dt: float) -> void:
	if not weapon or not weapon.player: return
	_time += dt
	if reach_t>=0.0:
		_reach_step(dt)
		return
	var hands = weapon.hands
	if weapon.player._busy or weapon.player.drinking:
		want = false
		t = 0.0
	if t > 0.0 and weapon.selected != mode:
		# 看表时换了武器：直接放下
		want = false
		t = 0.0
	if want and (weapon.reload_time >= 0 or weapon.inspect_time >= 0): want = false
	t = move_toward(t, 1.0 if want else 0.0, dt / RAISE_TIME)
	var e := smoothstep(0.0, 1.0, t)
	weapon.watch_w = e if mode == 1 else 0.0
	var day_light := smoothstep(-6.0, 6.0, Atmosphere.sun_elevation(Clock.hour()))
	var lit := t > 0.25
	lcd.refresh(Clock.hhmm(), Clock.day(), (int(_time * 2.0) % 2) == 0 or not lit, lit)
	# 背光不能太亮：夜里过曝会把数字吃掉。底色亮、数字黑，对比度靠液晶本身。
	var glow := lerpf(0.42, 0.18, day_light) * smoothstep(0.25, 0.5, t)
	watch_free.set_backlight(glow)
	watch_gun.set_backlight(0.0)
	_caption.modulate.a = smoothstep(0.65, 1.0, t)
	if _caption.modulate.a > 0.0:
		var w = weapon.weather
		_caption.text = "第 %d 天   ·   %s   ·   %s" % [Clock.day(), Clock.phase(), w.STATE_NAMES[w.state] if w else ""]
	if t <= 0.0:
		if _shown:
			_shown = false
			arm.visible = false
			hands.left_arm.visible = true
			watch_gun.visible = true
		return
	var framing := tan(deg_to_rad(weapon.player.camera.fov * 0.5)) / tan(deg_to_rad(27.0))
	weapon.mount.scale = Vector3(framing, framing, 1.0) * 0.0031
	# 起点：拿枪时是左手在护木上的位置（和枪上那只手完全重合），空手时在画面下方
	var start: Transform3D
	if mode == 1:
		start = weapon.gun.transform * hands.transform * hands.left.transform
	else:
		start = Transform3D(_rest.basis.rotated(Vector3.RIGHT, 0.9), _rest.origin + Vector3(-8.0, -30.0, 8.0))
	if not _shown:
		_shown = true
		arm.visible = true
		if mode == 1:
			hands.left_arm.visible = false
			watch_gun.visible = false
			for di in arm.cur.size():
				arm.cur[di] = (hands.left_arm.cur[di] as Array).duplicate()
				arm.vel[di] = [0.0, 0.0, 0.0]
		else:
			arm.target = RELAXED.duplicate(true)
			arm.snap_to_target()
	var goal := _rest
	# 手不是死的：很轻的呼吸起伏和手抖
	goal.origin += Vector3(sin(_time * 1.3) * 0.12, sin(_time * 0.9) * 0.16 + sin(_time * 2.7) * 0.04, 0.0)
	var pose := start.interpolate_with(goal, e)
	pose.origin += Vector3(-1.5, -3.5, 3.0) * sin(PI * e) * (1.0 if mode == 1 else 0.3)
	var shoulder: Vector3 = hands.left_shoulder.lerp(Vector3(-17.0, -21.0, 4.0), e)
	var pole: Vector3 = hands.left_pole.lerp(Vector3(-0.9, -0.45, 0.1), e).normalized()
	var bend: float = arm.pose_arm(shoulder, pose, pole, e * 0.8)
	if mode == 1 and e < 0.12:
		arm.target = hands.left_curl.duplicate(true)
	else:
		arm.target = RELAXED.duplicate(true)
	arm.animate(dt, [], 0.0)
	var m: ShaderMaterial = arm.mi.get_surface_override_material(0)
	m.set_shader_parameter("compress", clampf((bend - 0.04) * 5.0, 0.0, 1.0))
	m.set_shader_parameter("snow", weapon.snow * 0.7)
