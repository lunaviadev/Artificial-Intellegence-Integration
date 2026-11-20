class_name VitalsApp
extends Control
## vitals - segmented stat meters with floating deltas. Paranoia is hidden until it shows.

const SIZE := Vector2(150, 112)
const ROWS := [["affection", "AFFECTION", "PINK"], ["stress", "STRESS", "RED"], ["motivation", "MOTIVATION", "ACID"],
	["paranoia", "PARANOIA", "RED"], ["progress", "DEV", "LINE"], ["polish", "POLISH", "LINE"], ["hype", "HYPE", "ACID"]]

var _deltas := {}


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE


func _ready() -> void:
	GS.stats_changed.connect(_on_stats)
	GS.time_changed.connect(queue_redraw)
	Config.palette_changed.connect(queue_redraw)


func _on_stats(d: Dictionary) -> void:
	for k in d:
		_deltas[k] = {"v": d[k], "t": 2.5}
	if GS.s.paranoia >= 30 or GS.day >= 3:
		GS.set_flag("paranoia_seen")
	queue_redraw()


func _process(delta: float) -> void:
	if _deltas.is_empty():
		return
	for k in _deltas.keys():
		_deltas[k].t -= delta
		if _deltas[k].t <= 0:
			_deltas.erase(k)
	queue_redraw()


func _col(name: String) -> Color:
	match name:
		"PINK": return Config.accent
		"RED": return Config.RED
		"ACID": return Config.ACID
	return Config.LINE


func _draw() -> void:
	var y := 0.0
	for r in ROWS:
		var key: String = r[0]
		var v: int = GS.s[key]
		var hidden := key == "paranoia" and not GS.flag("paranoia_seen")
		draw_string(Config.font, Vector2(0, y + 7), r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.DIM)
		var segs := 15
		for i in segs:
			var filled := (not hidden) and i < int(ceil(v / 100.0 * segs))
			var c := _col(r[2]) if filled else Config.FAINT
			if hidden:
				c = Config.FAINT if randf() > 0.1 else Config.DIM
			draw_rect(Rect2(62 + i * 4, y + 1, 3, 6), c)
		draw_string(Config.font, Vector2(124, y + 7), "???" if hidden else str(v), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.LINE)
		if _deltas.has(key) and not hidden:
			var dv: int = _deltas[key].v
			var good := dv > 0
			if key in ["stress", "paranoia"]:
				good = not good
			draw_string(Config.font, Vector2(137, y + 7), ("+" if dv > 0 else "") + str(dv), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.ACID if good else Config.accent)
		y += 11
	y += 3
	draw_line(Vector2(0, y), Vector2(SIZE.x, y), Config.FAINT, 1.0)
	y += 3
	var rent := GS.next_rent()
	var rent_s := ("rent $%d d%d" % [rent.amount, rent.day]) if not rent.is_empty() else "rent paid"
	var mc := Config.ACID if rent.is_empty() or GS.s.money >= int(rent.amount) else Config.RED
	draw_string(Config.font, Vector2(0, y + 7), "$%d" % GS.s.money, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, mc)
	draw_string(Config.font, Vector2(50, y + 7), rent_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.DIM)
	y += 11
	draw_string(Config.font, Vector2(0, y + 7), "FANS %d" % GS.s.fans, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.LINE)
	draw_string(Config.font, Vector2(76, y + 7), "games %d" % GS.released.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.DIM)
	for k in ["money", "fans"]:
		if _deltas.has(k):
			var dv: int = _deltas[k].v
			var yy := y - 4 if k == "money" else y + 7
			draw_string(Config.font, Vector2(118, yy), ("+" if dv > 0 else "") + str(dv), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.ACID if dv > 0 else Config.accent)
