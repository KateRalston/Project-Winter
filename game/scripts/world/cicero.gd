extends RefCounted
const Lift=preload("res://scripts/world/station_lift.gd")
const Fonts=preload("res://scripts/world/fonts.gd")
var city
func box(p:Vector3,size:Vector3,key:String,solid:=false):
	return city._box(size,p,key,solid)
func sign_at(p:Vector3,words:String,yaw:=0.0,span:=3.2):
	city._box(Vector3(span,0.54,0.085),p,"sign_green",false,yaw)
	var t:=Label3D.new()
	t.font=Fonts.get_font("transit")
	t.position=p+Vector3.BACK.rotated(Vector3.UP,yaw)*0.052
	t.rotation.y=yaw
	t.font_size=54
	t.pixel_size=0.0036
	t.text=words
	t.outline_size=0
	city.add_child(t)
func rail(a:Vector3,b:Vector3):
	var size:=(b-a).abs()
	var mid:=(a+b)*0.5
	box(mid+Vector3.UP*0.82,size+Vector3(0.046,1.64,0.046),"chainlink",true)
	for h in [0.17,1.62]:box(mid+Vector3.UP*h,size+Vector3(0.076,0.064,0.076),"steel")
	var n:=ceili(a.distance_to(b)/2.1)
	for i in n+1:box(a.lerp(b,float(i)/n)+Vector3.UP*0.81,Vector3(0.076,1.64,0.076),"steel")
func build(street):
	city=street
	city._map_rect(Vector3(342,0,-21.7),104,4.3,"station")
	city._map_rect(Vector3(279,0,-9.4),16,6,"station")
	var level:=3.54
	# 西侧街面入口与售票区
	for x in [269.7,273.1,279.4,282.3,285.86]:
		for z in [-12.24,-6.18]:
			box(Vector3(x,3.35,z),Vector3(0.24,6.7,0.24),"steel_dark",true)
			box(Vector3(x,0.42,z),Vector3(0.48,0.84,0.48),"brick_1",true)
	for x in [271.3,275.6,279.6,283.55]:
		var light:=OmniLight3D.new()
		light.light_color=Color("ffefd4")
		light.position=Vector3(x,6.12,-9.78)
		light.light_energy=1.45
		light.omni_range=5.9
		light.light_volumetric_fog_energy=0.1
		city.add_child(light)
	city._indoor_zone(Vector3(278,3.29,-9.21),Vector3(16,6.58,5.9),0)
	box(Vector3(277.8,6.76,-9.2),Vector3(16.94,0.23,6.43),"steel_dark",true)
	box(Vector3(277.8,6.926,-9.2),Vector3(16.98,0.12,6.48),"snow")
	for z in [-12.24,-6.18]:
		box(Vector3(277.8,5.08,z),Vector3(16.13,0.3,0.18),"sign_green")
		box(Vector3(275.5,4.88,z),Vector3(11.38,2.98,0.083),"window_clear",true)
		for x in range(270,282):box(Vector3(x,4.91,z),Vector3(0.062,3.15,0.11),"steel")
	sign_at(Vector3(277.75,5.95,-12.46),"Cicero     /     Green Line",PI,5.1)
	sign_at(Vector3(277.75,5.95,-5.99),"Cicero     /     Green Line",0,5.1)
	sign_at(Vector3(269.62,2.88,-9.32),"Cicero   •   CTA",-PI/2)
	for x in [271.1,272.1,273.1]:
		box(Vector3(x,1.01,-11.69),Vector3(0.92,2.02,0.76),"steel_dark",true)
		box(Vector3(x,1.42,-11.29),Vector3(0.64,0.45,0.07),"sign_blue")
		box(Vector3(x,0.75,-11.29),Vector3(0.39,0.085,0.078),"tire")
	sign_at(Vector3(272.1,2.39,-11.6),"TICKETS")
	for x in [271,275,279,283]:box(Vector3(x,6.592,-9.39),Vector3(1.96,0.07,0.25),"window_warm")
	city._stair_run(Vector3(270,0,-7.72),Vector3(277.94,level,-7.72),1.82)
	box(Vector3(281.94,level-0.11,-9.25),Vector3(8.08,0.22,6.14),"concrete",true)
	rail(Vector3(281.34,level,-9.09),Vector3(281.34,level,-6.28))
	rail(Vector3(281.34,level,-11.65),Vector3(281.34,level,-12.18))
	rail(Vector3(281.34,level,-6.28),Vector3(285.9,level,-6.28))
	rail(Vector3(281.34,level,-12.22),Vector3(282.9,level,-12.22))
	rail(Vector3(285.91,level,-6.26),Vector3(285.91,level,-19.48))
	rail(Vector3(282.91,level,-12.22),Vector3(282.91,level,-23.83))
	rail(Vector3(282.91,level,-23.83),Vector3(286.13,level,-23.83))
	box(Vector3(284.44,level-0.11,-18.09),Vector3(3.08,0.22,11.54),"concrete",true)
	sign_at(Vector3(284.36,5.91,-12.42),"↑   Trains",0,2.04)
	for x in [283.12,285.78]:
		for z in [-13.8,-22.7]:
			box(Vector3(x,1.66,z),Vector3(0.29,3.32,0.29),"steel",true)
	for item in [["CiceroLift",Vector3(276.53,0,-10.37),level],["IslandLift",Vector3(287.43,level-0.06,-20.79),8.6-level+0.06]]:
		var lift:=Lift.new()
		lift.name=item[0]
		lift.position=item[1]
		city.add_child(lift)
		lift.build(item[2],city._mat)
	box(Vector3(286.04,level-0.11,-21.68),Vector3(0.28,0.22,4.35),"concrete",true)
	city._stair_run(Vector3(286.18,level,-22.92),Vector3(296.3,8.6,-22.92),1.61)
	box(Vector3(292.5,8.45,-20.77),Vector3(7.6,0.3,2.4),"wood",true)
	rail(Vector3(288.78,8.6,-21.94),Vector3(296.28,8.6,-21.94))
	# 中央木站台，东端露天
	box(Vector3(345.15,8.402,-21.71),Vector3(97.7,0.36,4.32),"steel_dark",true)
	for j in 391:
		box(Vector3(296.425+j*0.25,8.59,-21.71),Vector3(0.246,0.02,4.21),"wood")
	for s in [-1,1]:
		box(Vector3(345.15,8.61,-21.71+s*1.98),Vector3(97.7,0.047,0.35),"stripe_yellow")
		var rot:=Vector3(s*0.46,0,0)
		for h in [0.0,0.102]:
			city._box_rot(Vector3(66.5,0.105,3.71),Vector3(328.9,12.82+h,-21.71+s*1.66),"steel_dark" if h==0 else "snow",rot,h==0)
		box(Vector3(328.9,12.01,-21.71+s*3.32),Vector3(66.5,0.2,0.15),"sign_green")
	for i in 11:
		var x:=296.8+i*6.48
		box(Vector3(x,11.08,-21.71),Vector3(0.2,4.96,0.2),"steel",true)
		box(Vector3(x,8.79,-21.71),Vector3(0.4,0.38,0.4),"steel_dark",true)
		for s in [-1,1]:
			city._box_rot(Vector3(0.16,0.16,3.72),Vector3(x,12.71,-21.71+s*1.66),"steel",Vector3(s*0.46,0,0))
			box(Vector3(x,12.31,-21.71+s*1.49),Vector3(2.6,0.084,0.16),"window_warm")
			if i%2==0:sign_at(Vector3(x,11.27,-21.71+s*0.19),"Cicero",0 if s==1 else PI,2.25)
		if i%3==1:
			box(Vector3(x+1.95,9.07,-21.71),Vector3(2.1,0.095,0.72),"wood",true)
			for dx in [1.16,2.74]:box(Vector3(x+dx,8.83,-21.71),Vector3(0.11,0.46,0.51),"steel")
	rail(Vector3(393.94,8.6,-23.8),Vector3(393.94,8.6,-19.62))
