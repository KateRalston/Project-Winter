extends Node3D
## 天空、光线、雾和整体色调。随两样东西变：
##   1. 时间（Clock）：黎明 早上 中午 下午 黄昏 傍晚 黑夜 凌晨，各有自己的天色、太阳高度和颜色；
##   2. 天气（weather.gd）：precip 降雪量越大雾越浓、天越灰；clear 云开了多少，晴的时候天空发蓝、
##      太阳和影子明显，远处看得清。阵风 gust 实时让近处的雪雾忽浓忽淡。
## 夜里没有太阳时，同一盏平行光当月光用（很弱、偏蓝，阴天几乎没有）。

var environment: Environment
var sun: DirectionalLight3D
var sky_mat := ProceduralSkyMaterial.new()
var shelter := FogMaterial.new()
var weather: Node
var gust := 0.0
var _sky_t := 0.0
var _weather_elapsed := 0.0
var _last := {}

## 关键帧：小时、阴天的天/雾色、环境光色、环境光强、太阳光色、晴天天顶色、晴天地平线色
## 冬天的芝加哥：日出约 7:15，日落约 16:20，十二月正午太阳最高只有 24° 左右。
const KEYS := [
	[0.0,  Color(0.050, 0.058, 0.082), Color(0.30, 0.36, 0.52), 0.30, Color(0.55, 0.65, 0.95), Color(0.010, 0.016, 0.040), Color(0.040, 0.050, 0.085)],
	[4.5,  Color(0.055, 0.062, 0.090), Color(0.30, 0.36, 0.54), 0.31, Color(0.55, 0.65, 0.95), Color(0.012, 0.018, 0.045), Color(0.045, 0.055, 0.090)],
	[5.9,  Color(0.110, 0.120, 0.170), Color(0.34, 0.40, 0.58), 0.38, Color(0.70, 0.62, 0.70), Color(0.040, 0.060, 0.140), Color(0.200, 0.170, 0.230)],
	[6.7,  Color(0.360, 0.355, 0.430), Color(0.52, 0.52, 0.66), 0.58, Color(1.00, 0.58, 0.45), Color(0.130, 0.180, 0.340), Color(0.780, 0.520, 0.460)],
	[7.4,  Color(0.600, 0.580, 0.600), Color(0.68, 0.66, 0.72), 0.78, Color(1.00, 0.70, 0.50), Color(0.200, 0.330, 0.600), Color(0.900, 0.700, 0.580)],
	[9.0,  Color(0.690, 0.722, 0.780), Color(0.70, 0.74, 0.81), 0.92, Color(0.95, 0.90, 0.86), Color(0.240, 0.420, 0.720), Color(0.720, 0.790, 0.880)],
	[12.0, Color(0.730, 0.760, 0.810), Color(0.72, 0.76, 0.82), 1.00, Color(1.00, 0.97, 0.93), Color(0.220, 0.420, 0.780), Color(0.740, 0.810, 0.900)],
	[14.5, Color(0.700, 0.720, 0.770), Color(0.71, 0.73, 0.79), 0.94, Color(1.00, 0.90, 0.78), Color(0.240, 0.400, 0.700), Color(0.780, 0.790, 0.840)],
	[15.7, Color(0.660, 0.610, 0.570), Color(0.72, 0.66, 0.64), 0.82, Color(1.00, 0.68, 0.42), Color(0.250, 0.360, 0.600), Color(0.930, 0.720, 0.500)],
	[16.45, Color(0.480, 0.390, 0.400), Color(0.58, 0.50, 0.56), 0.62, Color(1.00, 0.48, 0.30), Color(0.170, 0.210, 0.420), Color(0.950, 0.480, 0.320)],
	[17.2, Color(0.200, 0.225, 0.330), Color(0.40, 0.46, 0.66), 0.46, Color(0.60, 0.62, 0.90), Color(0.060, 0.090, 0.210), Color(0.260, 0.260, 0.400)],
	[18.3, Color(0.075, 0.085, 0.125), Color(0.32, 0.38, 0.55), 0.34, Color(0.55, 0.65, 0.95), Color(0.015, 0.022, 0.055), Color(0.060, 0.070, 0.110)],
	[21.0, Color(0.052, 0.060, 0.086), Color(0.30, 0.36, 0.52), 0.30, Color(0.55, 0.65, 0.95), Color(0.010, 0.016, 0.040), Color(0.042, 0.052, 0.088)],
	[24.0, Color(0.050, 0.058, 0.082), Color(0.30, 0.36, 0.52), 0.30, Color(0.55, 0.65, 0.95), Color(0.010, 0.016, 0.040), Color(0.040, 0.050, 0.085)],
]


func build() -> void:
	environment = Environment.new()
	# 远景楼和写字楼假室内用的全局参数 far_*：登记在 project.godot 的 [shader_globals]

	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.12
	sky_mat.energy_multiplier = 1.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY

	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX

	# 远处的雾：把远景吞掉
	environment.fog_enabled = true
	environment.fog_sky_affect = 1.0
	environment.fog_aerial_perspective = 0.3

	# 体积雾：近处空气里的雪雾感，暖光窗户周围会有光晕
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_albedo = Color(0.875, 0.90, 0.95)
	environment.volumetric_fog_length = 80.0
	environment.volumetric_fog_anisotropy = 0.3
	# 让体积雾吃进环境光：雪雾应该是亮白的，不是发黑的夜空
	environment.volumetric_fog_ambient_inject = 0.9

	environment.ssao_enabled = true
	environment.ssao_intensity = 1.5
	# 屏幕空间反射：路面冰层、橱窗玻璃、车漆能映出楼、车和路灯。
	# 画面边缘和深度不连续处渐隐（fade_in / depth_tolerance），减少边缘跳变；屏幕外的东西退回环境反射。
	environment.ssr_enabled = true
	environment.ssr_max_steps = 56
	environment.ssr_fade_in = 0.15
	environment.ssr_fade_out = 3.3
	environment.ssr_depth_tolerance = 0.35
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_bloom = 0.05

	# 冷、灰、低饱和
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 0.72
	environment.adjustment_contrast = 1.06
	environment.adjustment_brightness = 0.98

	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.6
	sun.directional_shadow_max_distance = 90.0
	# 室内合批放在第 2 层：太阳不画它们的影子（反正在屋顶下面），屋里的灯照样投影
	sun.shadow_caster_mask = 0xFFFFF & ~(2 | (1 << 19))
	add_child(sun)
	_apply(true)


func apply_gust(g: float) -> void:
	gust = g


func _process(delta: float) -> void:
	_sky_t -= delta
	_weather_elapsed += delta
	if _weather_elapsed < 0.033 and _sky_t > 0.0:
		return
	_weather_elapsed = 0.0
	_apply(_sky_t <= 0.0)
	if _sky_t <= 0.0: _sky_t = 0.5


## 关键帧插值
func _sample(h: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h <= b[0]:
			var t := smoothstep(0.0, 1.0, (h - a[0]) / (b[0] - a[0]))
			var out := []
			for k in range(1, a.size()):
				if a[k] is Color: out.append((a[k] as Color).lerp(b[k], t))
				else: out.append(lerpf(a[k], b[k], t))
			return out
	return KEYS[0].slice(1)


## 太阳高度（度）：日出到日落按正弦走，正午最高 24°；夜里按同样的曲线落到地平线以下。
static func sun_elevation(h: float) -> float:
	var rise: float = Clock.SUNRISE
	var set_h: float = Clock.SUNSET
	if h >= rise and h <= set_h:
		return 24.0 * sin(PI * (h - rise) / (set_h - rise))
	var night := 24.0 - (set_h - rise)
	var t := fposmod(h - set_h, 24.0) / night
	return -50.0 * sin(PI * t)


func _apply(full: bool) -> void:
	var h: float = Clock.hour()
	var k := _sample(h)
	var overcast: Color = k[0]
	var amb_c: Color = k[1]
	var amb_e: float = k[2]
	var sun_c: Color = k[3]
	var top: Color = k[4]
	var hz: Color = k[5]
	var precip: float = weather.precip if weather else 0.35
	var clear: float = weather.clear if weather else 0.2
	var storm: float = weather.storm if weather else 0.0
	# 白天的亮度（0 夜 ~ 1 白天），给雾的自发光和雪花亮度用
	var lum := clampf(overcast.get_luminance() / 0.72, 0.0, 1.0)

	# --- 雾：降雪越大越浓，阵风让近处忽浓忽淡；晴天只剩很淡的一层（远处仍有空气透视，看不到地图边）
	var calm := lerpf(0.0025, 0.04, precip)
	var gusty := lerpf(0.006, 0.2, precip)
	var vol := lerpf(calm, gusty, gust) + storm * 0.02
	var far := lerpf(0.0042, 0.0034, clear)
	environment.fog_density = far
	environment.volumetric_fog_density = vol
	shelter.density = -vol * 1.1
	# 雾色：阴天是灰白的天光，晴天偏向地平线的颜色；暴风雪里白茫茫一片
	var fog_c := overcast.lerp(hz.lerp(overcast, 0.35), clear * 0.8)
	fog_c = fog_c.lerp(fog_c * 1.12, gust * storm)
	environment.fog_light_color = fog_c
	# 远景楼：颜色融进雾色，墙面亮度跟着天光走；晴天远处更清楚
	RenderingServer.global_shader_parameter_set("far_sky", fog_c)
	RenderingServer.global_shader_parameter_set("far_light", lerpf(0.07, 1.0, lum) * lerpf(1.0, 1.08, clear * lum))
	RenderingServer.global_shader_parameter_set("far_fog", lerpf(0.0036, 0.009, precip) + storm * 0.004)
	RenderingServer.global_shader_parameter_set("far_wet", precip)
	environment.volumetric_fog_emission = fog_c * lerpf(0.2, 0.06, clear) * lum

	# --- 环境光：晴天环境光偏蓝、稍弱一点（亮度交给太阳）
	environment.ambient_light_color = amb_c.lerp(amb_c * Color(0.9, 0.96, 1.08), clear)
	environment.ambient_light_energy = amb_e * lerpf(1.0, 0.86, clear * lum)

	# --- 太阳 / 月亮
	var el := sun_elevation(h)
	var day := smoothstep(-1.0, 4.0, el)
	var through := lerpf(0.42, 1.25, clear)          # 云层挡掉多少：阴天弱，晴天强
	var sun_e := day * through * lerpf(0.55, 1.0, smoothstep(4.0, 18.0, el))
	var moon_e := (1.0 - smoothstep(-8.0, -3.0, el)) * lerpf(0.025, 0.16, clear)
	if day > 0.0 or moon_e < 0.001:
		var frac := clampf((h - Clock.SUNRISE) / (Clock.SUNSET - Clock.SUNRISE), 0.0, 1.0)
		sun.rotation_degrees = Vector3(-maxf(el, 1.5), 140.0 + (0.5 - frac) * 110.0, 0.0)
	else:
		sun.rotation_degrees = Vector3(-38.0, 205.0, 0.0)   # 月亮
	sun.light_energy = sun_e + moon_e
	sun.light_color = sun_c
	sun.shadow_opacity = lerpf(0.5, 0.88, clear)

	# --- 天空：阴天时天顶和地平线都是雾色（看不到天），晴天露出蓝天和太阳
	var sky_top := fog_c.lerp(top, clear)
	var sky_hz := fog_c.lerp(hz, clear * 0.85)
	environment.fog_sky_affect = lerpf(1.0, 0.45, clear)
	if full:
		var s := [sky_top, sky_hz, clear]
		if _last.get("sky") == null or _sky_has_changed(s, _last.sky):
			sky_mat.sky_top_color = sky_top
			sky_mat.sky_horizon_color = sky_hz
			sky_mat.ground_horizon_color = sky_hz
			sky_mat.ground_bottom_color = sky_hz * 0.7
			sky_mat.sun_angle_max = lerpf(30.0, 6.0, clear)
			sky_mat.energy_multiplier = lerpf(1.0, 1.15, clear)
			_last.sky = s
		if weather:
			# 雪花（不受光）跟着天色变暗；最暗也留一点，夜里贴近镜头的雪还能看见
			var tint := Color(0.97, 0.98, 1.0) * lerpf(0.16, 1.0, lum)
			weather.set_tint(tint.lerp(fog_c * 1.3, 0.3))


func _sky_has_changed(current: Array, previous: Array) -> bool:
	for i in 2:
		var a: Color = current[i]
		var b: Color = previous[i]
		if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) >= 0.008:
			return true
	return absf(current[2] - previous[2]) >= 0.02

func install_shelters(street: Node3D):
	shelter.edge_fade=0.01
	shelter.albedo=Color.BLACK
	for zone in street.find_children("*","Area3D",true,false):
		if not zone.has_meta("shelter"): continue
		var fog := FogVolume.new()
		fog.size=zone.get_meta("shelter")+Vector3(0.28,0.22,0.28)
		fog.material=shelter
		zone.add_child(fog)
	_apply(true)
