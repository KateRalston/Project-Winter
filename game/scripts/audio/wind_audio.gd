extends AudioStreamPlayer
## 程序生成的风声，不需要任何音频文件。
## 做法：白噪声经过两级低通滤波，得到低沉的呼啸；再加一层共振带通，得到尖细的风哨声。
## 阵风越大，音量越大、音调越高。左右声道各用一套独立的噪声，听起来更开阔。

@export var mix_rate := 44100.0

var gust := 0.0

var _playback: AudioStreamGeneratorPlayback
var _gust_smooth := 0.0
var _lp := [[0.0, 0.0], [0.0, 0.0]]       # 每个声道的两级低通状态
var _svf := [[0.0, 0.0], [0.0, 0.0]]      # 每个声道的带通滤波器状态 [low, band]


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = mix_rate
	gen.buffer_length = 0.15
	stream = gen
	volume_db = -4.0
	bus = "Ambient"
	play()
	_playback = get_stream_playback()


var _indoor := false
var _muffle := 0.0

## 进屋后风声变闷、变小（墙挡住了高频）
func set_indoor(value: bool) -> void:
	_indoor = value


func set_gust(value: float) -> void:
	gust = value


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	# 每个缓冲块只更新一次滤波参数，避免逐样本计算三角函数
	var g_step := (gust - _gust_smooth) / float(frames)
	var cutoff_low: float = lerpf(260.0, 700.0, gust)
	_muffle = move_toward(_muffle, 1.0 if _indoor else 0.0, 0.03)
	cutoff_low *= lerpf(1.0, 0.4, _muffle)
	var a_low := 1.0 - exp(-TAU * cutoff_low / mix_rate)
	var muffle_amp := lerpf(1.0, 0.4, _muffle)
	var whistle_amp := 1.0 - _muffle * 0.85
	var whistle_hz: float = lerpf(650.0, 1250.0, gust)
	var f := 2.0 * sin(PI * whistle_hz / mix_rate)
	var q := 0.12
	for i in frames:
		_gust_smooth += g_step
		var amp_low: float = lerpf(0.55, 1.6, _gust_smooth) * muffle_amp
		var amp_whistle: float = lerpf(0.0, 0.18, _gust_smooth * _gust_smooth) * whistle_amp
		var out := Vector2.ZERO
		for ch in 2:
			var white := randf() * 2.0 - 1.0
			var lp: Array = _lp[ch]
			lp[0] += (white - lp[0]) * a_low
			lp[1] += (lp[0] - lp[1]) * a_low
			var sv: Array = _svf[ch]
			var high: float = white - sv[0] - q * sv[1]
			sv[1] += f * high
			sv[0] += f * sv[1]
			var sample: float = lp[1] * 3.2 * amp_low + sv[1] * amp_whistle
			out[ch] = tanh(sample)
		_playback.push_frame(out)
