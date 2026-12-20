extends Node
## 游戏时钟（全局 Clock）。一天 48 分钟真实时间：游戏里 1 小时 = 现实 2 分钟。
## 暂停（ESC）时停走；睡觉用 advance() 直接往前拨。
## 日出、日落按芝加哥十二月的真实时间取整：日出约 7:15，日落约 16:20。

signal advanced(hours: float)

const SECONDS_PER_HOUR := 120.0
const SUNRISE := 7.25
const SUNSET := 16.35

## 从第 1 天 0 点起算的总小时数
var total := 8.5
var frozen := false


func _ready() -> void:
	var start := OS.get_environment("ICE_HOUR")
	if start != "":
		total = start.to_float()
		frozen = OS.get_environment("ICE_HOUR_RUN") == ""


func _process(delta: float) -> void:
	if not frozen:
		total += delta / SECONDS_PER_HOUR


func hour() -> float:
	return fposmod(total, 24.0)


func day() -> int:
	return int(floor(total / 24.0)) + 1


func advance(hours: float) -> void:
	total += hours
	advanced.emit(hours)


func hhmm() -> String:
	var m := int(floor(hour() * 60.0))
	return "%02d:%02d" % [m / 60, m % 60]


## 当前时段（八个）：黎明 早上 中午 下午 黄昏 傍晚 黑夜 凌晨
func phase() -> String:
	return phase_at(hour())


func phase_at(h: float) -> String:
	if h < 1.0: return "黑夜"
	if h < 5.5: return "凌晨"
	if h < SUNRISE + 0.25: return "黎明"
	if h < 11.0: return "早上"
	if h < 13.0: return "中午"
	if h < SUNSET - 0.6: return "下午"
	if h < SUNSET + 0.35: return "黄昏"
	if h < 18.3: return "傍晚"
	return "黑夜"
