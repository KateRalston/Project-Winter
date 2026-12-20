extends Node
# 缓存短音，室外用散射回声，室内用密集早期反射。多声部保留连发尾音。
const RATE := 24000
var clips := {}
var voices := []
var cursor := 0

func _ready():
	for i in 16:
		var voice := AudioStreamPlayer.new()
		voice.bus = "SFX"
		add_child(voice)
		voices.append(voice)
	var rng := RandomNumberGenerator.new()
	rng.seed=714
	for cue in ["open","room"]:
		for variant in 3:
			var data := PackedFloat32Array()
			data.resize(int(RATE*1.32))
			var low := 0.0
			var mid := 0.0
			for i in data.size():
				var t := float(i)/RATE
				var n := rng.randf_range(-1,1)
				low += (n-low)*0.048
				mid += (n-mid)*0.33
				var crack := (n-mid)*exp(-t*104)*1.8 + mid*exp(-t*28)*2.1
				var boom := sin(TAU*(68*t+1.9*(1-exp(-t*56))))*exp(-t*19)*1.5+sin(TAU*42*t)*exp(-t*11)*0.8
				var tail := (low*2.2+mid*0.31)*exp(-t*(6.5 if cue=="room" else 4.8))
				var echo := 0.0
				for delay in ([0.019,0.032,0.048,0.067,0.097] if cue=="room" else [0.093,0.166,0.284,0.46]):
					var u: float = t-delay
					if u>0:
						echo += (low*1.65+mid*0.54)*exp(-u*15-delay*4)
				data[i]=tanh(crack+boom+tail+echo)*minf(1,(1.32-t)*10)
			_save(cue+str(variant),data)
	# 换弹和操作声：用"机械事件"拼出来——金属咔哒、撞击、刮擦、弹簧、衣料摩擦、闷响
	var cues := {
		"pull": [[0.0,"rustle",0.5],[0.0,"click",0.75],[0.012,"scrape",0.55,0.11],[0.12,"clack",0.45]],
		"seat": [[0.0,"scrape",0.45,0.05],[0.05,"clack",1.0],[0.05,"thud",0.9],[0.066,"click",0.85]],
		"rack": [[0.0,"click",0.65],[0.008,"spring",0.6],[0.02,"scrape",0.5,0.09],[0.115,"clack",0.75]],
		"cycle": [[0.0,"clack",1.0],[0.0,"thud",0.5],[0.013,"click",0.7],[0.05,"click",0.45]],
		"up": [[0.0,"rustle",0.65],[0.13,"click",0.3],[0.16,"thud",0.25]],
		"down": [[0.0,"rustle",0.55],[0.09,"thud",0.35]],
		"switch": [[0.0,"click",0.85],[0.022,"click",0.5]],
		"dry": [[0.0,"click",1.0],[0.004,"thud",0.35]],
	}
	for cue in cues:
		var data := PackedFloat32Array()
		data.resize(int(RATE*0.42))
		for ev in cues[cue]:
			_event(data,rng,ev)
		var peak := 0.0
		for v in data: peak=maxf(peak,absf(v))
		for k in data.size(): data[k]=tanh(data[k]/maxf(peak,0.001)*1.3)*0.95
		_save(cue,data)

	# 真实录音替换合成的操作声（Freesound，见 sounds/foley/来源.md）。
	# 每个文件里同一动作录了好几遍，只截取最干净的一次：[文件, 起点秒, 长度秒, 增益]
	var cuts := {
		"pull": ["mag_out", 0.09, 0.32, 1.0],
		"seat": ["mag_in", 0.17, 0.36, 1.0],
		"rack": ["rack_back", 0.12, 0.5, 1.0],
		"slam": ["rack_fwd", 0.2, 0.4, 1.0],
		"switch": ["safety", 3.1, 0.22, 0.9],
		"dry": ["dry", 0.3, 0.26, 1.0],
		"up": ["handling", 4.14, 0.42, 0.9],
		"down": ["handling", 21.86, 0.4, 0.8],
	}
	for key in cuts:
		var c: Array = cuts[key]
		var clip := _cut("res://sounds/foley/%s.mp3" % c[0], c[1], c[2], c[3])
		if clip: clips[key] = clip

func _cut(path: String, from: float, length: float, gain: float) -> AudioStreamWAV:
	var src := AudioStreamMP3.load_from_file(path)
	if src == null: return null
	var pb := src.instantiate_playback()
	pb.start(from)
	var rate := int(AudioServer.get_mix_rate())
	var n := int(length*rate)
	var buf: PackedVector2Array = pb.mix_audio(1.0, n)
	var bytes := PackedByteArray()
	bytes.resize(buf.size()*4)
	var fade_in := int(0.002*rate)
	var fade_out := int(0.06*rate)
	for i in buf.size():
		var e := minf(1.0, float(i)/fade_in) * minf(1.0, float(buf.size()-1-i)/fade_out)
		bytes.encode_s16(i*4, int(clampf(buf[i].x*gain*e,-1,1)*32000))
		bytes.encode_s16(i*4+2, int(clampf(buf[i].y*gain*e,-1,1)*32000))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.stereo = true
	clip.mix_rate = rate
	clip.data = bytes
	return clip

func _event(data: PackedFloat32Array, rng: RandomNumberGenerator, ev: Array):
	var start := int(float(ev[0])*RATE)
	var kind: String = ev[1]
	var amp: float = ev[2]
	var dur: float = ev[3] if ev.size()>3 else 0.12
	var n := int(RATE*(dur if kind=="scrape" else 0.25))
	var lp := 0.0
	var prev := 0.0
	var hp := 0.0
	var modes := {"click":[2400.0,3950.0,6100.0,910.0],"clack":[1150.0,1920.0,3350.0,5200.0],"spring":[690.0,1380.0,2210.0]}
	var ph := [rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU]
	for k in n:
		var idx := start+k
		if idx>=data.size(): break
		var t := float(k)/RATE
		var w := rng.randf_range(-1,1)
		hp=0.9*(hp+w-prev)
		prev=w
		lp+=(w-lp)*0.12
		var v := 0.0
		match kind:
			"click":
				v=hp*exp(-t*900.0)*1.2
				for m in 4: v+=sin(TAU*modes.click[m]*t+ph[m])*exp(-t*(95.0+m*30.0))*(0.5 if m<3 else 0.3)
			"clack":
				v=hp*exp(-t*500.0)*1.5
				for m in 4: v+=sin(TAU*modes.clack[m]*t+ph[m])*exp(-t*(42.0+m*18.0))*0.55
				v+=sin(TAU*155.0*t)*exp(-t*32.0)*0.8
			"thud":
				v=sin(TAU*(85.0+40.0*exp(-t*40.0))*t)*exp(-t*24.0)*1.1+lp*exp(-t*30.0)*1.5
			"scrape":
				var env := sin(PI*clampf(t/dur,0,1))
				var grain := 1.0+0.8*sin(TAU*t*(37.0+rng.randf()*6.0))
				v=(hp*0.6+lp*0.8)*env*grain*0.7
			"spring":
				v=hp*exp(-t*40.0)*0.5
				for m in 3: v+=sin(TAU*modes.spring[m]*t+ph[m])*exp(-t*28.0)*0.35*(1.0+0.5*sin(TAU*t*55.0))
			"rustle":
				var e2 := sin(PI*clampf(t/0.22,0,1))
				v=lp*e2*1.4
		data[idx]+=v*amp

func _save(key: String, data: PackedFloat32Array):
	var bytes := PackedByteArray()
	bytes.resize(data.size()*2)
	for i in data.size():
		bytes.encode_s16(i*2,int(clampf(data[i],-1,1)*32000))
	var clip := AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=RATE
	clip.data=bytes
	clips[key]=clip

func play(key: String,db := -12.0):
	var v: AudioStreamPlayer = voices[cursor]
	cursor=(cursor+1)%voices.size()
	v.stream=clips[key]
	v.pitch_scale=randf_range(0.965,1.035)
	v.volume_db=db
	v.play()

