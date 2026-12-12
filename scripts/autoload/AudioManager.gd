extends Node

var sfx: AudioStreamPlayer
var sfx2: AudioStreamPlayer
var music: AudioStreamPlayer
var click_stream: AudioStreamWAV
var hit_stream: AudioStreamWAV
var win_stream: AudioStreamWAV
var lose_stream: AudioStreamWAV
var skill_stream: AudioStreamWAV
var _ready_ok := false


func ensure() -> void:
	if _ready_ok:
		return
	sfx = AudioStreamPlayer.new()
	sfx.bus = "Master"
	add_child(sfx)
	sfx.max_polyphony = 8
	sfx2 = AudioStreamPlayer.new()
	sfx2.bus = "Master"
	add_child(sfx2)
	sfx2.max_polyphony = 4
	music = AudioStreamPlayer.new()
	music.bus = "Master"
	music.volume_db = -18
	add_child(music)
	click_stream = _tone(880, 70)
	hit_stream = _tone(180, 90)
	win_stream = _tone(523, 220)
	lose_stream = _tone(110, 280)
	skill_stream = _tone(698, 160)
	music.stream = _drone()
	_ready_ok = true
	apply_music()


func apply_music() -> void:
	if not _ready_ok:
		ensure()
	if bool(GameState.settings.get("music", true)):
		if not music.playing:
			music.play()
	else:
		music.stop()


func _drone() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 4
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		# 165Hz completes exactly 660 cycles in 4s → seamless loop (164.8 clicked).
		var s := int((sin(t * 110.0 * TAU) * 0.35 + sin(t * 165.0 * TAU) * 0.22) * 4000.0)
		data[i * 2] = s & 255
		data[i * 2 + 1] = (s >> 8) & 255
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = n
	stream.data = data
	return stream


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


func play_skill() -> void:
	if not bool(GameState.settings.get("sfx", true)):
		return
	ensure()
	sfx2.stream = skill_stream
	sfx2.play()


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
