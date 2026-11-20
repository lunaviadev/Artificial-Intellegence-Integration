class_name Actions
## Hardcoded day actions (data/actions.json) + their special rules. This is the main progression.

static var _list: Array = []
static var _by_id := {}


static func all() -> Array:
	if _list.is_empty():
		var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/actions.json"))
		_list = p if p is Array else []
		for a in _list:
			_by_id[a.id] = a
	return _list


static func get_action(id: String) -> Dictionary:
	all()
	return _by_id.get(id, {})


## "" if available, otherwise the reason it isn't.
static func blocked_reason(a: Dictionary) -> String:
	# JSON numbers load as floats, so compare as ints
	if not (a.get("slots", [0, 1, 2]) as Array).any(func(x): return int(x) == GS.slot):
		return "not in the " + GS.slot_name()
	var req: Dictionary = a.get("req", {})
	if req.has("progress_min") and GS.s.progress < int(req.progress_min):
		return "needs %d%% dev" % int(req.progress_min)
	if req.has("flag") and not GS.flag(req.flag):
		return "locked"
	if req.has("days") and not (req.days as Array).any(func(d): return int(d) == GS.day):
		return "days %s only" % ", ".join((req.days as Array).map(func(d): return str(int(d))))
	if req.get("released", false) and GS.released.is_empty():
		return "nothing released yet"
	if req.get("once_per_day", false) and GS.did_today(a.id):
		return "already today"
	return ""


static func visible(a: Dictionary) -> bool:
	var req: Dictionary = a.get("req", {})
	if req.has("flag") and not GS.flag(req.flag):
		return false
	if a.id == "release" and GS.s.progress < 100:
		return false
	return true


## Perform a (non-release) action. Returns {text, deltas, good, devlog, caught}.
static func perform(id: String) -> Dictionary:
	var a := get_action(id)
	var fx: Dictionary = (a.get("effects", {}) as Dictionary).duplicate()
	var good: bool = GS.s.stress < 55 and GS.s.paranoia < 50
	var out := {"good": good, "devlog": -1, "caught": false, "extra": ""}
	match id:
		"code", "draw":
			var mult := clampf(GS.s.motivation / 55.0, 0.4, 1.4)
			fx.progress = roundi(fx.progress * mult)
			good = good and GS.s.motivation > 35
		"reviews":
			var last: Dictionary = GS.released[-1]
			if float(last.stars) >= 3.5:
				fx = {"motivation": 10, "stress": -4, "paranoia": -2}
				good = true
			else:
				fx = {"stress": 14, "paranoia": 8, "motivation": -6}
				good = false
		"check_phone":
			var caught_chance: float = 0.25 + GS.s.paranoia / 200.0
			if randf() < caught_chance:
				fx = {"affection": -15, "paranoia": 15, "stress": 6}
				good = false
				out.caught = true
				Mem.add("her girlfriend went through her phone without asking and she caught her", "grudge", 5)
			else:
				fx = {"paranoia": 0}
				good = true
		"doomscroll":
			if randf() < 0.5 or GS.day >= 7:
				GS.set_flag("saw_mira")
				good = false
		"all_nighter":
			GS.set_flag("tired_morning")
			good = false
		"stream":
			good = GS.s.paranoia < 45
			if not good:
				fx.paranoia = fx.paranoia + 6
	out.good = good
	# devlog discovery (true-ending items)
	var dl := _devlog_for(id, out.caught)
	if dl > 0:
		out.devlog = dl
		GS.devlogs_found.append(dl)
		GS.set_flag("diary_found")
	var lines: Dictionary = a.get("lines", {})
	var pool: Array = lines.get("good" if good else "bad", lines.get("good", ["..."]))
	out.text = pool[randi() % pool.size()]
	out.deltas = GS.apply(fx)
	GS.log_action(id)
	return out


static func _devlog_for(id: String, caught: bool) -> int:
	var want := {"chores": 1, "check_phone": 2, "doomscroll": 3, "game_night": 4, "outside": 5}
	if not want.has(id):
		return -1
	var n: int = want[id]
	if GS.devlogs_found.has(n):
		return -1
	if n == 1 and GS.day < 2:
		return -1
	if n == 2 and caught:
		return -1
	if n == 4 and GS.s.affection < 60:
		return -1
	if n == 5 and GS.day < 8:
		return -1
	return n


## Quality 0..1 of the current build, for releases.
static func build_quality() -> float:
	return clampf(GS.s.progress / 100.0 * 0.35 + GS.s.polish / 100.0 * 0.45 + GS.s.motivation / 100.0 * 0.2, 0.05, 1.0)
