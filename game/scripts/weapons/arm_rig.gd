extends Node3D
## 一整条手臂：上臂袖子 → 肘 → 前臂袖子 → 针织袖口 → 手套 → 五根手指，是同一个蒙皮网格，
## 由一套骨骼（上臂、前臂、手、每根手指三节）驱动，弯曲时连续变形，各部分之间没有接缝、不会断开。
## 坐标（枪模单位，约 1.16 cm）：静止姿势下手臂伸直沿 +Y，手腕在原点，手指沿 +Y，掌心朝 +Z，拇指在 side*X 一侧。
## 手指不写死角度：solve() 让每根手指一节一节往里弯，碰到枪（或弹匣）的表面就停，所以手指贴着表面握住，不会插进去。

const SEG := 24
const UPPER := 27.0
const FORE := 24.0
## 四指静止姿势的三节弯曲（静止时微微弯着，这样大幅握拳和伸直时蒙皮变形都不会太极端）。
const REST := [0.3,0.42,0.28]

var side := 1.0
var skel := Skeleton3D.new()
var mi := MeshInstance3D.new()
var tools := {}
var bases := {}
var rest_local: Array[Transform3D] = []
var rest_global: Array[Transform3D] = []
## 每根手指：bones 三节骨骼，seg 每节长度，r 每节半径，lo/hi 弯曲增量的上下限。0..3 = 食指到小指，4 = 拇指。
var digits: Array = []
var cur: Array = []
var vel: Array = []
var target: Array = []
const B_UPPER := 0
const B_FORE := 1
const B_HAND := 2
## 袖子上肘部所在的 UV.y（沿袖长的距离），给袖子着色器做肘弯压缩用。
var elbow_v := 0.0

func _st(key: String) -> SurfaceTool:
	if not tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[key]=st
		bases[key]=0
	return tools[key]

func _add_bone(bone_name: String, parent: int, global: Transform3D) -> int:
	var i := skel.get_bone_count()
	skel.add_bone(bone_name)
	if parent>=0: skel.set_bone_parent(i,parent)
	var local := global if parent<0 else rest_global[parent].affine_inverse()*global
	skel.set_bone_rest(i,local)
	rest_global.append(global)
	rest_local.append(local)
	return i

func _w(st: SurfaceTool, a: int, b: int, t: float):
	st.set_bones(PackedInt32Array([a,b,0,0]))
	st.set_weights(PackedFloat32Array([1.0-t,t,0,0]))

## 一圈截面：b = 背面方向（back 厚度），s = 侧向；超椭圆指数 n；bump 给局部凸起。
func _ring(st: SurfaceTool, c: Vector3, b: Vector3, s: Vector3, rx: float, back: float, palm: float, n: float, v: float, uv2: Vector2, bump := Callable()):
	var ex := 2.0/n
	for j in SEG+1:
		var a := TAU*j/SEG
		var ca := cos(a)
		var sa := sin(a)
		var px := signf(sa)*pow(absf(sa),ex)*rx
		var tb := back if ca>0 else palm
		if bump.is_valid(): tb+=float(bump.call(px,ca,a))
		var py := signf(ca)*pow(absf(ca),ex)*tb
		st.set_uv(Vector2(float(j)/SEG,v))
		st.set_uv2(uv2)
		st.add_vertex(c+b*py+s*px)

func _stitch(key: String, rings: int):
	var st: SurfaceTool = tools[key]
	var base: int = bases[key]
	for i in rings-1:
		for j in SEG:
			var a := base+i*(SEG+1)+j
			var b := a+1
			var c := a+SEG+1
			var d := c+1
			for k in [a,c,b,b,c,d]:
				st.add_index(k)
	bases[key]=base+rings*(SEG+1)

## 手腕处的骨骼权重只由沿手臂的位置决定：袖子、手套护腕在同一高度跟随手和前臂的比例完全相同，
## 所以弯手腕时两层一起变形，永远贴在一起，不会裂开缝。
static func wrist_w(y: float) -> float:
	return smoothstep(-8.5,0.6,y)

static func _puff(f: float) -> float:
	return pow(sin(PI*clampf(f,0.0,1.0)),0.42)

## 羽绒服袖子：从肩膀里面一直到手腕是一整条管子。上臂粗、肘部收、前臂渐细，沿长度一格格鼓起，
## 每格大小和截面略不规则，绗缝处往里收紧；肘弯内侧一圈挤压褶皱；袖口往里翻收进针织口。
func _sleeve():
	var st := _st("jacket")
	var y0 := -(UPPER+FORE)-8.0
	var y1 := -5.2
	var rng := RandomNumberGenerator.new()
	rng.seed=int(31+side*7)
	var puffs: Array[float] = []
	var tilt: Array[float] = []
	for k in 40:
		puffs.append(rng.randf_range(0.72,1.22))
		tilt.append(rng.randf_range(0.0,TAU))
	var rows := 0
	var y := y0
	var elbow := -FORE
	elbow_v=elbow-y0
	while y<=y1+0.001:
		var d := y-y0
		# 半径（穿羽绒服的真人手臂）：上臂 7.0（直径约 16cm）→ 肘 5.7 → 袖口 4.0（直径约 9cm）。
		var r := 7.0
		if y<elbow: r=lerpf(7.0,5.8,smoothstep(y0+6.0,elbow,y))
		else: r=lerpf(5.7,4.0,smoothstep(elbow,y1,y))
		var period := 5.0 if y<elbow else 4.3
		var ph := (d if y<elbow else (y-elbow)+0.35)/period
		var k := int(ph)%40 if y<elbow else (int(ph)+17)%40
		var f: float = ph-floor(ph)
		var p := _puff(f)
		var amp := 0.095
		var loose := p
		# 袖口：最后 1.2 单位往里翻收，像松紧口被针织袖口勒住。
		var cuff := smoothstep(y1-1.4,y1,y)
		r*=1.0-0.155*cuff
		amp*=1.0-cuff
		loose*=1.0-cuff
		# 肘弯：前后各约 3 单位的过渡，内侧（掌心一侧 +Z）挤出褶皱。
		var eg := exp(-pow((y-elbow)/2.6,2.0))
		var region := smoothstep(elbow-4.0,elbow+4.0,y)
		var hand_w := wrist_w(y)
		var t := region
		if hand_w>0.0:
			st.set_bones(PackedInt32Array([B_FORE,B_HAND,B_UPPER,0]))
			st.set_weights(PackedFloat32Array([1.0-hand_w,hand_w,0,0]))
		else:
			_w(st,B_UPPER,B_FORE,t)
		# 逐顶点：每格鼓包不均匀（一侧鼓得多），肘内侧（掌心一侧 +Z）挤出褶皱。
		for jj in SEG+1:
			var a := TAU*jj/SEG
			var uneven := 1.0+0.22*sin(a*2.0+tilt[k])+0.1*sin(a*3.0+tilt[(k+7)%40])
			var sc := 1.0-amp*0.55+amp*p*puffs[k]*uneven
			var inner := clampf(sin(a),0.0,1.0)
			sc+=eg*(0.07*inner*(0.6*sin(a*5.0+y*0.7)+0.4*sin(a*3.0-y*1.3))+0.025*sin(a*7.0+y))
			st.set_uv(Vector2(float(jj)/SEG,d))
			st.set_uv2(Vector2(loose*(1.0-eg*0.4),region))
			st.add_vertex(Vector3(-cos(a)*r*sc,y,sin(a)*r*sc))
		rows+=1
		if y>=y1:break
		y=minf(y+0.32,y1)
	# 羽绒袖口翻入护腕，末圈与手套共享位置和权重。
	for i in range(1,6):
		var f:=i/5.0
		y=lerpf(y1,-4.48,f)
		_w(st,B_FORE,B_HAND,wrist_w(y))
		for j in SEG+1:
			var a:=TAU*j/SEG
			st.set_uv(Vector2(float(j)/SEG,y-y0))
			st.set_uv2(Vector2(0,1))
			st.add_vertex(Vector3(-cos(a)*lerpf(3.38,2.86,f),y,sin(a)*lerpf(3.38,2.48,f)))
		rows+=1
	_stitch("jacket",rows)

## 一根手指 / 拇指：先积分出中心线（各节方向在关节附近平滑过渡），在三个关节处各放一根骨骼，
## 再逐圈放样，每圈按所在位置在相邻两根骨骼之间平滑分配权重。
func _digit(start: Vector3, dirs: Array, refs: Array, lens: Array, r: float, tip: float, flare: float, flare_len: float, pivot0: float, lo: Array, hi: Array):
	var st := _st("glove")
	var total := 0.0
	for l in lens: total+=float(l)
	var steps := int(total/0.3)+8
	var ds := total/steps
	var joints := [0.0]
	for l in lens: joints.append(float(joints[-1])+float(l))
	var P: Array[Vector3] = []
	var D: Array[Vector3] = []
	var Bv: Array[Vector3] = []
	var p := start
	for i in steps+1:
		var sv := ds*i
		var dir: Vector3 = dirs[0]
		var ref: Vector3 = refs[0]
		for k in range(1,dirs.size()):
			var w := smoothstep(float(joints[k])-0.75,float(joints[k])+0.75,sv)
			dir=dir.lerp(dirs[k],w)
			ref=ref.lerp(refs[k],w)
		dir=dir.normalized()
		P.append(p)
		D.append(dir)
		Bv.append((ref-dir*ref.dot(dir)).normalized())
		p+=dir*ds
	# 三个关节：掌指关节（指根往里一点）、近节、远节。
	var piv := [pivot0,float(joints[1]),float(joints[2])]
	var bones: Array[int] = []
	var parent := B_HAND
	for k in 3:
		var idx := clampi(int(round(float(piv[k])/ds)),0,steps)
		var y_ax: Vector3 = D[idx]
		var x_ax: Vector3 = Bv[idx].cross(y_ax).normalized()
		var bn := _add_bone("d%d_%d" % [digits.size(),k],parent,Transform3D(Basis(x_ax,y_ax,x_ax.cross(y_ax)),P[idx]))
		bones.append(bn)
		parent=bn
	var seg := [float(piv[1])-float(piv[0]),float(piv[2])-float(piv[1]),total-float(piv[2])]
	var rads := []
	for k in 3:
		var mid := (float(piv[k])+float(piv[k])+float(seg[k]))*0.5
		rads.append(r*lerpf(1.0,tip,mid/total))
	digits.append({"bones":bones,"seg":seg,"r":rads,"lo":lo,"hi":hi})
	cur.append([0.0,0.0,0.0])
	vel.append([0.0,0.0,0.0])
	target.append([0.0,0.0,0.0])
	var rings := 0
	for i in steps+1:
		var sv := ds*i
		var f := sv/total
		var rr := r*lerpf(1.0,tip,f)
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
		# 权重：手 → 第一节在指根附近过渡（掌内），之后相邻两节在关节 ±0.6 内过渡。
		var a := B_HAND
		var b := bones[0]
		var t := smoothstep(float(piv[0])-0.7,float(piv[0])+0.6,sv)
		if sv>float(piv[1])-0.6:
			a=bones[0]; b=bones[1]; t=smoothstep(float(piv[1])-0.6,float(piv[1])+0.6,sv)
		if sv>float(piv[2])-0.6:
			a=bones[1]; b=bones[2]; t=smoothstep(float(piv[2])-0.6,float(piv[2])+0.6,sv)
		_w(st,a,b,t)
		var side_ax := D[i].cross(Bv[i])
		_ring(st,P[i],Bv[i],side_ax,rr*cap*1.06,rr*cap*(0.86+knuckle),rr*cap*lerpf(0.78,0.95,root),2.6,sv,Vector2(crease,1.0))
		rings+=1
	_stitch("glove",rings)

func _glove(thumb: Array):
	var st := _st("glove")
	var finger_x := [2.6,0.86,-0.88,-2.52]
	# 手套从袖口直接放样到手掌，中间不再叠两层开口管。
	var rings:=0
	for i in 14:
		var f:=float(i)/14
		var y:=lerpf(-4.48,-0.6,f)
		var seam:=sin(PI*f)
		_w(st,B_FORE,B_HAND,wrist_w(y))
		_ring(st,Vector3(0,y,0.05*f),Vector3(0,0,-1),Vector3(-1,0,0),lerpf(2.86,2.75,f)+0.17*seam,lerpf(2.48,1.2,f)+0.13*seam,lerpf(2.48,1.32,f)+0.15*seam,lerpf(2,3.6,f*f),y,Vector2(0.0,2.0))
		rings+=1
	for i in 26:
		var y := lerpf(-0.6,8.75,i/25.0)
		_w(st,B_FORE,B_HAND,wrist_w(y))
		var hw := lerpf(2.75,3.78,smoothstep(-0.6,6.5,y))
		var back := lerpf(1.2,1.08,smoothstep(0,7,y))
		var palm := 1.32+0.22*exp(-pow((y-2.2)/1.6,2))
		var end := 1.0
		if y>7.6: end=sqrt(maxf(0.04,1.0-pow((y-7.6)/1.3,2)))
		var yy := y
		var bump := func(px: float, ca: float, _a: float) -> float:
			var k := 0.0
			if ca>0:
				for fx in finger_x:
					k+=0.3*exp(-pow((px-float(fx)*side*-1.0)/0.8,2))
				k*=smoothstep(5.8,7.6,yy)
			else:
				k+=0.32*exp(-pow((px+side*1.9)/1.3,2))*exp(-pow((yy-2.6)/2.0,2))
				k+=0.2*exp(-pow((px-side*2.2)/1.2,2))*exp(-pow((yy-3.4)/2.4,2))
			return k
		_ring(st,Vector3(0,y,0.05),Vector3(0,0,-1),Vector3(-1,0,0),hw*lerpf(1.0,0.9,1.0-end),back*end,palm*end,3.6,y,Vector2(smoothstep(6.6,7.8,y)*0.6,0.0),bump)
		rings+=1
	_stitch("glove",rings)
	# 四指：静止姿势按 REST 微弯。
	var fingers := [[2.6,[3.75,2.35,1.95],0.97],[0.86,[4.15,2.6,2.05],1.0],[-0.88,[3.85,2.42,1.95],0.95],[-2.52,[3.05,1.95,1.65],0.84]]
	for f in 4:
		var data: Array = fingers[f]
		var dirs := []
		var refs := []
		var th := 0.0
		# 手指自然张开一点：食指往拇指一侧偏，小指往外偏（掌面内的外展），并拢时也不是四根平行的棍子。
		var splay: float = [0.38,0.08,-0.06,-0.18][f]*side
		for i in 3:
			th+=float(REST[i])
			var dv := Vector3(splay,cos(th),sin(th)).normalized()
			var rv := Vector3(0,sin(th),-cos(th))
			rv=(rv-dv*rv.dot(dv)).normalized()
			dirs.append(dv)
			refs.append(rv)
		var lens: Array = (data[1] as Array).duplicate()
		lens[0]=float(lens[0])+0.9
		var lo := [-0.55,-0.45,-0.3]
		var hi := [1.45-float(REST[0]),1.75-float(REST[1]),1.3-float(REST[2])]
		_digit(Vector3(side*float(data[0]),7.3,0.15),dirs,refs,lens,float(data[2]),0.74,0.34,1.9,0.9,lo,hi)
	# 拇指：从掌根内部起（形成大鱼际），三节。
	var tdirs := []
	var trefs := []
	for i in 3:
		var d: Vector3 = thumb[i]
		tdirs.append(Vector3(d.x*side,d.y,d.z).normalized())
		trefs.append(Vector3(side*0.75,0.0,-0.65))
	_digit(Vector3(side*1.6,1.4,0.35),tdirs,trefs,[4.6,2.9,2.35],1.18,0.78,0.42,3.2,1.0,[-0.5,-0.4,-0.3],[0.9,1.1,1.0])

func build(s: float, thumb: Array, mats: Dictionary):
	side=s
	add_child(skel)
	_add_bone("upper",-1,Transform3D(Basis.IDENTITY,Vector3(0,-(UPPER+FORE),0)))
	_add_bone("fore",B_UPPER,Transform3D(Basis.IDENTITY,Vector3(0,-FORE,0)))
	_add_bone("hand",B_FORE,Transform3D.IDENTITY)
	_sleeve()
	_glove(thumb)
	skel.reset_bone_poses()
	var mesh := ArrayMesh.new()
	var order := ["jacket","glove"]
	for key in order:
		var st: SurfaceTool = tools[key]
		st.generate_normals()
		st.generate_tangents()
		st.commit(mesh)
	for i in order.size():
		mesh.surface_set_material(i,mats[order[i]])
	mi.mesh=mesh
	skel.add_child(mi)
	mi.skeleton=NodePath("..")
	mi.skin=skel.create_skin_from_rest_transforms()
	mi.layers=2
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin=60.0

## 两节 IK + 摆姿势。shoulder、hand（手腕处的手坐标系）、pole 都在骨架（= 枪）坐标里。
## 前臂的滚转取手的掌心方向，上臂由前臂沿肘部铰链转回去，所以整条胳膊没有拧麻花式的扭曲，只有弯曲。
var wrist_angle:=0.0
func pose_arm(shoulder: Vector3, hand: Transform3D, pole: Vector3,align:=0.0,fixed_grip:=false) -> float:
	var wrist := hand.origin
	var to := wrist-shoulder
	var d := clampf(to.length(),4.0,UPPER+FORE-0.3)
	var axis := to.normalized()
	# 够不着时手腕跟着手臂走（不把前臂拉长拉出缝）；正常摆位下不会触发。
	wrist=shoulder+axis*d
	var x := (UPPER*UPPER-FORE*FORE+d*d)/(2.0*d)
	var h := sqrt(maxf(0.0,UPPER*UPPER-x*x))
	var bend_dir := (pole-axis*pole.dot(axis)).normalized()
	if align>0:
		# 在两骨 IK 的肘部可行圆上选点，使前臂尽可能与掌骨同向。
		var desired:=axis*hand.basis.y.dot(axis)-hand.basis.y
		if desired.length()>0.04:
			var turn:=bend_dir.signed_angle_to(desired.normalized(),axis)
			bend_dir=bend_dir.rotated(axis,(1.49*sin(turn) if fixed_grip else clampf(turn,-0.43,0.43))*align)
	var elbow := shoulder+axis*x+bend_dir*h
	var yf := (wrist-elbow).normalized()
	var angle:=yf.angle_to(hand.basis.y)
	if not fixed_grip and align>0 and angle>deg_to_rad(25):
		var fix:=Quaternion(hand.basis.y,yf)
		hand.basis=Basis(Quaternion.IDENTITY.slerp(fix,align*(1.0-deg_to_rad(25)/angle)))*hand.basis
	wrist_angle=rad_to_deg(yf.angle_to(hand.basis.y))
	var hz := hand.basis.z.normalized()
	var zf := hz-yf*hz.dot(yf)
	if zf.length()<0.05: zf=bend_dir.cross(yf)
	zf=zf.normalized()
	var bf := Basis(yf.cross(zf),yf,zf)
	var yu := (elbow-shoulder).normalized()
	var bu := Basis(Quaternion(yf,yu))*bf
	var gu := Transform3D(bu.orthonormalized(),shoulder)
	var gf := Transform3D(bf,elbow)
	var gh := Transform3D(hand.basis.orthonormalized(),wrist)
	skel.set_bone_pose_position(B_UPPER,gu.origin)
	skel.set_bone_pose_rotation(B_UPPER,gu.basis.get_rotation_quaternion())
	var lf := gu.affine_inverse()*gf
	skel.set_bone_pose_position(B_FORE,lf.origin)
	skel.set_bone_pose_rotation(B_FORE,lf.basis.get_rotation_quaternion())
	var lh := gf.affine_inverse()*gh
	skel.set_bone_pose_position(B_HAND,lh.origin)
	skel.set_bone_pose_rotation(B_HAND,lh.basis.get_rotation_quaternion())
	# 返回肘部弯曲程度（0 伸直 ~ 1 折到底），袖子用它做压缩。
	return clampf(1.0-d/(UPPER+FORE),0.0,1.0)

## 手指正向运动学：给定手的位置（骨架坐标）和三节弯曲增量，返回三节骨骼各自的全局变换。
func _fk(hand: Transform3D, dg: Dictionary, a: Array) -> Array:
	var out := []
	var g := hand
	var bones: Array = dg.bones
	for k in 3:
		g=g*rest_local[bones[k]]*Transform3D(Basis(Vector3.RIGHT,float(a[k])),Vector3.ZERO)
		out.append(g)
	return out

## 哪一节最先碰到表面（返回节号，没碰到返回 -1）。每节取 3 个采样点，距离小于手指半径就算碰到。
func _hit(hand: Transform3D, dg: Dictionary, a: Array, sdf: Callable, margin: float) -> int:
	var g := _fk(hand,dg,a)
	for k in 3:
		var t: Transform3D = g[k]
		var L: float = dg.seg[k]
		var r: float = dg.r[k]
		for s in [0.45,0.8,1.0]:
			var p := t*Vector3(0,L*s,0)
			if float(sdf.call(p))<r*0.88+margin: return k
	return -1

## 握持求解：所有关节一起往里弯，哪一节碰到了，它和它之前的关节就停住，后面的继续弯，直到全停或到极限。
## hold 0..1：抓握力度（0 = 手放松半张，1 = 尽量握紧）。open 给起始张开度。
func solve(hand: Transform3D, sdf: Callable, hold: float, step := 0.07, margin := 0.08, only := -1):
	for di in digits.size():
		if only>=0 and di!=only: continue
		var dg: Dictionary = digits[di]
		var lo: Array = dg.lo
		var hi: Array = dg.hi
		var relax := [0.25,0.35,0.25] if di<4 else [0.15,0.2,0.15]
		var lim := []
		for k in 3: lim.append(lerpf(float(relax[k]),float(hi[k]),hold))
		var a := [float(lo[0])*0.6,float(lo[1])*0.6,float(lo[2])*0.6]
		var free := [true,true,true]
		# 起始姿势就碰到了：先把手指张开到不碰为止，再往里弯（以前是直接放弃，手指就停在插进去的位置）。
		var open_it := 0
		while _hit(hand,dg,a,sdf,margin)>=0 and open_it<12:
			for k in 3: a[k]=float(a[k])-0.08
			open_it+=1
		var wt := [1.0,1.2,0.95]
		for it in 60:
			if not (free[0] or free[1] or free[2]): break
			var prev := a.duplicate()
			var moved := false
			for k in 3:
				if free[k] and float(a[k])<float(lim[k]):
					a[k]=minf(float(a[k])+step*float(wt[k]),float(lim[k]))
					moved=true
				elif free[k]:
					free[k]=false
			if not moved: break
			var h := _hit(hand,dg,a,sdf,margin)
			if h>=0:
				for k in range(0,h+1):
					if free[k]:
						a[k]=prev[k]
						free[k]=false
				# 碰到的那一节往后的关节也退回这一步，再继续单独弯。
				for k in range(h+1,3): a[k]=prev[k]
		target[di]=a

## 弹簧跟随：手指不会瞬间跳到目标角度，而是带一点惯性和回弹。extra 是额外叠加（扣扳机、握紧冲击）。
const HANDLE_GRIP:=[[1.03,1.23,0.84],[1.09,1.24,0.85],[1.12,1.27,0.91],[1.15,1.29,0.94],[0.36,0.57,0.5]]
func animate(dt: float, extra: Array = [], grasp:=0.0):
	var thumb_basis:=Basis.IDENTITY
	var k := 520.0
	var c := 2.0*sqrt(k)*0.72
	for di in digits.size():
		var dg: Dictionary = digits[di]
		var bones: Array = dg.bones
		for j in 3:
			var goal: float = target[di][j]
			if extra.size()>di: goal+=float(extra[di][j])
			var v: float = vel[di][j]
			var x: float = cur[di][j]
			v+=((goal-x)*k-v*c)*dt
			x+=v*dt
			vel[di][j]=v
			cur[di][j]=x
			var bi: int = bones[j]
			var bend:=lerpf(x,HANDLE_GRIP[di][j],grasp)
			var correction:=Quaternion.IDENTITY
			if j==0 and grasp>0:
				# 握拳时四指并拢，拇指从侧面合向食指。
				correction=Quaternion(Vector3.BACK,[-0.30,-0.065,0.052,0.15,-0.105][di]*grasp)
			var rest:Basis=rest_local[bi].basis
			var pose:=correction*rest.get_rotation_quaternion()*Quaternion(Vector3.RIGHT,bend)
			if di==4 and grasp>0:
				# 拇指根部外展，指腹沿食指外侧合拢。各节目标方向均以手掌为坐标系。
				var toward:Vector3=[Vector3(-0.62,0.78,0.04),Vector3(-0.14,0.94,0.33),Vector3(0.27,0.59,0.76)][j]
				var dir:=thumb_basis.inverse()*toward.normalized()
				var folded:=Quaternion(rest.y,dir)*rest.get_rotation_quaternion()
				thumb_basis=thumb_basis*Basis(folded)
				pose=pose.slerp(folded,grasp)
			skel.set_bone_pose_rotation(bi,pose)

func kick_fingers(amount: float):
	for di in digits.size():
		for j in 3:
			vel[di][j]=float(vel[di][j])+amount*(1.0 if j>0 else 0.6)

func snap_to_target():
	for di in digits.size():
		for j in 3:
			cur[di][j]=target[di][j]
			vel[di][j]=0.0
