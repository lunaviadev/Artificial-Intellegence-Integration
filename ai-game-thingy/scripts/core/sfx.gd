extends Node
## Tiny procedural UI sounds (square/noise blips generated into AudioStreamWAV).

var volume_db := -14.0
var _streams := {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_streams["click"] = _tone([880.0], 0.03, 0.5)
	_streams["ping"] = _tone([1320.0, 1760.0], 0.07, 0.4)
	_streams["send"] = _tone([660.0, 990.0], 0.05, 0.4)
	_streams["type"] = _tone([1500.0], 0.012, 0.25)
	_streams["good"] = _tone([660.0, 880.0, 1320.0], 0.07, 0.4)
	_streams["bad"] = _tone([330.0, 220.0], 0.12, 0.45)
	_streams["glitch"] = _noise(0.18)
	_streams["day"] = _tone([440.0, 554.0, 659.0, 880.0], 0.09, 0.35)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func play(name: String) -> void:
	if not _streams.has(name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[name]
			p.volume_db = volume_db
			p.play()
			return


func _tone(freqs: Array, step: float, duty: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	for f in freqs:
		var n := int(rate * step)
		for i in n:
			var phase := fmod(i * float(f) / rate, 1.0)
			var env := 1.0 - float(i) / n
			var v := (1.0 if phase < duty else -1.0) * env * 0.35
			data.append(int(clampf(v, -1, 1) * 127.0) & 0xff)
	return _wav(data, rate)


func _noise(len_s: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var n := int(rate * len_s)
	var hold := 0.0
	for i in n:
		if i % 6 == 0:
			hold = randf_range(-1, 1)
		data.append(int(hold * 0.3 * (1.0 - float(i) / n) * 127.0) & 0xff)
	return _wav(data, rate)


func _wav(data: PackedByteArray, rate: int) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
