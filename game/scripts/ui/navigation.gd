extends Control

var city_map := preload("res://scripts/ui/city_map.gd").new()
const COLORS := {"court":"474b41","tower":"b9b1a2","walk":"45433e","road":"696660","building":"bcb8aa","home":"e6b36b","station":"d1c6aa"}
var actor: CharacterBody3D
var dial := ShaderMaterial.new()
var beam := MeshInstance3D.new()
var yaw := 0.0

func setup(player: CharacterBody3D, shapes: Array):
	actor=player
	position=Vector2(112,112)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	# 一次性栅格化街区，移动时只更新采样中心与朝向。
	var atlas := Image.create(2560,2048,false,Image.FORMAT_RGBA8)
	atlas.fill(Color("191816"))
	for kind in COLORS:
		for entry in shapes:
			if entry[1]!=kind: continue
			var rect: Rect2=entry[0]
			var area := Rect2i(Vector2i(rect.position*4)+Vector2i(800,1504),Vector2i(rect.size*4))
			atlas.fill_rect(area,Color(COLORS[kind]))
			if kind=="road":
				atlas.fill_rect(area.grow(-1),Color("504e49"))
			elif kind!="walk" and area.size.x>4 and area.size.y>4:
				atlas.fill_rect(area.grow(-2),Color(COLORS[kind]).darkened(0.34))
	const Edge=preload("res://scripts/world/perimeter.gd")
	for i in Edge.POINTS.size():
		var a:Vector2=Edge.POINTS[i-1]
		var b:Vector2=Edge.POINTS[i]
		var steps:=ceili(a.distance_to(b)*4)
		for j in steps:
			atlas.fill_rect(Rect2i(Vector2i(a.lerp(b,float(j)/steps)*4)+Vector2i(800,1504),Vector2i(4,4)),Color("ff983e"))
	var face := TextureRect.new()
	face.texture=ImageTexture.create_from_image(atlas)
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.position=Vector2(-84,-84)
	face.size=Vector2(168,168)
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	dial.shader=preload("res://scripts/ui/radar.gdshader")
	face.material=dial
	add_child(face)
	move_child(face,0)
	# 远景面片保持正东方位，使用场景深度遮挡。
	var plane := QuadMesh.new()
	plane.size=Vector2(110,520)
	beam.mesh=plane
	var light := ShaderMaterial.new()
	light.shader=preload("res://scripts/world/east.gdshader")
	light.render_priority=-20
	beam.material_override=light
	beam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	actor.add_child(beam)
	beam.top_level=true
	beam.rotation.y=-PI/2
	face.show_behind_parent=true
	_process(0.0)

func _process(_dt: float):
	var p := actor.global_position
	beam.global_position=Vector3(p.x+720,250,p.z)
	yaw=actor.global_rotation.y
	dial.set_shader_parameter("center",Vector2(p.x,p.z))
	dial.set_shader_parameter("east",Vector2.RIGHT.rotated(yaw))
	queue_redraw()

func _draw():
	draw_arc(Vector2.ZERO,89,PI*0.57,PI*1.43,60,Color("edac5c"),2,true)
	draw_arc(Vector2.ZERO,85,0,TAU,128,Color("151412ed"),4,true)
	draw_arc(Vector2.ZERO,84,0,TAU,128,Color("e6dfceb0"),1.2,true)
	for i in 36:
		var d := Vector2.UP.rotated(yaw+i*TAU/36)
		draw_line(d*83,d*(76 if i%9==0 else 80),Color("f3e9d6ac"),1.3,true)
	var north := Vector2.UP.rotated(yaw)*65
	draw_string(ThemeDB.fallback_font,north+Vector2(-5,5),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
	var east := Vector2.RIGHT.rotated(yaw)
	var tip := east*83
	draw_circle(tip,7,Color("161510"))
	draw_circle(tip,5,Color("379bff"))
	draw_circle(tip,2.9,Color("d2faff"))
	draw_line(east*64,east*74,Color("87dfff"),2,true)
	var arrow := PackedVector2Array([Vector2(0,-11),Vector2(8,8),Vector2(0,5),Vector2(-8,8)])
	draw_circle(Vector2.ZERO,12,Color("181611ca"))
	draw_colored_polygon(arrow,Color("fff6df"))

	if city_map.truck and not city_map.truck.actor:
		var car_delta:Vector2=(city_map.truck_pos()-Vector2(actor.global_position.x,actor.global_position.z)).rotated(yaw)*84.0/46.0
		var icon:=car_delta.limit_length(70)
		if icon.length()<23:icon=icon.normalized()*23 if icon.length()>0.01 else Vector2(23,0)
		city_map.draw_truck(self,icon,10)
		if car_delta.length()>84:draw_line(icon,icon+icon.normalized()*13,Color("61e6dd"),2,true)
	if city_map.waypoint.is_finite():
		var delta := city_map.waypoint-Vector2(actor.global_position.x,actor.global_position.z)
		var d := delta.rotated(yaw)*84.0/46.0
		var mark := d.limit_length(73.0)
		draw_circle(mark,7,Color("17140f"))
		draw_arc(mark,5,0,TAU,30,Color("ff922a"),2,true)
		if d.length()>84:
			draw_line(mark,mark+d.normalized()*10,Color("ff922a"),2.5,true)
		draw_string(ThemeDB.fallback_font,Vector2(-35,110),"%d m"%delta.length(),HORIZONTAL_ALIGNMENT_CENTER,70,16,Color("ffaf50"))
