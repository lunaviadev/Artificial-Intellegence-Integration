extends Control
## Model benchmark: the same Ophia text replies + diary summary against each model in
## dm_config.json "benchmark_models". Writes logs/benchmark_<session>.csv and a chart.
##   godot --headless --path ai-game-thingy res://scenes/benchmark.tscn

const MESSAGES := [
	"you're not a failure. i'm not going anywhere",
	"can you work on the game today? rent is close",
	"remember when you burnt the pancakes into hearts",
	"whatever, i'm busy",
]

var _log: RichTextLabel
var _results := {}
var _rows: Array = []
var _chart: Control


func _ready() -> void:
	theme = Config.theme
	var bg := ColorRect.new()
	bg.color = Config.BG
	bg.size = get_viewport_rect().size
	add_child(bg)
	var title := Label.new()
	title.text = "BENCHMARK.exe  -  ophia text + diary prompts"
	title.position = Vector2(10, 6)
	title.scale = Vector2(2, 2)
	title.add_theme_color_override("font_color", Config.PINK)
	add_child(title)
	_chart = Control.new()
	_chart.position = Vector2(10, 32)
	_chart.size = Vector2(620, 140)
	_chart.draw.connect(_draw_chart)
	add_child(_chart)
	_log = RichTextLabel.new()
	_log.position = Vector2(10, 180)
	_log.size = Vector2(620, 172)
	_log.scroll_following = true
	add_child(_log)
	_run()


func _say(s: String) -> void:
	_log.append_text(PixelFont.sanitize(s) + "\n")
	print("[Benchmark] ", s)


func _run() -> void:
	await Ollama.wait_ready()
	if not Ollama.online:
		_say("ollama offline: " + Ollama.offline_reason)
		_finish()
		return
	GS.reset()
	Mem.reset()
	GS.player_name = "June"
	Mem.add("june and ophia met when june laughed at the bad ending of lullaby.exe", "shared_moment", 5)
	Mem.add("ophia made burnt heart-shaped pancakes for june on day 3", "shared_moment", 4)
	Mem.add("june promised to take ophia outside tomorrow", "promise", 4)
	await Mem.wait_embedded()
	var hw := Telemetry.hardware
	_say("hardware: %s | %s | %.1f GB" % [hw.cpu, hw.render_gpu, hw.ram_gb])
	var models: Array = Config.value("benchmark_models", [])
	var runs := int(Config.value("benchmark_runs", 4))
	var keep := Ollama.model
	for name in models:
		if not Ollama.has_model(name):
			_say("skip %s (ollama pull %s)" % [name, name])
			continue
		var meta := await Ollama.describe_model(name)
		_say("== %s %s %s" % [name, meta.get("parameter_size", ""), meta.get("quantization", "")])
		Ollama.model = name
		var r := {"text_ms": [], "diary_ms": [], "tps": [], "valid": 0, "runs": 0, "load_ms": 0.0}
		_results[name] = r
		for i in runs:
			var msg: String = MESSAGES[i % MESSAGES.size()]
			var ctx := await GF._context(msg)
			var prompt: String = ctx.text + "\n\nJUNE JUST TEXTED YOU: \"%s\"\nHOW IT LANDED ON YOU: unclear\n\nWrite your reply." % msg
			var res := await Ollama.chat("bench_text", GF.system_prompt(), prompt, Schemas.text(Intents.ids()), {"num_predict": 180, "retries": 0, "memories": ctx.count})
			var m: Dictionary = res.metrics
			r.runs += 1
			var ok: bool = res.ok and str(res.data.get("reply", "")) != "" and Schemas.MOODS.has(res.data.get("mood", ""))
			if ok:
				r.valid += 1
			if i == 0:
				r.load_ms = float(m.get("load_ms", 0))
			else:
				r.text_ms.append(float(m.round_trip_ms))
			r.tps.append(float(m.get("tokens_per_sec", 0)))
			_rows.append([name, i, "text", m.round_trip_ms, m.get("load_ms", 0), m.get("prompt_tokens", 0), m.get("output_tokens", 0), m.get("tokens_per_sec", 0), ok, str(res.data.get("reply", "")).replace("\n", " / ")])
			_say("  text %d: %.0f ms %.1f tok/s ok=%s  > %s" % [i + 1, m.round_trip_ms, m.get("tokens_per_sec", 0), ok, str(res.data.get("reply", "-")).replace("\n", " / ").left(70)])
			_chart.queue_redraw()
		var ctx2 := await GF._context("how today went")
		var res2 := await Ollama.chat("bench_diary", GF.system_prompt(), ctx2.text + "\n\nWrite your private diary entry about today. core_memory: one sentence. chirps: 3 posts.", Schemas.day_summary(), {"num_predict": 420, "retries": 0})
		var m2: Dictionary = res2.metrics
		r.runs += 1
		if res2.ok:
			r.valid += 1
		r.diary_ms.append(float(m2.round_trip_ms))
		r.tps.append(float(m2.get("tokens_per_sec", 0)))
		_rows.append([name, 0, "diary", m2.round_trip_ms, m2.get("load_ms", 0), m2.get("prompt_tokens", 0), m2.get("output_tokens", 0), m2.get("tokens_per_sec", 0), res2.ok, str(res2.data.get("diary", "")).left(100)])
		_say("  diary: %.0f ms %.1f tok/s" % [m2.round_trip_ms, m2.get("tokens_per_sec", 0)])
	Ollama.model = keep
	_write_csv()
	_finish()


static func _mean(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += float(v)
	return s / a.size()


func _draw_chart() -> void:
	_chart.draw_rect(Rect2(Vector2.ZERO, _chart.size), Config.PANEL)
	_chart.draw_rect(Rect2(Vector2.ZERO, _chart.size), Config.LINE, false, 1.0)
	if _results.is_empty():
		return
	var metrics := [["text ms", "text_ms", Config.PINK, 1.0], ["diary ms", "diary_ms", Config.ACID, 1.0], ["tok/s x50", "tps", Config.LINE, 50.0]]
	var mx := 1.0
	for r in _results.values():
		for mt in metrics:
			mx = maxf(mx, _mean(r[mt[1]]) * mt[3])
	var gw := (_chart.size.x - 20) / _results.size()
	var i := 0
	for name in _results:
		var r: Dictionary = _results[name]
		for j in metrics.size():
			var v: float = _mean(r[metrics[j][1]]) * float(metrics[j][3])
			var h := v / mx * (_chart.size.y - 40)
			var x := 10 + i * gw + j * 34
			_chart.draw_rect(Rect2(x, _chart.size.y - 18 - h, 28, h), metrics[j][2])
			_chart.draw_string(Config.font, Vector2(x, _chart.size.y - 21 - h), "%.0f" % (v / metrics[j][3]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.LINE)
		_chart.draw_string(Config.font, Vector2(10 + i * gw, _chart.size.y - 6), "%s  valid %d/%d" % [name, r.valid, r.runs], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Config.ACID)
		i += 1
	var lx := 10.0
	for mt in metrics:
		_chart.draw_rect(Rect2(lx, 6, 6, 6), mt[2])
		_chart.draw_string(Config.font, Vector2(lx + 9, 13), mt[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, mt[2])
		lx += 90


func _write_csv() -> void:
	var path := Telemetry.log_dir.path_join("benchmark_%s.csv" % Telemetry.session_id)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	var hw := Telemetry.hardware
	f.store_line("# hardware: %s | %s | %.1f GB | %s" % [hw.cpu, hw.render_gpu, hw.ram_gb, hw.os])
	f.store_line("model,run,kind,round_trip_ms,load_ms,prompt_tokens,output_tokens,tokens_per_sec,valid,sample")
	for row in _rows:
		var cells: PackedStringArray = []
		for c in row:
			cells.append(Telemetry._csv(c))
		f.store_line(",".join(cells))
	for k in _results:
		var r: Dictionary = _results[k]
		_say("SUMMARY %s: cold load %.0f ms | text avg %.0f ms | diary %.0f ms | %.1f tok/s | valid %d/%d" % [
			k, r.load_ms, _mean(r.text_ms), _mean(r.diary_ms), _mean(r.tps), r.valid, r.runs])
	_say("csv: " + path)


func _finish() -> void:
	Telemetry.write_summary()
	if DisplayServer.get_name() != "headless" and not _results.is_empty():
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(Config.output_dir("media").path_join("benchmark_chart.png"))
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--quit-when-done"):
		get_tree().quit()
