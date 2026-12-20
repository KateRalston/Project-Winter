extends Node

signal changed
const Products=preload("res://scripts/world/products.gd")
var textures:Dictionary={}
var queued:Dictionary={}
var pending:Array[Array]=[]
var running:=false
var viewport:SubViewport
var stage:Node3D
var camera:Camera3D

func texture_for(item:Dictionary) -> Texture2D:
	if DisplayServer.get_name()=="headless":
		return null
	var parts:Array=item.parts
	if parts.is_empty() and item.has("product_kind"):
		var data:=Products.get_mesh(item.product_kind,item.design)
		parts=[[data[0],Products.material(data[1]),Transform3D.IDENTITY]]
	if parts.is_empty():return null
	var key:Array=[]
	for part in parts:
		key.append([part[0],part[1],part[2]])
	if textures.has(key):return textures[key]
	if not queued.has(key):
		queued[key]=true
		pending.append([key,parts])
		if not running:
			running=true
			_draw_next.call_deferred()
	return null

func _setup():
	viewport=SubViewport.new()
	viewport.size=Vector2i(160,160)
	viewport.own_world_3d=true
	viewport.transparent_bg=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.msaa_3d=Viewport.MSAA_2X
	add_child(viewport)
	stage=Node3D.new()
	viewport.add_child(stage)
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("e7e6e1")
	env.environment.ambient_light_energy=.68
	viewport.add_child(env)
	for data in [[Vector3(-42,-35,0),1.6],[Vector3(-12,138,0),.55]]:
		var lamp:=DirectionalLight3D.new()
		lamp.rotation_degrees=data[0]
		lamp.light_energy=data[1]
		viewport.add_child(lamp)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.near=.005
	viewport.add_child(camera)
	camera.make_current()

func _draw_next():
	if not is_instance_valid(viewport):_setup()
	while not pending.is_empty():
		var job:Array=pending.pop_front()
		for child in stage.get_children():child.free()
		var bounds:=AABB()
		for part in job[1]:
			var model:=MeshInstance3D.new()
			model.mesh=part[0]
			model.material_override=part[1]
			model.transform=part[2]
			stage.add_child(model)
			var aabb:=model.transform*model.get_aabb()
			bounds=aabb if bounds.size.is_zero_approx() else bounds.merge(aabb)
		var center:=bounds.get_center()
		var diagonal:=maxf(bounds.size.length(),.025)
		var view:=Vector3(.8,.55,1.0).normalized()
		camera.position=center+view*maxf(.5,diagonal*2.8)
		camera.look_at(center)
		# Fit the projected corners so a tall bottle and a wide tool both use the available frame.
		var limit:=0.0
		for index in 8:
			var corner:=camera.to_local(bounds.get_endpoint(index))
			limit=maxf(limit,maxf(absf(corner.x),absf(corner.y)))
		camera.size=maxf(.01,limit*2.48)
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var preview:=viewport.get_texture().get_image()
		if preview and not preview.is_empty():
			textures[job[0]]=ImageTexture.create_from_image(preview)
		queued.erase(job[0])
		changed.emit()
		await get_tree().process_frame
	running=false

