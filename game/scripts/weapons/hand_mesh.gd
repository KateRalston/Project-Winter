extends RefCounted
## 高精度手套手模（放样建模）。坐标同 hands.gd：手腕在原点，手指沿 +Y，掌心朝 +Z，拇指在 side*X 一侧，单位约 1.16 cm。
## 每根手指是一条连续弯曲的管子：关节处平滑过渡，往指尖收细，指背关节有凸起，指腹偏平，指尖是圆头。
## 手掌按真实轮廓逐圈放样：手腕窄、指根宽，掌根两侧肉垫，指根关节凸起。
## UV：x = 绕管一圈的位置（0 = 手背，0.5 = 掌心），y = 沿长度的距离；UV2：x = 关节褶皱权重，y = 部位（0 手掌，1 手指，2 护腕）。

const SEG := 22

var st := SurfaceTool.new()
var base := 0

func _ring(c: Vector3, b: Vector3, s: Vector3, rx: float, back: float, palm: float, n: float, v: float, wrinkle: float, part: float, bump := Callable()):
	for j in SEG+1:
		var a := TAU*j/SEG
		var ca := cos(a)
		var sa := sin(a)
		var ex := 2.0/n
		var px := signf(sa)*pow(absf(sa),ex)*rx
		var tb := back if ca>0 else palm
		if bump.is_valid(): tb+=float(bump.call(px,ca))
		var py := signf(ca)*pow(absf(ca),ex)*tb
		st.set_uv(Vector2(float(j)/SEG,v))
		st.set_uv2(Vector2(wrinkle,part))
		st.add_vertex(c+b*py+s*px)

func _stitch(rings: int):
	for i in rings-1:
		for j in SEG:
			var a := base+i*(SEG+1)+j
			var b := a+1
			var c := a+SEG+1
			var d := c+1
			for k in [a,c,b,b,c,d]:
				st.add_index(k)
	base+=rings*(SEG+1)

## 一根手指 / 拇指：沿各节方向积分出中心线，关节处方向在 ±w 范围内平滑过渡。
func _digit(start: Vector3, dirs: Array, lens: Array, r: float, refs: Array, tip := 0.74, flare := 0.34, flare_len := 1.9):
	var total := 0.0
	for l in lens: total+=float(l)
	var steps := int(total/0.32)+8
	var p := start
	var ds := total/steps
	var joints := [0.0]
	for l in lens: joints.append(float(joints[-1])+float(l))
	var rings := 0
	for i in steps+1:
		var sv := ds*i
		# 当前方向 = 各节方向按关节附近的平滑权重混合。
		var dir: Vector3 = dirs[0]
		var ref: Vector3 = refs[0]
		for k in range(1,dirs.size()):
			var w := smoothstep(float(joints[k])-0.75,float(joints[k])+0.75,sv)
			dir=dir.lerp(dirs[k],w)
			ref=ref.lerp(refs[k],w)
		dir=dir.normalized()
		var b := (ref-dir*ref.dot(dir)).normalized()
		var side := dir.cross(b)
		# 半径：整体往指尖收细，关节处背面鼓起、两节之间略收腰，最后一段圆头收口。
		var f := sv/total
		var rr := r*lerpf(1.0,tip,f)
		# 根部外扩成圆角过渡：手指从掌里"长"出来，而不是一根管子插进去。
		var root := 1.0-smoothstep(0.0,flare_len,sv)
		rr*=1.0+flare*root*root
		var knuckle := 0.0
		var crease := 0.0
		for k in range(0,joints.size()-1):
			var g := exp(-pow((sv-float(joints[k]))/0.55,2.0))
			knuckle+=g*(0.13 if k==0 else 0.09)
			crease=maxf(crease,g)
		var cap := 1.0
		var cap_len := rr*0.95
		if sv>total-cap_len:
			var q := (sv-(total-cap_len))/cap_len
			cap=sqrt(maxf(0.0,1.0-q*q))
		if i==steps: cap=0.0
		_ring(p,b,side,rr*cap*1.06,rr*cap*(0.86+knuckle),rr*cap*lerpf(0.78,0.95,root),2.6,sv,crease,1.0)
		rings+=1
		p+=dir*ds
	_stitch(rings)

func build(side: float, curls: Array, index_curl: Array, thumb: Array) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	base=0
	var finger_x := [2.6,0.86,-0.88,-2.52]
	# ---- 护腕：口部外扩，略扁。
	var rings := 0
	for i in 15:
		var y := lerpf(-4.6,0.9,i/14.0)
		var flare := 1.0+0.13*smoothstep(-2.0,-4.6,y)
		_ring(Vector3(0,y,0.05),Vector3(0,0,-1),Vector3(-1,0,0),3.05*flare,2.45*flare,2.5*flare,2.4,y,0.0,2.0)
		rings+=1
	_stitch(rings)
	# ---- 手掌：腕部窄、指根宽；背面指根关节凸起，掌面掌根两侧肉垫，末端圆滑收口。
	rings=0
	for i in 26:
		var y := lerpf(-0.6,8.75,i/25.0)
		var hw := lerpf(2.75,3.78,smoothstep(-0.6,6.5,y))
		var back := lerpf(1.2,1.08,smoothstep(0,7,y))
		var palm := 1.32+0.22*exp(-pow((y-2.2)/1.6,2))
		var end := 1.0
		if y>7.6:
			end=sqrt(maxf(0.04,1.0-pow((y-7.6)/1.3,2)))
		var yy := y
		var bump := func(px: float, ca: float) -> float:
			var k := 0.0
			if ca>0:
				for fx in finger_x:
					k+=0.3*exp(-pow((px-float(fx)*side*-1.0)/0.8,2))
				k*=smoothstep(5.8,7.6,yy)
			else:
				# 掌根：拇指侧大鱼际、小指侧小鱼际两个肉垫。
				k+=0.32*exp(-pow((px+side*1.9)/1.3,2))*exp(-pow((yy-2.6)/2.0,2))
				k+=0.2*exp(-pow((px-side*2.2)/1.2,2))*exp(-pow((yy-3.4)/2.4,2))
			return k
		_ring(Vector3(0,y,0.05),Vector3(0,0,-1),Vector3(-1,0,0),hw*lerpf(1.0,0.9,1.0-end),back*end,palm*end,3.6,y,smoothstep(6.6,7.8,y)*0.6,0.0,bump)
		rings+=1
	_stitch(rings)
	# ---- 四指。
	var fingers := [[2.6,[3.75,2.35,1.95],0.97],[0.86,[4.15,2.6,2.05],1.0],[-0.88,[3.85,2.42,1.95],0.95],[-2.52,[3.05,1.95,1.65],0.84]]
	for f in 4:
		var data: Array = fingers[f]
		var bend: Array = index_curl if f==0 else curls
		var dirs := []
		var refs := []
		var th := 0.0
		for i in 3:
			th+=float(bend[i])
			dirs.append(Vector3(0,cos(th),sin(th)))
			refs.append(Vector3(0,sin(th),-cos(th)))
		# 指根从掌内 1 单位处起，保证和手掌融为一体。
		var start := Vector3(side*float(data[0]),7.3,0.15)
		var lens: Array = (data[1] as Array).duplicate()
		lens[0]=float(lens[0])+0.9
		_digit(start,dirs,lens,float(data[2]),refs)
	# ---- 拇指：从掌根内部起（形成大鱼际），三节。
	var tdirs := []
	var trefs := []
	for i in 3:
		var d: Vector3 = thumb[i]
		d=Vector3(d.x*side,d.y,d.z).normalized()
		tdirs.append(d)
		trefs.append(Vector3(side*0.75,0.0,-0.65))
	_digit(Vector3(side*1.6,1.4,0.35),tdirs,[4.6,2.9,2.35],1.18,trefs,0.78,0.42,3.2)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()
