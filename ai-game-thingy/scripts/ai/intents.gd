extends Node
## Phrase recogniser: turns what you text Ophia into a game intent with a deterministic,
## clamped effect. Pass 1: hand-written regex tables (priority order). Pass 2: embedding
## similarity to example phrases. Pass 3 (in GF): the LLM's own classification as tiebreaker.

const PRIORITY := ["reassure", "threaten_leave", "insult", "mention_mira", "jealousy_bait", "blame", "promise",
	"recall_memory", "say_i_love_you", "comfort", "apologise", "ask_feelings", "compliment_work", "compliment_her",
	"flirt", "suggest_break", "urge_work", "talk_money", "food", "goodnight", "ask_about_game", "joke", "dismiss"]
const EMBED_THRESHOLD := 0.72

var defs := {}
var _regex := {}            # intent -> Array[RegEx]
var _examples: Array = []   # [{intent, emb}]
var _embedded := false


func _ready() -> void:
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/intents.json"))
	defs = p.get("intents", {}) if p is Dictionary else {}
	for id in defs:
		var list: Array[RegEx] = []
		for pat in defs[id].get("phrases", []):
			var r := RegEx.new()
			if r.compile(pat) == OK:
				list.append(r)
			else:
				push_warning("bad intent regex for %s: %s" % [id, pat])
		_regex[id] = list
	_prepare_embeddings()


func ids() -> Array:
	return defs.keys()


func _prepare_embeddings() -> void:
	await Ollama.wait_ready()
	if not Ollama.embed_ready:
		return
	var texts := []
	var owners := []
	for id in defs:
		for ex in defs[id].get("examples", []):
			texts.append(ex)
			owners.append(id)
	var embs := await Ollama.embed(texts, "embed_intents")
	if embs.size() == texts.size():
		for i in texts.size():
			_examples.append({"intent": owners[i], "emb": embs[i]})
		_embedded = true


## Returns {intent, confidence, method}.
func recognise(text: String) -> Dictionary:
	var low := " " + text.to_lower().strip_edges() + " "
	var lie := _detect_lie(low)
	if lie != "":
		return {"intent": "lie", "confidence": 1.0, "method": "rule", "note": lie}
	for id in PRIORITY:
		for r in _regex.get(id, []):
			if r.search(low if id != "dismiss" else text.to_lower().strip_edges()):
				return {"intent": id, "confidence": 1.0, "method": "phrase"}
	if _embedded:
		var e := await Ollama.embed([text], "embed_intent_query")
		if e.size() > 0:
			var best := ""
			var best_s := 0.0
			for ex in _examples:
				var sc := Ollama.cosine(e[0], ex.emb)
				if sc > best_s:
					best_s = sc
					best = ex.intent
			if best_s >= EMBED_THRESHOLD:
				return {"intent": best, "confidence": snappedf(best_s, 0.01), "method": "embedding"}
	# talking about a remembered moment counts as recall
	for m in Mem.memories:
		if m.type in ["shared_moment", "inside_joke"] and Mem._keyword_sim(text, m.fact) > 0.45:
			return {"intent": "recall_memory", "confidence": 0.6, "method": "memory"}
	return {"intent": "unknown", "confidence": 0.0, "method": "none"}


## Contradictions with what actually happened (the game log is ground truth).
func _detect_lie(low: String) -> String:
	var claims := {"cooked": "cook", "made dinner": "cook", "cleaned": "chores", "did the dishes": "chores",
		"took you out": "outside", "reminded you": "meds"}
	for c in claims:
		if low.contains("i " + c) and not GS.did_today(claims[c]):
			return "claimed '%s' but didn't" % c
	if (low.contains("never promised") or low.contains("didn't promise") or low.contains("never said that")) \
			and GS.promises.any(func(p): return p.status != "kept"):
		return "denied a promise she made"
	return ""


## Apply an intent's effect with context rules. Returns {deltas, reaction, note}.
func apply(intent: String, text: String) -> Dictionary:
	var d: Dictionary = defs.get(intent, defs.get("unknown", {}))
	var fx: Dictionary = (d.get("effects", {}) as Dictionary).duplicate()
	var reaction: String = d.get("reaction", "neutral")
	var note := ""
	var uses: int = GS.intent_uses.get(intent, 0)
	GS.intent_uses[intent] = uses + 1
	var st := GS.s
	match intent:
		"urge_work":
			if st.stress >= 70:
				fx = {"stress": 8, "affection": -5, "motivation": -2}
				reaction = "negative"
				note = "pushed her while she's overwhelmed"
		"say_i_love_you", "compliment_her", "compliment_work", "flirt":
			# diminishing returns when spammed
			for k in fx.keys():
				if fx[k] > 0:
					fx[k] = maxi(0, fx[k] - uses * 3)
			if uses >= 2:
				reaction = "neutral"
				note = "said it too many times today"
			if intent == "flirt" and st.affection < 35:
				fx = {"affection": -2}
				reaction = "negative"
				note = "flirting while things are cold"
		"reassure", "comfort":
			if st.paranoia >= 60 or st.stress >= 70:
				for k in fx.keys():
					fx[k] = int(fx[k] * 1.5)
				note = "she really needed that"
		"apologise":
			var broken := GS.promises.filter(func(p): return p.status == "broken" and not p.get("forgiven", false))
			if broken.size() > 0:
				broken[0].forgiven = true
				fx = {"affection": 5, "paranoia": -5}
				note = "apologised for a broken promise"
		"promise":
			if GS.promises.filter(func(p): return p.status == "open").size() >= 3:
				fx = {"paranoia": 3}
				reaction = "neutral"
				note = "too many open promises"
			else:
				Mem.add_promise(text)
				note = "promise recorded"
		"talk_money":
			var rent := GS.next_rent()
			if not rent.is_empty() and st.money >= int(rent.amount):
				fx = {"motivation": 3, "stress": -2}
				reaction = "positive"
		"ask_feelings":
			if st.affection >= 70:
				note = "she might open up about a secret"
		"goodnight":
			if GS.slot != 2:
				fx = {}
				reaction = "neutral"
		"insult", "blame", "threaten_leave", "jealousy_bait":
			Mem.add("her girlfriend texted: \"%s\"" % text.left(90), "grudge", 4 if intent != "threaten_leave" else 5, "intent")
		"recall_memory":
			Mem.add("her girlfriend remembered something about them, which meant a lot", "her_feeling", 3, "intent")
	var real := GS.apply(fx)
	return {"deltas": real, "reaction": reaction, "note": note}


const TONE := {
	"reassure": "soft", "comfort": "soft", "say_i_love_you": "soft", "compliment_her": "soft", "compliment_work": "soft",
	"food": "soft", "goodnight": "soft", "apologise": "soft", "flirt": "soft",
	"ask_feelings": "honest", "ask_about_game": "honest", "talk_money": "honest", "promise": "honest", "joke": "honest",
	"urge_work": "push", "suggest_break": "push",
	"dismiss": "cold", "blame": "cold", "jealousy_bait": "cold",
}


func tone_of(intent: String) -> String:
	return TONE.get(intent, "honest")


## Quick-reply chips: one soft, one honest, one push and one cold option, picked for the moment.
## Hand-written, so the phone works fully offline.
func chips(context: String = "") -> Array:
	var st := GS.s
	var by_tone := {"soft": [], "honest": [], "push": [], "cold": []}
	if st.paranoia >= 45:
		by_tone.soft.append("reassure")
	if st.stress >= 55:
		by_tone.soft.append("comfort")
		by_tone.push.append("suggest_break")
	if st.motivation < 50 and st.stress < 60:
		by_tone.soft.append("compliment_work")
	if GS.slot == 2:
		by_tone.soft.append("goodnight")
	by_tone.soft.append_array(["say_i_love_you", "compliment_her", "food"])
	if GS.promises.any(func(p): return p.status == "broken" and not p.get("forgiven", false)):
		by_tone.soft.push_front("apologise")
	by_tone.honest.append_array(["ask_feelings", "ask_about_game", "joke", "promise"])
	var rent := GS.next_rent()
	if not rent.is_empty() and st.money < int(rent.amount):
		by_tone.honest.push_front("talk_money")
	if st.progress < 100:
		by_tone.push.push_front("urge_work")
	by_tone.push.append("suggest_break")
	by_tone.cold.append_array(["dismiss"])
	var out := []
	if context != "" and defs.has(context):
		var cs: Array = defs[context].get("chips", [])
		if cs.size() > 0:
			out.append({"text": cs[randi() % cs.size()], "intent": context, "tone": tone_of(context)})
	for tone in ["soft", "honest", "push", "cold"]:
		if out.size() >= 4:
			break
		var ids: Array = by_tone[tone]
		# a little variety: usually the most relevant, sometimes the next one
		var pick := 0 if randf() < 0.65 or ids.size() < 2 else 1
		for k in range(pick, ids.size()):
			var id: String = ids[k]
			var cs: Array = defs.get(id, {}).get("chips", [])
			if cs.size() > 0 and not out.any(func(c): return c.intent == id):
				out.append({"text": cs[randi() % cs.size()], "intent": id, "tone": tone})
				break
	return out