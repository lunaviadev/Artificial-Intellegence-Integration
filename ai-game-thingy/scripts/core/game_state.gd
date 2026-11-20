extends Node
## All run state: stats, time, flags, promises, released games, feeds, diary. Saved to user://.

signal stats_changed(deltas: Dictionary)
signal time_changed
signal feed_changed

const SLOTS := ["morning", "afternoon", "night"]
const HER := ["affection", "stress", "motivation", "paranoia"]
const SAVE_PATH := "user://save.json"
const RENT := {7: 350, 14: 350}

var player_name := "June"
var day := 1
var slot := 0
var s := {}
var flags := {}
var action_log: Array = []          # {day, slot, id}
var intent_uses := {}               # intent -> uses today
var promises: Array = []            # {text, kinds[], made_day, due_day, status}
var devlogs_found: Array = []
var released: Array = []            # {title, tagline, blurb, quality, stars, sales, day}
var reviews: Array = []             # {game, user, stars, text}
var chirps: Array = []              # {user, text, tone, day}
var diary: Array = []               # {day, text}
var ending_id := ""
var mood := "neutral"
var free_texts := 4


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset()


func reset() -> void:
	day = 1
	slot = 0
	s = {"affection": 55, "stress": 28, "motivation": 55, "paranoia": 12, "money": 260, "fans": 80,
		"hype": 0, "progress": 0, "polish": 0}
	flags = {}
	action_log = []
	intent_uses = {}
	promises = []
	devlogs_found = []
	released = []
	reviews = []
	chirps = []
	diary = []
	ending_id = ""
	mood = "neutral"
	free_texts = 4


func days_total() -> int:
	return int(Config.value("days", 14))


func slot_name() -> String:
	return SLOTS[slot]


func next_rent() -> Dictionary:
	for d in RENT.keys():
		if d >= day:
			return {"day": d, "amount": RENT[d]}
	return {}


## Apply deltas with clamping. Returns the deltas that actually happened.
func apply(deltas: Dictionary) -> Dictionary:
	var real := {}
	for k in deltas.keys():
		if not s.has(k):
			continue
		var before: int = s[k]
		var after: int = before + int(deltas[k])
		match k:
			"money": pass
			"fans": after = maxi(0, after)
			_: after = clampi(after, 0, 100)
		s[k] = after
		if after != before:
			real[k] = after - before
	if not real.is_empty():
		_update_mood()
		Config.set_corruption(float(s.paranoia) / 100.0)
		stats_changed.emit(real)
	return real


func flag(name: String) -> bool:
	return flags.get(name, false)


func set_flag(name: String, v: Variant = true) -> void:
	flags[name] = v


func did_today(id: String) -> bool:
	for a in action_log:
		if a.day == day and a.id == id:
			return true
	return false


func log_action(id: String) -> void:
	action_log.append({"day": day, "slot": slot, "id": id})


func today_actions() -> Array:
	return action_log.filter(func(a): return a.day == day).map(func(a): return a.id)


func advance_slot() -> bool:
	## Returns true when the day rolled over.
	slot += 1
	if slot >= SLOTS.size():
		slot = 0
		day += 1
		intent_uses = {}
		free_texts = 4
		time_changed.emit()
		return true
	time_changed.emit()
	return false


func add_chirp(user: String, text: String, tone: String) -> void:
	chirps.push_front({"user": user, "text": PixelFont.sanitize(text), "tone": tone, "day": day})
	if chirps.size() > 60:
		chirps.resize(60)
	feed_changed.emit()


## Mood -> sprite expression + the tone the LLM is asked to write in.
func _update_mood() -> void:
	var m := "neutral"
	if s.paranoia >= 70:
		m = "paranoid"
	elif s.stress >= 80:
		m = "crying"
	elif s.stress >= 60:
		m = "tired"
	elif s.affection <= 20:
		m = "angry"
	elif s.affection >= 75 and s.stress < 45:
		m = "love"
	elif s.motivation >= 70 and s.stress < 55:
		m = "happy"
	elif s.motivation <= 25:
		m = "sad"
	mood = m


func mood_group() -> String:
	match mood:
		"love", "happy": return "happy"
		"tired", "crying": return "stressed"
		"paranoid": return "paranoid"
		"sad", "angry": return "sad"
	return "neutral"


## Her state as feelings, for the LLM (never raw numbers).
func feelings() -> String:
	var f := []
	f.append(_band(s.affection, ["you feel distant from your girlfriend and hurt by her", "things with your girlfriend feel shaky", "you feel close to your girlfriend", "you are completely in love with your girlfriend and feel safe with her"]))
	f.append(_band(s.stress, ["you feel calm", "you're a bit tense", "you're very stressed and short-tempered", "you are overwhelmed, close to breaking down"]))
	f.append(_band(s.motivation, ["you have no energy to make anything and feel worthless", "your motivation is low", "you feel productive", "you're inspired and excited about your game"]))
	f.append(_band(s.paranoia, ["your thoughts are clear", "you feel a little insecure", "you're suspicious and anxious that people are talking about you and that your girlfriend might leave", "you're deeply paranoid: you think people are watching you, you misread things and suspect your girlfriend is lying"]))
	if s.money < 100:
		f.append("you're scared about money")
	var rent := next_rent()
	if not rent.is_empty() and rent.day - day <= 2 and s.money < rent.amount:
		f.append("rent is due very soon and you can't afford it")
	if s.progress >= 80:
		f.append("your game is almost finished")
	return "; ".join(f) + "."


static func _band(v: int, labels: Array) -> String:
	return labels[clampi(v / 26, 0, labels.size() - 1)]


func summary_line() -> String:
	return "day %d %s | aff %d str %d mot %d par %d | $%d fans %d hype %d | dev %d%% polish %d" % [
		day, slot_name(), s.affection, s.stress, s.motivation, s.paranoia, s.money, s.fans, s.hype, s.progress, s.polish]


# ------------------------------------------------------------------ save / load

func save() -> void:
	var d := {
		"player_name": player_name, "day": day, "slot": slot, "s": s, "flags": flags, "action_log": action_log,
		"promises": promises, "devlogs_found": devlogs_found, "released": released, "reviews": reviews,
		"chirps": chirps, "diary": diary, "memory": Mem.to_save(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_save() -> bool:
	if not has_save():
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (d is Dictionary):
		return false
	player_name = d.get("player_name", "June")
	day = int(d.get("day", 1))
	slot = int(d.get("slot", 0))
	s = d.get("s", s)
	for k in s.keys():
		s[k] = int(s[k])
	flags = d.get("flags", {})
	action_log = d.get("action_log", [])
	promises = d.get("promises", [])
	devlogs_found = d.get("devlogs_found", [])
	released = d.get("released", [])
	reviews = d.get("reviews", [])
	chirps = d.get("chirps", [])
	diary = d.get("diary", [])
	Mem.from_save(d.get("memory", {}))
	_update_mood()
	Config.set_corruption(float(s.paranoia) / 100.0)
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## Endings seen across runs (gallery).
func unlock_ending(id: String) -> Array:
	var path := "user://endings.json"
	var seen: Array = []
	if FileAccess.file_exists(path):
		var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if p is Array:
			seen = p
	if not seen.has(id):
		seen.append(id)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(seen))
	return seen
