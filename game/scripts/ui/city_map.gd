extends CanvasLayer

const AMBER := Color("ff983e")
const PAPER := Color("eee9df")
const Edge=preload("res://scripts/world/perimeter.gd")
const LIMIT := Rect2(-160,-355,565,474)
var actor: CharacterBody3D
var weapon
var shapes: Array
var surface := Control.new()
var center := Vector2(0,-124)
var zoom := 0.5
var waypoint := Vector2.INF
var prior_mouse := Input.MOUSE_MODE_VISIBLE
var press := Vector2.ZERO
var dragging := false
var moved := false
var cursor := Vector2.ZERO

var truck:Node3D
func truck_pos()->Vector2:
	return Vector2(truck.global_position.x,truck.global_position.z)
static func draw_truck(canvas:Control,p:Vector2,r:float):
	var ink:=Color("61e6dd")
	canvas.draw_circle(p,r,Color("0b1d22"))
	canvas.draw_arc(p,r,0,TAU,24,ink,1.4,true)
	var u:=r/10
	canvas.draw_rect(Rect2(p+Vector2(-7,-2)*u,Vector2(14,5)*u),ink)
	canvas.draw_polyline(PackedVector2Array([p+Vector2(-5,-1)*u,p+Vector2(-3,-5)*u,p+Vector2(2,-5)*u,p+Vector2(5,-1)*u]),ink,u*1.6,true)
	for i in [-4,4]:canvas.draw_circle(p+Vector2(i,4)*u,1.65*u,ink)
var sites := [[Vector2(207,-29),"东区市场","MARKET"],[Vector2(207,42),"市政仓库","SERVICE"],[Vector2(0,-245),"高楼区","NORTH"],[Vector2(89,-126),"社区球场","COURT"],[Vector2(25,-14),"高架站","LARAMIE"],[Vector2(13,25),"安全屋","HOME"],[Vector2(-93,31),"西侧仓区","DEPOT"],[Vector2(280,-10),"东站","CICERO"],[Vector2(-91,81),"市政厅公园","AUSTIN"]]

func index_at(p: Vector2) -> int:
	if surface.size.x<1050 or p.x<23 or p.x>209 or p.y<121: return -1
	var i := floori((p.y-121)/42)
	return i if i>=0 and i<sites.size() else -1

func setup(player,gun,geometry):
	actor=player
	sites.push_front([truck_pos(),"我的车辆","F-150"])
	weapon=gun
	shapes=geometry
	layer=40
	process_mode=Node.PROCESS_MODE_ALWAYS
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.draw.connect(_paint)
	surface.resized.connect(surface.queue_redraw)
	hide()

func origin() -> Vector2:
	return surface.size*0.5

func scale_px() -> float:
	return zoom*maxf(surface.size.x/191.0,surface.size.y/108.0)*2.0

func overview() -> float:
	return minf(surface.size.y*0.81/LIMIT.size.y,surface.size.x*0.65/LIMIT.size.x)*zoom/scale_px()

func screen(p: Vector2) -> Vector2:
	return origin()+(p-center)*scale_px()

func world(p: Vector2) -> Vector2:
	return center+(p-origin())/scale_px()

func player_pos() -> Vector2:
	return Vector2(actor.global_position.x,actor.global_position.z)

func toggle():
	var bag:=get_tree().get_first_node_in_group("inventory_panel") as CanvasLayer
	if bag and bag.visible:return
	if visible:
		hide()
		preload("res://autoload/input_setup.gd").mouse(prior_mouse)
		get_tree().paused=false
	else:
		if get_tree().paused: return
		prior_mouse=Input.mouse_mode
		weapon.held=false
		weapon.tap=false
		dragging=false
		get_tree().paused=true
		preload("res://autoload/input_setup.gd").mouse(Input.MOUSE_MODE_VISIBLE)
		zoom=0.5
		sites[0][0]=truck_pos()
		center=player_pos()
		cursor=origin()
		show()
		surface.queue_redraw()

func _input(e: InputEvent):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode==KEY_M or (visible and e.keycode==KEY_ESCAPE):
			toggle()
			get_viewport().set_input_as_handled()
			return
	if not visible: return
	get_viewport().set_input_as_handled()
	if e is InputEventKey and e.pressed and e.keycode==KEY_SPACE:
		center=player_pos()
	if e is InputEventKey and e.pressed and e.physical_keycode==KEY_F:
		zoom=overview()
		center=LIMIT.get_center()
	if e is InputEventMouse:
		cursor=e.position
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT and e.pressed and index_at(cursor)>=0:
			waypoint=sites[index_at(cursor)][0]
			center=waypoint
			dragging=false
		elif e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			if dragging and not moved and cursor.distance_to(press)<5 and Edge.contains(world(cursor)):
				waypoint=world(cursor)
			dragging=false
		elif e.pressed:
			match e.button_index:
				MOUSE_BUTTON_LEFT:
					dragging=true
					moved=false
					press=cursor
				MOUSE_BUTTON_RIGHT: waypoint=Vector2.INF
				MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
					var anchor := world(cursor)
					zoom=clampf(zoom*(1.24 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.24),overview(),1.0)
					center+=anchor-world(cursor)
					if zoom<=overview()+0.0001: center=LIMIT.get_center()
	if dragging and e is InputEventMouseMotion:
		if not moved and cursor.distance_to(press)>4:
			moved=true
			center-=(cursor-press)/scale_px()
		elif moved:
			center-=e.relative/scale_px()
	center=center.clamp(LIMIT.position,LIMIT.end)
	surface.queue_redraw()

func label(at: Vector2, words: String, size := 16, color := PAPER):
	surface.draw_string(ThemeDB.fallback_font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func line(a: Vector2,b: Vector2,c: Color,w:=1.0):
	surface.draw_line(a,b,c,w,true)

func _caption(at:Vector2,e:Array,focus:bool,used:Array):
	var font:=ThemeDB.fallback_font
	var width:=maxf(font.get_string_size(e[2],HORIZONTAL_ALIGNMENT_LEFT,-1,14).x,font.get_string_size(e[3],HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)+16
	var box:=Rect2((at-Vector2(width/2,20)).round(),Vector2(width,40))
	if not focus:
		for other in used:
			if other.intersects(box):return
	else:
		box.position=box.position.clamp(Vector2(5,5),surface.size-box.size-Vector2(5,5))
	used.append(box.grow(3))
	surface.draw_rect(box,Color("191915ed"))
	surface.draw_rect(Rect2(box.position,Vector2(2,40)),AMBER if focus else Color("ad8555"))
	for j in 2:
		surface.draw_string(font,box.position+Vector2(2,16+17*j),e[2+j],HORIZONTAL_ALIGNMENT_CENTER,width-4,14-2*j,PAPER if j==0 else AMBER)

func _draw_district(bounds:Rect2,player_at:Vector2):
	var loop:=PackedVector2Array()
	for p in Edge.POINTS:loop.append(screen(p))
	loop.append(loop[0])
	surface.draw_polyline(loop,Color("271b16"),6,true)
	surface.draw_polyline(loop,Color("ce6129"),3,true)
	for i in range(loop.size()-1):
		surface.draw_dashed_line(loop[i],loop[i+1],AMBER,2,10)
	var used:=[Rect2(player_at-Vector2(21,21),Vector2(42,42)),Rect2(screen(truck_pos())-Vector2(15,15),Vector2(30,30))]
	var hovered:Array=[]
	for e in shapes:
		if e[2]=="":continue
		var r:Rect2=e[0]
		var area:=Rect2(screen(r.position),r.size*scale_px())
		if not area.intersects(bounds):continue
		if area.has_point(cursor) and index_at(cursor)<0:
			hovered=e
			surface.draw_rect(area,AMBER,false,2)
		elif zoom>=0.32 and area.size.x>50:
			_caption(area.get_center(),e,false,used)
	if not hovered.is_empty():
		_caption(cursor+Vector2(0,-39),hovered,true,used)

func _paint():
	var size := surface.size
	var px := scale_px()
	var bounds := Rect2(Vector2.ZERO,size)
	var muted := Color("aaa79f")
	surface.draw_rect(bounds,Color("1c1c1a"))
	# 道路外缘、内院和建筑投影。
	for entry in shapes:
		var r: Rect2=entry[0]
		var rect := Rect2(screen(r.position),r.size*px)
		if not bounds.intersects(rect.grow(30)): continue
		if entry[1]=="road":
			surface.draw_rect(rect.grow(0.38*px),Color("777266"))
		elif entry[1]=="building" or entry[1]=="tower":
			surface.draw_rect(rect.grow(px*1.3),Color("2c2b27"))
			surface.draw_rect(Rect2(rect.position+Vector2(-1,1.2)*px,rect.size),Color("0d0d0bc0"))
	for kind in ["court","walk","road","building","tower","station","home"]:
		for entry in shapes:
			if entry[1]!=kind: continue
			var r: Rect2=entry[0]
			var rect := Rect2(screen(r.position),r.size*px)
			if not bounds.intersects(rect): continue
			if kind=="court":
				surface.draw_rect(rect,Color("41453c"))
				surface.draw_rect(rect.grow(-2),Color("716e60"),false,1)
				surface.draw_arc(rect.get_center(),px*3.1,0,TAU,24,muted,1,true)
				continue
			if kind=="walk" or kind=="road":
				surface.draw_rect(rect,Color("474640") if kind=="road" else Color("393833"))
				continue
			var h := (30 if kind=="tower" else 5)*zoom
			if zoom>=0.24 and kind=="building":
				var footprint := rect.grow(-0.6)
				surface.draw_rect(footprint,Color("625f57"))
				surface.draw_rect(footprint,Color("afa899"),false,1.2)
				surface.draw_rect(footprint.grow(-2),Color("817b6f"),false,1)
				continue
			var lift := Vector2(0.32,-1)*h
			var tint := Color("827f76")
			if kind=="home" or kind=="station": tint=Color("cb7834")
			if kind=="tower": tint=Color("aaa499")
			surface.draw_rect(rect,Color("080805"))
			surface.draw_rect(Rect2(rect.position+Vector2(0,lift.y),rect.size+Vector2(lift.x,h)),tint.darkened(0.56))
			var roof := Rect2(rect.position+lift,rect.size)
			surface.draw_rect(roof,tint)
			surface.draw_rect(roof,tint.lightened(0.25),false,1)
			if kind=="tower":
				surface.draw_rect(roof.grow(-rect.size.x*0.12),Color("c1b9ac"),false,1)
				for floor_num in range(2,int(h),3):
					var start := roof.position+Vector2(-floor_num*0.32,rect.size.y+floor_num)
					line(start,start+Vector2(rect.size.x,0),Color("1d181677"))
	if zoom>=0.24:
		for entry in shapes:
			if entry[1] not in ["partition","entry","tree"]: continue
			var r: Rect2=entry[0]
			var rect := Rect2(screen(r.position),r.size*px)
			if not bounds.intersects(rect): continue
			if entry[1]=="tree":
				var tr := rect.get_center()
				surface.draw_circle(tr,px*1.27,Color("3e4037"))
				surface.draw_arc(tr,px*1.25,0,TAU,14,Color("716d5b"),1,true)
				surface.draw_circle(tr,px*0.38,Color("242624"))
			elif entry[1]=="entry":
				surface.draw_rect(rect.grow(2),Color("221a13"))
				surface.draw_rect(rect.grow(0.55),AMBER)
			else:
				surface.draw_rect(rect.grow(0.47),Color("c4bdb0"))
	var track := PackedVector2Array()
	for site in sites:
		if site[2]=="F-150":continue
		var point := screen(site[0])
		if point.distance_to(screen(player_pos()))>21 and (not waypoint.is_finite() or point.distance_to(screen(waypoint))>26):
			var diamond := PackedVector2Array([point+Vector2.UP*7,point+Vector2.RIGHT*7,point+Vector2.DOWN*7,point+Vector2.LEFT*7])
			surface.draw_colored_polygon(diamond,Color("201d19"))
			diamond.append(diamond[0])
			surface.draw_polyline(diamond,AMBER,1.6,true)
	var street_line := Color("d7c39666")
	for road in [[Vector2(-155,-20),Vector2(402,-20)],[Vector2(0,-14),Vector2(0,107)],[Vector2(90,-15),Vector2(90,107)],[Vector2(0,-355),Vector2(0,-224)],[Vector2(-155,-230),Vector2(155,-230)],[Vector2(-155,-293),Vector2(155,-293)]]:
		surface.draw_dashed_line(screen(road[0]),screen(road[1]),street_line,1.3,px*1.3)
	if zoom>=0.25:
		for s in [-1,1]:
			for j in range(-4,5):
				var crossing := screen(Vector2(8*s,j-20))
				surface.draw_rect(Rect2(crossing-Vector2(px*1.06,0),Vector2(px*2.12,px*0.39)),Color("c9c4b069"))
	for lane in [0,62,-62,117,-117]:
		surface.draw_dashed_line(screen(Vector2(lane,-222)),screen(Vector2(lane,-50)),street_line,1,5)
	if Edge.contains(world(cursor)) and index_at(cursor)<0:
		line(cursor-Vector2(8,0),cursor+Vector2(8,0),AMBER)
		line(cursor-Vector2(0,8),cursor+Vector2(0,8),AMBER)
	for v in [Vector2(-155,-32),Vector2(-72,-32),Vector2(-60,-30),Vector2(-48,-23),Vector2(-36,-20),Vector2(402,-20)]:
		track.append(screen(v))
	surface.draw_polyline(track,Color("201e1c"),maxf(4.0,px*0.86),true)
	surface.draw_polyline(track,Color("dec38b"),1.4,true)
	var here := player_pos()
	var a := screen(here)
	_draw_district(bounds,a)
	for item in [] if zoom>=0.32 else [[Vector2(-52,-20),"W LAKE ST"],[Vector2(60,-20),"LARAMIE  /  CTA"],[Vector2(23,26),"安全屋"],[Vector2(-93,31),"西侧仓区"],[Vector2(-54,-291),"高楼区"]]:
		var pos := screen(item[0])
		var text_size := 14
		if pos.x<62 or pos.x>size.x-68 or pos.y>size.y-83 or pos.y<40: continue
		if absf(pos.x-a.x)<81 and absf(pos.y-a.y)<27: pos.y+=38
		var length := ThemeDB.fallback_font.get_string_size(item[1],HORIZONTAL_ALIGNMENT_LEFT,-1,text_size).x
		surface.draw_rect(Rect2(pos-Vector2(length/2+5,12),Vector2(length+10,22)),Color("151411ed"))
		label(pos+Vector2(-length/2,4),item[1],text_size)
	var marked := waypoint.is_finite()
	if marked:
		var b := screen(waypoint)
		surface.draw_dashed_line(a,b,Color("ff993fcf"),2.5,8)
		# 目标在屏幕外时把距离标在边缘，保持真实方位。
		var dir := b-origin()
		var scale_to_edge := maxf(1.0,maxf(absf(dir.x)/(size.x*0.5-93),absf(dir.y)/(size.y*0.5-89)))
		b=origin()+dir/scale_to_edge
		surface.draw_circle(b,15,Color("231910"))
		for radius in [15,8]:
			surface.draw_arc(b,radius,0,TAU,36,AMBER,2,true)
		surface.draw_circle(b,4,AMBER)
		var meters := "%d m"%roundi(here.distance_to(waypoint))
		surface.draw_rect(Rect2(b+Vector2(16,-28),Vector2(68,25)),Color("171412ef"))
		label(b+Vector2(21,-9),meters,16,AMBER)
	var spot:=screen(truck_pos())
	var icon:=spot
	if spot.distance_to(a)<39:
		icon+=Vector2(37,-37)
		line(spot,icon,Color("61e6dd"),1.6)
	draw_truck(surface,icon,14)
	label(icon+Vector2(19,5),"F-150  %d m"%roundi(here.distance_to(truck_pos())),15,Color("61e6dd"))
	var front := Vector2.UP.rotated(-actor.global_rotation.y)
	surface.draw_arc(a,27,front.angle()-0.65,front.angle()+0.65,20,AMBER,2.0,true)
	surface.draw_arc(a,31,0,TAU,48,Color("ffa34883"),1.0,true)
	surface.draw_circle(a,14,Color("131210"))
	surface.draw_arc(a,15,0,TAU,44,AMBER,2,true)
	surface.draw_colored_polygon(PackedVector2Array([a+front*12,a+front.rotated(2.42)*11,a-front*4,a+front.rotated(-2.42)*11]),PAPER)
	# 屏幕四边只覆盖紧凑的浮动控件，不单独切出地图窗口。
	var bg := Color("131210ef")
	var zone := "高楼区" if here.y< -224 else ("北侧街区" if here.y< -45 else ("Lake Street" if here.y<0 else "住宅街"))
	surface.draw_rect(Rect2(23,23,248,78),bg)
	surface.draw_rect(Rect2(23,23,4,78),AMBER)
	label(Vector2(44,53),"01   /   奥斯汀 · 湖街",18,AMBER)
	label(Vector2(44,83),"AUSTIN   /   "+zone,15)
	if size.x>=1050:
		for i in sites.size():
			var y := 121+i*42
			var current: bool=waypoint==sites[i][0] or index_at(cursor)==i
			surface.draw_rect(Rect2(23,y,186,38),Color("57351bed") if current else Color("161512dc"))
			surface.draw_rect(Rect2(23,y,3,38),AMBER if current else Color("85603c"))
			label(Vector2(38,y+25),sites[i][1],15)
			label(Vector2(143,y+25),"%d m"%roundi(here.distance_to(sites[i][0])),14,AMBER)
	var x := size.x-204
	surface.draw_rect(Rect2(x,23,181,50),bg)
	label(Vector2(x+16,55),"↑  N",18)
	label(Vector2(x+96,55),"%d%%"%roundi(zoom*100),21,AMBER)
	if marked:
		var bearing := fposmod(rad_to_deg((waypoint-here).angle())+90,360)
		surface.draw_rect(Rect2(x-41,83,222,74),bg)
		label(Vector2(x-23,111),"标记点    /    直线距离",15,muted)
		label(Vector2(x-23,141),"%d m      %03d°"%[roundi(here.distance_to(waypoint)),roundi(bearing)%360],19,AMBER)
	var unit := 50 if zoom<0.19 else (20 if zoom<0.45 else 10)
	var bar := unit*px
	surface.draw_rect(Rect2(23,size.y-67,bar+91,44),bg)
	line(Vector2(39,size.y-44),Vector2(39+bar,size.y-44),PAPER,2)
	label(Vector2(49+bar,size.y-39),"%d m"%unit,14)
	var controls := "滚轮 缩放     拖动 平移     左键 标记     右键 清除     空格 定位     F 全区     M 关闭"
	var width := ThemeDB.fallback_font.get_string_size(controls,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var left := maxf(0,(size.x-width)/2)
	surface.draw_rect(Rect2(left-16,size.y-67,width+32,44),bg)
	label(Vector2(left,size.y-39),controls,15)
	if size.x>=1120:
		surface.draw_rect(Rect2(x+30,size.y-67,151,44),bg)
		label(Vector2(x+50,size.y-39),"正东光柱  →",15,Color("81caff"))
