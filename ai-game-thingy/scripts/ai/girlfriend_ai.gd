extends Node
## Ophia's voice. Every request is built from layers: character bible -> live feelings ->
## retrieved long-term memories -> promises -> recent texts -> the moment. Falls back to
## hand-written lines when Ollama is offline.

signal typing_changed(active: bool)

var bible := {}
var fallback := {}
var _busy := 0
var last_raw := ""
var last_thought := ""   # her private reasoning for the last text (shown in memories.dat)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bible = _json("res://data/ophia.json")
	fallback = _json("res://data/fallback_texts.json")


static func _json(path: String) -> Dictionary:
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return p if p is Dictionary else {}


func is_busy() -> bool:
	return _busy > 0


func _busy_delta(d: int) -> void:
	_busy = maxi(0, _busy + d)
	typing_changed.emit(_busy > 0)


# ------------------------------------------------------------------ prompt layers

func system_prompt() -> String:
	var n := GS.player_name
	var lines := []
	lines.append("You are Ophia, a 24-year-old indie game developer, texting your girlfriend %s. You are both girls. You always refer to %s with she/her pronouns. This is a private text conversation between two people who live together and love each other, messily." % [n, n])
	lines.append("ABOUT YOU:\n- " + "\n- ".join(bible.get("bible", [])))
	lines.append("HOW YOU TEXT:\n- " + "\n- ".join(bible.get("texting_style", [])) + "\n- " + "\n- ".join(bible.get("voice_rules", [])))
	var ex := []
	for e in bible.get("voice_examples", []):
		ex.append("(when %s) %s: \"%s\" -> you: %s" % [e.mood, n, e.her, " | ".join((e.ophia as Array).map(func(b): return "\"%s\"" % b))])
	lines.append("EXAMPLES OF YOUR VOICE (style only, never copy them word for word):\n" + "\n".join(ex))
	var secrets := []
	for sec in bible.get("secrets", []):
		if GS.s.affection >= int(sec.min_affection):
			secrets.append(sec.text)
	if secrets.size() > 0:
		lines.append("SECRETS YOU MIGHT SHARE if she asks gently how you really feel:\n- " + "\n- ".join(secrets))
	lines.append("""OUTPUT:
- a_thought: FIRST, privately, in one short sentence: what did she just say or do, and how does it make you feel right now? (never shown to her)
- messages: 1 to 4 separate text bubbles, sent one after another. lowercase. ascii emoticons only.
- react: a tapback on her last text (heart, haha, sad, !!, ?) or "none". use it like a real person: not every time.
- question: if one of your bubbles asks her something you genuinely want answered, copy that question here, else "".
- remember: 0 to 2 NEW things worth remembering long-term (facts about %s, promises, how you felt, inside jokes), in third person, e.g. "%s said she hates mushrooms". importance 1-5; 5 only for life-changing moments.
RULES:
- Stay in character. Never mention being an AI, a model, a prompt or a game.
- Your tone must follow YOUR FEELINGS and HOW IT LANDED. If it hurt, show it. If it helped, show that.
- Use your memories naturally and specifically when they fit (not every message). Never invent big events that are not in your memories.
- Dark feelings are allowed but stay implied. Never describe self-harm methods or give instructions to hurt anyone.""" % [n, n])
	return "\n\n".join(lines)


func _context(query: String, include_recent: bool = true) -> Dictionary:
	var mems := await Mem.retrieve(query)
	var today := GS.today_actions()
	var q: String = GS.flags.get("open_question", "")
	var block := """RIGHT NOW: day %d of %d, %s. %s
TODAY SO FAR: %s
YOUR MEMORIES (most relevant first):
%s
PROMISES %s MADE YOU:
%s%s""" % [GS.day, GS.days_total(), GS.slot_name(), GS.feelings(),
		", ".join(today) if today.size() > 0 else "nothing yet",
		Mem.render(mems), GS.player_name.to_upper(), Mem.render_promises(),
		("\nYOU ASKED HER \"%s\" EARLIER AND SHE NEVER ANSWERED. you noticed." % q) if q != "" else ""]
	if include_recent:
		block += "\nRECENT TEXTS:\n" + Mem.recent()
	return {"text": block, "count": mems.size()}


## The real chat: system persona, state + memories, then the actual text history as turns.
func _conversation(query: String, moment: String) -> Dictionary:
	var ctx := await _context(query, false)
	var msgs := [{"role": "system", "content": system_prompt()}, {"role": "system", "content": ctx.text}]
	var n := int(Config.value("chat_window", 12))
	for t in Mem.convo.slice(maxi(0, Mem.convo.size() - n)):
		var role := "assistant" if t.who == "ophia" else "user"
		var content: String = t.text
		if msgs.size() > 2 and msgs[-1].role == role:
			msgs[-1].content += "\n" + content
		else:
			msgs.append({"role": role, "content": content})
	msgs.append({"role": "system", "content": moment})
	return {"messages": msgs, "count": ctx.count}


func _landed(reaction: String, note: String) -> String:
	var base: String = {"positive": "it made you feel better and closer to her. let the warmth show, about what she actually said",
		"neutral": "it didn't move you much either way. answer it plainly",
		"negative": "it stung. your reply is short and hurt, cold or defensive. do NOT change the subject and do NOT act cheerful"}.get(reaction, "unclear")
	return base + (" (%s)" % note if note != "" else "")


func _clean(reply: String) -> String:
	reply = PixelFont.sanitize(reply.replace("\\n", "\n")).strip_edges()
	var lines := reply.split("\n", false)
	return "\n".join(lines.slice(0, 4)).left(320)


## Turn the model's bubbles into clean, human-looking texts (with stress typos + corrections).
func _bubbles(raw: Variant) -> Array:
	var out := []
	if raw is Array:
		for b in raw:
			var s := PixelFont.sanitize(str(b).replace("\\n", " ").replace("\n", " ")).strip_edges()
			if s.begins_with("\"") and s.ends_with("\"") and s.length() > 2:
				s = s.substr(1, s.length() - 2)
			var star := RegEx.create_from_string("\\*[^*]{3,}\\*")
			s = star.sub(s, "", true).strip_edges()
			s = s.trim_prefix("$;").trim_prefix("$").lstrip("[]{}|_/(").rstrip("[]{}|_/").strip_edges()
			var low := s.to_lower()
			if low.contains("player_intent") or low.contains("a_thought") or low.begins_with("mood:") or low.begins_with("react:") or low.begins_with("remember:") or low.begins_with("question:"):
				continue
			if s.ends_with(":") and s.length() < 14:
				continue
			if s.length() > 1 and s[0] != s[0].to_lower() and s[1] == s[1].to_lower():
				s = s[0].to_lower() + s.substr(1)  # she types lowercase (all-caps words stay)
			var junk := (s.begins_with("(") and s.ends_with(")")) or s.to_lower() == "ophia" or s.to_lower().begins_with(GS.player_name.to_lower() + ":") or s.to_lower().begins_with("ophia:")
			if s != "" and not junk and not out.has(s):
				out.append(s.left(140))
	elif raw is String:
		for s in _clean(raw).split("\n", false):
			out.append(s)
	out = out.slice(0, 4)
	if (GS.s.stress >= 70 or GS.s.paranoia >= 65) and out.size() > 0 and randf() < 0.3:
		var i := randi() % out.size()
		var words: PackedStringArray = (out[i] as String).split(" ")
		var cands := []
		for wi in words.size():
			if words[wi].length() >= 4 and words[wi].is_valid_identifier():
				cands.append(wi)
		if cands.size() > 0:
			var wi: int = cands[randi() % cands.size()]
			var w := words[wi]
			var p := randi_range(1, w.length() - 2)
			words[wi] = w.substr(0, p) + w[p + 1] + w[p] + w.substr(p + 2)
			out[i] = " ".join(words)
			if randf() < 0.6 and out.size() < 4:
				out.insert(i + 1, "*" + w)
	return out


static func _novel(n: String, said: Dictionary) -> bool:
	if n == "" or said.has(n):
		return false
	if n.length() >= 10:
		for k in said:
			if k.length() >= 10 and (k.contains(n) or n.contains(k)):
				return false
	return true


static func _norm(s: String) -> String:
	var r := RegEx.create_from_string("[^a-z0-9 ]")
	return r.sub(s.to_lower(), "", true).strip_edges()


func _final_mood(llm_mood: String) -> String:
	if GS.s.paranoia >= 75:
		return "paranoid"
	if GS.s.stress >= 88:
		return "crying"
	return llm_mood if Schemas.MOODS.has(llm_mood) else GS.mood


func _store_memories(list: Variant) -> void:
	if not (list is Array):
		return
	for m in (list as Array).slice(0, 2):
		if m is Dictionary:
			Mem.add(str(m.get("fact", "")), str(m.get("type", "her_feeling")), clampi(int(m.get("importance", 2)), 1, 4), "llm")


func _parse_turn(r: Dictionary, kind: String) -> Dictionary:
	last_raw = str(r.get("text", ""))
	if not r.ok:
		return {}
	var bubbles := _bubbles(r.data.get("messages", r.data.get("reply", "")))
	# never resend something already said in this conversation window (by her OR echoing you)
	var said := {}
	for t in Mem.convo.slice(maxi(0, Mem.convo.size() - 16)):
		for b in str(t.text).split("\n", false):
			said[_norm(b)] = true
	bubbles = bubbles.filter(func(b): return _novel(_norm(b), said))
	if bubbles.is_empty():
		return {}
	_store_memories(r.data.get("remember"))
	var q := PixelFont.sanitize(str(r.data.get("question", ""))).strip_edges()
	if q.length() > 3 and q.contains("?"):
		GS.flags["open_question"] = q.left(100)
	else:
		q = ""
	var react: String = r.data.get("react", "none")
	var thought := PixelFont.sanitize(str(r.data.get("a_thought", r.data.get("thought", "")))).left(160)
	if thought != "":
		last_thought = thought
	return {"messages": bubbles, "react": react if Schemas.REACTS.has(react) else "none",
		"mood": _final_mood(str(r.data.get("mood", ""))), "llm_intent": str(r.data.get("player_intent", "unknown")),
		"question": q, "source": "llm", "kind": kind}


func _fallback_turn(pool: Array) -> Dictionary:
	var t: String = pool[randi() % pool.size()] if pool.size() > 0 else "..."
	return {"messages": _bubbles(t), "react": "none", "mood": GS.mood, "llm_intent": "unknown", "question": "", "source": "fallback"}


func _commit(out: Dictionary) -> Dictionary:
	Mem.add_text("ophia", "\n".join(out.messages))
	return out


# ------------------------------------------------------------------ texting

## One model turn with a retry if it comes back empty (so stock fallback lines stay rare).
func _ask(kind: String, conv: Dictionary, num_predict: int) -> Dictionary:
	for attempt in 2:
		var r := await Ollama.chat_messages(kind, conv.messages, Schemas.text(Intents.ids()),
			{"num_predict": num_predict, "memories": conv.count, "temperature": 0.85 + attempt * 0.1, "timeout": 45.0, "retries": 0})
		var out := _parse_turn(r, kind)
		if not out.is_empty():
			return out
		if not Ollama.online:
			break
	return {}


## Ophia texts first after an action. situation = what just happened (written by the game).
func opener(situation: String) -> Dictionary:
	var out := {}
	if Ollama.online:
		_busy_delta(1)
		var conv := await _conversation(situation, "A little while has passed. WHAT JUST HAPPENED: %s\nYou text %s first, about this or whatever is actually on your mind. Short bubbles. react: none. player_intent: unknown." % [situation, GS.player_name])
		out = await _ask("text_opener", conv, 220)
		_busy_delta(-1)
	if out.is_empty():
		out = _fallback_turn(fallback.get("opener", {}).get(GS.mood_group(), ["hey"]))
	return _commit(out)


## A random text when she's bored or something's bugging her (between choices).
func spontaneous() -> Dictionary:
	var out := {}
	if Ollama.online:
		_busy_delta(1)
		var conv := await _conversation("random thought", "You're at your desk and %s hasn't texted in a while. Send something small and unprompted: a random thought, a complaint about a bug, a meme-ish observation, a worry, or something you remembered about her. 1-2 bubbles. react: none. player_intent: unknown." % GS.player_name)
		out = await _ask("text_spontaneous", conv, 160)
		_busy_delta(-1)
	if out.is_empty():
		out = _fallback_turn(fallback.get("opener", {}).get(GS.mood_group(), ["hey"]))
	return _commit(out)


## Reply to the player's text (already stored in Mem.convo). intent/reaction come from the recogniser.
func reply(player_text: String, intent: String, reaction: String, note: String, event_prompt: String = "", last_turn: bool = false) -> Dictionary:
	var out := {}
	if Ollama.online:
		_busy_delta(1)
		var moment := "HOW HER LAST TEXT LANDED ON YOU: %s." % _landed(reaction, note)
		if event_prompt != "":
			moment += "\nTHE SITUATION: " + event_prompt
		if last_turn:
			moment += "\nThis is the last exchange for now (you'll both get pulled back into the day). If it fits, wrap up naturally, but don't force a goodbye if you're upset."
		moment += "\nSHE JUST TEXTED: \"%s\". Reply to THAT now, in your own words. player_intent: classify what she was trying to do." % player_text
		var conv := await _conversation(player_text, moment)
		out = await _ask("text_reply", conv, 240)
		_busy_delta(-1)
	if out.is_empty():
		var pool: Array = fallback.get("reply", {}).get(reaction, ["..."])
		out = _fallback_turn(pool)
		if GS.s.paranoia >= 60:
			var tails: Array = fallback.get("paranoid_tail", [])
			if tails.size() > 0:
				out.messages.append_array(_bubbles(tails[randi() % tails.size()]))
		out.react = {"positive": "heart", "negative": "none"}.get(reaction, "none") if randf() < 0.4 else "none"
	return _commit(out)


## Hand-written double-text when you leave her waiting.
func nudge(n: int) -> String:
	var pool: Array = bible.get("nudges", {}).get(GS.mood_group(), ["?"])
	return pool[mini(n, pool.size() - 1)] if n < pool.size() else pool[-1]

# ------------------------------------------------------------------ generated content

## Build a release: we decide the star ratings (game logic), the LLM writes the words.
func release_game(quality: float) -> Dictionary:
	var stars := []
	for i in 5:
		var base: float = 1.3 + quality * 3.6 + GS.s.hype / 100.0 * 0.6
		stars.append(clampi(roundi(base + randf_range(-1.3, 1.3)), 1, 5))
	var avg := 0.0
	for st in stars:
		avg += st
	avg /= stars.size()
	var data := {}
	if Ollama.online:
		_busy_delta(1)
		var ctx := await _context("releasing my game")
		var prompt: String = ctx.text + """

You are releasing your new game today. Its quality is %s. Invent it based on your personality and memories.
Write: title (short, stylised), tagline, genre, a 2-sentence store blurb, and EXACTLY %d user reviews with these star ratings in order: %s (match the tone to the stars; low ones can be cruel or call it 'mid'), and 3 social media chirps from strangers (one may be creepy).""" % [
			["rough and buggy", "decent but unpolished", "good", "really polished and special"][clampi(int(quality * 4.0), 0, 3)], stars.size(), str(stars)]
		var r := await Ollama.chat("release", system_prompt(), prompt, Schemas.release(), {"num_predict": 700, "memories": ctx.count})
		_busy_delta(-1)
		if r.ok:
			data = r.data
	var fb: Dictionary = fallback.get("release", {})
	var game := {
		"title": PixelFont.sanitize(str(data.get("title", _pick(fb.get("titles", ["untitled"]))))).left(40),
		"tagline": PixelFont.sanitize(str(data.get("tagline", _pick(fb.get("taglines", [""]))))).left(80),
		"genre": PixelFont.sanitize(str(data.get("genre", "cute horror"))).left(30),
		"blurb": PixelFont.sanitize(str(data.get("blurb", ""))).left(240),
		"quality": quality, "stars": snappedf(avg, 0.1), "sales": 0, "day": GS.day,
		"source": "llm" if not data.is_empty() else "fallback",
	}
	var revs: Array = data.get("reviews", [])
	for i in stars.size():
		var txt := ""
		var user := "user%d" % randi_range(100, 999)
		if i < revs.size() and revs[i] is Dictionary:
			txt = str(revs[i].get("text", ""))
			user = str(revs[i].get("user", user))
		if txt == "":
			var key := "reviews_good" if stars[i] >= 4 else ("reviews_bad" if stars[i] <= 2 else "reviews_mixed")
			txt = _pick(fb.get(key, ["..."]))
		GS.reviews.push_front({"game": game.title, "user": PixelFont.sanitize(user).left(16), "stars": stars[i], "text": PixelFont.sanitize(txt).left(160)})
	for c in data.get("chirps", []):
		if c is Dictionary:
			GS.add_chirp(str(c.get("user", "anon")).left(16), str(c.get("text", "")).left(140), str(c.get("tone", "neutral")))
	Mem.add("she released her game '%s' and it got %.1f stars on average" % [game.title, avg], "shared_moment", 5 if GS.released.is_empty() else 4, "release")
	return game


## End of day: her diary entry (= the day's compressed memory) + some chirps.
func day_summary() -> String:
	var diary := ""
	if Ollama.online:
		_busy_delta(1)
		var ctx := await _context("how today went")
		var prompt: String = ctx.text + """

TODAY'S TEXTS:
%s

It's late. Write in your private diary about today (3-5 short sentences, your voice, honest about how you really feel, mention specific things that happened and how %s treated you).
core_memory: the single most important thing about today in one third-person sentence.
chirps: 3 short posts strangers made online today about you or your game (mix of tones; more hate when hype is high).""" % [Mem.today_texts(), GS.player_name]
		var r := await Ollama.chat("day_summary", system_prompt(), prompt, Schemas.day_summary(), {"num_predict": 420, "memories": ctx.count})
		_busy_delta(-1)
		if r.ok:
			diary = PixelFont.sanitize(str(r.data.get("diary", ""))).left(600)
			var core := str(r.data.get("core_memory", ""))
			if core.strip_edges() != "":
				Mem.add(core, "her_feeling", 3, "day_summary")
			for c in r.data.get("chirps", []):
				if c is Dictionary:
					GS.add_chirp(str(c.get("user", "anon")).left(16), str(c.get("text", "")).left(140), str(c.get("tone", "neutral")))
	if diary == "":
		diary = _pick(fallback.get("diary", ["..."]))
		if randf() < 0.6:
			var ch: Dictionary = _pick(fallback.get("chirps", [{}]))
			if not ch.is_empty():
				GS.add_chirp(ch.user, ch.text, ch.tone)
	GS.diary.append({"day": GS.day, "text": diary})
	return diary


func final_text(ending_id: String, ending_title: String) -> String:
	if Ollama.online:
		_busy_delta(1)
		var ctx := await _context("everything we've been through")
		var prompt: String = ctx.text + "\n\nThe story is over. The ending is: %s. Write one last text message to %s (2-4 short lines) that fits this ending and references specific memories. If the ending is dark, keep it quiet and implied." % [ending_title, GS.player_name]
		var r := await Ollama.chat("final_text", system_prompt(), prompt, Schemas.final_text(), {"num_predict": 160, "memories": ctx.count})
		_busy_delta(-1)
		if r.ok and str(r.data.get("text", "")) != "":
			return _clean(r.data.text)
	return fallback.get("final", {}).get(Story.ending_kind(ending_id), "...")


static func _pick(a: Array) -> Variant:
	return a[randi() % a.size()] if a.size() > 0 else ""