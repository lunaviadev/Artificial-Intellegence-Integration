class_name RoomCam
extends Control
## room.cam - the webcam view of your shared room, with Ophia, her mood and narration.

const SIZE := Vector2(212, 170)

## One sprite, many moods: tint + motion + overlay effects per expression.
const MOOD_FX := {
	"neutral": {"tint": Color(1, 1, 1), "bob": 2.4},
	"happy": {"tint": Color(1.0, 0.97, 0.9), "bob": 1.2},
	"love": {"tint": Color(1.0, 0.82, 0.9), "bob": 1.6},
	"sad": {"tint": Color(0.78, 0.82, 0.95), "bob": 3.4, "drop": 2},
	"crying": {"tint": Color(0.7, 0.8, 1.0), "bob": 0.5, "drop": 2},
	"angry": {"tint": Color(1.0, 0.72, 0.72), "bob": 2.0, "shake": 1},
	"tired": {"tint": Color(0.78, 0.76, 0.82), "bob": 4.0, "drop": 3},
	"working": {"tint": Color(0.9, 1.0, 0.85), "bob": 2.4},
	"paranoid": {"tint": Color(1.0, 0.62, 0.62), "bob": 0.4, "shake": 2, "ghost": true},
	"sleeping": {"tint": Color(0.5, 0.48, 0.62), "bob": 3.0, "drop": 4},
}

var sprite: TextureRect
var _ghost: TextureRect
var _fx: Control
var _caption: Label
var _tag: Label
var _expr := "neutral"
var _t := 0.0
var _seed := 0


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	clip_contents = true
	sprite = TextureRect.new()
	sprite.size = Vector2(160, 160)
	sprite.position = Vector2(26, 6)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ghost = TextureRect.new()
	_ghost.size = sprite.size
	_ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ghost.modulate = Color(1, 0.1, 0.2, 0.0)
	add_child(_ghost)
	add_child(sprite)
	_fx = Control.new()
	_fx.size = SIZE
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	var cap_bg := ColorRect.new()
	cap_bg.color = Color(Config.BG, 0.88)
	cap_bg.position = Vector2(0, SIZE.y - 40)
	cap_bg.size = Vector2(SIZE.x, 40)
	add_child(cap_bg)
	_caption = Label.new()
	_caption.position = Vector2(4, SIZE.y - 38)
	_caption.size = Vector2(SIZE.x - 8, 36)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(_caption)
	_tag = Label.new()
	_tag.position = Vector2(4, 2)
	_tag.add_theme_color_override("font_color", Config.ACID)
	add_child(_tag)
	_seed = randi()


func _ready() -> void:
	GS.time_changed.connect(queue_redraw)
	Config.palette_changed.connect(queue_redraw)
	set_mood(GS.mood)


func set_mood(expr: String) -> void:
	_expr = expr
	sprite.texture = Art.ophia(expr)
	_ghost.texture = sprite.texture
	var tinted := not Art.has_own_sprite(expr) and not Art.is_placeholder(expr)
	sprite.modulate = (MOOD_FX.get(expr, MOOD_FX.neutral).tint as Color) if tinted else Color.WHITE
	var ph := " (placeholder)" if Art.is_placeholder(expr) else ""
	_tag.text = "REC ● ophia: %s%s" % [expr, ph]
	_tag.text = _tag.text.replace("●", "*")


func say(text: String, expr: String = "") -> void:
	if expr != "":
		set_mood(expr)
	_caption.text = PixelFont.sanitize(text)


func _process(delta: float) -> void:
	_t += delta
	var fx: Dictionary = MOOD_FX.get(_expr, MOOD_FX.neutral)
	var reduce: bool = Config.value("reduce_effects", false)
	# idle breathing in 1px steps; speed and slump depend on mood
	var period: float = fx.get("bob", 2.4)
	sprite.position.y = 6 + int(fx.get("drop", 0)) + (1 if fmod(_t, period) > period * 0.5 else 0)
	var shake: int = fx.get("shake", 0)
	sprite.position.x = 26
	if shake > 0 and not reduce and randf() < 0.08:
		sprite.position.x += randi_range(-shake, shake)
	if Config.corruption > 0.6 and not reduce and randf() < 0.03:
		sprite.position.x += randi_range(-2, 2)
	# paranoid: a red afterimage that drifts out of sync
	if fx.get("ghost", false) and not reduce:
		_ghost.modulate.a = 0.35 + 0.25 * sin(_t * 7.0)
		_ghost.position = sprite.position + Vector2(roundf(sin(_t * 3.1) * 3.0), 0)
	else:
		_ghost.modulate.a = 0.0
	_fx.queue_redraw()
	if int(_t * 2) % 2 == 0:
		queue_redraw()


## Mood overlays drawn above the sprite.
func _draw_fx() -> void:
	var tt := floorf(_t * 8.0) / 8.0
	match _expr:
		"love":
			for i in 3:
				var y := fmod(tt * 14.0 + i * 33.0, 90.0)
				_fx.draw_string(Config.font, Vector2(150 + i * 14, 110 - y), "♥", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(Config.PINK, 1.0 - y / 90.0))
		"sleeping":
			for i in 3:
				var y := fmod(tt * 8.0 + i * 12.0, 36.0)
				PixelFont.draw_big(_fx, Vector2(140 + i * 8 + y * 0.3, 60 - y), "z", 1 if i < 2 else 2, Color(Config.LINE, 1.0 - y / 36.0))
		"crying", "sad":
			# rain on the window
			for i in 10:
				var x := 12.0 + fmod(i * 13.7, 50.0)
				var y := 18.0 + fmod(tt * 40.0 + i * 9.0, 44.0)
				_fx.draw_line(Vector2(x, y), Vector2(x, y + 3), Color(0.6, 0.75, 1.0, 0.7), 1.0)
		"angry":
			PixelFont.draw_big(_fx, Vector2(150, 40), "#", 2, Color(Config.RED, 0.6 + 0.4 * sin(_t * 10.0)))
		"working":
			# monitor glow washing over her
			_fx.draw_rect(Rect2(150, 60, 62, 60), Color(Config.ACID, 0.06 + 0.03 * sin(_t * 5.0)))
		"tired":
			_fx.draw_string(Config.font, Vector2(150, 40), "...", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.DIM)
		"paranoid":
			if not Config.value("reduce_effects", false) and randf() < 0.15:
				var y := randf_range(10, 120)
				_fx.draw_rect(Rect2(26, y, 160, randf_range(1, 3)), Color(Config.RED, 0.35))


func _draw() -> void:
	var w := SIZE.x
	var h := SIZE.y
	var night := GS.slot == 2
	var wall := Config.PANEL2.lerp(Color("#2a0b14"), Config.corruption * 0.6)
	draw_rect(Rect2(0, 0, w, h), wall)
	for x in range(0, int(w), 8):
		draw_line(Vector2(x, 0), Vector2(x, h - 50), Color(Config.FAINT, 0.5), 1.0)
	# window
	var win := Rect2(10, 18, 54, 46)
	var sky: Color = [Color("#ffb3cf"), Color("#ffcf6e"), Color("#15112e")][GS.slot]
	draw_rect(win, sky)
	if night:
		draw_rect(Rect2(46, 24, 8, 8), Color("#f2eef7"))
		draw_rect(Rect2(49, 24, 5, 6), sky)
		for i in 5:
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed + i
			draw_rect(Rect2(win.position.x + rng.randi_range(2, 40), win.position.y + rng.randi_range(2, 30), 1, 1), Config.LINE)
	if GS.s.paranoia >= 60:
		# someone is watching
		var blink := fmod(_t, 5.0) < 4.7
		if blink:
			for ex in [22, 40]:
				draw_rect(Rect2(ex, 40, 6, 3), Color.WHITE)
				draw_rect(Rect2(ex + 2, 40, 2, 3), Config.RED)
	draw_rect(win, Config.LINE, false, 1.0)
	draw_line(Vector2(37, 18), Vector2(37, 64), Config.LINE, 1.0)
	draw_line(Vector2(10, 41), Vector2(64, 41), Config.LINE, 1.0)
	# poster
	draw_rect(Rect2(160, 16, 30, 38), Config.BG)
	draw_rect(Rect2(160, 16, 30, 38), Config.accent, false, 1.0)
	draw_string(Config.font, Vector2(163, 26), "LULL", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.accent)
	draw_string(Config.font, Vector2(163, 36), "ABY", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.accent)
	draw_string(Config.font, Vector2(163, 48), ".exe", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.DIM)
	# desk + monitor glow
	draw_rect(Rect2(150, 96, 62, 6), Config.DIM)
	draw_rect(Rect2(158, 70, 40, 26), Config.BG)
	draw_rect(Rect2(158, 70, 40, 26), Config.LINE, false, 1.0)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = _seed + GS.day
	for i in 6:
		draw_rect(Rect2(161, 73 + i * 3, rng2.randi_range(6, 32), 1), Config.ACID if i % 3 else Config.accent)
	draw_rect(Rect2(174, 96, 8, 4), Config.LINE)
	# floor
	draw_rect(Rect2(0, h - 52, w, 52), Config.BG)
	for x in range(0, int(w), 4):
		draw_rect(Rect2(x, h - 52 + (x / 4 % 2) * 2, 1, 1), Config.FAINT)
	# scanlines
	for y in range(0, int(h), 3):
		draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.12), 1.0)
