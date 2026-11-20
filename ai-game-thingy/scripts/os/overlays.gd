class_name Overlays
extends Control
## Full-screen layers: boot + content warning + naming, day splash, ending sequence.

signal boot_done(mode: String, name: String)
signal splash_done
signal ending_done

var _page_signal := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	size = get_viewport_rect().size


func _clear() -> void:
	for c in get_children():
		c.queue_free()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _layer(alpha: float = 1.0) -> ColorRect:
	_clear()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(Config.BG, alpha)
	bg.size = get_viewport_rect().size
	add_child(bg)
	return bg


func _label(text: String, pos: Vector2, fsize: int = 9, col: Color = Config.LINE, width: float = -1) -> Label:
	if fsize > 9:
		# the bitmap font doesn't scale by font size, so render at 9px and scale the node by an integer
		var big := Control.new()
		big.position = pos
		big.scale = Vector2.ONE * maxi(1, fsize / 9)
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(big)
		var bl := Label.new()
		bl.text = text
		bl.add_theme_color_override("font_color", col)
		big.add_child(bl)
		return bl
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	if width > 0:
		l.custom_minimum_size.x = width
		l.size.x = width
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(l)
	return l


func _button(text: String, pos: Vector2, w: float = 120) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.custom_minimum_size = Vector2(w, 14)
	b.theme = Config.theme
	add_child(b)
	return b


# ------------------------------------------------------------------ boot

func run_boot() -> void:
	_layer()
	var lines := ["♡OS bios v0.14 (c) nobody", "memory test ... 8192 MB ok", "mounting /home/ophia ... ok",
		"loading ophia.exe ...", "  personality ......... ok", "  memories ............ ok",
		"  ollama link ......... %s" % ("searching" if not Ollama.checked else ("ok" if Ollama.online else "OFFLINE (rulebook mode)"))]
	var y := 20.0
	for l in lines:
		_label(l, Vector2(20, y), 9, Config.DIM)
		y += 11
		Sfx.play("type")
		await get_tree().create_timer(0.09).timeout
	await Ollama.wait_ready()
	_label("ollama: %s" % (("%s via ollama %s" % [Ollama.model, Ollama.version]) if Ollama.online else Ollama.offline_reason), Vector2(20, y), 9, Config.ACID if Ollama.online else Config.RED)
	await get_tree().create_timer(0.5).timeout
	_content_warning()


func _content_warning() -> void:
	_layer()
	_label("CONTENT WARNING", Vector2(40, 40), 18, Config.RED)
	_label("CUTE ♡ CUTE ♡ PARANOIA ♡ is a dark relationship sim. it depicts depression, anxiety, paranoia, burnout, emotional dependency and implied self-harm. some endings are bleak.\n\nophia's texts are written live by a local AI model with memory. it is fiction, and it can say unexpected things.\n\nif you are struggling, please reach out to someone you trust or a local helpline (findahelpline.com).", Vector2(40, 70), 9, Config.LINE, 560)
	var b := _button("i understand", Vector2(40, 210))
	var r := _button("reduce flashing/glitch effects: %s" % ("on" if Config.value("reduce_effects", false) else "off"), Vector2(170, 210), 240)
	r.pressed.connect(func():
		Config.data["reduce_effects"] = not Config.value("reduce_effects", false)
		r.text = "reduce flashing/glitch effects: %s" % ("on" if Config.value("reduce_effects", false) else "off"))
	await b.pressed
	Sfx.play("click")
	_name_screen()


func _name_screen() -> void:
	_layer()
	_label("CUTE ♡ CUTE ♡", Vector2(40, 60), 27, Config.PINK)
	_label("PARANOIA ♡", Vector2(40, 90), 27, Config.RED)
	_label("you live with your girlfriend ophia, an indie game dev.\nshe has 14 days to make rent. she is not okay. keep her afloat.", Vector2(40, 130), 9, Config.LINE, 520)
	_label("what's your name? (ophia uses she/her for you)", Vector2(40, 168), 9, Config.DIM)
	var e := LineEdit.new()
	e.theme = Config.theme
	e.position = Vector2(40, 180)
	e.custom_minimum_size = Vector2(160, 14)
	e.max_length = 14
	e.text = GS.player_name
	add_child(e)
	var start := _button("start new run", Vector2(40, 204))
	var cont: Button = null
	if GS.has_save():
		cont = _button("continue saved run", Vector2(170, 204), 140)
	var mode := ""
	while mode == "":
		var res: Array = await _first_of([start.pressed, cont.pressed if cont else null, e.text_submitted])
		mode = "continue" if res[0] == 1 else "new"
	Sfx.play("good")
	var nm := PixelFont.sanitize(e.text.strip_edges()).left(14)
	_clear()
	boot_done.emit(mode, nm if nm != "" else "June")


## Await whichever signal fires first; returns [index].
func _first_of(signals: Array) -> Array:
	var state := {"i": -1}
	var sigs := []
	for i in signals.size():
		var s: Variant = signals[i]
		if s == null:
			continue
		var cb := func(_a = null):
			if state.i < 0:
				state.i = i
		(s as Signal).connect(cb, CONNECT_ONE_SHOT)
		sigs.append([s, cb])
	while state.i < 0:
		await get_tree().process_frame
	for p in sigs:
		if (p[0] as Signal).is_connected(p[1]):
			(p[0] as Signal).disconnect(p[1])
	return [state.i]


# ------------------------------------------------------------------ day splash

func day_splash() -> void:
	_layer(1.0)
	Sfx.play("day")
	var rent := GS.next_rent()
	_label("DAY %02d" % GS.day, Vector2(40, 120), 54, Config.LINE)
	_label("/ %02d" % GS.days_total(), Vector2(250, 147), 27, Config.FAINT)
	var sub := "%d days left." % (GS.days_total() - GS.day + 1)
	if not rent.is_empty():
		sub += "  rent $%d due day %d." % [rent.amount, rent.day]
	_label(sub, Vector2(42, 184), 9, Config.ACID)
	_label("♡OS", Vector2(560, 330), 18, Config.accent)
	await get_tree().create_timer(1.6, true, false, true).timeout
	_clear()
	splash_done.emit()


# ------------------------------------------------------------------ ending

func show_ending(id: String, final_text: String, seen: Array) -> void:
	var e: Dictionary = Story.endings().get(id, {"title": id, "pages": ["..."]})
	_layer()
	var cg := Art.cg(id)
	if cg:
		var tr := TextureRect.new()
		tr.texture = cg
		tr.size = get_viewport_rect().size
		tr.modulate = Color(1, 1, 1, 0.45)
		add_child(tr)
	else:
		var ph := _label("[ CG: art/cg/%s.png ]" % id, Vector2(380, 20), 9, Config.FAINT)
		ph.name = "cg_hint"
	_label(e.get("tag", "").to_upper(), Vector2(40, 40), 9, Config.ACID)
	_label(str(e.get("title", id)), Vector2(40, 54), 27, Config.PINK if Story.ending_kind(id) == "good" else Config.RED)
	var body := _label("", Vector2(40, 100), 9, Config.LINE, 540)
	var next := _button("next >", Vector2(40, 300), 80)
	for page in e.get("pages", []):
		body.text = page
		await next.pressed
		Sfx.play("click")
	body.text = "a text from ophia:\n\n" + final_text
	body.add_theme_color_override("font_color", Config.accent)
	await next.pressed
	body.text = "endings found: %d / %d\n\n%s" % [seen.size(), Story.endings().size(), ", ".join(seen)]
	body.add_theme_color_override("font_color", Config.LINE)
	next.text = "new run"
	await next.pressed
	_clear()
	ending_done.emit()
