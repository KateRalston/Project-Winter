extends CharacterBody3D
## 第一人称玩家：移动、视角，以及程序化镜头动作。
## 镜头动作包括：走路时的起伏和左右摆动、冲刺时视野变宽、侧移时镜头微倾、
## 落地时下沉再回弹（阻尼弹簧），以及站着不动时的呼吸起伏。
## 设计要求：机动性高、跑得快，动作要有力量感，不能又慢又拖。

@export_group("移动")
@export var walk_speed := 4.6
@export var sprint_speed := 7.6
@export var acceleration := 11.0     ## 起步时速度追上目标的快慢
@export var deceleration := 13.0     ## 松开按键后停下的快慢
@export var air_control := 2.5       ## 空中改变方向的能力
@export var jump_velocity := 4.6
@export var mouse_sensitivity := 0.0022

@export_group("镜头动作")
@export var step_length := 1.9          ## 每一步的距离（米），决定起伏节奏
@export var bob_amplitude := 0.042      ## 走路时上下起伏的幅度
@export var sprint_bob_multiplier := 1.55
@export var base_fov := 75.0
@export var sprint_fov := 83.0
@export var strafe_tilt_deg := 1.4
@export var land_dip_strength := 0.05   ## 落地下沉的力度
@export var dip_stiffness := 140.0      ## 弹簧硬度：越大回弹越快
@export var dip_damping := 13.0         ## 弹簧阻尼：越大回弹越不晃

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
@export var crouch_speed := 2.1
@export var crouch_drop := 0.54
@onready var body_shape: CollisionShape3D = $Collision
@onready var standing_height: float = body_shape.shape.height
@onready var eye_height := head.position.y
var clearance := PhysicsShapeQueryParameters3D.new()
var is_crouching := false
var crouch_latched := false
var drinking := false
var is_sprinting := false
## 武器每帧写入：玩家正按着瞄准。瞄准会打断冲刺（降回走路速度）；跳跃、滑铲中照样能开镜。
var aiming := false

@export_group("滑铲")
@export var slide_speed := 9.8        ## 滑铲起步速度
@export var slide_friction := 1.1     ## 速度衰减（越大滑得越短）
@export var slide_time := 1.1         ## 最长滑行时间
@export var slide_jump_boost := 1.12  ## 滑铲中起跳时水平速度再乘这么多
var is_sliding := false
var slide_w := 0.0                    ## 平滑后的滑铲程度 0~1，给镜头和枪用
var _slide_t := 0.0
var _slide_dir := Vector3.ZERO

var _pitch := 0.0
var _input_dir := Vector2.ZERO
var _was_on_floor := true
var _fall_speed := 0.0
var _step_phase := 0.0
var footsteps: Node              ## 脚步声（footsteps.gd），按脚下材质换声音
var _bob_weight := 0.0
var _dip := 0.0
var _dip_vel := 0.0
var _time := 0.0

# 互动和开锁动画
const Sfx := preload("res://scripts/audio/sfx.gd")
@export var interact_distance := 2.3
var fatigue:=0.0
var satiety:=0.85
var hydration:=0.85
var inventory_ui:Node
var _loot_focus:Dictionary={}
var _loot_delay:=0.0
var _loot_notice:=0.0
var _loot_message:=""
var _busy := false              ## 播放动画时锁住移动和视角
var _shake := 0.0
var view_punch := Vector2.ZERO   ## 武器写入：x 抬头，y 偏航（弧度）
var _focus: Node = null         ## 准星对着的可互动物体
var _hand: Node3D
var _hud: Node


var _push_query := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	collision_layer = 2
	footsteps = preload("res://scripts/player/footsteps.gd").new()
	footsteps.name = "Footsteps"
	add_child(footsteps)
	footsteps.setup(self)
	body_shape.shape = body_shape.shape.duplicate()
	# 只检查站起时头顶扫过的空间，避免地面干扰。
	var crown := CapsuleShape3D.new()
	crown.radius = body_shape.shape.radius
	crown.height = crouch_drop + 2 * crown.radius
	clearance.shape = crown
	clearance.exclude = [get_rid()]
	var reach := CapsuleShape3D.new()
	reach.radius = 0.46
	reach.height = 1.72
	_push_query.shape = reach
	_push_query.collision_mask = 4
	# 带调试参数（录屏/自检）启动时不锁鼠标，免得自检窗口把你的鼠标锁住；正常进游戏照常锁。
	if OS.get_cmdline_user_args().is_empty():
		preload("res://autoload/input_setup.gd").mouse(Input.MOUSE_MODE_CAPTURED)
	floor_snap_length = 0.45      # 下楼梯时贴住斜坡，不会一步一跳
	_build_hand()


func _unhandled_input(event: InputEvent) -> void:
	if _busy:
		return
	if event.is_action_pressed("interact"):
		if drinking:
			get_viewport().set_input_as_handled()
			return
		if is_instance_valid(inventory_ui):
			var target:Dictionary=inventory_ui.loot_world.aim(self)
			if not target.is_empty():
				if inventory_ui.loot_world.take(target,inventory_ui.bag):
					_loot_message="已拾取 "+target.item.label
					loot_reach()
				else:_loot_message="背包没有足够的空格，或已超过负重"
				_loot_notice=1.25
				get_viewport().set_input_as_handled()
				return
		if is_instance_valid(_focus):
			_focus.interact(self)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, deg_to_rad(-88.0), deg_to_rad(88.0))
		head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		preload("res://autoload/input_setup.gd").mouse(Input.MOUSE_MODE_CAPTURED)


func _update_stance(delta: float) -> void:
	var low := crouch_latched or is_sliding
	if not low and body_shape.shape.height < standing_height:
		clearance.collision_mask = collision_mask
		clearance.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (standing_height - clearance.shape.height * 0.5))
		low = not get_world_3d().direct_space_state.intersect_shape(clearance, 1).is_empty()
		if low:crouch_latched=true
	is_crouching = low
	var height := move_toward(body_shape.shape.height, standing_height - (crouch_drop if low else 0.0), delta * (6.0 if is_sliding else 2.7))
	if height != body_shape.shape.height:
		body_shape.shape.height = height
		body_shape.position.y = height * 0.5
		head.position.y = eye_height - (standing_height - height)
		_push_query.shape.height = height - 0.08


func _physics_process(delta: float) -> void:
	var jump_pressed:=Input.is_action_just_pressed("jump")
	var stand_pressed:=not _busy and not is_sliding and (is_crouching or crouch_latched) and (jump_pressed or Input.is_action_just_pressed("sprint"))
	# 冲刺中按 C：滑铲（沿当前方向猛冲一段再减速，身体压低）。
	if not _busy and Input.is_action_just_pressed("crouch"):
		if is_sliding:
			is_sliding=false
			crouch_latched=false
		elif not is_crouching and is_sprinting and is_on_floor():
			crouch_latched=true
			is_sliding=true
			_slide_t=0.0
			var hv:=Vector3(velocity.x,0.0,velocity.z)
			_slide_dir=hv.normalized() if hv.length()>0.5 else -transform.basis.z
			_dip_vel-=0.35
		else:
			crouch_latched=not is_crouching
	if not _busy:
		if stand_pressed:crouch_latched=false
		_update_stance(delta)
	var on_floor := is_on_floor()
	if not on_floor:
		velocity.y -= gravity * delta

	if jump_pressed and not stand_pressed and on_floor and not _busy:
		velocity.y = jump_velocity
		on_floor = false   # 起跳这一帧就按空中算，不被地面减速（尤其滑铲时目标是蹲行速度）
		if is_sliding:
			# 滑铲跳：站起来起跳，并把滑铲的冲量再推快一点（不会因为蹲着而掉速）
			var hv := Vector3(velocity.x, 0.0, velocity.z)
			var boost := maxf(hv.length(), sprint_speed) * slide_jump_boost
			var along := hv.normalized() if hv.length() > 0.5 else _slide_dir
			velocity.x = along.x * boost
			velocity.z = along.z * boost
			crouch_latched = false
			is_sliding = false

	_input_dir = Vector2.ZERO if _busy else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := transform.basis * Vector3(_input_dir.x, 0.0, _input_dir.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	# 只有往前走时才能冲刺
	is_sprinting = not is_crouching and not aiming and not is_sliding and Input.is_action_pressed("sprint") and _input_dir.y < -0.1
	if is_sprinting and _input_dir.length()>0.1:fatigue=minf(1, fatigue+delta/900.0)
	var target := dir * (sprint_speed*(1.0-0.13*fatigue)*lerpf(.88,1.0,smoothstep(0.0,.3,minf(satiety,hydration))) if is_sprinting else (crouch_speed if is_crouching else walk_speed))
	if is_sliding:
		_slide_t += delta
		var sp := slide_speed * exp(-slide_friction * _slide_t)
		target = _slide_dir * sp
		if _slide_t > slide_time or sp < walk_speed * 0.8 or not on_floor or _busy:
			is_sliding = false
			crouch_latched = false   # 滑完直接站起来（头顶有东西挡着时 _update_stance 会自动保持蹲姿）
	slide_w = move_toward(slide_w, 1.0 if is_sliding else 0.0, delta * 7.0)
	if OS.get_environment("MOVE_DEBUG") != "" and Engine.get_physics_frames() % 6 == 0:
		print("spd ", snappedf(Vector2(velocity.x, velocity.z).length(), 0.1), " y ", snappedf(global_position.y, 0.01), " sprint ", is_sprinting, " slide ", is_sliding, " aim ", aiming, " h ", snappedf(body_shape.shape.height, 0.01))

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if dir != Vector3.ZERO else deceleration
	if is_sliding:
		rate = 30.0
	if not on_floor:
		rate = air_control
	if not on_floor:
		# 空中保持惯性：方向可以慢慢拐，但速度不会被拉低到走路速度（只有很小的空气阻力）
		var keep := maxf(horizontal.length() * (1.0 - 0.04 * delta), target.length())
		horizontal = horizontal.lerp(target, 1.0 - exp(-rate * delta))
		if horizontal.length() > 0.01:
			horizontal = horizontal.normalized() * minf(keep, maxf(horizontal.length(), keep))
	else:
		horizontal = horizontal.lerp(target, 1.0 - exp(-rate * delta))
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	_fall_speed = -velocity.y
	if horizontal.length_squared() > 0.09:
		_nudge_props(horizontal)
	move_and_slide()

	# 刚落地：根据下落速度给镜头一个向下的冲量
	if is_on_floor() and not _was_on_floor:
		_dip_vel -= clampf(_fall_speed, 0.0, 14.0) * land_dip_strength * 8.0
		if _fall_speed > 2.5 and visible:
			footsteps.land(clampf((_fall_speed - 2.5) / 6.0, 0.0, 1.0))
	_was_on_floor = is_on_floor()
	_loot_notice=maxf(0.0,_loot_notice-delta)
	_loot_delay=maxf(0.0,_loot_delay-delta)
	if is_instance_valid(inventory_ui):
		satiety=maxf(0.0,satiety-delta/9000.0)
		hydration=maxf(0.0,hydration-delta/5400.0)
	_update_focus()


func _process(delta: float) -> void:
	_time += delta
	var speed := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor()

	# 走路起伏：相位随走过的距离推进，所以跑得越快步子越密
	if grounded:
		var before := _step_phase
		_step_phase += TAU * speed / step_length * delta
		# 镜头起伏落到最低点 = 脚落地：放一声脚步
		if speed > 0.6 and not is_sliding and not _busy and floorf((_step_phase - PI * 1.5) / TAU) != floorf((before - PI * 1.5) / TAU):
			footsteps.step(0.15 if is_crouching else (1.0 if is_sprinting else 0.6))
	var weight_target := 0.0
	if grounded:
		weight_target = clampf(speed / walk_speed, 0.0, 1.0)
		if is_sliding:
			weight_target = 0.0
		elif is_crouching:
			weight_target *= 0.52
		elif is_sprinting:
			weight_target *= sprint_bob_multiplier
	_bob_weight = lerpf(_bob_weight, weight_target, 1.0 - exp(-9.0 * delta))

	var bob_y := sin(_step_phase) * bob_amplitude * _bob_weight
	var bob_x := sin(_step_phase * 0.5) * bob_amplitude * 0.7 * _bob_weight
	var breathe := sin(_time * 1.7) * 0.005 * (1.0 - clampf(_bob_weight, 0.0, 1.0))

	# 长帧拆成短步，避免掉帧时落地弹簧发散。
	var steps := maxi(1, ceili(delta * 60.0))
	var dt := delta / steps
	for i in steps:
		_dip_vel += (-dip_stiffness * _dip - dip_damping * _dip_vel) * dt
		_dip += _dip_vel * dt

	camera.position = Vector3(bob_x, bob_y + breathe + _dip, 0.0)

	# 侧移时镜头微倾；落地时镜头轻轻点一下头
	var tilt_target := -_input_dir.x * deg_to_rad(strafe_tilt_deg) + slide_w * deg_to_rad(4.0)
	camera.rotation.z = lerpf(camera.rotation.z, tilt_target, 1.0 - exp(-8.0 * delta))
	camera.rotation.x = _dip * 1.2
	# 动作冲击带来的轻微抖动
	if _shake > 0.0:
		camera.rotation.x += randf_range(-1.0, 1.0) * _shake * 0.012
		camera.rotation.y = randf_range(-1.0, 1.0) * _shake * 0.012
		_shake = move_toward(_shake, 0.0, delta * 5.0)
	else:
		camera.rotation.y = 0.0
	# 开枪时的镜头冲击（枪挂在镜头上，会跟着一起被顶起来）
	camera.rotation.x += view_punch.x
	camera.rotation.y += view_punch.y

	# 冲刺时视野变宽，按实际速度平滑过渡
	var sprint_t := clampf((speed - walk_speed) / (sprint_speed - walk_speed), 0.0, 1.0)
	camera.fov = lerpf(camera.fov, lerpf(base_fov, sprint_fov, sprint_t), 1.0 - exp(-6.0 * delta))


# ================================================================ 互动

func _update_focus() -> void:
	var found: Node = null
	if not _busy:
		var from := camera.global_position
		var to := from - camera.global_transform.basis.z * interact_distance
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			var n: Node = hit.collider
			while n != null and not n.has_method("interact"):
				n = n.get_parent()
			found = n
	_focus = found
	if _hud == null:
		_hud = get_tree().get_first_node_in_group("hud")
	if _hud:
		if is_instance_valid(inventory_ui) and not _busy and _loot_delay<=0.0:
			_loot_focus=inventory_ui.loot_world.aim(self)
			_loot_delay=.08
		if _busy:_loot_focus={}
		var prompt:String=_focus.get_prompt() if is_instance_valid(_focus) else ""
		if not _loot_focus.is_empty():
			prompt="E  拾取 "+_loot_focus.item.label
		_hud.set_prompt(_loot_message if _loot_notice>0.0 else prompt)


func loot_reach(callback:Callable=Callable()) -> void:
	if is_instance_valid(inventory_ui) and is_instance_valid(inventory_ui.weapon):
		inventory_ui.weapon.watch.start_reach(callback)
	elif callback.is_valid():
		callback.call()


func kick(amount: float, dip := 0.0) -> void:
	_shake = maxf(_shake, amount)
	_dip_vel -= dip


# ================================================================ 第一人称手（戴手套）和钥匙

func _build_hand() -> void:
	# _hand 的原点就是钥匙尖，本地 -Z 是钥匙插进去的方向；手掌和袖子挂在 arm 上，往右下方伸回镜头外
	_hand = Node3D.new()
	_hand.visible = false
	camera.add_child(_hand)
	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color(0.13, 0.12, 0.11)
	glove.roughness = 0.75
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = Color(0.2, 0.24, 0.2)
	sleeve.roughness = 0.9
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.78, 0.7, 0.45)
	metal.metallic = 0.9
	metal.roughness = 0.3
	_hand_part(_hand, Vector3(0.008, 0.016, 0.05), Vector3(0, 0, 0.025), metal)          # 钥匙齿
	_hand_part(_hand, Vector3(0.006, 0.032, 0.03), Vector3(0, 0, 0.062), metal)          # 钥匙柄
	# 手和袖子暂时不做（用户要求先只做钥匙凭空插入），以后在这里加
	# 钥匙稍微放大一点，凭空出现时更容易看清
	_hand.scale = Vector3.ONE * 1.3


func _hand_part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _set_pitch(p: float) -> void:
	_pitch = p
	head.rotation.x = p


func _tw(obj: Object, prop: String, to: Variant, dur: float, trans: int, ease_type: int) -> Tween:
	var t := create_tween()
	t.tween_property(obj, prop, to, dur).set_trans(trans).set_ease(ease_type)
	return t


## 钥匙开门：走到门前对准锁孔 → 钥匙凭空出现 → 插进去 → 拧开 → 拔出消失 → 门荡开
func start_key_unlock(door: Node) -> void:
	_busy = true
	_focus = null
	velocity = Vector3.ZERO
	door.busy = true

	# 1. 站到门前，视线对准锁孔
	var stand: Vector3 = door.get_stand_point(global_position)
	var lock: Vector3 = door.get_lock_point(global_position)
	var normal: Vector3 = door.get_normal(global_position)
	var head_at := stand + Vector3(0, head.position.y, 0)
	var to := lock - head_at
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	yaw = rotation.y + wrapf(yaw - rotation.y, -PI, PI)
	var t := create_tween().set_parallel()
	t.tween_property(self, "global_position", stand, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "rotation:y", yaw, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(_set_pitch, _pitch, pitch, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished

	# 钥匙要垂直插进门里：把“插入方向”换算到镜头坐标系
	var into_local := (camera.global_basis.inverse() * -normal).normalized()
	var key_basis := Basis.looking_at(into_local, Vector3.UP)
	var q_key := key_basis.get_rotation_quaternion()
	var q_turned := (key_basis * Basis(Vector3(0, 0, 1), -PI * 0.5)).get_rotation_quaternion()
	var q_start := (key_basis * Basis.from_euler(Vector3(0.25, 0.2, -0.3))).get_rotation_quaternion()

	# 2. 钥匙在锁孔前凭空出现，摆正对准锁孔
	var lock_local := camera.to_local(lock)
	var back := -into_local                      # 从锁孔退回镜头的方向
	var ready_pos := lock_local + back * 0.11
	_hand.position = ready_pos + back * 0.06 + Vector3(0.02, -0.03, 0.0)
	_hand.quaternion = q_start
	_hand.visible = true
	t = create_tween().set_parallel()
	t.tween_property(_hand, "position", ready_pos, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_hand, "quaternion", q_key, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await t.finished
	await get_tree().create_timer(0.06).timeout

	# 3. 插进锁孔：最后一下用力顶进去
	await _tw(_hand, "position", lock_local - back * 0.035, 0.16, Tween.TRANS_QUAD, Tween.EASE_IN).finished
	Sfx.play_at(self, "key_insert", lock, -8.0)
	kick(0.25, 0.03)
	await get_tree().create_timer(0.1).timeout

	# 4. 拧钥匙：先蓄力再拧到位，“咔哒”一声，手跟着一顿
	var turn:=_tw(_hand, "quaternion", q_turned, 0.3, Tween.TRANS_BACK, Tween.EASE_IN_OUT)
	get_tree().create_timer(.11,false).timeout.connect(func():Sfx.play_at(self,"key_turn",lock,-6.0))
	await turn.finished
	kick(0.6, 0.12)
	door.locked = false
	await get_tree().create_timer(0.14).timeout

	# 5. 拧回来，拔出
	await _tw(_hand, "quaternion", q_key, 0.16, Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	Sfx.play_at(self,"key_remove",lock,-12.0)
	await _tw(_hand, "position", ready_pos + back * 0.04, 0.14, Tween.TRANS_QUAD, Tween.EASE_OUT).finished

	# 6. 钥匙消失，门先顶开一条缝再荡开，视线抬回平视
	_hand.visible = false
	door.busy = false
	door.open_away_from(global_position, true)
	kick(0.3, 0.06)
	t = create_tween()
	t.tween_method(_set_pitch, _pitch, -0.06, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_hand.visible = false
	_busy = false


func _nudge_props(travel: Vector3) -> void:
	var ahead := travel.normalized()
	var right := ahead.cross(Vector3.UP)
	_push_query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (body_shape.position.y - 0.09) + ahead * 0.22)
	for hit in get_world_3d().direct_space_state.intersect_shape(_push_query, 12):
		var prop := hit.collider as RigidBody3D
		if not prop or not prop.is_in_group("loose_props"):
			continue
		var offset := prop.global_position - global_position
		if offset.dot(ahead) <= -0.15:
			continue
		var center := prop.to_global((prop.get_child(0) as CollisionShape3D).position)
		var sight := PhysicsRayQueryParameters3D.create(Vector3(global_position.x, center.y, global_position.z), center, 1)
		if not get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
			continue
		var side := right if offset.dot(right) >= 0.0 else -right
		var speed := minf(2.65, travel.length() * 0.72)
		var push := side * speed + ahead * speed * 0.16
		var change := (push - prop.linear_velocity) * Vector3(1,0,1)
		prop.apply_central_impulse(change.limit_length(1.35) * prop.mass)
