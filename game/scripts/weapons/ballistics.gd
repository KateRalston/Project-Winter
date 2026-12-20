extends Node
## 子弹：从镜头中心打一条射线。
## 打到玻璃 → 整块碎掉，碎片带物理掉落，框边留下参差的残片，子弹穿过去继续飞；
## 打到杂物（loose_props）→ 推一下；打到其他东西 → 留弹孔、扬起一小团灰（雪地上是雪粉）。

const Glass := preload("res://scripts/world/glass.gd")
const RANGE := 400.0
const MASK := 1 | 8 | Glass.LAYER          # 场景、杂物、玻璃
const MAX_HOLES := 80
const MAX_SHARDS := 500

var _holes: Array[Node3D] = []
var _shards: Array[Node3D] = []
var _hole_tex: ImageTexture
var _puff_mat: StandardMaterial3D
var _snow_mat: StandardMaterial3D
var _glass_clips: Array[AudioStreamWAV] = []
var _hit_clip: AudioStreamWAV
var _shard_mat: StandardMaterial3D
var _glint_mat: StandardMaterial3D


func _ready() -> void:
	# 弹孔贴图：中间黑、边上一圈焦灰色、外缘透明
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var a := clampf(1.0 - smoothstep(0.55, 1.0, r), 0.0, 1.0)
			var v := lerpf(0.02, 0.22, smoothstep(0.12, 0.5, r))
			img.set_pixel(x, y, Color(v, v * 0.95, v * 0.9, a))
	_hole_tex = ImageTexture.create_from_image(img)
	_puff_mat = _particle_mat(Color(0.55, 0.53, 0.5, 0.55))
	_snow_mat = _particle_mat(Color(0.93, 0.95, 1.0, 0.7))
	# 碎玻璃比整块玻璃更显眼：断面发青、反光强
	_shard_mat = StandardMaterial3D.new()
	_shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shard_mat.albedo_color = Color(0.72, 0.86, 0.88, 0.62)
	_shard_mat.metallic = 0.6
	_shard_mat.roughness = 0.04
	_shard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glint_mat = _particle_mat(Color(0.9, 0.97, 1.0, 0.95))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for v in 3:
		_glass_clips.append(_make_glass_clip(rng))
	_hit_clip = _make_hit_clip(rng)


## 软边圆点贴图，烟和灰尘粒子共用
static var soft_dot: ImageTexture

static func soft_texture() -> ImageTexture:
	if soft_dot:
		return soft_dot
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var r := Vector2(x - 15.5, y - 15.5).length() / 16.0
			img.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.6)))
	soft_dot = ImageTexture.create_from_image(img)
	return soft_dot


func _particle_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = soft_texture()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	return m


## from/dir 是世界坐标；exclude 是射线要忽略的 RID（玩家自己）
func shoot(from: Vector3, dir: Vector3, exclude: Array[RID]) -> void:
	var space := get_viewport().get_world_3d().direct_space_state
	var origin := from
	var skip := exclude.duplicate()
	for pass_i in 4:                       # 最多穿 3 层玻璃
		var q := PhysicsRayQueryParameters3D.create(origin, from + dir * RANGE, MASK, skip)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return
		var col: Object = hit.collider
		if col.has_method("hit_pane"):
			var piece:MeshInstance3D=col.hit_pane(hit.position)
			if piece:
				_shatter(piece,hit.position,dir)
				piece.queue_free()
			skip.append(hit.rid)
			origin=hit.position+dir*0.01
			continue
		# 挡人的玻璃碰撞体（挂在玻璃网格下面）也当玻璃处理，子弹不会被它挡住
		var holder: Node = (col as Node).get_parent() if col is Node else null
		if not col.has_meta("glass") and holder and holder.has_meta("glass"):
			col.set_meta("glass", holder)
		if col.has_meta("glass"):
			var pane: MeshInstance3D = col.get_meta("glass")
			skip.append(hit.rid)
			if is_instance_valid(pane) and pane.visible:
				_shatter(pane, hit.position, dir)
				print("glass shattered at ", hit.position)
			origin = hit.position + dir * 0.01
			continue
		if col is RigidBody3D:
			var rb := col as RigidBody3D
			rb.sleeping = false
			rb.apply_central_impulse(dir * 3.5)
		_impact(hit.position, hit.normal, col)
		return


# ---------------------------------------------------------------- 玻璃
func _shatter(pane: MeshInstance3D, at: Vector3, dir: Vector3) -> void:
	var box := pane.get_aabb()
	var xf := pane.global_transform
	var mat: Material = _shard_mat
	# 找出玻璃平面的两条长边轴 a、b 和法线轴 n（本地坐标）
	var sizes := [box.size.x, box.size.y, box.size.z]
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var order := [0, 1, 2]
	order.sort_custom(func(i, j): return sizes[i] > sizes[j])
	var ea: Vector3 = axes[order[0]]
	var eb: Vector3 = axes[order[1]]
	var en: Vector3 = axes[order[2]]
	var wa: float = sizes[order[0]]
	var wb: float = sizes[order[1]]
	# 竖着的窗：b 轴尽量是竖直方向，残片才会“挂”在窗框上沿下沿
	if absf((xf.basis * ea).normalized().y) > absf((xf.basis * eb).normalized().y):
		var t := ea; ea = eb; eb = t
		var tw := wa; wa = wb; wb = tw
	var center := box.get_center()
	var local_hit := xf.affine_inverse() * at
	var hu := clampf((local_hit - center).dot(ea), -wa * 0.5, wa * 0.5)
	var hv := clampf((local_hit - center).dot(eb), -wb * 0.5, wb * 0.5)
	pane.visible = false
	for c in pane.get_children():
		if c is CollisionObject3D:
			c.queue_free()
	var plane := Basis(ea, eb, en)
	var parent := pane.get_parent()
	# 框边残片：四条边上各留几块尖角朝里的三角
	var edges := [[Vector2(0, -0.5), 0.0], [Vector2(0, 0.5), PI], [Vector2(-0.5, 0), -PI * 0.5], [Vector2(0.5, 0), PI * 0.5]]
	for e in edges:
		var side: Vector2 = e[0]
		var ang: float = e[1]
		var along := wa if side.y != 0.0 else wb
		var k := int(clampf(along / 0.35, 2, 6))
		for i in k:
			if randf() < 0.3:
				continue
			var t := (i + randf_range(0.2, 0.8)) / k - 0.5
			var p := Vector2(t * wa, side.y * wb) if side.y != 0.0 else Vector2(side.x * wa, t * wb)
			var sh := _tri(Vector3(randf_range(0.06, 0.28), randf_range(0.05, 0.25) * minf(1.0, minf(wa, wb) * 1.5), maxf(0.004, sizes[order[2]] * 0.6)), mat)
			var bas := plane * Basis(Vector3.BACK, ang + randf_range(-0.25, 0.25))
			var lp := center + ea * p.x + eb * p.y
			sh.transform = pane.transform * Transform3D(bas, lp + (bas * Vector3.UP) * sh.mesh.size.y * 0.45)
			parent.add_child(sh)
	# 掉下来的碎片：数量随面积，靠近弹着点的多、往子弹方向飞
	var area := wa * wb
	var count := int(clampf(area * 14.0, 8, 34))
	var push := dir.normalized()
	for i in count:
		var u := clampf(hu + randfn(0.0, wa * 0.3), -wa * 0.48, wa * 0.48)
		var v := clampf(hv + randfn(0.0, wb * 0.3), -wb * 0.48, wb * 0.48)
		var s := randf_range(0.04, 0.22) * minf(1.0, sqrt(area))
		var body := RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 1
		body.mass = 0.05
		body.angular_damp = 0.6
		var sh := _tri(Vector3(s, s * randf_range(0.6, 1.4), maxf(0.004, sizes[order[2]] * 0.6)), mat)
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(sh)
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(s * 0.8, s * 0.6, 0.01)
		cs.shape = bx
		body.add_child(cs)
		var lp := center + ea * u + eb * v
		body.transform = Transform3D(xf.basis.orthonormalized() * plane * Basis(Vector3.BACK, randf() * TAU), xf * lp)
		get_tree().current_scene.add_child(body)
		var near := 1.0 - clampf(Vector2(u - hu, v - hv).length() / maxf(wa, wb), 0.0, 1.0)
		body.linear_velocity = push * randf_range(0.5, 4.5) * (0.35 + near) + Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.8), randf_range(-0.6, 0.6))
		body.angular_velocity = Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
		_shards.append(body)
		get_tree().create_timer(randf_range(3.0, 4.5)).timeout.connect(_settle.bind(body))
	while _shards.size() > MAX_SHARDS:
		var old: Node3D = _shards.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	# 弹着点炸开一团亮晶晶的玻璃渣
	var g := CPUParticles3D.new()
	g.one_shot = true
	g.explosiveness = 1.0
	g.amount = 60
	g.lifetime = 1.1
	g.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.025
	q.material = _glint_mat
	g.mesh = q
	g.direction = Vector3(0, 0, -1)
	g.spread = 55.0
	g.initial_velocity_min = 1.5
	g.initial_velocity_max = 6.0
	g.gravity = Vector3(0, -9.8, 0)
	g.scale_amount_min = 0.5
	g.scale_amount_max = 1.5
	get_tree().current_scene.add_child(g)
	g.global_transform = Transform3D(Basis.looking_at(push), at)
	g.emitting = true
	get_tree().create_timer(1.6).timeout.connect(g.queue_free)
	_play3d(_glass_clips[randi() % _glass_clips.size()], xf * center, -2.0)


func _settle(body: RigidBody3D) -> void:
	# 落地后冻住，不再算物理，碎片留在地上
	if is_instance_valid(body):
		body.freeze = true


func _tri(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	pm.left_to_right = randf_range(0.15, 0.85)
	mi.mesh = pm
	mi.material_override = mat
	return mi


# ---------------------------------------------------------------- 弹孔和扬尘
func _impact(at: Vector3, normal: Vector3, col: Object) -> void:
	var snowy := at.y < 0.35 or normal.y > 0.8
	var dec := Decal.new()
	dec.texture_albedo = _hole_tex
	var s := randf_range(0.045, 0.07)
	dec.size = Vector3(s, 0.12, s)
	dec.distance_fade_enabled = true
	dec.distance_fade_begin = 25.0
	dec.distance_fade_length = 10.0
	var up := normal.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	# 打在杂物上的弹孔跟着杂物走，其他的挂在场景根下
	var host: Node = col if col is RigidBody3D else get_tree().current_scene
	host.add_child(dec)
	dec.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), at)
	_holes.append(dec)
	while _holes.size() > MAX_HOLES:
		var old: Node3D = _holes.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 16 if snowy else 12
	p.lifetime = 0.9
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (0.07 if snowy else 0.05)
	q.material = _snow_mat if snowy else _puff_mat
	p.mesh = q
	p.direction = Vector3.UP
	p.spread = 32.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 3.6
	p.gravity = Vector3(0, -3.5, 0)
	p.damping_min = 3.0
	p.damping_max = 5.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = grad
	get_tree().current_scene.add_child(p)
	p.global_transform = Transform3D(Basis(side, up, side.cross(up)), at + up * 0.02)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)
	_play3d(_hit_clip, at, -6.0)


func _play3d(clip: AudioStreamWAV, at: Vector3, db: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.bus = "SFX"
	a.stream = clip
	a.volume_db = db
	a.unit_size = 6.0
	a.pitch_scale = randf_range(0.93, 1.07)
	get_tree().current_scene.add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)


# ---------------------------------------------------------------- 合成音效
const RATE := 24000

func _make_glass_clip(rng: RandomNumberGenerator) -> AudioStreamWAV:
	# 一声脆响 + 一大把高频叮当（碎片落地），整体 1.1 秒
	var data := PackedFloat32Array()
	data.resize(int(RATE * 1.1))
	var hp := 0.0
	var prev := 0.0
	for i in data.size():
		var t := float(i) / RATE
		var n := rng.randf_range(-1, 1)
		hp = 0.86 * (hp + n - prev)
		prev = n
		data[i] = hp * exp(-t * 22.0) * 1.3
	for k in 40:
		var start := rng.randf_range(0.0, 0.85) * pow(rng.randf(), 0.6)
		var f := rng.randf_range(2600.0, 7800.0)
		var amp := rng.randf_range(0.08, 0.32) * (1.0 - start)
		var i0 := int(start * RATE)
		for i in int(0.09 * RATE):
			if i0 + i >= data.size():
				break
			var t := float(i) / RATE
			data[i0 + i] += sin(TAU * f * t) * exp(-t * 55.0) * amp
	return _wav(data)


func _make_hit_clip(rng: RandomNumberGenerator) -> AudioStreamWAV:
	# 子弹打到墙/地：短促的闷响加一点碎屑声
	var data := PackedFloat32Array()
	data.resize(int(RATE * 0.22))
	var lp := 0.0
	for i in data.size():
		var t := float(i) / RATE
		var n := rng.randf_range(-1, 1)
		lp += (n - lp) * 0.25
		data[i] = (lp * 1.6 * exp(-t * 30.0) + n * 0.35 * exp(-t * 70.0) + sin(TAU * 140.0 * t) * 0.5 * exp(-t * 40.0))
	return _wav(data)


func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1, 1) * 32000))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = bytes
	return clip
