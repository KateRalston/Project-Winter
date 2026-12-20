extends RefCounted
# 零件只在同一运动节点内合并，保留透明排序、带子节点的玻璃和独立灯罩。
static func combine(root:Node3D):
	var groups:={}
	for node in root.get_children():
		if not node is MeshInstance3D or node.get_child_count()>0 or not node.visible:continue
		var m:=node.material_override as StandardMaterial3D
		if not m or m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or m.emission_enabled or node.material_overlay:continue
		if node.mesh.get_surface_count()!=1:continue
		var format=node.mesh.surface_get_format(0) if node.mesh is ArrayMesh else node.mesh.get_class()
		groups.get_or_add([m,format,node.cast_shadow],[]).append(node)
	for key in groups:
		var parts:Array=groups[key]
		if parts.size()<2:continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for piece in parts:st.append_from(piece.mesh,0,piece.transform)
		var combined:=MeshInstance3D.new()
		combined.mesh=st.commit()
		combined.material_override=key[0]
		combined.cast_shadow=key[2]
		root.add_child(combined)
		for piece in parts:piece.free()
