extends RefCounted

# 在车体局部曲面上采样。边缘埋入钣金，风蚀由世界朝向决定，不改变街区随机序列。
static func drift(parent: Node3D, snow: Material, center: Vector3, width: float, length: float, height: float, angle := 0.0, rails := false):
	if length<0.055: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed=hash(parent.global_position+center)
	noise.frequency=1.8
	noise.fractal_octaves=4
	var wind := parent.global_basis.inverse()*Vector3(0.87,0,0.49)
	var nx := ceili(width*21)
	var nz := maxi(7,ceili(minf(length*20,85)))
	for j in nz+1:
		for i in nx+1:
			var u := 2.0*i/nx-1.0
			var v := 2.0*j/nz-1.0
			var x := u*width*0.5
			var z := v*length*0.5
			var n := noise.get_noise_2d(x,z)
			var lip := noise.get_noise_2d(x*2.6+7,z*2.6)
			var edge := pow(pow(absf(u),5)+pow(absf(v),5),0.2)
			var cover := 1.0-smoothstep(0.4,1.0,edge+0.24*n+0.16*lip)
			var lee := wind.x*u+wind.z*v
			var erosion := noise.get_noise_2d(x*0.59-12,z*0.71)
			var depth := 0.74+0.42*n+0.13*lip+0.41*lee
			var scour := smoothstep(-0.37,0.14,erosion+lee*0.43+0.18*n)
			depth*=scour
			if rails:
				depth+=0.57*exp(-pow(absf(absf(x)-0.595)*12.0,2.0))*(0.84+lip)
			cover*=1.0-smoothstep(0.93,1.0,edge)
			if angle>0: depth*=smoothstep(-1,0.4,v)
			var y := height*depth*cover-0.009-0.021*smoothstep(0.92,1.0,edge)
			st.set_uv(Vector2(x,z)/1.6)
			st.add_vertex(Vector3(x,y,z))
			if i<nx and j<nz:
				var k := j*(nx+1)+i
				for id in [k,k+1,k+nx+1,k+1,k+nx+2,k+nx+1]: st.add_index(id)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh=st.commit()
	mi.material_override=snow
	mi.position=center
	mi.rotation.x=angle
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
