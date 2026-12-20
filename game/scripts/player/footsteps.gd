extends Node
## 主角的脚步声：按脚下踩的东西换声音（雪、沥青/水泥、木地板、地毯、瓷砖、铁板）。
## 声音素材：Kenney「Impact Sounds」（CC0，kenney.nl），放在 res://sounds/footsteps/。
## 判断地面：从脚下往下打一条射线，看打到的碰撞体属于哪个零件、零件用的是什么材质。
## 合批后零件的网格被清空，但带碰撞的零件节点和它的 material_override 还在，所以照样能查到。

const DIR := "res://sounds/footsteps/"
const SurfaceMap := preload("res://scripts/world/surface_map.gd")
const SETS := {
	"snow": ["footstep_snow_%03d", -7.0, 1.0],
	"concrete": ["footstep_concrete_%03d", -9.0, 1.0],
	"wood": ["footstep_wood_%03d", -8.0, 1.0],
	"carpet": ["footstep_carpet_%03d", -12.0, 0.86],   # 压低音量、降调：原来太炸，高频削掉后更闷更软
	"tile": ["footstep_concrete_%03d", -9.0, 1.16],      # 瓷砖、大理石：水泥的声音调高，更脆
	"metal": ["impactMetal_light_%03d", -15.0, 1.0],     # 铁板、钢格栅
	"plate": ["impactPlate_light_%03d", -14.0, 0.9],     # 薄铁皮（货车厢、铁皮顶）
}

var player: CharacterBody3D
var _streams := {}
var _audio: AudioStreamPlayer
var _last := {}
var _mat_names := {}
var _mat_scan := 0
var surface := "concrete"
var _normal_bus: StringName = &"Master"

func setup(p: CharacterBody3D) -> void:
	player = p
	for key in SETS:
		var list := []
		var base: String = SETS[key][0]
		for i in 5:
			var path := DIR + (base % i) + ".ogg"
			# 没经过编辑器导入时 load() 读不到，直接从文件解码 OGG
			var stream: AudioStream = load(path) if ResourceLoader.exists(path) else null
			if stream == null and FileAccess.file_exists(path):
				stream = AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(path))
			if stream:
				list.append(stream)
		_streams[key] = list
		if OS.get_environment("STEP_DEBUG") != "":
			print("STEPSET ", key, " ", list.size())
	_audio = AudioStreamPlayer.new()
	_audio.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_audio.max_polyphony = 3
	add_child(_audio)
	# 地毯专用的“软”通道：低通滤波削掉高频的嘶嘶声
	if AudioServer.get_bus_index("StepSoft") < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, "StepSoft")
		AudioServer.set_bus_send(b, _audio.bus)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 2600.0
		AudioServer.add_bus_effect(b, lp)
	_normal_bus = _audio.bus

## 走一步：loud 0~1（蹲着轻、冲刺重）
func step(loud := 0.6) -> void:
	if _audio == null:
		return
	surface = _detect()
	var indoor := _indoor()
	if OS.get_environment("STEP_DEBUG") != "":
		print("STEP ", surface, " indoor ", indoor, " loud ", loud)
	var list: Array = _streams.get(surface, [])
	if list.is_empty():
		list = _streams.get("concrete", [])
		if list.is_empty():
			return
	var i := randi() % list.size()
	if list.size() > 1 and i == _last.get(surface, -1):
		i = (i + 1) % list.size()
	_last[surface] = i
	_audio.stream = list[i]
	_audio.bus = &"StepSoft" if surface == "carpet" else _normal_bus
	var info: Array = SETS[surface]
	# 整体比原来大 4 dB；屋里没有风雪声盖着、又有墙面回声，再大 5 dB
	_audio.volume_db = info[1] + 4.0 + (5.0 if indoor else 0.0) + lerpf(-9.0, 3.0, loud)
	_audio.pitch_scale = info[2] * randf_range(0.93, 1.07) * lerpf(1.04, 0.97, loud)
	_audio.play()

## 落地：比一步重一点
func land(strength: float) -> void:
	step(clampf(0.7 + strength * 0.3, 0.0, 1.0))

## 头顶 8 米内有东西挡着 = 在屋里（车站雨棚下也算，那里回声也大）
func _indoor() -> bool:
	var from := player.global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 8.0, 1)
	q.exclude = [player.get_rid()]
	return not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _detect() -> String:
	var feet := player.global_position
	# 先查地面材质表（地板、地毯、瓷砖、马路这些装饰层没有自己的碰撞）
	var mat: Material = SurfaceMap.at(feet)
	var hit_y := -INF
	var node: Node = null
	var space := player.get_world_3d().direct_space_state
	var from := feet + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.9, player.collision_mask)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and not (hit.collider is StaticBody3D and (hit.collider as Node).get_child_count() == 1 and (hit.collider as Node).get_child(0) is CollisionShape3D and ((hit.collider as Node).get_child(0) as CollisionShape3D).shape is WorldBoundaryShape3D):
		node = hit.collider
		hit_y = (hit.position as Vector3).y
	# 碰到的是真实的东西（楼梯、货车厢、铁格栅……），而且比表里那块地面高，就以它为准
	if node and (mat == null or hit_y > feet.y - 0.08):
		var own := _mat_of(node)
		if own:
			mat = own
	if OS.get_environment("STEP_DEBUG") != "":
		print("  HIT ", (node.get_path() if node else "ground"), " mat ", (_name_of(mat) if mat else "none"))
	if mat == null:
		# 高架车站站台（高度约 8 米）的地面没登记材质：以前掉进“写字楼楼层 = 瓷砖”，
		# 声音被调高变脆，走一段还和水泥、雪混着换，听着很怪。按用户要求，站台统一用普通地板（木地板）的脚步声。
		if _on_platform(feet):
			return "wood"
		return "tile" if feet.y > 3.0 else "concrete"   # 写字楼楼层没登记到的地方
	var cls := _classify(mat)
	if (cls in ["concrete","tile"] or (cls == "snow" and _indoor())) and _on_platform(feet):
		return "wood"   # 站台上零散的水泥 / 瓷砖碰撞体也一样，整个站台只有一种声音
	return cls

func _on_platform(feet: Vector3) -> bool:
	return feet.y > 6.0 and feet.y < 10.0 and feet.x > 20.0 and feet.x < 70.0

## 碰撞体对应的零件材质：碰撞体挂在零件下面（_box），或者零件挂在碰撞体下面（家具、门）
func _mat_of(node: Node) -> Material:
	var probe := node
	for k in 3:
		if probe == null:
			break
		if probe is MeshInstance3D and (probe as MeshInstance3D).material_override:
			return (probe as MeshInstance3D).material_override
		probe = probe.get_parent()
	for c in node.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).material_override:
			return (c as MeshInstance3D).material_override
	return null

func _classify(mat: Material) -> String:
	var name := _name_of(mat)
	if name == "" and mat is ShaderMaterial:
		var sh := (mat as ShaderMaterial).shader
		if sh and sh.resource_path.ends_with("snow_grow.gdshader"):
			return "snow"
		return "concrete"
	if name.begins_with("snow"):
		return "snow"
	for w in ["concrete", "asphalt", "road", "sidewalk", "curb", "platform", "cement", "pavement"]:
		if name.contains(w):
			return "concrete"
	for w in ["carpet", "rug"]:
		if name.contains(w):
			return "carpet"
	for w in ["tile", "marble", "granite", "terrazzo", "checker", "porcelain", "stone", "linoleum"]:
		if name.contains(w):
			return "tile"
	for w in ["steel", "grate", "grating", "metal", "iron", "tread", "diamond", "alum", "chrome"]:
		if name.contains(w):
			return "metal"
	for w in ["garage", "corrugated"]:
		if name.contains(w):
			return "plate"
	if name.begins_with("fl_") or name.begins_with("f_"):
		return "wood"
	for w in ["floor", "wood", "plank", "laminate", "walnut", "oak", "pine", "beech", "parquet", "deck", "pallet"]:
		if name.contains(w):
			return "wood"
	return "concrete"

## 材质 → 材质名（街区、别墅各有一份材质缓存，反查一次，之后记住）
func _name_of(mat: Material) -> String:
	if _mat_names.has(mat):
		return _mat_names[mat]
	var street := get_tree().root.get_node_or_null("Main/Street")
	if street:
		var tables := []
		for holder in [street, street.get_node_or_null("Villa")]:
			if holder == null:
				continue
			for prop in ["_mats", "_ground_mats"]:
				if prop in holder:
					tables.append(holder.get(prop))
		var total := 0
		for t in tables:
			total += (t as Dictionary).size()
		if total != _mat_scan:
			_mat_scan = total
			for t in tables:
				for k in t:
					_mat_names[t[k]] = String(k)
	if not _mat_names.has(mat):
		_mat_names[mat] = mat.resource_name.to_lower()
	return _mat_names[mat]
