extends RefCounted

const LABELS := [
	"Hinckley 泉水","Aquafina 纯净水","Ice Mountain 泉水","依云矿泉水","Poland Spring 泉水","Dasani 纯净水",
	"可口可乐","Sunkist 橙汽水","雪碧","加拿大干苏打水","A&W 根汁汽水","健怡可乐",
	"乐事原味薯片","乐事烧烤薯片","乐事酸奶油洋葱薯片","奇多芝士条","Ruffles 波纹薯片","Tostitos 玉米片","Jays 原味薯片","Smartfood 爆米花",
	"家乐氏香甜玉米片","Cheerios 燕麦圈","家乐氏葡萄干麦麸","家乐氏玉米片","可可泡芙麦片","蜂蜜坚果燕麦圈",
	"金宝番茄汤","金宝鸡肉面汤","德尔蒙四季豆","绿巨人甜玉米","德尔蒙黄桃","Bush's 焗豆",
	"Dean's 低脂牛奶","Dean's 全脂牛奶","纯果乐橙汁","Mott's 苹果汁","汰渍洗衣液","Wisk 洗衣液","棕榄洗洁精","高乐氏漂白剂",
	"Charmin 卫生纸","Bounty 厨房纸","Cottonelle 卫生纸","Scott 卫生纸","Ragú 番茄酱","Sue Bee 蜂蜜","Jif 花生酱","Vlasic 酸黄瓜",
	"拜耳阿司匹林","泰诺感冒药","苯海拉明抗过敏","邦迪创可贴","Advil 布洛芬","Nature Made 维生素C",
	"Glidden 内墙漆","Glidden 外墙漆","Kilz 底漆","Thompson's 防水漆","Rust-Oleum 黑喷漆","Rust-Oleum 红喷漆","Duck 布基胶带","3M 遮蔽胶带","好时牛奶巧克力"]
const DESCRIPTIONS := {
	"food":"可食用，补充饱腹值。","drink":"可饮用，补充水分。","medical":"医疗储备。可带回家存放。","clean":"清洁用品，用于清洗或维护居住用品。",
	"repair":"维修材料，用于安全屋维护。","tool":"维修工具，用于拆装和加固。","gear":"日用装备，可留作补给。","fuel":"发电机燃料，可带回安全屋储存。"
}
const CATEGORIES := {"food":"食物","drink":"饮品","medical":"医疗","clean":"清洁","repair":"材料","tool":"工具","gear":"杂项","fuel":"燃料"}
const EXTRAS := {
	"alarm_clock":["闹钟","gear",.32,Vector2i.ONE],"apple":["苹果","food",.18,Vector2i.ONE],
	"bowl":["陶瓷碗","gear",.31,Vector2i.ONE],"canister":["厨房储物罐","gear",.35,Vector2i.ONE],
	"kettle":["水壶","gear",.65,Vector2i(2,2)],"plate":["陶瓷餐盘","gear",.39,Vector2i(2,1)],
	"soap_pump":["洗手液","clean",.35,Vector2i.ONE],"toaster":["烤面包机","gear",1.4,Vector2i(2,2)],
	"toilet_roll":["纸卷","clean",.13,Vector2i.ONE],"tumbler":["玻璃杯","gear",.18,Vector2i.ONE],
	"wine":["瓶装葡萄酒","drink",1.15,Vector2i(1,2)],
	"hammer":["铁锤","tool",0.65,Vector2i(1,2)],"fasteners":["紧固件盒","repair",0.25,Vector2i.ONE],
	"seal":["密封胶圈","repair",0.12,Vector2i.ONE],"jacket":["冬季外套","gear",1.2,Vector2i(2,2)],
	"cloth":["叠好的衣物","gear",0.55,Vector2i(2,1)],"water_jug":["储备饮用水","drink",4.1,Vector2i(2,2)],
	"diesel":["柴油桶","fuel",8.6,Vector2i(2,3)],"bread":["面包","food",0.32,Vector2i(2,1)],
	"sandwich":["三明治","food",0.24,Vector2i.ONE],"cheese":["奶酪","food",0.28,Vector2i.ONE],"tire":["备用轮胎","repair",7.9,Vector2i(3,3)],
	"cookware":["烤盘","gear",0.7,Vector2i(2,2)]
}

static func product(kind:String, design:int) -> Dictionary:
	if EXTRAS.has(kind):
		var ordinary:=extra(kind)
		ordinary.product_kind=kind
		ordinary.design=design
		if kind=="wine":
			ordinary.ml=750
			ordinary.ml_max=750
		return ordinary
	var label: String = LABELS[design]
	var category := "food"
	var size := Vector2i.ONE
	var kg := 0.32
	var package := true
	match kind:
		"water","can","soda2l":
			category = "drink"
			kg = 0.52 if kind=="water" else (0.36 if kind=="can" else 2.04)
			if kind=="soda2l": size = Vector2i(1,2)
		"jug":
			category = "drink" if design<36 else "clean"
			kg = 3.95
			size = Vector2i(2,2)
		"med","pill":
			category = "medical"
			kg = 0.09
		"paint","spray","tape":
			category = "repair"
			kg = 4.25 if kind=="paint" else 0.35
			size = Vector2i(2,2) if kind=="paint" else (Vector2i(1,2) if kind=="spray" else Vector2i.ONE)
		"wrap":
			category = "clean"
			size = Vector2i(2,2)
		"cereal","bag":
			size = Vector2i(1,2)
		"coffee_pot","mug","shaker","sugar","squeeze":
			label = {"coffee_pot":"玻璃咖啡壶","mug":"马克杯","shaker":"调味瓶","sugar":"糖罐","squeeze":"调味酱瓶"}[kind]
			category = "gear" if kind in ["coffee_pot","mug"] else "food"
			size = Vector2i(2,1) if kind=="coffee_pot" else Vector2i.ONE
			package = false
	var item:=_record(label,category,kg,size,design if package else -1)
	item.product_kind=kind
	item.design=design
	if category=="drink":
		item.ml={"water":500,"can":355,"soda2l":2000,"jug":3780}.get(kind,500)
		item.ml_max=item.ml
	return item

const FRESH := ["apple","bread","sandwich","cheese"]

static func extra(key:String) -> Dictionary:
	var def: Array = EXTRAS[key]
	var item:=_record(def[0],def[1],def[2],def[3],-1)
	# 冰封世界里新鲜食物早就坏了：苹果、面包、三明治、奶酪只做摆设，不能拾取（用户 2026-12-20）
	if key in FRESH:item.fresh=true
	if key=="water_jug":
		item.ml=4000
		item.ml_max=4000
		item.product_kind="jug"
		item.design=0
	return item

static func _record(label:String, category:String, kg:float, size:Vector2i, icon:int) -> Dictionary:
	return {"label":label,"category":category,"kg":kg,"size":size,"icon":icon,"description":DESCRIPTIONS[category],"parts":[],"pos":Vector2i.ZERO,"turned":false}

