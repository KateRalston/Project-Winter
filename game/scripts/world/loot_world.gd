extends Node3D

const BUCKET := 4.0
const REACH := 2.35
var buckets:Dictionary = {}
var world_drops:Array[RigidBody3D]=[]
var rng:=RandomNumberGenerator.new()
var item_count:=0

func _ready():
	rng.randomize()

# 同一种商品在同一小区块内共用一次绘制。被拾取的实例单独移除。
func collect(root:Node) -> void:
	var batches:Dictionary={}
	for node in root.find_children("*","MeshInstance3D",true,false):
		if not node.has_meta("loot_item"):continue
		var mesh:=node as MeshInstance3D
		var item:Dictionary=mesh.get_meta("loot_item")
		mesh.remove_meta("loot_item")
		if item.get("fresh",false):continue   # 新鲜食物只做摆设
		if item.category in ["gear","tool","clean","repair"] and _is_home_furnishing(mesh):continue
		var part:=[mesh.mesh,mesh.material_override,Transform3D.IDENTITY]
		if not item.parts.is_empty():
			part=item.parts[0]
		else:item.parts=[[part[0],part[1],Transform3D(Basis.from_scale(mesh.global_basis.get_scale()),Vector3.ZERO)]]
		var record:Dictionary={"item":item,"xf":mesh.global_transform,"bounds":mesh.get_aabb(),"live":true,"collider":mesh.get_meta("loot_collider") if mesh.has_meta("loot_collider") else null}
		var holder:=mesh.get_parent()
		if holder is RigidBody3D:
			holder.set_meta("loot_item",item)
			world_drops.append(holder)
			item_count+=1
			continue
		var key:=_bucket(mesh.global_position)
		if not buckets.has(key):buckets[key]=[]
		buckets[key].append(record)
		var render_cell:=Vector3i((mesh.global_position/12.0).floor())
		var batch_key:=[render_cell,part[0],part[1]]
		if not batches.has(batch_key):batches[batch_key]=[]
		batches[batch_key].append(record)
		mesh.free()
		item_count+=1
	for key in batches:
		var records:Array=batches[key]
		var draw:=MultiMeshInstance3D.new()
		add_child(draw)
		draw.global_position=Vector3(key[0])*12.0+Vector3.ONE*6.0
		var multi:=MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.mesh=key[1]
		multi.instance_count=records.size()
		draw.multimesh=multi
		draw.material_override=key[2]
		draw.visibility_range_end=62.0
		draw.visibility_range_end_margin=5.0
		for i in records.size():
			var record:Dictionary=records[i]
			multi.set_instance_transform(i,draw.global_transform.affine_inverse()*record.xf)
			record.multi=multi
			record.index=i

func _is_home_furnishing(node:Node) -> bool:
	var parent:=node.get_parent()
	while parent!=null:
		if parent.has_meta("home_prop_space"):return true
		parent=parent.get_parent()
	return false

func _bucket(p:Vector3)->Vector3i:
	return Vector3i((p/BUCKET).floor())

func aim(actor) -> Dictionary:
	var from:Vector3=actor.camera.global_position
	var to:Vector3=from-actor.camera.global_basis.z*REACH
	var excluded:Array[RID]=[actor.get_rid()]
	var hit:Dictionary={}
	var space:=get_world_3d().direct_space_state
	for i in 8:
		hit=space.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,5,excluded))
		if hit.is_empty() or not hit.collider.has_meta("shelf_envelope"):break
		excluded.append(hit.rid)
	var best:=from.distance_to(hit.position)+.015 if hit else REACH+.001
	var result:Dictionary={}
	if hit and hit.collider.has_meta("loot_item"):
		result={"item":hit.collider.get_meta("loot_item"),"body":hit.collider}
	var low:=_bucket(from.min(to)-Vector3.ONE*.18)
	var high:=_bucket(from.max(to)+Vector3.ONE*.18)
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for z in range(low.z,high.z+1):
				var key:=Vector3i(x,y,z)
				if not buckets.has(key):continue
				for record in buckets[key]:
					if not record.live:continue
					var inverse:Transform3D=record.xf.affine_inverse()
					var bounds:AABB=record.bounds
					var contact:Variant=bounds.grow(.008).intersects_segment(inverse*from,inverse*to)
					if contact==null:continue
					var at:Vector3=record.xf*contact
					var dist:=from.distance_to(at)
					if dist<best:
						best=dist
						result=record
	return result

func take(target:Dictionary, bag) -> bool:
	if target.is_empty():return false
	if target.has("live") and not target.live:return false
	if target.has("body") and not is_instance_valid(target.body):return false
	if not bag.add(target.item):return false
	if target.has("body"):
		var body:RigidBody3D=target.body
		body.remove_meta("loot_item")
		world_drops.erase(body)
		body.queue_free()
	else:
		target.live=false
		if is_instance_valid(target.collider):target.collider.queue_free()
		target.multi.set_instance_transform(target.index,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
	item_count-=1
	return true

func drop(item:Dictionary, actor) -> RigidBody3D:
	var forward:Vector3=-actor.camera.global_basis.z
	forward.y=0.0
	forward=forward.normalized()
	if forward.is_zero_approx():forward=-actor.global_basis.z
	var right:=forward.cross(Vector3.UP)
	var start:Vector3=actor.global_position+Vector3.UP*(actor.head.position.y*.64)
	var space:=get_world_3d().direct_space_state
	var offset:=forward*.42+right*rng.randf_range(-.17,.17)
	var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(start,start+offset,1,[actor.get_rid()]))
	var body:=RigidBody3D.new()
	body.mass=maxf(.08,item.kg)
	body.collision_layer=4
	body.collision_mask=1
	body.continuous_cd=true
	body.linear_damp=.85
	body.angular_damp=2.2
	body.set_meta("loot_item",item)
	body.add_to_group("loose_props")
	add_child(body)
	body.global_position=start+(offset if hit.is_empty() else offset*.11)
	var bounds:=AABB()
	for part in item.parts:
		var mesh:=MeshInstance3D.new()
		mesh.mesh=part[0]
		mesh.material_override=part[1]
		mesh.transform=part[2]
		body.add_child(mesh)
		var local_bounds:=mesh.transform*mesh.get_aabb()
		bounds=local_bounds if bounds.size.is_zero_approx() else bounds.merge(local_bounds)
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=bounds.size.max(Vector3.ONE*.028)
	shape.position=bounds.get_center()
	body.add_child(shape)
	body.rotation=Vector3(rng.randf_range(-.2,.25),rng.randf_range(-PI,PI),rng.randf_range(-.35,.35))
	body.linear_velocity=forward*rng.randf_range(.65,1.35)+right*rng.randf_range(-.48,.48)+Vector3.UP*rng.randf_range(.05,.48)
	body.angular_velocity=Vector3(rng.randf_range(-5,5),rng.randf_range(-3,3),rng.randf_range(-5,5))
	world_drops.append(body)
	item_count+=1
	return body

