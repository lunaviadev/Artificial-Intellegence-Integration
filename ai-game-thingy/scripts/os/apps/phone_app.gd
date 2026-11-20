class_name PhoneApp
extends VBoxContainer
## phone: Ophia's messenger. Bubbles arrive one at a time with realistic typing time,
## your texts get delivered/read receipts and tapbacks, reply chips are tone-coded,
## and between choices you can text her freely (limited per day).

signal sent(text: String, chip_intent: String)
signal left_on_read
signal done

const SIZE := Vector2(186, 300)
const BUBBLE_W := 132
const TONES := {
	"soft": ["<3", "PINK"], "honest": ["..", "LINE"], "push": ["!", "ACID"], "cold": ["x", "RED"],
}
const REACT_GLYPH := {"heart": "♥", "haha": "haha", "sad": ";-;", "!!": "!!", "?": "?"}

var _status: Label
var _scroll: ScrollContainer
var _thread: VBoxContainer
var _chips: VBoxContainer
var _input: LineEdit
var _send: Button
var _footer: Label
var _leave: Button
var _continue: Button
var replies_left := 0
var free_texts_left := 0
var free_mode := false
var _accepting := false
var _typing_play := false
var _typing_gen := false
var _t := 0.0
var _last_receipt: Label


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	add_child(head)
	var name_l := Label.new()
	name_l.text = "ophia ♥"
	name_l.add_theme_color_override("font_color", Config.PINK)
	head.add_child(name_l)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Config.DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text = "online"
	head.add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(SIZE.x, 170)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_thread = VBoxContainer.new()
	_thread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thread.add_theme_constant_override("separation", 2)
	_scroll.add_child(_thread)
	_chips = VBoxContainer.new()
	_chips.add_theme_constant_override("separation", 1)
	_chips.custom_minimum_size = Vector2(SIZE.x, 52)
	add_child(_chips)
	var row := HBoxContainer.new()
	add_child(row)
	_input = LineEdit.new()
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.placeholder_text = "type anything..."
	_input.max_length = 160
	_input.text_submitted.connect(func(_x): _on_send())
	row.add_child(_input)
	_send = Button.new()
	_send.text = "send"
	_send.pressed.connect(_on_send)
	row.add_child(_send)
	var foot := HBoxContainer.new()
	add_child(foot)
	_footer = Label.new()
	_footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_theme_color_override("font_color", Config.DIM)
	foot.add_child(_footer)
	_leave = Button.new()
	_leave.text = "leave on read"
	_leave.pressed.connect(_on_leave)
	foot.add_child(_leave)
	_continue = Button.new()
	_continue.text = "continue >"
	_continue.visible = false
	_continue.pressed.connect(_on_continue)
	foot.add_child(_continue)
	_set_input(false)


func _ready() -> void:
	GF.typing_changed.connect(func(v): _typing_gen = v)


func _speed() -> float:
	return float(Config.value("text_speed", 1.0))


func _on_leave() -> void:
	if _accepting:
		_accepting = false
		_set_input(false)
		left_on_read.emit()


func _on_continue() -> void:
	Sfx.play("click")
	done.emit()


func _process(delta: float) -> void:
	_t += delta
	if _typing_play or _typing_gen:
		_status.text = "typing" + ".".repeat(int(_t * 3) % 4)
		_status.add_theme_color_override("font_color", Config.ACID)
	else:
		_status.add_theme_color_override("font_color", Config.DIM)
		if Config.corruption > 0.55 and randf() < 0.004 and not Config.value("reduce_effects", false):
			_status.text = ["last seen 3:14am", "watching", "online", "are you there"][randi() % 4]
		elif not _status.text.begins_with("last") and _status.text.begins_with("typing"):
			_status.text = "online"


# ------------------------------------------------------------------ interlude control

func begin(replies: int, system_note: String = "") -> void:
	set_free_mode(false)
	replies_left = replies
	_continue.visible = false
	_leave.visible = true
	add_divider("%s . day %d" % [GS.slot_name(), GS.day])
	if system_note != "":
		add_system(system_note)
	_update_footer()


func finish() -> void:
	_set_input(false)
	_leave.visible = false
	_continue.visible = true
	_footer.text = "she's quiet now"


## Between choices you can text her yourself (budget per day).
func set_free_mode(on: bool, budget: int = 0) -> void:
	free_mode = on
	if on:
		free_texts_left = budget
		_continue.visible = false
		_leave.visible = false
		_clear_chips()
		_accepting = budget > 0
		_input.editable = budget > 0
		_send.disabled = budget <= 0
		_input.placeholder_text = "text her..." if budget > 0 else "(she's busy. no more texts today)"
		_footer.text = "texts today: %d" % budget
	else:
		_input.placeholder_text = "type anything..."


# ------------------------------------------------------------------ messages

func add_divider(text: String) -> void:
	var l := Label.new()
	l.text = "-- %s --" % text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Config.FAINT)
	_thread.add_child(l)
	_scroll_down()


func add_system(text: String) -> void:
	if text == "":
		return
	var l := Label.new()
	l.text = PixelFont.sanitize(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = SIZE.x - 12
	l.add_theme_color_override("font_color", Config.ACID)
	_thread.add_child(l)
	_scroll_down()


## Play Ophia's burst: typing time scales with each bubble's length; paranoid typing stutters.
func play_turn(turn: Dictionary) -> void:
	if turn.get("react", "none") != "none" and _last_receipt:
		_last_receipt.text = "read  " + REACT_GLYPH.get(turn.react, "")
		_last_receipt.add_theme_color_override("font_color", Config.PINK)
	var bubbles: Array = turn.get("messages", [])
	for i in bubbles.size():
		var b: String = bubbles[i]
		_typing_play = true
		var t := clampf(0.35 + b.length() * 0.035, 0.5, 2.4) * _speed()
		if GS.s.paranoia >= 55 and randf() < 0.35:
			# starts typing, stops, starts again
			await _wait(t * 0.6)
			_typing_play = false
			await _wait(0.8 * _speed())
			_typing_play = true
		await _wait(t)
		_typing_play = false
		add_ophia(b)
		if i < bubbles.size() - 1:
			await _wait(0.25 * _speed())


func add_ophia(text: String) -> void:
	_bubble(text, false)
	Sfx.play("ping")


## Your text; returns its receipt label ("sent" -> "read").
func add_me(text: String, tag: String = "") -> Label:
	_bubble(text, true)
	var l := Label.new()
	l.text = "sent" + ("   " + tag if tag != "" else "")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_color_override("font_color", Config.FAINT)
	_thread.add_child(l)
	_last_receipt = l
	Sfx.play("send")
	_scroll_down()
	return l


func mark_read(receipt: Label, tag: String) -> void:
	if receipt and is_instance_valid(receipt):
		receipt.text = "read" + ("   " + tag if tag != "" else "")
		receipt.add_theme_color_override("font_color", Config.DIM)


func _bubble(text: String, mine: bool) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END if mine else BoxContainer.ALIGNMENT_BEGIN
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.anti_aliasing = false
	sb.set_content_margin_all(3)
	if mine:
		sb.bg_color = Config.accent
	else:
		sb.bg_color = Config.PANEL2
		sb.border_color = Config.accent
		sb.border_width_left = 2
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = PixelFont.sanitize(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = mini(BUBBLE_W, int(Config.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x) + 2)
	if mine:
		l.add_theme_color_override("font_color", Config.BG)
	elif Config.corruption > 0.7 and not Config.value("reduce_effects", false):
		l.add_theme_color_override("font_color", Config.LINE.lerp(Config.RED, 0.4))
	p.add_child(l)
	row.add_child(p)
	_thread.add_child(row)
	if _thread.get_child_count() > 120:
		_thread.get_child(0).queue_free()
	_scroll_down()


func _scroll_down() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _wait(sec: float) -> void:
	await get_tree().create_timer(maxf(sec, 0.01), true, false, true).timeout


# ------------------------------------------------------------------ replying

## Wait for a reply with tone-coded chips on offer.
func ask(chips: Array) -> void:
	_clear_chips()
	for c in chips:
		var tone: String = c.get("tone", "honest")
		var info: Array = TONES.get(tone, TONES.honest)
		var b := Button.new()
		b.text = "%s  %s" % [info[0], c.text]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(SIZE.x, 12)
		b.tooltip_text = "%s reply" % tone
		var col: Color = {"PINK": Config.PINK, "LINE": Config.LINE, "ACID": Config.ACID, "RED": Config.RED}[info[1]]
		b.add_theme_color_override("font_color", col)
		b.pressed.connect(_on_chip.bind(c.text, c.intent))
		_chips.add_child(b)
	_accepting = true
	_set_input(true)
	_input.grab_focus()


func _on_chip(text: String, intent: String) -> void:
	if not _accepting:
		return
	_accepting = false
	_set_input(false)
	sent.emit(text, intent)


func _on_send() -> void:
	var t := _input.text.strip_edges()
	if not _accepting or t == "":
		return
	_input.text = ""
	if free_mode:
		free_texts_left -= 1
		_footer.text = "texts today: %d" % free_texts_left
		_accepting = false
		_input.editable = false
		_send.disabled = true
	else:
		_accepting = false
		_set_input(false)
	sent.emit(t, "")


func reopen_free() -> void:
	if free_mode:
		set_free_mode(true, free_texts_left)


func _set_input(v: bool) -> void:
	_input.editable = v
	_send.disabled = not v
	_leave.disabled = not v
	for c in _chips.get_children():
		c.disabled = not v
	if not v:
		_clear_chips()


func _clear_chips() -> void:
	for c in _chips.get_children():
		c.queue_free()


func used_reply() -> void:
	replies_left -= 1
	_update_footer()


func _update_footer() -> void:
	_footer.text = "replies: %d" % replies_left
