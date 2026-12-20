extends Node3D
## 暴雪：三层雪花粒子跟着玩家走，再加一个随时间起伏的阵风。
##   1. 漫天雪花：数量多、颗粒小，被风吹得斜着飞
##   2. 近处雪痕：贴着镜头飞过的雪，沿速度方向拉长，制造“被风刮着走”的速度感
##   3. 地吹雪：贴着地面被风卷起的一层雪雾
## 阵风强度 gust（0~1）同时控制：风速、雾浓度（atmosphere.gd）、风声大小（wind_audio.gd）。
## 天气轮换（用户定的）：不下雪 → 小雪 → 大雪 →（偶尔）暴风雪，再一级级回落，每种持续几分钟。
## precip（0~1）是降雪量，clear（0~1）是云开了多少：不下雪时云层变薄、太阳明显、远处看得清。
## storm（0~1）是暴风雪强度：雪几乎横着飞、风幕一阵阵扫过、能见度只剩 15~25 米。
## 用户要求：暴风雪不能影响主角的屏幕视角，所以不加任何屏幕遮挡（结霜、晃镜头都不要）。

signal gust_changed(gust: float)
const SnowGrow = preload("res://scripts/world/snow_grow.gd")

## 平均风向（水平方向，单位向量）
@export var wind_direction := Vector3(1.0, 0.0, 0.35)
@export var wind_speed_calm := 5.0
@export var wind_speed_gust := 23.0

var target: Node3D            ## 雪花跟随的对象（玩家）
var gust := 0.0

var _noise := FastNoiseLite.new()
var _time := 0.0
var _layers: Array[GPUParticles3D] = []
var _height: GPUParticlesCollisionHeightField3D
var _spindrift: GPUParticles3D
var _flake: GPUParticles3D
var _far: GPUParticles3D
var _streak: GPUParticles3D
var _drift: GPUParticles3D
var _sheet: GPUParticles3D     ## 暴风雪时一阵阵扫过的“风幕”
var _indoor := false
var _indoor_t := 0.0

var storm := 0.0               ## 当前暴风雪强度 0~1
var precip := 0.35             ## 降雪量 0~1（小雪约 0.35，大雪约 0.75）
var clear := 0.25              ## 云开了多少 0~1
var state := 1                 ## 0 不下雪 1 小雪 2 大雪 3 暴风雪
const STATE_NAMES := ["不下雪", "小雪", "大雪", "暴风雪"]
const PRECIP := [0.0, 0.35, 0.75, 1.0]
const CLEAR := [1.0, 0.22, 0.0, 0.0]
var _fixed := false            ## 调试截图：天气固定不变
var cover := 0.0               ## 楼顶、窗台上攒的雪 0~1：暴风雪时慢慢变厚，平静时被风刮、慢慢变薄（snow_grow.gd）
var _phase_left := 0.0         ## 当前阶段（平静/暴风雪）还剩几秒
var _rng := RandomNumberGenerator.new()


func build() -> void:
	wind_direction = wind_direction.normalized()
	_noise.seed = 7
	_noise.frequency = 0.08
	_noise.fractal_octaves = 3

	_rng.randomize()
	state = [0, 1, 1, 2][_rng.randi() % 4]
	var forced := OS.get_environment("ICE_WEATHER")
	if forced != "":
		state = clampi(forced.to_int(), 0, 3)
		_fixed = true
	_phase_left = _duration(state)
	precip = PRECIP[state]
	clear = CLEAR[state]
	storm = 1.0 if state == 3 else 0.0
	Clock.advanced.connect(func(h: float): skip(h * Clock.SECONDS_PER_HOUR))
	_spindrift = _make_layer(3200, 0.48, Vector3(5, 2.4, 5), Vector2(0.022, 0.165), 0.77, true)
	_spindrift.amount_ratio = 0.0
	_flake = _make_layer(36000, 2.5, Vector3(18, 9, 18), Vector2(0.035, 0.035), 0.95, false)
	_far = _make_layer(16000, 4.0, Vector3(40, 15, 40), Vector2(0.05, 0.05), 0.45, false)
	_streak = _make_layer(4800, 0.8, Vector3(9, 3.5, 9), Vector2(0.013, 0.31), 0.55, true)
	(_streak.process_material as ParticleProcessMaterial).turbulence_enabled = false
	_drift = _make_layer(1450, 2.2, Vector3(26, 0.35, 26), Vector2(0.48, 2.5), 0.16, true)
	(_drift.draw_pass_1.material as StandardMaterial3D).albedo_texture = _soft_dot(true)
	_sheet = _make_layer(145, 1.6, Vector3(22, 3, 22), Vector2(2.8, 8.5), 0.125, true)
	(_sheet.draw_pass_1.material as StandardMaterial3D).albedo_texture = _soft_dot(true)
	var drift_pm := _drift.process_material as ParticleProcessMaterial
	drift_pm.gravity = Vector3(0, -0.48, 0)
	drift_pm.spread = 2.0

	# 跟着镜头走的高度场：记录屋顶、车顶、树等表面的高度，低于它的雪花都会被挡掉
	_height = GPUParticlesCollisionHeightField3D.new()
	_height.cull_mask = 1
	_height.size = Vector3(90, 245, 90)
	_height.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	_height.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_height.follow_camera_enabled = false
	add_child(_height)


func _make_layer(amount: int, lifetime: float, extents: Vector3, size: Vector2, alpha: float, stretch: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.local_coords = false
	# 雪花不投影子：GPUParticles3D 默认投影子，粒子跟着镜头每帧都在动，会让附近每盏开影子的灯每帧重画影子
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(-extents * 2.0, extents * 4.0)
	if stretch:
		# 粒子沿运动方向拉长
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3(wind_direction.x, -0.25, wind_direction.z)
	pm.spread = 12.0
	pm.initial_velocity_min = wind_speed_calm * 0.8
	pm.initial_velocity_max = wind_speed_calm * 1.2
	pm.gravity = Vector3(0, -1.5, 0)
	pm.turbulence_enabled = true
	# 碰到屋顶、车顶等就消失：屋里不会下雪
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm.turbulence_noise_strength = 1.6
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.25
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, alpha)
	mat.albedo_texture = _soft_dot(false)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_receive_shadows = true
	mat.vertex_color_use_as_albedo = true
	if not stretch:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	else:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 雪在阴天里不该是纯白发光，压暗一点融进雾里
	mat.albedo_color = Color(0.97, 0.98, 1.0, alpha)
	quad.material = mat
	p.draw_pass_1 = quad

	p.collision_base_size = 0.03
	add_child(p)
	_layers.append(p)
	return p


func _soft_dot(wide: bool) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0) if not wide else Vector2(0.5, 0.05)
	t.width = 64
	t.height = 64
	return t


func _process(delta: float) -> void:
	_time += delta
	# 阵风：慢变化的噪声，偶尔冲高
	var n := _noise.get_noise_1d(_time) * 0.5 + 0.5
	var base := clampf(pow(n, 1.6) * 1.35, 0.0, 1.0)
	_update_storm(delta)
	# 晴天风小；下雪越大，平时的阵风越强；暴风雪时整体抬高，并且阵风起伏更猛
	gust = clampf(base * lerpf(0.22, 0.38, precip) * lerpf(1.0, 1.2, storm) + storm * 0.6, 0.0, 1.0)
	var squall := smoothstep(-0.7, 0.8, sin(_time * 1.37) + 0.45 * sin(_time * 2.93))
	gust = lerpf(gust, 0.7 + squall * 0.3, storm * 0.7)
	gust_changed.emit(gust)
	_indoor_t = move_toward(_indoor_t, 1.0 if _indoor else 0.0, delta * 1.5)
	_spindrift.amount_ratio = storm * (0.48 + squall * 0.52) * (1.0 - _indoor_t)
	_set_amount(_flake, precip)
	_set_amount(_far, precip * 0.9 + storm * 0.1)
	_set_amount(_streak, clampf(precip * 0.22 + storm * 0.8, 0.0, 1.0))
	# 地吹雪看风不看下不下雪：晴天也有一点被风卷起的雪
	_drift.amount_ratio = clampf(lerpf(0.08, 0.18, precip) + storm * 0.82, 0.0, 1.0)
	_sheet.amount_ratio = storm * (0.28 + 0.72 * squall)

	var speed: float = lerpf(wind_speed_calm, wind_speed_gust, gust)
	var wind := wind_direction.rotated(Vector3.UP, storm * (0.19 * sin(_time * 0.78) + 0.09 * sin(_time * 1.67)))
	for p in _layers:
		var pm := p.process_material as ParticleProcessMaterial
		pm.initial_velocity_min = speed * 0.8
		pm.initial_velocity_max = speed * 1.2
		# 风越大，雪越平着飞
		pm.direction = Vector3(wind.x, 0.012 if p == _drift else lerpf(-0.35, -0.02, gust), wind.z)

	if target:
		var center := target.global_position
		# 保留屋顶高度图，移动到下一片街区再重绘。
		if _height.global_position.distance_squared_to(center) > 36.0:
			_height.global_position = center
		# 发射区往上风方向挪，让雪从上风处吹进视野
		var upwind := -wind * speed * 0.9
		_spindrift.global_position = center + upwind * 0.23 + Vector3.UP * 2.0
		_flake.global_position = center + upwind * 0.6 + Vector3(0, 4, 0)
		_far.global_position = center + upwind + Vector3(0, 7, 0)
		_streak.global_position = center + upwind * 0.25 + Vector3(0, 1.6, 0)
		_drift.global_position = Vector3(center.x, 0.35, center.z) + upwind * 0.62
		_sheet.global_position = center + upwind * 0.9 + Vector3(0, 1.8, 0)



## 进出屋子。屋里不下雪靠的是粒子碰撞高度场（见 build），这里不用再隐藏雪花：
## 从屋里往窗外看，外面照样在下雪。
func set_indoor(value: bool) -> void:
	_indoor = value


func _set_amount(p: GPUParticles3D, ratio: float) -> void:
	p.amount_ratio = ratio
	var on := ratio > 0.004
	if p.emitting != on:
		p.emitting = on


## 雪花是不受光的材质：夜里由 atmosphere.gd 按天色把它们调暗，不然黑夜里会一片发光的白点。
func set_tint(c: Color) -> void:
	for p in _layers:
		var m := (p.draw_pass_1 as QuadMesh).material as StandardMaterial3D
		m.albedo_color = Color(c.r, c.g, c.b, m.albedo_color.a)


func _duration(s: int) -> float:
	match s:
		0: return _rng.randf_range(300.0, 660.0)
		1: return _rng.randf_range(240.0, 540.0)
		2: return _rng.randf_range(180.0, 420.0)
	return _rng.randf_range(100.0, 220.0)


func _next_state() -> int:
	match state:
		0: return 1
		1: return 0 if _rng.randf() < 0.5 else 2
		2: return 1 if _rng.randf() < 0.62 else 3
	return 2


## 天气轮换：降雪量约 1 分钟渐变，云开云合约 1.5 分钟；暴风雪起风快（约 25 秒）、减弱慢（约 45 秒）。
func _update_storm(delta: float) -> void:
	if not _fixed:
		_phase_left -= delta
		if _phase_left <= 0.0:
			state = _next_state()
			_phase_left = _duration(state)
	precip = move_toward(precip, PRECIP[state], delta / 60.0)
	clear = move_toward(clear, CLEAR[state], delta / 90.0)
	storm = move_toward(storm, 1.0 if state == 3 else 0.0, delta / (25.0 if state == 3 else 45.0))
	# 攒雪比起风慢得多：暴风雪最猛时大约 1 分半攒满；雪停以后 5 分钟左右才回到平时的厚度
	var want := clampf(storm + maxf(0.0, precip - 0.4) * 0.5, 0.0, 1.0)
	if want > cover:
		cover = move_toward(cover, want, delta / 90.0)
	else:
		cover = move_toward(cover, want, delta / 300.0)
	if OS.get_environment("SNOW_COVER") != "":   # 调试截图用：固定积雪厚度
		cover = OS.get_environment("SNOW_COVER").to_float()
	SnowGrow.set_cover(cover)


## 睡觉时时间往前跳：天气按 5 秒一步快进，最后把渐变量直接落到当前天气上。
func skip(seconds: float) -> void:
	_time += seconds
	var n := mini(ceili(seconds / 5.0), 2000)
	for i in n:
		_update_storm(seconds / n)
	precip = PRECIP[state]
	clear = CLEAR[state]
	storm = 1.0 if state == 3 else 0.0


## 调试用：立刻进入暴风雪最强的状态
func force_storm() -> void:
	state = 3
	_fixed = true
	precip = 1.0
	clear = 0.0
	storm = 1.0
	cover = 1.0
	_phase_left = 9999.0
