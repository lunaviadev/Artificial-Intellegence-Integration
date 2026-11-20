class_name OsWindow
extends Control
## A ♡OS window: hard 1px outline, offset accent shadow, numbered title bar,
## draggable, focus-to-front, close/minimise. Content goes in `body`.

signal closed
signal focused

const TITLE_H := 12
const PAD := 4

var title := "window"
var number := 0
var closable := true
var active := false
var modal := false
var body: MarginContainer
var _dragging := false
var _drag_off := Vector2.ZERO
var _glitch_title := ""
var _glitch_t := 0.0


func _init(p_title: String = "window", p_number: int = 0, content_size: Vector2 = Vector2(160, 100)) -> void:
	title = p_title
	number = p_number
	mouse_filter = Control.MOUSE_FILTER_STOP
	body = MarginContainer.new()
	body.position = Vector2(PAD, TITLE_H + PAD)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(body)
	set_content_size(content_size)


func _ready() -> void:
	theme = Config.theme
	Config.palette_changed.connect(queue_redraw)


func set_content_size(s: Vector2) -> void:
	body.size = s
	body.custom_minimum_size = s
	size = s + Vector2(PAD * 2, TITLE_H + PAD * 2)
	custom_minimum_size = size


func open_at(pos: Vector2) -> void:
	position = pos.round()
	show()
	bring_to_front()


func bring_to_front() -> void:
	if get_parent():
		get_parent().move_child(self, -1)
	for w in get_tree().get_nodes_in_group("os_windows"):
		if w != self:
			w.set_active(false)
	set_active(true)
	focused.emit()


func set_active(v: bool) -> void:
	if active != v:
		active = v
		queue_redraw()


func _enter_tree() -> void:
	add_to_group("os_windows")


func _process(delta: float) -> void:
	# paranoia: titles occasionally corrupt for a moment
	if Config.corruption > 0.45 and not Config.value("reduce_effects", false):
		_glitch_t -= delta
		if _glitch_t <= 0.0:
			if randf() < Config.corruption * 0.08:
				_glitch_title = _corrupt(title)
				_glitch_t = randf_range(0.15, 0.6)
			else:
				_glitch_title = ""
				_glitch_t = randf_range(0.5, 2.0)
			queue_redraw()


func _corrupt(s: String) -> String:
	var pool := ["she", "watching", "why", "ophia", "????", "help", "liar", "stay"]
	if randf() < 0.4:
		return pool[randi() % pool.size()]
	var out := ""
	for c in s:
		var glyphs := "#%@&*"
		out += glyphs[randi() % glyphs.length()] if randf() < 0.3 else c
	return out


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sh := Config.SHADOW if Config.corruption < 0.5 else Config.SHADOW.lerp(Color("#3a0505"), Config.corruption)
	draw_rect(Rect2(Vector2(3, 3), size), sh)
	draw_rect(r, Config.PANEL)
	var bar := Rect2(0, 0, size.x, TITLE_H)
	draw_rect(bar, Config.accent if active else Config.PANEL2)
	var fg := Config.BG if active else Config.DIM
	var label := "%02d / %s" % [number, _glitch_title if _glitch_title != "" else title]
	draw_string(Config.font, Vector2(4, 9), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 9, fg)
	# window controls
	if closable:
		draw_string(Config.font, Vector2(size.x - 10, 9), "x", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fg)
	draw_string(Config.font, Vector2(size.x - 20, 9), "_", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fg)
	draw_rect(r, Config.LINE, false, 1.0)
	draw_line(Vector2(0, TITLE_H), Vector2(size.x, TITLE_H), Config.LINE, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			bring_to_front()
			if event.position.y <= TITLE_H:
				if closable and event.position.x >= size.x - 12:
					close()
				elif event.position.x >= size.x - 22 and event.position.x < size.x - 12:
					hide()
					Sfx.play("click")
				else:
					_dragging = true
					_drag_off = event.position
			accept_event()
		else:
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var p: Vector2 = position + event.position - _drag_off
		var vp := get_viewport_rect().size
		position = Vector2(clampf(p.x, -size.x + 40, vp.x - 40), clampf(p.y, 0, vp.y - 30)).round()
		accept_event()


func close() -> void:
	hide()
	Sfx.play("click")
	closed.emit()
