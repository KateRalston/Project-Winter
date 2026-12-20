extends RefCounted

const WIDTH := 10
const BAG_ROWS := 7
const LIMIT := 24.0
var items: Array[Dictionary] = []
var unlimited := false

func weight() -> float:
	var kg := 0.0
	for item in items:
		kg += item.kg
	return kg

func rows() -> int:
	if not unlimited:
		return BAG_ROWS
	var used := 0
	for item in items:
		used = maxi(used,item.pos.y+footprint(item,item.turned).y)
	return maxi(BAG_ROWS,used+3)

static func footprint(item:Dictionary, turned:bool) -> Vector2i:
	var sz:Vector2i=item.size
	return Vector2i(sz.y,sz.x) if turned else sz

func contains(item:Dictionary) -> bool:
	return items.any(func(other):return is_same(other,item))

func can_place(item:Dictionary, at:Vector2i, turned:bool) -> bool:
	var sz:=footprint(item,turned)
	if at.x<0 or at.y<0 or at.x+sz.x>WIDTH or at.y+sz.y>rows():
		return false
	if not unlimited and not contains(item) and weight()+item.kg>LIMIT+0.0001:
		return false
	var rect:=Rect2i(at,sz)
	for other in items:
		if not is_same(item,other) and rect.intersects(Rect2i(other.pos,footprint(other,other.turned))):
			return false
	return true

func find_slot(item:Dictionary, turned:bool) -> Vector2i:
	for y in rows():
		for x in WIDTH:
			if can_place(item,Vector2i(x,y),turned):return Vector2i(x,y)
	return Vector2i(-1,-1)

func remove(item:Dictionary) -> bool:
	for index in items.size():
		if is_same(items[index],item):
			items.remove_at(index)
			return true
	return false

func place(item:Dictionary, at:Vector2i, turned:bool, origin = null) -> bool:
	if not can_place(item,at,turned):return false
	if origin!=null and origin!=self and not origin.remove(item):return false
	if not contains(item):items.append(item)
	item.pos=at
	item.turned=turned
	return true

func add(item:Dictionary, origin = null) -> bool:
	for turned in [item.turned,not item.turned]:
		var at:=find_slot(item,turned)
		if at.x>=0:return place(item,at,turned,origin)
	return false

