extends Node3D
## 雪地脚印：主角在室外走动时，每一步在落脚的地方留一个雪地靴印（Decal 投射到地面）。
## 靴印 = 被踩实的浅坑（法线贴图做出凹陷和鞋底花纹）+ 颜色略深略蓝的压实雪。
## 左右脚交替、跟着朝向转；最多保留 MAX 个，超出后复用最旧的那个；屋里不留。

const MAX := 180
var player
var indoor := false
var prints: Array[Decal] = []
var next := 0
var last_step := 0
var side := 1.0
var albedo: ImageTexture
var normal: ImageTexture

func setup(p):
	player=p
	_make_textures()

## 生成靴底贴图：前掌 + 足弓收窄 + 后跟，内部一排排横向防滑齿。
func _make_textures():
	var w := 48
	var h := 112
	var height := Image.create(w,h,false,Image.FORMAT_RGBA8)
	var col := Image.create(w,h,false,Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var v := float(y)/h          # 0 = 鞋头，1 = 鞋跟
			var u := (float(x)+0.5)/w*2.0-1.0
			# 鞋底轮廓的半宽：前掌宽、足弓窄、后跟圆。
			var half := 0.92*sin(PI*clampf(v/0.62,0,1))*0.25+0.68
			if v<0.08: half*=sqrt(maxf(0.0,v/0.08))
			if v>0.6: half=lerpf(0.62,0.7,smoothstep(0.6,0.7,v))
			if v>0.9: half*=sqrt(maxf(0.0,(1.0-v)/0.1))
			if v>0.55 and v<0.66: half*=0.82
			var inside := 1.0-smoothstep(half-0.12,half,absf(u))
			var lug := 0.0
			if inside>0.0:
				var row := fmod(v*14.0,1.0)
				lug=smoothstep(0.25,0.4,row)*(1.0-smoothstep(0.62,0.77,row))
				if absf(u)>half-0.22: lug=1.0
			var depth := inside*(0.75+0.25*lug)
			height.set_pixel(x,y,Color(1.0-depth,1.0-depth,1.0-depth,1.0))
			var shade := 0.48+0.14*lug
			col.set_pixel(x,y,Color(shade,shade+0.04,shade+0.1,inside*0.85))
	height.bump_map_to_normal_map(12.0)
	albedo=ImageTexture.create_from_image(col)
	normal=ImageTexture.create_from_image(height)

func _process(_dt: float):
	if player==null or indoor or not player.is_on_floor(): return
	var step := int(floor(player._step_phase/PI))
	if step==last_step: return
	last_step=step
	if Vector2(player.velocity.x,player.velocity.z).length()<0.5: return
	side=-side
	var basis: Basis = player.global_basis
	var right := basis.x.normalized()
	var pos: Vector3 = player.global_position+right*side*0.11
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.5,pos+Vector3.DOWN*0.6,1)
	q.exclude=[player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty(): return
	var d: Decal
	if prints.size()<MAX:
		d=Decal.new()
		d.texture_albedo=albedo
		d.texture_normal=normal
		d.size=Vector3(0.13,0.25,0.31)
		d.cull_mask=1
		d.normal_fade=0.4
		d.upper_fade=0.1
		d.lower_fade=0.1
		get_tree().current_scene.add_child(d)
		prints.append(d)
	else:
		d=prints[next]
		next=(next+1)%MAX
	var yaw: float = player.global_rotation.y+randf_range(-0.06,0.06)+side*0.05
	pass
	d.global_transform=Transform3D(Basis(Vector3.UP,yaw),(hit.position as Vector3)+Vector3.UP*0.02)
