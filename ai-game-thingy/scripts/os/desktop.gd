extends Control
## ♡OS desktop: wallpaper, icons, taskbar, window manager, toasts and paranoia effects.
## The game loop itself lives in Flow (scripts/core/flow.gd).

const TASKBAR_H := 14
const ICONS := [["room", "room.cam"], ["phone", "phone"], ["todo", "TODO.exe"], ["vitals", "vitals"],
	["chirp", "chirp"], ["bazaar", "bazaar"], ["diary", "diary.txt"], ["taskmgr", "taskmgr"], ["settings", "settings"]]

var windows := {}
var room: RoomCam
var vitals: VitalsApp
var todo: TodoApp
var phone: PhoneApp
var event_popup: EventPopup
var text_views := {}
var overlays: Overlays
var flow: Flow
var _win_layer: Control
var _toasts: VBoxContainer
var _glitch: ColorRect
var _taskbar_label: Label
var _fake_t := 20.0
var _ghost_t := 30.0
var _t := 0.0


func _ready() -> void:
	theme = Config.theme
	size = get_viewport_rect().size
	_build_icons()
	_win_layer = Control.new()
	_win_layer.size = size
	_win_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_win_layer)
	_build_windows()
	_build_taskbar()
	_toasts = VBoxContainer.new()
	_toasts.position = Vector2(52, 200)
	_toasts.size = Vector2(212, size.y - TASKBAR_H - 204)
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	_glitch = ColorRect.new()
	_glitch.size = size
	_glitch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/glitch.gdshader")
	_glitch.material = gm
	_glitch.visible = false
	add_child(_glitch)
	overlays = Overlays.new()
	add_child(overlays)
	GS.stats_changed.connect(func(_d): _refresh_views())
	GS.feed_changed.connect(_refresh_views)
	GS.time_changed.connect(_refresh_views)
	Mem.changed.connect(_refresh_views)
	Telemetry.entry_added.connect(func(_e): _refresh_text("taskmgr"))
	Config.palette_changed.connect(queue_redraw)
	flow = Flow.new()
	flow.desk = self
	add_child(flow)
	if not get_tree().root.has_meta("test_mode"):
		flow.boot()


# ------------------------------------------------------------------ building

func _build_icons() -> void:
	var y := 8
	for ic in ICONS:
		var b := Button.new()
		b.flat = true
		b.text = ""
		b.position = Vector2(4, y)
		b.size = Vector2(40, 32)
		b.tooltip_text = ic[1]
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		b.pressed.connect(open_app.bind(ic[0]))
		b.set_meta("icon", ic)
		b.draw.connect(_draw_icon.bind(b))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		add_child(b)
		y += 36


func _draw_icon(b: Button) -> void:
	var ic: Array = b.get_meta("icon")
	var hover := b.is_hovered()
	var c := Config.accent if hover else Config.LINE
	var box := Rect2(12, 2, 16, 16)
	b.draw_rect(Rect2(box.position + Vector2(2, 2), box.size), Config.SHADOW)
	b.draw_rect(box, Config.BG)
	b.draw_rect(box, c, false, 1.0)
	var glyph: String = {"room": "[*]", "phone": "<3", "todo": "=", "vitals": "%", "chirp": "@", "bazaar": "$",
		"diary": "~", "taskmgr": "#", "settings": "*"}.get(ic[0], "?")
	var gw := Config.font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	b.draw_string(Config.font, Vector2(20 - gw / 2.0, 14), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, c)
	var lw := Config.font.get_string_size(ic[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	if hover:
		b.draw_rect(Rect2(20 - lw / 2.0 - 1, 20, lw + 2, 10), Config.accent)
	b.draw_string(Config.font, Vector2(20 - lw / 2.0, 28), ic[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.BG if hover else Config.LINE)


func _win(id: String, title: String, num: int, content: Control, pos: Vector2, start_open: bool = true) -> OsWindow:
	var w := OsWindow.new(title, num, content.custom_minimum_size)
	w.body.add_child(content)
	w.position = pos
	w.visible = start_open
	_win_layer.add_child(w)
	windows[id] = w
	return w


func _build_windows() -> void:
	room = RoomCam.new()
	_win(("room"), "room.cam", 1, room, Vector2(50, 6))
	vitals = VitalsApp.new()
	_win("vitals", "vitals", 2, vitals, Vector2(272, 6))
	todo = TodoApp.new()
	_win("todo", "TODO.exe", 3, todo, Vector2(272, 136))
	phone = PhoneApp.new()
	_win("phone", "phone", 4, phone, Vector2(444, 6))
	var i := 5
	for k in [["chirp", "chirp"], ["bazaar", "bazaar"], ["diary", "diary.txt"], ["taskmgr", "taskmgr"], ["memories", "memories.dat"]]:
		var tv := TextApps.make(k[0], Vector2(250, 200))
		text_views[k[0]] = tv
		var w := _win(k[0], k[1], i, tv, Vector2(70 + (i - 5) * 18, 30 + (i - 5) * 14), false)
		w.visibility_changed.connect(func():
			if w.visible:
				TextApps.render(tv))
		i += 1
	var settings := _settings_app()
	_win("settings", "settings", 10, settings, Vector2(160, 90), false)
	event_popup = EventPopup.new()
	var ew := _win("event", "!! event", 11, event_popup, Vector2(140, 60), false)
	ew.closable = false


func _settings_app() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(200, 90)
	var fx := Button.new()
	fx.toggle_mode = true
	fx.button_pressed = Config.value("reduce_effects", false)
	fx.text = "reduce glitch effects"
	fx.toggled.connect(func(on): Config.data["reduce_effects"] = on)
	v.add_child(fx)
	var vol := HSlider.new()
	vol.min_value = -40
	vol.max_value = 0
	vol.value = Sfx.volume_db
	vol.custom_minimum_size = Vector2(200, 10)
	vol.value_changed.connect(func(x): Sfx.volume_db = x)
	var vl := Label.new()
	vl.text = "volume"
	v.add_child(vl)
	v.add_child(vol)
	var save := Button.new()
	save.text = "save now"
	save.pressed.connect(func():
		GS.save()
		toast("saved."))
	v.add_child(save)
	var keys := Label.new()
	keys.text = "F3 taskmgr  ctrl+M memories  F12 screenshot"
	keys.add_theme_color_override("font_color", Config.DIM)
	v.add_child(keys)
	return v


func _build_taskbar() -> void:
	var bar := Control.new()
	bar.position = Vector2(0, size.y - TASKBAR_H)
	bar.size = Vector2(size.x, TASKBAR_H)
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Config.PANEL)
		bar.draw_line(Vector2(0, 0), Vector2(bar.size.x, 0), Config.accent, 1.0)
		bar.draw_rect(Rect2(0, 1, 34, TASKBAR_H - 1), Config.accent)
		bar.draw_string(Config.font, Vector2(5, 10), "♡OS", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.BG))
	Config.palette_changed.connect(bar.queue_redraw)
	add_child(bar)
	_taskbar_label = Label.new()
	_taskbar_label.position = Vector2(40, 1)
	_taskbar_label.size = Vector2(size.x - 44, 12)
	_taskbar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar.add_child(_taskbar_label)
	var hint := Label.new()
	hint.position = Vector2(40, 1)
	hint.text = "ophia.exe running"
	hint.add_theme_color_override("font_color", Config.DIM)
	bar.add_child(hint)


# ------------------------------------------------------------------ public

func open_app(id: String) -> void:
	if id == "memories" or windows.has(id):
		var w: OsWindow = windows[id]
		if w.visible and id != "phone" and id != "room":
			w.close()
		else:
			w.open_at(w.position)
			if text_views.has(id):
				TextApps.render(text_views[id])
		Sfx.play("click")


func show_window(id: String) -> void:
	var w: OsWindow = windows[id]
	w.open_at(w.position)


func hide_window(id: String) -> void:
	(windows[id] as OsWindow).hide()


func toast(text: String, col: Color = Config.LINE, secs: float = 3.5) -> void:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Config.BG
	sb.border_color = col
	sb.set_border_width_all(1)
	sb.set_content_margin_all(3)
	sb.anti_aliasing = false
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = PixelFont.sanitize(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 192
	l.add_theme_color_override("font_color", col)
	p.add_child(l)
	_toasts.add_child(p)
	if _toasts.get_child_count() > 5:
		_toasts.get_child(0).queue_free()
	var tw := p.create_tween()
	tw.tween_interval(secs)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


func flash_deltas(d: Dictionary) -> void:
	if d.is_empty():
		return
	var parts := []
	for k in d:
		if k == "paranoia" and not GS.flag("paranoia_seen"):
			continue
		parts.append("%s %s%d" % [k, "+" if d[k] > 0 else "", d[k]])
	if parts.size() > 0:
		toast("  ".join(parts), Config.DIM, 2.5)


func _refresh_views() -> void:
	for k in text_views:
		if (windows[k] as OsWindow).visible:
			TextApps.render(text_views[k])
	_update_taskbar()


func _refresh_text(k: String) -> void:
	if windows.has(k) and (windows[k] as OsWindow).visible:
		TextApps.render(text_views[k])


func _update_taskbar() -> void:
	if _taskbar_label == null:
		return
	var d := "DAY %02d/%02d  %s  $%d" % [GS.day, GS.days_total(), GS.slot_name().to_upper(), GS.s.money]
	if Config.corruption > 0.6 and randf() < 0.1 and not Config.value("reduce_effects", false):
		d = "DAY ??/??  %s  $%d" % [["3:14AM", "NOW", "STAY"][randi() % 3], GS.s.money]
	_taskbar_label.text = d + "  " + ("AI:" + Ollama.model if Ollama.online else "AI:OFFLINE")


# ------------------------------------------------------------------ paranoia fx + input

func _process(delta: float) -> void:
	_t += delta
	var reduce: bool = Config.value("reduce_effects", false)
	var amt := clampf((Config.corruption - 0.3) / 0.7, 0.0, 1.0)
	amt = amt * amt * (0.35 if reduce else 1.0)
	_glitch.visible = amt > 0.02
	(_glitch.material as ShaderMaterial).set_shader_parameter("amount", amt)
	if int(_t * 2.0) != int((_t - delta) * 2.0):
		_update_taskbar()
	if flow.in_play() and not reduce:
		if GS.s.paranoia >= 55:
			_fake_t -= delta
			if _fake_t <= 0:
				_fake_t = randf_range(18, 40) * (1.5 - Config.corruption)
				var fakes := ["ophia: are you there", "ophia: who was that", "1 new message", "ophia: i saw that", "ophia: don't lie to me", "(1) unread"]
				toast(fakes[randi() % fakes.size()], Config.RED, 2.0)
				Sfx.play("glitch")
		if GS.s.paranoia >= 75:
			_ghost_t -= delta
			if _ghost_t <= 0:
				_ghost_t = randf_range(25, 50)
				_ghost_window()


func _ghost_window() -> void:
	var l := Label.new()
	l.text = "she's watching"
	var g := OsWindow.new("ophia.exe", 99, Vector2(120, 30))
	g.body.add_child(l)
	g.position = Vector2(randf_range(60, 460), randf_range(20, 260)).round()
	_win_layer.add_child(g)
	g.bring_to_front()
	var tw := g.create_tween()
	tw.tween_interval(0.9)
	tw.tween_callback(g.queue_free)


func _draw() -> void:
	# wallpaper: near-black, grid, halftone gradient, giant outlined wordmark
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Config.BG)
	for x in range(0, int(w), 32):
		draw_line(Vector2(x, 0), Vector2(x, h), Color(Config.FAINT, 0.35), 1.0)
	for y in range(0, int(h), 32):
		draw_line(Vector2(0, y), Vector2(w, y), Color(Config.FAINT, 0.35), 1.0)
	for y in range(0, int(h), 6):
		for x in range(0, int(w), 6):
			var g := float(x) / w * 0.6 + float(y) / h * 0.4
			var r := int(g * 3.0)
			if r > 0:
				draw_rect(Rect2(x, y, r, r), Color(Config.accent, 0.08 + 0.05 * r))
	PixelFont.draw_big(self, Vector2(50, h - 70), "CUTE", 6, Color(Config.LINE, 0.07))
	PixelFont.draw_big(self, Vector2(50, h - 22), "PARANOIA", 6, Color(Config.accent, 0.12))
	draw_string(Config.font, Vector2(w - 150, h - 20), "♡OS // build day %02d" % GS.day, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.FAINT)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("telemetry"):
		open_app("taskmgr")
	elif event.is_action_pressed("memories"):
		open_app("memories")
	elif event.is_action_pressed("screenshot"):
		screenshot("shot")


func screenshot(name: String) -> String:
	var img := get_viewport().get_texture().get_image()
	var path := Config.output_dir("media").path_join("%s_%s.png" % [name, Time.get_datetime_string_from_system().replace(":", "-")])
	img.save_png(path)
	toast("screenshot saved", Config.ACID, 1.5)
	return path
