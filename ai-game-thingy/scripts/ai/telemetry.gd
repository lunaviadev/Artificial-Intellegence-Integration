extends Node
## Logs every model request (latency, tokens, throughput, validity) plus model + hardware info.
## Writes logs/telemetry_<session>.csv and logs/session_<session>.json in the repo (editor runs).

signal entry_added(entry: Dictionary)

const COLUMNS := [
	"timestamp", "session_s", "kind", "model", "ok", "json_valid", "fallback",
	"round_trip_ms", "total_ms", "load_ms", "prompt_eval_ms", "eval_ms",
	"prompt_tokens", "output_tokens", "tokens_per_sec", "day", "memories", "note",
]

var session_id := ""
var log_dir := ""
var csv_path := ""
var entries: Array = []
var hardware := {}
var model_meta := {}
var _file: FileAccess
var _start_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_ms = Time.get_ticks_msec()
	session_id = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	log_dir = Config.output_dir("logs")
	csv_path = log_dir.path_join("telemetry_%s.csv" % session_id)
	hardware = _collect_hardware()
	_file = FileAccess.open(csv_path, FileAccess.WRITE)
	if _file:
		_file.store_line(",".join(COLUMNS))
		_file.flush()
	print("[Telemetry] session %s -> %s" % [session_id, csv_path])
	print("[Telemetry] hardware: ", JSON.stringify(hardware))


func set_model_meta(meta: Dictionary) -> void:
	model_meta = meta
	print("[Telemetry] model: ", JSON.stringify(meta))


func record(entry: Dictionary) -> void:
	var e := {
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"session_s": snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.01),
		"kind": "?", "model": "", "ok": false, "json_valid": false, "fallback": false,
		"round_trip_ms": 0.0, "total_ms": 0.0, "load_ms": 0.0, "prompt_eval_ms": 0.0, "eval_ms": 0.0,
		"prompt_tokens": 0, "output_tokens": 0, "tokens_per_sec": 0.0,
		"day": -1, "memories": "", "note": "",
	}
	e.merge(entry, true)
	entries.append(e)
	if _file:
		var row: PackedStringArray = []
		for c in COLUMNS:
			row.append(_csv(e[c]))
		_file.store_line(",".join(row))
		_file.flush()
	print("[Telemetry] %s %s %.0fms out=%d tok %.1f tok/s valid=%s fallback=%s %s" % [
		e.kind, e.model, e.round_trip_ms, e.output_tokens, e.tokens_per_sec, e.json_valid, e.fallback, e.note])
	entry_added.emit(e)


## Aggregates for the overlay / session summary. kind "" = everything that hit the model.
func stats(kind: String = "") -> Dictionary:
	var times: Array = []
	var tps: Array = []
	var valid := 0
	var count := 0
	var tokens := 0
	for e in entries:
		if e.fallback or not e.ok or (kind != "" and e.kind != kind):
			continue
		count += 1
		times.append(float(e.round_trip_ms))
		if float(e.tokens_per_sec) > 0.0:
			tps.append(float(e.tokens_per_sec))
		tokens += int(e.output_tokens)
		if e.json_valid:
			valid += 1
	times.sort()
	return {
		"count": count,
		"avg_ms": _avg(times),
		"min_ms": times[0] if times.size() > 0 else 0.0,
		"max_ms": times[-1] if times.size() > 0 else 0.0,
		"p95_ms": times[int(floor((times.size() - 1) * 0.95))] if times.size() > 0 else 0.0,
		"avg_tok_s": _avg(tps),
		"output_tokens": tokens,
		"json_valid_rate": (float(valid) / count) if count > 0 else 0.0,
	}


func write_summary() -> String:
	var kinds := {}
	for e in entries:
		kinds[e.kind] = true
	var per_kind := {}
	for k in kinds.keys():
		per_kind[k] = stats(k)
	var fallback := entries.filter(func(e): return e.fallback).size()
	var summary := {
		"session": session_id,
		"hardware": hardware,
		"model": model_meta,
		"requests": entries.size(),
		"fallback_requests": fallback,
		"overall": stats(),
		"by_kind": per_kind,
		"csv": csv_path,
	}
	var path := log_dir.path_join("session_%s.json" % session_id)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(summary, "\t"))
	return path


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if entries.size() > 0:
			write_summary()


func _collect_hardware() -> Dictionary:
	var mem := OS.get_memory_info()
	return {
		"os": OS.get_name(),
		"os_version": OS.get_version(),
		"distribution": OS.get_distribution_name(),
		"cpu": OS.get_processor_name(),
		"cpu_threads": OS.get_processor_count(),
		"ram_gb": snappedf(float(mem.get("physical", 0)) / 1073741824.0, 0.1),
		"render_gpu": RenderingServer.get_video_adapter_name(),
		"render_gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"render_api": RenderingServer.get_video_adapter_api_version(),
		"godot": Engine.get_version_info().get("string", ""),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
	}


static func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += float(v)
	return s / a.size()


static func _csv(v: Variant) -> String:
	var s := str(v)
	if s.contains(",") or s.contains("\"") or s.contains("\n"):
		return "\"" + s.replace("\"", "\"\"").replace("\n", " ") + "\""
	return s
