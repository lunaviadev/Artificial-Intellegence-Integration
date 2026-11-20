extends Node
## Prints a scripted conversation with Ophia in two moods, to eyeball how human she sounds.
##   godot --headless --path ai-game-thingy res://tests/chat_probe.tscn

const SCRIPT := [
	["reassure", "hey. i'm not going anywhere ok"],
	["", "what are you working on rn"],
	["", "remember the burnt heart pancakes lol"],
	["dismiss", "k"],
	["", "sorry. that was cold. i'm just tired"],
]


func _ready() -> void:
	await Ollama.wait_ready()
	for mood in ["okay", "spiralling"]:
		GS.reset()
		Mem.reset()
		GS.player_name = "June"
		GS.day = 4
		GS.slot = 2
		if mood == "spiralling":
			GS.apply({"stress": 45, "paranoia": 55, "affection": -10})
		Mem.add("June and Ophia met when June laughed at the bad ending of lullaby.exe", "shared_moment", 5)
		Mem.add("on day 3 ophia made burnt heart-shaped pancakes and June ate every one", "shared_moment", 4)
		Mem.add("a streamer called lullaby.exe 'mid' and ophia still thinks about it", "her_feeling", 4)
		await Mem.wait_embedded()
		print("\n[Smoke] ===== mood: %s (%s) =====" % [mood, GS.feelings()])
		var op := await GF.opener("June chose for you to 'code' tonight. it went badly: she stares at the same function for an hour.")
		_show(op)
		for i in SCRIPT.size():
			var step: Array = SCRIPT[i]
			Mem.add_text("me", step[1])
			var rec := {"intent": step[0]}
			if step[0] == "":
				rec = await Intents.recognise(step[1])
			var eff := Intents.apply(rec.intent, step[1])
			print("[Smoke]   june: %s   [%s %s]" % [step[1], rec.intent, eff.reaction])
			var r := await GF.reply(step[1], rec.intent, eff.reaction, eff.note, "", i == SCRIPT.size() - 1)
			_show(r)
	get_tree().quit()


func _show(t: Dictionary) -> void:
	print("[Smoke]     RAW ", GF.last_raw.replace("\n", " ").left(400))
	var react: String = t.get("react", "none")
	print("[Smoke]   ophia%s:%s" % ["" if react == "none" else " (reacts %s)" % react, "".join((t.messages as Array).map(func(b): return "\n[Smoke]       | " + b))])
	if str(t.get("question", "")) != "":
		print("[Smoke]       (asked: %s)" % t.question)
