class_name Schemas
## JSON schemas for Ollama structured outputs. Enums keep the model inside what the game supports.

const MOODS := ["neutral", "happy", "love", "sad", "crying", "angry", "tired", "working", "paranoid", "sleeping"]
const MEMORY_TYPES := ["fact_about_her_girlfriend", "promise", "her_feeling", "shared_moment", "inside_joke", "preference", "grudge"]
const TONES := ["love", "neutral", "hate", "weird"]


static func _str() -> Dictionary:
	return {"type": "string"}


static func _int() -> Dictionary:
	return {"type": "integer"}


static func _enum(values: Array) -> Dictionary:
	return {"type": "string", "enum": values}


static func _obj(props: Dictionary) -> Dictionary:
	return {"type": "object", "properties": props, "required": props.keys()}


static func _arr(items: Dictionary) -> Dictionary:
	return {"type": "array", "items": items}


static func memory_items() -> Dictionary:
	return _arr(_obj({"fact": _str(), "type": _enum(MEMORY_TYPES), "importance": _int()}))


const REACTS := ["none", "heart", "haha", "sad", "!!", "?"]


## One text turn from Ophia: a burst of 1-4 bubbles, an optional tapback on your message,
## her mood, how she read you, an optional real question, and what to remember.
static func text(intents: Array) -> Dictionary:
	return _obj({
		# Ollama emits keys alphabetically, so the private thought is named to come FIRST
		"a_thought": _str(),
		"messages": {"type": "array", "items": _str(), "minItems": 1, "maxItems": 4},
		"react": _enum(REACTS),
		"mood": _enum(MOODS),
		"player_intent": _enum(intents),
		"question": _str(),
		"remember": memory_items(),
	})


static func release() -> Dictionary:
	return _obj({
		"title": _str(), "tagline": _str(), "genre": _str(), "blurb": _str(),
		"reviews": _arr(_obj({"user": _str(), "stars": _int(), "text": _str()})),
		"chirps": _arr(_obj({"user": _str(), "text": _str(), "tone": _enum(TONES)})),
	})


static func day_summary() -> Dictionary:
	return _obj({
		"diary": _str(),
		"core_memory": _str(),
		"chirps": _arr(_obj({"user": _str(), "text": _str(), "tone": _enum(TONES)})),
	})


static func final_text() -> Dictionary:
	return _obj({"text": _str()})
