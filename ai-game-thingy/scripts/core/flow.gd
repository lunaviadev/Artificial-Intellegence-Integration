class_name Flow
extends Node
## The game loop: choose an action -> result -> maybe an event -> texting interlude -> next slot.
## End of day: diary summary, promises, rent, sales, endings.

signal action_picked(id: String)

enum State { BOOT, CHOOSE, BUSY, PHONE, EVENT, ENDING }

var desk: Node
var state := State.BOOT
var autoplay: Callable   # tests can drive the game: func(kind, data) -> Variant


func in_play() -> bool:
	return state in [State.CHOOSE, State.BUSY, State.PHONE, State.EVENT]


func boot() -> void:
	state = State.BOOT
	desk.overlays.run_boot()
	var res: Array = await desk.overlays.boot_done
	start(res[0], res[1])


func start(mode: String, player_name: String) -> void:
	if mode == "continue" and GS.load_save():
		desk.toast("welcome back, %s." % GS.player_name, Config.ACID)
	else:
		GS.reset()
		Mem.reset()
		GS.player_name = player_name
		GS.delete_save()
		_seed_memories()
	desk.todo.action_chosen.connect(_on_action)
	_refresh_all()
	await desk.overlays.day_splash()
	begin_slot()


func _seed_memories() -> void:
	# Core memories from her backstory, so she "remembers" your history from turn one.
	var n := GS.player_name
	Mem.add("%s is ophia's girlfriend. they met eight months ago when %s laughed at the bad ending of lullaby.exe in the good way" % [n, n], "shared_moment", 5, "seed")
	Mem.add("%s and ophia live together in a tiny one-room apartment and rent is due on day 7 and day 14" % n, "fact_about_her_girlfriend", 4, "seed")
	Mem.add("ophia's first game lullaby.exe was called 'mid' by a streamer and she still thinks about it", "her_feeling", 4, "seed")


func _refresh_all() -> void:
	desk.room.set_mood(GS.mood)
	desk.vitals.queue_redraw()
	desk.todo.refresh()
	desk.queue_redraw()


# ------------------------------------------------------------------ slots

func begin_slot() -> void:
	state = State.CHOOSE
	_idle_t = 0.0
	_spontaneous_left = 1
	desk.todo.set_locked(false)
	desk.todo.refresh()
	desk.show_window("todo")
	var idle := {0: "morning light. she's on her second strawberry milk.", 1: "afternoon. the radiator ticks. she's waiting to see what you two do.", 2: "night. her monitor is the brightest thing in the room."}
	desk.room.say(idle[GS.slot], GS.mood)
	desk.phone.set_free_mode(true, GS.free_texts)
	GS.save()
	if autoplay.is_valid():
		var id: String = await autoplay.call("action", null)
		_on_action(id)


func _on_action(id: String) -> void:
	if state != State.CHOOSE or _free_busy:
		return
	state = State.BUSY
	desk.phone.set_free_mode(false)
	action_picked.emit(id)
	desk.todo.set_locked(true)
	var a := Actions.get_action(id)
	var res: Dictionary
	if id == "release":
		res = await _release()
	else:
		res = Actions.perform(id)
	desk.room.say(res.text, "working" if a.get("cat", "") == "WORK" and res.good else GS.mood)
	desk.flash_deltas(res.get("deltas", {}))
	if res.get("devlog", -1) > 0:
		desk.toast("you found one of her old devlogs. (diary.txt)", Config.ACID, 4.0)
		Sfx.play("good")
	if res.get("caught", false):
		desk.toast("she saw you.", Config.RED, 4.0)
		Sfx.play("bad")
	await _wait(1.2)
	if await _check_early_end():
		return
	await _maybe_event()
	if state == State.ENDING:
		return
	if await _check_early_end():
		return
	var situation := "%s chose for you to '%s' this %s. it went %s: %s" % [GS.player_name, a.get("label", id), GS.slot_name(), "well" if res.good else "badly", res.text]
	await interlude(situation)
	if await _check_early_end():
		return
	await _end_slot()


func _end_slot() -> void:
	if GS.slot == 2:
		await _end_of_day()
	else:
		GS.advance_slot()
		begin_slot()


# ------------------------------------------------------------------ texting

var _idle_t := 0.0
var _spontaneous_left := 1
var _free_busy := false


func _ready() -> void:
	call_deferred("_hook_phone")


func _hook_phone() -> void:
	if desk:
		desk.phone.sent.connect(_on_free_text)


func _process(delta: float) -> void:
	# between choices she sometimes texts you first
	if state != State.CHOOSE or autoplay.is_valid() or _free_busy:
		return
	_idle_t += delta
	if _spontaneous_left > 0 and _idle_t > 28.0 + GS.slot * 6.0:
		_spontaneous_left -= 1
		_spontaneous()


func _spontaneous() -> void:
	_free_busy = true
	desk.show_window("phone")
	var t := await GF.spontaneous()
	if state == State.CHOOSE:
		await desk.phone.play_turn(t)
		desk.room.set_mood(t.mood)
	_free_busy = false
	desk.phone.reopen_free()


## Texting her yourself between choices (costs one of today's free texts).
func _on_free_text(text: String, chip_intent: String) -> void:
	if state != State.CHOOSE or not desk.phone.free_mode or _free_busy:
		return
	_free_busy = true
	desk.todo.set_locked(true)
	GS.free_texts -= 1
	await _handle_reply(text, chip_intent, "she texted you out of nowhere while you were both deciding what to do")
	_free_busy = false
	if state == State.CHOOSE:
		desk.todo.set_locked(false)
		desk.phone.set_free_mode(true, GS.free_texts)


## Texting interlude after each action: Ophia texts first; you get 2 replies (3 at night).
func interlude(situation: String) -> void:
	state = State.PHONE
	desk.show_window("phone")
	var ph: PhoneApp = desk.phone
	ph.begin(3 if GS.slot == 2 else 2)
	var op := await GF.opener(situation)
	await ph.play_turn(op)
	desk.room.set_mood(op.mood)
	var left_on_read := false
	while ph.replies_left > 0:
		var r := await _get_reply(Intents.chips())
		if r.is_empty():
			left_on_read = true
			GS.apply({"affection": -3, "paranoia": 4})
			ph.add_system("you left her on read.")
			Mem.add("%s left her on read" % GS.player_name, "grudge", 2, "game")
			break
		await _handle_reply(r.text, r.intent, "", {}, ph.replies_left == 1)
		ph.used_reply()
	if not left_on_read:
		GS.flags.erase("open_question")  # she asked on the last turn; not your fault
	ph.finish()
	if autoplay.is_valid():
		await _wait(0.1)
	else:
		await ph.done


func _get_reply(chips: Array) -> Dictionary:
	var ph: PhoneApp = desk.phone
	ph.ask(chips)
	if autoplay.is_valid():
		var choice: Dictionary = await autoplay.call("reply", chips)
		ph._accepting = false
		return choice
	var state_box := {"done": false, "text": "", "intent": "", "left": false}
	var on_sent := func(t, i):
		state_box.done = true
		state_box.text = t
		state_box.intent = i
	var on_left := func():
		state_box.done = true
		state_box.left = true
	ph.sent.connect(on_sent, CONNECT_ONE_SHOT)
	ph.left_on_read.connect(on_left, CONNECT_ONE_SHOT)
	var waited := 0.0
	var nudges := 0
	while not state_box.done:
		await get_tree().process_frame
		waited += get_process_delta_time()
		# leave her waiting and she double-texts
		if (nudges == 0 and waited > 22.0) or (nudges == 1 and waited > 50.0):
			ph.add_ophia(GF.nudge(nudges))
			Mem.add_text("ophia", GF.nudge(nudges))
			if nudges == 1:
				GS.apply({"paranoia": 2})
			nudges += 1
	if ph.sent.is_connected(on_sent):
		ph.sent.disconnect(on_sent)
	if ph.left_on_read.is_connected(on_left):
		ph.left_on_read.disconnect(on_left)
	if state_box.left:
		return {}
	return {"text": state_box.text, "intent": state_box.intent}


## Recognise -> apply deterministic effect -> she reads it -> replies in character, bubble by bubble.
func _handle_reply(text: String, chip_intent: String, event_prompt: String = "", forced: Dictionary = {}, last_turn: bool = false) -> Dictionary:
	var ph: PhoneApp = desk.phone
	Mem.add_text("me", text)
	GS.flags.erase("open_question")
	var rec := {"intent": chip_intent, "method": "chip", "confidence": 1.0}
	if chip_intent == "":
		rec = await Intents.recognise(text)
	var eff: Dictionary = forced if not forced.is_empty() else Intents.apply(rec.intent, text)
	var tag := "[%s]" % str(rec.intent).replace("_", " ")
	var receipt := ph.add_me(text)
	desk.flash_deltas(eff.get("deltas", {}))
	# she doesn't read it instantly: longer when she's deep in work or upset
	var read_delay := randf_range(0.5, 1.4) + (1.2 if GS.today_actions().size() > 0 and GS.today_actions()[-1] in ["code", "draw", "all_nighter", "jam"] else 0.0)
	await _wait(read_delay * float(Config.value("text_speed", 1.0)))
	ph.mark_read(receipt, tag)
	var r := await GF.reply(text, rec.intent, eff.get("reaction", "neutral"), eff.get("note", ""), event_prompt, last_turn)
	# LLM tiebreaker: if the phrase tables had no idea, trust the model's read of the intent
	if rec.intent == "unknown" and forced.is_empty() and Intents.defs.has(r.get("llm_intent", "")) and not ["unknown", "lie"].has(r.llm_intent):
		var e2 := Intents.apply(r.llm_intent, text)
		desk.flash_deltas(e2.deltas)
		rec.intent = r.llm_intent
		rec.method = "llm"
		ph.mark_read(receipt, "[%s]" % str(rec.intent).replace("_", " "))
	await ph.play_turn(r)
	desk.room.set_mood(r.mood)
	Telemetry.record({"kind": "intent", "model": rec.method, "ok": true, "json_valid": true, "fallback": rec.method != "llm" and rec.method != "embedding",
		"note": "%s (%s %.2f)" % [rec.intent, rec.method, float(rec.get("confidence", 0.0))]})
	return rec


# ------------------------------------------------------------------ events

func _maybe_event() -> void:
	var e := Story.next_event()
	if e.is_empty():
		return
	Story.mark_fired(e)
	state = State.EVENT
	var w: OsWindow = desk.windows["event"]
	w.title = "!! " + str(e.get("title", "event"))
	desk.event_popup.show_event(e)
	w.open_at(Vector2(140, 60))
	Sfx.play("glitch" if GS.s.paranoia > 50 else "ping")
	var idx: int
	if autoplay.is_valid():
		idx = await autoplay.call("event", e)
	else:
		idx = (await desk.event_popup.chosen)
	var choice: Dictionary = e.choices[clampi(idx, 0, e.choices.size() - 1)]
	var result_text := str(choice.get("result", ""))
	if choice.has("phone"):
		w.hide()
		result_text = await _event_phone(e, choice.phone)
		w.open_at(w.position)
	else:
		desk.flash_deltas(GS.apply(choice.get("effects", {})))
	if choice.has("set_flag"):
		GS.set_flag(choice.set_flag)
	if choice.has("memory"):
		var m: Dictionary = choice.memory
		Mem.add(m.fact, m.type, int(m.importance), "event")
	desk.event_popup.show_result(result_text)
	if autoplay.is_valid():
		await _wait(0.2)
	else:
		await desk.event_popup.acknowledged
	w.hide()
	state = State.BUSY


## An event that must be resolved by texting: success depends on the recognised intent.
func _event_phone(e: Dictionary, cfg: Dictionary) -> String:
	state = State.PHONE
	desk.show_window("phone")
	var ph: PhoneApp = desk.phone
	ph.begin(1, cfg.get("prompt", ""))
	var lines := str(e.text).split("\n")
	for l in lines:
		if l.begins_with("ophia:"):
			ph.add_ophia(l.substr(6).strip_edges())
	var chips := Intents.chips()
	var r := await _get_reply(chips)
	var text: String = r.get("text", "...")
	var rec := {"intent": r.get("intent", ""), "method": "chip"}
	if rec.intent == "":
		rec = await Intents.recognise(text)
	var ok: bool = (cfg.get("success_intents", []) as Array).has(rec.intent)
	var branch: Dictionary = cfg.success if ok else cfg.fail
	var real := GS.apply(branch.get("effects", {}))
	if branch.has("money"):
		real.merge(GS.apply({"money": int(branch.money)}))
	if branch.has("set_flag"):
		GS.set_flag(branch.set_flag)
	if branch.has("memory"):
		Mem.add(branch.memory.fact, branch.memory.type, int(branch.memory.importance), "event")
	var forced := {"deltas": real, "reaction": "positive" if ok else "negative",
		"note": "this is exactly what you needed" if ok else "it was the wrong thing to say right now"}
	if r.is_empty():
		ph.add_system("you didn't answer.")
	else:
		await _handle_reply(text, rec.intent, "%s (%s)" % [e.get("title", ""), cfg.get("prompt", "")], forced)
	ph.add_system(("[ %s ]" % branch.get("text", "")) if branch.has("text") else "")
	ph.finish()
	if autoplay.is_valid():
		await _wait(0.2)
	else:
		await ph.done
	state = State.EVENT
	return str(branch.get("text", ""))


# ------------------------------------------------------------------ release

func _release() -> Dictionary:
	var q := Actions.build_quality()
	desk.room.say("uploading... she's holding your hand very tightly.", "working")
	var game := await GF.release_game(q)
	var units := int((GS.s.fans * 0.35 + GS.s.hype * 3.0 + 25.0) * (0.4 + q) * (float(game.stars) / 3.0))
	game.sales = units
	game.day0 = units
	var money := units * 6
	GS.released.append(game)
	GS.set_flag("released_once")
	GS.set_flag("just_released")
	var d := GS.apply({"money": money, "fans": int(units * 0.5), "hype": -int(GS.s.hype * 0.5), "progress": -100, "polish": -100,
		"motivation": 10 if float(game.stars) >= 3.5 else -8, "stress": -10 if float(game.stars) >= 3.5 else 10})
	GS.log_action("release")
	desk.open_app("bazaar")
	return {"text": "'%s' is live. %d copies on day one. %.1f stars. +$%d" % [game.title, units, float(game.stars), money],
		"deltas": d, "good": float(game.stars) >= 3.5}


# ------------------------------------------------------------------ end of day

func _end_of_day() -> void:
	state = State.BUSY
	desk.todo.set_locked(true)
	desk.room.say("she's writing in her diary. she covers it with her arm when you look.", "sleeping")
	await GF.day_summary()
	var pr := Mem.check_promises()
	for p in pr.kept:
		desk.toast("promise kept: \"%s\"" % p.text, Config.ACID, 4.0)
	for p in pr.broken:
		desk.toast("promise broken: \"%s\"" % p.text, Config.RED, 4.0)
		Sfx.play("bad")
	# tail sales
	for g in GS.released:
		var age := GS.day - int(g.day)
		if age >= 1:
			var units := int(float(g.get("day0", 0)) * pow(0.5, age))
			if units > 0:
				g.sales = int(g.sales) + units
				GS.apply({"money": units * 6, "fans": int(units * 0.3)})
	# rent
	if GS.RENT.has(GS.day):
		var amt: int = GS.RENT[GS.day]
		if GS.s.money < amt:
			await _ending("evicted")
			return
		GS.apply({"money": -amt})
		desk.toast("rent paid: -$%d" % amt, Config.LINE, 4.0)
	if await _check_early_end():
		return
	if GS.day >= GS.days_total():
		await _ending(Story.final_ending())
		return
	GS.advance_slot()
	if GS.flag("tired_morning"):
		GS.flags.erase("tired_morning")
		GS.apply({"motivation": -10, "stress": 5})
	desk.queue_redraw()
	await desk.overlays.day_splash()
	begin_slot()


# ------------------------------------------------------------------ endings

func _check_early_end() -> bool:
	var id := Story.early_ending()
	if id == "":
		return false
	# the first time she hits a breaking point you get one warning and a little room
	if not GS.flag("warned_" + id):
		GS.set_flag("warned_" + id)
		var warn: Array = {"crunch_ghost": ["she's at her limit. she isn't okay.", {"stress": -12}],
			"paranoia": ["she's starting to lose the thread. something has to change.", {"paranoia": -12}],
			"read_receipt": ["she's packing a bag 'just in case'.", {"affection": 10}]}[id]
		GS.apply(warn[1])
		desk.toast("!! " + warn[0], Config.RED, 6.0)
		Sfx.play("glitch")
		Mem.add("she hit a breaking point on day %d (%s)" % [GS.day, id.replace("_", " ")], "her_feeling", 5, "game")
		return false
	await _ending(id)
	return true


func _ending(id: String) -> void:
	if state == State.ENDING:
		return
	state = State.ENDING
	GS.ending_id = id
	for w in desk.windows.values():
		w.hide()
	var title: String = Story.endings().get(id, {}).get("title", id)
	desk.toast("ophia is typing...", Config.accent, 3.0)
	var final := await GF.final_text(id, title)
	var seen := GS.unlock_ending(id)
	GS.delete_save()
	Telemetry.write_summary()
	if autoplay.is_valid():
		autoplay.call("ending", {"id": id, "final": final})
		return
	desk.overlays.show_ending(id, final, seen)
	await desk.overlays.ending_done
	for w in ["room", "vitals", "todo", "phone"]:
		desk.show_window(w)
	desk.todo.action_chosen.disconnect(_on_action)
	boot()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout