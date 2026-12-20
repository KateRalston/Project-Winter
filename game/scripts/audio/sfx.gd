extends RefCounted
## 用代码合成的短音效，不需要音频文件：
##   click 钥匙插进锁孔；clunk 锁舌转开；thud 门撞上门框，或者被推开时的闷响。

static var _cache := {}
const RECORDED := ["backpack_open","key_insert","key_turn","key_remove","door_open","door_close","drink_sip","drink_cap","drink_can","bottle_open","bottle_drink","bottle_close","can_open","can_drink"]


static func get_stream(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	if kind in RECORDED:
		var path:="res://audio/inventory/"+kind+".wav"
		if ResourceLoader.exists(path):
			var recorded:=load(path) as AudioStreamWAV
			if recorded:
				_cache[kind]=recorded
				return recorded
		kind={"key_insert":"click","key_turn":"clunk","key_remove":"click","door_open":"clunk","door_close":"thud","backpack_open":"click","drink_sip":"clunk","drink_cap":"click","drink_can":"click","bottle_open":"click","bottle_drink":"clunk","bottle_close":"click","can_open":"click","can_drink":"clunk"}[kind]
	var rate := 44100
	var durations := {"click": 0.06, "clunk": 0.18, "thud": 0.3}
	var dur: float = durations.get(kind, 0.1)
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var white := randf() * 2.0 - 1.0
		var s := 0.0
		match kind:
			"click":
				s = white * exp(-t * 170.0) * 0.55 + sin(TAU * 3400.0 * t) * exp(-t * 95.0) * 0.3
			"clunk":
				lp += (white - lp) * 0.22
				s = lp * exp(-t * 38.0) * 1.1 + sin(TAU * 165.0 * t) * exp(-t * 28.0) * 0.55 + white * exp(-t * 320.0) * 0.45
			"thud":
				lp += (white - lp) * 0.07
				s = lp * exp(-t * 16.0) * 1.6 + sin(TAU * 82.0 * t) * exp(-t * 18.0) * 0.6
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_cache[kind] = w
	return w


## 在某个位置播放一次音效，播完自动删除
static func play_at(parent: Node, kind: String, pos: Vector3, volume_db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = get_stream(kind)
	p.volume_db = volume_db
	p.unit_size = 3.0
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
