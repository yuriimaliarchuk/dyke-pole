extends Node
## Музика й звуки. Музика грає по черзі з кількох треків, звуки — з невеликого пулу плеєрів.
## Налаштування (музика/звуки увімк.) зберігаються окремо від сейву гри.

const MUSIC := ["music_khutir", "music_duma"]
const SFX := ["click", "collect", "coin", "build", "built", "event", "wedding", "sad", "shot", "clash", "battle", "cannon"]
const MUSIC_DB := -9.0
const SFX_DB := {"click": -14.0, "collect": -6.0, "coin": -8.0, "build": -6.0, "built": -4.0,
	"event": -4.0, "wedding": -4.0, "sad": -4.0, "shot": -10.0, "clash": -14.0, "battle": -4.0, "cannon": -3.0}
const SETTINGS := "user://settings.cfg"

var music_on := true
var sfx_on := true

var _music: AudioStreamPlayer
var _track := 0
var _streams := {}
var _pool: Array = []
var _last_play := {}


func _ready() -> void:
	_load_settings()
	for s in SFX:
		_streams[s] = load("res://assets/audio/%s.ogg" % s)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	add_child(_music)
	_music.finished.connect(_next_track)
	G.sfx.connect(play)
	if music_on:
		_start_music()


func _start_music() -> void:
	var st: AudioStream = load("res://assets/audio/%s.ogg" % MUSIC[_track % MUSIC.size()])
	_music.stream = st
	_music.play()


func _next_track() -> void:
	_track += 1
	if music_on:
		_start_music()


func play(name: String) -> void:
	if not sfx_on or not _streams.has(name):
		return
	# той самий звук не частіше ніж раз на 60 мс (щоб пачка подій не гриміла)
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(name, -1000)) < 60:
		return
	_last_play[name] = now
	for p in _pool:
		var pl: AudioStreamPlayer = p
		if not pl.playing:
			pl.stream = _streams[name]
			pl.volume_db = SFX_DB.get(name, -6.0)
			pl.pitch_scale = randf_range(0.97, 1.03) if name in ["click", "collect", "coin", "build"] else (randf_range(0.8, 1.2) if name in ["shot", "clash"] else 1.0)
			pl.play()
			return


func set_music(on: bool) -> void:
	music_on = on
	if on:
		_start_music()
	else:
		_music.stop()
	_save_settings()


func set_sfx(on: bool) -> void:
	sfx_on = on
	_save_settings()


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		music_on = cf.get_value("audio", "music", true)
		sfx_on = cf.get_value("audio", "sfx", true)


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "music", music_on)
	cf.set_value("audio", "sfx", sfx_on)
	cf.save(SETTINGS)
