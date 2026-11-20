extends Node
## Ophia's long-term memory, so she never forgets.
##  - memories: facts with type, importance (1-5), day, recall count and an embedding
##  - retrieval: semantic similarity (local embedding model) + importance + recency,
##    with importance-5 "core" memories always included; keyword overlap if no embedder
##  - conversation window: the last N texts verbatim
##  - promise tracker: promises are checked against what you actually did
##  - paranoia distortion: at high paranoia, weak memories come back twisted

signal changed

const STOP := ["the", "a", "an", "and", "or", "to", "of", "i", "you", "it", "is", "was", "in", "on", "that", "this",
	"me", "my", "her", "she", "we", "be", "for", "with", "so", "but", "are", "at", "im", "its", "just", "do", "did"]
const PROMISE_KINDS := {
	"outside": ["out", "outside", "walk", "date", "park", "beach", "trip"],
	"cook": ["cook", "dinner", "food", "breakfast", "lunch", "meal", "bake"],
	"cuddle": ["cuddle", "hug", "hold you", "snuggle"],
	"game_night": ["play", "game night", "games", "co-op"],
	"chores": ["clean", "chores", "dishes", "laundry", "tidy"],
	"nap": ["rest", "nap", "sleep in"],
	"meds": ["meds", "medicine", "pills"],
}

var memories: Array = []
var convo: Array = []
var _next_id := 1
var _pending: Array = []
var _flushing := false
var last_retrieved: Array = []


func reset() -> void:
	memories = []
	convo = []
	_pending = []
	_next_id = 1
	last_retrieved = []
	changed.emit()


# ------------------------------------------------------------------ memories

func add(fact: String, type: String, importance: int, source: String = "game") -> Dictionary:
	fact = PixelFont.sanitize(fact).strip_edges().left(220)
	if fact.length() < 6:
		return {}
	importance = clampi(importance, 1, 5)
	for m in memories:
		if _keyword_sim(m.fact, fact) > 0.8:
			m.importance = maxi(m.importance, importance)
			m.recalls += 1
			return m
	var m := {"id": _next_id, "fact": fact, "type": type, "importance": importance, "day": GS.day,
		"slot": GS.slot, "recalls": 0, "source": source, "emb": PackedFloat32Array(), "score": 0.0}
	_next_id += 1
	memories.append(m)
	_pending.append(m)
	_flush()
	changed.emit()
	return m


func _flush() -> void:
	if _flushing or _pending.is_empty() or not Ollama.embed_ready:
		return
	_flushing = true
	var batch := _pending.duplicate()
	_pending.clear()
	var embs := await Ollama.embed(batch.map(func(m): return m.fact), "embed_memory")
	if embs.size() == batch.size():
		for i in batch.size():
			batch[i].emb = embs[i]
		# semantic de-duplication: merge near-identical memories
		for m in batch:
			for o in memories:
				if o != m and o.emb.size() > 0 and Ollama.cosine(o.emb, m.emb) > 0.94:
					o.importance = maxi(o.importance, m.importance)
					o.recalls += 1
					memories.erase(m)
					break
	_flushing = false
	if not _pending.is_empty():
		_flush()


func wait_embedded() -> void:
	var guard := 0
	while (_flushing or not _pending.is_empty()) and Ollama.embed_ready and guard < 400:
		if not _flushing:
			_flush()
		await get_tree().process_frame
		guard += 1


## Top memories for this moment. Core (importance 5) memories always come first.
func retrieve(query: String, k: int = -1) -> Array:
	if k < 0:
		k = int(Config.value("memories_per_turn", 8))
	if memories.is_empty():
		last_retrieved = []
		return []
	await wait_embedded()
	var qemb := PackedFloat32Array()
	if Ollama.embed_ready and query.strip_edges() != "":
		var e := await Ollama.embed([query], "embed_query")
		if e.size() > 0:
			qemb = e[0]
	for m in memories:
		var sim := Ollama.cosine(qemb, m.emb) if qemb.size() > 0 and m.emb.size() > 0 else _keyword_sim(query, m.fact)
		var recency := exp(-float(GS.day - int(m.day)) / 5.0)
		m.score = 0.55 * sim + 0.25 * (float(m.importance) / 5.0) + 0.2 * recency
	var core := memories.filter(func(m): return int(m.importance) >= 5)
	core.sort_custom(func(a, b): return int(a.day) > int(b.day))
	core = core.slice(0, 4)
	var rest := memories.filter(func(m): return not core.has(m))
	rest.sort_custom(func(a, b): return float(a.score) > float(b.score))
	var chosen: Array = core + rest.slice(0, maxi(3, k - core.size()))
	for m in chosen:
		m.recalls += 1
	last_retrieved = chosen
	return chosen


func render(mems: Array) -> String:
	if mems.is_empty():
		return "(nothing yet - you two are just starting this chapter)"
	var lines := []
	var hazy: bool = GS.s.paranoia >= 65
	for m in mems:
		var tag := ""
		if hazy and int(m.importance) <= 3 and m.type != "promise":
			tag = "  [this memory feels hazy; you suspect the worst about it]"
		lines.append("- day %d: %s%s" % [int(m.day), m.fact, tag])
	return "\n".join(lines)


static func _words(s: String) -> Array:
	var out := []
	var clean := s.to_lower()
	for ch in ".,!?;:'\"()[]":
		clean = clean.replace(ch, " ")
	for w in clean.split(" ", false):
		if w.length() > 2 and not STOP.has(w):
			out.append(w)
	return out


static func _keyword_sim(a: String, b: String) -> float:
	var wa := _words(a)
	var wb := _words(b)
	if wa.is_empty() or wb.is_empty():
		return 0.0
	var common := 0
	for w in wa:
		if wb.has(w):
			common += 1
	return common / sqrt(float(wa.size() * wb.size()))


# ------------------------------------------------------------------ conversation

func add_text(who: String, text: String) -> void:
	convo.append({"who": who, "text": text, "day": GS.day, "slot": GS.slot})
	if convo.size() > 80:
		convo = convo.slice(convo.size() - 80)
	changed.emit()


func recent(n: int = -1) -> String:
	if n < 0:
		n = int(Config.value("chat_window", 12))
	var lines := []
	for t in convo.slice(maxi(0, convo.size() - n)):
		var who: String = "you (ophia)" if t.who == "ophia" else GS.player_name
		lines.append("[day %d %s] %s: %s" % [int(t.day), GS.SLOTS[int(t.slot)], who, t.text])
	return "\n".join(lines) if lines.size() > 0 else "(no texts yet today)"


func today_texts() -> String:
	var lines := []
	for t in convo:
		if int(t.day) == GS.day:
			lines.append("%s: %s" % ["ophia" if t.who == "ophia" else GS.player_name, t.text])
	return "\n".join(lines)


# ------------------------------------------------------------------ promises

func add_promise(text: String) -> Dictionary:
	var low := text.to_lower()
	var kinds := []
	for k in PROMISE_KINDS:
		for w in PROMISE_KINDS[k]:
			if low.contains(w):
				kinds.append(k)
				break
	if kinds.is_empty():
		kinds = ["cuddle", "cook", "outside", "game_night", "chores"]
	var due := GS.day if (low.contains("tonight") or low.contains("today") or low.contains("later")) else GS.day + 1
	var p := {"text": text.left(120), "kinds": kinds, "made_day": GS.day, "made_slot": GS.slot, "due_day": due, "status": "open"}
	GS.promises.append(p)
	add("her girlfriend promised: \"%s\" (due day %d)" % [text.left(100), due], "promise", 4, "promise")
	return p


## Called at the end of each day. Returns {"kept": [...], "broken": [...]}.
func check_promises() -> Dictionary:
	var res := {"kept": [], "broken": []}
	for p in GS.promises:
		if p.status != "open" or int(p.due_day) > GS.day:
			continue
		var kept := false
		for a in GS.action_log:
			if int(a.day) >= int(p.made_day) and (p.kinds as Array).has(a.id):
				if int(a.day) > int(p.made_day) or int(a.slot) >= int(p.made_slot):
					kept = true
		p.status = "kept" if kept else "broken"
		if kept:
			res.kept.append(p)
			GS.apply({"affection": 6, "paranoia": -4})
			add("her girlfriend kept her promise: \"%s\"" % p.text, "shared_moment", 4, "promise")
		else:
			res.broken.append(p)
			GS.apply({"affection": -10, "paranoia": 7})
			add("her girlfriend broke her promise: \"%s\"" % p.text, "grudge", 5, "promise")
			GS.set_flag("pending_broken_promise")
	return res


func render_promises() -> String:
	var lines := []
	for p in GS.promises:
		lines.append("- \"%s\" (made day %d, due day %d) -> %s" % [p.text, int(p.made_day), int(p.due_day), p.status.to_upper()])
	return "\n".join(lines) if lines.size() > 0 else "(none)"


# ------------------------------------------------------------------ save

func to_save() -> Dictionary:
	var ms := []
	for m in memories:
		var c: Dictionary = m.duplicate()
		c.emb = Array(m.emb)
		ms.append(c)
	return {"memories": ms, "convo": convo, "next_id": _next_id}


func from_save(d: Dictionary) -> void:
	memories = []
	for m in d.get("memories", []):
		m.emb = PackedFloat32Array(m.get("emb", []))
		m.importance = int(m.importance)
		m.day = int(m.day)
		memories.append(m)
	convo = d.get("convo", [])
	_next_id = int(d.get("next_id", memories.size() + 1))
	changed.emit()
