extends RefCounted
const SurfaceMap := preload("res://scripts/world/surface_map.gd")
const SnowGrow = preload("res://scripts/world/snow_grow.gd")

# 按街区小格合并静态零件。保留透明排序，门、尾门和刚体独立更新。
const CELL := Vector3(24,12,24)
const BIG := Vector3(2,1,2)      # 室外大块（墙、立面、路面）用 48 米的大格子合批：本来就不设可见距离，格子大点能少一半绘制次数
const INDOOR_RANGE := 55.0     # 屋里的东西只有走近、透过窗户才看得见
static var _zones := []         # [世界→区域本地 变换, 半尺寸]
## 合批用的 CPU 端网格数据（展开成不带索引的三角形）：[顶点, 法线, UV 或 null]。
## 以前每个零件都用 SurfaceTool.append_from，要从显卡把网格读回来，4.6 万个零件要 6 秒多。
static var cpu := {}
static var _cube := []
static var _free_us := 0
static var _verts := 0
static var tally := {}
static var _snow_us := 0
static var _snow_n := 0
static var _snow_v := 0

## 1×1×1 的方块（和 BoxMesh 一样的面和 UV 排布），按尺寸缩放就是任意 BoxMesh
static func _unit_cube() -> Array:
	if _cube.is_empty():
		var b := BoxMesh.new()
		_cube = _expand(b.get_mesh_arrays())
	return _cube

static func _expand(arr: Array) -> Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv = arr[Mesh.ARRAY_TEX_UV]
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx == null or (idx as PackedInt32Array).is_empty():
		return [v, n, uv]
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ouv := PackedVector2Array()
	var count: int = idx.size()
	ov.resize(count)
	on.resize(count)
	if uv != null:
		ouv.resize(count)
	for i in count:
		var k: int = idx[i]
		ov[i] = v[k]
		on[i] = n[k]
		if uv != null:
			ouv[i] = uv[k]
	return [ov, on, ouv if uv != null else null]

## 零件在合批里的数据：[顶点, 法线, UV] 已经变换到合批坐标
static func _part_arrays(mi: MeshInstance3D) -> Array:
	var mesh := mi.mesh
	if mesh is BoxMesh:
		var bm := mesh as BoxMesh
		if bm.subdivide_width == 0 and bm.subdivide_height == 0 and bm.subdivide_depth == 0:
			return [_unit_cube(), bm.size]
	if mesh is CylinderMesh:
		var cm := mesh as CylinderMesh
		var key := "cyl|%.4f|%.4f|%.4f|%d|%d|%s|%s" % [cm.top_radius, cm.bottom_radius, cm.height, cm.radial_segments, cm.rings, cm.cap_top, cm.cap_bottom]
		if not cpu.has(key):
			cpu[key] = _expand(cm.get_mesh_arrays())
		return [cpu[key], Vector3.ONE]
	if not cpu.has(mesh):
		cpu[mesh] = _expand(mesh.surface_get_arrays(0))
	return [cpu[mesh], Vector3.ONE]

## BoxMesh 的包围盒直接按尺寸算，不去触发网格生成（合批掉的方块从头到尾都不用生成网格）
static func _aabb(mi: MeshInstance3D) -> AABB:
	if mi.mesh is BoxMesh:
		var s: Vector3 = (mi.mesh as BoxMesh).size
		return AABB(-s * 0.5, s)
	return mi.get_aabb()

## 收集室内区域（平房、别墅、店里那些 collision_mask=2 的盒形 Area3D）
static func _collect_zones(root: Node) -> void:
	for node in root.find_children("*", "Area3D", true, false):
		var area := node as Area3D
		if area.collision_mask & 2 == 0:
			continue
		for c in area.get_children():
			var cs := c as CollisionShape3D
			if cs and cs.shape is BoxShape3D:
				var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5 + Vector3(0.35, 0.3, 0.35)
				var zone := [cs.global_transform.affine_inverse(), half, (cs.shape as BoxShape3D).size * 0.5]
				_zones.append(zone)
				# 按 16 米格子登记，查询时只看所在格子里的区域
				var box: AABB = cs.global_transform * AABB(-half, half * 2.0)
				for gx in range(floori(box.position.x / 16.0), floori(box.end.x / 16.0) + 1):
					for gz in range(floori(box.position.z / 16.0), floori(box.end.z / 16.0) + 1):
						var k := Vector2i(gx, gz)
						if not _grid.has(k):
							_grid[k] = []
						_grid[k].append(zone)

static var _grid := {}

## 整个零件都在某个室内区域里才算室内（只看中心点会把外墙也算进去：外墙中心正好落在区域边上，
## 结果离开 55 米外墙就被隐藏，远远看去只剩屋里的家具）。区域四周只放宽 0.15 米（贴在外墙内侧的墙纸算室内）。
const IN_PAD := Vector3(0.06, 0.3, 0.06)
static func _indoor_box(xf: Transform3D, box: AABB) -> bool:
	var c := xf * box.get_center()
	for z in _grid.get(Vector2i(floori(c.x / 16.0), floori(c.z / 16.0)), []):
		var lb: AABB = (z[0] as Transform3D) * xf * box
		var e: Vector3 = z[2] + IN_PAD
		if lb.position.x >= -e.x and lb.position.y >= -e.y and lb.position.z >= -e.z and lb.end.x <= e.x and lb.end.y <= e.y and lb.end.z <= e.z:
			return true
	return false

static func _indoor(p: Vector3) -> bool:
	for z in _grid.get(Vector2i(floori(p.x / 16.0), floori(p.z / 16.0)), []):
		var l: Vector3 = z[0] * p
		var e: Vector3 = z[1]
		if absf(l.x) <= e.x and absf(l.y) <= e.y and absf(l.z) <= e.z:
			return true
	return false

## surf：1 = 平铺零件登记进地面材质表（脚步声用）；2 = 这是楼层模板，记在模板名下；0 = 不登记
static func build(street: Node3D, template:=false, outdoor:=false, surf:=1, add_occluders:=true) -> void:
	street.get_viewport().use_occlusion_culling=true
	if not template:
		_zones.clear()
		_grid.clear()
		_collect_zones(street)
	var T0 := Time.get_ticks_usec()
	var groups := {}
	var casters:={}
	var debug_batches:=OS.get_environment("SB_DEBUG")!=""
	var inverse := street.global_transform.affine_inverse()
	_wgrid.clear()
	_wbig.clear()
	_ogrid.clear()
	_obig.clear()
	var cands := []
	var snow_mat: StandardMaterial3D = null
	for node in street.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh or not mi.is_visible_in_tree():
			continue
		var wb := inverse * mi.global_transform * _aabb(mi)
		_index_occ(wb)
		if SnowGrow.grows(mi.material_override):
			snow_mat = mi.material_override
			continue
		_index_wall(wb)
		if not template and mi.mesh is BoxMesh and mi.get_parent() == street:
			cands.append([mi, wb])
	if snow_mat and not template:
		_auto_snow(street, inverse, cands, snow_mat)
	for node in street.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh or mi.mesh.get_surface_count() != 1 or not mi.is_visible_in_tree() or mi.has_meta("switch_bulb") or mi.has_meta("glass") or mi.has_meta("dynamic_visual"):
			continue
		if surf == 1 and mi.material_override:
			SurfaceMap.add(mi.global_transform, _aabb(mi), mi.material_override)
		elif surf == 2 and mi.material_override:
			SurfaceMap.add_template(street, mi.global_transform, _aabb(mi), mi.material_override)
		var material := mi.material_override as StandardMaterial3D
		if not material or material.next_pass:
			continue
		# 半透明的（窗纱、冰柱）也合批：成千上万块各画一次太贵；它们互相很少前后叠着，合在一起看不出排序问题
		var see_through := material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		if see_through:
			if material.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA and material.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				continue
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 挂在会动的刚体/门/车下面的不合批；不带脚本的普通 StaticBody3D（路灯杆、消防栓、车站立柱……）永远不动，可以合
		var parent := mi.get_parent()
		var movable := false
		while parent != street:
			if parent is PhysicsBody3D and (parent.get_class() != "StaticBody3D" or parent.get_script() != null):
				movable = true
				break
			if String(parent.name).contains("Lift") or String(parent.name).contains("Shuttle") or String(parent.name).contains("Train"):
				movable = true
				break
			parent = parent.get_parent()
		if movable:
			continue
		# 仅以完整、不透明的静止盒体内部作为遮挡体；窗口、门和玻璃均保留视线。
		var box := _aabb(mi)
		if add_occluders and mi.mesh is BoxMesh and not see_through:
			var sz := box.size
			if (sz.y>1.75 and maxf(sz.x,sz.z)>3.6 and minf(sz.x,sz.z)>0.11) or (template and sz.y>0.19 and minf(sz.x,sz.z)>3.2):
				var occ := OccluderInstance3D.new()
				var hull := BoxOccluder3D.new()
				hull.size=sz-Vector3.ONE*0.06
				occ.occluder=hull
				occ.transform=inverse*mi.global_transform
				street.add_child(occ)
		if not template and box.size.length_squared() > 1600.0:
			continue
		var xf := inverse * mi.global_transform
		if not xf.basis.get_scale().is_equal_approx(Vector3.ONE):
			continue
		var cell := Vector3i((xf.origin / CELL).floor())
		var inside := not outdoor and _indoor_box(mi.global_transform, box)
		# 需要切线的材质（有法线贴图、又不是三平面映射）走旧的 SurfaceTool 路子
		var slow: bool = material.normal_enabled and not material.uv1_triplanar
		var fmt = ((mi.mesh as ArrayMesh).surface_get_format(0) if mi.mesh is ArrayMesh else mi.mesh.get_class()) if slow else "fast"
		if inside and OS.get_environment("INDOOR_DEBUG") != "":
			var nm := ""
			if "_mats" in street:
				for k in street._mats:
					if street._mats[k] == material: nm = k
			tally["IN|" + nm] = tally.get("IN|" + nm, 0) + 1
		# 按零件大小分级：小零件远了根本看不清，单独合批、远了不画（远处每帧少画成千上万个小东西）
		var big := maxf(box.size.x, maxf(box.size.y, box.size.z))
		var cls := 1 if big < 0.35 else (2 if big < 1.2 else 0)
		if cls == 0 and not inside:
			cls = 3
			cell = Vector3i((xf.origin / (CELL * BIG)).floor())
		var key := [cell, material, mi.material_overlay, fmt, mi.cast_shadow, inside, cls]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	var T1 := Time.get_ticks_usec()
	_tune_unbatched(street)
	_merge_movables(street)
	var T2 := Time.get_ticks_usec()
	var nslow := 0
	for key in groups:
		if key[3] != "fast": nslow += groups[key].size()
	for key in groups:
		var parts: Array = groups[key]
		if parts.size() < 2:
			# 这一格里只有一块这种材质：不合批，但可见距离照合批的规矩来（屋里的东西远了不画）
			var lone: MeshInstance3D = parts[0]
			if lone.visibility_range_end == 0.0:
				if key[5]:
					lone.layers = 2
					lone.visibility_range_end = [INDOOR_RANGE, 30.0, 45.0][key[6]]
				elif key[6] == 1 or key[6] == 2:
					lone.visibility_range_end = 60.0 if key[6] == 1 else 120.0
				lone.visibility_range_end_margin = 4.0
			var lone_vr: float = key[1].get_meta("vis_range", 0.0)
			if lone_vr > 0.0:
				lone.visibility_range_end = lone_vr if lone.visibility_range_end == 0.0 else minf(lone.visibility_range_end, lone_vr)
			continue
		var center := Vector3(key[0]) * (CELL * BIG if key[6] == 3 else CELL)
		var batch := MeshInstance3D.new()
		if key[3] == "fast":
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var uvs := PackedVector2Array()
			var grow: bool = SnowGrow.grows(key[1])
			var cols := PackedColorArray()
			for part: MeshInstance3D in parts:
				var xf := inverse * part.global_transform
				xf.origin -= center
				if grow and part.mesh is BoxMesh:
					# 积雪方块换成自然雪堆（中间厚、边缘圆、表面起伏、靠墙堆高）
					var bs: Vector3 = (part.mesh as BoxMesh).size
					var _ts := Time.get_ticks_usec()
					var pil: Array = SnowGrow.pillow(bs, xf, part.global_transform, _wall_dir(inverse * part.global_transform, bs))
					_snow_us += Time.get_ticks_usec() - _ts
					_snow_n += 1
					_snow_v += (pil[0] as PackedVector3Array).size()
					verts.append_array(pil[0])
					norms.append_array(pil[1])
					cols.append_array(pil[2])
					var blank := PackedVector2Array()
					blank.resize((pil[0] as PackedVector3Array).size())
					uvs.append_array(blank)
					continue
				var pa := _part_arrays(part)
				var src: Array = pa[0]
				if debug_batches:
					var nm: String = part.mesh.get_class()
					if part.mesh is ArrayMesh: nm = "bevel" if part.mesh.resource_name == "" else part.mesh.resource_name
					var vc: int = (src[0] as PackedVector3Array).size()
					if part.mesh is ArrayMesh: nm += str(vc)
					tally[nm] = tally.get(nm, 0) + vc
					if not tally.has(nm + "@"): tally[nm + "@"] = str(part.get_path()).right(90)
				var sc: Vector3 = pa[1]
				var full := Transform3D(xf.basis * Basis.from_scale(sc), xf.origin)
				verts.append_array(full * (src[0] as PackedVector3Array))
				norms.append_array(Transform3D(xf.basis, Vector3.ZERO) * (src[1] as PackedVector3Array))
				if grow:
					# 积雪：方块/圆柱零件顶上的顶点标 r=1（着色器只把这些往上推），别的网格不动
					var box_like: bool = part.mesh is BoxMesh or part.mesh is CylinderMesh
					for v: Vector3 in (src[0] as PackedVector3Array):
						cols.append(Color(1.0 if box_like and v.y > 0.0 else 0.0, 0.0, 0.0, 0.0))
				if src[2] != null:
					uvs.append_array(src[2])
				else:
					var pad := PackedVector2Array()
					pad.resize((src[0] as PackedVector3Array).size())
					uvs.append_array(pad)
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_TEX_UV] = uvs
			if grow:
				arr[Mesh.ARRAY_COLOR] = cols
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			_verts += verts.size()
			batch.mesh = am
			# 不透明静态表面按原空间格共用深度几何，雪的顶点位移保留原路径。
			if not grow and key[4]==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and not key[5] and key[6]==3:
				var entry:Array=casters.get_or_add(key[0],[PackedVector3Array(),[]])
				entry[0].append_array(verts)
				entry[1].append(batch)
		else:
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for part: MeshInstance3D in parts:
				var xf := inverse * part.global_transform
				xf.origin -= center
				tool.append_from(part.mesh, 0, xf)
			batch.mesh = tool.commit()
		batch.material_override = key[1]
		if SnowGrow.grows(key[1]) and key[3] == "fast":
			batch.material_override = SnowGrow.material(key[1])
			batch.extra_cull_margin = 0.3
		batch.material_overlay = key[2]
		batch.cast_shadow = key[4]
		batch.position = center
		if key[5]:
			batch.layers = 2
			batch.visibility_range_end = [INDOOR_RANGE, 30.0, 45.0][key[6]]
			batch.visibility_range_end_margin = 4.0
		elif key[6] == 1 or key[6] == 2:
			batch.visibility_range_end = 60.0 if key[6] == 1 else 120.0   # 按格子中心算距离，格子半宽 12 米，留足余量
			batch.visibility_range_end_margin = 6.0
		# 材质自己带的可见距离（车底机械这种只有凑近才看得见的东西）
		var mat_vr: float = key[1].get_meta("vis_range", 0.0)
		if mat_vr > 0.0:
			batch.visibility_range_end = mat_vr if batch.visibility_range_end == 0.0 else minf(batch.visibility_range_end, mat_vr)
			batch.visibility_range_end_margin = 4.0
		var _tf := Time.get_ticks_usec()
		street.add_child(batch)
		for part: MeshInstance3D in parts:
			part.mesh = null
			if part.get_child_count() == 0:
				if template: part.free()
				else: part.queue_free()
		_free_us += Time.get_ticks_usec() - _tf
	for entry in casters.values():
		if entry[1].size()<4:continue
		var data:=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=entry[0]
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		var shadow:=MeshInstance3D.new()
		shadow.mesh=mesh
		shadow.position=entry[1][0].position
		shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		street.add_child(shadow)
		for original in entry[1]:original.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow_leftovers(street, inverse)
	if debug_batches:
		print("SB snow pieces ", _snow_n, " verts ", _snow_v, " ms ", _snow_us / 1000)
		_snow_n = 0
		_snow_v = 0
		_snow_us = 0
		print("SB collect ", (T1-T0)/1000, " tune ", (T2-T1)/1000, " build ", (Time.get_ticks_usec()-T2)/1000, " slow parts ", nslow, " free ", _free_us / 1000, " verts ", _verts)
	_free_us = 0
	_verts = 0


## 会动的整件东西（能撞倒的路灯/消防栓、能推动的杂物）不能并进街区大网格，
## 但它自己的零件可以按材质合成几块，挂回它自己身上：倒下、被推走时照样整体动，绘制次数少一大截。
static func _merge_movables(root: Node3D) -> void:
	for node in root.find_children("*", "PhysicsBody3D", true, false):
		var body := node as PhysicsBody3D
		if body is RigidBody3D or (body.is_in_group("breakaway")):
			_merge_local(body)

static func _merge_local(owner: Node3D) -> void:
	var inv := owner.global_transform.affine_inverse()
	var groups := {}
	for n in owner.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.mesh or mi.mesh.get_surface_count() != 1 or mi.has_meta("glass") or mi.has_meta("switch_bulb") or not mi.visible:
			continue
		var m := mi.material_override as StandardMaterial3D
		if not m or m.next_pass or SnowGrow.grows(m):
			continue
		var p := mi.get_parent()
		var ok := true
		while p != owner:
			if p is PhysicsBody3D or p.get_script() != null:
				ok = false
				break
			p = p.get_parent()
		if not ok:
			continue
		var key := [m, mi.material_overlay, mi.cast_shadow]
		groups.get_or_add(key, []).append(mi)
	for key in groups:
		var parts: Array = groups[key]
		if parts.size() < 2:
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var far := 0.0
		for part: MeshInstance3D in parts:
			var xf := inv * part.global_transform
			var pa := _part_arrays(part)
			var src: Array = pa[0]
			var sc: Vector3 = pa[1]
			verts.append_array(Transform3D(xf.basis * Basis.from_scale(sc), xf.origin) * (src[0] as PackedVector3Array))
			var nb := xf.basis.inverse().transposed()
			var nn := Transform3D(nb, Vector3.ZERO) * (src[1] as PackedVector3Array)
			if not xf.basis.get_scale().is_equal_approx(Vector3.ONE):
				for i in nn.size():
					nn[i] = nn[i].normalized()
			norms.append_array(nn)
			if src[2] != null:
				uvs.append_array(src[2])
			else:
				var pad := PackedVector2Array()
				pad.resize((src[0] as PackedVector3Array).size())
				uvs.append_array(pad)
			far = maxf(far, part.visibility_range_end)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var merged := MeshInstance3D.new()
		merged.mesh = am
		merged.material_override = key[0]
		merged.material_overlay = key[1]
		merged.cast_shadow = key[2]
		merged.visibility_range_end = far
		merged.visibility_range_end_margin = 4.0
		owner.add_child(merged)
		for part: MeshInstance3D in parts:
			part.mesh = null
			if part.get_child_count() == 0:
				part.queue_free()


## 不能合批的东西少花点力气：玻璃和透明物不投影子（玻璃投黑影本来就不对）；
## 能推动的小杂物（整体不到 1.6 米）70 米外不画——暴雪里那么远本来就看不见。
static func _tune_unbatched(root: Node3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var m := mi.material_override as BaseMaterial3D
		if mi.has_meta("glass") or (m and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 门（会动的刚体）：零件多，80 米外不画
	for node in root.find_children("*", "AnimatableBody3D", true, false):
		for n in (node as Node).find_children("*", "MeshInstance3D", true, false):
			var dm := n as MeshInstance3D
			if dm.visibility_range_end == 0.0:
				dm.visibility_range_end = 80.0
				dm.visibility_range_end_margin = 5.0
	for node in root.find_children("*", "RigidBody3D", true, false):
		var body := node as RigidBody3D
		var meshes := body.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty() or meshes.size() > 40:
			continue
		var box := AABB()
		var first := true
		for n in meshes:
			var mi := n as MeshInstance3D
			if not mi.mesh:
				continue
			var b := body.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		if not first and box.size.length() < 1.6:
			# 罐头、瓶子这种巴掌大的 35 米外就看不清了；椅子、纸箱 60 米
			var far := 35.0 if box.size.length() < 0.6 else 60.0
			for n in meshes:
				(n as MeshInstance3D).visibility_range_end = far
				(n as MeshInstance3D).visibility_range_end_margin = 4.0


## 没合批的积雪方块（单独一块的、车顶等刚体上的）：同样换成自然雪堆，网格在自己的本地坐标里
static func _snow_leftovers(root: Node3D, inverse: Transform3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var m := mi.material_override as StandardMaterial3D
		if not SnowGrow.grows(m):
			continue
		if mi.mesh is BoxMesh:
			var bs: Vector3 = (mi.mesh as BoxMesh).size
			var pil: Array = SnowGrow.pillow(bs, Transform3D.IDENTITY, mi.global_transform, _wall_dir(inverse * mi.global_transform, bs))
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = pil[0]
			arr[Mesh.ARRAY_NORMAL] = pil[1]
			arr[Mesh.ARRAY_COLOR] = pil[2]
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mi.mesh = am
		elif not mi.mesh is CylinderMesh:
			continue        # 地上的雪堆、雪脊（原点在底部）保持原样
		mi.material_override = SnowGrow.material(m)
		mi.extra_cull_margin = 0.3


## 墙的索引：高过 0.4 米的东西（墙、窗玻璃、墙板）按 1 米的水平格子登记包围盒，给积雪找"靠墙的一侧"
static var _wgrid := {}
static var _wbig := []

static func _index_wall(box: AABB) -> void:
	if box.size.y < 0.4:
		return
	var x0 := floori(box.position.x)
	var x1 := floori(box.end.x)
	var z0 := floori(box.position.z)
	var z1 := floori(box.end.z)
	if (x1 - x0 + 1) * (z1 - z0 + 1) > 300:
		_wbig.append(box)
		return
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var k := Vector2i(gx, gz)
			if not _wgrid.has(k):
				_wgrid[k] = []
			_wgrid[k].append(box)

static func _in_wall(p: Vector3) -> bool:
	for box: AABB in _wgrid.get(Vector2i(floori(p.x), floori(p.z)), []):
		if box.has_point(p):
			return true
	for box: AABB in _wbig:
		if box.has_point(p):
			return true
	return false

## 窄条积雪（窗台、檐口、门头）两条长边外侧各探几个点，只有一侧碰到墙，就往那一侧堆高
static func _wall_dir(xr: Transform3D, s: Vector3) -> Vector3:
	var narrow := minf(s.x, s.z)
	var long := maxf(s.x, s.z)
	if narrow > 0.9 or long < narrow * 1.5:
		return Vector3.ZERO
	var ax := Vector3.RIGHT if s.x < s.z else Vector3.BACK
	var al := Vector3.BACK if s.x < s.z else Vector3.RIGHT
	var hit := [false, false]
	for k in 2:
		var sgn := -1.0 if k == 0 else 1.0
		for f in [-0.3, 0.0, 0.3]:
			if _in_wall(xr * (ax * sgn * (narrow * 0.5 + 0.07) + al * f * long + Vector3.UP * (s.y * 0.5 + 0.12))):
				hit[k] = true
				break
	if hit[0] == hit[1]:
		return Vector3.ZERO
	return ax * (1.0 if hit[1] else -1.0)


## 室外所有东西都要有自然积雪（用户要求）：街道上每个静止的方块，顶面朝上、正上方 12 米内什么都没有挡着
## （屋里有天花板、雨棚下、高架轨道下都不算露天），就在顶上盖一块雪，合批时变成自然雪堆。
## 已经有雪的地方（雪块本身也登记在遮挡索引里）不重复盖；贴地的路面、人行道不盖。
static var _ogrid := {}
static var _obig := []

static func _index_occ(box: AABB) -> void:
	if box.end.y < 0.25:
		return
	var x0 := floori(box.position.x)
	var x1 := floori(box.end.x)
	var z0 := floori(box.position.z)
	var z1 := floori(box.end.z)
	if (x1 - x0 + 1) * (z1 - z0 + 1) > 300:
		_obig.append(box)
		return
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var k := Vector2i(gx, gz)
			if not _ogrid.has(k):
				_ogrid[k] = []
			_ogrid[k].append(box)

## p 这个点的正上方（从 top 往上 12 米）有没有东西
static func _roofed(p: Vector3, top: float) -> bool:
	for list in [_ogrid.get(Vector2i(floori(p.x), floori(p.z)), []), _obig]:
		for b: AABB in list:
			if b.end.y > top + 0.01 and b.position.y < top + 12.0 \
					and p.x > b.position.x + 0.001 and p.x < b.end.x - 0.001 \
					and p.z > b.position.z + 0.001 and p.z < b.end.z - 0.001:
				return true
	return false

static func _auto_snow(street: Node3D, inverse: Transform3D, cands: Array, snow: StandardMaterial3D) -> void:
	var added := 0
	for c in cands:
		var mi: MeshInstance3D = c[0]
		var wb: AABB = c[1]
		var m := mi.material_override as StandardMaterial3D
		if not m or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mi.has_meta("glass"):
			continue
		var xf := inverse * mi.global_transform
		if xf.basis.y.dot(Vector3.UP) < 0.999 or not xf.basis.get_scale().is_equal_approx(Vector3.ONE):
			continue
		var sz: Vector3 = (mi.mesh as BoxMesh).size
		var narrow := minf(sz.x, sz.z)
		if wb.end.y < 0.25 or narrow < 0.05 or sz.x * sz.z > 200.0:
			continue
		var along := Vector3(0.35 * sz.x, 0, 0) if sz.x > sz.z else Vector3(0, 0, 0.35 * sz.z)
		var top := Vector3.UP * sz.y * 0.5
		var open := true
		for probe in [top, top + along, top - along]:
			var p: Vector3 = xf * probe
			if _roofed(p, wb.end.y) or _indoor(street.global_transform * p):
				open = false
				break
		if not open:
			continue
		var t := 0.08 if narrow > 3.0 else clampf(narrow * 0.3, 0.015, 0.06)
		var cap := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(sz.x, t, sz.z)
		cap.mesh = bm
		cap.material_override = snow
		cap.transform = xf * Transform3D(Basis.IDENTITY, Vector3.UP * (sz.y * 0.5 + t * 0.5 - 0.004))
		street.add_child(cap)
		_index_occ(inverse * cap.global_transform * AABB(-bm.size * 0.5, bm.size))
		added += 1
	if OS.get_environment("SB_DEBUG")!="":
		print("SB auto snow ", added, " of ", cands.size())
