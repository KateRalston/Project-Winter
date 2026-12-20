extends RefCounted
const Fonts = preload("res://scripts/world/fonts.gd")
const LOAD_LOG := false   # true = 打印加载各阶段耗时（"T ..."）
const Door := preload("res://scripts/world/door.gd")
var host
var kit
var entrances := []

func _init(street):
	host=street
	kit=street.sk

func box(p: Vector3,size: Vector3,key: String,solid:=true):
	return host._box(size,p,key,solid)

func entry(p: Vector3,yaw:=0.0):
	var door := Door.new()
	door.position=p+Vector3.UP*0.025
	door.rotation.y=yaw
	door.setup(1.16,2.16,host._mat("door"),host._mat("steel"),false)
	host.add_child(door)
	entrances.append(p+Vector3(0.58,0,0).rotated(Vector3.UP,yaw))

func garage(p: Vector3,side: int):
	# 巷侧开口，卷门半开。保留院侧后墙。
	box(p+Vector3.UP*0.01,Vector3(6,0.02,6.2),"concrete",false)
	for s in [-1,1]:
		box(p+Vector3(0,1.45,s*3.01),Vector3(6,2.9,0.18),"garage")
		box(p+Vector3(side*2.91,1.45,s*2.62),Vector3(0.18,2.9,0.66),"garage")
	box(p+Vector3(-side*2.91,1.45,0),Vector3(0.18,2.9,5.84),"garage")
	box(p+Vector3(side*2.91,2.57,0),Vector3(0.16,0.66,4.6),"garage_door")
	box(p+Vector3(0,2.9,0),Vector3(6.3,0.22,6.5),"snow")
	box(p+Vector3(0.55*side,2.61,0),Vector3(4.53,0.055,4.55),"steel",false)
	host._indoor_zone(p+Vector3.UP*1.4,Vector3(5.73,2.8,5.76),0)
	host._map_rect(p,6,6.2,"building","Garage","车库 · 停车")
	kit.workbench(p+Vector3(-side*2.35,0.02,0.75),side*PI/2,2.35,0.65)
	kit.crate(p+Vector3(-side*1.7,0.02,-1.85),0)
	kit.oil_drum(p+Vector3(side,0,-2.3),"drum_rust",false)

func depot(p: Vector3,style: int):
	style=posmod(style+int(p.x/13)+int(p.z/11),3)
	host._map_rect(p+Vector3(-4,0,-8.38),1.2,0.36,"entry")
	host._map_rect(p+Vector3(-1.46,0,5.18),0.18,6.1,"partition")
	host._map_rect(p+Vector3(-2.6,0,2.09),2.24,0.18,"partition")
	host._map_rect(p+Vector3(-5.4,0,2.09),0.74,0.18,"partition")
	var h := 5.6 if style%2 else 4.8
	host._map_rect(p,12,17,"building",["STORAGE","MAINTENANCE","REST AREA"][style]+" %02d"%entrances.size(),["仓库 · 物资存放","工坊 · 设备检修","休息站 · 临时休整"][style])
	host._indoor_zone(p+Vector3.UP*h/2,Vector3(11.58,h,16.6),0)
	box(p+Vector3.UP*0.012,Vector3(12,0.024,17),"concrete",false)
	box(p+Vector3.UP*(h-0.18),Vector3(12,0.14,17),"steel_dark",false)
	box(p+Vector3.UP*h,Vector3(12.4,0.26,17.4),"snow")
	box(p+Vector3(0,h/2,8.38),Vector3(12,h,0.24),"brick_2")
	for s in [-1,1]:
		var edge := p+Vector3(s*5.88,0,-8.26)
		host._holed_wall(edge,edge+Vector3(0,0,16.52),0,h,0.24,[[4,2.4,2.35,3.55],[12,2.4,2.35,3.55]],"brick_2")
		for z in [-4.26,3.74]:
			host._framed_window(p+Vector3(s*5.9,2.95,z),Vector3(s,0,0),2.4,1.2,"steel")
	var face := p-Vector3(0,0,8.38)
	host._holed_wall(face-Vector3.RIGHT*6,face+Vector3.RIGHT*6,0,h,0.24,[[2,1.2,0,2.21],[8,4.9,0,3.68]],"brick_2")
	entry(face-Vector3.RIGHT*4.58)
	var board := face+Vector3(-3.78,3.14,-0.185)
	box(board,Vector3(3.84,0.74,0.14),"sign_green" if style==2 else "steel_dark",false)
	var sign := Label3D.new()
	sign.font = Fonts.get_font("road")
	sign.position=board-Vector3(0,0,0.084)
	sign.rotation.y=PI
	sign.text=["STORAGE","MAINTENANCE","REST AREA"][style]+"  /  %02d"%entrances.size()
	sign.pixel_size=0.0042
	sign.font_size=54
	sign.outline_size=0
	host.add_child(sign)
	if style==0: host._map_rect(face+Vector3.RIGHT*2,4.9,0.35,"entry")
	var bottom := 2.53 if style%3==0 else 0.0
	box(face+Vector3(2,(3.68+bottom)/2,0),Vector3(4.9,3.68-bottom,0.12),"steel")
	for j in 15:
		if j*0.24+0.12>bottom:
			box(face+Vector3(2,0.12+j*0.24,-0.07),Vector3(4.92,0.028,0.05),"steel_dark",false)
	for z in [-6,-2,2,6]:
		box(p+Vector3(0,h-0.34,z),Vector3(11.68,0.34,0.18),"steel_dark",false)
		box(p+Vector3(0,h-0.548,z),Vector3(1.5,0.065,0.24),"window_warm" if z==-2 and style%3==0 else "trim_white",false)
	# 隔出的调度室，朝货道有观察窗。
	host._holed_wall(p+Vector3(-5.77,0,2.09),p+Vector3(-1.46,0,2.09),0,2.92,0.14,[[1.38,1.28,0,2.21],[3.16,1.5,1,2.18]],"house_wall_1")
	box(p+Vector3(-2.61,1.59,2.09),Vector3(1.49,1.17,0.045),"window_clear")
	box(p+Vector3(-1.46,1.46,5.18),Vector3(0.14,2.92,6.1),"house_wall_1")
	box(p+Vector3(-3.65,2.98,5.18),Vector3(4.4,0.13,6.24),"wood_dark")
	schedule(p,_depot_furniture.bind(p,style))

func _depot_furniture(p:Vector3,style:int):
	kit.desk(p+Vector3(-3.4,0.024,6.97),PI,1.82,0.8)
	kit.office_chair(p+Vector3(-3.45,0.024,6.01),0.2)
	kit.filing_cabinet(p+Vector3(-5.25,0.024,4.4),PI/2,0.68,1.36,0.62)
	for j in 3:
		var at := p+Vector3(4.84,0.024,-4.3+4.6*j)
		if style%3==1:
			kit.workbench(at,-PI/2,2.7,0.81)
			kit.jerrycan(at-Vector3(0.98,0,0),0)
			kit.filing_cabinet(at-Vector3(0,0,1.79),-PI/2,0.68,1.52,0.61)
		else:
			kit.pallet(at,0)
			kit.crate(at+Vector3.UP*0.14,0)
			kit.crate(at+Vector3.UP*0.65,0.07)
	if style%3==2:
		for bed_z in [-4.3,-0.5]:
			kit.bed(p+Vector3(-0.73,0.024,bed_z),PI/2,1.07,2.0,"pillow")
			kit.nightstand(p+Vector3(-1.48,0.024,bed_z+0.9),PI/2)
		kit.sofa(p+Vector3(1.11,0.024,7.45),PI,2.4,"fabric_green")
		kit.coffee_table(p+Vector3(1.05,0.024,6.14),0,1.4,0.81)
	else:
		kit.bookshelf(p+Vector3(1.72,0.024,7.9),PI,2.78,2.18,0.55,"steel",style+5)
	for z in [-5,-2]:
		kit.oil_drum(p+Vector3(-5.21,0,z),"drum_rust",false)

func repair(p: Vector3):
	# 沿街卷门后是通高工位，后部夹层是办公室。
	box(p+Vector3(0,0.015,4.5),Vector3(35,0.03,9),"concrete",false)
	for s in [-1,1]:
		box(p+Vector3(s*17.37,4.1,4.5),Vector3(0.26,8.2,9),"brick_2")
	box(p+Vector3(0,4.1,8.87),Vector3(34.6,8.2,0.26),"brick_2")
	box(p+Vector3(0,6.44,0.12),Vector3(35,3.62,0.24),"brick_2")
	for j in 7:
		box(p+Vector3(-17.4+j*5.8,2.32,0.12),Vector3(1.16,4.64,0.24),"brick_2")
	for j in 6:
		var x := -14.5+j*5.8
		if j in [1,3]: host._map_rect(p+Vector3.RIGHT*x,4.64,0.4,"entry")
		if j in [2,3]:
			box(p+Vector3(x,4.84,2.69),Vector3(5.8,0.19,5.14),"concrete")
			box(p+Vector3(x,4.84,8.04),Vector3(5.8,0.19,1.68),"concrete")
		else:
			box(p+Vector3(x,4.84,4.5),Vector3(5.8,0.19,8.76),"concrete")
		kit.workbench(p+Vector3(x,0.03,8.2),PI,2.8,0.74)
		if j not in [1,2,3]: kit.crate(p+Vector3(x+1.97,0.03,6.9),0)
		kit.desk(p+Vector3(x,4.935,1.9),0,1.86,0.7)
		kit.office_chair(p+Vector3(x,4.935,2.92),PI)
		if j>0:
			box(p+Vector3(x-2.9,6.53,2.1),Vector3(0.12,3.2,3.92),"house_wall_2")
		kit.filing_cabinet(p+Vector3(x+1.99,4.935,1.9),0,0.67,1.42,0.65)
	host._indoor_zone(p+Vector3(0,4,4.5),Vector3(34.56,8,8.6),0)
	host._stair_run(p+Vector3(-5.8,0.03,6.23),p+Vector3(5.8,4.935,6.23),1.91)
	for z in [5.25,7.21]:
		kit.begin(p,0)
		kit.guard(kit._root,Vector3(-5.8,4.94,z),Vector3(5.8,4.94,z))
		kit.part(Vector3(11.6,0.06,0.06),Vector3(0,5.92,z),"steel")
		for j in 10:
			kit.part(Vector3(0.055,1,0.055),Vector3(-5.8+1.28*j,5.43,z),"steel")

var offices := []
var templates := {}
func tower(x: float,z: float,floors: int):
	var office:=preload("res://scripts/world/office.gd").new()
	offices.append(office)
	office.build(host,Vector3(x,0,z),floors,offices.size(),templates)

var pending: Array=[]
func schedule(at:Vector3,task:Callable):
	if at.distance_squared_to(Vector3(13,0,25))<55*55 or "--rooms" in OS.get_cmdline_user_args() or "--scan" in OS.get_cmdline_user_args():
		task.call()
	else:
		pending.append([at,task])

func load_nearest(at:Vector3):
	var best:=INF
	var index:=0
	for i in pending.size():
		var d:=at.distance_squared_to(pending[i][0])
		if d<best:
			index=i
			best=d
	var job: Array=pending.pop_at(index)
	# 直接建在还没进场景树的 group 下，建完一次性挂上去（比事后逐个 reparent 快得多）
	var group:=Node3D.new()
	var first:int=host.get_child_count()
	var t0:=Time.get_ticks_usec()
	host._into=group
	host.sk.host=group
	job[1].call()
	host._into=null
	host.sk.host=host
	var t1:=Time.get_ticks_usec()
	var extra:=[]
	for j in range(first,host.get_child_count()): extra.append(host.get_child(j))
	for j in range(extra.size()-1,-1,-1):
		host.remove_child(extra[j])
	for n in extra: group.add_child(n)
	host.add_child(group)
	var loot_world:Node=host.get_node_or_null("LootWorld")
	if loot_world:loot_world.collect(group)
	var t2:=Time.get_ticks_usec()
	preload("res://scripts/world/glass.gd").register(group)
	preload("res://scripts/world/static_batches.gd").build(group, true, false, 1, false)
	if OS.get_environment("STREAM_DEBUG")!="":
		print("job build ",(t1-t0)/1000.0," reparent ",(t2-t1)/1000.0," batch ",(Time.get_ticks_usec()-t2)/1000.0," nodes ",group.get_child_count())

var lights: Array[SpotLight3D]=[]
func gust_changed(value:float):
	for office in offices:
		office.skin.set_shader_parameter("gust",value)

## 加载画面里调用：把所有写字楼的立面、大堂、楼层模板和剩下的室内一次建完。
## 每做完一小块就 yield 回去让进度条刷新。
func prebuild(screen) -> void:
	var t:=Time.get_ticks_msec()
	var t0:=t
	var total:=offices.size()+pending.size()
	var done:=0
	for office in offices:
		while true:
			var st:int=office._stage
			var u:=Time.get_ticks_usec()
			var fin:bool=office.prebuild_step()
			if OS.get_environment("STREAM_DEBUG")!="": print("stage ",office.number," ",st," ",(Time.get_ticks_usec()-u)/1000)
			if fin: break
			if Time.get_ticks_msec()-t>120:
				screen.set_progress(0.45+0.3*done/float(total),"建造写字楼  %d / %d"%[done+1,offices.size()])
				await screen.show_frame()
				t=Time.get_ticks_msec()
		done+=1
	if LOAD_LOG: print("T towers ",Time.get_ticks_msec()-t0," templates ",templates.size())
	var start:Vector3=host.player_spawn.origin
	while not pending.is_empty():
		load_nearest(start)
		done+=1
		if Time.get_ticks_msec()-t>120:
			screen.set_progress(0.45+0.5*done/float(total),"布置室内  %d / %d"%[done-offices.size(),total-offices.size()])
			await screen.show_frame()
			t=Time.get_ticks_msec()

var next_stream_ms := 0

func _stream_chunk(at: Vector3, player, weapon) -> bool:
	var now := Time.get_ticks_msec()
	if now < next_stream_ms:
		return false
	var office_target
	var office_distance := INF
	for office in offices:
		if office.ready:
			continue
		var offset: Vector3 = office.base - at
		var distance := Vector2(offset.x, offset.z).length_squared()
		if distance < office_distance:
			office_distance = distance
			office_target = office
	var job_distance := INF
	for job in pending:
		var offset: Vector3 = job[0] - at
		job_distance = minf(job_distance, Vector2(offset.x, offset.z).length_squared())
	if office_target == null and pending.is_empty():
		return false
	if office_target != null and office_distance < job_distance:
		office_target.stream_shell_step(player, weapon)
		if OS.get_environment("STREAM_DEBUG") != "":
			print("stream office ", office_target.number, " stage ", office_target._stage - 1, " ms ", Time.get_ticks_msec() - now)
	else:
		load_nearest(Vector3(at.x, 0, at.z))
	# 让渲染在两次生成之间有足够时间消化新网格和着色器。
	var close := minf(office_distance, job_distance) < 50.0 * 50.0
	next_stream_ms = Time.get_ticks_msec() + (185 if close else 320)
	return true

func stream(player,weapon):
	var near=null
	var best:=24.0
	var at:Vector3=player.global_position
	var budget := not _stream_chunk(at, player, weapon)
	for office in offices:
		var before:int=office.floors.size()
		office.update(at,budget)
		if before!=office.floors.size(): budget=false
		var d:=Vector2(at.x-office.base.x,at.z-office.base.z).length()
		if office.ready and d<best:
			near=office
			best=d
	if near and at.y>near.stops[1]-2.2:
		if lights.is_empty():
			for s in [-1,1]:
				for z in [0,1,2,3]:
					var lamp:=SpotLight3D.new()
					lamp.rotation.x=-PI/2
					lamp.light_color=Color("ffe4be")
					lamp.light_energy=4.2
					lamp.spot_angle=67
					lamp.spot_range=4.8
					lamp.set_meta("slot",Vector2(s,z))
					host.add_child(lamp)
					lights.append(lamp)
		var h:float=near.stops[near.lift.level(at.y)]
		var size:Vector2=near.SIZES[near.tier(near.lift.level(at.y))]
		var a:=size.x/2
		var b:=size.y/2
		for lamp in lights:
			var slot:Vector2=lamp.get_meta("slot")
			# 电梯厅、两侧走廊、前半区、靠窗一排
			var offset:Vector3=[Vector3(4.6,3.03,-1.6),Vector3(a-2.6,3.03,-7.8),Vector3(5.2,3.03,b*0.4),Vector3(a-3.2,3.03,b-2.6)][int(slot.y)]
			offset.x*=slot.x
			lamp.position=near.base+offset+Vector3.UP*h
			lamp.show()
	else:
		for lamp in lights: lamp.hide()

func road(x: float,z: float,w: float,d: float):
	box(Vector3(x,0.01,z),Vector3(w,0.02,d),"road_ice",false)

func build():
	_east()
	# 从站口沿 Laramie 向北 226 米，保留低层过渡街区。
	road(0,-195.5,10,279)
	for z in [-230,-293]:
		for side in [-1,1]: road(side*79.5,z,149,12)
	for side in [-1,1]:
		for segment in [[-76,-222],[-238,-285],[-301,-335]]:
			box(Vector3(side*6.5,0.03,(segment[0]+segment[1])/2.0),Vector3(3,0.06,segment[0]-segment[1]),"sidewalk",false)
		for z in [-230,-293]:
			for offset in [-7.55,7.55]:
				box(Vector3(side*80,0.03,z+offset),Vector3(144,0.06,3.1),"sidewalk",false)
		for i in 9:
			var z := -65-i*18
			if i%3==1:
				depot(Vector3(side*20,0,z),i+side+1)
			else:
				host._bungalow(side*13.0,z,side,false)
				box(Vector3(side*9.04,0.016,z-1.85),Vector3(2.12,0.032,1.29),"sidewalk",false)
			host._bare_tree(Vector3(side*9.1,0,z-5.6))
			if i%2==0: host._car(Vector3(side*3.44,0,z-3),PI if side<0 else 0)
			host._street_lamp(Vector3(side*5.45,0,z+5),side)
		for i in 6:
			depot(Vector3(side*46,0,-68-26*i),i)
		for i in 3:
			host._bungalow(side*15.5,81+11*i,side,false)
		for i in 4:
			# 底盘 32×38 米，楼与楼之间留 3 米的小巷；第一排正对 -230 那条路，第二排正对 -293
			var x: float=side*(27+35*i)
			tower(x,-261.5-i%2*1.0,[24,37,19,32,28,17,39,25][i+(4 if side>0 else 0)])
			tower(x,-323.5+(i%3-1)*0.8,[41,21,36,27,33,45,23,30][i+(4 if side>0 else 0)])
			for z in [-230,-293]:
				host._street_lamp(Vector3(x+side*4,0,z+7.6),side)
				host._car(Vector3(x-side*8,0,z+3.9),PI/2+0.12*side)
				kit.hydrant(Vector3(x+6,0,z-7.4),0)
				if i%2==0: kit.bus_shelter(Vector3(x-side*6,0,z+7.8),PI)
		for z in [-235,-287,-299]:
			kit.traffic_light(Vector3(7*side,0,z),side*PI/2)
		for z in [-250,-270,-315]:
			host._bare_tree(Vector3(side*7.4,0,z))
		host._storefront(Vector3(side*137,0,-10.5),17,7.8,"MARKET" if side<0 else "LAUNDROMAT",-1)
		for z in [17,44,71,95]:
			depot(Vector3(side*137,0,z),int(z)%3)
	road(0,91,10,38)
	road(90,91,9,38)
	for i in 3:
		for side in [-1,1]: host._bungalow(90+side*11.5,80+11*i,side,false)


	_yards()
	_town_hall()
	_fill_east()
	_laramie_signs()


## 东区（Laramie 到 Cicero 之间）的空档：按 Austin 区的实景补成“平房和空地交错”的街块。
## Austin 的平房街块很密，但几十年下来拆掉了不少房子，留下很多市政空地（铁丝网、野树、被人偷倒的垃圾）。
## 路口补上芝加哥绿底白字路牌。街名是真实的 Austin 街道，按真实的东西 / 南北顺序排，但距离被压缩过。
## 用独立的随机数，并在结束时恢复 host._rng，不打乱之后生成的东西。
func _fill_east():
	var saved: int = host._rng.state
	var rng := RandomNumberGenerator.new()
	rng.seed = 4800
	var lots := [-55.0, -79.0, -123.0, -145.0, -158.0, -171.0, -184.0]
	var names := {171: "N LEAMINGTON AVE", 243: "N LAMON AVE", 315: "N KILPATRICK AVE"}
	var cross := {-200: "W SUPERIOR ST", -135: "W HURON ST", -69: "W OHIO ST", -20: "W LAKE ST", 89: "W WASHINGTON BLVD"}
	var k := 0
	for x in [171, 243, 315]:
		for side in [-1, 1]:
			for i in lots.size():
				var z: float = lots[i]
				if (i + k) % 7 in [0, 3, 5]:
					_vacant_lot(float(x), z, side, rng)
				else:
					host._bungalow(x + side * 11.5, z, side, false)
					if (i + k) % 3 == 1:
						host._car(Vector3(x + 3.1 * side, 0, z + 2.0), 0.04 * side)
			k += 1
		for z in cross:
			var at := Vector3(x + 5.9, 0, -26.6) if z == -20 else Vector3(x + 5.9, 0, z + 5.0)
			kit.street_sign(at, cross[z], names[x])
	host._rng.state = saved


## 一块市政空地：一半围着铁丝网（门口那段早被剪开），里面长着野树、风堆的雪、被人偷倒的旧轮胎和床垫，
## 网上挂着 NO DUMPING 的牌子
func _vacant_lot(street_x: float, z: float, side: int, rng: RandomNumberGenerator):
	var fx := street_x + side * 8.0
	var back := fx + side * 14.0
	if rng.randf() < 0.65:
		var gap := rng.randf_range(-2.5, 2.5)
		host._chainlink(fx, z - 5.5, z + gap - 0.7)
		host._chainlink(fx, z + gap + 0.7, z + 5.5)
		for s in [-1.0, 1.0]:
			_fence_x(minf(fx, back), maxf(fx, back), z + s * 5.5)
	for t in rng.randi_range(1, 2):
		host._bare_tree(Vector3(lerpf(fx, back, rng.randf_range(0.4, 0.9)), 0, z + rng.randf_range(-4.0, 4.0)))
	host._snow_bank(Vector3(lerpf(fx, back, rng.randf_range(0.4, 0.7)), 0, z + rng.randf_range(-3.0, 3.0)), rng.randf_range(3.0, 6.0), rng.randf_range(0.4, 0.8), rng.randf() < 0.5)
	if rng.randf() < 0.6:
		# 一摞旧轮胎，最上面一个滚到一边
		kit.begin(Vector3(lerpf(fx, back, 0.3), 0, z + rng.randf_range(-3.5, 3.5)), rng.randf() * TAU)
		var n := rng.randi_range(2, 4)
		for t in n:
			kit.cyl(0.33, 0.33, 0.2, Vector3(rng.randf_range(-0.04, 0.04), 0.1 + t * 0.2, 0), "tire", 18)
		kit.cyl(0.33, 0.33, 0.2, Vector3(0.75, 0.33, 0.2), "tire", 18, Vector3(PI * 0.5, 0, 0.3))
		kit.collide(Vector3(0.66, n * 0.2, 0.66), Vector3(0, n * 0.1, 0))
		kit.finish()
	if rng.randf() < 0.4:
		kit.begin(Vector3(lerpf(fx, back, rng.randf_range(0.3, 0.6)), 0, z + rng.randf_range(-3.0, 3.0)), rng.randf() * TAU)
		kit.lump(Vector3(1.9, 0.2, 1.4), Vector3(0, 0.1, 0), ["curtain_2", "curtain_0"][rng.randi_range(0, 1)], Vector3(0, 0, rng.randf_range(-0.08, 0.08)))
		kit.finish()
	# NO DUMPING：白底红字小铁牌，立在临街一角，朝街
	kit.begin(Vector3(fx - side * 0.3, 0, z + 4.7), -side * PI * 0.5)
	kit.cyl(0.03, 0.03, 2.2, Vector3(0, 1.1, -0.03), "steel", 6)
	kit.part(Vector3(0.46, 0.32, 0.015), Vector3(0, 1.95, 0), "barricade_white", 0.004)
	var lbl := Label3D.new()
	lbl.font = Fonts.get_font("road")
	lbl.text = "NO\nDUMPING"
	lbl.font_size = 64
	lbl.pixel_size = 0.0021
	lbl.outline_size = 0
	lbl.modulate = Color(0.7, 0.06, 0.05)
	lbl.position = Vector3(0, 1.95, 0.01)
	kit._root.add_child(lbl)
	kit.finish()


## 沿 x 方向的一段铁丝网（host._chainlink 只能沿 z）
func _fence_x(xa: float, xb: float, z: float):
	var length := xb - xa
	var xc := (xa + xb) * 0.5
	host._box(Vector3(length, 1.0, 0.02), Vector3(xc, 0.5, z), "chainlink", true)
	host._box(Vector3(length, 0.04, 0.04), Vector3(xc, 1.0, z), "steel", false)
	host._box(Vector3(length, 0.03, 0.05), Vector3(xc, 1.04, z), "snow", false)
	var n := int(length / 2.4) + 1
	for i in n + 1:
		var x := xa + length * float(i) / float(n)
		host._cylinder(0.025, 0.025, 1.05, Vector3(x, 0.52, z), "steel", Vector3.ZERO)
		host._box(Vector3(0.08, 0.05, 0.08), Vector3(x, 1.07, z), "snow", false)


## Laramie 北段两个路口的路牌，加上芝加哥主干道上真有的“雪天紧急路线”禁停牌
func _laramie_signs():
	kit.street_sign(Vector3(-6.6, 0, -222.6), "W CHICAGO AVE", "N LARAMIE AVE")
	kit.street_sign(Vector3(-6.6, 0, -284.6), "W IOWA ST", "N LARAMIE AVE")
	for at in [[Vector3(5.9, 0, -105), -PI * 0.5], [Vector3(-5.9, 0, -150), PI * 0.5], [Vector3(-5.9, 0, -14.2), PI * 0.5], [Vector3(200, 0, -26.8), 0.0], [Vector3(300, 0, -12.9), PI]]:
		kit.snow_route_sign(at[0], at[1])

func _tank(p: Vector3):
	kit.begin(p,0)
	for x in [-1.32,1.32]:
		for z in [-1.32,1.32]:
			var leg := Vector3(x,3.95,z)
			kit.part(Vector3(0.17,7.9,0.17),leg,"steel")
			kit.collide(Vector3(0.17,7.9,0.17),leg)
			for k in 3:
				kit.part(Vector3(0.081,3.71,0.081),Vector3(0,1.32+2.63*k,z),"steel_dark",0.005,Vector3(0,0,signf(x)*0.787))
	kit.cyl(2.31,2.31,0.28,Vector3(0,7.92,0),"steel",24)
	kit.cyl(2.08,2.08,4.72,Vector3(0,10.42,0),"wood_pole",32)
	for i in 6:
		kit.cyl(2.12,2.12,0.083,Vector3(0,8.2+i*0.87,0),"steel_dark",32)
	kit.cyl(0.12,2.32,1.63,Vector3(0,13.57,0),"snow",32)

func _yards():
	# 一条穿过仓储街区的后巷，两侧分别是维修车间、露天周转场和社区球场。
	for side in [-1,1]:
		road(62*side,-136,8,176)
		road(33*side,-136,4.8,176)
		road(117*side,-136,8,176)
		for z in [-86,-164,-216]:
			road(47.5*side,z+5 if z!=-216 else z,29,4.4)
			road(89.5*side,z,47,6.8)
			road(133.5*side,z,25,6.8)
		for x in [60,119]:
			for z in [-272,-315]:
				kit.newspaper_box(Vector3(side*(43.5 if x==60 else 113.5),0,z),0,"news_blue")
		var previous := []
		for i in 7:
			var post := Vector3(56.5*side,0,-50-i*26)
			var link: Array=kit.utility_pole(post,0,i%3==0)
			if not previous.is_empty():
				for k in 2: kit.line(previous[k],link[k],0.83,0.017,"plastic_black",10)
			previous=link
		for i in 5:
			var z := int([-64,-104,-143,-184,-201][i])
			if i!=4:
				depot(Vector3(side*136,0,z),i)
			if i==0 or i==3:
				depot(Vector3(side*80,0,z),i+1)
				_tank(Vector3(side*99,0,z))
			if i<4:
				host._car(Vector3(113.65*side,0,z-5),side*0.015)
				host._street_lamp(Vector3(side*67.4,0,z),side)
		# 有出入口的室外场地。
		for x in [72,106]:
			for z in [-112,-140]:
				kit.fence_panel(Vector3(side*x,0,z),PI/2,23,false)
		for z in [-100,-152]:
			kit.fence_panel(Vector3(side*89,0,z),0,34,false)
		var court := Vector3(side*89,0,-126)
		box(court+Vector3.UP*0.012,Vector3(24,0.024,33),"concrete",false)
		host._map_rect(court,24,33,"court")
		for s in [-1,1]:
			var foot := court+Vector3(0,0,s*15)
			box(foot+Vector3.UP*1.8,Vector3(0.15,3.6,0.15),"steel")
			box(foot+Vector3(0,3.36,-s*0.33),Vector3(1.89,1.14,0.085),"trim_white")
			box(foot+Vector3(0,3.39,-s*0.17),Vector3(0.1,0.11,0.46),"steel")
			var rim := MeshInstance3D.new()
			var ring := TorusMesh.new()
			ring.inner_radius=0.216
			ring.outer_radius=0.244
			rim.mesh=ring
			rim.material_override=host._mat("drum_rust")
			rim.position=foot+Vector3(0,3.05,-s*0.61)
			host.add_child(rim)
			for j in 4:
				host._bare_tree(court+Vector3(s*14,0,j*9-14))
		for i in 5:
			kit.pallet(Vector3(side*(77+i*3),0,-198),0)
			kit.crate(Vector3(side*(77+i*3),0.14,-198),0)


# Austin Town Hall Park 压缩版，正面朝北，保留公园中轴和社区厅。
func _town_hall():
	var center:=Vector3(-91,0,92)
	host._map_rect(center,30,16,"building","Austin Town Hall","市政厅 · 社区服务")
	host._map_rect(center-Vector3(0,0,8),2.6,0.42,"entry")
	host._indoor_zone(center+Vector3.UP*2.31,Vector3(29.4,4.6,15.5),0)
	road(-91,40,3.9,72)
	road(-91,75,64,6)
	box(center+Vector3.UP*0.024,Vector3(30,0.048,16),"shop_tile",false)
	box(center+Vector3.UP*6.63,Vector3(30,4.14,16),"brick_0")
	box(center+Vector3(0,2.3,7.85),Vector3(30,4.6,0.3),"brick_0")
	for s in [-1,1]:
		box(center+Vector3(s*14.86,2.3,0),Vector3(0.28,4.6,15.7),"brick_0")
		box(center+Vector3(s*8.15,2.3,-7.86),Vector3(13.7,4.6,0.28),"brick_0")
		box(center+Vector3(s*1.39,1.35,-8.07),Vector3(0.19,2.7,0.31),"limestone")
		var leaf:=Door.new()
		leaf.position=center+Vector3(s*1.286,0.055,-7.89)
		leaf.rotation.y=PI if s>0 else 0
		leaf.setup(1.278,2.47,host._mat("wood_dark"),host._mat("brass"),false)
		host.add_child(leaf)
		for j in 4:
			var x:float=s*(4.65+2.82*j)
			for level in [2.46,6.56]:
				var at:=center+Vector3(x,level,-8.044)
				box(at,Vector3(1.52,2.45,0.082),"limestone",false)
				box(at-Vector3.BACK*0.06,Vector3(1.33,2.25,0.047),"glass_dark",false)
				for v in [-0.56,0.0,0.56]:
					box(at+Vector3(0,v,-0.101),Vector3(1.35,0.032,0.043),"trim_white",false)
				box(at-Vector3.BACK*0.098,Vector3(0.036,2.29,0.051),"trim_white",false)
				box(at+Vector3(0,-1.24,-0.09),Vector3(1.76,0.13,0.34),"snow",false)
		for x in [1.97,3.09]:
			kit.begin(center+Vector3(s*x,0,-9.63),0)
			kit.cyl(0.22,0.29,4.41,Vector3(0,2.24,0),"limestone",16)
			kit.collide(Vector3(0.56,4.41,0.56),Vector3(0,2.24,0))
			for h in [0.19,4.28]: kit.part(Vector3(0.69,0.3,0.69),Vector3(0,h,0),"limestone")
		# 接待、等候和两侧社区活动教室。
		for z in [-5.1,3.9]:
			box(center+Vector3(s*6.4,2.28,z),Vector3(0.14,4.56,5.32),"house_wall_1")
		for z in [-4,0,4]:
			var at:=center+Vector3(s*10.6,0.05,z)
			kit.dining_table(at,0,4.6,1.14,"wood",false)
			for x in [-1.45,0,1.45]:
				for r in [-1,1]: kit.dining_chair(at+Vector3(x,0,1.08*r),PI if r>0 else 0.0)
		kit.sofa(center+Vector3(s*5.32,0.05,-4.72),-s*PI/2,3.26,"fabric_green")
		kit.filing_cabinet(center+Vector3(s*4.32,0.05,6.95),PI,1.18,1.68,0.63)
		for j in 4:
			host._bare_tree(Vector3(-91+s*(12+4*j),0,81.1))
			host._car(Vector3(-91+s*(6+5.9*j),0,72.94),s*PI/2)
		for x in [5.2,18.7]: host._street_lamp(Vector3(-91+s*x,0,78.61),s)
	box(center+Vector3(0,3.55,-7.86),Vector3(2.6,2.05,0.28),"brick_0")
	box(center+Vector3(0,4.66,-9.02),Vector3(7.76,0.56,2.84),"limestone")
	box(center+Vector3(0,4.99,-9.02),Vector3(7.92,0.14,2.96),"snow")
	for h in [4.32,8.58]: box(center+Vector3.UP*h,Vector3(30.48,0.24,16.45),"limestone",false)
	box(center+Vector3.UP*8.8,Vector3(30.66,0.23,16.65),"snow")
	for j in 3:
		var w:=6.4-j*1.55
		box(center+Vector3(0,10.16+j*2.44,-3),Vector3(w,2.48,w),"brick_0" if j==0 else "limestone")
		box(center+Vector3(0,11.42+j*2.44,-3),Vector3(w+0.46,0.17,w+0.46),"snow")
	kit.begin(center+Vector3(0,16.35,-3),0)
	kit.cyl(0.12,2.4,3.6,Vector3(0,1.8,0),"sign_green",8)
	kit.cyl(0.046,0.062,1.53,Vector3(0,4.31,0),"brass",10)
	for k in 4:
		kit.begin(center+Vector3(0,12.63,-3),PI/2*k)
		kit.cyl(1,1,0.14,Vector3(0,0,2.46),"tw_black",32,Vector3(PI/2,0,0))
		kit.cyl(0.87,0.87,0.07,Vector3(0,0,2.56),"trim_cream",32,Vector3(PI/2,0,0))
		for j in 12:
			var angle:=j*PI/6
			kit.part(Vector3(0.05,0.16,0.036),Vector3(0,0.73,2.62).rotated(Vector3.BACK,angle),"tw_black",0.004,Vector3(0,0,angle))
		kit.part(Vector3(0.06,0.65,0.036),Vector3(0,0.26,2.67),"tw_black")
		kit.part(Vector3(0.5,0.064,0.036),Vector3(-0.19,0,2.69),"tw_black")
	kit.desk(center+Vector3(0,0.05,3.99),PI,4.4,0.91)
	kit.office_chair(center+Vector3(0,0.05,5.08),PI)
	for x in [-10,0,10]:
		for z in [-4,3]:
			box(center+Vector3(x,4.47,z),Vector3(1.7,0.14,0.66),"window_warm",false)
	var sign:=Label3D.new()
	sign.font=preload("res://scripts/world/fonts.gd").get_font("deco")
	sign.text="AUSTIN   TOWN   HALL"
	sign.modulate=Color("33291d")
	sign.position=center+Vector3(0,4.66,-10.46)
	sign.rotation.y=PI
	sign.pixel_size=0.005
	sign.font_size=68
	sign.outline_size=0
	host.add_child(sign)

func _east():
	road(280,-20,244,10)
	host._rut_ice(Vector3(280,0,-20),238,true)
	for edge in [[158,166.5],[175.5,238.5],[247.5,310.5],[319.5,402]]:
		var mid:float=(edge[0]+edge[1])/2
		var span:float=edge[1]-edge[0]
		box(Vector3(mid,0.03,-26.5),Vector3(span,0.06,3),"sidewalk",false)
		if mid==279:
			for pair in [[247.5,279],[283,310.5]]:
				box(Vector3((pair[0]+pair[1])/2,0.03,-13.5),Vector3(pair[1]-pair[0],0.06,3),"sidewalk",false)
		else:
			box(Vector3(mid,0.03,-13.5),Vector3(span,0.06,3),"sidewalk",false)
	for x in [171,243,315]:
		for z in [-27,-13]:
			for i in 9:
				box(Vector3(x-3.6+i*0.9,0.025,z),Vector3(0.38,0.006,1.67),"stripe_yellow",false)
		for z in [-124,-81,-35,8,43,75]:
			host._street_lamp(Vector3(x+5.86,0,z),1)
		kit.hydrant(Vector3(x-6.4,0.06,-13.8),0)
	for x in [180,251,340]:
		kit.bus_shelter(Vector3(x,0.06,-13.24),PI)
		kit.hydrant(Vector3(x+3.7,0.06,-26),0)
	road(39.1,19.1,16.8,5.6)
	road(69.25,19.1,32.5,5.6)
	for s in [-1,1]:
		box(Vector3(69.25,0.026,19.1+s*2.5),Vector3(31,0.009,0.1),"stripe_yellow",false)
	road(50.25,83.25,5.5,26.5)
	road(68.75,96.5,42.5,4.2)
	for x in [171,243,315]:
		road(x,-114.5,9,179)
		road(x,39,9,108)
		for side in [-1,1]:
			for z in [-175,-110,-50,17,51,79]:
				box(Vector3(x+side*5.55,0.047,z),Vector3(2,0.092,19),"sidewalk",false)
				host._bare_tree(Vector3(x+side*7.1,0,z-5))
			for z in [14,27,53,66,-94,-109]:
				host._bungalow(x+11.5*side,z,side,false)
			for z in [36,-53,-117]:
				host._car(Vector3(x+3.1*side,0,z),0.04*side)
	for z in [-200,-135,-69,89]:
		for x in [207,279]: road(x,z,63,8)
		if z<0: road(160.25,z,12.5,8)
	for row in [[189,"PHARMACY"],[207,"MARKET"],[225,"BAKERY"],[260,"LAUNDROMAT"],[331,"DELI"],[351,"AUTO PARTS"],[371,"FOODS"],[391,"HARDWARE"]]:
		host._storefront(Vector3(row[0],0,-28),16,7,row[1],1)
	for row in [[191,"HARDWARE"],[209,"TAQUERIA"],[227,"LIQUOR"],[332,"FURNITURE"],[351,"DINER"],[371,"CLEANERS"],[390,"BAKERY"]]:
		host._storefront(Vector3(row[0],0,-10.5),15,6.5,row[1],-1)
	for x in [207,279]:
		for z in [-174,-151,-91,42]:
			depot(Vector3(x,0,z),2 if z==-151 else (0 if z<0 else 1))
	for x in [185,211,231,258,329]:
		host._car(Vector3(x,0,-16.9),PI*0.5)
		host._bare_tree(Vector3(x+3,0,-26.3))
