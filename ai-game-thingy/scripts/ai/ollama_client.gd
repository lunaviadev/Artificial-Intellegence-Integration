extends Node
## Minimal async client for a local Ollama server (http://127.0.0.1:11434).
## Uses /api/chat with stream:false and a JSON schema in `format` (structured outputs),
## and reports Ollama's own timing counters to Telemetry.

signal status_changed

var host := ""
var model := ""
var online := false
var checked := false
var version := ""
var offline_reason := ""
var installed: Array = []          # entries from /api/tags
var model_meta := {}
var embed_model := ""
var embed_ready := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	host = str(Config.value("ollama_host")).trim_suffix("/")
	model = str(Config.value("model"))
	embed_model = str(Config.value("embed_model", "nomic-embed-text"))
	refresh()


func wait_ready() -> void:
	while not checked:
		await status_changed


func installed_names() -> Array:
	return installed.map(func(m): return str(m.get("name", "")))


func has_model(name: String) -> bool:
	var names := installed_names()
	return names.has(name) or names.has(name + ":latest")


## Probe the server, pick a model, collect model metadata for telemetry.
func refresh() -> void:
	var v := await _http(HTTPClient.METHOD_GET, "/api/version", null, 3.0)
	online = v.ok
	if not online:
		offline_reason = "Ollama not reachable at %s" % host
	else:
		version = str(v.data.get("version", "?")) if v.data is Dictionary else "?"
		var t := await _http(HTTPClient.METHOD_GET, "/api/tags", null, 5.0)
		installed = []
		if t.ok and t.data is Dictionary:
			installed = t.data.get("models", [])
		if installed.is_empty():
			online = false
			offline_reason = "Ollama is running but no models are pulled (ollama pull %s)" % model
		else:
			if not has_model(model):
				var chat_models := installed_names().filter(func(n): return not str(n).contains("embed"))
				var fallback_name := str(chat_models[0]) if chat_models.size() > 0 else str(installed_names()[0])
				push_warning("Model '%s' not installed, using '%s'" % [model, fallback_name])
				model = fallback_name
			model_meta = await describe_model(model)
			embed_ready = has_model(embed_model)
			model_meta["embed_model"] = embed_model if embed_ready else "none (keyword fallback)"
	if not online:
		model_meta = {"name": "offline-fallback", "reason": offline_reason}
		push_warning("[Ollama] " + offline_reason + " -> using hand-written fallback content")
	Telemetry.set_model_meta(model_meta)
	checked = true
	status_changed.emit()


func describe_model(name: String) -> Dictionary:
	var meta := {"name": name, "ollama_version": version}
	for m in installed:
		if str(m.get("name", "")) == name or str(m.get("name", "")) == name + ":latest":
			meta["digest"] = str(m.get("digest", "")).substr(0, 12)
			meta["size_gb"] = snappedf(float(m.get("size", 0)) / 1e9, 0.01)
			meta["modified_at"] = str(m.get("modified_at", ""))
	var s := await _http(HTTPClient.METHOD_POST, "/api/show", {"model": name}, 10.0)
	if s.ok and s.data is Dictionary:
		var d: Dictionary = s.data.get("details", {})
		meta["family"] = str(d.get("family", ""))
		meta["parameter_size"] = str(d.get("parameter_size", ""))
		meta["quantization"] = str(d.get("quantization_level", ""))
		meta["format"] = str(d.get("format", ""))
	return meta


## How much of the loaded model sits in VRAM (GPU offload evidence), from /api/ps.
func loaded_models() -> Array:
	var r := await _http(HTTPClient.METHOD_GET, "/api/ps", null, 3.0)
	if r.ok and r.data is Dictionary:
		return r.data.get("models", [])
	return []


## Structured chat request. Returns {ok, data (parsed JSON Dictionary), text, metrics}.
## opts: model, temperature, num_predict, floor, difficulty, retries
func chat(kind: String, system_prompt: String, user_prompt: String, schema: Dictionary, opts: Dictionary = {}) -> Dictionary:
	return await chat_messages(kind, [
		{"role": "system", "content": system_prompt},
		{"role": "user", "content": user_prompt},
	], schema, opts)


## Multi-turn version: pass the whole conversation (system / user / assistant messages).
func chat_messages(kind: String, messages: Array, schema: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var use_model: String = opts.get("model", model)
	var body := {
		"model": use_model,
		"stream": false,
		"format": schema,
		"keep_alive": "20m",
		"messages": messages,
		"options": {
			"temperature": float(opts.get("temperature", Config.value("temperature", 0.9))),
			"num_ctx": int(Config.value("num_ctx", 8192)),
			"num_predict": int(opts.get("num_predict", 700)),
			"repeat_penalty": 1.15,
		},
	}
	var attempts := 1 + int(opts.get("retries", 1))
	var out := {"ok": false, "data": {}, "text": "", "metrics": {}}
	for attempt in attempts:
		var t0 := Time.get_ticks_usec()
		var r := await _http(HTTPClient.METHOD_POST, "/api/chat", body, float(opts.get("timeout", Config.value("request_timeout_sec", 120.0))))
		var rt_ms := (Time.get_ticks_usec() - t0) / 1000.0
		var entry := {
			"kind": kind, "model": use_model, "round_trip_ms": snappedf(rt_ms, 0.1),
			"day": opts.get("day", GS.day), "memories": opts.get("memories", ""),
			"note": "retry %d" % attempt if attempt > 0 else "",
		}
		if r.ok and r.data is Dictionary:
			var d: Dictionary = r.data
			var text := str(d.get("message", {}).get("content", ""))
			var eval_ns := float(d.get("eval_duration", 0))
			var eval_count := int(d.get("eval_count", 0))
			entry.merge({
				"ok": true,
				"total_ms": snappedf(float(d.get("total_duration", 0)) / 1e6, 0.1),
				"load_ms": snappedf(float(d.get("load_duration", 0)) / 1e6, 0.1),
				"prompt_eval_ms": snappedf(float(d.get("prompt_eval_duration", 0)) / 1e6, 0.1),
				"eval_ms": snappedf(eval_ns / 1e6, 0.1),
				"prompt_tokens": int(d.get("prompt_eval_count", 0)),
				"output_tokens": eval_count,
				"tokens_per_sec": snappedf(eval_count / (eval_ns / 1e9), 0.01) if eval_ns > 0 else 0.0,
			}, true)
			var parsed: Variant = JSON.parse_string(text)
			out.text = text
			if parsed is Dictionary:
				entry["json_valid"] = true
				out.ok = true
				out.data = parsed
			else:
				entry["note"] = (entry.note + " unparseable JSON").strip_edges()
		else:
			entry["note"] = (entry.note + " " + str(r.get("error", "error"))).strip_edges()
			var res_code := int(r.get("result", -1))
			if res_code in [HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR]:
				_mark_offline("connection lost: " + str(r.get("error", "")))
			elif res_code == HTTPRequest.RESULT_TIMEOUT:
				# Slow is not offline: use the fallback for this one request, keep the DM online.
				Telemetry.record(entry)
				out.metrics = entry
				break
		Telemetry.record(entry)
		out.metrics = entry
		if out.ok and use_model == model and not model_meta.has("vram_mb"):
			_probe_vram()
		if out.ok or not online:
			break
	return out


## Batch text embeddings via /api/embed. Returns an Array of PackedFloat32Array ([] on failure).
func embed(texts: Array, kind: String = "embed") -> Array:
	if not online or not embed_ready or texts.is_empty():
		return []
	var t0 := Time.get_ticks_usec()
	var r := await _http(HTTPClient.METHOD_POST, "/api/embed", {"model": embed_model, "input": texts, "keep_alive": "20m"}, 60.0)
	var rt := (Time.get_ticks_usec() - t0) / 1000.0
	var out: Array = []
	if r.ok and r.data is Dictionary:
		for e in r.data.get("embeddings", []):
			out.append(PackedFloat32Array(e))
	Telemetry.record({"kind": kind, "model": embed_model, "ok": r.ok, "json_valid": out.size() == texts.size(),
		"round_trip_ms": snappedf(rt, 0.1), "prompt_tokens": int(r.data.get("prompt_eval_count", 0)) if r.ok and r.data is Dictionary else 0,
		"note": "%d texts" % texts.size()})
	return out


static func cosine(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	if a.size() == 0 or a.size() != b.size():
		return 0.0
	var dot := 0.0
	var na := 0.0
	var nb := 0.0
	for i in a.size():
		dot += a[i] * b[i]
		na += a[i] * a[i]
		nb += b[i] * b[i]
	if na <= 0.0 or nb <= 0.0:
		return 0.0
	return dot / (sqrt(na) * sqrt(nb))


func _probe_vram() -> void:
	model_meta["vram_mb"] = 0
	for m in await loaded_models():
		if str(m.get("name", "")) == model or str(m.get("model", "")) == model:
			model_meta["vram_mb"] = int(float(m.get("size_vram", 0)) / 1e6)
			model_meta["loaded_size_mb"] = int(float(m.get("size", 0)) / 1e6)
	Telemetry.set_model_meta(model_meta)
	status_changed.emit()


func _mark_offline(reason: String) -> void:
	if online:
		online = false
		offline_reason = reason
		push_warning("[Ollama] " + reason)
		status_changed.emit()


## Fire one HTTP request with its own HTTPRequest node (so several can be in flight).
func _http(method: int, path: String, body: Variant, timeout_s: float) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout_s
	req.use_threads = true
	add_child(req)
	var payload := JSON.stringify(body) if body != null else ""
	var err := req.request(host + path, PackedStringArray(["Content-Type: application/json"]), method, payload)
	if err != OK:
		req.queue_free()
		return {"ok": false, "error": "request() failed (%d)" % err, "code": 0}
	var res: Array = await req.request_completed
	req.queue_free()
	var result: int = res[0]
	var code: int = res[1]
	var raw: PackedByteArray = res[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		var names := {HTTPRequest.RESULT_TIMEOUT: "timeout", HTTPRequest.RESULT_CANT_CONNECT: "can't connect",
			HTTPRequest.RESULT_CONNECTION_ERROR: "connection error", HTTPRequest.RESULT_NO_RESPONSE: "no response"}
		return {"ok": false, "error": "http %s (%d)" % [names.get(result, "error"), result], "code": 0, "result": result}
	if code != 200:
		return {"ok": false, "error": "HTTP %d %s" % [code, raw.get_string_from_utf8().left(200)], "code": code}
	return {"ok": true, "data": JSON.parse_string(raw.get_string_from_utf8()), "code": code}
