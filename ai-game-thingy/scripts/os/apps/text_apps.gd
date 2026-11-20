class_name TextApps
## Read-only feed apps rendered as BBCode: chirp, bazaar, diary.txt, memories.dat, taskmgr.

static func make(kind: String, size: Vector2) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_following = false
	r.custom_minimum_size = size
	r.size = size
	r.set_meta("kind", kind)
	return r


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


static func render(r: RichTextLabel) -> void:
	var kind: String = r.get_meta("kind")
	var t := ""
	match kind:
		"chirp": t = _chirp()
		"bazaar": t = _bazaar()
		"diary": t = _diary()
		"memories": t = _memories()
		"taskmgr": t = _taskmgr()
	r.text = t


static func _chirp() -> String:
	if GS.chirps.is_empty():
		return "[color=%s]no posts yet. stream or ship something and people will talk.[/color]" % _hex(Config.DIM)
	var out := ""
	for c in GS.chirps:
		var col: Color = {"love": Config.PINK, "hate": Config.RED, "weird": Config.ACID}.get(c.tone, Config.LINE)
		out += "[color=%s]@%s[/color] [color=%s]d%d[/color]\n%s\n\n" % [_hex(col), c.user, _hex(Config.FAINT), int(c.day), c.text]
	return out


static func _bazaar() -> String:
	var out := "[color=%s]CURRENT BUILD[/color]  dev %d%%  polish %d  hype %d\n" % [_hex(Config.ACID), GS.s.progress, GS.s.polish, GS.s.hype]
	out += "[color=%s]%s[/color]\n\n" % [_hex(Config.DIM), "ready to ship (TODO.exe > RELEASE)" if GS.s.progress >= 100 else "keep working to ship"]
	if GS.released.is_empty():
		return out + "nothing released yet."
	for g in GS.released:
		out += "[color=%s]%s[/color]  %s  %.1f*\n[color=%s]%s[/color]\n%s\nsold %d copies (day %d)\n\n" % [
			_hex(Config.accent), g.title, g.genre, float(g.stars), _hex(Config.DIM), g.tagline, g.blurb, int(g.sales), int(g.day)]
	out += "[color=%s]REVIEWS[/color]\n" % _hex(Config.ACID)
	for rv in GS.reviews.slice(0, 15):
		var st := int(rv.stars)
		out += "%s%s  [color=%s]%s[/color]\n%s\n\n" % ["*".repeat(st), ".".repeat(5 - st), _hex(Config.DIM), rv.user, rv.text]
	return out


static func _diary() -> String:
	if not GS.flag("diary_found"):
		return "[color=%s][locked][/color]\nshe keeps this private.\nmaybe if you help around the house you'll find where she hides it..." % _hex(Config.RED)
	var bible: Dictionary = GF.bible
	var out := "[color=%s]OLD DEVLOGS  %d/5[/color]\n" % [_hex(Config.ACID), GS.devlogs_found.size()]
	for d in bible.get("devlogs", []):
		if GS.devlogs_found.has(int(d.id)):
			out += "[color=%s]%s[/color]\n%s\n\n" % [_hex(Config.accent), d.title, d.text]
		else:
			out += "[color=%s]devlog_0??.txt  (not found)[/color]\n\n" % _hex(Config.FAINT)
	out += "[color=%s]DIARY[/color]\n" % _hex(Config.ACID)
	if GS.diary.is_empty():
		out += "(she hasn't written today yet)\n"
	for e in GS.diary:
		out += "[color=%s]day %d[/color]\n%s\n\n" % [_hex(Config.accent), int(e.day), e.text]
	return out


static func _memories() -> String:
	var out := "[color=%s]memories.dat  %d entries  embed: %s[/color]\n* = retrieved for the last text\n\n" % [
		_hex(Config.ACID), Mem.memories.size(), "on" if Ollama.embed_ready else "keyword"]
	if GF.last_thought != "":
		out += "[color=%s]her last private thought:[/color] %s\n\n" % [_hex(Config.accent), GF.last_thought]
	var ms := Mem.memories.duplicate()
	ms.sort_custom(func(a, b): return int(a.importance) > int(b.importance) or (int(a.importance) == int(b.importance) and int(a.day) > int(b.day)))
	for m in ms:
		var star := "*" if Mem.last_retrieved.has(m) else " "
		out += "%s[color=%s]i%d d%d %s r%d s%.2f[/color]\n%s\n" % [star, _hex(Config.accent if int(m.importance) >= 5 else Config.DIM),
			int(m.importance), int(m.day), m.type, int(m.recalls), float(m.get("score", 0.0)), m.fact]
	out += "\n[color=%s]PROMISES[/color]\n%s" % [_hex(Config.ACID), Mem.render_promises()]
	return out


static func _taskmgr() -> String:
	var m := Telemetry.model_meta
	var hw := Telemetry.hardware
	var s := Telemetry.stats()
	var last: Dictionary = Telemetry.entries[-1] if Telemetry.entries.size() > 0 else {}
	var out := "[color=%s]MODEL[/color]  %s %s %s\ndigest %s  ollama %s\nembed  %s\nvram   %s MB\n" % [
		_hex(Config.ACID), m.get("name", "?"), m.get("parameter_size", ""), m.get("quantization", ""),
		m.get("digest", "-"), m.get("ollama_version", "-"), m.get("embed_model", "-"), str(m.get("vram_mb", "?"))]
	out += "status %s\n\n" % ("ONLINE" if Ollama.online else "OFFLINE: " + Ollama.offline_reason)
	out += "[color=%s]HARDWARE[/color]\n%s (%d thr)\n%s\n%.1f GB RAM  %s\n\n" % [_hex(Config.ACID), hw.get("cpu", "?"), hw.get("cpu_threads", 0),
		hw.get("render_gpu", "?"), hw.get("ram_gb", 0.0), hw.get("os", "")]
	out += "[color=%s]REQUESTS[/color]  %d  avg %.0f ms  p95 %.0f ms\navg %.1f tok/s  json ok %d%%\n" % [_hex(Config.ACID), s.count, s.avg_ms, s.p95_ms, s.avg_tok_s, roundi(s.json_valid_rate * 100.0)]
	if not last.is_empty():
		out += "last: %s %.0f ms  in %d / out %d tok  mem %s\n" % [last.kind, float(last.round_trip_ms), int(last.prompt_tokens), int(last.output_tokens), str(last.memories)]
	out += "\n[color=%s]LAST 14 (ms)[/color]\n" % _hex(Config.ACID)
	var recent := Telemetry.entries.filter(func(e): return not e.fallback).slice(-14)
	var mx := 1.0
	for e in recent:
		mx = maxf(mx, float(e.round_trip_ms))
	for e in recent:
		var bars := int(float(e.round_trip_ms) / mx * 22.0)
		out += "%-12s %s %d\n" % [str(e.kind).left(12), "|".repeat(maxi(1, bars)), int(e.round_trip_ms)]
	out += "\nlog: %s" % Telemetry.csv_path.get_file()
	return out
