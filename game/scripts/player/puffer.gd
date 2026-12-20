extends RefCounted
## 羽绒服放样：一整条连续的管子，沿长度方向一格一格鼓起（每格鼓起大小略有不同、截面不完全对称），
## 绗缝处往里收紧形成压痕（不靠画线），两端圆滑收口；可在某处加一圈挤压褶皱（肘弯）。
## 局部坐标：管子沿 -Y 从 y0 延伸到 y1，截面在 XZ 平面。

const SEG := 28

## 鼓包截面形状：中间饱满、到绗缝处快速收紧。
static func _puff(f: float) -> float:
	return pow(sin(PI*clampf(f,0.0,1.0)),0.42)

static func tube(y0: float, y1: float, r0: Vector2, r1: Vector2, period: float, amp: float, seed: int, cap0 := true, cap1 := true, fold_y := -1.0e9, fold := 0.0, fold_w := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed=seed
	var puffs: Array[float] = []
	var tilt: Array[float] = []
	for k in 64:
		puffs.append(rng.randf_range(0.75,1.2))
		tilt.append(rng.randf_range(0.0,TAU))
	var length := y0-y1
	var steps := int(length/period*12.0)+6
	var rings := 0
	var cap_len := minf(r0.x,r1.x)*0.9
	for i in steps+1:
		var d := length*i/steps
		var y := y0-d
		var t := d/length
		var r := r0.lerp(r1,t)
		var ph := d/period
		var k := int(ph)%64
		var f: float = ph-floor(ph)
		var p: float = _puff(f)
		var cap := 1.0
		if cap0 and d<cap_len: cap=sqrt(maxf(0.0,1.0-pow((cap_len-d)/cap_len,2)))
		if cap1 and d>length-cap_len: cap=sqrt(maxf(0.0,1.0-pow((d-(length-cap_len))/cap_len,2)))
		if (cap0 and i==0) or (cap1 and i==steps): cap=0.0
		var g := exp(-pow((y-fold_y)/fold_w,2))
		for j in SEG+1:
			var a := TAU*j/SEG
			# 每格鼓包不均匀：一侧鼓得多一点，一侧压得扁一点。
			var uneven := 1.0+0.22*sin(a*2.0+tilt[k])+0.1*sin(a*3.0+tilt[(k+7)%64])
			var s := 1.0-amp*0.55+amp*p*puffs[k]*uneven
			s+=fold*g*(0.6*sin(a*5.0+y*0.9/fold_w)+0.4*sin(a*3.0-y*1.7/fold_w))
			st.set_uv(Vector2(float(j)/SEG,d))
			st.add_vertex(Vector3(cos(a)*r.x*s*cap,y,sin(a)*r.y*s*cap))
		rings+=1
	for i in rings-1:
		for j in SEG:
			var a := i*(SEG+1)+j
			var b := a+1
			var c := a+SEG+1
			var e := c+1
			for idx in [a,c,b,b,c,e]:
				st.add_index(idx)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## 哑光尼龙面料：不做清漆；细微的织物法线 + 低强度的宽高光，暗部稍带一点绒光。
static func nylon(color: String, uv: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=Color(color)
	m.roughness=0.58
	m.metallic_specular=0.38
	var n := FastNoiseLite.new()
	n.frequency=0.06
	n.fractal_octaves=2
	var t := NoiseTexture2D.new()
	t.noise=n
	t.width=256
	t.height=256
	t.seamless=true
	t.as_normal_map=true
	t.bump_strength=3.0
	m.normal_enabled=true
	m.normal_texture=t
	m.normal_scale=0.25
	m.uv1_scale=Vector3(uv,uv,uv)
	m.rim_enabled=true
	m.rim=0.18
	m.rim_tint=0.7
	return m
