extends RefCounted

# 顺时针，按街区外缘绕过办公区、调车场和两侧住宅。
const POINTS:=[Vector2(-155,-350),Vector2(-96,-355),Vector2(-54,-348),Vector2(12,-355),Vector2(83,-349),Vector2(151,-354),Vector2(159,-302),Vector2(155,-263),Vector2(166,-218),Vector2(219,-211),Vector2(248,-222),Vector2(284,-211),Vector2(326,-216),Vector2(336,-173),Vector2(331,-149),Vector2(359,-128),Vector2(350,-81),Vector2(371,-52),Vector2(404,-46),Vector2(405,-9),Vector2(401,14),Vector2(364,22),Vector2(352,52),Vector2(358,78),Vector2(322,103),Vector2(265,97),Vector2(229,105),Vector2(186,99),Vector2(151,113),Vector2(113,111),Vector2(73,119),Vector2(37,112),Vector2(-8,118),Vector2(-52,110),Vector2(-103,107),Vector2(-148,111),Vector2(-155,75),Vector2(-148,32),Vector2(-155,-16),Vector2(-149,-49),Vector2(-155,-93),Vector2(-148,-133),Vector2(-155,-174),Vector2(-150,-205),Vector2(-158,-235),Vector2(-152,-269),Vector2(-160,-303)]

static func contains(p:Vector2)->bool:
	return Geometry2D.is_point_in_polygon(p,PackedVector2Array(POINTS))

static func build(city):
	for i in POINTS.size():
		var a:Vector2=POINTS[i-1]
		var b:Vector2=POINTS[i]
		var v:=b-a
		var l:=v.length()
		var yaw:=-v.angle()
		var mid:=Vector3((a.x+b.x)/2,0,(a.y+b.y)/2)
		var wall:=StaticBody3D.new()
		wall.add_to_group("cordon")
		wall.position=mid+Vector3.UP*100
		wall.rotation.y=yaw
		var shape:=CollisionShape3D.new()
		shape.shape=BoxShape3D.new()
		shape.shape.size=Vector3(l+0.6,202,0.54)
		wall.add_child(shape)
		city.add_child(wall)
		city._box(Vector3(l+0.32,0.34,0.72),mid+Vector3.UP*0.17,"barrier",false,yaw)
		city._box(Vector3(l+0.18,0.72,0.36),mid+Vector3.UP*0.69,"barrier",false,yaw)
		city._box(Vector3(l,0.08,0.39),mid+Vector3.UP*1.08,"snow",false,yaw)
		for h in [1.48,2.08]:
			city._box(Vector3(l,0.19,0.09),mid+Vector3.UP*h,"barricade_white",false,yaw)
		var count:=ceili(l/3.5)
		for j in count:
			var pt:=a.lerp(b,float(j)/count)
			var post:=Vector3(pt.x,0,pt.y)
			city._box(Vector3(0.12,1.34,0.14),post+Vector3.UP*1.66,"steel_dark",false,yaw)
			var p:=post+Vector3(v.x,0,v.y)*0.5/count
			for h in [1.48,2.08]:
				city._box(Vector3(l/count*0.5,0.195,0.1),p+Vector3.UP*h,"stripe_orange",false,yaw)
			if j%3==0:
				city._box(Vector3(0.18,0.22,0.18),post+Vector3.UP*2.43,"window_warm",false,yaw)

