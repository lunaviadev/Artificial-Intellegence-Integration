extends Node
## Automated play-throughs. Each strategy plays a full run through the real Flow (actions,
## events, texting with chips and typed phrases, end of day, endings) and checks the outcome.
##   offline (fast):  godot --headless --path ai-game-thingy res://tests/smoke_test.tscn
##   live LLM + screenshots:  godot --path ai-game-thingy res://tests/smoke_test.tscn -- --live
## Prints [Smoke] PASS/FAIL lines and exits with the failure count.

const TYPED := {
	"care": ["i'm not going anywhere, i believe in you", "come here, breathe with me", "your sprites are so good omg",
		"have you eaten today?", "i promise we'll go out tomorrow", "i love you", "how are you really feeling?"],
	"crunch": ["can you work on the game today? deadline", "focus, we need to ship", "just finish it", "work work work"],
	"neglect": ["whatever", "you're so annoying", "i was texting this cute girl", "k", "this is your fault", "maybe we should break up"],
}

var desk: Node
var live := false
var strategy := "care"
var ending := ""
var failures := 0
var shots := 0
var _turn := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	live = OS.get_cmdline_user_args().has("--live")
	get_tree().root.set_meta("test_mode", true)
	get_tree().auto_accept_quit = false   # log close requests instead of quitting
	_heartbeat()
	Config.data["text_speed"] = 0.15 if OS.get_cmdline_user_args().has("--live") else 0.01
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="):
			Config.data["days"] = int(a.substr(7))
	await Ollama.wait_ready()
	if not live:
		Ollama.online = false
		Ollama.embed_ready = false
	await _memory_test()
	var expect := {"care": ["indie_darling", "cute_cute", "quiet_life", "wip"], "crunch": ["crunch_ghost", "paranoia", "evicted"],
		"neglect": ["read_receipt", "paranoia", "evicted"]}
	var order := ["care"] if live else ["care", "crunch", "neglect"]
	for st in order:
		await _run(st)
		check(expect[st].has(ending), "%s run ended with '%s' (expected one of %s)" % [st, ending, expect[st]])
	print("[Smoke] telemetry rows: %d  csv: %s" % [Telemetry.entries.size(), Telemetry.csv_path])
	print("[Smoke] DONE failures=%d" % failures)
	Telemetry.write_summary()
	get_tree().quit(failures)


func _notification(what: int) -> void:
	var names := {NOTIFICATION_WM_CLOSE_REQUEST: "WM_CLOSE_REQUEST", NOTIFICATION_WM_GO_BACK_REQUEST: "GO_BACK",
		NOTIFICATION_CRASH: "CRASH", NOTIFICATION_APPLICATION_PAUSED: "APP_PAUSED", NOTIFICATION_WM_WINDOW_FOCUS_OUT: "FOCUS_OUT",
		NOTIFICATION_WM_WINDOW_FOCUS_IN: "FOCUS_IN", NOTIFICATION_PREDELETE: "PREDELETE", NOTIFICATION_EXIT_TREE: "EXIT_TREE"}
	if names.has(what):
		print("[Smoke] notification: %s  (state %s, day %d %s)" % [names[what], desk.flow.state if desk else -1, GS.day, GS.slot_name()])


func _heartbeat() -> void:
	while true:
		await get_tree().create_timer(3.0, true, false, true).timeout
		print("[Smoke] heartbeat: flow=%s day %d %s typing=%s" % [desk.flow.state if desk else -1, GS.day, GS.slot_name(), GF.is_busy()])


func check(cond: bool, what: String) -> void:
	print("[Smoke] %s %s" % ["PASS" if cond else "FAIL", what])
	if not cond:
		failures += 1


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var path := Config.output_dir("media").path_join("%02d_%s.png" % [shots, name])
	get_viewport().get_texture().get_image().save_png(path)
	shots += 1
	print("[Smoke] screenshot ", path)


# ------------------------------------------------------------------ memory system test

func _memory_test() -> void:
	GS.reset()
	Mem.reset()
	GS.player_name = "June"
	Mem.add("June hates mushrooms and picks them off every pizza", "fact_about_her_girlfriend", 3)
	Mem.add("June's favourite band is a shoegaze band called static bloom", "preference", 2)
	for i in 12:
		Mem.add("filler memory number %d about debugging the save system %d" % [i, i * 7], "her_feeling", 1)
	var res := Intents.apply("promise", "i promise we'll go outside tomorrow")
	check(GS.promises.size() == 1 and GS.promises[0].kinds.has("outside"), "promise parsed with kind 'outside'")
	GS.day = 10
	var got := await Mem.retrieve("should we get mushroom pizza tonight?", 6)
	check(got.any(func(m): return str(m.fact).contains("mushrooms")), "day-1 fact recalled on day 10 (%s retrieval)" % ("embedding" if Ollama.embed_ready else "keyword"))
	GS.day = 2
	var pr := Mem.check_promises()
	check(pr.broken.size() == 1 and GS.flag("pending_broken_promise"), "unkept promise is detected as broken")
	var rec := await Intents.recognise("you're not a failure, i'm right here")
	check(rec.intent == "reassure", "recogniser: reassurance -> %s (%s)" % [rec.intent, rec.method])
	rec = await Intents.recognise("you're so stupid")
	check(rec.intent == "insult", "recogniser: insult -> %s" % rec.intent)
	rec = await Intents.recognise("i love your game")
	check(rec.intent != "say_i_love_you", "recogniser: 'i love your game' is not a love confession (%s)" % rec.intent)
	rec = await Intents.recognise("i cooked dinner for you")
	check(rec.intent == "lie", "recogniser: false claim detected as lie (%s)" % rec.intent)
	if live:
		rec = await Intents.recognise("you mean the whole world to me")
		check(rec.intent != "unknown", "embedding fallback catches a paraphrase -> %s (%s)" % [rec.intent, rec.method])


# ------------------------------------------------------------------ full runs

func _run(st: String) -> void:
	strategy = st
	ending = ""
	_turn = 0
	if desk:
		desk.queue_free()
		await get_tree().process_frame
	desk = load("res://scenes/main.tscn").instantiate()
	add_child(desk)
	await get_tree().process_frame
	desk.flow.autoplay = _autoplay
	desk.flow.start("new", "June")
	var guard := 0
	while ending == "" and guard < 20000:
		await get_tree().create_timer(0.05, true, false, true).timeout
		guard += 1
	print("[Smoke] %s: day %d  %s  memories=%d promises=%d devlogs=%d released=%d" % [st, GS.day, GS.summary_line(), Mem.memories.size(), GS.promises.size(), GS.devlogs_found.size(), GS.released.size()])


func _autoplay(kind: String, data: Variant) -> Variant:
	await get_tree().create_timer(0.35 if live else 0.01, true, false, true).timeout
	match kind:
		"action":
			if live and GS.day == 1 and GS.slot == 0:
				await shot("desktop_day1")
			if live and GS.s.paranoia >= 55 and not get_tree().root.has_meta("shot_par"):
				get_tree().root.set_meta("shot_par", true)
				await shot("paranoia")
			return _pick_action()
		"reply":
			_turn += 1
			if live and _turn == 4:
				await shot("phone_texting")
			var chips: Array = data
			if _turn % 2 == 0 or chips.is_empty():
				var pool: Array = TYPED[strategy]
				return {"text": pool[_turn % pool.size()], "intent": ""}
			var good := ["reassure", "comfort", "compliment_work", "say_i_love_you", "ask_feelings", "promise", "food", "goodnight"]
			if strategy == "crunch":
				good = ["urge_work"]
			if strategy == "neglect":
				return {"text": "k", "intent": "dismiss"}
			for c in chips:
				if good.has(c.intent):
					return c
			return chips[0]
		"event":
			if live and not get_tree().root.has_meta("shot_event"):
				get_tree().root.set_meta("shot_event", true)
				await shot("event")
			var e: Dictionary = data
			var choices: Array = e.choices
			if strategy == "neglect":
				return choices.size() - 1
			for i in choices.size():
				if choices[i].has("phone") and strategy == "care":
					return i
			return 0
		"ending":
			if live:
				desk.open_app("memories")
				await get_tree().create_timer(0.4).timeout
				await shot("memories_dat")
				desk.open_app("memories")
				desk.open_app("taskmgr")
				await get_tree().create_timer(0.4).timeout
				await shot("taskmgr")
				desk.overlays.show_ending(data.id, data.final, GS.unlock_ending(data.id))
				await get_tree().create_timer(0.5).timeout
				await shot("ending_" + str(data.id))
			print("[Smoke] ending: %s | final text: %s" % [data.id, str(data.final).replace("\n", " / ")])
			ending = data.id
	return null


func _pick_action() -> String:
	var ok := func(id): return Actions.blocked_reason(Actions.get_action(id)) == "" and Actions.visible(Actions.get_action(id))
	var s := GS.s
	match strategy:
		"care":
			if ok.call("release"):
				return "release"
			if s.paranoia >= 35 and ok.call("meds"):
				return "meds"
			if s.stress >= 55:
				for id in ["cuddle", "nap", "outside", "game_night"]:
					if ok.call(id):
						return id
			if GS.slot == 2 and s.affection < 85 and ok.call("game_night") and GS.day % 2 == 0:
				return "game_night"
			if GS.day >= 2 and not GS.devlogs_found.has(1) and ok.call("chores"):
				return "chores"
			if GS.day >= 8 and not GS.devlogs_found.has(5) and ok.call("outside"):
				return "outside"
			for id in ["playtest", "draw", "code"]:
				if ok.call(id) and (id != "playtest" or s.polish < 60):
					return id
			return "cuddle"
		"crunch":
			if ok.call("release"):
				return "release"
			if ok.call("all_nighter"):
				return "all_nighter"
			return "code"
		"neglect":
			for id in ["check_phone", "doomscroll", "reviews"]:
				if ok.call(id):
					return id
			return "stream" if ok.call("stream") else "code"
	return "code"
