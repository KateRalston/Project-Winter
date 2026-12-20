extends StaticBody3D

const Grid = preload("res://scripts/world/item_grid.gd")
var storage := Grid.new()
var title := "储物箱"
var lid:=Node3D.new()
var lid_tween:Tween

func build(kit, at:Vector3, number:int) -> void:
	position=at
	title="仓库储物箱 %02d"%number
	storage.unlimited=true
	var previous:Node3D=kit._root
	kit._root=self
	kit.part(Vector3(1.15,.65,.63),Vector3(0,.34,0),"steel_dark",.05)
	lid.position=Vector3(0,.68,-.33)
	add_child(lid)
	kit._root=lid
	kit.part(Vector3(1.18,.12,.66),Vector3(0,.03,.33),"steel",.028).set_meta("dynamic_visual",true)
	kit._root=self
	for x in [-.4,.4]:
		kit.part(Vector3(.13,.71,.045),Vector3(x,.39,.321),"gun_rubber",.009)
		kit.part(Vector3(.1,.09,.035),Vector3(x,.63,.356),"steel",.01)
	kit.part(Vector3(.28,.1,.017),Vector3(0,.49,.325),"trim_cream",.009)
	kit._root=previous
	var shape:=CollisionShape3D.new()
	shape.position.y=.38
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(1.18,.76,.66)
	add_child(shape)

func set_open(value:bool) -> void:
	if lid_tween:lid_tween.kill()
	lid_tween=create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	lid_tween.tween_property(lid,"rotation:x",-1.05 if value else 0.0,.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func get_prompt() -> String:
	return "E  打开 "+title

func interact(player) -> void:
	if is_instance_valid(player.inventory_ui):
		player.loot_reach(func():
			if is_instance_valid(player) and player.global_position.distance_to(global_position)<3.15:
				player.inventory_ui.open(self))

