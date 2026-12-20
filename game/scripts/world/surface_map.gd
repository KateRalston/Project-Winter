extends RefCounted
## 地面材质表：给脚步声用。合批前把所有"平铺在地上"的零件（地板、地毯、瓷砖、路面、人行道、雪堆顶……）
## 的水平范围、顶面高度和材质记下来，按 8 米格子存。查询时取脚下最高的、顶面不高于脚底的那一块。
## 地板饰面本身没有碰撞（踩的是整块大地面），所以只能靠这张表知道脚下是什么。

const CELL := 8.0
static var _grid := {}
static var _tpl := {}      # 写字楼楼层模板 id → [[本地矩形, 顶面高度, 材质], ...]
static var _roots := []    # [[复制出来的楼层节点, 模板条目]]

static func clear() -> void:
	_grid.clear()

## xf：零件的全局变换；box：零件的本地包围盒
static func add(xf: Transform3D, box: AABB, mat: Material) -> void:
	var g := xf * box
	if g.size.y > 0.4 or g.size.x * g.size.z < 0.25:
		return
	# 只收朝上的薄板（斜放的坡道、竖着的薄板不要）
	if absf(xf.basis.y.normalized().y) < 0.9:
		return
	var entry := [Rect2(g.position.x, g.position.z, g.size.x, g.size.z), g.end.y, mat]
	for cx in range(floori(g.position.x / CELL), floori(g.end.x / CELL) + 1):
		for cz in range(floori(g.position.z / CELL), floori(g.end.z / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append(entry)

## 模板（楼层原型，不在真实位置上）的地面先记在模板名下，复制出来摆好以后用 add_root 登记
static func add_template(root: Node, xf: Transform3D, box: AABB, mat: Material) -> void:
	var g := xf * box
	if g.size.y > 0.4 or g.size.x * g.size.z < 0.25 or absf(xf.basis.y.normalized().y) < 0.9:
		return
	var list: Array = _tpl.get_or_add(root.get_instance_id(), [])
	list.append([Rect2(g.position.x, g.position.z, g.size.x, g.size.z), g.end.y, mat])

static func add_root(node: Node3D, template: Node) -> void:
	var list: Array = _tpl.get(template.get_instance_id(), [])
	if not list.is_empty():
		_roots.append([node, list])

## 脚下的材质；没有记录时返回 null
static func at(p: Vector3) -> Material:
	var best: Material = null
	var top := -INF
	var pt := Vector2(p.x, p.z)
	for e in _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		var y: float = e[1]
		if y > p.y + 0.2 or y < p.y - 0.5 or y <= top:
			continue
		if (e[0] as Rect2).has_point(pt):
			top = y
			best = e[2]
	for i in range(_roots.size() - 1, -1, -1):
		var r: Array = _roots[i]
		if not is_instance_valid(r[0]) or not (r[0] as Node3D).is_inside_tree():
			_roots.remove_at(i)
			continue
		var n := r[0] as Node3D
		if not n.visible:
			continue
		var lp := n.global_transform.affine_inverse() * p
		var lpt := Vector2(lp.x, lp.z)
		for e in r[1]:
			var y: float = e[1]
			if y > lp.y + 0.2 or y < lp.y - 0.5 or y <= top:
				continue
			if (e[0] as Rect2).has_point(lpt):
				top = y
				best = e[2]
	return best
