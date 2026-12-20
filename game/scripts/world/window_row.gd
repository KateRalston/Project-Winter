extends StaticBody3D
# 一条连续玻璃带先共用一个碰撞盒。命中后只拆掉所在窗格。
var panes:MultiMesh
var start:int
var count:int
var width:float
var broken:Dictionary={}
func span(left:int,right:int):
	if right<=left: return
	var c:=CollisionShape3D.new()
	c.shape=BoxShape3D.new()
	c.shape.size=Vector3(width*(right-left),2.16,0.034)
	c.position.x=(left+right-count)*width*0.5
	add_child(c)
func hit_pane(at:Vector3):
	var index:=clampi(floori(to_local(at).x/width+count*0.5),0,count-1)
	if broken.has(index): return null
	broken[index]=true
	var slot:=start+index
	var mesh:=MeshInstance3D.new()
	mesh.mesh=BoxMesh.new()
	mesh.mesh.size=Vector3(width-0.016,2.16,0.03)
	mesh.position=Vector3((index+0.5-count*0.5)*width,0,0)
	add_child(mesh)
	panes.set_instance_transform(slot,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO))
	for child in get_children():
		if child is CollisionShape3D:
			child.disabled=true
			child.queue_free()
	var first:=0
	for j in count:
		if broken.has(j):
			span(first,j)
			first=j+1
	span(first,count)
	return mesh

