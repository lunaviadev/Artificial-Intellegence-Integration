class_name EventPopup
extends VBoxContainer
## Event window: Ophia's face inset, typewriter story text, and tagged choice cards.
## `chosen` emits the choice index; `acknowledged` after the result is read.

signal chosen(index: int)
signal acknowledged

const SIZE := Vector2(320, 184)

var _face: TextureRect
var _text: RichTextLabel
var _buttons: VBoxContainer
var _typing := false


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	add_theme_constant_override("separation", 4)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	add_child(top)
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Config.PANEL2
	sb.border_color = Config.accent
	sb.set_border_width_all(1)
	sb.set_content_margin_all(1)
	sb.anti_aliasing = false
	frame.add_theme_stylebox_override("panel", sb)
	top.add_child(frame)
	_face = TextureRect.new()
	_face.custom_minimum_size = Vector2(64, 64)
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(_face)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.custom_minimum_size = Vector2(SIZE.x - 72, 112)
	_text.scroll_following = true
	top.add_child(_text)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 2)
	add_child(_buttons)


func _set_face() -> void:
	var at := AtlasTexture.new()
	at.atlas = Art.ophia(GS.mood)
	at.region = Rect2(50, 44, 64, 64)
	_face.texture = at
	_face.modulate = RoomCam.MOOD_FX.get(GS.mood, RoomCam.MOOD_FX.neutral).tint if not Art.has_own_sprite(GS.mood) else Color.WHITE


func show_event(e: Dictionary) -> void:
	_set_face()
	var body := ""
	for line in str(e.get("text", "")).split("\n"):
		if line.begins_with("ophia:"):
			body += "[color=#%s]ophia:[/color]%s\n" % [Config.accent.to_html(false), line.substr(6)]
		else:
			body += "[color=#%s]%s[/color]\n" % [Config.DIM.to_html(false), line]
	_text.text = body
	_typewriter()
	_clear()
	var i := 0
	for c in e.get("choices", []):
		var b := Button.new()
		var tag := _tag(c)
		b.text = "%d  %s   %s" % [i + 1, str(c.label), tag[0]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(SIZE.x, 13)
		b.add_theme_color_override("font_color", tag[1])
		b.pressed.connect(_pick.bind(i))
		_buttons.add_child(b)
		i += 1


## A small read on what a choice is like, without spoiling the numbers.
func _tag(c: Dictionary) -> Array:
	if c.has("phone"):
		return ["[text her]", Config.ACID]
	var fx: Dictionary = c.get("effects", {})
	if int(fx.get("money", 0)) > 0:
		return ["[$]", Config.LINE]
	var score := int(fx.get("affection", 0)) - int(fx.get("paranoia", 0)) - int(fx.get("stress", 0)) / 2
	if score >= 2:
		return ["[kind]", Config.PINK]
	if score <= -4:
		return ["[risky]", Config.RED]
	return ["", Config.LINE]


func _typewriter() -> void:
	_typing = true
	_text.visible_characters = 0
	var total := _text.get_total_character_count()
	var speed := 70.0 / maxf(0.05, float(Config.value("text_speed", 1.0)))
	var shown := 0.0
	while shown < total and _typing:
		await get_tree().process_frame
		shown += speed * get_process_delta_time()
		_text.visible_characters = int(shown)
		if int(shown) % 4 == 0:
			Sfx.play("type")
	_text.visible_characters = -1
	_typing = false


func show_result(text: String) -> void:
	_typing = false
	_text.visible_characters = -1
	_text.text = _text.text + "\n[color=#%s]> %s[/color]" % [Config.ACID.to_html(false), PixelFont.sanitize(text)]
	_set_face()
	_clear()
	var b := Button.new()
	b.text = "ok"
	b.custom_minimum_size = Vector2(60, 13)
	b.pressed.connect(func(): acknowledged.emit())
	_buttons.add_child(b)


func _clear() -> void:
	for c in _buttons.get_children():
		c.queue_free()


func _pick(i: int) -> void:
	Sfx.play("click")
	_typing = false
	for c in _buttons.get_children():
		c.disabled = true
	chosen.emit(i)
