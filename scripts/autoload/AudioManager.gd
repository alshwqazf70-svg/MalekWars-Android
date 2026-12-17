extends Node

var sfx: AudioStreamPlayer
var sfx2: AudioStreamPlayer
var music: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor := 0
var click_stream: AudioStreamWAV
var hit_stream: AudioStreamWAV
var win_stream: AudioStreamWAV
var lose_stream: AudioStreamWAV
var skill_stream: AudioStreamWAV
var chop_stream: AudioStreamWAV
var mine_stream: AudioStreamWAV
var gather_stream: AudioStreamWAV
var _ready_ok := false


func ensure() -> void:
	if _ready_ok:
		return
	_sfx_players.clear()
	sfx = AudioStreamPlayer.new()
	sfx.bus = "Master"
	sfx.max_polyphony = 1
	add_child(sfx)
	_sfx_players.append(sfx)
	sfx2 = AudioStreamPlayer.new()
	sfx2.bus = "Master"
	sfx2.max_polyphony = 1
	add_child(sfx2)
	_sfx_players.append(sfx2)
	for i in range(6):
		var channel := AudioStreamPlayer.new()
		channel.bus = "Master"
		channel.max_polyphony = 1
		add_child(channel)
		_sfx_players.append(channel)
	music = AudioStreamPlayer.new()
	music.bus = "Master"
	music.volume_db = -18
	add_child(music)
	click_stream = _tone(880, 70)
	hit_stream = _tone(180, 90)
	win_stream = _tone(523, 220)
	lose_stream = _tone(110, 280)
	skill_stream = _tone(698, 160)
	# Gathered effects: a short woody knock, a dull stone strike and a bright
	# collection chime. Procedural like every other cue in this build, so no
	# audio asset can go missing on the device.
	chop_stream = _tone(320, 80)
	mine_stream = _tone(140, 110)
	gather_stream = _tone(1046, 130)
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


func _play_sfx(stream: AudioStream) -> void:
	ensure()
	if stream == null or _sfx_players.is_empty():
		return
	var channel: AudioStreamPlayer = null
	for player in _sfx_players:
		if is_instance_valid(player) and not player.playing:
			channel = player
			break
	if channel == null:
		# Saturation is rare; steal one rotating channel rather than resetting
		# every active sound whenever a new effect arrives.
		_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
		channel = _sfx_players[_sfx_cursor]
		channel.stop()
	channel.stream = stream
	var amount := clampf(float(GameState.settings.get("sfx_volume", 75.0)) / 100.0, 0.0, 1.0)
	channel.volume_db = linear_to_db(maxf(amount, 0.001))
	channel.play()


func play_click() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(click_stream)


func play_hit() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(hit_stream)


func play_win() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(win_stream)


func play_lose() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(lose_stream)


func play_skill() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(skill_stream)


func play_chop() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(chop_stream)


func play_mine() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(mine_stream)


func play_gather() -> void:
	if bool(GameState.settings.get("sfx", true)):
		_play_sfx(gather_stream)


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
