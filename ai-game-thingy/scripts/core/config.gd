extends Node
## Settings (res://dm_config.json), the ♡OS palette + theme, and the pixel font.

signal palette_changed

const CONFIG_PATH := "res://dm_config.json"

# ♡OS palette: near-black base, one hot accent, one acid secondary.
const BG := Color("#0b0a0f")
const PANEL := Color("#14121b")
const PANEL2 := Color("#1f1b29")
const LINE := Color("#f2eef7")
const DIM := Color("#8a8398")
const FAINT := Color("#3a3446")
const PINK := Color("#ff2e88")
const ACID := Color("#c6ff3d")
const RED := Color("#ff3b30")
const SHADOW := Color("#4a0f2c")

var data := {
	"ollama_host": "http://127.0.0.1:11434",
	"model": "llama3.1:8b",
	"embed_model": "nomic-embed-text",
	"benchmark_models": ["llama3.2:3b", "llama3.1:8b"],
	"benchmark_runs": 4,
	"temperature": 0.85,
	"num_ctx": 8192,
	"request_timeout_sec": 300.0,
	"days": 14,
	"memories_per_turn": 8,
	"chat_window": 12,
	"reduce_effects": false,
}

var font: FontFile
var theme: Theme
## The live accent colour: drifts from PINK to RED as Ophia's paranoia rises.
var accent := PINK
var corruption := 0.0
var _styles := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_config()
	_setup_inputs()
	font = PixelFont.build()
	_build_theme()


func value(key: String, default: Variant = null) -> Variant:
	return data.get(key, default)


## Repo-root folder when running from the editor (logs/media for submission), else user://.
func output_dir(sub: String) -> String:
	var base: String
	if OS.has_feature("editor"):
		base = ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	else:
		base = OS.get_user_data_dir()
	var dir := base.path_join(sub)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


## 0..1 corruption from paranoia: shifts the accent and the theme.
func set_corruption(c: float) -> void:
	c = clampf(c, 0.0, 1.0)
	if absf(c - corruption) < 0.01:
		return
	corruption = c
	accent = PINK.lerp(RED, smoothstep(0.35, 1.0, c))
	(_styles.hover as StyleBoxFlat).bg_color = accent
	(_styles.focus_edit as StyleBoxFlat).border_color = accent
	(_styles.scroll_grab as StyleBoxFlat).bg_color = accent
	palette_changed.emit()


func _load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if parsed is Dictionary:
		data.merge(parsed, true)


func _setup_inputs() -> void:
	_bind("telemetry", KEY_F3)
	_bind("memories", KEY_M, true)
	_bind("screenshot", KEY_F12)


func _bind(action: String, key: int, ctrl: bool = false) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.ctrl_pressed = ctrl
	InputMap.action_add_event(action, e)


func _flat(bg: Color, border: Color = Color.TRANSPARENT, bw: int = 0, margin: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_content_margin_all(margin)
	s.anti_aliasing = false
	return s


func _build_theme() -> void:
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 9

	_styles.normal = _flat(PANEL2, LINE, 1, 3)
	_styles.hover = _flat(accent, LINE, 1, 3)
	_styles.pressed = _flat(ACID, LINE, 1, 3)
	_styles.disabled = _flat(PANEL, FAINT, 1, 3)
	_styles.edit = _flat(BG, DIM, 1, 3)
	_styles.focus_edit = _flat(BG, accent, 1, 3)
	_styles.scroll = _flat(PANEL, Color.TRANSPARENT, 0, 0)
	_styles.scroll_grab = _flat(accent, Color.TRANSPARENT, 0, 0)
	_styles.panel = _flat(PANEL, LINE, 1, 4)

	for t in ["Button"]:
		theme.set_stylebox("normal", t, _styles.normal)
		theme.set_stylebox("hover", t, _styles.hover)
		theme.set_stylebox("pressed", t, _styles.pressed)
		theme.set_stylebox("disabled", t, _styles.disabled)
		theme.set_stylebox("focus", t, StyleBoxEmpty.new())
		theme.set_color("font_color", t, LINE)
		theme.set_color("font_hover_color", t, BG)
		theme.set_color("font_pressed_color", t, BG)
		theme.set_color("font_disabled_color", t, FAINT)
		theme.set_color("font_focus_color", t, LINE)
	theme.set_stylebox("normal", "LineEdit", _styles.edit)
	theme.set_stylebox("focus", "LineEdit", _styles.focus_edit)
	theme.set_color("font_color", "LineEdit", LINE)
	theme.set_color("font_placeholder_color", "LineEdit", FAINT)
	theme.set_color("caret_color", "LineEdit", ACID)
	theme.set_color("selection_color", "LineEdit", Color(PINK, 0.5))
	theme.set_color("font_color", "Label", LINE)
	theme.set_constant("line_spacing", "Label", 1)
	theme.set_color("default_color", "RichTextLabel", LINE)
	theme.set_constant("line_separation", "RichTextLabel", 1)
	for fs in ["normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		theme.set_font_size(fs, "RichTextLabel", 9)
	for fn in ["normal_font", "bold_font", "italics_font", "mono_font"]:
		theme.set_font(fn, "RichTextLabel", font)
	theme.set_stylebox("panel", "PanelContainer", _styles.panel)
	theme.set_stylebox("panel", "Panel", _styles.panel)
	theme.set_stylebox("scroll", "VScrollBar", _styles.scroll)
	theme.set_stylebox("grabber", "VScrollBar", _styles.scroll_grab)
	theme.set_stylebox("grabber_highlight", "VScrollBar", _styles.scroll_grab)
	theme.set_stylebox("grabber_pressed", "VScrollBar", _styles.scroll_grab)
	theme.set_constant("separation", "VBoxContainer", 2)
	theme.set_constant("separation", "HBoxContainer", 3)
	var tip := _flat(BG, ACID, 1, 3)
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", LINE)
	theme.set_stylebox("slider", "HSlider", _flat(FAINT, Color.TRANSPARENT, 0, 1))
	theme.set_stylebox("grabber_area", "HSlider", _flat(PINK, Color.TRANSPARENT, 0, 1))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _flat(ACID, Color.TRANSPARENT, 0, 1))
