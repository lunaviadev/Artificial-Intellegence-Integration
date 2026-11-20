class_name Story
## Hand-written events (data/events.json) and ending resolution (data/endings.json).

static var _events: Array = []
static var _endings := {}


static func events() -> Array:
	if _events.is_empty():
		var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))
		_events = p if p is Array else []
	return _events


static func endings() -> Dictionary:
	if _endings.is_empty():
		var p: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/endings.json"))
		_endings = p if p is Dictionary else {}
	return _endings


static func repeatable(id: String) -> bool:
	return id in ["promise_broken", "first_reviews", "rent_panic"]


## First event whose trigger matches right now (max one per slot).
static func next_event() -> Dictionary:
	for e in events():
		var id: String = e.id
		if not repeatable(id) and GS.flag("ev_" + id):
			continue
		if id == "rent_panic" and GS.flag("ev_rent_%d" % GS.day):
			continue
		if _matches(e.get("trigger", {})):
			return e
	return {}


static func mark_fired(e: Dictionary) -> void:
	GS.set_flag("ev_" + str(e.id))
	match e.id:
		"promise_broken": GS.flags.erase("pending_broken_promise")
		"first_reviews": GS.flags.erase("just_released")
		"rent_panic": GS.set_flag("ev_rent_%d" % GS.day)


static func _matches(t: Dictionary) -> bool:
	if t.has("day") and GS.day != int(t.day):
		return false
	if t.has("days") and not (t.days as Array).any(func(d): return int(d) == GS.day):
		return false
	if t.has("min_day") and GS.day < int(t.min_day):
		return false
	if t.has("slot") and GS.slot != int(t.slot):
		return false
	if t.has("flag") and not GS.flag(t.flag):
		return false
	if t.has("flag_any") and not (t.flag_any as Array).any(func(f): return GS.flag(f)):
		return false
	if t.get("money_below_rent", false):
		var rent := GS.next_rent()
		if rent.is_empty() or GS.s.money >= int(rent.amount):
			return false
	for k in (t.get("stat", {}) as Dictionary).keys():
		var r: Array = t.stat[k]
		var v: int = GS.s.get(k, 0)
		if v < int(r[0]) or v > int(r[1]):
			return false
	return true


## Hard fail states that end the run immediately.
static func early_ending() -> String:
	if GS.s.stress >= 100:
		return "crunch_ghost"
	if GS.s.paranoia >= 100:
		return "paranoia"
	if GS.s.affection <= 0:
		return "read_receipt"
	return ""


static func final_ending() -> String:
	var s := GS.s
	var broken := GS.promises.filter(func(p): return p.status == "broken").size()
	var shipped := GS.released.size()
	var best_stars := 0.0
	for g in GS.released:
		best_stars = maxf(best_stars, float(g.stars))
	if GS.devlogs_found.size() >= 5 and broken == 0 and s.paranoia < 40 and shipped >= 1 and s.affection >= 70:
		return "cute_cute"
	if s.fans >= 600 and s.paranoia >= 60:
		return "persona"
	if GS.flag("sold_out") or (s.money >= 1500 and s.affection < 50):
		return "sold_out"
	if shipped >= 1 and best_stars >= 3.5 and s.affection >= 60 and s.stress < 70:
		return "indie_darling"
	if s.affection >= 65 and s.stress < 60:
		return "quiet_life"
	return "wip"


static func ending_kind(id: String) -> String:
	match id:
		"cute_cute", "indie_darling", "quiet_life": return "good"
		"paranoia", "persona": return "dark"
	return "bad"
