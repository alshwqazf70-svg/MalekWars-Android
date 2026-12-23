extends Node
## Small fixed pool of players with per-sound rate limiting, so hundreds of
## simultaneous hits never flood the mixer.

const NAMES := ["fire", "gate", "gate_bad", "hit", "pop", "tower_hit", "tower_down", "base_hit", "champion", "ult", "boss", "win", "lose", "click", "coin"]
const MIN_GAP := {"fire": 0.09, "gate": 0.07, "gate_bad": 0.1, "hit": 0.08, "pop": 0.06, "tower_hit": 0.09, "base_hit": 0.12}
const POOL := 10

var sfx_on := true
var music_on := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _last := {}
var _next := 0
var _music: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		_streams[n] = load("res://assets/audio/%s.wav" % n)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -9.0
	var stream: AudioStreamWAV = load("res://assets/audio/music.wav")
	if stream:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		_music.stream = stream
	add_child(_music)

func play(n: String, pitch: float = 1.0) -> void:
	if not sfx_on or _streams.get(n) == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(n, -10.0)) < float(MIN_GAP.get(n, 0.0)):
		return
	_last[n] = now
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[n]
	p.pitch_scale = pitch
	p.play()

func apply_settings(music: bool, sfx: bool) -> void:
	sfx_on = sfx
	music_on = music
	if music and not _music.playing and _music.stream:
		_music.play()
	elif not music:
		_music.stop()

func set_suspended(v: bool) -> void:
	_music.stream_paused = v
