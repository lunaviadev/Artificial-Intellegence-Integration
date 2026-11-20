class_name TodoApp
extends VBoxContainer
## TODO.exe: the day's actions as cards. Each card previews its effects; hovering shows
## what Ophia thinks of it right now. Choosing one is how the story moves forward.

signal action_chosen(id: String)

const SIZE := Vector2(150, 190)
const LABELS := {"progress": "dev", "polish": "pol", "hype": "hype", "fans": "fans", "money": "$", "affection": "<3",
	"stress": "str", "motivation": "mot", "paranoia": "par"}
## Stats where going up is bad for her.
const BAD_UP := ["stress", "paranoia"]
## Ophia's take on each option: [when she's okay, when she's struggling].
const TAKES := {
	"code": ["i can fix the jump thing. probably.", "my brain is soup. but ok."],
	"draw": ["sprite time >:3", "everything i draw looks wrong today"],
	"playtest": ["play it and be mean. no, be nice", "if you're bored just say"],
	"stream": ["chat's been nice lately", "i don't want people looking at me"],
	"jam": ["48 hours of pure chaos? yes", "everyone's going to be better than me"],
	"cuddle": ["...yes please", "please. just. yes"],
	"cook": ["i'll supervise. by eating", "i'm not hungry. (i am)"],
	"outside": ["the sun? in this economy?", "people will look at me"],
	"nap": ["5 minutes. 50 minutes", "i won't sleep. i'll just lie there"],
	"meds": ["fine, fine", "i don't need them. (i do)"],
	"game_night": ["co-op? i'll carry you", "can we play something stupid"],
	"chores": ["you don't have to... (please do)", "i'm sorry it's such a mess"],
	"reviews": ["one peek", "don't let me. let me."],
	"doomscroll": ["just checking something", "i need to know what they're saying"],
	"all_nighter": ["i'm in the zone", "i can sleep when it's done"],
	"check_phone": ["(she doesn't know you're thinking this)", "(she doesn't know you're thinking this)"],
	"release": ["hold my hand when i click it", "what if nobody plays it"],
}

var _list: VBoxContainer
var _hint: RichTextLabel
var _head: Label
var _locked := false


class Card extends Control:
	var action := {}
	var blocked := ""
	var locked := false
	var hovered := false
	signal picked(id: String)

	func _init() -> void:
		custom_minimum_size = Vector2(140, 20)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func():
			hovered = true
			queue_redraw())
		mouse_exited.connect(func():
			hovered = false
			queue_redraw())

	func enabled() -> bool:
		return blocked == "" and not locked

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and enabled():
			picked.emit(action.id)
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var hot := hovered and enabled()
		var ship: bool = action.id == "release"
		draw_rect(r, (Config.accent if hot else (Color(Config.ACID, 0.15) if ship else Config.PANEL2)) if enabled() else Config.PANEL)
		draw_rect(r, Config.LINE if enabled() else Config.FAINT, false, 1.0)
		var fg := Config.BG if hot else (Config.LINE if enabled() else Config.FAINT)
		draw_string(Config.font, Vector2(4, 9), ("> " if enabled() else "  ") + str(action.label), HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 9, Config.ACID if ship and not hot else fg)
		if blocked != "":
			draw_string(Config.font, Vector2(4, 18), "(%s)" % blocked, HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 9, Config.FAINT)
			return
		var x := 4.0
		for tok in TodoApp.preview(action):
			var c: Color = tok[1]
			if hot:
				c = Config.BG
			draw_string(Config.font, Vector2(x, 18), tok[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, c)
			x += Config.font.get_string_size(tok[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 4
			if x > size.x - 10:
				break


## [[text, colour], ...] effect tokens like "+dev" "-mot" for a card.
static func preview(a: Dictionary) -> Array:
	var fx: Dictionary = a.get("effects", {})
	if fx.is_empty():
		return [["???", Config.DIM]]
	var order := ["progress", "polish", "affection", "hype", "fans", "money", "motivation", "stress", "paranoia"]
	var out := []
	for k in order:
		if not fx.has(k) or int(fx[k]) == 0:
			continue
		var v := int(fx[k])
		if k == "paranoia" and not GS.flag("paranoia_seen"):
			out.append(["+??" if v > 0 else "-??", Config.DIM])
			continue
		var strength := "+" if absi(v) < 9 else ("++" if absi(v) < 16 else "+++")
		if v < 0:
			strength = strength.replace("+", "-")
		var good := v > 0
		if BAD_UP.has(k):
			good = not good
		var label: String = LABELS.get(k, k)
		out.append([strength + label if k != "money" else ("%s$%d" % ["+" if v > 0 else "-", absi(v)]), Config.ACID if good else Config.PINK])
	return out


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	add_theme_constant_override("separation", 2)
	_head = Label.new()
	_head.add_theme_color_override("font_color", Config.ACID)
	add_child(_head)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(SIZE.x, SIZE.y - 46)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	sc.add_child(_list)
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = true
	_hint.custom_minimum_size = Vector2(SIZE.x, 30)
	_hint.scroll_active = false
	add_child(_hint)


func set_locked(v: bool) -> void:
	_locked = v
	for c in _list.get_children():
		if c is Card:
			c.locked = v
			c.queue_redraw()
	_head.text = ("%s . ..." % GS.slot_name().to_upper()) if v else ("DAY %02d / %s" % [GS.day, GS.slot_name().to_upper()])


func _pick(id: String) -> void:
	Sfx.play("click")
	action_chosen.emit(id)


func _show_hint(a: Dictionary, reason: String) -> void:
	if reason != "":
		_hint.text = "[color=#%s]%s: %s[/color]" % [Config.DIM.to_html(false), a.label, reason]
		return
	var takes: Array = TAKES.get(a.id, ["", ""])
	var struggling: bool = GS.s.stress >= 55 or GS.s.paranoia >= 50
	var take: String = takes[1 if struggling else 0]
	_hint.text = "[color=#%s]%s[/color]\n[color=#%s]ophia: %s[/color]" % [Config.DIM.to_html(false), a.get("hint", ""), Config.accent.to_html(false), take]


func refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var cat := ""
	for a in Actions.all():
		if not Actions.visible(a):
			continue
		var reason := Actions.blocked_reason(a)
		if reason.begins_with("not in the"):
			continue  # only show what's possible this time of day
		if a.cat != cat:
			cat = a.cat
			var h := Label.new()
			h.text = "// " + cat
			h.add_theme_color_override("font_color", Config.accent if cat != "RISKY" else Config.RED)
			_list.add_child(h)
		var card := Card.new()
		card.action = a
		card.blocked = reason
		card.locked = _locked
		card.picked.connect(_pick)
		card.mouse_entered.connect(_show_hint.bind(a, reason))
		_list.add_child(card)
	set_locked(_locked)
	_hint.text = "[color=#%s]what does she do this %s?[/color]" % [Config.DIM.to_html(false), GS.slot_name()]
