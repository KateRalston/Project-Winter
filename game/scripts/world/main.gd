extends Node3D
var LOAD_LOG := OS.get_environment("LOAD_LOG") != ""   # 环境变量 LOAD_LOG=1 = 打印加载各阶段耗时（"T ..."）
## 主场景：把街区、天气、玩家、风声、界面组装到一起。
## 街区和天气都是运行时用代码生成的，所以在编辑器里打开 main.tscn 看到的是空场景，按 F5 运行才能看到。

const PlayerScene := preload("res://scenes/player.tscn")
const StreetBuilder := preload("res://scripts/world/street_builder.gd")
const Atmosphere := preload("res://scripts/world/atmosphere.gd")
const Weather := preload("res://scripts/world/weather.gd")
const WindAudio := preload("res://scripts/audio/wind_audio.gd")
const Hud := preload("res://scripts/ui/hud.gd")

const LAMP_ON_RANGE := 24.0     # 这么近的室内灯才真的打光（更远只剩发光灯罩）
const LAMP_SHADOWS := 4         # 最近的几盏开影子，免得光穿墙
var _lamp_tick := 0.0


## 室内灯：每 0.2 秒按离镜头远近决定哪些灯打光、哪些开影子
func _process(delta: float) -> void:
	_lamp_tick -= delta
	if _lamp_tick > 0.0:
		return
	_lamp_tick = 0.2
	_update_room_lamps()


func _update_room_lamps() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var near: Array = []
	for n in get_tree().get_nodes_in_group("room_lamp"):
		var l := n as OmniLight3D
		var par := l.get_parent() as Node3D
		var d := eye.distance_squared_to(l.global_position)
		var on:bool = not l.get_meta("off",false) and d < LAMP_ON_RANGE * LAMP_ON_RANGE and par != null and par.is_visible_in_tree()
		if on:
			near.append([d, l])
		elif l.visible:
			l.visible = false
			l.shadow_enabled = false
	near.sort_custom(func(x, y): return x[0] < y[0])
	for i in near.size():
		var l: OmniLight3D = near[i][1]
		l.visible = true
		var sh: bool = i < LAMP_SHADOWS
		if l.shadow_enabled != sh:
			l.shadow_enabled = sh
			# 双抛物面影子只渲染两次（立方体要六次），室内小灯看不出区别
			l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID


func _ready() -> void:
	get_viewport().use_taa = true
	var baseline := OS.get_cmdline_user_args().has("--bench-original")
	if not baseline:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	var atmosphere := Atmosphere.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	atmosphere.build()
	var _t := Time.get_ticks_msec()
	if LOAD_LOG: print("T engine ready ", _t)
	var screen := preload("res://scripts/ui/loading_screen.gd").new()
	add_child(screen)
	screen.set_progress(0.02, "建造街区")
	await screen.show_frame()
	if DisplayServer.get_name()!="headless": await preload("res://scripts/world/products.gd").make_atlas(self)   # 商品包装图集

	var street := StreetBuilder.new()
	street.name = "Street"
	add_child(street)
	street.build()
	var loot_world:=preload("res://scripts/world/loot_world.gd").new()
	loot_world.name="LootWorld"
	street.add_child(loot_world)
	loot_world.collect(street)
	if LOAD_LOG: print("T street.build ", Time.get_ticks_msec() - _t); _t = Time.get_ticks_msec()
	screen.set_progress(0.3, "合并网格")
	await screen.show_frame()
	atmosphere.install_shelters(street)
	# 能打碎的玻璃要在合并静态网格之前登记，否则会被并进大网格
	preload("res://scripts/world/glass.gd").register(street)
	var ballistics := preload("res://scripts/weapons/ballistics.gd").new()
	ballistics.name = "Ballistics"
	add_child(ballistics)
	if not baseline and not OS.get_cmdline_user_args().has("--scan") and DisplayServer.get_name() != "headless":
		preload("res://scripts/world/static_batches.gd").build(street)
	if LOAD_LOG: print("T glass+batch ", Time.get_ticks_msec() - _t); _t = Time.get_ticks_msec()
	var test_args := OS.get_cmdline_user_args()
	var full_prebuild := OS.get_environment("ICE_FULL_PREBUILD") == "1"
	# 场景测试会瞬移到远处，预建全部场景供截图和碰撞检查。
	var streaming_args := ["--bench", "--loadtime", "--streamcheck", "--towerperf", "--storm", "--inventorycheck", "--inventoryshot", "--drinkcheck", "--drinkshot", "--eatshot", "--slidecheck"]
	for arg in test_args:
		if arg not in streaming_args:
			full_prebuild = true
	if full_prebuild and DisplayServer.get_name() != "headless":
		await street.district.prebuild(screen)
	if LOAD_LOG: print("T towers+interiors ", Time.get_ticks_msec() - _t); _t = Time.get_ticks_msec()
	if OS.get_environment("INDOOR_DEBUG") != "":
		var tl2: Dictionary = preload("res://scripts/world/static_batches.gd").tally
		for k in tl2: if str(k).begins_with("IN|"): print("INDOOR ", k, " ", tl2[k])
		get_tree().quit()
		return
	if OS.get_environment("SB_DEBUG") != "":
		var tl: Dictionary = preload("res://scripts/world/static_batches.gd").tally
		var ks := tl.keys().filter(func(k): return not str(k).ends_with("@"))
		ks.sort_custom(func(x, y): return tl[x] > tl[y])
		for k in ks.slice(0, 14): print("TALLY ", k, " ", tl[k], " ", tl.get(k + "@", ""))
	screen.set_progress(0.96, "编译着色器")
	# 屋里和街边的点光源：远了先关影子再淡出，近处画面不变
	for l in street.find_children("*", "Light3D", true, false):
		if l is OmniLight3D or l is SpotLight3D:
			var light := l as Light3D
			if not light.distance_fade_enabled:
				light.distance_fade_enabled = true
				light.distance_fade_begin = 48.0
				light.distance_fade_shadow = 26.0
				light.distance_fade_length = 10.0

	var player := PlayerScene.instantiate()
	player.name = "Player"
	add_child(player)
	# 出生在别墅门前，面朝大门（门锁着，按 E 用钥匙开门）
	player.global_transform = street.player_spawn
	street.get_node("GreenShuttle").actor=player

	var weather := Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.target = player
	weather.build()
	if baseline:
		weather._height.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_ALWAYS
		weather._height.follow_camera_enabled = true
	if "--storm" in OS.get_cmdline_user_args():
		weather.force_storm()

	var wind := WindAudio.new()
	wind.name = "WindAudio"
	add_child(wind)

	atmosphere.weather = weather
	weather.gust_changed.connect(atmosphere.apply_gust)
	weather.gust_changed.connect(street.district.gust_changed)
	weather.gust_changed.connect(wind.set_gust)

	# 进出别墅：屋里没有雪花，雾变淡，风声变闷
	street.villa.indoor_changed.connect(weather.set_indoor)
	street.villa.indoor_changed.connect(wind.set_indoor)
	street.indoor_changed.connect(weather.set_indoor)
	street.indoor_changed.connect(wind.set_indoor)

	if LOAD_LOG: print("T player+weather ", Time.get_ticks_msec() - _t); _t = Time.get_ticks_msec()
	var hud := Hud.new()
	hud.name = "HUD"
	add_child(hud)
	var inventory:=preload("res://scripts/ui/inventory_ui.gd").new()
	inventory.name="Inventory"
	inventory.actor=player
	inventory.loot_world=loot_world
	player.inventory_ui=inventory
	add_child(inventory)
	var thermometer:=preload("res://scripts/ui/temperature.gd").new()
	thermometer.name = "OutdoorTemperature"
	thermometer.weather = weather
	hud.add_child(thermometer)
	street.villa.indoor_changed.connect(thermometer.set_home)
	street.indoor_changed.connect(thermometer.set_building)
	var pause := preload("res://scripts/ui/pause_menu.gd").new()
	pause.name = "PauseMenu"
	add_child(pause)
	Settings.player = player
	Settings.apply_all()
	var navigation := preload("res://scripts/ui/navigation.gd").new()
	hud.add_child(navigation)
	navigation.city_map.truck=street.villa.get_node("F150")
	navigation.setup(player,street.map_shapes)
	street.villa.get_node("F150").configure(hud)
	add_child(navigation.city_map)
	navigation.city_map.add_child(navigation.city_map.surface)
	if "--drivetest" in OS.get_cmdline_user_args():
		_drive_test(player,street.villa.get_node("F150"))
		return
	if "--homecheck" in OS.get_cmdline_user_args():
		_homecheck(player,street)
		return
	if "--approach" in OS.get_cmdline_user_args():
		_approach_test(player)
		return
	if "--mobility" in OS.get_cmdline_user_args():
		await _lift_test(player,street.get_node("CiceroLift"))
		await _lift_test(player,street.get_node("IslandLift"))
		var car=street.villa.get_node("F150")
		car.interact(player)
		for i in 90:await get_tree().physics_frame
		for pole in get_tree().get_nodes_in_group("breakaway"):
			if pole.global_position.x<5 or pole.global_position.x>7:continue
			car.global_position=pole.global_position+Vector3(-3.23,0.01,0)
			car.speed=8
			for i in 47:await get_tree().physics_frame
			print("impact ",pole.global_position," down ",pole.fallen," axis ",pole.global_basis.y," vehicle ",car.global_position)
		get_tree().quit()
		return
	if "--railtest" in OS.get_cmdline_user_args():
		_rail_test(player,street.get_node("GreenShuttle"))
		return
	if "--rooms" in OS.get_cmdline_user_args():
		await get_tree().physics_frame
		await get_tree().physics_frame
		_room_test(player,street)
		return
	if "--lift" in OS.get_cmdline_user_args():
		_lift_test(player,street.get_node("CiceroLift" if "--east" in OS.get_cmdline_user_args() else "StationLift"))
		return
	if "--east" in OS.get_cmdline_user_args():
		player.global_position=Vector3(0,0.1,43)
		player.rotation.y=-PI/2
		player._set_pitch(0.27)
	var weapon := preload("res://scripts/weapons/m14.gd").new()
	add_child(weapon)
	weapon.setup(player, hud)
	inventory.weapon=weapon
	if "--slidecheck" in test_args:
		screen.finish()
		_slide_check(player,weapon)
		return
	if "--stepcheck" in test_args:
		screen.finish()
		var cnt:={}
		for x in [34]:
			for z in [-34,-31,-25,-22,-16,-10]:
				player.global_position=Vector3(x,8.3,z)
				player.velocity=Vector3.ZERO
				for i in 6:await get_tree().physics_frame
				if absf(player.global_position.y-8.0)>0.5:continue
				var sf:String=player.footsteps._detect()
				cnt[sf]=cnt.get(sf,0)+1
				print("STEPPOS ",x," ",z," y ",snappedf(player.global_position.y,.01)," ",sf)
		print("STEPPOS summary ",cnt)
		get_tree().quit()
		return
	if "--eatshot" in test_args:
		screen.finish()
		_eat_check(player,inventory)
		return
	if "--drinkcheck" in test_args or "--drinkshot" in test_args:
		screen.finish()
		_drink_check(player,street,inventory,"--drinkshot" in test_args)
		return
	if "--inventorycheck" in test_args or "--inventoryshot" in test_args:
		screen.finish()
		_inventory_check(player,street,inventory,"--inventoryshot" in test_args)
		return
	for action in [street.villa.get_node("Coats"),street.villa.get_node("Rest")]:
		action.weapon=weapon
		action.weather=weather
	for office in street.district.offices:
		for l in office.lifts: l.configure(player,weapon)
		if office.revolver: office.revolver.player = player
	# 第一次画到新材质时要编译着色器：在加载画面后面先空跑几十帧再揭开
	for k in (40 if full_prebuild else 24): await get_tree().process_frame
	if LOAD_LOG: print("T warm ", Time.get_ticks_msec() - _t, " total ", Time.get_ticks_msec())
	screen.finish()
	_stream_offices(street.district,player,weapon)
	if "--loadtime" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	navigation.city_map.setup(player,weapon,street.map_shapes)
	street.villa.indoor_changed.connect(func(value): weapon.indoor = value)
	street.indoor_changed.connect(func(value): weapon.indoor = value)
	var steps := preload("res://scripts/player/footprints.gd").new()
	add_child(steps)
	steps.setup(player)
	street.villa.indoor_changed.connect(func(value): steps.indoor = value)
	street.indoor_changed.connect(func(value): steps.indoor = value)
	if "--transitshots" in OS.get_cmdline_user_args():
		_transitshots(player,street,weapon,navigation,hud)
		return
	if "--fieldcheck" in OS.get_cmdline_user_args():
		_fieldcheck(player,street.villa,weapon)
		return
	if "--cityshots" in OS.get_cmdline_user_args():
		_cityshots(player,street,hud)
		return
	if "--verify-city" in OS.get_cmdline_user_args():
		await _verify_city(player,street,ballistics)
		return
	if "--streamcheck" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		print("First frame ms ",Time.get_ticks_msec()," pending ",street.district.pending.size())
		while not street.district.pending.is_empty(): await get_tree().process_frame
		print("District ready ms ",Time.get_ticks_msec())
		await get_tree().physics_frame
		_room_test(player,street)
		get_tree().quit()
		return
	if "--office" in OS.get_cmdline_user_args() or "--officeview" in OS.get_cmdline_user_args():
		_office_check(player,street.district.offices,hud,"--officeview" in OS.get_cmdline_user_args())
		return
	if "--skyline" in OS.get_cmdline_user_args():
		hud.hide()
		player.set_physics_process(false)
		for v in [[0,1.7,-215,-0.53,0.86],[0,1.7,-228,-0.53,0.85],[0,72,-235,-0.68,0.34],[0,105,-291,-1.9,0.18]]:
			player.global_position=Vector3(v[0],v[1],v[2])
			player.rotation.y=v[3]
			player._set_pitch(v[4])
			for tick in 26: await get_tree().process_frame
		return
	if "--towerperf" in OS.get_cmdline_user_args():
		# 从 Laramie 往北冲向大楼，记录每帧耗时；然后站在大楼前和楼里测静态帧时间
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		await RenderingServer.frame_post_draw
		print("START first frame ms ", Time.get_ticks_msec())
		var worst: Array = []
		var last := Time.get_ticks_usec()
		for tick in 240:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst.append((now - last) / 1000.0)
			last = now
		worst.sort()
		print("STARTUP 240 frames median ", worst[120], " p95 ", worst[228], " max ", worst[239])
		player.global_position=Vector3(0,0.06,-170)
		player.rotation.y=0
		Input.action_press("move_forward")
		Input.action_press("sprint")
		var frames: Array = []
		last = Time.get_ticks_usec()
		for tick in 900:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var frame_ms := (now - last) / 1000.0
			frames.append(frame_ms)
			if frame_ms >= 85.0:
				print("APPROACH hitch ", frame_ms, " ms at frame ", tick, " position ", player.global_position)
			last = now
		Input.action_release("move_forward")
		Input.action_release("sprint")
		var f2 := frames.duplicate()
		f2.sort()
		var over := 0
		for f in frames:
			if f > 33.0: over += 1
		print("APPROACH frames ", frames.size(), " median ", f2[f2.size()/2], " p95 ", f2[int(f2.size()*0.95)], " max ", f2.back(), " >33ms ", over, " pos ", player.global_position)
		var ob = street.district.offices[8]
		for spot in [[Vector3(0, 1.7, -232), 0.0], [Vector3(-26, 1.7, -244), PI], [Vector3(-26, 0.1, -255), PI], [ob.base + Vector3(5, ob.stops[10] + 0.1, 4), 0.0], [ob.base + Vector3(-6, ob.stops[11] + 0.1, 8), PI * 0.75]]:
			player.global_position = spot[0]
			player.rotation.y = spot[1]
			for k in 60: await get_tree().process_frame
			var ss: Array = []
			for k in 90:
				var t := Time.get_ticks_usec()
				await RenderingServer.frame_post_draw
				ss.append((Time.get_ticks_usec() - t) / 1000.0)
			ss.sort()
			print("SPOT ", spot[0], " median ", ss[45], " calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " objects ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		if "--bench" in test_args:
			await _benchmark(player, street)
			return
		get_tree().quit()
		return
	if "--north" in OS.get_cmdline_user_args():
		player.global_position=Vector3(0,0.06,-20)
		player.rotation.y=0
		Input.action_press("move_forward")
		Input.action_press("sprint")
		for tick in 1800: await get_tree().physics_frame
		Input.action_release("move_forward")
		Input.action_release("sprint")
		print("30 seconds: ",player.global_position," pending ",street.district.pending.size())
		for b in street.district.offices:
			if b.base.distance_to(player.global_position)<48: print("near ",b.number," ready ",b.built,"/",b.stops.size())
		return
	if "--districtshots" in OS.get_cmdline_user_args():
		player.set_physics_process(false)
		player.set_process(false)
		for i in 70:await get_tree().process_frame
		var chart=navigation.city_map
		chart.toggle()
		chart.center=Vector2(0,-10)
		chart.surface.queue_redraw()
		await _fieldshot(60)
		chart.zoom=chart.overview()
		chart.center=chart.LIMIT.get_center()
		chart.surface.queue_redraw()
		await _fieldshot(61)
		chart.toggle()
		hud.hide()
		var j:=62
		for view in [[Vector3(12.7,2.83,7.65),Vector3(15.5,2.22,7.65)],[Vector3(31,3.7,19.1),Vector3(73,0,19.1)],[Vector3(390,1.58,-20),Vector3(405,1.25,-20)]]:
			player.global_position=view[0]-Vector3.UP*1.58
			player.camera.global_position=view[0]
			player.camera.look_at(view[1])
			for i in 12:await get_tree().process_frame
			await _fieldshot(j)
			j+=1
		get_tree().quit()
		return
	if "--views" in OS.get_cmdline_user_args():
		# 环境变量 VIEWS="名字:眼x,y,z>目标x,y,z;..."：逐个机位截图，再报每个机位的帧时间和绘制次数
		player.set_physics_process(false)
		player.set_process(false)
		hud.hide()
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for i in 60:await get_tree().process_frame
		if OS.get_environment("VIEW_COUNT")!="":
			var cnt:={}
			var ctr:=OS.get_environment("VIEW_COUNT_AT").split_floats(",")
			var at:=Vector3(ctr[0],ctr[1],ctr[2]) if ctr.size()==3 else Vector3.ZERO
			for g in get_tree().root.find_children("*","GeometryInstance3D",true,false):
				if not g.is_visible_in_tree(): continue
				if ctr.size()==3:
					var gi:=g as GeometryInstance3D
					var dd:float=(g as Node3D).global_position.distance_to(at)
					if dd>float(OS.get_environment("VIEW_COUNT_R") if OS.get_environment("VIEW_COUNT_R")!="" else "90") or (gi.visibility_range_end>0.0 and dd>gi.visibility_range_end+gi.visibility_range_end_margin): continue
				var par:Node=g.get_parent()
				var cat:String=g.get_class()
				if g is MeshInstance3D and (g as MeshInstance3D).mesh is ArrayMesh and par==street: cat="batch"
				elif par is RigidBody3D or (par and par.get_parent() is RigidBody3D): cat+="@rigid"
				elif par is StaticBody3D:
					var top2:Node=g
					while top2.get_parent() and top2.get_parent()!=street and top2.get_parent()!=self: top2=top2.get_parent()
					var mp:String=(g as MeshInstance3D).mesh.resource_path.get_file() if g is MeshInstance3D and (g as MeshInstance3D).mesh else g.get_class()
					cat+="@static<"+String(top2.name).left(12)+">"+mp.left(30)
				elif par is AnimatableBody3D: cat+="@anim"
				elif g is MeshInstance3D:
					var top:Node=g
					while top.get_parent() and top.get_parent()!=street and top.get_parent()!=self: top=top.get_parent()
					var why:=""
					var mat:=(g as MeshInstance3D).material_override as BaseMaterial3D
					if (g as MeshInstance3D).mesh==null: why="nomesh"
					elif g.has_meta("glass"): why="glass"
					elif mat==null: why="nomat"
					elif mat.transparency!=0:
						why="transp:"
						if "_mats" in street:
							for mk in street._mats:
								if street._mats[mk]==mat: why+=mk
						why+=":"+g.get_parent().get_class()
					elif (g as MeshInstance3D).mesh.get_surface_count()!=1: why="multi"
					elif not g.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE): why="scaled"
					else: why="other"
					cat+="@"+par.get_class()+"<"+String(top.name).left(14)+">"+why
				cnt[cat]=cnt.get(cat,0)+1
			for k in cnt: print("COUNT ",k," ",cnt[k])
			var shown:=0
			for g in get_tree().root.find_children("*","MeshInstance3D",true,false):
				if g.get_parent() is StaticBody3D and shown<6 and randf()<0.002:
					shown+=1
					var chain:=""
					var n:Node=g
					for z in 6:
						if n==null: break
						chain=n.get_class()+":"+String(n.name).left(16)+" / "+chain
						n=n.get_parent()
					var mat2=(g as MeshInstance3D).material_override
					print("SAMPLE ",chain," pos ",g.global_position.snapped(Vector3.ONE*0.1)," mesh ",(g as MeshInstance3D).mesh.get_class() if (g as MeshInstance3D).mesh else "-")
		for item in OS.get_environment("VIEWS").split(";",false):
			var nm:=item.get_slice(":",0)
			var pair:=item.get_slice(":",1).split(">")
			var e:=pair[0].split_floats(",")
			var t:=pair[1].split_floats(",")
			var eye:=Vector3(e[0],e[1],e[2])
			var dir:=Vector3(t[0],t[1],t[2])-eye
			player.global_position=eye-Vector3.UP*1.58
			player.rotation.y=atan2(-dir.x,-dir.z)
			player._set_pitch(atan2(dir.y,Vector2(dir.x,dir.z).length()))
			for i in 20:
				player.camera.global_position=eye
				player.camera.look_at(Vector3(t[0],t[1],t[2]))
				await get_tree().process_frame
			var ss:=[]
			for k in 30:
				var t0:=Time.get_ticks_usec()
				await RenderingServer.frame_post_draw
				ss.append((Time.get_ticks_usec()-t0)/1000.0)
			ss.sort()
			var vp:=get_viewport().get_viewport_rid()
			var vis:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var shd:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var vo:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
			var vpr:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			var spr:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			if OS.get_environment("VIEW_LIGHTS")!="":
				for l in get_tree().root.find_children("*","Light3D",true,false):
					if l is DirectionalLight3D or not l.is_visible_in_tree() or not l.shadow_enabled: continue
					var dd:float=l.global_position.distance_to(eye)
					if dd<(l.distance_fade_shadow+l.distance_fade_length if l.distance_fade_enabled else 999.0): print("  SHADOWLIGHT ",l.get_path()," d ",snappedf(dd,0.1)," range ",l.omni_range if l is OmniLight3D else l.spot_range)
			print("VIEW ",nm," ms ",ss[15]," vis calls ",vis," objs ",vo," prims ",vpr," | shadow calls ",shd," prims ",spr)
			if OS.get_environment("VIEW_SPLIT")!="":
				# 把街区的顶层节点分组，逐组隐藏，看绘制次数掉多少：找出到底是谁在画
				var tag:={}
				for b in street.district.offices:
					var on:="office"+str(b.number)
					for pair2 in [["facade",b.facade],["lobby",b.lobby],["proxy",b.proxy]]:
						if pair2[1]: tag[pair2[1]]=on+":"+pair2[0]
					for fi in b.floors: tag[b.floors[fi]]=on+":floor"
				var groups2:={}
				for n in street.get_children():
					if not n is Node3D or not (n as Node3D).visible: continue
					var key2:String
					if tag.has(n): key2=tag[n].get_slice(":",1)+"s"
					elif n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh:
						var gi2:=n as GeometryInstance3D
						key2="batch L"+str(gi2.layers)+" r"+str(int(gi2.visibility_range_end))
					elif String(n.name).begins_with("@") and OS.get_environment("VIEW_SPLIT")=="2" and n.get_class()=="MeshInstance3D":
						var m2:Material=(n as MeshInstance3D).material_override
						var mn:="?"
						if m2:
							for mk in street._mats:
								if street._mats[mk]==m2: mn=mk
						key2="MI "+mn+(" T" if m2 is BaseMaterial3D and (m2 as BaseMaterial3D).transparency!=0 else "")+(" K" if n.get_child_count()>0 else "")
					elif String(n.name).begins_with("@") and OS.get_environment("VIEW_SPLIT")=="2" and n.get_class()=="Node3D" and n.get_child_count()>0:
						var nb:=0
						var first:=""
						for c in n.get_children():
							if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh: nb+=1
						for c in n.get_children().slice(0,3): first+=c.get_class().left(6)+"/"
						key2="N3 b"+str(mini(nb,5))+" n"+str(mini(n.get_child_count(),50)/10*10)+" "+first
					elif String(n.name).begins_with("@"): key2=n.get_class()+(" kids" if n.get_child_count()>0 else "")
					else: key2=String(n.name).rstrip("0123456789")
					groups2.get_or_add(key2,[]).append(n)
				var res:=[]
				for key2 in groups2:
					for n in groups2[key2]: n.visible=false
					for i in 4: await get_tree().process_frame
					var c2:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
					var s2:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
					for n in groups2[key2]: n.visible=true
					res.append([vis-c2,shd-s2,key2,groups2[key2].size()])
				for i in 2: await get_tree().process_frame
				res.sort_custom(func(a,b): return a[0]+a[1]>b[0]+b[1])
				for r in res.slice(0,30): print("  SPLIT ",r[2]," nodes ",r[3]," -calls ",r[0]," -shadow ",r[1])
				for r in res.slice(0,10):
					var smp:Node=groups2[r[2]][0]
					var line:=""
					for d in smp.find_children("*","MeshInstance3D",true,false).slice(0,10):
						var dm:=d as MeshInstance3D
						var mn2:="?"
						var m3:=dm.material_override if dm.material_override else (dm.mesh.surface_get_material(0) if dm.mesh and dm.mesh.get_surface_count()>0 else null)
						for mk in street._mats:
							if street._mats[mk]==m3: mn2=mk
						if m3 and mn2=="?": mn2=m3.resource_name+"|"+(m3.resource_path.get_file())
						line+=String(dm.get_parent().name).left(14)+">"+String(dm.name).left(14)+"["+(dm.mesh.get_class() if dm.mesh else "-")+" "+mn2+" r"+str(int(dm.visibility_range_end))+" s"+str(dm.mesh.get_surface_count() if dm.mesh else 0)+(" SC" if not dm.global_transform.basis.get_scale().is_equal_approx(Vector3.ONE) else "")+(" T" if m3 is BaseMaterial3D and (m3 as BaseMaterial3D).transparency!=0 else "")+(" NP" if m3 is BaseMaterial3D and (m3 as BaseMaterial3D).next_pass else "")+(" OV" if dm.material_override==null else "")+"] "
					print("  SAMPLE ",r[2]," @",(smp as Node3D).global_position.snapped(Vector3.ONE)," script ",smp.get_script().resource_path.get_file() if smp.get_script() else "-"," :: ",line)
			await _fieldshot_named(nm)
		get_tree().quit()
		return
	if "--pauseshots" in OS.get_cmdline_user_args():
		_pause_shots(get_node("PauseMenu"))
		return
	if "--dayshots" in OS.get_cmdline_user_args():
		_day_shots(player,weapon,weather)
		return
	if "--mapshots" in OS.get_cmdline_user_args():
		_map_shots(player,navigation.city_map,hud,street)
		return
	if "--mapview" in OS.get_cmdline_user_args():
		_map_check(player,navigation.city_map)
		return
	if "--lake" in OS.get_cmdline_user_args():
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		hud.visible=false
		for view in [[Vector3(103,1.62,-24.7),-2.15,-0.36],[Vector3(27,7.9,-14.25),-1.15,0.15],[Vector3(38,0.08,-16.3),-2.7,0.14],[Vector3(3,0.06,-10.7),-1.14,0.46],[Vector3(93.8,1.38,11.5),-2.99,-0.34],[Vector3(90,0.12,43),0.27,0.08],[Vector3(16,0.1,-18),0.33,0.19]]:
			player.global_position=view[0]
			player.rotation.y=view[1]
			player._set_pitch(view[2])
			for i in 12: await get_tree().process_frame
		return
	if "--district" in OS.get_cmdline_user_args():
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		hud._label.hide()
		weapon.demo=true
		for view in [[Vector3(5,0.07,-10.6),-1.38,0.14],[Vector3(75,0.08,-22),-2.41,0.07],[Vector3(103,0,-24.7),-2.15,-0.16],[Vector3(101.99,1.26,25.25),-1.93,-0.15],[Vector3(90,0,35),0.0,-0.12]]:
			player.global_position=view[0]
			player.rotation.y=view[1]
			player._set_pitch(view[2])
			if view[0].x==90: weapon.select(1)
			for i in 15: await get_tree().process_frame
		return
	if "--steptest" in OS.get_cmdline_user_args():
		# 脚步声检查：从地面材质表里挑几种地面（木地板、地毯、瓷砖、人行道、室内水泥），每种走一小段
		player.set_process_unhandled_input(false)
		var SM := preload("res://scripts/world/surface_map.gd")
		var fs: Node = player.footsteps
		var want := ["floor_wood", "floor_carpet", "floor_tile", "floor_concrete", "fl_carpet", "fl_oak", "fl_checker", "sidewalk", "road_ice"]
		var spots := {}
		for k in SM._grid:
			for e in SM._grid[k]:
				var nm: String = fs._name_of(e[2])
				var r: Rect2 = e[0]
				for w in want:
					if not spots.has(w) and nm.begins_with(w) and minf(r.size.x, r.size.y) > 1.6 and maxf(r.size.x, r.size.y) < 60.0:
						spots[w] = [r, e[1], nm]
		for w in spots:
			var r: Rect2 = spots[w][0]
			var c := r.get_center()
			player.global_position = Vector3(c.x, spots[w][1] + 0.05, c.y)
			player.rotation.y = 0.0 if r.size.y > r.size.x else PI * 0.5
			player.velocity = Vector3.ZERO
			for i in 6: await get_tree().physics_frame
			print("STEPSPOT ", w, " ", spots[w][2], " at ", player.global_position)
			Input.action_press("move_forward")
			await get_tree().create_timer(1.1).timeout
			Input.action_release("move_forward")
		get_tree().quit()
		return
	if "--walk" in OS.get_cmdline_user_args():
		player.global_position = Vector3(0,0.06,42)
		player.set_process_unhandled_input(false)
		Input.action_press("move_forward")
		await get_tree().create_timer(2.2).timeout
		Input.action_release("move_forward")
		player.rotation.y += PI
		player._set_pitch(-0.7)
		return
	if "--glass" in OS.get_cmdline_user_args():
		_glass_demo(weapon, player, street)
		return
	if "--gripview" in OS.get_cmdline_user_args():
		_grip_view(player)
		return
	if "--body" in OS.get_cmdline_user_args():
		player.global_position = Vector3(0,0.06,42)
		player.set_process_unhandled_input(false)
		player._set_pitch(-1.2)
		return
	if "--m14" in OS.get_cmdline_user_args():
		_weapon_demo(weapon, player)
		return

	if "--bench" in OS.get_cmdline_user_args():
		_benchmark(player, street)
	else:
		_debug_args(player, street)


## 调试用的命令行参数（放在 -- 后面），用 Movie Maker 录画面检查时用：
##   --autotest_door   开局 1 秒后自动播放钥匙开门动画
##   --tour            依次把玩家放到屋里几个位置看室内
func _debug_args(player: Node3D, street: Node) -> void:
	var args := OS.get_cmdline_user_args()
	if "--test_rails" in args:
		await get_tree().physics_frame
		await get_tree().physics_frame
		var count := 0
		for rail in get_tree().get_nodes_in_group("guardrails"):
			var pts: PackedVector3Array = rail.get_child(0).shape.points
			var mid: Vector3 = rail.to_global((pts[0] + pts[7]) / 2)
			var normal: Vector3 = rail.global_basis * (pts[2] - pts[0]).normalized()
			var q := PhysicsRayQueryParameters3D.create(mid - normal * 0.095, mid + normal * 0.095)
			var space := get_world_3d().direct_space_state
			var found := space.intersect_ray(q)
			while not found.is_empty() and found.collider != rail:
				var ignored := q.exclude
				ignored.append(found.rid)
				q.exclude = ignored
				found = space.intersect_ray(q)
			if found.is_empty():
				push_error("Missing rail at %s" % mid)
				get_tree().quit(1)
				return
			count += 1
		print("Guardrails checked: ", count)
		for test in [[Vector3(11.9,2.1,-14.3),1], [Vector3(16.2,4.0,-14.3),-1], [Vector3(18.36,1.75,30.37),-1], [Vector3(-13.36,0.75,7.65),1]]:
			player.global_position = test[0]
			player.velocity = Vector3.ZERO
			player.rotation.y = PI if test[1] > 0 else 0.0
			Input.action_press("move_forward")
			await get_tree().create_timer(0.7).timeout
			Input.action_release("move_forward")
			var hit: KinematicCollision3D = player.get_last_slide_collision()
			print("Side test ", player.global_position)
			if absf(player.global_position.z-test[0].z) > 0.6 or not hit or not hit.get_collider().is_in_group("guardrails"):
				push_error("Side test failed")
				get_tree().quit(1)
				return
		get_tree().quit()
		return
	if "--push_test" in args:
		print("Props ",get_tree().get_nodes_in_group("loose_props").size())
		var loose := preload("res://scripts/world/loose_prop.gd")
		var props := []
		for x in [-1.64, 0.52]:
			var item := Node3D.new()
			street.villa.add_child(item)
			item.position = Vector3(x,0.27,12.36)
			props.append(loose.attach(item, Vector3(0.46,0.46,0.46)))
		await get_tree().create_timer(0.6).timeout
		street.villa.doors[0].open_away_from(player.global_position, false)
		await get_tree().create_timer(1.2).timeout
		print("After door ",props[1].position)
		var door_moved: bool = props[1].position.distance_to(Vector3(0.52,0.27,12.36)) > 0.3
		Input.action_press("move_forward")
		await get_tree().create_timer(1.25).timeout
		Input.action_release("move_forward")
		await get_tree().create_timer(0.7).timeout
		print("After walk ",props[0].position," ",props[1].position," player ",street.villa.to_local(player.global_position))
		if not door_moved or absf(props[0].position.z - 12.36) < 0.35 or street.villa.to_local(player.global_position).x < 1.0:
			push_error("Prop clearance failed")
			get_tree().quit(1)
			return
		get_tree().quit()
		return
	if "--scan" in args:
		_scan_faces(street)
		get_tree().quit()
		return
	if "--flicker" in args:
		player.set_physics_process(false)
		player.set_process(false)
		for shot in [[Vector3(-1.38,0.04,11.68),-1.92,-0.17],[Vector3(2.5,0.04,8.2),0.0,-0.16],[Vector3(7.0,0.04,10.0),-0.4,-0.75],[Vector3(-15.5,0.05,19.0),0.0,-0.6]]:
			for i in 12:
				player.global_position = street.villa.to_global(shot[0])+Vector3.RIGHT.rotated(Vector3.UP,shot[1]) * (i-6)*0.018
				player.rotation.y = shot[1]
				player._set_pitch(shot[2])
				await get_tree().process_frame
		return
	if "--walk_depot" in args:
		player.global_position = street.villa.to_global(Vector3(7.06,street.villa.F2_Y+0.06,7.6))
		player.rotation.y = 0
		await get_tree().create_timer(0.4).timeout
		street.villa.doors[7].interact(player)
		await get_tree().create_timer(1.2).timeout
		Input.action_press("move_forward")
		await get_tree().create_timer(0.78).timeout
		Input.action_release("move_forward")
		await get_tree().create_timer(0.45).timeout
		var local: Vector3 = street.villa.to_local(player.global_position)
		print("Depot entrance ",local)
		if local.z > 5.0 or local.y < 3.0:
			push_error("Depot blocked")
			get_tree().quit(1)
			return
		get_tree().quit()
		return
	if "--window" in args:
		player.set_process_unhandled_input(false)
		player.global_position = street.villa.to_global(Vector3(10.5,3.23,2.63))
		player.rotation.y = 0
		player._set_pitch(-0.13)
	if "--supplies" in args:
		for sp in [[Vector3(4.45,0.04,15.95),1.94],[Vector3(3.5,0.04,12.6),1.19],[Vector3(11.6,3.25,3.16),-PI/2],[Vector3(8.15,3.25,5.12),-1.04]]:
			player.global_position = street.villa.to_global(sp[0])
			player.rotation.y = sp[1]
			player._set_pitch(-0.17)
			await get_tree().create_timer(1.0).timeout
	if "--pickup" in args:
		var gate := get_node("Street/Villa/F150/Tailgate")
		for sp in [[Vector3(6.99,0.05,5.34),-0.78], [Vector3(14.45,0.05,3.1),PI/2], [Vector3(9.2,0.05,5.61),-0.4]]:
			player.global_position = street.villa.to_global(sp[0])
			player.rotation.y = sp[1]
			player._set_pitch(-0.3)
			await get_tree().create_timer(1.0).timeout
			if sp[0].x > 14:
				gate.interact(player)
				await get_tree().create_timer(1.0).timeout
				print("Tailgate open: ", gate.rotation.z)
				gate.interact(player)
		print("Tailgate closed: ", gate.rotation.z)
	if "--test_roofs" in args:
		# 每个点的 y 是最低可接受的落脚高度，排除误落到天花板或室内。
		var spots := [Vector3(-25, 8.15, -35), Vector3(-43, 6.65, -3.5),
				Vector3(44.5, 3.1, 9.5), Vector3(14.6, 2.92, 28.3),
				Vector3(32, 10.94, -14.1), Vector3(32, 10.94, -25.9), Vector3(84, 15.33, -20)]
		for x in [19.0, 23.0, 27.0]:
			spots.append(Vector3(x, 10.18 - absf(x - 23.0) * tan(deg_to_rad(26)), 26))
		for side in [-1, 1]:
			for lot in street.LOT_COUNT:
				if side == 1 and lot in street.VILLA_LOTS:
					continue
				var z: float = street.LOTS_START_Z + (lot + 0.5) * street.LOT_WIDTH
				for dz in [-2.0, 0.0, 2.0]:
					spots.append(Vector3(side * 19.0, 5.5 if dz == 0 else 4.55, z + dz))
		for spot in spots:
			player.global_position = spot + Vector3.UP * 3.0
			player.velocity = Vector3.ZERO
			for tick in 60:
				await get_tree().physics_frame
			if not player.is_on_floor() or player.global_position.y < spot.y:
				push_error("Roof failed at %s, landed at %s" % [spot, player.global_position])
				get_tree().quit(1)
				return
		print("Roof drops passed: ", spots.size())
		get_tree().quit()
		return
	if "--walk_station" in args or "--walk_link" in args:
		player.global_position = Vector3(7.2, 0.1, -14.3)
		var route := [Vector3(31, 7.88, -14.3), Vector3(84.1, 12.58, -14.3),
				Vector3(84.1, 12.58, -25.7), Vector3(32, 7.88, -25.7)]
		if "--walk_link" in args:
			var lift := Vector3(13,7.88,-11.85)
			var corner := Vector3(25.1,7.88,-11.85)
			var platform := Vector3(25.1,7.88,-14.3)
			player.global_position = lift
			route = [corner, platform, route[0], platform, corner, lift]
		for goal in route:
			var target: Vector3 = goal
			var dir := (target - player.global_position) * Vector3(1, 0, 1)
			player.rotation.y = atan2(-dir.x, -dir.z)
			Input.action_press("move_forward")
			for tick in 930:
				await get_tree().physics_frame
				if (target - player.global_position).dot(dir.normalized()) < 0.4:
					break
			Input.action_release("move_forward")
			await get_tree().create_timer(0.5).timeout
			print("station ", player.global_position, " target ", target)
			if player.global_position.distance_to(target) > 0.65:
				push_error("Station route blocked")
				get_tree().quit(1)
				return
		get_tree().quit()
	if "--autotest_door" in args:
		await get_tree().create_timer(1.0).timeout
		player.start_key_unlock(street.villa.doors[0])
	if "--walkin" in args:
		await get_tree().create_timer(1.0).timeout
		await player.start_key_unlock(street.villa.doors[0])
		await get_tree().create_timer(0.8).timeout
		Input.action_press("move_forward")
		for i in 12:
			await get_tree().create_timer(0.25).timeout
			var c: KinematicCollision3D = player.get_last_slide_collision()
			var info := "none"
			if c:
				var o: Node = c.get_collider()
				info = str(o.get_path()) + " n=" + str(c.get_normal()) + " at " + str(street.villa.to_local(c.get_position()))
			print("walkin pos ", street.villa.to_local(player.global_position), " vel ", player.velocity, " busy ", player._busy, " hit ", info)
		Input.action_release("move_forward")
		print("walkin indoor=", $Atmosphere._indoor, " locked=", street.villa.doors[0].locked)
	if "--street" in args:
		var spots := [
			[Vector3(2.0, 0.1, 40.0), 0.0],          # 顺着街往商业街看
			[Vector3(-4.0, 0.1, 30.0), PI * 0.42],   # 看西侧平房正面
			[Vector3(1.5, 0.1, 22.0), PI * 0.75],    # 近看路边的车
			[Vector3(-9.5, 0.1, 36.0), PI * 0.5],    # 平房门口的台阶和凸窗
		]
		for sp in spots:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			await get_tree().create_timer(1.0).timeout
			var env: Environment = $Atmosphere.environment
			print("street fog ", env.fog_density, " vol ", env.volumetric_fog_density, " indoor ", $Atmosphere._indoor)
	if "--props" in args:
		# 检查街道物件：检查站、街口路障、商业街消防梯、前院帐篷
		var tz: float = street.LOTS_START_Z + 3.0 * street.LOT_WIDTH + 5.0
		for sp in [[Vector3(-3.0, 0.1, -18.5), PI * 0.5, -0.05], [Vector3(1.0, 0.1, -15.0), PI, -0.1],
				[Vector3(14.0, 0.1, -14.0), 0.15, 0.25], [Vector3(-4.5, 0.1, tz + 1.0), PI * 0.5, -0.15]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
	if "--shops" in args:
		# 商店外观和室内：街对面看店面、超市、药店、五金店、餐馆
		for sp in [[Vector3(-3.0, 0.1, -12.0), 0.35, 0.18], [Vector3(-43.0, 0.1, -9), PI, -0.15],
				[Vector3(-13.5, 0.1, -29.5), 0.0, -0.15], [Vector3(-25.0, 0.1, -29.5), 0.0, -0.15], [Vector3(33.5, 0.1, -29.5), 0.0, -0.15]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
	if "--junk" in args:
		for sp in [[Vector3(-22.0, 1.7, -14.0), PI * 0.35, -0.12], [Vector3(12.0, 1.7, -14.5), -PI * 0.25, -0.15]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
	if "--laundry" in args:
		for sp in [[Vector3(-60.0, 0.1, -9), PI, -0.12], [Vector3(-57.0, 0.1, -3.5), PI * 0.6, -0.1]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
	if "--winview" in args:
		# 平房窗户打通后的检查：屋里看侧窗、屋里看凸窗、外面看进凸窗、房子之间看侧窗、平正面屋里看窗、商店街角侧窗
		var cxs: float = street.side_corner_x(1)
		for sp in [[Vector3(-21.0, 1.4, 10.0), PI, 0.0], [Vector3(-17.8, 1.4, 10.4), -PI * 0.5, -0.05], [Vector3(-11.0, 0.1, 10.6), PI * 0.5, 0.05],
				[Vector3(-20.0, 0.1, 15.5), 0.0, 0.08], [Vector3(-18.5, 1.4, 22.0), -PI * 0.42, 0.0], [Vector3(cxs - 15.0, 0.1, street.ARTERIAL_Z + 15.0), -PI * 0.5, 0.05], [Vector3(cxs - 3.0, 0.1, street.ARTERIAL_Z + 11.0), PI * 0.5, 0.0]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
		# 玻璃：先挡人，子弹打得穿并打碎，碎了以后不再挡
		var space := player.get_world_3d().direct_space_state
		var a := Vector3(-22.5, 2.6, 11.0)
		var b := Vector3(-22.5, 2.6, 15.0)
		for step in ["before", "after"]:
			var q := PhysicsRayQueryParameters3D.create(a, b, 1)
			var hit := space.intersect_ray(q)
			var what := "nothing"
			if not hit.is_empty():
				var c: Node = hit.collider
				what = str(c.get_parent().name) + (" GLASS" if c.get_parent().has_meta("glass") else "") + " at " + str(hit.position)
			print("winglass ", step, ": ", what)
			if step == "before":
				$Ballistics.shoot(a, (b - a).normalized(), [] as Array[RID])
				await get_tree().create_timer(0.3).timeout
		get_tree().quit()
	if "--styletour" in args:
		# 七种户型/装修各进一栋，每间屋拍一张（u/v 是平房本地坐标：u 从正面往里，v 横向）
		var views := [
			[[0.8, -1.9, 3.0, 2.4], [7.5, -0.9, 8.5, 2.5], [10.6, -1.8, 13.4, 1.0]],
			[[0.6, -1.9, 3.0, 2.4], [7.0, -2.0, 4.5, 0.5], [9.4, 1.4, 12.5, 2.0]],
			[[0.8, -1.9, 3.0, 2.0], [6.0, -1.5, 7.45, 1.5], [10.5, -1.8, 12.5, 1.5]],
			[[0.8, -1.9, 2.6, 2.4], [5.4, -0.2, 7.0, 2.4], [10.0, 0.0, 12.5, 1.8]],
			[[0.8, -1.9, 3.0, 1.8], [6.1, -2.3, 7.5, 1.8], [11.5, -2.2, 12.7, 1.5]],
			[[0.8, -1.9, 2.0, 2.4], [4.5, -1.5, 8.5, 0.5], [10.0, -1.45, 13.0, -2.2], [10.0, 1.45, 12.7, 2.0]],
			[[0.8, -1.9, 4.2, 1.0], [5.2, 0.0, 7.0, 2.0], [9.0, 0.0, 12.7, 0.0]],
		]
		var dir := OS.get_environment("SHOT_DIR")
		for plan in 7:
			var h: Array = []
			for e in street.house_log:
				if e[0] == plan:
					h = e
					break
			if h.is_empty():
				continue
			var n := 0
			var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
			for vw in views[plan]:
				var pos := Vector3(h[1] + h[3] * vw[0], 1.3, h[2] + vw[1])
				var tgt := Vector3(h[1] + h[3] * vw[2], 1.3, h[2] + vw[3])
				var d := tgt - pos
				player.global_position = pos
				player.rotation.y = atan2(-d.x, -d.z)
				player._set_pitch(-0.12)
				await get_tree().create_timer(2.5 if n == 0 else 1.0).timeout
				await RenderingServer.frame_post_draw
				var shot := get_viewport().get_texture().get_image()
				shot.convert(Image.FORMAT_RGB8)
				shot.resize(640, 360, Image.INTERPOLATE_BILINEAR)
				sheet.blit_rect(shot, Rect2i(0, 0, 640, 360), Vector2i((n % 2) * 640, (n / 2) * 360))
				n += 1
			if dir != "":
				sheet.save_jpg("%s/sheet%d.jpg" % [dir, plan], 0.85)
		get_tree().quit()
	if "--closeups" in args:
		# 近景检查：环境变量 SHOTS="户型 u v 高 目标u 目标v 目标高;..."（平房本地坐标，同 --styletour）
		player.set_physics_process(false)
		get_node("HUD").hide()
		var dir := OS.get_environment("SHOT_DIR")
		var n := 0
		for spec in OS.get_environment("SHOTS").split(";", false):
			var f := spec.split_floats(" ", false)
			var h: Array = []
			for e in street.house_log:
				if e[0] == int(f[0]):
					h = e
					break
			if h.is_empty():
				continue
			var pos := Vector3(h[1] + h[3] * f[1], f[3], h[2] + f[2])
			var tgt := Vector3(h[1] + h[3] * f[4], f[6], h[2] + f[5])
			var d := tgt - pos
			player.global_position = pos - Vector3(0, 1.6, 0)
			player.rotation.y = atan2(-d.x, -d.z)
			player._set_pitch(atan2(d.y, Vector2(d.x, d.z).length()))
			await get_tree().create_timer(2.0 if n == 0 else 0.8).timeout
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if dir != "": img.save_jpg("%s/close%d.jpg" % [dir, n], 0.85)
			n += 1
		get_tree().quit()
	if "--towershots" in args:
		# 写字楼近景检查：SHOTS="楼号 x z 高 目标x 目标z 目标高;..."（相对楼的 base，高度是绝对高度）
		player.set_physics_process(false)
		get_node("HUD").hide()
		var dir := OS.get_environment("SHOT_DIR")
		var n := 0
		for spec in OS.get_environment("SHOTS").split(";", false):
			var f := spec.split_floats(" ", false)
			# 楼号写 -1 表示世界坐标（拍街道物件用）
			var at := Vector3.ZERO
			if f[0] >= 0.0:
				var ob = street.district.offices[int(f[0])]
				while not ob.ready: await get_tree().process_frame
				at = ob.base
			var pos: Vector3 = at + Vector3(f[1], f[3], f[2])
			var tgt: Vector3 = at + Vector3(f[4], f[6], f[5])
			var d := tgt - pos
			player.global_position = pos - Vector3(0, 1.6, 0)
			player.rotation.y = atan2(-d.x, -d.z)
			player._set_pitch(atan2(d.y, Vector2(d.x, d.z).length()))
			await get_tree().create_timer(2.0 if n == 0 else 0.9).timeout
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if dir != "": img.save_jpg("%s/tower%d.jpg" % [dir, n], 0.85)
			n += 1
		get_tree().quit()
	if "--shoptour" in args:
		# 商店检查：每种店拍几张（本地坐标：门面 z=0，往里是 -z）
		player.set_physics_process(false)
		get_node("HUD").hide()
		var dir := OS.get_environment("SHOT_DIR")
		var shots: Array = []
		var back := -14.0 + 0.3
		for kind in ["grocery", "pharmacy", "hardware", "diner", "outfitters", "laundromat"]:
			for e in street.shop_log:
				if e[0] != kind:
					continue
				var xf: Transform3D = e[1]
				var hw: float = e[2] * 0.5 - 0.3
				var v := []
				match kind:
					"grocery":
						var rows: int = maxi(2, int((e[2] - 3.0) / 2.6))
						var x1: float = -hw + 1.8 + 1 * (e[2] - 3.6) / maxf(1.0, rows - 1.0)
						v = [[Vector3(0, 1.65, -1.5), Vector3(0, 0.9, -10)], [Vector3(x1 + 1.1, 1.45, -6.0), Vector3(x1, 0.9, -7.6)],
							[Vector3(x1 + 0.9, 1.0, -9.0), Vector3(x1, 0.45, -8.4)], [Vector3(0.5, 1.5, back + 2.2), Vector3(0, 1.0, back)]]
					"pharmacy":
						v = [[Vector3(-hw + 3.3, 1.45, -4.5), Vector3(-hw + 2.2, 0.9, -6.0)], [Vector3(hw - 1.4, 1.45, -5.0), Vector3(hw - 0.3, 0.9, -6.2)]]
					"hardware":
						v = [[Vector3(-hw + 4.1, 1.45, -5.5), Vector3(-hw + 3.0, 0.9, -7.0)], [Vector3(hw - 2.3, 1.5, -3.5), Vector3(hw - 0.9, 0.3, -4.0)]]
					"diner":
						v = [[Vector3(0, 1.65, -1.5), Vector3(0, 0.9, -10)], [Vector3(-hw + 1.6, 1.5, -2.2), Vector3(-hw + 0.9, 0.7, -1.8)],
							[Vector3(hw - 3.2, 1.6, -4.0), Vector3(hw - 1.6, 1.0, -6.0)], [Vector3(0, 1.7, back + 4.0), Vector3(0, 2.2, back)]]
					"laundromat":
						v = [[Vector3(0, 1.65, -1.5), Vector3(0, 0.9, -10)], [Vector3(-1.0, 1.6, back + 3.0), Vector3(-hw + 2.0, 0.9, back)]]
					_:
						v = [[Vector3(0, 1.65, -1.5), Vector3(0, 0.9, -10)]]
				for p in v:
					shots.append([xf * (p[0] as Vector3), xf * (p[1] as Vector3), kind])
				break
		var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
		var n := 0
		var page := 0
		for sh in shots:
			var pos: Vector3 = sh[0]
			var d: Vector3 = sh[1] - pos
			player.global_position = pos - Vector3(0, 1.6, 0)
			player.rotation.y = atan2(-d.x, -d.z)
			player._set_pitch(atan2(d.y, Vector2(d.x, d.z).length()))
			await get_tree().create_timer(1.5 if n == 0 and page == 0 else 0.8).timeout
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			if dir != "" and page == 0 and n < 3:
				img.save_jpg("%s/full%d.jpg" % [dir, n], 0.9)
			img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((n % 2) * 640, (n / 2) * 360))
			print("SHOT ", page, " ", n, " ", sh[2])
			n += 1
			if n == 4:
				if dir != "": sheet.save_jpg("%s/shop%d.jpg" % [dir, page], 0.85)
				sheet.fill(Color.BLACK)
				n = 0
				page += 1
		if n > 0 and dir != "": sheet.save_jpg("%s/shop%d.jpg" % [dir, page], 0.85)
		get_tree().quit()
	if "--towertour" in args:
		# 写字楼检查：四种立面各拍一张，再每种楼层拍两张，拼成 4 格的图
		player.set_physics_process(false)
		get_node("HUD").hide()
		var dir := OS.get_environment("SHOT_DIR")
		var offices: Array = street.district.offices
		var shots: Array = []
		for st in 4:
			for o in offices:
				if o.style == st:
					shots.append([o.base + Vector3(-10, 1.7, 30), o.base + Vector3(0, 22, 13), "facade %d #%d" % [st, o.number]])
					break
		shots.append([Vector3(0, 1.7, -150), Vector3(0, 40, -290), "skyline"])
		shots.append([Vector3(0, 60, -200), Vector3(0, 40, -300), "skyline high"])
		var o8 = offices[8]
		shots.append([o8.base + Vector3(4, 1.7, 22), o8.base + Vector3(0, 6, 0), "lower floors"])
		shots.append([o8.base + Vector3(-12, 1.7, 30), o8.base + Vector3(0, 9, 13), "lower floors 2"])
		for t in 8:
			var found := false
			for o in offices:
				for i in range(1, o.stops.size()):
					if o.layouts[i] == t and o.tier(i) == (1 if t != 5 else 2):
						var a: float = o.SIZES[o.tier(i)].x / 2
						var b: float = o.SIZES[o.tier(i)].y / 2
						var y: float = o.stops[i] + 1.6
						shots.append([o.base + Vector3(-1.0, y, -2.5), o.base + Vector3(a * 0.6, y - 0.4, b), "%s A" % o.TYPES[t]])
						shots.append([o.base + Vector3(a - 2.0, y, b - 1.5), o.base + Vector3(-a * 0.3, y - 0.5, -2.0), "%s B" % o.TYPES[t]])
						found = true
						break
				if found: break
		var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
		var n := 0
		var page := 0
		for sh in shots:
			var pos: Vector3 = sh[0]
			var d: Vector3 = sh[1] - pos
			player.global_position = pos - Vector3(0, 1.6, 0)
			player.rotation.y = atan2(-d.x, -d.z)
			player._set_pitch(atan2(d.y, Vector2(d.x, d.z).length()))
			await get_tree().create_timer(1.2).timeout
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i((n % 2) * 640, (n / 2) * 360))
			print("SHOT ", page, " ", n, " ", sh[2])
			n += 1
			if n == 4:
				if dir != "": sheet.save_jpg("%s/tower%d.jpg" % [dir, page], 0.85)
				sheet.fill(Color.BLACK)
				n = 0
				page += 1
		if n > 0 and dir != "": sheet.save_jpg("%s/tower%d.jpg" % [dir, page], 0.85)
		get_tree().quit()
	if "--houses" in args:
		# 进平房：前厅、往里走
		for sp in [[Vector3(-11.0, 0.1, 9.0), PI * 0.42, 0.05], [Vector3(-16.3, 1.4, 10.8), PI * 0.55, -0.15], [Vector3(-21.0, 1.4, 7.2), PI * 0.5, -0.15], [Vector3(-26.0, 1.4, 8.0), PI * 0.6, -0.15], [Vector3(-16.3, 1.4, 22.0), PI * 0.55, -0.15]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
	if "--el" in args:
		# 高架轻轨：车站和楼梯、停着的列车、站台上
		for sp in [[Vector3(3.0, 0.1, -10.5), -PI * 0.42, 0.25], [Vector3(-1.0, 0.1, -12.0), 1.08, 0.32], [Vector3(25.5, 7.95, -14.3), -PI * 0.5, -0.1]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(sp[2])
			await get_tree().create_timer(1.0).timeout
	if "--ground" in args:
		# 低头看路面（检查车辙结冰）
		for sp in [[Vector3(1.7, 0.1, 30.0), 0.0], [Vector3(-2.5, 0.1, 50.0), PI], [Vector3(0.0, 0.1, -17.0), PI * 0.5]]:
			player.global_position = sp[0]
			player.rotation.y = sp[1]
			player._set_pitch(-0.45)
			await get_tree().create_timer(1.0).timeout
	if "--tour" in args:
		var v: Node3D = street.villa
		var spots := [
			[Vector3(9.0, 0.05, 8.0), 2.4],    # 家庭厅看向客厅
			[Vector3(4.5, 0.05, 15.6), 2.6],   # 客厅
			[Vector3(10.6, 0.05, 11.8), -0.4], # 厨房
			[Vector3(6.5, 3.25, 7.0), 2.0],    # 二楼走廊
			[Vector3(4.2, 3.25, 11.5), 0.6],   # 主卧
			[Vector3(9.0, 3.25, 4.5), -1.2],   # 储藏室
		]
		for s in spots:
			player.global_position = v.global_transform * s[0]
			player.rotation.y = s[1]
			await get_tree().create_timer(1.0).timeout

func _scan_faces(street: Node) -> void:
	var labels := {}
	for owner_node in [street, street.villa]:
		for key in owner_node._mats:
			labels[owner_node._mats[key]] = key
	for key in street._ground_mats:
		labels[street._ground_mats[key]] = key
	var groups := {}
	var counts := {}
	for mi in street.find_children("*", "MeshInstance3D", true, false):
		if not (mi.mesh is BoxMesh or mi.mesh is ArrayMesh): continue
		var basis: Basis = mi.global_basis
		if not basis.x.is_equal_approx(basis.x.round()) or not basis.y.is_equal_approx(basis.y.round()): continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		var name_a: String = labels.get(mi.material_override, "?")
		for axis in 3:
			var j := (axis+1)%3
			var k := (axis+2)%3
			var rect := Rect2(bb.position[j],bb.position[k],bb.size[j],bb.size[k])
			if rect.get_area()<0.005: continue
			for face in 2:
				var level := roundi((bb.position[axis]+face*bb.size[axis])*10000)
				if axis==1 and face==0 and level<50: continue
				var key := Vector3i(axis,face,level)
				if not groups.has(key): groups[key]=[]
				for other in groups[key]:
					if other[1]==name_a: continue
					var area := rect.intersection(other[0]).get_area()
					if area<0.005: continue
					var tag := name_a+"/"+str(other[1])+" "+str(axis)
					if not counts.has(tag): counts[tag]=[0,0.0,Vector3.ZERO]
					counts[tag][0]+=1
					if area>counts[tag][1]:
						counts[tag][1]=area
						counts[tag][2]=mi.global_position
				groups[key].append([rect,name_a])
	for tag in counts:
		print("PAIR ",tag," ",counts[tag])


## 测试：站在一扇完好的橱窗前开一枪，再对墙打两枪，最后连发看后坐
func _glass_demo(w, player, street):
	var best: MeshInstance3D = null
	for n in street.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.has_meta("glass"):
			continue
		var c := mi.global_transform * mi.get_aabb().get_center()
		if absf(c.z + 28.1) < 0.6 and absf(c.x) < 40 and mi.get_aabb().size.x > 1.5 and mi.get_aabb().size.y > 1.2 and c.y > 1.2:
			if best == null or absf(c.x) < absf((best.global_transform * best.get_aabb().get_center()).x):
				best = mi
	var target := Vector3(0, 1.7, -28.1)
	if best:
		target = best.global_transform * best.get_aabb().get_center()
	print("glass target ", target)
	player.global_position = Vector3(target.x - 1.0, 0.06, target.z + 4.5)
	player.rotation.y = atan2(-(target.x - player.global_position.x), -(target.z - player.global_position.z))
	player._set_pitch(-0.08)
	player.set_process_unhandled_input(false)
	w.demo=true
	w.select(1)
	await get_tree().create_timer(1.0).timeout
	w.demo_aim=true
	await get_tree().create_timer(0.5).timeout
	w.fire()
	await get_tree().create_timer(0.8).timeout
	w.demo_aim=false
	player.global_position.z -= 2.5
	player._set_pitch(-0.75)
	await get_tree().create_timer(0.7).timeout
	player._set_pitch(-0.08)
	w.demo_aim=true
	player.rotation.y += 0.6
	await get_tree().create_timer(0.4).timeout
	w.fire()
	await get_tree().create_timer(0.3).timeout
	w.fire()
	await get_tree().create_timer(0.8).timeout
	w.demo_aim=false
	player.rotation.y -= 0.6
	player._set_pitch(0.0)
	w.automatic=true
	w.demo_fire=true
	await get_tree().create_timer(0.9).timeout
	w.demo_fire=false


func _weapon_demo(w, player):
	player.global_position = Vector3(0,0.06,42)
	player.rotation.y = 0
	player.set_process_unhandled_input(false)
	w.demo=true
	w.snow=0.52
	w.select(1)
	await get_tree().create_timer(0.72).timeout
	# 自检用：TURN_TEST=1 时原地左右快速转身 4 秒，看羽绒服袖子会不会抽搐。
	if OS.get_environment("TURN_TEST")!="":
		for i in 120:
			player.rotation.y=sin(i*0.09)*1.4
			await get_tree().process_frame
		return
	# 自检用：SLIDE_TEST=1 冲刺→滑铲（滑到一半开镜）→再冲刺中开镜（打断冲刺）并起跳。
	if OS.get_environment("SLIDE_TEST")!="":
		Input.action_press("sprint"); Input.action_press("move_forward")
		await get_tree().create_timer(1.0).timeout
		Input.action_press("crouch")
		await get_tree().create_timer(0.3).timeout
		w.demo_aim=true
		await get_tree().create_timer(0.8).timeout
		Input.action_release("crouch"); w.demo_aim=false
		player.crouch_latched=false
		await get_tree().create_timer(0.8).timeout
		w.demo_aim=true; Input.action_press("jump")
		await get_tree().create_timer(0.1).timeout
		Input.action_release("jump")
		await get_tree().create_timer(1.0).timeout
		Input.action_release("sprint"); Input.action_release("move_forward"); w.demo_aim=false
		return
	# 自检用：SPRINT_TEST=1 时往前冲刺 3 秒，看奔跑持枪姿势。
	if OS.get_environment("SPRINT_TEST")!="":
		Input.action_press("sprint"); Input.action_press("move_forward")
		await get_tree().create_timer(3.0).timeout
		Input.action_release("sprint"); Input.action_release("move_forward")
		return
	w.demo_aim=true
	await get_tree().create_timer(0.55).timeout
	w.fire()
	await get_tree().create_timer(0.4).timeout
	w.demo_aim=false
	w.reload()
	await get_tree().create_timer(2.25).timeout
	w.inspect_time=0
	await get_tree().create_timer(2.65).timeout
	w.automatic=true
	w.slots.refresh(1,w.ammo,true)
	w.demo_fire=true
	await get_tree().create_timer(2.35).timeout
	w.demo_fire=false
	print("Auto empty ",w.ammo)
	player._set_pitch(0.0)
	w.reload()
	await get_tree().create_timer(2.85).timeout
	print("Reload ",w.ammo," bolt ",w.gun.bolt.position)
	w.select(0)
	await get_tree().create_timer(0.6).timeout
	player._set_pitch(-1.3)


func _benchmark(player: CharacterBody3D, street: Node3D) -> void:
	player.set_physics_process(false)
	player.set_process(false)
	player.set_process_unhandled_input(false)
	await RenderingServer.frame_post_draw
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if OS.get_environment("NOSUN") != "":
		$Atmosphere.sun.shadow_enabled = false
	if OS.get_environment("BATCH_DEBUG") != "":
		await get_tree().create_timer(25.0).timeout
		var live := 0
		var mats := {}
		var why := {}
		for n in street.find_children("*","MeshInstance3D",true,false):
			var mi := n as MeshInstance3D
			if not mi.mesh or not mi.is_visible_in_tree():
				continue
			live += 1
			mats[mi.material_override] = true
			var top: Node = mi
			while top.get_parent() != street and top.get_parent() != null:
				top = top.get_parent()
			var k := str(top.get_class()) + ":" + str(top.name).left(14)
			if top == mi:
				k = "direct:" + mi.mesh.get_class()
			why[k] = why.get(k, 0) + 1
		var ks := why.keys()
		ks.sort_custom(func(a, b): return why[a] > why[b])
		print("LIVE ", live, " materials ", mats.size())
		var reasons := {}
		var inv := street.global_transform.affine_inverse()
		for n in street.find_children("*","MeshInstance3D",true,false):
			var mi := n as MeshInstance3D
			if not mi.mesh or not mi.is_visible_in_tree() or mi.get_parent() == street and mi.mesh is ArrayMesh and mi.name.begins_with("@"):
				continue
			var r := "ok?"
			var m := mi.material_override as StandardMaterial3D
			if mi.has_meta("glass"): r = "glass"
			elif mi.mesh.get_surface_count() != 1: r = "multi_surface"
			elif not m: r = "no_override:" + str(mi.material_override.get_class() if mi.material_override else "null")
			elif m.transparency != 0: r = "transparent"
			elif m.next_pass: r = "next_pass"
			else:
				var pa := mi.get_parent()
				while pa and pa != street and not pa is PhysicsBody3D: pa = pa.get_parent()
				if pa != street: r = "physics:" + str(pa.get_class() if pa else "none")
				elif not (inv * mi.global_transform).basis.get_scale().is_equal_approx(Vector3.ONE): r = "scaled"
				elif mi.get_aabb().size.length_squared() > 225.0: r = "big"
			reasons[r] = reasons.get(r, 0) + 1
		print("REASONS ", reasons)
		for k in ks.slice(0, 25):
			print("  ", k, " ", why[k])
	print("BENCH ",get_viewport().size," meshes ",street.find_children("*","MeshInstance3D",true,false).size())
	for spot in [[Vector3(0,0.06,42),0.0],[street.villa.to_global(Vector3(4.4,0.05,16.0)),1.95],[Vector3(0,0.07,-12),-1.05],[Vector3(0,0.05,54),0.0],[Vector3(0,0.08,-230),0.0],[Vector3(0,0.08,-195),PI],[Vector3(-17.5,1.3,21.5),-1.3],[Vector3(-21.0,1.3,9.0),2.6]]:
		player.global_position = spot[0]
		var samples: Array[float] = []
		for warm_frame in 48:
			await RenderingServer.frame_post_draw
		if spot[0].z == -12.0 or spot[0].is_equal_approx(street.villa.to_global(Vector3(4.4, 0.05, 16.0))):
			var gauge = $HUD/OutdoorTemperature
			await _fieldshot(66 if gauge.in_home or gauge.in_building else 65)
			print("BENCH temperature ", gauge.celsius, " indoor ", gauge.in_home or gauge.in_building, " mouse ", Input.mouse_mode)
		for i in 90:
			if spot[0].z == 54:
				player.global_position.z = 54.0 - i * 0.18
			player.rotation.y = spot[1]+sin(i*0.056)*0.57
			var t := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			if i>=30:
				samples.append((Time.get_ticks_usec()-t)/1000.0)
		samples.sort()
		print("BENCH ",spot[0]," median ",samples[30]," p95 ",samples[56]," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," objects ",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)," physics ",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
	get_tree().quit()


## 调试：把枪和手单独放大摆在面前，慢慢转一圈，检查手指有没有插进枪里。
func _grip_view(player):
	player.global_position = Vector3(0,0.06,42)
	player.rotation.y = 0
	player.set_process_unhandled_input(false)
	player._set_pitch(0.0)
	var pivot := Node3D.new()
	add_child(pivot)
	var gun = preload("res://scripts/weapons/m14_model.gd").new()
	pivot.add_child(gun)
	await get_tree().process_frame
	var H = preload("res://scripts/weapons/hands.gd").new()
	H.fake_gun_xf = Transform3D(Basis.IDENTITY, Vector3(6,-8,-33))
	H.setup(gun)
	gun.add_child(H)
	if OS.get_environment("GRIP_DEBUG")!="":
		for nm in ["right","left"]:
			var g: Transform3D = H.right_grip if nm=="right" else H.left_grip
			var arm = H.right_arm if nm=="right" else H.left_arm
			H._prepare(g.origin,24.0)
			print(nm," origin ",g.origin," X ",g.basis.x," Y ",g.basis.y," Z ",g.basis.z)
			var pc: Vector3 = g*Vector3(0,4,1.45)
			print("  palm pt ",pc," grip ",H._grip_sdf(pc)," n_active ",H.active.size())
			for b in H.active:
				print("    box ",b[1]," half ",b[2]," d ",H._rbox((b[0] as Transform3D)*pc-(b[1] as Vector3),b[2],b[3]))
			for tc in [[-0.3,-0.25,-0.15],[0.3,0.4,0.3],[0.8,0.9,0.6]]:
				var dg1: Dictionary = arm.digits[1]
				var fk1: Array = arm._fk(g,dg1,tc)
				var line := []
				for k in 3:
					for sm in [0.45,0.8,1.0]:
						var pp: Vector3 = (fk1[k] as Transform3D)*Vector3(0,float(dg1.seg[k])*sm,0)
						line.append("%d@%s %s g%.2f a%.2f r%.2f"%[k,sm,pp.snapped(Vector3.ONE*0.1),H._grip_sdf(pp),H.sdf(pp),float(dg1.r[k])*0.88+0.05])
				print("   curl ",tc," ",line)
			print("  palm sdf ",H.sdf(g*Vector3(0,4,1.45))," knuckle sdf ",H.sdf(g*Vector3(0,7.6,1.4)))
			for dz in [0.5,1.0,1.5]:
				var g2 := Transform3D(g.basis,g.origin+g.basis.z.normalized()*dz)
				var rep := []
				for x in [-2.3,0.0,2.3]:
					for y in [0.8,3.4,6.0]:
						var d: float = H.sdf(g2*Vector3(x,y,1.38))
						if d<0.06: rep.append("palm%s,%s:%.2f"%[x,y,d])
				for pp in [Vector3(0,-1.5,0.1),Vector3(0,-4.0,0.1)]:
					var d: float = H.sdf(g2*pp)-2.6
					if d<0: rep.append("wrist%s:%.2f"%[pp.y,d])
				for di in arm.digits.size():
					var dg: Dictionary = arm.digits[di]
					var fk: Array = arm._fk(g2,dg,arm.target[di])
					for k in 3:
						for sm in [0.35,0.7,1.0]:
							var d: float = H.sdf((fk[k] as Transform3D)*Vector3(0,float(dg.seg[k])*sm,0))-float(dg.r[k])*0.95
							if d<0: rep.append("d%d.%d@%s:%.2f"%[di,k,sm,d])
				print("  move ",dz,": ",rep)
			for di in arm.digits.size():
				var dg: Dictionary = arm.digits[di]
				var fk: Array = arm._fk(g,dg,arm.target[di])
				var ds := []
				for k in 3: ds.append(snappedf(H.sdf((fk[k] as Transform3D)*Vector3(0,float(dg.seg[k])*0.6,0)),0.01))
				print("  tip ",di,": root ",(fk[0] as Transform3D).origin.snapped(Vector3.ONE*0.1)," tip ",((fk[2] as Transform3D)*Vector3(0,float(dg.seg[2]),0)).snapped(Vector3.ONE*0.1))
				print("  digit ",di," curl ",arm.target[di]," sdf ",ds," r ",dg.r)
	H.update_snow(0.4,0.2)
	gun.scale = Vector3.ONE*0.016
	var focus := float(OS.get_environment("GRIP_FOCUS")) if OS.get_environment("GRIP_FOCUS")!="" else 0.0
	gun.position = -Vector3(0,-5,focus)*0.016
	pivot.global_position = player.camera.global_position+Vector3(0,0,-0.55)
	var t := 0.0
	var shots := 0
	while true:
		await get_tree().process_frame
		t += 1.0/30.0
		if OS.get_environment("GRIP_YAW")!="":
			pivot.rotation = Vector3(float(OS.get_environment("GRIP_PITCH")),deg_to_rad(float(OS.get_environment("GRIP_YAW"))),0)
		else:
			pivot.rotation = Vector3(0.25*sin(t*0.7),t*0.9,0)
		if OS.get_environment("GRIP_YAW")=="" and int(t*1.5) > shots:
			shots += 1
			H.shot()
		H.update(-1.0,false)

func _lift_test(player, lift):
	player.global_position=lift.global_position+Vector3(-2.2,0.08,0)
	player.rotation.y=-PI/2
	player._set_pitch(0)
	for direction in [1,-1]:
		Input.action_press("move_forward")
		for i in 90:
			await get_tree().physics_frame
			if lift.to_local(player.global_position).x*direction>-0.38: break
		Input.action_release("move_forward")
		for i in 25: await get_tree().physics_frame
		print("Entry ",lift.to_local(player.global_position)," focus ",player._focus==lift)
		if player._focus==lift: lift.interact(player)
		for i in 355: await get_tree().physics_frame
		print("Arrival ",lift.to_local(player.global_position)," floor ",lift.floor_index)
		Input.action_press("move_forward")
		for i in 31: await get_tree().physics_frame
		Input.action_release("move_forward")
		for i in 25: await get_tree().physics_frame
		print("Exit ",lift.to_local(player.global_position))
		player.rotation.y+=PI

	# 电梯在街面时从二层呼梯，再在门槛上阻止关门。
	player.global_position=lift.global_position+Vector3(2.25,lift.stops[1]+0.06,0)
	player.rotation.y=PI/2
	for i in 20: await get_tree().physics_frame
	print("Call focus ",player._focus," ",lift.to_local(player.global_position)," ",player.camera.global_basis.z)
	if player._focus==lift: lift.interact(player)
	for i in 350: await get_tree().physics_frame
	print("Called ",lift.floor_index," ",lift.phase)
	player.global_position=lift.global_position+Vector3(0.62,lift.stops[1]+0.03,0)
	lift.interact(player)
	player.global_position=lift.global_position+Vector3(1.15,lift.stops[1]+0.03,0)
	for i in 64: await get_tree().physics_frame
	print("Obstructed ",lift.floor_index," ",lift.phase)

func _room_test(player,street):
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape=player.body_shape.shape
	q.collision_mask=1
	var space := get_world_3d().direct_space_state
	# 以门内为起点，按实际户型搜索能绕过桌椅的胶囊路线。
	var targets:=[
		[Vector2(7.5,-0.36),Vector2(11.2,-1.96)],
		[Vector2(9.43,1.25),Vector2(9.43,-1.25)],
		[Vector2(7,-0.78),Vector2(10.45,-1.81)],
		[Vector2(5.44,0.95),Vector2(10.15,0)],
		[Vector2(6.1,-0.9),Vector2(11.5,-0.75)],
		[Vector2(10.3,-1.45),Vector2(10.3,1.45)],
		[Vector2(5.4,0),Vector2(10.12,0)]]
	var failures:=0
	for record in street.house_log:
		var plan:int=record[0]
		var goals:Array=targets[plan].duplicate()
		var buttons:=[]
		for sw in get_tree().get_nodes_in_group("lamp_buttons"):
			if absf(sw.global_position.z-record[2])<3.2 and absf(sw.global_position.x-record[1]-7*record[3])<7:
				buttons.append(sw)
		var open:=[Vector2i(8,-15)]
		var seen:={}
		var next:=0
		while next<open.size() and (not goals.is_empty() or not buttons.is_empty()):
			var cell:Vector2i=open[next]
			next+=1
			if seen.has(cell): continue
			seen[cell]=true
			var pos:=Vector2(cell)*0.12
			if pos.x<0.57 or pos.x>13.43 or absf(pos.y)>2.61: continue
			q.transform.origin=Vector3(record[1]+record[3]*pos.x,2.17,record[2]+pos.y)
			if not space.intersect_shape(q,1).is_empty(): continue
			var eye:Vector3=q.transform.origin+Vector3.UP*(player.eye_height-0.92)
			for j in range(buttons.size()-1,-1,-1):
				var sw=buttons[j]
				if eye.distance_to(sw.global_position)>player.interact_distance-0.1:continue
				var ray:=PhysicsRayQueryParameters3D.create(eye,sw.global_position,1,[player.get_rid()])
				if space.intersect_ray(ray).get("collider")==sw:buttons.remove_at(j)
			for k in range(goals.size()-1,-1,-1):
				if pos.distance_to(goals[k])<0.36: goals.remove_at(k)
			for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if not seen.has(cell+step): open.append(cell+step)
		for sw in buttons: print("unreachable ",record," ",sw.global_position)
		if not goals.is_empty() or not buttons.is_empty():
			failures+=1
			print("BLOCK plan ",plan," ",record," goals ",goals)
	print("Checked dwellings ",street.house_log.size()," blocked ",failures)
	var blocked := 0
	for entry in street.district.entrances:
		for k in 23:
			q.transform.origin=entry+Vector3(0,0.94,0.5+0.42*k)
			var hits := space.intersect_shape(q,1)
			if not hits.is_empty():
				if blocked<3: print("Office block ",entry," ",q.transform.origin)
				blocked+=1
				break
	print("Depot entrances ",street.district.entrances.size()," blocked ",blocked)

func _map_key():
	var key := InputEventKey.new()
	key.physical_keycode=KEY_M
	key.pressed=true
	Input.parse_input_event(key)
	key=key.duplicate()
	key.pressed=false
	Input.parse_input_event(key)

func _click_map(button: int,p: Vector2):
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position=p
		e.button_index=button
		e.pressed=down
		Input.parse_input_event(e)

# 调试：地图三档缩放 + 车库出口俯视，截图存 SHOT_DIR/map%d.jpg
func _map_shots(player,chart,hud,street):
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var v:Vector3=street.villa.global_position
	_map_key()
	for i in 10: await get_tree().process_frame
	await _fieldshot_named("map0")
	for target in [[Vector2(0,-120),0.35],[Vector2(v.x+8,v.z+10),1.0]]:
		chart.center=target[0]
		chart.zoom=target[1]
		chart.surface.queue_redraw()
		for i in 6: await get_tree().process_frame
		await _fieldshot_named("map%d"%(1 if target[1]<0.5 else 2))
	_map_key()
	hud.visible=false
	for i in 6: await get_tree().process_frame
	var views:=[[v+Vector3(4,34,26),0.0,-1.15],[v+Vector3(-14,3.2,30),-0.6,-0.18],[Vector3(-138,4,-120),PI*0.5,-0.2]]
	for j in views.size():
		player.global_position=views[j][0]
		player.rotation.y=views[j][1]
		player._set_pitch(views[j][2])
		for i in 20: await get_tree().process_frame
		await _fieldshot_named("map%d"%(3+j))
	get_tree().quit()
# 调试：暂停界面主页 / 设置页 / 调暗+低画质后的画面
func _pause_shots(menu):
	for i in 30: await get_tree().process_frame
	var esc := InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	Input.parse_input_event(esc)
	for i in 4: await get_tree().process_frame
	print("PAUSE open ",menu.visible," paused ",get_tree().paused)
	await _fieldshot_named("pause0")
	menu._page(true)
	for i in 3: await get_tree().process_frame
	await _fieldshot_named("pause1")
	Settings.set_value("brightness",0.7)
	Settings.set_value("quality",0)
	Parse_close(menu)
	for i in 8: await get_tree().process_frame
	print("PAUSE closed ",not menu.visible," paused ",get_tree().paused," msaa ",get_viewport().msaa_3d," fov ",Settings.player.base_fov)
	await _fieldshot_named("pause2")
	get_tree().quit()
## 测试用：各时段 × 天气的截图，再截空手看表、拿枪看表、夜里开手电。
## DAYSHOTS="h:w;h:w" 可以只截指定的几张（h 小时，w 天气 0~3）
func _day_shots(player,weapon,weather):
	Clock.frozen=true
	player.rotation.y+=PI
	player._set_pitch(0.12)
	var list:=[[3.0,0],[6.7,0],[8.0,0],[12.0,0],[14.5,0],[15.9,0],[16.5,0],[17.3,0],[20.0,0],[12.0,1],[12.0,2],[16.5,2],[20.0,2],[12.0,3]]
	var env:=OS.get_environment("DAYSHOTS")
	if env!="":
		list=[]
		for part in env.split(";"):
			var kv:=part.split(":")
			list.append([kv[0].to_float(),kv[1].to_int()])
	for i in 60: await get_tree().process_frame
	for item in list:
		Clock.total=item[0]
		weather.state=item[1]
		weather._fixed=true
		weather.skip(1.0)
		for i in 45: await get_tree().process_frame
		var nm:="day_%05.2f_w%d"%[item[0],item[1]]
		print("DAY ",nm," ",Clock.phase()," fog ",snappedf(get_node("Atmosphere").environment.volumetric_fog_density,0.001)," sun ",snappedf(get_node("Atmosphere").sun.light_energy,0.01))
		await _fieldshot_named(nm)
	if OS.get_environment("DAYSHOTS_ONLY")!="":
		get_tree().quit()
		return
	# 看表：空手（中午、夜里），拿枪（下午），夜里开手电
	weather.state=1
	weather.skip(1.0)
	player._set_pitch(-0.05)
	for h in [12.0,21.0]:
		Clock.total=h
		weapon.watch.toggle()
		for i in 50: await get_tree().process_frame
		await _fieldshot_named("watch_empty_%d"%int(h))
		if OS.get_environment("SHOT_DIR")!="": weapon.watch.lcd.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR")+"/lcd_%d.png"%int(h))
		weapon.watch.toggle()
		for i in 30: await get_tree().process_frame
	Clock.total=14.0
	weapon.select(1)
	for i in 60: await get_tree().process_frame
	await _fieldshot_named("gun_idle")
	weapon.watch.toggle()
	for i in 14: await get_tree().process_frame
	await _fieldshot_named("watch_gun_mid")
	for i in 40: await get_tree().process_frame
	await _fieldshot_named("watch_gun")
	weapon.watch.toggle()
	for i in 50: await get_tree().process_frame
	await _fieldshot_named("watch_gun_back")
	Clock.total=21.5
	weather.state=0
	weather.skip(1.0)
	for i in 40: await get_tree().process_frame
	await _fieldshot_named("night_torch_off")
	weapon.torch_on=true
	for i in 30: await get_tree().process_frame
	await _fieldshot_named("night_torch_on")
	weather.state=2
	weather.skip(1.0)
	for i in 40: await get_tree().process_frame
	await _fieldshot_named("night_torch_snow")
	print("DAY done godot frames ",Engine.get_frames_drawn())
	get_tree().quit()
func Parse_close(menu):
	menu.close()
## 测试用：等睡眠时长选择框出来，截一张图，再替玩家选 hours 小时
func _auto_pick(hours: int) -> void:
	for i in 40:
		await get_tree().process_frame
		var picker = get_tree().get_first_node_in_group("sleep_picker")
		if picker:
			for k in 6: await get_tree().process_frame
			picker.step(hours - picker.hours)
			for k in 3: await get_tree().process_frame
			if OS.get_environment("SHOT_DIR") != "": await _fieldshot_named("sleep_picker")
			print("CHECK picker ", picker._wake.text)
			picker._done(hours)
			return
	print("CHECK picker missing")


func _fieldshot_named(n:String):
	for frame in 2:await get_tree().process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var path:=OS.get_environment("SHOT_DIR")
	if path!="":get_viewport().get_texture().get_image().save_jpg(path+"/"+n+".jpg",0.9)

func _map_check(player,chart):
	player.global_position=Vector3(0,0.05,-20)
	player.rotation.y=0
	player.set_process_unhandled_input(false)
	chart.weapon.held=true
	_map_key()
	for i in 8: await get_tree().process_frame
	print("Map open ",chart.zoom," center ",chart.center," player ",chart.player_pos())
	for i in 14: _click_map(MOUSE_BUTTON_WHEEL_DOWN,chart.origin())
	await get_tree().process_frame
	var point := Vector2(0,-246)
	_click_map(MOUSE_BUTTON_LEFT,chart.screen(point))
	for i in 8: await get_tree().process_frame
	for i in 6: _click_map(MOUSE_BUTTON_WHEEL_UP,chart.screen(point))
	for i in 7: await get_tree().process_frame
	print("Pin ",chart.waypoint," zoom ",chart.zoom," paused ",get_tree().paused)
	var down := InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.position=chart.screen(point)
	down.pressed=true
	Input.parse_input_event(down)
	var move := InputEventMouseMotion.new()
	move.position=down.position+Vector2(53,-19)
	move.relative=Vector2(53,-19)
	Input.parse_input_event(move)
	var release := down.duplicate()
	release.position=move.position
	release.pressed=false
	Input.parse_input_event(release)
	await get_tree().process_frame
	print("Drag shift ",chart.screen(point)-down.position," marker unchanged ",chart.waypoint.is_equal_approx(point))
	_map_key()
	for i in 9: await get_tree().process_frame
	print("Closed ",not chart.visible," fire held ",chart.weapon.held)
	_map_key()
	await get_tree().process_frame
	_click_map(MOUSE_BUTTON_RIGHT,chart.screen(point))
	await get_tree().process_frame
	print("Cleared ",not chart.waypoint.is_finite()," reopened ",chart.zoom)
	_map_key()
	for view in [[Vector3(0,0.08,-24),0,0.16],[Vector3(0,0.08,-160),-0.1,0.35],[Vector3(4,0.08,-227),0.44,0.48],[Vector3(-72,0.1,8),-2.54,0.08],[Vector3(0,0.08,-236),-0.66,0.15],[Vector3(-76,0.08,0.8),-2.23,0.04]]:
		player.global_position=view[0]
		player.rotation.y=view[1]
		player._set_pitch(view[2])
		for i in 13: await get_tree().process_frame

func _stream_offices(district,player,weapon):
	await get_tree().process_frame
	while is_inside_tree():
		await get_tree().process_frame
		if not get_tree().paused: district.stream(player,weapon)

func _office_check(player,offices,hud,view:bool):
	var office=offices[11 if "--tall" in OS.get_cmdline_user_args() else 8]
	player.rotation.y=0
	player._set_pitch(0)
	if view:
		hud.hide()
		player.global_position=office.base+Vector3(0,0.1,22)
		while not office.ready: await get_tree().process_frame
		for shot in [[0,22,0.14,0,0],[0,12,0,0,0],[0,1,0,0,0],[0,-6,0,0,0],[2,3,-0.13,-0.87,office.layouts.find(0)],[3,10,-0.1,2.55,1],[5,4,-0.13,-0.52,office.layouts.find(1)]]:
			player.global_position=office.base+Vector3(shot[0],office.stops[shot[4]]+0.04,shot[1])
			player.rotation.y=shot[3]
			player._set_pitch(shot[2])
			for t in 10: await get_tree().process_frame
		return
	for b in offices:
		b.front_door.interact(player)
	for t in 65: await get_tree().physics_frame
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=player.body_shape.shape
	q.collision_mask=1
	q.exclude=[player.get_rid()]
	var total:=0
	var blocked:=0
	for b in offices:
		for i in b.stops.size():
			total+=1
			for j in (82 if i==0 else 12):
				q.transform.origin=b.base+Vector3(-0.56 if i==0 and j>57 else 0.0,b.stops[i]+0.95,-3.7+j*0.25)
				if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
					blocked+=1
					if blocked<4: print("blocked ",q.transform.origin)
					break
	print("floors ",total," blocked ",blocked)
	var lift=office.lift
	player.global_position=office.base+Vector3(-0.54,0.1,15.6)
	Input.action_press("move_forward")
	for t in 480:
		await get_tree().physics_frame
		if player.global_position.z<office.base.z-5.7: break
	Input.action_release("move_forward")
	for t in 18: await get_tree().physics_frame
	print("cab ",player.global_position," focus ",player._focus==lift)
	for target in [office.stops.size()-1,0]:
		lift.interact(player)
		if not get_tree().paused: break
		for btn in lift.panel.buttons:
			if btn.get_meta("floor")==target: btn.pressed.emit()
		for t in 2050:
			await get_tree().physics_frame
			if lift.phase=="open": break
		print("arrival ",lift.current," ",player.global_position," expected y ",office.stops[target])
	player.rotation.y=PI
	Input.action_press("move_forward")
	for t in 100: await get_tree().physics_frame
	Input.action_release("move_forward")
	print("exit ",player.global_position)
	get_tree().quit()
func _fieldshot(i):
	for frame in 2:await get_tree().process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var path:=OS.get_environment("SHOT_DIR")
	if path!="":get_viewport().get_texture().get_image().save_jpg(path+"/field%d.jpg"%i,0.94)

func _transitshots(p,street,w,nav,hud):
	p.set_physics_process(false)
	p.set_process(false)
	hud.hide()
	var train=street.get_node("GreenShuttle")
	train.t=0
	var i:=10
	for k in 68:await get_tree().process_frame
	for view in [[Vector3(25.73,9.48,-14.48),Vector3(27.69,8.93,-14.31)],[Vector3(26.17,9.88,-14.48),Vector3(48,9.67,-17)],[Vector3(21,10.5,-16.21),Vector3(34,9.9,-18)],[Vector3(302,10.2,-20.61),Vector3(314,10,-21.9)],[Vector3(266,3.1,-18.67),Vector3(279,3.7,-9.61)],[Vector3(279.21,5.12,-10.44),Vector3(281.34,4.73,-10.33)],[Vector3(295.02,11.12,-21),Vector3(305,9.86,-18)]]:
		if i==16:
			train.station=1
			train.x=303
		p.global_position=view[0]-Vector3.UP*1.54
		p.camera.global_position=view[0]
		p.camera.look_at(view[1])
		for k in 13:await get_tree().process_frame
		await _fieldshot(i)
		i+=1
	p.global_position=Vector3(0,0.06,42)
	p.camera.global_position=Vector3(0,1.62,42)
	p.camera.global_rotation=Vector3.ZERO
	w.demo=true
	w.select(1)
	for k in 36:await get_tree().process_frame
	w.ammo=0
	w.reload()
	for tm in [1.165,1.236,1.298,1.363,1.43,1.51,1.586,1.65,1.712,1.78,1.86,1.924]:
		while w.reload_time<tm and w.reload_time>=0:await get_tree().process_frame
		print("CHECK pose ",w.reload_time," wrist ",w.hands.left_arm.wrist_angle," right ",w.hands.right_arm.wrist_angle," mouse ",Input.mouse_mode)
		await _fieldshot(i+20)
		i+=1
	w.select(0)
	hud.show()
	nav.city_map.toggle()
	await _fieldshot(23)
	nav.city_map.toggle()
	var truck=street.villa.get_node("F150")
	p.global_position=truck.to_global(Vector3(0,0,1.88))
	truck.interact(p)
	truck.shutter.interact(p)
	for k in 156:await get_tree().physics_frame
	truck.global_position=Vector3(39,0.01,19.1)
	var event:=InputEventMouseMotion.new()
	event.relative=Vector2(693,73)
	truck._unhandled_input(event)
	for k in 68:await get_tree().physics_frame
	print("CHECK camera ",truck.orbit," pitch ",truck.pitch," map ",nav.city_map.truck_pos())
	await _fieldshot(24)
	get_tree().quit()

func _fieldcheck(p,v,w):
	p.global_position=Vector3(204,0.1,-14)
	p.rotation.y=-1.87
	w.demo=true
	w.select(1)
	for i in 66:await get_tree().physics_frame
	print("CHECK hip ",w.reticle.visible," radius ",w.reticle.radius," slope ",w._spread_slope())
	await _fieldshot(0)
	w.demo_aim=true
	for i in 21:await get_tree().physics_frame
	print("CHECK ads ",w.reticle.visible," dot ",w.hud._dot.visible," slope ",w._spread_slope())
	await _fieldshot(1)
	w.fire()
	print("CHECK bloom ",w.bloom)
	await _fieldshot(2)
	w.demo_aim=false
	Input.action_press("crouch")
	for i in 42:await get_tree().physics_frame
	print("CHECK low ",w.stance," slope ",w._spread_slope())
	await _fieldshot(3)
	Input.action_release("crouch")
	p.crouch_latched=false
	p.global_position+=Vector3.UP*1.2
	for i in 4:await get_tree().physics_frame
	print("CHECK air ",w._spread_slope())
	w.select(0)
	p.global_position=v.to_global(Vector3(-1.24,0.1,11.3))
	p.rotation.y=PI
	p._set_pitch(-0.2)
	for i in 30:await get_tree().physics_frame
	await _fieldshot(4)
	await v.get_node("Coats").interact(p)
	p.global_position=v.to_global(Vector3(2.5,3.3,9.4))
	p.rotation.y=0
	p.fatigue=0.67
	p._set_pitch(-0.59)
	for i in 18:await get_tree().physics_frame
	print("CHECK bed ",p._focus)
	_auto_pick(6)
	await v.get_node("Rest").interact(p)
	print("CHECK rest ",p.fatigue," busy ",p._busy)
	var car=v.get_node("F150")
	p.global_position=car.to_global(Vector3(0,0.06,1.8))
	p.rotation.y=PI
	p._set_pitch(-0.16)
	for i in 8:await get_tree().physics_frame
	print("CHECK focus ",p._focus)
	car.interact(p)
	car.shutter.interact(p)
	for i in 150:await get_tree().physics_frame
	await _fieldshot(5)
	Input.action_press("move_forward")
	for i in 173:await get_tree().physics_frame
	Input.action_release("move_forward")
	print("CHECK drive ",car.global_position)
	await _fieldshot(6)
	get_tree().quit()

func _drive_test(p,car):
	p.global_position=car.to_global(Vector3(0,0.06,1.8))
	for i in 10:await get_tree().physics_frame
	print("truck ",car.global_position," engine ",car.engine.stream)
	car.interact(p)
	car.shutter.interact(p)
	for i in 158:await get_tree().physics_frame
	print("opened ",car.shutter.height," cam ",car.chase.global_position)
	Input.action_press("move_forward")
	for i in 134:await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_press("move_back")
	for i in 30:await get_tree().physics_frame
	Input.action_release("move_back")
	Input.action_press("move_right")
	Input.action_press("move_forward")
	for i in 94:await get_tree().physics_frame
	Input.action_release("move_right")
	print("turned ",car.global_position," forward ",-car.global_basis.x)
	for i in 222:await get_tree().physics_frame
	Input.action_release("move_forward")
	print("drove ",car.global_position," speed ",car.speed," camera ",car.chase.global_position)
	car.speed=0
	car.leave()
	print("exit ",p.global_position," busy ",p._busy)
	get_tree().quit()

func _walk_to(p,target:Vector2):
	var start:Vector3=p.global_position
	var dir:=target-Vector2(start.x,start.z)
	p.rotation.y=atan2(-dir.x,-dir.y)
	Input.action_press("move_forward")
	for i in 250:
		await get_tree().physics_frame
		var delta:=target-Vector2(p.global_position.x,p.global_position.z)
		if delta.dot(dir.normalized())<0.123:break
	Input.action_release("move_forward")
	for i in 10:await get_tree().physics_frame
	print("step ",target," reached ",p.global_position)
func _approach_test(p):
	p.global_position=Vector3(269.2,0.09,-7.72)
	for i in 8:await get_tree().physics_frame
	for stop in [Vector2(279.36,-7.72),Vector2(279.36,-10.37),Vector2(280.07,-10.37)]:
		await _walk_to(p,stop)
	p._set_pitch(-0.3)
	for i in 8:await get_tree().physics_frame
	print("reader ",p._focus)
	if p._focus:p._focus.interact(p)
	for i in 22:await get_tree().physics_frame
	for stop in [Vector2(284.48,-10.37),Vector2(284.48,-22.89),Vector2(298.1,-22.89),Vector2(303,-22.89)]:
		await _walk_to(p,stop)
	get_tree().quit()
func _rail_test(p,train):
	for gate in get_tree().get_nodes_in_group("fare_controls"):
		for lane in [-0.91,0.0,0.91]:
			p.global_position=gate.global_position+Vector3(-1.14,0.07,lane)
			p.rotation.y=-PI/2
			p.velocity=Vector3.ZERO
			Input.action_press("move_forward")
			for tick in 34:await get_tree().physics_frame
			Input.action_release("move_forward")
			print("closed ",gate.global_position.x," lane ",lane," stop ",gate.to_local(p.global_position))
	p.velocity=Vector3.ZERO
	p.global_position=Vector3(26.17,7.96,-14.38)
	p.rotation.y=-PI/2
	p._set_pitch(-0.3)
	for tick in 12: await get_tree().physics_frame
	print("gate ",p._focus)
	if p._focus: p._focus.interact(p)
	for tick in 35: await get_tree().physics_frame
	Input.action_press("move_forward")
	for tick in 180:
		await get_tree().physics_frame
		if p.global_position.x>32.7: break
	Input.action_release("move_forward")
	for tick in 18: await get_tree().physics_frame
	print("at platform ",p.global_position)
	p.rotation.y=0
	Input.action_press("move_forward")
	for tick in 100:
		await get_tree().physics_frame
		if p.global_position.z< -17.75: break
	Input.action_release("move_forward")
	print("on train ",p.global_position)
	train.t=13
	for tick in 1980: await get_tree().physics_frame
	print("arrived ",p.global_position," train ",train.car.global_position)
	p.rotation.y=PI
	Input.action_press("move_back")
	for tick in 49: await get_tree().physics_frame
	Input.action_release("move_back")
	print("exit ",p.global_position)
	for tick in 20: await get_tree().physics_frame
	Input.action_press("move_forward")
	for tick in 100:
		await get_tree().physics_frame
		if p.global_position.z> -18.2: break
	Input.action_release("move_forward")
	train.t=13
	for tick in 1980: await get_tree().physics_frame
	print("return ",p.global_position," train ",train.car.global_position)
	get_tree().quit()
func _verify_city(player,street,ballistics):
	var switches:=get_tree().get_nodes_in_group("lamp_buttons")
	var ids:={}
	var faults:=0
	for sw in switches:
		ids[sw.lamp.get_instance_id()]=true
		if sw.bulbs.is_empty(): faults+=1
	print("CHECK switches ",switches.size()," unique ",ids.size()," bulbs missing ",faults)
	if switches.size()>1:
		switches[0].interact(player)
		_update_room_lamps()
		print("CHECK single ",switches[0].lamp.get_meta("off")," neighbor ",switches[1].lamp.get_meta("off",false))
	var ob=street.district.offices[8]
	for idx in [0,ob.rows.size()-1]:
		var row=ob.rows[idx]
		var point:Vector3=row.to_global(Vector3(row.width*(0.5-row.count*0.5),0,0))
		var dir:Vector3=row.global_basis.z
		player.global_position=point-dir*2-Vector3.UP*1.6
		for tick in 5: await get_tree().physics_frame
		var skip:Array[RID]=[player.get_rid()]
		ballistics.shoot(point-dir*0.46,dir,skip)
		await get_tree().physics_frame
		print("CHECK broken ",row.broken," at ",point)
	_room_test(player,street)
	get_tree().quit()
func _cityshots(p,street,hud):
	p.set_physics_process(false)
	hud.hide()
	var path:=OS.get_environment("SHOT_DIR")
	var train=street.get_node("GreenShuttle")
	train.t=0
	for k in 48: await get_tree().process_frame
	var v:Vector3=street.villa.global_position
	var a=street.district.offices[8]
	var sy:float=a.stops[a.layouts.find(0)]
	var views:=[
		[Vector3(29.4,9.49,-14.8),Vector3(34,9.81,-18)],
		[Vector3(31.25,10.14,-18.04),Vector3(40,9.82,-18)],
		[Vector3(25,9.51,-14.53),Vector3(27,8.92,-14.53)],
		[v+Vector3(12.36,4.76,2.52),v+Vector3(14.75,4.25,2)],
		[v+Vector3(2.78,4.76,11.06),v+Vector3(2.48,4.29,6.7)],
		[v+Vector3(6.51,4.75,11.6),v+Vector3(6.46,4.44,6.2)],
		[Vector3(-91,1.63,69),Vector3(-91,7,92)],
		[a.base+Vector3(0,sy+1.58,-2.46),a.base+Vector3(3,sy+1.29,6)]]
	for kind in ["grocery","pharmacy","showroom","bakery","parts"]:
		for item in street.shop_log:
			if item[0]==kind:
				views.append([item[1]*Vector3(0,1.68,-1.22),item[1]*Vector3(0,1.19,-10)])
				break
	var first=street.house_log[0]
	var sx:float=first[1]
	var side:float=first[3]
	var sz:float=first[2]
	views.append([Vector3(sx+side*1.56,2.8,sz-1.1),Vector3(sx+side*0.28,2.55,sz-0.93)])
	views.append([Vector3(119,9.66,-14.79),Vector3(124,9.49,-17.8)])
	for i in views.size():
		var shot=views[i]
		var d:Vector3=shot[1]-shot[0]
		p.global_position=shot[0]-Vector3.UP*1.6
		p.rotation.y=atan2(-d.x,-d.z)
		p._set_pitch(atan2(d.y,Vector2(d.x,d.z).length()))
		for k in 18: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if path!="": get_viewport().get_texture().get_image().save_jpg(path+"/city%d.jpg"%i,0.92)
	print("CHECK city shots ",views.size())
	if "--verify-city" in OS.get_cmdline_user_args():
		await _verify_city(p,street,get_node("Ballistics"))
	else: get_tree().quit()
func _homecheck(p,street):
	var house=street.villa
	while not street.district.pending.is_empty(): street.district.load_nearest(p.global_position)
	var hinges:=[]
	for j in range(6,12):
		hinges.append(house.doors[j].global_transform)
		house.doors[j].open_away_from(house.global_position+Vector3(6.5,3.2,8.0),false)
	for t in 64: await get_tree().physics_frame
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=p.body_shape.shape
	q.collision_mask=1
	q.exclude=[p.get_rid()]
	var space:=get_world_3d().direct_space_state
	for j in range(6,12):
		var door=house.doors[j]
		var clear:=true
		for k in range(-5,6):
			q.transform.origin=hinges[j-6]*Vector3(door.width/2,0.92,k*0.11)
			var hits:=space.intersect_shape(q,1)
			if not hits.is_empty():
				if clear: print("overlap ",k," ",hits[0].collider.get_path()," at ",hits[0].collider.global_position-house.global_position)
				clear=false
		print("door ",j," pass ",clear)
	var switches:=get_tree().get_nodes_in_group("lamp_buttons")
	var failed:=0
	for sw in switches:
		var eye:Vector3=sw.stance+Vector3.UP*p.eye_height
		q.transform.origin=sw.stance+Vector3.UP*(p.standing_height/2+0.03)
		var ray:=PhysicsRayQueryParameters3D.create(eye,sw.global_position,1,[p.get_rid()])
		if eye.distance_to(sw.global_position)>2.3 or space.intersect_ray(ray).get("collider")!=sw or not space.intersect_shape(q,1).is_empty():
			failed+=1
			if failed<4: print("blocked ",sw.global_position)
		var before:bool=sw.lamp.get_meta("off",false)
		sw.interact(p)
		if sw.lamp.get_meta("off")==before: failed+=1
		sw.interact(p)
	print("switch ray ",switches.size()," blocked ",failed)
	const Edge=preload("res://scripts/world/perimeter.gd")
	var names:={}
	for e in street.map_shapes:
		if e[1] not in ["building","station","tower","home"]:continue
		if e[2]=="" or e[3]=="" or names.has(e[2]):print("duplicate ",e)
		names[e[2]]=true
		var rect:Rect2=e[0]
		for corner in [rect.position,rect.end,Vector2(rect.position.x,rect.end.y),Vector2(rect.end.x,rect.position.y)]:
			if not Edge.contains(corner):print("outside ",e);break
	print("names ",names.size())
	for i in Edge.POINTS.size():
		var a:Vector2=Edge.POINTS[i-1]
		var b:Vector2=Edge.POINTS[i]
		var n:Vector2=(b-a).orthogonal().normalized()
		for j in 11:
			var pt:=a.lerp(b,j/11.0)
			var m:=Vector3(pt.x,1,pt.y)
			var normal:=Vector3(n.x,0,n.y)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(m-normal,m+normal,1)): print("gap ",pt)
	q.shape=BoxShape3D.new()
	q.shape.size=Vector3(5.7,1.77,2.08)
	var routes:=[[Vector2(35,19.1),Vector2(90,19.1)],[Vector2(90,19.1),Vector2(90,-20)],[Vector2(-145,-20),Vector2(395,-20)],[Vector2(0,95),Vector2(0,-342)]]
	for x in [171,243,315]:routes.append([Vector2(x,90),Vector2(x,-200)])
	for z in [-230,-293]:routes.append([Vector2(-145,z),Vector2(145,z)])
	for side in [-1,1]:
		for x in [33,62,117]:routes.append([Vector2(x*side,-52),Vector2(x*side,-220)])
	for e in street.map_shapes:
		if e[1]!="road":continue
		var rect:Rect2=e[0]
		var d:=Vector2.RIGHT if rect.size.x>rect.size.y else Vector2.DOWN
		var delta:=d*(rect.size.dot(d)*0.5-3)
		routes.append([rect.get_center()-delta,rect.get_center()+delta])
	var turns:=0
	for sign_x in [1,-1]:
		for k in 46:
			var angle:=k*PI/90
			var bend:=Vector2(90+sign_x*7,-13)-Vector2(sign_x*cos(angle),sin(angle))*7
			q.transform=Transform3D(Basis(Vector3.UP,PI/2-sign_x*angle),Vector3(bend.x,1.04,bend.y))
			var contact:=space.intersect_shape(q,1)
			if contact:
				if turns%5==0: print("bend ",bend," ",contact[0].collider.global_position)
				turns+=1
	for k in 46:
		var turn:=Vector2(83,12.1)+Vector2(sin(k*PI/90),cos(k*PI/90))*7
		q.transform=Transform3D(Basis(Vector3.UP,k*PI/90),Vector3(turn.x,1.04,turn.y))
		var contact:=space.intersect_shape(q,1)
		if contact:
			if turns%5==0: print("bend ",turn," ",contact[0].collider.global_position)
			turns+=1
	print("tested turns blocked ",turns)
	for route in routes:
		var v:Vector2=route[1]-route[0]
		var hits:=0
		for j in ceili(v.length()*2):
			var point:Vector2=route[0]+v.normalized()*j*0.5
			q.transform=Transform3D(Basis(Vector3.UP,-v.angle()),Vector3(point.x,1.04,point.y))
			var result:=space.intersect_shape(q,1)
			if result.size():
				if hits==0: print("obstacle ",point," ",result[0].collider.global_position," ",result[0].collider.get_path())
				hits+=1
		if hits:print("route ",route," collisions ",hits)
	print("tested ",routes.size())
	_room_test(p,street)
	get_tree().quit()


func _inventory_check(player,street,ui,gpu:bool) -> void:
	var loot=ui.loot_world
	var setup_ok:bool=loot.item_count>500
	print("INVENTORY stock ",loot.item_count," populated ",setup_ok)
	var fixture:=preload("res://scripts/world/products.gd").make("water",0)
	fixture.set_meta("loot_item",preload("res://scripts/world/item_catalog.gd").product("water",0))
	add_child(fixture)
	player.global_position=Vector3(0,0.12,102)
	player.rotation.y=0
	player._set_pitch(0)
	await get_tree().physics_frame
	var eye:Vector3=player.camera.global_position
	fixture.global_position=eye+Vector3(0,-.1,-1.1)
	loot.collect(self)
	var wall:=StaticBody3D.new()
	var cover:=CollisionShape3D.new()
	cover.shape=BoxShape3D.new()
	cover.shape.size=Vector3(.6,.8,.09)
	wall.add_child(cover)
	add_child(wall)
	wall.global_position=eye+Vector3(0,0,-.52)
	for i in 2:await get_tree().physics_frame
	print("INVENTORY occlusion ",loot.aim(player).is_empty())
	wall.queue_free()
	for i in 2:await get_tree().physics_frame
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_E
	event.pressed=true
	print("INVENTORY aim ",not loot.aim(player).is_empty()," mapped ",event.is_action_pressed("interact"))
	player._unhandled_input(event)
	for i in 6:await get_tree().process_frame
	print("INVENTORY E pickup ",ui.bag.items.size()==1," reach ",ui.weapon.watch.reach_t>=0)
	if ui.bag.items.is_empty():get_tree().quit(1);return
	var item:Dictionary=ui.bag.items[0]
	var grid=preload("res://scripts/world/item_grid.gd").new()
	grid.unlimited=true
	for i in 28:
		var extra:=preload("res://scripts/world/item_catalog.gd").extra("diesel")
		if not grid.add(extra):print("INVENTORY expansion FAILED")
	print("INVENTORY expand ",grid.rows()," items ",grid.items.size())
	var tool:=preload("res://scripts/world/item_catalog.gd").extra("diesel")
	for records in loot.buckets.values():
		for record in records:
			if record.item.label==tool.label:
				tool.parts=record.item.parts
				break
		if not tool.parts.is_empty():break
	var added:bool=ui.bag.add(tool)
	ui.selected=tool
	ui.selected_grid=ui.bag
	ui._rotate_item()
	print("INVENTORY rotate ",added and tool.turned)
	var sfx=preload("res://scripts/audio/sfx.gd")
	print("INVENTORY audio ",sfx.get_stream("backpack_open").get_length()," / ",sfx.get_stream("key_turn").get_length()," / ",sfx.get_stream("door_close").get_length())
	var chest=street.villa.find_children("*","StaticBody3D",true,false).filter(func(n):return n.get_script()==preload("res://scripts/world/loot_storage.gd"))[0]
	var stashed:bool=chest.storage.add(item,ui.bag)
	var removed:bool=ui.bag.add(item,chest.storage)
	print("INVENTORY transfer ",stashed and removed and chest.storage.items.is_empty()," chest ",chest.title)
	player.global_position=chest.global_position+Vector3(-1.15,-.001,0)
	var drop:RigidBody3D=loot.drop(item,player)
	var returned_to_world:bool=ui.bag.remove(item)
	var start_y:=drop.global_position.y
	for i in 80:await get_tree().physics_frame
	print("INVENTORY drop ",returned_to_world and drop.global_position.y<start_y-.35," velocity ",drop.linear_velocity.length()," pickable ",drop.has_meta("loot_item"))
	print("INVENTORY repeat pickup ",loot.take({"item":item,"body":drop},ui.bag))
	player.global_position=chest.global_position+Vector3(-1.2,.04,0)
	player.rotation.y=-PI*.5
	player._set_pitch(-.72)
	for i in 2:await get_tree().physics_frame
	player._update_focus()
	player._unhandled_input(event)
	for i in 40:await get_tree().process_frame
	print("INVENTORY chest interaction ",ui.visible and ui.chest==chest," mouse ",Input.mouse_mode)
	if ui.visible:ui.close(true)
	if gpu:
		player.global_position=street.villa.to_global(Vector3(9.3,3.2,4.28))
		player.rotation.y=PI*.5
		var water=preload("res://scripts/world/item_catalog.gd").product("water",0)
		var beans=preload("res://scripts/world/item_catalog.gd").product("soup",31)
		ui.bag.add(water)
		ui.bag.add(beans)
		chest.storage.add(preload("res://scripts/world/item_catalog.gd").product("med",51))
		ui.open()
		ui.selected=tool
		ui.selected_grid=ui.bag
		ui.surface.queue_redraw()
		for i in 25:await get_tree().process_frame
		await _fieldshot(70)
		ui.close(true)
		ui.open(chest)
		for i in 15:await get_tree().process_frame
		await _fieldshot(71)
		ui.close(true)
		player.loot_reach()
		while ui.weapon.watch.reach_t<.22 and ui.weapon.watch.reach_t>=0.0:await get_tree().process_frame
		await _fieldshot(72)
		while ui.weapon.watch.reach_t>=0.0:await get_tree().process_frame
		ui.weapon.select(1)
		for i in 24:await get_tree().process_frame
		player.loot_reach()
		while ui.weapon.watch.reach_t<.22 and ui.weapon.watch.reach_t>=0.0:await get_tree().process_frame
		await _fieldshot(73)
	get_tree().quit()


## 滑铲：滑完是否站起；滑铲跳是否保速 / 加速
func _slide_check(p,w=null) -> void:
	p.global_position=Vector3(0,0.06,-20)
	p.rotation.y=-PI*0.5   # 沿 Lake St 往东跑
	p._set_pitch(0)
	for i in 20:await get_tree().physics_frame
	var hs:=func()->float:return Vector2(p.velocity.x,p.velocity.z).length()
	for round in 2:
		Input.action_press("move_forward")
		Input.action_press("sprint")
		for i in 90:await get_tree().physics_frame
		var run:float=hs.call()
		Input.action_press("crouch")
		await get_tree().physics_frame
		Input.action_release("crouch")
		var peak:=0.0
		for i in 15:
			await get_tree().physics_frame
			peak=maxf(peak,hs.call())
		print("SLIDECHECK sliding? ",p.is_sliding," peak ",snappedf(peak,.1))
		var slide:float=hs.call()
		if round==0:
			Input.action_release("sprint")
			for i in 90:await get_tree().physics_frame
			print("SLIDECHECK slide only  run ",snappedf(run,.1)," slide ",snappedf(slide,.1)," sliding ",p.is_sliding," crouched after ",p.is_crouching)
		else:
			Input.action_press("jump")
			await get_tree().physics_frame
			Input.action_release("jump")
			var top:=0.0
			var low:=99.0
			for i in 40:
				await get_tree().physics_frame
				top=maxf(top,hs.call())
				if not p.is_on_floor():low=minf(low,hs.call())
			print("SLIDECHECK slide jump  run ",snappedf(run,.1)," slide ",snappedf(slide,.1)," air max ",snappedf(top,.1)," air min ",snappedf(low,.1)," crouched ",p.is_crouching)
		Input.action_release("move_forward")
		Input.action_release("sprint")
		for i in 60:await get_tree().physics_frame
	if OS.get_environment("SHOT_DIR")!="":
		if w:
			w.select(0)
			for i in 30:await get_tree().process_frame
			await _fieldshot_named("hud_hand")
			w.select(1)
			for i in 60:await get_tree().process_frame
			await _fieldshot_named("hud_gun")
		else:print("SLIDECHECK no weapon node")
	get_tree().quit()

## 吃喝动画截图：瓶盖拿在手里 / 拧回去，薯片撕袋 / 伸手拿 / 攥扁，苹果咬，背包余量条，蹲下按空格起身
func _eat_check(player,ui) -> void:
	var p:CharacterBody3D=player
	var w=ui.weapon
	var cat=preload("res://scripts/world/item_catalog.gd")
	p.global_position=Vector3(0,0.06,32)
	p.rotation.y=0
	p._set_pitch(0)
	for i in 20:await get_tree().physics_frame
	Input.action_press("crouch")
	for i in 2:await get_tree().physics_frame
	Input.action_release("crouch")
	for i in 30:await get_tree().physics_frame
	var was:bool=p.is_crouching
	Input.action_press("jump")
	for i in 2:await get_tree().physics_frame
	Input.action_release("jump")
	for i in 40:await get_tree().physics_frame
	var sfx=preload("res://scripts/audio/sfx.gd")
	for cue in ["bottle_open","bottle_drink","bottle_close","can_open","can_drink"]:
		print("EATCHECK sound ",cue," ",snappedf(sfx.get_stream(cue).get_length(),.01),"s")
	print("EATCHECK crouch ",was," space stands ",not p.is_crouching," floor ",p.is_on_floor())
	var water:Dictionary=cat.product("water",0)
	ui.bag.add(water)
	w.drink.start(water,ui.bag)
	for at in [[.75,"cap_off"],[1.5,"cap_hand_drink"],[2.05,"cap_return"],[2.42,"cap_screw"]]:
		while w.drink.active and w.drink.time<at[0]:await get_tree().process_frame
		await _fieldshot_named("eat_"+at[1])
	while w.drink.active:await get_tree().process_frame
	print("EATCHECK water left ",water.ml," of ",water.ml_max)
	ui.open()
	ui.selected=water
	ui.selected_grid=ui.bag
	for i in 20:await get_tree().process_frame
	await _fieldshot_named("eat_bar")
	ui.close()
	for i in 20:await get_tree().process_frame
	var chips:Dictionary=cat.product("bag",12)
	ui.bag.add(chips)
	var full:float=p.satiety
	p.satiety=.2
	w.eat.start(chips,ui.bag)
	for at in [[.7,"chips_tear"],[1.05,"chips_toss"],[1.25,"chips_reach"],[1.55,"chips_mouth"],[3.0,"chips_crumple"]]:
		while w.eat.active and w.eat.time<at[0]:await get_tree().process_frame
		await _fieldshot_named("eat_"+at[1])
	while w.eat.active:await get_tree().process_frame
	print("EATCHECK chips gone ",not ui.bag.contains(chips)," satiety ",p.satiety," unlocked ",not p.drinking)
	# 其他整件食物（面包、三明治、奶酪）：咬三口吃完
	var bread:Dictionary=cat.extra("sandwich")
	# 测试替身：上下两片面包夹一层火腿生菜
	var slice:=BoxMesh.new()
	slice.size=Vector3(.11,.014,.1)
	var fill:=BoxMesh.new()
	fill.size=Vector3(.105,.012,.095)
	var crust:=StandardMaterial3D.new()
	crust.albedo_color=Color("d9b27a")
	var ham:=StandardMaterial3D.new()
	ham.albedo_color=Color("d98a8a")
	bread.parts=[[slice,crust,Transform3D(Basis.IDENTITY,Vector3(0,.007,0))],[fill,ham,Transform3D(Basis.IDENTITY,Vector3(0,.02,0))],[slice,crust,Transform3D(Basis.IDENTITY,Vector3(0,.033,0))]]
	ui.bag.add(bread)
	w.eat.start(bread,ui.bag)
	for at in [[.3,"bread_hold"],[1.05,"bread_bite1"],[1.6,"bread_bite1b"],[1.85,"bread_bite2"],[2.6,"bread_bite3"]]:
		while w.eat.active and w.eat.time<at[0]:await get_tree().process_frame
		await _fieldshot_named("eat_"+at[1])
	while w.eat.active:await get_tree().process_frame
	print("EATCHECK bread gone ",not ui.bag.contains(bread)," full ",full)
	get_tree().quit()

func _drink_check(player,street,ui,gpu:bool) -> void:
	var p:CharacterBody3D=player
	var w=ui.weapon
	var cat=preload("res://scripts/world/item_catalog.gd")
	p.global_position=Vector3(0,0.06,32)
	p.rotation.y=0
	p._set_pitch(0)
	for i in 12:await get_tree().physics_frame
	Input.action_press("crouch")
	for i in 2:await get_tree().physics_frame
	Input.action_release("crouch")
	for i in 24:await get_tree().physics_frame
	print("DRINKCHECK crouch latch ",p.is_crouching)
	var roof:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(1,.2,1)
	shape.shape=box
	roof.add_child(shape)
	add_child(roof)
	roof.global_position=p.global_position+Vector3.UP*1.53
	for i in 2:await get_tree().physics_frame
	Input.action_press("crouch")
	for i in 2:await get_tree().physics_frame
	Input.action_release("crouch")
	print("DRINKCHECK headroom ",p.is_crouching)
	roof.queue_free()
	for i in 3:await get_tree().physics_frame
	Input.action_press("crouch")
	for i in 2:await get_tree().physics_frame
	Input.action_release("crouch")
	for i in 32:await get_tree().physics_frame
	print("DRINKCHECK stand ",not p.is_crouching)
	var water:Dictionary=cat.product("water",0)
	ui.bag.add(water)
	w.select(1)
	for i in 29:await get_tree().process_frame
	ui.open()
	var clock_before:=Clock.total
	for i in 18:await get_tree().process_frame
	print("DRINKCHECK live ",not get_tree().paused and Clock.total>clock_before)
	print("DRINKCHECK grid ",ui.bag.rows()," x ",ui.bag.WIDTH," right ",ui.pack_area.position.x," opened ",ui.surface.modulate.a>.95)
	if gpu:await _fieldshot(74)
	ui.selected=water
	ui.selected_grid=ui.bag
	ui._quick_action()
	for i in 17:await get_tree().process_frame
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var start:=p.global_position
	while w.drink.active and w.drink.time<.94:await get_tree().process_frame
	print("DRINKCHECK sprint ",p.is_sprinting," gun stowed ",not w.gun.visible," move ",p.global_position.distance_to(start))
	if gpu:await _fieldshot(75)
	while w.drink.active and w.drink.time<1.80:await get_tree().process_frame
	if gpu:await _fieldshot(76)
	while w.drink.active:await get_tree().process_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	for i in 22:await get_tree().process_frame
	print("DRINKCHECK consumed ",water.ml==250," hydrated ",player.hydration>.99," gun returned ",w.gun.visible," unlocked ",not player.drinking)
	w.select(0)
	var juice:Dictionary=cat.product("jug",35)
	ui.bag.add(juice)
	w.drink.start(juice,ui.bag)
	while w.drink.active and w.drink.time<.73:await get_tree().process_frame
	if gpu:await _fieldshot(77)
	while w.drink.active:await get_tree().process_frame
	print("DRINKCHECK juice ",juice.ml==3530)
	var can:Dictionary=cat.product("can",6)
	ui.bag.add(can)
	w.drink.start(can,ui.bag)
	while w.drink.active and w.drink.time<.91:await get_tree().process_frame
	if gpu:await _fieldshot(78)
	while w.drink.active:await get_tree().process_frame
	print("DRINKCHECK can ",can.opened and can.ml==105)
	print("DRINKCHECK audio ",preload("res://scripts/audio/sfx.gd").get_stream("drink_sip").get_length()," mouse ",Input.mouse_mode)
	get_tree().quit()
