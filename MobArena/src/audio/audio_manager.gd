extends Node
## Small fixed pool of players with per-sound rate limiting, so hundreds of
## simultaneous hits never flood the mixer.

const NAMES := ["fire", "gate", "gate_bad", "hit", "pop", "tower_hit", "tower_down", "base_hit", "champion", "ult", "boss", "win", "lose", "click", "coin"]
const MIN_GAP := {"fire": 0.09, "gate": 0.07, "gate_bad": 0.1, "hit": 0.08, "pop": 0.06, "tower_hit": 0.09, "base_hit": 0.12}
const POOL := 10
const TRACKS := {"menu": "menu", "battle": "music", "boss": "music_boss"}

var sfx_on := true
var music_on := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _last := {}
var _next := 0
var _music: AudioStreamPlayer
## A second, brighter copy of the same bed. It is silent in the calm and swells
## with the crowd, so the fight grows louder without a second music asset.
var _layer: AudioStreamPlayer
var _intensity := 0.0
var _tracks := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		_streams[n] = load("res://assets/audio/%s.wav" % n)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -8.0
	add_child(_music)
	for track in TRACKS:
		var stream: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % TRACKS[track])
		stream.loop = true
		_tracks[track] = stream
	_layer = AudioStreamPlayer.new()
	_layer.volume_db = -60.0
	add_child(_layer)
	_music.stream = _tracks["menu"]
	_layer.stream = _tracks["menu"]

## Switches the orchestral theme: "menu", "battle" or "boss".
func music(track: String) -> void:
	if _music.stream == _tracks.get(track):
		return
	_music.stream = _tracks[track]
	_layer.stream = _tracks[track]
	if music_on:
		_music.play()
		if _intensity > 0.02:
			_layer.play()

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

## 0 = the calm bed alone, 1 = the bright layer at full voice. The layer runs
## the same loop an octave up at half volume, which is a real audible layer
## built from the one track the game ships.
func set_intensity(v: float) -> void:
	_intensity = clampf(v, 0.0, 1.0)
	if _layer == null:
		return
	_layer.pitch_scale = 1.5
	var target: float = -60.0 if _intensity < 0.05 else lerpf(-26.0, -9.0, _intensity)
	if not music_on:
		target = -60.0
	if absf(_layer.volume_db - target) > 0.4:
		_layer.volume_db = move_toward(_layer.volume_db, target, 6.0)
	if _intensity > 0.05 and music_on and not _layer.playing and _layer.stream:
		_layer.play()
	elif _intensity <= 0.02 and _layer.playing:
		_layer.stop()

func apply_settings(music: bool, sfx: bool) -> void:
	sfx_on = sfx
	music_on = music
	if music and not _music.playing and _music.stream:
		_music.play()
	elif not music:
		_music.stop()

func set_suspended(v: bool) -> void:
	_music.stream_paused = v
	if _layer:
		_layer.stream_paused = v
