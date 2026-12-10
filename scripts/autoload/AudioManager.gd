extends Node

var sfx: AudioStreamPlayer
var music: AudioStreamPlayer
var click_stream: AudioStreamWAV
var hit_stream: AudioStreamWAV
var win_stream: AudioStreamWAV
var lose_stream: AudioStreamWAV
var _ready_ok := false


func ensure() -> void:
	if _ready_ok:
		return
	sfx = AudioStreamPlayer.new()
	sfx.bus = "Master"
	add_child(sfx)
	music = AudioStreamPlayer.new()
	music.bus = "Master"
	music.volume_db = -18
	add_child(music)
	click_stream = _tone(880, 70)
	hit_stream = _tone(180, 90)
	win_stream = _tone(523, 220)
	lose_stream = _tone(110, 280)
	_ready_ok = true


func play_click() -> void:
	if not bool(GameState.settings.get("sfx", true)):
		return
	sfx.stream = click_stream
	sfx.play()


func play_hit() -> void:
	if not bool(GameState.settings.get("sfx", true)):
		return
	sfx.stream = hit_stream
	sfx.play()


func play_win() -> void:
	if not bool(GameState.settings.get("sfx", true)):
		return
	sfx.stream = win_stream
	sfx.play()


func play_lose() -> void:
	if not bool(GameState.settings.get("sfx", true)):
		return
	sfx.stream = lose_stream
	sfx.play()


func _tone(freq: float, ms: int) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * ms / 1000.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var env := 1.0 - float(i) / float(n)
		var s := int(sin(t * freq * TAU) * 9000.0 * env)
		data[i * 2] = s & 255
		data[i * 2 + 1] = (s >> 8) & 255
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
