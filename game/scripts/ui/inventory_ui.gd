extends CanvasLayer

const Mouse=preload("res://autoload/input_setup.gd")
const Grid=preload("res://scripts/world/item_grid.gd")
const Catalog=preload("res://scripts/world/item_catalog.gd")
const Previews=preload("res://scripts/ui/item_previews.gd")
var bag:=Grid.new()
var actor
var weapon
var loot_world
var chest
var surface:=Control.new()
var selected:Dictionary={}
var selected_grid
var dragged:Dictionary={}
var origin_grid
var turned:=false
var grab:=Vector2i.ZERO
var prior_mouse:=Input.MOUSE_MODE_CAPTURED
var storage_scroll:=0
var press:=Vector2.INF
var pointer:=Vector2.ZERO
var status:=""
var sound:=AudioStreamPlayer.new()
var previews:=Previews.new()
var hud_was_visible:=true
var cell:=48.0
var visible_rows:=7
var transition:Tween
var closing:=false
var after_close:=Callable()
var frame:=Rect2()
var pack_area:=Rect2()
var chest_area:=Rect2()
var details:=Rect2()
var drop_area:=Rect2()
var action_area:=Rect2()
var font:Font
const PAPER:=Color("e6e6e4")
const MUTE:=Color("bcbcb9")
const EDGE:=Color("fbf8ea39")
const PANEL:=Color("272726dc")
const FILL:=Color("141414f1")
const FOCUS:=Color("b9b6a9")
const INVALID:=Color("aa8075")

func _ready():
	add_to_group("inventory_panel")
	layer=81
	process_mode=Node.PROCESS_MODE_ALWAYS
	font=ThemeDB.fallback_font
	surface.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.draw.connect(_paint)
	surface.resized.connect(_layout)
	add_child(previews)
	previews.changed.connect(surface.queue_redraw)
	add_child(sound)
	sound.bus=&"SFX"
	sound.volume_db=-7.0
	sound.stream=preload("res://scripts/audio/sfx.gd").get_stream("backpack_open")
	hide()

func open(box=null):
	if visible or get_tree().paused or actor._busy or actor.drinking:return
	chest=box
	if chest:chest.set_open(true)
	selected={}
	selected_grid=null
	dragged={}
	storage_scroll=0
	status=""
	prior_mouse=Input.mouse_mode
	if is_instance_valid(weapon):
		weapon.held=false
		weapon.tap=false
	var hud:=get_tree().get_first_node_in_group("hud") as CanvasLayer
	if hud:
		hud_was_visible=hud.visible
		hud.hide()
	Mouse.mouse(Input.MOUSE_MODE_VISIBLE)
	show()
	_layout()
	surface.position=Vector2(22,9)
	surface.modulate.a=0.0
	transition=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	transition.tween_property(surface,"position",Vector2.ZERO,.21).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	transition.tween_property(surface,"modulate:a",1.0,.18)
	if sound.stream:
		sound.stream=preload("res://scripts/audio/sfx.gd").get_stream("door_open" if chest else "backpack_open")
		sound.play()

func close(immediate:=false):
	if closing:return
	if transition:transition.kill()
	if immediate:
		_finish_close()
		return
	closing=true
	transition=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	transition.tween_property(surface,"position",Vector2(18,7),.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	transition.tween_property(surface,"modulate:a",0.0,.16)
	transition.finished.connect(_finish_close)

func _finish_close():
	closing=false
	surface.position=Vector2.ZERO
	dragged={}
	press=Vector2.INF
	hide()
	var hud:=get_tree().get_first_node_in_group("hud") as CanvasLayer
	if hud:hud.visible=hud_was_visible
	if is_instance_valid(chest):chest.set_open(false)
	chest=null
	Mouse.mouse(prior_mouse)
	var next:=after_close
	after_close=Callable()
	if next.is_valid():next.call()

func _process(_dt:float) -> void:
	if visible and not closing and is_instance_valid(chest) and actor.global_position.distance_squared_to(chest.global_position)>10.24:
		close()

func _layout():
	var size:=get_viewport().get_visible_rect().size
	var margin:=clampf(size.x*.026,14,64)
	var side:=clampf(size.x*.18,172,295)
	var columns:=Grid.WIDTH*(2 if chest else 1)
	var available:=size.x*.87-side-(24.0 if chest else 12.0)
	cell=clampf(floorf(minf(available/columns,(size.y-190.0)/Grid.BAG_ROWS)),12.0,76.0)
	visible_rows=clampi(int((size.y-190.0)/cell),Grid.BAG_ROWS,12) if chest else Grid.BAG_ROWS
	var wide:=cell*columns+side+(24.0 if chest else 12.0)
	var left:=(size.x-wide)*.5
	if not chest:left+=minf(size.x*.055,maxf(0.0,left-margin))
	var y:=maxf(68,(size.y-120.0-visible_rows*cell)*.5)
	chest_area=Rect2(left,y,cell*Grid.WIDTH,visible_rows*cell) if chest else Rect2()
	var x:=left+(chest_area.size.x+12 if chest else 0.0)
	pack_area=Rect2(x,y,cell*Grid.WIDTH,cell*Grid.BAG_ROWS)
	details=Rect2(pack_area.end.x+12,y-48,side,visible_rows*cell+48)
	frame=Rect2(left,y-48,wide,visible_rows*cell+48)
	drop_area=Rect2(left,frame.end.y+14,wide,40)
	action_area=Rect2(details.position.x+12,details.end.y-49,details.size.x-24,34)
	surface.queue_redraw()

func _input(event):
	if closing or (visible and transition and transition.is_running()):
		if event is InputEventMouse or event is InputEventKey:get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_TAB:
			if visible:close()
			elif not get_tree().paused and is_instance_valid(actor):open()
			else:return
			get_viewport().set_input_as_handled()
			return
		if not visible:return
		match event.physical_keycode:
			KEY_ESCAPE: close()
			KEY_R: _rotate_item()
		get_viewport().set_input_as_handled()
		return
	if not visible:return
	if event is InputEventMouseMotion:
		pointer=event.position
		if press.is_finite() and dragged.is_empty() and not selected.is_empty() and pointer.distance_to(press)>5.0:
			dragged=selected
			origin_grid=selected_grid
			turned=dragged.turned
			var bounds:=chest_area if chest and selected_grid==chest.storage else pack_area
			grab=_at(bounds,press)-Vector2i(dragged.pos)
		surface.queue_redraw()
	if event is InputEventMouseButton:
		pointer=event.position
		if chest and chest_area.has_point(pointer) and event.pressed:
			if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:storage_scroll+=2
			if event.button_index==MOUSE_BUTTON_WHEEL_UP:storage_scroll-=2
			storage_scroll=clampi(storage_scroll,0,maxi(0,chest.storage.rows()-visible_rows))
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				if action_area.has_point(pointer) and not selected.is_empty():
					_quick_action()
				else:
					_select(pointer)
					press=pointer if not selected.is_empty() else Vector2.INF
			else:
				press=Vector2.INF
				if not dragged.is_empty():_release_drag()
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			_select(pointer)
			if chest and not selected.is_empty():_quick_action()
		surface.queue_redraw()
	get_viewport().set_input_as_handled()

func _at(area:Rect2,p:Vector2)->Vector2i:
	var at:=Vector2i(((p-area.position)/cell).floor())
	if chest and area==chest_area:at.y+=storage_scroll
	return at

func _select(p:Vector2):
	selected={}
	selected_grid=null
	var area:=pack_area
	var grid=bag
	if chest and chest_area.has_point(p):
		area=chest_area
		grid=chest.storage
	elif not pack_area.has_point(p):return
	var at:=_at(area,p)
	for item in grid.items:
		if Rect2i(item.pos,Grid.footprint(item,item.turned)).has_point(at):
			selected=item
			selected_grid=grid
			return

func _rotate_item():
	if not dragged.is_empty():
		var before:=Grid.footprint(dragged,turned)
		grab=Vector2i(before.y-1-grab.y,grab.x) if not turned else Vector2i(grab.y,before.x-1-grab.x)
		turned=not turned
	elif not selected.is_empty():
		status="" if selected_grid.place(selected,selected.pos,not selected.turned) else "周围空间不足，无法旋转"
	surface.queue_redraw()

func _release_drag():
	var area:=pack_area
	var grid=bag
	if chest and chest_area.has_point(pointer):
		area=chest_area
		grid=chest.storage
	if area.has_point(pointer):
		if grid.place(dragged,_at(area,pointer)-grab,turned,origin_grid):
			selected_grid=grid
			status=""
		else:status="这里放不下，或已超过负重"
	elif drop_area.has_point(pointer) or not frame.has_point(pointer):
		var item:=dragged
		if origin_grid.remove(item):
			loot_world.drop(item,actor)
			close()
	dragged={}

func _quick_action():
	if chest:
		var target=bag if selected_grid==chest.storage else chest.storage
		if target.add(selected,selected_grid):
			status="已转移 "+selected.label
			selected_grid=target
		else:status="背包没有足够的空格，或已超过负重"
	elif selected.category=="drink":
		var item_to_drink:=selected
		var source=selected_grid
		after_close=func():weapon.drink.start(item_to_drink,source)
		close()
	elif selected.category=="food" and selected.get("product_kind","") in ["soup","jar","sugar","shaker","squeeze"]:
		# 罐头、玻璃罐、调味瓶没法直接咬：照旧直接使用
		var nourishment:float=clampf(selected.kg*.5,.10,.48)
		actor.satiety=minf(1.0,actor.satiety+nourishment)
		status="已使用 "+selected.label
		selected_grid.remove(selected)
		selected={}
	elif selected.category=="food":
		var item_to_eat:=selected
		var source=selected_grid
		after_close=func():weapon.eat.start(item_to_eat,source)
		close()
	surface.queue_redraw()

func _capacity(item:Dictionary) -> int:
	if item.has("ml_max"):return int(item.ml_max)
	var full:int={"water":500,"can":355,"soda2l":2000,"wine":750}.get(item.get("product_kind",""),0)
	if item.get("product_kind","")=="jug":full=4000 if item.get("design",0)==0 and item.get("icon",0)==-1 else 3780
	return maxi(maxi(full,int(item.ml)),1)

func _text(p:Vector2,text:String,size:=16,color:=PAPER,max_width:=-1):
	surface.draw_string(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,max_width,size,color)

func _tile(rect:Rect2,item:Dictionary,is_turned:bool,emphasis:bool):
	surface.draw_rect(rect,FILL)
	surface.draw_rect(rect,FOCUS if emphasis else EDGE,false,1)
	var pic:=rect.grow(-5)
	pic.size.y=maxf(7,pic.size.y-18)
	var image:=previews.texture_for(item)
	if image:
		var extent:=minf(pic.size.x,pic.size.y)
		surface.draw_set_transform(pic.get_center(),PI*.5 if is_turned else 0.0)
		surface.draw_texture_rect(image,Rect2(-Vector2.ONE*extent/2,Vector2.ONE*extent),false)
		surface.draw_set_transform(Vector2.ZERO)
	_text(rect.position+Vector2(5,rect.size.y-5),item.label,clampi(int(cell*.27),10,16),PAPER,maxi(6,int(rect.size.x)-10))

func _panel(area:Rect2,grid,title:String,first_row:int,rows:int):
	var box:=Rect2(area.position-Vector2(0,48),area.size+Vector2(0,48))
	surface.draw_rect(box,PANEL)
	surface.draw_rect(box,EDGE,false)
	_text(box.position+Vector2(11,30),title,19)
	var cells:=Rect2i(0,first_row,Grid.WIDTH,rows)
	for y in rows:
		for x in Grid.WIDTH:
			var cell_rect:=Rect2(area.position+Vector2(x,y)*cell,Vector2.ONE*cell)
			surface.draw_rect(cell_rect,Color("11111174"))
			surface.draw_rect(cell_rect,EDGE,false)
	for item in grid.items:
		var at:=Rect2i(item.pos,Grid.footprint(item,item.turned)).intersection(cells)
		if at.size.x==0 or at.size.y==0:continue
		var rect:=Rect2(area.position+Vector2(at.position-Vector2i(0,first_row))*cell,Vector2(at.size)*cell).grow(-2)
		_tile(rect,item,item.turned,is_same(item,selected))
	if not dragged.is_empty() and area.has_point(pointer):
		var at:=_at(area,pointer)-grab
		var shape:=Grid.footprint(dragged,turned)
		var visible_rect:=Rect2i(at,shape).intersection(cells)
		var rect:=Rect2(area.position+Vector2(visible_rect.position-Vector2i(0,first_row))*cell,Vector2(visible_rect.size)*cell)
		surface.draw_rect(rect,Color("cfcbb04d") if grid.can_place(dragged,at,turned) else Color("b97b6d58"),true)

func _paint():
	if not visible:return
	surface.draw_rect(Rect2(Vector2.ZERO,surface.size),Color("08080886"))
	if chest:
		_panel(chest_area,chest.storage,chest.title,storage_scroll,visible_rows)
		_text(chest_area.position+Vector2(9,chest_area.size.y-9),"滚轮浏览  ·  不限容量",13,MUTE)
	_panel(pack_area,bag,"随身背包",0,Grid.BAG_ROWS)
	var w:=bag.weight()
	_text(pack_area.position+Vector2(0,pack_area.size.y+23),"负重  %.1f / %.1f kg"%[w,Grid.LIMIT],15,MUTE)
	surface.draw_rect(Rect2(pack_area.position+Vector2(0,pack_area.size.y+31),Vector2(pack_area.size.x,3)),EDGE)
	surface.draw_rect(Rect2(pack_area.position+Vector2(0,pack_area.size.y+31),Vector2(pack_area.size.x*w/Grid.LIMIT,3)),FOCUS)
	surface.draw_rect(details,PANEL)
	surface.draw_rect(details,EDGE,false)
	_text(details.position+Vector2(12,30),"物品详情",19)
	if selected.is_empty():
		_text(details.position+Vector2(12,62),"选择物品",15,MUTE)
	else:
		var x:=details.position.x+12
		var y:=details.position.y+57
		_tile(Rect2(x,y,details.size.x-24,116),selected,selected.turned,false)
		_text(Vector2(x,y+143),Catalog.CATEGORIES[selected.category],15,MUTE)
		_text(Vector2(x,y+168),"%.2f kg  ·  %d × %d 格"%[selected.kg,Grid.footprint(selected,selected.turned).x,Grid.footprint(selected,selected.turned).y],15)
		var description:String=selected.description
		var count:=maxi(8,int((details.size.x-24)/15))
		var lines:=0
		for i in range(0,description.length(),count):
			_text(Vector2(x,y+197+int(i/float(count))*21),description.substr(i,count),15,MUTE)
			lines+=1
		var below:=y+197+lines*21
		if selected.has("ml"):
			# 余量进度条：灰底 + 液体颜色的填充，右边写 mL
			var full:=_capacity(selected)
			var ratio:=clampf(float(selected.ml)/float(full),0.0,1.0)
			var bar_w:=details.size.x-24
			_text(Vector2(x,below+4),"余量",14,MUTE)
			_text(Vector2(x+bar_w-110,below+4),"%d / %d mL"%[selected.ml,full],14,PAPER,110)
			var bar:=Rect2(x,below+12,bar_w,10)
			surface.draw_rect(bar,Color("1a1a19d0"))
			surface.draw_rect(Rect2(bar.position,Vector2(bar.size.x*ratio,bar.size.y)),Color("7fa9c4") if ratio>.2 else Color("c4876f"))
			for k in range(1,4):
				surface.draw_line(bar.position+Vector2(bar.size.x*k/4.0,0),bar.position+Vector2(bar.size.x*k/4.0,bar.size.y),Color("0000005a"),1)
			surface.draw_rect(bar,EDGE,false)
			below+=34
		if selected_grid==bag and not chest:
			_text(Vector2(x,maxf(y+250,below+14)),"饱腹 %d%%  ·  水分 %d%%"%[actor.satiety*100,actor.hydration*100],14,MUTE)
		if chest or selected.category in ["food","drink"]:
			surface.draw_rect(action_area,Color("444442"))
			surface.draw_rect(action_area,EDGE,false)
			_text(action_area.position+Vector2(10,22),("放入储物箱" if selected_grid==bag else "取回背包") if chest else ("饮用" if selected.category=="drink" else "食用"),15)
	var footer_y:=maxf(drop_area.position.y,pack_area.end.y+43)
	drop_area.position.y=footer_y
	surface.draw_rect(drop_area,Color("222221bd"))
	surface.draw_rect(drop_area,EDGE,false)
	_text(drop_area.position+Vector2(12,25),"拖到这里丢弃" if not dragged.is_empty() else "TAB  关闭     R  旋转     拖出物品可丢弃",15,MUTE)
	_text(drop_area.position+Vector2(drop_area.size.x*.53,25),status,15)
	if not dragged.is_empty():
		var rect:=Rect2(pointer-(Vector2(grab)+Vector2(.5,.5))*cell,Vector2(Grid.footprint(dragged,turned))*cell).grow(-2)
		_tile(rect,dragged,turned,true)

