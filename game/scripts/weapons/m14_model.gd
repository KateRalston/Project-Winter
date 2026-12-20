extends Node3D
const Fonts = preload("res://scripts/world/fonts.gd")
# 第一人称展示模型，朝 -Z。金属附件与胶垫使用分离材质。
const Kit = preload("res://scripts/world/furniture_kit.gd")
const AX := Vector3(0,0,PI/2)
const AZ := Vector3(PI/2,0,0)
var bolt := Node3D.new()
var mag := Node3D.new()
var spare := Node3D.new()
var flash := Node3D.new()
var shell := Node3D.new()
var rounds := Node3D.new()
var blast := OmniLight3D.new()
var mats := {}
var root: Node3D

func finish(mesh: Mesh, p: Vector3, key: String, rot: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = p
	m.rotation = rot
	m.material_override = mats[key]
	root.add_child(m)
	return m

func box(x,y,z,w,h,d,key="steel",r=0.06,rot=Vector3.ZERO):
	return finish(Kit.bevel_mesh(Vector3(w,h,d),r),Vector3(x,y,z),key,rot)

func tube(x,y,z,r,l,key="steel",rot=AZ):
	var m := CylinderMesh.new()
	m.top_radius=r
	m.bottom_radius=r
	m.height=l
	m.radial_segments=28
	m.rings=1
	return finish(m,Vector3(x,y,z),key,rot)

func ring(p: Vector3, radius: float, thick: float, key: String):
	var m := TorusMesh.new()
	m.inner_radius=radius-thick
	m.outer_radius=radius+thick
	m.rings=40
	m.ring_segments=12
	return finish(m,p,key,AZ)

func material(key, color, metal=0.0, rough=0.5):
	var m := StandardMaterial3D.new()
	m.albedo_color=Color(color)
	m.metallic=metal
	m.roughness=rough
	mats[key]=m

func update_snow(amount: float, water: float):
	for m in mats.values():
		if m is ShaderMaterial:
			m.set_shader_parameter("snow",amount)
			m.set_shader_parameter("wet",water)
	for i in deposits.size():
		var snow_patch: MeshInstance3D = deposits[i]
		var f := smoothstep(float(i%7)*0.075,0.95,amount)
		snow_patch.visible=f>0.005
		snow_patch.scale=Vector3(0.32+f*0.68,maxf(f,0.002),0.38+f*0.62)

var deposits := []

func _snow_clumps():
	var rng := RandomNumberGenerator.new()
	rng.seed=157
	var m := SphereMesh.new()
	m.radius=0.5
	m.height=1.0
	m.radial_segments=10
	m.rings=5
	for i in 84:
		var side := 1 if i%2==0 else -1
		var p := Vector3(side*rng.randf_range(0.36,0.93),2.34,rng.randf_range(-37,-11))
		if i>=54:
			p=Vector3(side*2.18,1.73,rng.randf_range(-6.6,5.9))
		if i>=72:
			p=Vector3(side*1.88,3.812,rng.randf_range(8.15,11.16))
		var group := Node3D.new()
		add_child(group)
		group.position=p
		group.scale=Vector3(rng.randf_range(0.21,0.68),rng.randf_range(0.17,0.46),rng.randf_range(0.35,1.02))
		root=group
		deposits.append(finish(m,Vector3.ZERO,"frost",Vector3.ZERO))
	root=self
	update_snow(0,0)

func _grip():
	# 沿掌心轮廓放样，圆角截面连续过渡到虎口和底部。
	var sections := [
		[-2.46,13.32,1.54,2.33],[-3.18,13.5,1.64,2.12],[-3.83,13.55,1.53,1.92],
		[-4.52,13.82,1.42,1.83],[-5.16,14.13,1.46,1.89],[-6.32,14.61,1.59,2.02],
		[-7.65,15.13,1.67,2.14],[-9.4,15.81,1.62,2.13],[-10.8,16.33,1.56,2.08],
		[-11.54,16.61,1.64,2.19],[-11.81,16.68,1.59,2.12],[-11.95,16.69,1.43,1.98],
		[-11.98,16.69,0.01,0.01]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in sections:
		for j in 32:
			var a := TAU*j/32
			var x := cos(a)
			var z := sin(a)
			st.add_vertex(Vector3(signf(x)*pow(absf(x),0.84)*row[2],row[0],row[1]+signf(z)*pow(absf(z),0.84)*row[3]))
	for i in sections.size()-1:
		for j in 32:
			var a := i*32+j
			var b := i*32+(j+1)%32
			for index in [a,a+32,b,b,a+32,b+32]:
				st.add_index(index)
	st.generate_normals()
	var rubber := ShaderMaterial.new()
	rubber.shader=preload("res://scripts/weapons/grip.gdshader")
	mats.rubber=rubber
	finish(st.commit(),Vector3.ZERO,"rubber",Vector3.ZERO)

# 侧面轮廓沿 X 挤出，保持弧形上沿和清晰的侧面切线。
func profile(x: float, width: float, outline: PackedVector2Array, key: String):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices := Geometry2D.triangulate_polygon(outline)
	for side in [-1,1]:
		for i in indices.size():
			var k: int = i if side<0 else i-i%3+2-i%3
			var p := outline[indices[k]]
			st.set_normal(Vector3.RIGHT*side)
			st.add_vertex(Vector3(x+side*width*0.5,p.x,p.y))
	var order := [0,1,2,0,2,3]
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		var n := Vector3(0,b.y-a.y,a.x-b.x).normalized()
		for k in order:
			var p := a if k==0 or k==1 else b
			st.set_normal(n)
			st.add_vertex(Vector3(x+width*(0.5 if k==1 or k==2 else -0.5),p.x,p.y))
	return finish(st.commit(),Vector3.ZERO,key,Vector3.ZERO)

## 枪挂手电：夹在护木左侧导轨前段（左手前面），黑色铝合金筒身、滚花环、橡胶尾盖。
## 灯头镜片 torch_lens 的自发光由 m14.gd 随开关调；真正照亮东西的聚光灯也在 m14.gd 里。
var torch_lens: StandardMaterial3D
const TORCH := Vector3(-3.85,-1.0,0.0)
func _torch():
	material("lens","fff3df",0.0,0.08)
	torch_lens=mats.lens
	torch_lens.emission_enabled=true
	torch_lens.emission=Color(1.0,0.9,0.72)
	torch_lens.emission_energy_multiplier=0.0
	var x:=TORCH.x
	var y:=TORCH.y
	box(-2.78,-1.15,-33.4,1.05,1.7,3.3,"black",0.12)
	box(-3.3,-1.05,-33.4,0.5,1.25,2.6,"edge",0.08)
	tube(x,y,-33.2,1.05,8.2,"black")
	for z in [-31.0,-31.8,-32.6,-35.6]:
		tube(x,y,z,1.11,0.3,"edge")
	tube(x,y,-28.7,0.92,1.2,"rubber")
	tube(x,y,-37.9,1.22,1.4,"black")
	tube(x,y,-39.1,1.38,1.6,"black")
	tube(x,y,-39.95,1.44,0.3,"edge")
	tube(x,y,-40.0,1.16,0.14,"lens")

func _details():
	material("oxide","22282a",0.54,0.39)
	material("inlay","c5bc99",0.16,0.58)
	material("pad","242829",0.03,0.78)
	# 照门护耳、刻线、轴套和内凹螺帽。
	for s in [-1,1]:
		var arc := PackedVector2Array([Vector2(1.5,6.52),Vector2(1.5,11.83)])
		for i in 17:
			var a := PI*i/16
			arc.append(Vector2(2.21+1.59*sin(a),9.67+1.86*cos(a)))
		profile(s*1.87,0.62,arc,"steel")
		tube(s*1.39,2.53,9.67,0.66,0.4,"oxide",AX)
		tube(s*3.62,2.48,9.7,0.44,0.08,"black",AX)
		box(s*3.669,2.48,9.7,0.04,0.105,0.69,"edge",0.013,Vector3(0.48,0,0))
		for i in 24:
			var a := i*TAU/24
			box(s*3.478,2.48+0.98*cos(a),9.7+0.98*sin(a),0.033,0.32 if i%3==0 else 0.14,0.048,"inlay",0.009,Vector3(a,0,0))
		for z in [7.22,11.84]:
			tube(s*1.53,2.407,z,0.236,0.086,"oxide",Vector3.ZERO)
			box(s*1.53,2.456,z,0.34,0.025,0.058,"bolt",0.009,Vector3(0,0.6,0))
		box(s*1.13,2.94,9.64,0.23,0.23,1.92,"steel",0.102)
		for i in 6:
			box(s*0.61,3.04+i*0.081,9.97,0.23,0.031,0.34,"oxide",0.01)
		# 护木上沿的散热孔、下方衬板和分段侧轨。
		box(s*1.51,2.31,-24,0.74,0.12,27.5,"oxide",0.055)
		for i in 13:
			var z := -36.4+2.06*i
			box(s*1.54,2.394,z,0.55,0.07,1.44,"black",0.032)
			box(s*1.54,2.433,z,0.36,0.022,1.18,"recess",0.01)
		box(s*2.54,-1.14,-30,0.24,1.77,11.28,"oxide",0.11)
		for i in 10:
			box(s*2.76,-1.14,-34.95+1.1*i,0.31,2.06,0.58,"steel",0.14)
		for z in [-35.0,-25.04,-9.67,12.0]:
			var x := 2.92 if z < -20 else 2.59
			tube(s*x,-1.14,z,0.34,0.12,"edge",AX)
			var socket=tube(s*(x+0.069),-1.14,z,0.204,0.04,"recess",AX)
			socket.mesh.radial_segments=6
	# 照门底座和水平标尺。
	box(0,2.29,12.18,2.76,0.46,0.66,"oxide",0.1)
	for i in range(-5,6):
		box(i*0.211,2.31,12.519,0.045,0.28 if i%5==0 else 0.14,0.024,"inlay",0.008)
	box(0,2.63,12.28,0.07,0.23,0.09,"inlay",0.012)
	ring(Vector3(0,4.35,9.87),0.69,0.058,"oxide")
	# 枪托分层贴腮垫。
	box(0,0.62,23.35,4.75,1.42,11.28,"pad",0.66)
	for s in [-1,1]:
		box(s*2.28,-0.17,23.38,0.39,1.38,10.42,"pad",0.18)
		for i in 8:
			box(s*2.48,-0.17,21.4+i*0.74,0.056,0.85,0.21,"oxide",0.027,Vector3(-0.3,0,0))
	# 枪机弧形背脊和抽壳钩随枪机一起运动。
	root=bolt
	tube(0,1.58,-1.42,0.94,8.05,"bolt")
	box(-0.71,2.14,-1.35,0.44,0.19,7.52,"oxide",0.074)
	box(-0.72,2.24,-2.65,0.29,0.13,4.48,"steel",0.06)
	tube(-0.72,2.31,-1.03,0.11,0.052,"edge",Vector3.ZERO)
	tube(4.44,1.22,-3.2,0.5,0.12,"steel",AX)
	tube(4.51,1.22,-3.2,0.32,0.065,"recess",AX)
	root=self

# 仅合并同一活动节点内的静态零件，保留弹匣、枪机、积雪的独立动画。
func _batch(parent: Node3D):
	var groups := {}
	for child in parent.get_children():
		if child is MeshInstance3D:
			var mat: Material = child.material_override
			if not groups.has(mat): groups[mat]=[]
			groups[mat].append(child)
	for mat in groups:
		if groups[mat].size()<2: continue
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var ids := PackedInt32Array()
		for part in groups[mat]:
			var arr: Array = part.mesh.surface_get_arrays(0)
			var offset := verts.size()
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			verts.append_array(part.transform*v)
			normals.append_array(Transform3D(part.basis,Vector3.ZERO)*arr[Mesh.ARRAY_NORMAL])
			if arr[Mesh.ARRAY_INDEX]==null:
				for i in v.size(): ids.append(offset+i)
			else:
				for i in arr[Mesh.ARRAY_INDEX]: ids.append(offset+i)
			part.free()
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=verts
		data[Mesh.ARRAY_NORMAL]=normals
		data[Mesh.ARRAY_INDEX]=ids
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		var merged := MeshInstance3D.new()
		merged.mesh=mesh
		merged.material_override=mat
		parent.add_child(merged)

func _ready():
	_assemble(false)

# 枪架从同一套合批后网格提取本体、枪机和弹匣，忽略第一人称特效。
func rack_copy() -> Node3D:
	_assemble(true)
	var result:=Node3D.new()
	for group in [self,bolt,mag,rounds]:
		for part in group.get_children():
			if part is MeshInstance3D:
				var mi:=MeshInstance3D.new()
				mi.mesh=part.mesh
				mi.material_override=part.material_override
				mi.transform=(mag.transform*rounds.transform if group==rounds else group.transform)*part.transform
				result.add_child(mi)
	return result

func _assemble(display:bool):
	material("steel","43494b",0.63,0.42)
	material("black","191d20",0.42,0.54)
	material("edge","797d79",0.74,0.31)
	material("bolt","676c6a",0.75,0.33)
	material("shroud","404749",0.34,0.62)
	material("frame","535b5b",0.48,0.58)
	material("rubber","282e30",0,0.87)
	material("frost","dce5ee",0.0,0.86)
	material("gold","ce984d",0.6,0.28)
	material("white","dfd8b8")
	material("light","ffa637")
	mats.light.emission_enabled=true
	mats.light.emission=Color(1,0.39,0.08)
	mats.light.emission_energy_multiplier=4.0
	for key in ["steel","frame","black","shroud","bolt","edge"]:
		var old: StandardMaterial3D=mats[key]
		var surface := ShaderMaterial.new()
		surface.shader=preload("res://scripts/weapons/finish.gdshader")
		surface.set_shader_parameter("paint",old.albedo_color)
		surface.set_shader_parameter("sheen",old.metallic)
		surface.set_shader_parameter("rough",old.roughness)
		surface.set_shader_parameter("deposit",0.48 if key=="black" or key=="bolt" else 1.0)
		mats[key]=surface
	root=self
	for node in [bolt,mag,spare,flash,shell]:
		add_child(node)
	# 深灰合金底盘、橡胶握把与可调骨架托
	# 匣井前后桥与左右侧壁，开口中心跟随弹匣。
	box(0,-1.52,-7.05,5.14,4.2,3.9,"frame",0.22)
	box(0,-1.52,8.45,5.14,4.2,10.5,"frame",0.22)
	material("recess","101317",0.18,0.74)
	box(0,-0.47,-0.95,4.2,0.22,8.34,"recess")
	for s in [-1,1]:
		box(s*2.30,-1.52,-0.95,0.54,4.2,8.32,"frame",0.12)
		box(s*1.98,-1.96,-0.95,0.14,3.18,8.31,"recess",0.04)
		box(s*2.28,-3.64,-0.95,0.78,0.28,8.56,"steel",0.09)
		box(s*1.92,-3.68,-0.95,0.09,0.12,8.12,"edge",0.035)
		box(0,-3.64,-0.95+s*4.31,4.86,0.28,0.39,"steel",0.08)
		box(0,-1.97,-0.95+s*4.12,3.85,3.13,0.12,"recess",0.03)
		box(s*1.52,-0.78,-0.95,0.39,0.61,7.96,"steel",0.1)
		box(s*1.34,-1.07,-0.95,0.1,0.09,6.66,"bolt",0.035)
	root=bolt
	box(0,-0.87,-1.12,1.82,0.66,7.46,"steel",0.2)
	box(0,-1.23,-1.1,0.68,0.13,6.9,"bolt",0.06)
	root=self
	box(0,-3.98,3.59,1.34,0.86,0.57,"black",0.13)
	tube(0,-4.09,3.61,0.19,1.48,"bolt",AX)
	box(0,-1.31,-24.1,4.56,3.98,30.3,"shroud",0.58)
	box(0,1.16,-24.15,4.12,2.32,29.8,"frame",0.55)
	box(0,-1.02,14.9,4.44,4.23,4.7,"steel",0.46)
	_grip()
	for side in [-1,1]:
		tube(side*1.38,-1.15,29.35,0.68,26.4,"bolt")
		tube(side*1.38,-1.15,36.5,0.89,13.67,"black")
		box(side*1.42,-5.76,34,0.58,1.19,20.36,"frame",0.22,Vector3(0.32,0,0))
	box(0,-1.12,23,4.39,3.32,11.43,"frame",0.52)
	box(0,0.04,23,4.68,1.43,11.87,"black",0.51)
	box(0,-4.45,43.2,4.32,11.94,2.7,"frame",0.61)
	box(0,-4.45,44.87,4.52,12.08,1.35,"black",0.41)
	for i in 25:
		box(0,2.39,-37.9+i*1.1,2.27,0.22,0.59,"steel",0.08)
	for s in [-1,1]:
		box(s*2.31,-1.15,-24,0.25,2.35,27,"frame",0.105)
		for i in 11:
			box(s*2.449,-1.15,-35.4+i*2.23,0.08,0.71,1.57,"black",0.039)
			box(s*2.075,1.25,-35.4+i*2.23,0.11,0.68,1.47,"black",0.047)
		box(s*2.56,-1.31,1.73,0.18,2.69,17.9,"steel",0.08)
		for z in [-6,-3,5,9,14]:
			tube(s*2.64,-1.04,z,0.37,0.18,"bolt",AX)
			box(s*2.74,-1.04,z,0.04,0.09,0.45,"black")
	tube(0,0.36,-50,0.96,24)
	tube(0,-1.36,-45,0.85,15,"black")
	for z in [-39,-47,-52,-57,-59]:
		tube(0,0.36,z,1.17,0.69,"black")
	box(0,-0.94,-39,4.18,3.9,1.22,"steel",0.42)
	tube(0,0.36,-63,1.12,8,"steel")
	for i in 6:
		var a := i*TAU/6
		box(1.1*cos(a),0.36+1.1*sin(a),-64,0.11,0.34,5.63,"black",0.046,Vector3(0,0,a))
	box(0,1.65,-58,2.35,1.3,1.84,"steel",0.19)
	for s in [-1,1]:
		box(s*1.12,3.48,-58,0.27,2.86,1.2,"black",0.08,Vector3(0,0,-s*0.149))
	box(0,3.32,-58,0.22,2.06,0.58,"black")
	box(0,4.23,-57.69,0.17,0.18,0.04,"white",0.01)
	# 机匣、照门、滚花调节轮
	box(0,0.56,1.5,4.83,1.92,22.25,"steel",0.35)
	box(0,1.47,0,3.4,0.19,13,"black")
	tube(0,0.41,-8,2.05,3.9,"steel")
	box(0,1.29,9.3,4.62,2.38,6.32,"steel",0.54)
	box(0,2.56,9.6,2.43,0.53,3.32,"black")
	for s in [-1,1]:
		tube(s*2.74,2.48,9.7,1.54,1.27,"black",AX)
		tube(s*3.4,2.48,9.7,1.22,0.13,"steel",AX)
		tube(s*3.51,2.48,9.7,0.53,0.19,"edge",AX)
		for i in 30:
			var a := i*TAU/30
			box(s*2.87,2.48+1.53*cos(a),9.7+1.53*sin(a),0.96,0.085,0.136,"steel",0.025,Vector3(a,0,0))
		box(s*2.21,1.32,-0.51,0.36,0.81,13.7,"steel",0.1)
	for i in range(-4,5):
		box(i*0.235,2.842,10.84,0.041,0.022,0.32 if i%2 else 0.56,"edge",0.006)
	box(0,3.28,9.6,0.9,1.06,0.72,"steel")
	ring(Vector3(0,4.35,9.6),0.83,0.206,"black")
	ring(Vector3(0,4.35,9.8),0.85,0.047,"edge")
	var mark := Label3D.new()
	mark.font = Fonts.get_font("transit")
	mark.text="U.S. RIFLE\n7.62-MM  M14\n  014728"
	mark.font_size=48
	mark.pixel_size=0.0048
	mark.outline_size=0
	mark.modulate=Color("979991")
	mark.position=Vector3(0,1.29,12.485)
	add_child(mark)
	root=bolt
	box(0,1.57,-1.45,3.44,1.38,9.6,"bolt",0.34)
	box(0,2.22,-1.45,1.81,0.125,7.85,"steel")
	box(2.47,1.19,-3.2,1.89,1.86,2.29,"steel",0.3)
	tube(3.76,1.22,-3.2,0.69,1.37,"black",AX)
	box(2.45,0.57,-17,0.64,1.05,27,"steel",0.15)
	root=self
	box(0,-4.46,6.91,1.2,0.46,7.2,"black")
	box(0,-6.98,7.14,0.84,0.38,5.93,"steel")
	for s in [-1,1]:
		box(0,-5.68,7.13+s*2.85,0.85,2.95,0.37,"steel",0.16,Vector3(s*0.21,0,0))
	box(0,-5.46,7.79,0.54,2.43,0.47,"black",0.14,Vector3(0.28,0,0))
	for m in [mag,spare]:
		root=m
		box(0,-5.6,0,3.42,12.3,7.71,"steel",0.32)
		box(0,-11.81,0,3.68,0.43,7.94,"black",0.13)
		for s in [-1,1]:
			for z in [-2.74,-1.82,1.82,2.74]:
				box(s*1.693,-5.83,z,0.16,10.64,0.36,"bolt",0.07)
			if m==mag and s==-1:
				mag.add_child(rounds)
			var cartridge=tube(s*0.62,0.68,0,0.549,6.65,"gold")
			if m==mag: cartridge.reparent(rounds,false)
		m.position=Vector3(0,-3.39,-0.95)
	spare.visible=false
	root=shell
	tube(0,0,0,0.49,4.3,"gold")
	tube(0,0,2.17,0.53,0.18,"gold")
	tube(0,0,-2.22,0.35,0.49,"gold")
	shell.visible=false
	root=flash
	flash.position=Vector3(0,0.36,-68)
	tube(0,0,0,2.32,3.4,"light")
	for i in 7:
		var a := TAU*i/7
		box(3*cos(a),3*sin(a),-3,6.3,0.45,6.7,"light",0.2,Vector3(0,0,a))
	flash.visible=false
	blast.light_energy=0
	blast.omni_range=1.7
	blast.light_color=Color(1.0,0.52,0.21)
	flash.add_child(blast)
	root=self
	_details()
	_torch()
	for group in [self,bolt,mag,spare,flash]: _batch(group)
	if display: return
	_snow_clumps()
	for mi in find_children("*","MeshInstance3D",true,false):
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers=2

