extends Node
# Every sound in the game, synthesised in code when the game starts. There are no audio files.
#
# Use:
#     const GameAudio = preload("res://scripts/audio.gd")
#     var audio: Node = GameAudio.new()
#     add_child(audio)
#     audio.setup()
#     audio.play("chime")          # BING BONG
#     audio.set_scene("port")      # or "sea", or "none"
#
# The short effects exist as soon as setup() returns. The longer ones (gong, horn, fanfare,
# harbour and sea loops, music) are made on a background thread and switch themselves on when
# they are ready, a few seconds later.
#
# Nothing here touches the global random number generator: the simulation's seeded output must
# not depend on what the player happened to hear.

signal generated  # every sound, loops and music included, is ready

const RATE := 32000
const BUS := {"master": "Master", "music": "Music", "sfx": "SFX", "ambience": "Ambience"}
const DEFAULT_VOLUME := {"master": 0.8, "music": 0.45, "sfx": 0.8, "ambience": 0.5}
const SECTION := "audio"

# The effects play() knows about.
const SOUNDS: Array[String] = ["chime", "build", "paint", "bulldoze", "error", "click", "money", "spend",
	"complaint", "happy", "gong", "horn", "lift", "fanfare", "sad", "splash",
	"clunk", "ratchet", "sneeze", "cure", "sing", "whistle", "ting", "thunder", "charter", "charter_won", "spa", "dinner", "fireworks"]

# Shortest time, in seconds, between two plays of the same effect.
const MIN_GAP := {"chime": 1.5, "complaint": 1.2, "build": 0.06, "paint": 0.04, "click": 0.03, "bulldoze": 0.1,
	"error": 0.25, "money": 0.12, "spend": 0.1, "happy": 0.4, "gong": 2.0, "horn": 2.0, "lift": 0.3,
	"fanfare": 1.5, "sad": 1.5, "splash": 0.3, "gull": 0.5, "clank": 0.5,
	# The newer systems speak up rarely: a bad cruise must not be a racket.
	"clunk": 4.0, "ratchet": 4.0, "sneeze": 20.0, "cure": 6.0, "sing": 12.0, "whistle": 8.0, "ting": 3.0, "thunder": 25.0,
	"charter": 5.0, "charter_won": 5.0, "spa": 10.0, "dinner": 20.0, "fireworks": 2.5}

# How loud each effect plays against the others (the streams themselves are all near full scale).
const LEVEL := {"chime": 0.8, "build": 0.7, "paint": 0.3, "bulldoze": 0.65, "error": 0.42, "click": 0.22,
	"money": 0.6, "spend": 0.45, "complaint": 0.6, "happy": 0.55, "gong": 1.0, "horn": 1.0, "lift": 0.45,
	"fanfare": 0.75, "sad": 0.5, "splash": 0.6, "gull": 0.5, "clank": 0.5,
	"clunk": 0.7, "ratchet": 0.5, "sneeze": 0.55, "cure": 0.45, "sing": 0.5, "whistle": 0.36, "ting": 0.42, "thunder": 0.7,
	"charter": 0.5, "charter_won": 0.55, "spa": 0.4, "dinner": 0.5, "fireworks": 0.55}

# How far the pitch may wander each time, so repeats do not sound stamped out.
const WANDER := {"complaint": 0.1, "build": 0.04, "paint": 0.06, "money": 0.03, "spend": 0.04, "bulldoze": 0.06,
	"splash": 0.08, "gull": 0.1, "clank": 0.08, "clunk": 0.06, "ratchet": 0.04, "sneeze": 0.08, "sing": 0.07, "whistle": 0.03,
	"ting": 0.02, "thunder": 0.05, "fireworks": 0.06}

const MADE_AT_ONCE: Array[String] = ["click", "paint", "build", "error", "spend", "lift", "money", "chime"]
const MADE_LATER: Array[String] = ["happy", "complaint1", "complaint2", "complaint3", "bulldoze", "splash", "fanfare",
	"sad", "gong", "horn", "gull1", "gull2", "gull3", "clank",
	"clunk", "ratchet", "sneeze", "cure", "sing1", "sing2", "whistle", "ting", "thunder", "charter", "charter_won", "spa", "dinner", "fireworks",
	"amb_port", "music_port", "amb_sea", "music_sea"]

const CROSSFADE := 1.5
const POOL := 10

# Set these before setup() if you need to (the tests do).
var settings_path := "user://settings.cfg"
var clock_override := -1.0  # seconds; when 0 or more it replaces the real clock for rate limiting

# For tests and curiosity.
var played := {}  # effect name -> how many times it really started
var setup_msec := 0
var background_msec := 0

var _ready_done := false
var _all_made := false
var _sfx := {}  # name -> Array of AudioStreamWAV variants
var _loops := {}  # "amb_port", "amb_sea", "music_port", "music_sea" -> AudioStreamWAV
var _last := {}  # name -> time last played
var _waiting := {}  # name -> [time asked, volume], for effects asked for before they exist
var _pool: Array[AudioStreamPlayer] = []
var _pool_next := 0
var _amb_shots: Array[AudioStreamPlayer] = []
var _amb: Array = []  # two Faders
var _mus: Array = []  # two Faders
var _scene := "none"
var _music_on := true
var _muted := false
var _volume := {}
var _rng := RandomNumberGenerator.new()
var _thread: Thread = null
var _worker: Synth = null
var _tick := 0
var _gull_in := 4.0
var _clank_in := 11.0
var _audible := true  # false under --headless: the dummy driver leaks whatever is still playing at exit


class Fader:
	var player: AudioStreamPlayer
	var gain := 0.0
	var target := 0.0
	var wait := 0.0


# ================================================================== public

func setup() -> void:
	if _ready_done:
		return
	_ready_done = true
	var t0 := Time.get_ticks_msec()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_audible = AudioServer.get_driver_name() != "Dummy"
	_make_buses()
	_load_settings()
	for i in POOL:
		_pool.append(_new_player("SFX"))
	for i in 2:
		_amb_shots.append(_new_player("Ambience"))
	for i in 2:
		_amb.append(_new_fader("Ambience"))
		_mus.append(_new_fader("Music"))
	var quick := Synth.new(4321)
	for job in MADE_AT_ONCE:
		_deliver(job, quick.make(job))
	_tick = Time.get_ticks_msec()
	_worker = Synth.new(8765)
	_thread = Thread.new()
	_thread.start(_work.bind(self, _worker))
	setup_msec = Time.get_ticks_msec() - t0


# One-shot effect. Unknown names are ignored. Each name has its own shortest gap, so calling
# this in a loop is safe.
func play(sound: String, volume := 1.0) -> void:
	if not MIN_GAP.has(sound):
		return
	var now := _now()
	if not _sfx.has(sound):
		if not _all_made:
			_waiting[sound] = [now, volume]
		return
	var gap: float = MIN_GAP[sound]
	if _last.has(sound):
		var before: float = _last[sound]
		if now - before < gap and now >= before:
			return
	_last[sound] = now
	_start(_free_player(), sound, volume)
	played[sound] = int(played.get(sound, 0)) + 1


# "port", "sea" or "none". Crossfades the background, and picks the lazier or livelier tune.
# With "none" the background stops and the port tune carries on (see set_music_enabled).
func set_scene(scene: String) -> void:
	if scene != "port" and scene != "sea":
		scene = "none"
	if scene == _scene:
		return
	_scene = scene
	_gull_in = _rng.randf_range(2.0, 7.0)
	_clank_in = _rng.randf_range(8.0, 20.0)
	_apply_scene()


func get_scene() -> String:
	return _scene


func set_music_enabled(on: bool) -> void:
	if on == _music_on:
		return
	_music_on = on
	_save_settings()
	_apply_scene()


func is_music_enabled() -> bool:
	return _music_on


# bus is "master", "music", "sfx" or "ambience"; v runs from 0 (silent) to 1.
func set_volume(bus: String, v: float) -> void:
	bus = bus.to_lower()
	if not BUS.has(bus):
		return
	_volume[bus] = clampf(v, 0.0, 1.0)
	_apply_volume(bus)
	_save_settings()


func get_volume(bus: String) -> float:
	var v: float = _volume.get(bus.to_lower(), 0.0)
	return v


func set_muted(m: bool) -> void:
	_muted = m
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), m)
	_save_settings()


func is_muted() -> bool:
	return _muted


# True once the background thread has delivered everything.
func is_generated() -> bool:
	return _all_made


# The stream behind a name: an effect ("chime", "complaint2", "gull1") or a loop ("amb_port",
# "amb_sea", "music_port", "music_sea"). Null if there is no such thing yet.
func get_stream(sound: String) -> AudioStreamWAV:
	if _loops.has(sound):
		var s: AudioStreamWAV = _loops[sound]
		return s
	var base := sound
	var index := 0
	if not _sfx.has(base) and sound.length() > 1 and sound.right(1).is_valid_int():
		base = sound.left(sound.length() - 1)
		index = int(sound.right(1)) - 1
	if not _sfx.has(base):
		return null
	var variants: Array = _sfx[base]
	if index < 0 or index >= variants.size():
		return null
	var out: AudioStreamWAV = variants[index]
	return out


# Every stream name get_stream() answers to once generation has finished.
func stream_names() -> Array[String]:
	var out: Array[String] = []
	out.append_array(MADE_AT_ONCE)
	out.append_array(MADE_LATER)
	return out


# A Mute box and four sliders, about 300 px wide, wired up and showing the current settings.
func make_controls() -> Control:
	var box := VBoxContainer.new()
	box.name = "AudioControls"
	box.custom_minimum_size = Vector2(300, 0)
	var mute := CheckBox.new()
	mute.name = "Mute"
	mute.text = "Mute"
	mute.button_pressed = _muted
	mute.toggled.connect(set_muted)
	box.add_child(mute)
	var rows := [["master", "Everything"], ["music", "Music"], ["sfx", "Effects"], ["ambience", "Sea & harbour"]]
	for row in rows:
		var key: String = row[0]
		var title: String = row[1]
		var line := HBoxContainer.new()
		line.name = "Row_" + key
		var label := Label.new()
		label.text = title
		label.custom_minimum_size = Vector2(118, 0)
		line.add_child(label)
		var slider := HSlider.new()
		slider.name = "Slider_" + key
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = get_volume(key)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.tooltip_text = title + " volume"
		slider.value_changed.connect(_on_slider.bind(key))
		slider.drag_ended.connect(_on_slider_let_go.bind(key))
		line.add_child(slider)
		box.add_child(line)
	return box


# ================================================================== housekeeping

func _process(_delta: float) -> void:
	if not _ready_done:
		return
	# Real time, so the fades take the same 1.5 s whatever speed the game is running at.
	var now := Time.get_ticks_msec()
	var dt := clampf(float(now - _tick) / 1000.0, 0.0, 0.1)
	_tick = now
	for f: Fader in _amb:
		_fade(f, dt)
	for f: Fader in _mus:
		_fade(f, dt)
	if _scene == "port":
		_gull_in -= dt
		if _gull_in <= 0.0:
			_gull_in = _rng.randf_range(5.0, 16.0)
			_ambient_shot("gull", _rng.randf_range(0.3, 1.0))
		_clank_in -= dt
		if _clank_in <= 0.0:
			_clank_in = _rng.randf_range(14.0, 40.0)
			_ambient_shot("clank", _rng.randf_range(0.4, 1.0))


func _exit_tree() -> void:
	_stop_thread()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop_thread()


func _stop_thread() -> void:
	if _thread == null:
		return
	if _worker != null:
		_worker.abort = true
	if _thread.is_started():
		_thread.wait_to_finish()
	_thread = null


func _now() -> float:
	if clock_override >= 0.0:
		return clock_override
	return float(Time.get_ticks_msec()) / 1000.0


func _make_buses() -> void:
	for bus_name: String in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var at := AudioServer.bus_count - 1
			AudioServer.set_bus_name(at, bus_name)
			AudioServer.set_bus_send(at, "Master")


func _new_player(bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	add_child(p)
	return p


func _new_fader(bus_name: String) -> Fader:
	var f := Fader.new()
	f.player = _new_player(bus_name)
	f.player.volume_db = -80.0
	return f


func _free_player() -> AudioStreamPlayer:
	for p in _pool:
		if not p.playing:
			return p
	_pool_next = (_pool_next + 1) % _pool.size()
	return _pool[_pool_next]


func _start(p: AudioStreamPlayer, sound: String, volume: float) -> void:
	var variants: Array = _sfx[sound]
	var stream: AudioStreamWAV = variants[_rng.randi() % variants.size()]
	var level: float = LEVEL.get(sound, 0.6)
	var wander: float = WANDER.get(sound, 0.0)
	p.stream = stream
	p.volume_db = _to_db(clampf(volume, 0.0, 2.0) * level)
	p.pitch_scale = 1.0 + _rng.randf_range(-wander, wander)
	if _audible and is_inside_tree():
		p.play()


func _ambient_shot(sound: String, volume: float) -> void:
	if not _sfx.has(sound):
		return
	for p in _amb_shots:
		if not p.playing:
			_start(p, sound, volume)
			return


static func _to_db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(linear)


func _apply_volume(bus: String) -> void:
	var at := AudioServer.get_bus_index(str(BUS[bus]))
	if at == -1:
		return
	# Squared, so the slider feels even: half way along is about a quarter of the power.
	var v: float = _volume[bus]
	AudioServer.set_bus_volume_db(at, _to_db(v * v))


func _on_slider(v: float, key: String) -> void:
	set_volume(key, v)


func _on_slider_let_go(_changed: bool, key: String) -> void:
	# Something to judge the new level by.
	if key == "sfx" or key == "master":
		play("lift")
	elif key == "ambience":
		_ambient_shot("gull", 0.8)


# ------------------------------------------------------------------ settings

func _load_settings() -> void:
	for key: String in DEFAULT_VOLUME:
		_volume[key] = DEFAULT_VOLUME[key]
	_muted = false
	_music_on = true
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		for key: String in DEFAULT_VOLUME:
			var v = cfg.get_value(SECTION, key, _volume[key])
			if v is float or v is int:
				_volume[key] = clampf(float(v), 0.0, 1.0)
		_muted = bool(cfg.get_value(SECTION, "muted", false))
		_music_on = bool(cfg.get_value(SECTION, "music_on", true))
	for key: String in DEFAULT_VOLUME:
		_apply_volume(key)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), _muted)


func _save_settings() -> void:
	# Read the file again first: other parts of the game may keep their own sections in it.
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	for key: String in DEFAULT_VOLUME:
		cfg.set_value(SECTION, key, _volume.get(key, DEFAULT_VOLUME[key]))
	cfg.set_value(SECTION, "muted", _muted)
	cfg.set_value(SECTION, "music_on", _music_on)
	cfg.save(settings_path)


# ------------------------------------------------------------------ background and music

func _fade(f: Fader, dt: float) -> void:
	if f.gain == f.target and (f.gain > 0.0 or not f.player.playing):
		return
	if f.wait > 0.0 and f.target > f.gain:
		f.wait -= dt
		return
	f.gain = move_toward(f.gain, f.target, dt / CROSSFADE)
	f.player.volume_db = _to_db(sin(f.gain * PI * 0.5))
	if f.gain <= 0.0 and f.target <= 0.0 and f.player.playing:
		f.player.stop()


func _apply_scene() -> void:
	if not _ready_done:
		return
	_switch(_amb, "" if _scene == "none" else "amb_" + _scene, 0.0)
	var tune := ""
	if _music_on:
		tune = "music_sea" if _scene == "sea" else "music_port"
	# The two tunes differ in tempo, so let the old one get mostly out of the way first.
	_switch(_mus, tune, 0.9)


func _switch(pair: Array, key: String, wait: float) -> void:
	var want: AudioStreamWAV = null
	if key != "" and _loops.has(key):
		want = _loops[key]
	var chosen: Fader = null
	for f: Fader in pair:
		if want != null and f.player.stream == want and f.player.playing:
			chosen = f
	var anything_playing := false
	for f: Fader in pair:
		if f != chosen:
			if f.target > 0.0 or f.gain > 0.0:
				anything_playing = true
			f.target = 0.0
	if want == null:
		return
	if chosen == null:
		for f: Fader in pair:
			if chosen == null or f.gain < chosen.gain:
				chosen = f
		chosen.player.stop()
		chosen.player.stream = want
		chosen.gain = 0.0
		chosen.player.volume_db = -80.0
		chosen.wait = wait if anything_playing else 0.0
		if _audible and is_inside_tree():
			chosen.player.play()
	chosen.target = 1.0


# ------------------------------------------------------------------ generation

static func _work(me: Node, syn: Synth) -> void:
	var t0 := Time.get_ticks_msec()
	for job in MADE_LATER:
		if syn.abort:
			return
		var made: Dictionary = syn.make(job)
		if syn.abort:
			return
		me.call_deferred("_deliver", job, made)
	me.call_deferred("_finished", Time.get_ticks_msec() - t0)


func _deliver(job: String, made: Dictionary) -> void:
	var data: PackedByteArray = made["data"]
	if data.is_empty():
		return
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = bool(made["stereo"])
	stream.data = data
	if bool(made["loop"]):
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = data.size() / (4 if stream.stereo else 2)
		_loops[job] = stream
		_apply_scene()
		return
	var base := job
	if job.right(1).is_valid_int():
		base = job.left(job.length() - 1)
	if not _sfx.has(base):
		_sfx[base] = []
	var variants: Array = _sfx[base]
	variants.append(stream)
	if _waiting.has(base):
		var asked: Array = _waiting[base]
		_waiting.erase(base)
		var when: float = asked[0]
		var volume: float = asked[1]
		if _now() - when < 3.0:
			play(base, volume)


func _finished(msec: int) -> void:
	background_msec = msec
	_all_made = true
	_waiting.clear()
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null
	generated.emit()


# ================================================================== the synthesiser
# Plain arithmetic on arrays of samples. One of these runs on the main thread for the quick
# effects and another on the background thread; they share nothing.

class Synth:
	const SR := 32000
	const MARIMBA := 1
	const PAN := 2
	const BASS := 3
	const PLUCK := 4
	const SHAKER := 5
	const BLOCK := 6

	# The tune: sixteen bars of eight quavers. Each bar is pairs of (quaver, MIDI note).
	const MELODY := [
		[0, 76, 2, 79, 3, 81, 5, 79, 6, 76],
		[0, 79, 3, 76, 5, 72, 6, 74],
		[0, 77, 2, 81, 3, 84, 5, 81, 6, 77],
		[0, 79, 3, 83, 5, 81, 6, 79, 7, 74],
		[0, 76, 2, 79, 3, 84, 5, 83, 6, 79],
		[0, 81, 3, 76, 5, 72, 6, 76],
		[0, 77, 2, 74, 3, 77, 4, 79, 6, 83, 7, 81],
		[0, 84, 3, 79, 6, 76],
		[1, 81, 2, 84, 3, 81, 5, 77, 6, 81],
		[0, 84, 3, 81, 5, 77, 6, 79, 7, 81],
		[1, 79, 2, 84, 3, 79, 5, 76, 6, 79],
		[0, 76, 3, 74, 4, 76, 6, 79],
		[0, 77, 2, 81, 3, 86, 5, 84, 6, 81],
		[0, 83, 2, 79, 3, 74, 5, 79, 6, 83],
		[0, 84, 2, 79, 3, 76, 5, 79, 6, 84],
		[0, 86, 3, 83, 5, 79, 6, 74, 7, 79],
	]
	# Two chords a bar (first half, second half).
	const HARMONY := [["C", "C"], ["C", "C"], ["F", "F"], ["G", "G"], ["C", "C"], ["Am", "Am"], ["Dm", "G"], ["C", "C"],
		["F", "F"], ["F", "F"], ["C", "C"], ["C", "C"], ["Dm", "Dm"], ["G", "G"], ["C", "C"], ["G", "G"]]
	# Bass note, then the three notes of the strum.
	const CHORDS := {"C": [48, 64, 67, 72], "F": [41, 65, 69, 72], "G": [43, 62, 67, 71], "Am": [45, 64, 69, 72], "Dm": [50, 62, 65, 69]}

	# The effects added after the first set each start from a number of their own, so making
	# them changes nothing about the sounds that were already there.
	const OWN_SEED := {"clunk": 1101, "ratchet": 1202, "sneeze": 1303, "cure": 1404, "sing1": 1505, "sing2": 1606,
		"whistle": 1707, "ting": 1808, "thunder": 1909, "charter": 2010, "charter_won": 2111, "spa": 2212, "dinner": 2313, "fireworks": 2414}

	var s := 1
	var abort := false
	var cache := {}

	func _init(seed_value: int) -> void:
		s = seed_value

	func make(job: String) -> Dictionary:
		var data := PackedByteArray()
		var stereo := false
		var loop := false
		var kept := s
		if OWN_SEED.has(job):
			s = int(OWN_SEED[job])
		match job:
			"click": data = click()
			"paint": data = paint()
			"build": data = build()
			"error": data = error()
			"spend": data = spend()
			"lift": data = lift()
			"money": data = money()
			"chime": data = chime()
			"happy": data = happy()
			"complaint1": data = complaint(1)
			"complaint2": data = complaint(2)
			"complaint3": data = complaint(3)
			"bulldoze": data = bulldoze()
			"splash": data = splash()
			"fanfare": data = fanfare()
			"sad": data = sad()
			"gong": data = gong()
			"horn": data = horn()
			"gull1": data = gull(1)
			"gull2": data = gull(2)
			"gull3": data = gull(3)
			"clank": data = clank()
			"clunk": data = clunk()
			"ratchet": data = ratchet()
			"sneeze": data = sneeze()
			"cure": data = cure()
			"sing1": data = sing(1)
			"sing2": data = sing(2)
			"whistle": data = whistle()
			"ting": data = ting()
			"thunder": data = thunder()
			"charter": data = charter()
			"charter_won": data = charter_won()
			"spa": data = spa()
			"dinner": data = dinner()
			"fireworks": data = fireworks()
			"amb_port":
				data = amb_port()
				stereo = true
				loop = true
			"amb_sea":
				data = amb_sea()
				stereo = true
				loop = true
			"music_port":
				data = music(false)
				loop = true
			"music_sea":
				data = music(true)
				loop = true
		if OWN_SEED.has(job):
			s = kept
		return {"data": data, "stereo": stereo, "loop": loop}

	# -------------------------------------------------------------- building blocks

	func noise() -> float:
		s = (s * 1103515245 + 12345) & 0x7fffffff
		return float(s) / 1073741824.0 - 1.0

	func unit() -> float:
		return noise() * 0.5 + 0.5

	func buf(seconds: float) -> PackedFloat32Array:
		var b := PackedFloat32Array()
		b.resize(int(seconds * SR))
		b.fill(0.0)
		return b

	static func pole(hz: float) -> float:
		return 1.0 - exp(-TAU * hz / SR)

	# A sine that starts at once and dies away: the atom of every bell, bar and coin here.
	func ping(b: PackedFloat32Array, at: float, f: float, amp: float, tau: float, attack := 0.002) -> void:
		if f > 14500.0:
			return
		var i0 := int(at * SR)
		var n := mini(int(tau * 7.0 * SR), b.size() - i0)
		if n <= 0:
			return
		var w := TAU * f / SR
		var k := exp(-1.0 / (tau * SR))
		var an := maxi(1, int(attack * SR))
		var e := amp
		for i in n:
			var g := e
			if i < an:
				g *= float(i) / an
			b[i0 + i] += g * sin(w * i)
			e *= k

	# A sine whose pitch drops quickly to rest: thumps, thunks and drawers.
	func thump(b: PackedFloat32Array, at: float, f0: float, f1: float, drop: float, amp: float, tau: float) -> void:
		var i0 := int(at * SR)
		var n := mini(int(tau * 7.0 * SR), b.size() - i0)
		if n <= 0:
			return
		var k := exp(-1.0 / (tau * SR))
		var kd := exp(-1.0 / (drop * SR))
		var e := amp
		var d := f0 - f1
		var ph := 0.0
		var an := int(0.0015 * SR)
		for i in n:
			ph += TAU * (f1 + d) / SR
			d *= kd
			var g := e
			if i < an:
				g *= float(i) / an
			b[i0 + i] += g * sin(ph)
			e *= k

	# A held note that can slide, with a little second and third harmonic.
	func glide(b: PackedFloat32Array, at: float, dur: float, f0: float, f1: float, amp: float, attack: float, release: float, h2: float, h3: float) -> void:
		var i0 := int(at * SR)
		var n := mini(int(dur * SR), b.size() - i0)
		if n <= 0:
			return
		var step := pow(f1 / f0, 1.0 / n)
		var w := TAU * f0 / SR
		var an := maxi(1, int(attack * SR))
		var rn := maxi(1, int(release * SR))
		var ph := 0.0
		for i in n:
			ph += w
			w *= step
			var g := amp
			if i < an:
				g *= float(i) / an
			if i >= n - rn:
				g *= float(n - i) / rn
			b[i0 + i] += g * (sin(ph) + h2 * sin(2.0 * ph) + h3 * sin(3.0 * ph))

	# Brass by frequency modulation: the harder it is blown, the brighter it gets.
	func brass(b: PackedFloat32Array, at: float, dur: float, f0: float, f1: float, amp: float, attack: float, release: float, index: float, vibrato: float, wah: bool) -> void:
		var i0 := int(at * SR)
		var n := mini(int(dur * SR), b.size() - i0)
		if n <= 0:
			return
		var step := pow(f1 / f0, 1.0 / n)
		var w := TAU * f0 / SR
		var an := maxi(1, int(attack * SR))
		var rn := maxi(1, int(release * SR))
		var vn := 0.18 * SR
		var vw := TAU * 5.6 / SR
		var ph := 0.0
		for i in n:
			var env := 1.0
			if i < an:
				env = float(i) / an
			if i >= n - rn:
				env *= float(n - i) / rn
			var bend := 1.0
			if vibrato > 0.0:
				bend += vibrato * sin(vw * i) * minf(1.0, i / vn)
			ph += w * bend
			w *= step
			var bright := index * (0.35 + 0.65 * env)
			if wah:
				bright = index * (0.15 + 0.85 * sin(PI * i / n))
			b[i0 + i] += amp * env * sin(ph + bright * sin(ph))

	# A burst of noise kept between two frequencies, with a quick rise and a dying fall.
	func burst(b: PackedFloat32Array, at: float, dur: float, amp: float, lo: float, hi: float, attack: float, tau: float) -> void:
		var i0 := int(at * SR)
		var n := mini(int(dur * SR), b.size() - i0)
		if n <= 0:
			return
		var a_hi := pole(hi)
		var a_lo := pole(lo) if lo > 0.0 else 0.0
		var an := maxi(1, int(attack * SR))
		var rn := maxi(1, mini(n / 4, int(0.01 * SR)))
		var k := exp(-1.0 / (tau * SR))
		var e := amp
		var y := 0.0
		var y2 := 0.0
		var z := 0.0
		var st := s
		for i in n:
			st = (st * 1103515245 + 12345) & 0x7fffffff
			var x := float(st) / 1073741824.0 - 1.0
			y += a_hi * (x - y)
			y2 += a_hi * (y - y2)
			z += a_lo * (y2 - z)
			var g := e
			if i < an:
				g *= float(i) / an
			if i >= n - rn:
				g *= float(n - i) / rn
			b[i0 + i] += g * (y2 - z)
			e *= k
		s = st

	# A grumbling throat: a buzz through two resonances, as in speech synthesis.
	func voice(b: PackedFloat32Array, at: float, dur: float, f0: float, f1: float, formant1: float, formant2: float, amp: float, roll_hz: float, roll: float, wobble: float) -> void:
		var i0 := int(at * SR)
		var n := mini(int(dur * SR), b.size() - i0)
		if n <= 0:
			return
		var r1 := exp(-PI * 110.0 / SR)
		var r2 := exp(-PI * 160.0 / SR)
		var w1 := TAU * formant1 / SR
		var w2 := TAU * formant2 / SR
		var a11 := 2.0 * r1 * cos(w1)
		var a12 := -r1 * r1
		var a21 := 2.0 * r2 * cos(w2)
		var a22 := -r2 * r2
		var g1 := (1.0 - r1) * 2.0 * sin(w1)
		var g2 := (1.0 - r2) * 2.0 * sin(w2) * 0.6
		var p1 := 0.0
		var p2 := 0.0
		var q1 := 0.0
		var q2 := 0.0
		var step := pow(f1 / f0, 1.0 / n)
		var f := f0
		var ph := 0.0
		var an := maxi(1, int(0.025 * SR))
		var rn := maxi(1, int(0.05 * SR))
		var st := s
		for i in n:
			var t := float(i) / SR
			ph += f * (1.0 + wobble * sin(TAU * 6.5 * t)) / SR
			f *= step
			if ph >= 1.0:
				ph -= 1.0
			st = (st * 1103515245 + 12345) & 0x7fffffff
			var breath := float(st) / 1073741824.0 - 1.0
			# A lopsided pulse is closer to a throat than a plain sawtooth.
			var src := (1.0 - ph) * (1.0 - ph) * 2.0 - 0.66 + breath * 0.08
			var y1 := src + a11 * p1 + a12 * p2
			p2 = p1
			p1 = y1
			var y2 := src + a21 * q1 + a22 * q2
			q2 = q1
			q1 = y2
			var env := amp
			if i < an:
				env *= float(i) / an
			if i >= n - rn:
				env *= float(n - i) / rn
			if roll > 0.0:
				env *= 1.0 - roll * (0.5 + 0.5 * sin(TAU * roll_hz * t))
			b[i0 + i] += env * (y1 * g1 + y2 * g2)
		s = st

	# One echo that feeds itself: a cheap room.
	func comb(b: PackedFloat32Array, delay: float, feedback: float) -> void:
		var d := int(delay * SR)
		for i in range(d, b.size()):
			b[i] += feedback * b[i - d]

	func lowpass(b: PackedFloat32Array, hz: float) -> void:
		var a := pole(hz)
		var y := 0.0
		for i in b.size():
			y += a * (b[i] - y)
			b[i] = y

	# Scale to a peak, round off both ends so nothing clicks, and pack as 16-bit.
	func finish(b: PackedFloat32Array, peak: float, fade_in := 0.002, fade_out := 0.01) -> PackedByteArray:
		var n := b.size()
		var m := 0.0
		for i in n:
			var v := absf(b[i])
			if v > m:
				m = v
		var g := peak / m if m > 0.000001 else 0.0
		var fi := maxi(1, int(fade_in * SR))
		var fo := maxi(1, int(fade_out * SR))
		var out := PackedByteArray()
		out.resize(n * 2)
		for i in n:
			var v := b[i] * g
			if i < fi:
				v *= float(i) / fi
			if i >= n - fo:
				v *= float(n - 1 - i) / fo
			out.encode_s16(i * 2, int(v * 32767.0))
		return out

	func finish_stereo(l: PackedFloat32Array, r: PackedFloat32Array, peak: float) -> PackedByteArray:
		var n := l.size()
		var m := 0.0
		for i in n:
			var v := maxf(absf(l[i]), absf(r[i]))
			if v > m:
				m = v
		var g := peak / m * 32767.0 if m > 0.000001 else 0.0
		var out := PackedByteArray()
		out.resize(n * 4)
		for i in n:
			out.encode_s16(i * 4, int(l[i] * g))
			out.encode_s16(i * 4 + 2, int(r[i] * g))
		return out

	# -------------------------------------------------------------- effects

	# One bar of the tannoy chime: warm, a touch of vibraphone.
	func bar(b: PackedFloat32Array, at: float, f: float, amp: float) -> void:
		ping(b, at, f, amp, 0.27, 0.003)
		ping(b, at, f * 1.0035, amp * 0.3, 0.3, 0.003)  # a slow beat for warmth
		ping(b, at, f * 2.0, amp * 0.2, 0.15, 0.002)
		ping(b, at, f * 3.0, amp * 0.06, 0.09, 0.002)
		ping(b, at, f * 4.0, amp * 0.11, 0.06, 0.001)  # the "ting" of the strike
		ping(b, at, f * 6.3, amp * 0.03, 0.025, 0.001)

	# BING BONG. G5, then the E flat a major third below.
	func chime() -> PackedByteArray:
		var b := buf(1.25)
		bar(b, 0.0, 783.99, 1.0)
		bar(b, 0.4, 622.25, 0.95)
		comb(b, 0.071, 0.24)
		comb(b, 0.113, 0.18)
		return finish(b, 0.8, 0.001, 0.14)

	func click() -> PackedByteArray:
		var b := buf(0.05)
		ping(b, 0.0, 1100.0, 1.0, 0.006, 0.0005)
		ping(b, 0.0, 2600.0, 0.4, 0.003, 0.0005)
		return finish(b, 0.5, 0.0005, 0.006)

	func paint() -> PackedByteArray:
		var b := buf(0.06)
		ping(b, 0.0, 1750.0, 1.0, 0.008, 0.0005)
		ping(b, 0.0, 3300.0, 0.3, 0.004, 0.0005)
		burst(b, 0.0, 0.012, 0.5, 2000.0, 9000.0, 0.0005, 0.002)
		return finish(b, 0.5, 0.0005, 0.008)

	func build() -> PackedByteArray:
		var b := buf(0.32)
		thump(b, 0.0, 270.0, 118.0, 0.028, 1.0, 0.065)
		ping(b, 0.0, 545.0, 0.35, 0.03, 0.001)  # the plank
		ping(b, 0.0, 1320.0, 0.14, 0.012, 0.0005)
		burst(b, 0.0, 0.02, 1.2, 300.0, 3500.0, 0.0005, 0.004)
		return finish(b, 0.85, 0.0005, 0.02)

	func error() -> PackedByteArray:
		var b := buf(0.38)
		glide(b, 0.0, 0.13, 233.0, 214.0, 1.0, 0.008, 0.04, 0.35, 0.2)
		glide(b, 0.17, 0.18, 175.0, 152.0, 1.0, 0.008, 0.07, 0.35, 0.2)
		lowpass(b, 1800.0)
		return finish(b, 0.65, 0.002, 0.02)

	func coin(b: PackedFloat32Array, at: float, f: float, amp: float, tau: float) -> void:
		ping(b, at, f, amp, tau, 0.001)
		ping(b, at, f * 2.71, amp * 0.5, tau * 0.6, 0.0005)
		ping(b, at, f * 5.2, amp * 0.2, tau * 0.3, 0.0005)

	func money() -> PackedByteArray:
		var b := buf(0.8)
		burst(b, 0.0, 0.035, 1.6, 300.0, 3000.0, 0.001, 0.01)  # ka
		thump(b, 0.0, 200.0, 120.0, 0.02, 0.6, 0.04)
		coin(b, 0.07, 2093.0, 1.0, 0.2)  # ching
		coin(b, 0.075, 2637.0, 0.7, 0.18)
		coin(b, 0.16, 3136.0, 0.45, 0.15)
		coin(b, 0.235, 2637.0, 0.28, 0.13)
		comb(b, 0.05, 0.18)
		return finish(b, 0.75, 0.001, 0.08)

	func spend() -> PackedByteArray:
		var b := buf(0.42)
		burst(b, 0.0, 0.03, 1.2, 200.0, 2500.0, 0.001, 0.008)
		thump(b, 0.0, 180.0, 110.0, 0.02, 0.6, 0.04)
		coin(b, 0.035, 1568.0, 0.8, 0.1)
		return finish(b, 0.65, 0.001, 0.05)

	func lift() -> PackedByteArray:
		var b := buf(0.85)
		ping(b, 0.0, 1318.5, 1.0, 0.28, 0.004)
		ping(b, 0.0, 1321.5, 0.3, 0.3, 0.004)
		ping(b, 0.0, 2637.0, 0.22, 0.16, 0.002)
		ping(b, 0.0, 3955.5, 0.07, 0.08, 0.002)
		comb(b, 0.09, 0.2)
		return finish(b, 0.65, 0.001, 0.12)

	func happy() -> PackedByteArray:
		var b := buf(0.9)
		var notes := [1046.5, 1318.5, 1568.0, 2093.0]
		for i in notes.size():
			var f: float = notes[i]
			var at := 0.065 * i
			var tau := 0.26 if i == 3 else 0.16
			ping(b, at, f, 0.8 + 0.07 * i, tau, 0.002)
			ping(b, at, f * 2.0, 0.25, tau * 0.5, 0.001)
			ping(b, at, f * 4.0, 0.08, tau * 0.2, 0.001)
		comb(b, 0.075, 0.22)
		return finish(b, 0.7, 0.001, 0.1)

	# Three ways of being unimpressed.
	func complaint(which: int) -> PackedByteArray:
		var b: PackedFloat32Array
		match which:
			1:  # "hmph"
				b = buf(0.48)
				voice(b, 0.0, 0.27, 128.0, 86.0, 270.0, 950.0, 1.0, 0.0, 0.0, 0.02)
				burst(b, 0.25, 0.1, 0.22, 900.0, 5000.0, 0.008, 0.03)
			2:  # "harrumph"
				b = buf(0.66)
				voice(b, 0.0, 0.14, 100.0, 110.0, 640.0, 1100.0, 0.85, 0.0, 0.0, 0.0)
				voice(b, 0.16, 0.31, 114.0, 72.0, 400.0, 950.0, 1.0, 24.0, 0.7, 0.03)
				burst(b, 0.45, 0.1, 0.2, 900.0, 5000.0, 0.008, 0.03)
			_:  # a long low grumble
				b = buf(0.68)
				voice(b, 0.0, 0.56, 94.0, 68.0, 340.0, 820.0, 1.0, 19.0, 0.65, 0.05)
				voice(b, 0.0, 0.56, 141.0, 100.0, 340.0, 820.0, 0.25, 19.0, 0.65, 0.05)
		lowpass(b, 3500.0)
		return finish(b, 0.75, 0.003, 0.03)

	func bulldoze() -> PackedByteArray:
		var b := buf(0.7)
		thump(b, 0.0, 150.0, 62.0, 0.04, 1.0, 0.09)
		burst(b, 0.0, 0.5, 1.6, 40.0, 320.0, 0.004, 0.13)
		for i in 20:
			var u := unit()
			var at := 0.5 * u * u
			var lo := 200.0 + 700.0 * unit()
			burst(b, at, 0.06, (0.5 + 0.9 * unit()) * (1.0 - at), lo, lo * (2.5 + 3.0 * unit()), 0.001, 0.006 + 0.02 * unit())
		return finish(b, 0.8, 0.001, 0.08)

	func splash() -> PackedByteArray:
		var b := buf(0.75)
		burst(b, 0.0, 0.7, 1.0, 250.0, 2200.0, 0.012, 0.16)
		burst(b, 0.01, 0.4, 0.5, 2000.0, 7000.0, 0.004, 0.06)
		thump(b, 0.0, 190.0, 80.0, 0.05, 0.5, 0.07)
		for i in 4:
			var at := 0.16 + 0.11 * i + 0.03 * unit()
			var f := 700.0 + 900.0 * unit()
			glide(b, at, 0.045, f, f * 1.7, 0.12, 0.004, 0.03, 0.0, 0.0)  # droplets
		return finish(b, 0.75, 0.001, 0.08)

	func fanfare() -> PackedByteArray:
		var b := buf(1.6)
		# da da da DAA, da-da DAAAA
		var notes := [[0.0, 0.11, 392.0], [0.13, 0.11, 523.25], [0.26, 0.11, 659.25], [0.39, 0.2, 783.99],
			[0.63, 0.09, 659.25], [0.75, 0.1, 783.99]]
		for nt in notes:
			var at: float = nt[0]
			var dur: float = nt[1]
			var f: float = nt[2]
			brass(b, at, dur, f, f, 0.8, 0.014, 0.04, 1.7, 0.0, false)
			brass(b, at, dur, f * 0.5, f * 0.5, 0.3, 0.014, 0.04, 2.0, 0.0, false)
		brass(b, 0.88, 0.66, 1046.5, 1046.5, 0.75, 0.02, 0.22, 1.5, 0.007, false)
		brass(b, 0.88, 0.66, 783.99, 783.99, 0.4, 0.02, 0.22, 1.6, 0.006, false)
		brass(b, 0.88, 0.66, 659.25, 659.25, 0.4, 0.02, 0.22, 1.6, 0.006, false)
		brass(b, 0.88, 0.66, 261.63, 261.63, 0.4, 0.02, 0.22, 2.2, 0.0, false)
		comb(b, 0.083, 0.16)
		lowpass(b, 6000.0)
		return finish(b, 0.8, 0.002, 0.05)

	func sad() -> PackedByteArray:
		var b := buf(1.75)
		# wah, wah, wah, waaaaah
		brass(b, 0.0, 0.33, 233.08, 228.0, 1.0, 0.03, 0.08, 2.6, 0.0, true)
		brass(b, 0.36, 0.33, 220.0, 215.0, 1.0, 0.03, 0.08, 2.6, 0.0, true)
		brass(b, 0.72, 0.33, 207.65, 203.0, 1.0, 0.03, 0.08, 2.6, 0.0, true)
		brass(b, 1.08, 0.64, 196.0, 160.0, 1.0, 0.03, 0.3, 2.8, 0.022, true)
		lowpass(b, 4000.0)
		return finish(b, 0.75, 0.002, 0.04)

	func gong() -> PackedByteArray:
		var b := buf(3.4)
		var f0 := 123.0
		# ratio, loudness, seconds to die away: nothing lines up, which is what makes it a gong
		var partials := [[1.0, 1.0, 1.5], [1.52, 0.7, 1.3], [2.04, 0.6, 1.1], [2.71, 0.5, 0.9], [3.36, 0.42, 0.75],
			[4.12, 0.34, 0.62], [5.08, 0.26, 0.5], [6.2, 0.18, 0.4], [7.9, 0.1, 0.3]]
		for i in partials.size():
			if abort:
				return PackedByteArray()
			var p: Array = partials[i]
			var ratio: float = p[0]
			var amp: float = p[1]
			var tau: float = p[2]
			var f := f0 * ratio
			var bloom := 0.004 + 0.018 * i  # the top end swells in after the strike
			ping(b, 0.0, f, amp, tau, bloom)
			ping(b, 0.0, f + 0.7 + 0.25 * i, amp * 0.6, tau * 0.9, bloom)  # and shimmers
		burst(b, 0.0, 0.04, 2.0, 80.0, 1200.0, 0.001, 0.012)
		return finish(b, 0.9, 0.001, 0.35)

	func horn() -> PackedByteArray:
		var b := buf(1.9)
		for f: float in [116.54, 146.83]:
			brass(b, 0.0, 1.85, f, f, 1.0, 0.24, 0.42, 2.3, 0.0, false)
			brass(b, 0.0, 1.85, f + 0.9, f + 0.9, 0.7, 0.28, 0.42, 2.0, 0.0, false)  # beats against the first
		brass(b, 0.0, 1.85, 233.6, 233.6, 0.3, 0.3, 0.42, 1.5, 0.0, false)
		burst(b, 0.0, 1.85, 0.5, 300.0, 2500.0, 0.25, 4.0)  # steam
		lowpass(b, 3000.0)
		return finish(b, 0.9, 0.002, 0.05)

	func cry(b: PackedFloat32Array, at: float, dur: float, pitch: float, amp: float) -> void:
		var i0 := int(at * SR)
		var n := mini(int(dur * SR), b.size() - i0)
		if n <= 0:
			return
		var ph := 0.0
		for i in n:
			var x := float(i) / n
			# up quickly, then a long fall: "keeow"
			var f := pitch * (0.75 + 0.35 * sin(PI * pow(x, 0.6)))
			ph += TAU * f / SR
			var env := sin(PI * x)
			var rough := 1.0 + 0.3 * sin(ph * 0.5)
			b[i0 + i] += amp * env * rough * (sin(ph) + 0.5 * sin(2.0 * ph) + 0.28 * sin(3.0 * ph))

	func gull(which: int) -> PackedByteArray:
		var b := buf(1.5)
		match which:
			1:
				cry(b, 0.0, 0.32, 1500.0, 1.0)
				cry(b, 0.38, 0.16, 1620.0, 0.8)
				cry(b, 0.57, 0.15, 1600.0, 0.65)
				cry(b, 0.75, 0.14, 1560.0, 0.5)
				cry(b, 0.92, 0.14, 1500.0, 0.35)
			2:
				cry(b, 0.0, 0.3, 1350.0, 0.9)
				cry(b, 0.4, 0.3, 1400.0, 1.0)
				cry(b, 0.8, 0.4, 1300.0, 0.8)
			_:
				for i in 6:
					cry(b, 0.13 * i, 0.11, 1700.0 + 200.0 * sin(PI * i / 5.0), 0.6 + 0.4 * sin(PI * i / 5.0))
		comb(b, 0.13, 0.25)
		lowpass(b, 3800.0)
		return finish(b, 0.5, 0.002, 0.15)

	func clank() -> PackedByteArray:
		var b := buf(1.5)
		for hit in 2:
			var at := 0.42 * hit
			var amp := 1.0 - 0.4 * hit
			ping(b, at, 380.0, amp, 0.18, 0.001)
			ping(b, at, 934.0, amp * 0.6, 0.12, 0.001)
			ping(b, at, 1611.0, amp * 0.4, 0.08, 0.001)
			ping(b, at, 2480.0, amp * 0.25, 0.05, 0.001)
			burst(b, at, 0.02, amp, 300.0, 4000.0, 0.001, 0.006)
		comb(b, 0.17, 0.3)
		comb(b, 0.11, 0.2)
		lowpass(b, 1300.0)
		return finish(b, 0.45, 0.002, 0.2)

	# -------------------------------------------------------------- breakdowns, the lurgy, the singing and the Suites

	# A room giving up: something heavy lets go, a motor runs down, a washer rolls away.
	func clunk() -> PackedByteArray:
		var b := buf(1.0)
		thump(b, 0.0, 190.0, 60.0, 0.05, 1.0, 0.11)
		burst(b, 0.0, 0.05, 0.9, 200.0, 2500.0, 0.001, 0.012)
		ping(b, 0.0, 311.0, 0.45, 0.09, 0.001)
		ping(b, 0.0, 787.0, 0.2, 0.05, 0.001)
		glide(b, 0.09, 0.5, 230.0, 52.0, 0.32, 0.02, 0.25, 0.4, 0.2)
		var at := 0.5
		for i in 6:
			ping(b, at, 2300.0 + 260.0 * unit(), 0.2 * (1.0 - 0.14 * i), 0.016, 0.0005)
			at += 0.075 - 0.008 * i
		lowpass(b, 3400.0)
		return finish(b, 0.8, 0.001, 0.08)

	# A mend finished: six turns of the ratchet, quickening, and the bell on the counter.
	func ratchet() -> PackedByteArray:
		var b := buf(1.15)
		var at := 0.0
		for i in 6:
			burst(b, at, 0.012, 0.5 + 0.06 * i, 1800.0, 7000.0, 0.0005, 0.003)
			ping(b, at, 1450.0 + 70.0 * i, 0.3, 0.007, 0.0005)
			at += 0.085 - 0.009 * i
		ping(b, 0.48, 1568.0, 1.0, 0.22, 0.002)
		ping(b, 0.48, 1571.5, 0.3, 0.24, 0.002)
		ping(b, 0.48, 3136.0, 0.25, 0.12, 0.001)
		ping(b, 0.48, 4310.0, 0.08, 0.05, 0.001)
		comb(b, 0.083, 0.16)
		return finish(b, 0.7, 0.001, 0.12)

	# Ah. Ah. CHOO: the first case of the lurgy, heard once.
	func sneeze() -> PackedByteArray:
		var b := buf(1.0)
		voice(b, 0.0, 0.11, 205.0, 245.0, 720.0, 1150.0, 0.45, 0.0, 0.0, 0.0)
		voice(b, 0.19, 0.13, 225.0, 290.0, 720.0, 1150.0, 0.6, 0.0, 0.0, 0.0)
		burst(b, 0.41, 0.2, 1.3, 1500.0, 7500.0, 0.006, 0.045)
		voice(b, 0.45, 0.32, 330.0, 150.0, 380.0, 820.0, 1.0, 0.0, 0.0, 0.02)
		lowpass(b, 5200.0)
		return finish(b, 0.75, 0.003, 0.05)

	# The nurse's bell: three small notes going up, and the patient with them.
	func cure() -> PackedByteArray:
		var b := buf(1.0)
		var notes := [987.77, 1318.5, 1975.5]
		for i in notes.size():
			var f: float = notes[i]
			var at := 0.11 * i
			ping(b, at, f, 0.8, 0.2 if i == 2 else 0.12, 0.004)
			ping(b, at, f * 1.003, 0.25, 0.2, 0.004)
			ping(b, at, f * 2.0, 0.12, 0.07, 0.002)
		comb(b, 0.09, 0.2)
		return finish(b, 0.6, 0.001, 0.12)

	# A passenger who knows all the words and none of the tune. No two notes belong to the same key.
	func sing(which: int) -> PackedByteArray:
		var b := buf(1.75)
		# start, length, from Hz, to Hz, first formant, second formant
		var line := [[0.0, 0.2, 196.0, 201.0, 700.0, 1150.0], [0.22, 0.17, 236.0, 249.0, 460.0, 880.0],
			[0.41, 0.17, 271.0, 262.0, 310.0, 2100.0], [0.6, 0.3, 228.0, 187.0, 700.0, 1150.0],
			[0.94, 0.16, 252.0, 258.0, 460.0, 880.0], [1.12, 0.5, 317.0, 268.0, 520.0, 950.0]]
		if which == 2:
			line = [[0.0, 0.28, 262.0, 243.0, 520.0, 950.0], [0.31, 0.14, 206.0, 212.0, 700.0, 1150.0],
				[0.47, 0.14, 229.0, 236.0, 310.0, 2100.0], [0.63, 0.24, 283.0, 301.0, 700.0, 1150.0],
				[0.9, 0.62, 251.0, 172.0, 460.0, 880.0]]
		for nt in line:
			var at: float = nt[0]
			var dur: float = nt[1]
			voice(b, at, dur, nt[2], nt[3], nt[4], nt[5], 1.0, 0.0, 0.0, 0.045 + 0.02 * unit())
			voice(b, at, dur, float(nt[2]) * 2.0, float(nt[3]) * 2.0, nt[4], nt[5], 0.22, 0.0, 0.0, 0.05)
		comb(b, 0.097, 0.2)      # the corridor joins in
		lowpass(b, 3600.0)
		return finish(b, 0.72, 0.003, 0.06)

	# One note of a pea whistle: the pea is the flutter.
	func pea(b: PackedFloat32Array, at: float, dur: float, f: float, amp: float) -> void:
		var i0 := int(at * SR)
		var n := mini(int(dur * SR), b.size() - i0)
		if n <= 0:
			return
		var an := maxi(1, int(0.008 * SR))
		var rn := maxi(1, int(0.03 * SR))
		var ph := 0.0
		for i in n:
			var x := float(i) / SR
			ph += TAU * f * (1.0 + 0.012 * sin(TAU * 31.0 * x)) / SR
			var g := amp * (0.62 + 0.38 * sin(TAU * 31.0 * x))
			if i < an:
				g *= float(i) / an
			if i >= n - rn:
				g *= float(n - i) / rn
			b[i0 + i] += g * (sin(ph) + 0.22 * sin(2.0 * ph) + 0.05 * noise())

	# The Master-at-Arms has somebody by the elbow: a short blast and a longer one.
	func whistle() -> PackedByteArray:
		var b := buf(0.85)
		pea(b, 0.0, 0.11, 2150.0, 0.8)
		pea(b, 0.17, 0.42, 2230.0, 1.0)
		comb(b, 0.061, 0.14)
		lowpass(b, 6500.0)
		return finish(b, 0.6, 0.002, 0.08)

	# A Suite guest comes aboard: a fingernail on the good crystal.
	func ting() -> PackedByteArray:
		var b := buf(1.4)
		ping(b, 0.0, 2637.0, 1.0, 0.34, 0.001)
		ping(b, 0.0, 2641.5, 0.35, 0.36, 0.001)
		ping(b, 0.0, 2637.0 * 2.32, 0.22, 0.12, 0.0005)
		ping(b, 0.0, 2637.0 * 4.25, 0.08, 0.05, 0.0005)
		comb(b, 0.12, 0.12)
		return finish(b, 0.6, 0.0008, 0.2)

	# A storm, some way off and not coming any closer: a crack, then the furniture being moved upstairs.
	func thunder() -> PackedByteArray:
		var b := buf(3.2)
		burst(b, 0.0, 0.12, 0.7, 150.0, 2400.0, 0.002, 0.03)
		burst(b, 0.03, 3.0, 1.6, 25.0, 170.0, 0.03, 0.8)
		for i in 5:
			var at := 0.25 + 0.45 * i + 0.2 * unit()
			burst(b, at, 0.9, 0.9 * (1.0 - 0.15 * i), 30.0, 120.0 + 80.0 * unit(), 0.06, 0.25)
		lowpass(b, 700.0)
		return finish(b, 0.85, 0.004, 0.5)

	# A commission by the morning post: an envelope through the door, and the postman's horn going away down the quay.
	func charter() -> PackedByteArray:
		var b := buf(1.2)
		burst(b, 0.0, 0.16, 0.5, 1500.0, 6000.0, 0.02, 0.05)      # paper
		thump(b, 0.15, 150.0, 90.0, 0.02, 0.4, 0.05)               # mat
		brass(b, 0.3, 0.13, 587.33, 587.33, 0.6, 0.012, 0.04, 1.4, 0.0, false)
		brass(b, 0.45, 0.13, 587.33, 587.33, 0.55, 0.012, 0.04, 1.4, 0.0, false)
		brass(b, 0.6, 0.36, 880.0, 880.0, 0.6, 0.014, 0.16, 1.3, 0.006, false)
		comb(b, 0.11, 0.2)
		lowpass(b, 5200.0)
		return finish(b, 0.7, 0.002, 0.12)

	# A commission kept: the seal comes down on the receipt, and the fee is counted out on top of it.
	func charter_won() -> PackedByteArray:
		var b := buf(1.5)
		thump(b, 0.0, 190.0, 70.0, 0.03, 0.9, 0.07)                 # the stamp
		burst(b, 0.0, 0.03, 0.5, 400.0, 2500.0, 0.001, 0.012)
		var notes := [1046.5, 1318.5, 1568.0, 2093.0]
		for i in notes.size():
			var f: float = notes[i]
			coin(b, 0.2 + 0.11 * i, f, 0.8 if i == 3 else 0.6, 0.3 if i == 3 else 0.14)
		brass(b, 0.53, 0.5, 523.25, 523.25, 0.3, 0.02, 0.2, 1.5, 0.005, false)
		brass(b, 0.53, 0.5, 659.25, 659.25, 0.22, 0.02, 0.2, 1.5, 0.005, false)
		comb(b, 0.09, 0.2)
		return finish(b, 0.72, 0.001, 0.2)

	# Somebody comes out of the Spa: a singing bowl, struck once, and a little water going over a stone.
	func spa() -> PackedByteArray:
		var b := buf(1.6)
		ping(b, 0.0, 440.0, 0.9, 0.55, 0.012)
		ping(b, 0.0, 442.2, 0.5, 0.6, 0.012)       # the two beat slowly against each other, as a bowl does
		ping(b, 0.0, 1212.0, 0.22, 0.3, 0.006)
		ping(b, 0.0, 2290.0, 0.07, 0.12, 0.003)
		for i in 5:
			burst(b, 0.35 + 0.17 * i + 0.05 * unit(), 0.09, 0.1, 1800.0, 5200.0, 0.01, 0.04)
		comb(b, 0.13, 0.2)
		lowpass(b, 4800.0)
		return finish(b, 0.6, 0.004, 0.3)

	# The Captain's Table is called: a spoon on a glass, three times, and a small polite chord from the trio.
	func dinner() -> PackedByteArray:
		var b := buf(1.5)
		for i in 3:
			ping(b, 0.16 * i, 2093.0, 0.7, 0.1, 0.0008)
			ping(b, 0.16 * i, 2093.0 * 2.76, 0.16, 0.04, 0.0005)
		brass(b, 0.55, 0.6, 392.0, 392.0, 0.3, 0.03, 0.25, 1.4, 0.004, false)
		brass(b, 0.55, 0.6, 493.88, 493.88, 0.24, 0.03, 0.25, 1.4, 0.004, false)
		brass(b, 0.55, 0.6, 587.33, 587.33, 0.2, 0.03, 0.25, 1.4, 0.004, false)
		comb(b, 0.1, 0.18)
		lowpass(b, 5600.0)
		return finish(b, 0.66, 0.001, 0.2)

	# The Fireworks Barge earns its keep: three shells, each a thin whistle going up, a bang with some chest to it
	# and the crackle coming down. Kept well under the gong: it is a display, not a bombardment.
	func fireworks() -> PackedByteArray:
		var b := buf(3.4)
		for i in 3:
			var at := 0.95 * i + 0.06 * unit()
			glide(b, at, 0.42, 950.0 + 150.0 * i, 2300.0 + 250.0 * i, 0.1, 0.05, 0.12, 0.2, 0.0)
			var bang := at + 0.47
			thump(b, bang, 170.0 - 15.0 * i, 48.0, 0.05, 0.95, 0.11)
			burst(b, bang, 0.5, 0.75, 70.0, 2600.0, 0.002, 0.11)
			for k in 16:
				burst(b, bang + 0.14 + 0.05 * k + 0.03 * unit(), 0.025, 0.2 * (1.0 - k / 20.0), 2600.0, 9000.0, 0.001, 0.008)
		comb(b, 0.17, 0.22)
		lowpass(b, 7500.0)
		return finish(b, 0.8, 0.004, 0.3)

	# -------------------------------------------------------------- background loops

	# Blend the spare tail of a noise layer into its head, so the loop has no seam.
	func seam(a: PackedFloat32Array, n: int, extra: int) -> void:
		for i in extra:
			var t := float(i) / extra
			a[i] = a[i] * sqrt(t) + a[n + i] * sqrt(1.0 - t)

	func level(a: PackedFloat32Array, n: int) -> void:
		var sum := 0.0
		for i in n:
			sum += a[i] * a[i]
		var g := 1.0 / maxf(sqrt(sum / n), 0.000001)
		for i in n:
			a[i] *= g

	# Noise between two frequencies, n + extra samples long, joined up to loop over n.
	func band(n: int, extra: int, lo: float, hi: float) -> PackedFloat32Array:
		var a := PackedFloat32Array()
		a.resize(n + extra)
		var a_hi := pole(hi)
		var a_lo := pole(lo) if lo > 0.0 else 0.0
		var y := 0.0
		var y2 := 0.0
		var z := 0.0
		var st := s
		for i in n + extra:
			st = (st * 1103515245 + 12345) & 0x7fffffff
			var x := float(st) / 1073741824.0 - 1.0
			y += a_hi * (x - y)
			y2 += a_hi * (y - y2)
			z += a_lo * (y2 - z)
			a[i] = y2 - z
		s = st
		seam(a, n, extra)
		level(a, n)
		return a

	# Harbour: water lapping at the hull, the odd slap, a town somewhere behind it. 16 s.
	func amb_port() -> PackedByteArray:
		var n := 16 * SR
		var extra := SR / 2
		var lap := band(n, extra, 180.0, 900.0)
		if abort:
			return PackedByteArray()
		var slap := band(n, extra, 1300.0, 4500.0)
		if abort:
			return PackedByteArray()
		var murmur := band(n, extra, 90.0, 330.0)
		var l := PackedFloat32Array()
		var r := PackedFloat32Array()
		l.resize(n)
		r.resize(n)
		var blocks := n / 64
		var shift := n / 3
		var shift2 := n / 5
		for bi in blocks:
			if abort:
				return PackedByteArray()
			var ph := TAU * bi / blocks
			var a := 0.5 + 0.5 * sin(7.0 * ph + 0.3)
			var b := 0.5 + 0.5 * sin(5.0 * ph + 2.1)
			var c := 0.5 + 0.5 * sin(11.0 * ph + 4.0)
			var d := 0.5 + 0.5 * sin(3.0 * ph + 1.0)
			var g_lap := 0.15 + 0.55 * a * a * a + 0.4 * b * b
			var g_slap := 0.35 * (0.03 + 0.5 * pow(0.5 + 0.5 * sin(7.0 * ph - 0.3), 6.0) + 0.3 * pow(c, 8.0))
			var g_murmur := 0.5 * (0.25 + 0.15 * d)
			var base := bi * 64
			for j in 64:
				var i := base + j
				var m := murmur[i] * g_murmur
				l[i] = lap[i] * g_lap + slap[i] * g_slap + m
				r[i] = lap[(i + shift) % n] * g_lap + slap[(i + shift2) % n] * g_slap + m
		return finish_stereo(l, r, 0.7)

	# Open sea: long swells washing past, foam, wind, and the engines underneath. 20 s.
	func amb_sea() -> PackedByteArray:
		var n := 20 * SR
		var extra := SR / 2
		var deep := band(n, extra, 0.0, 300.0)
		if abort:
			return PackedByteArray()
		var wash := band(n, extra, 250.0, 1500.0)
		if abort:
			return PackedByteArray()
		var foam := band(n, extra, 1800.0, 7000.0)
		if abort:
			return PackedByteArray()
		var wind := band(n, extra, 500.0, 1100.0)
		var l := PackedFloat32Array()
		var r := PackedFloat32Array()
		l.resize(n)
		r.resize(n)
		var blocks := n / 64
		var shift := n / 3
		var shift2 := n / 7
		# Whole numbers of cycles in 20 s, so the hum loops too.
		var w1 := TAU * 55.0 / SR
		var w2 := TAU * 110.0 / SR
		var w3 := TAU * 165.0 / SR
		var wt := TAU * 2.5 / SR
		for bi in blocks:
			if abort:
				return PackedByteArray()
			var ph := TAU * bi / blocks
			var swell := 0.65 * (0.5 + 0.5 * sin(3.0 * ph)) + 0.35 * (0.5 + 0.5 * sin(4.0 * ph + 1.7))
			var crest := 0.65 * (0.5 + 0.5 * sin(3.0 * ph - 0.9)) + 0.35 * (0.5 + 0.5 * sin(4.0 * ph + 0.8))
			var g_deep := 0.9 * (0.5 + 0.5 * swell)
			var g_wash := 0.15 + 0.85 * swell * swell
			var g_foam := 0.45 * (0.04 + 0.6 * crest * crest * crest * crest)
			var g_wind := 0.3 * (0.25 + 0.2 * sin(2.0 * ph + 0.5) + 0.12 * sin(7.0 * ph))
			var base := bi * 64
			for j in 64:
				var i := base + j
				var hum := 0.26 * (1.0 + 0.3 * sin(wt * i)) * (sin(w1 * i) + 0.6 * sin(w2 * i) + 0.3 * sin(w3 * i))
				var mid := deep[i] * g_deep + hum
				var i2 := (i + shift) % n
				var i3 := (i + shift2) % n
				l[i] = mid + wash[i] * g_wash + foam[i] * g_foam + wind[i] * g_wind
				r[i] = mid + wash[i2] * g_wash + foam[i3] * g_foam + wind[i2] * g_wind
		return finish_stereo(l, r, 0.7)

	# -------------------------------------------------------------- music

	# One note of one instrument, made once and reused.
	func note(inst: int, midi: int) -> PackedFloat32Array:
		var key := inst * 1000 + midi
		if cache.has(key):
			var hit: PackedFloat32Array = cache[key]
			return hit
		var f := 440.0 * pow(2.0, (midi - 69) / 12.0)
		var b: PackedFloat32Array
		match inst:
			MARIMBA:
				var tau := clampf(0.26 * sqrt(330.0 / f), 0.12, 0.34)
				b = buf(tau * 4.6)
				ping(b, 0.0, f, 1.0, tau, 0.002)
				ping(b, 0.0, f * 2.0, 0.12, tau * 0.5, 0.002)
				ping(b, 0.0, f * 3.98, 0.2, tau * 0.22, 0.001)
				ping(b, 0.0, f * 9.8, 0.05, 0.014, 0.0005)
			PAN:
				b = buf(1.25)
				ping(b, 0.0, f, 1.0, 0.27, 0.004)
				ping(b, 0.0, f * 2.004, 0.48, 0.24, 0.003)
				ping(b, 0.0, f * 3.0, 0.13, 0.13, 0.002)
				ping(b, 0.0, f * 3.99, 0.1, 0.09, 0.002)
				ping(b, 0.0, f * 1.003, 0.25, 0.25, 0.004)
			BASS:
				b = buf(1.1)
				ping(b, 0.0, f, 1.0, 0.24, 0.008)
				ping(b, 0.0, f * 2.0, 0.35, 0.2, 0.006)
				ping(b, 0.0, f * 3.0, 0.14, 0.12, 0.004)
				ping(b, 0.0, f * 4.0, 0.05, 0.08, 0.004)
			PLUCK:
				b = buf(0.5)
				ping(b, 0.0, f, 1.0, 0.11, 0.002)
				ping(b, 0.0, f * 2.0, 0.4, 0.08, 0.001)
				ping(b, 0.0, f * 3.0, 0.2, 0.05, 0.001)
				ping(b, 0.0, f * 4.0, 0.08, 0.03, 0.001)
			SHAKER:
				b = buf(0.1)
				burst(b, 0.0, 0.1, 1.0, 3500.0, 12000.0, 0.005, 0.02)
			_:
				b = buf(0.15)
				ping(b, 0.0, 1150.0, 1.0, 0.024, 0.0005)
				ping(b, 0.0, 2520.0, 0.3, 0.012, 0.0005)
		var tail := mini(b.size(), int(0.02 * SR))
		for i in tail:
			b[b.size() - 1 - i] *= float(i) / tail
		cache[key] = b
		return b

	# Add a note to the loop, wrapping round the end so the join is seamless.
	func mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: int, g: float) -> void:
		var n := dst.size()
		var m := src.size()
		var p := posmod(at, n)
		var first := mini(m, n - p)
		for i in first:
			dst[p + i] += src[i] * g
		for i in range(first, m):
			dst[i - first] += src[i] * g

	# The house tune. In port: marimba, taking its time. At sea: steel pan, quicker, with a
	# busier shaker and a woodblock.
	func music(sea: bool) -> PackedByteArray:
		var bpm := 118.0 if sea else 96.0
		var step := int(round(SR * 30.0 / bpm))  # one quaver
		var n := step * 8 * 16
		var b := PackedFloat32Array()
		b.resize(n)
		b.fill(0.0)
		for bar_no in 16:
			if abort:
				return PackedByteArray()
			var bar_at := bar_no * 8 * step
			var tune: Array = MELODY[bar_no]
			var pair: Array = HARMONY[bar_no]
			var k := 0
			while k < tune.size():
				var q: int = tune[k]
				var midi: int = tune[k + 1]
				k += 2
				var vel := 0.8 + 0.2 * unit()
				if q == 0 or q == 3 or q == 6:
					vel += 0.1
				var at := bar_at + q * step
				if sea:
					mix(b, note(PAN, midi), at, 0.36 * vel)
					mix(b, note(PAN, midi), at + 3 * step, 0.06 * vel)
				else:
					mix(b, note(MARIMBA, midi - 12), at, 0.5 * vel)
					mix(b, note(MARIMBA, midi), at, 0.1 * vel)
					mix(b, note(MARIMBA, midi - 12), at + 3 * step, 0.07 * vel)
			for q in 8:
				var chord: Array = CHORDS[pair[0] if q < 4 else pair[1]]
				var root: int = chord[0]
				var at := bar_at + q * step
				# Bass on the calypso three: one, the "and" of two, four.
				if q == 0:
					mix(b, note(BASS, root), at, 0.5)
				elif q == 3:
					mix(b, note(BASS, root + 7), at, 0.4)
				elif q == 6:
					mix(b, note(BASS, root), at, 0.44)
				elif q == 7 and sea:
					mix(b, note(BASS, root + 7), at, 0.24)
				# Strummed chords off the beat.
				var strum := 0.0
				if sea:
					if q % 2 == 1:
						strum = 0.075 if q % 4 == 1 else 0.095
				elif q == 2 or q == 6:
					strum = 0.11
				if strum > 0.0:
					for c in 3:
						var cm: int = chord[1 + c]
						mix(b, note(PLUCK, cm), at + c * int(0.011 * SR), strum * (0.85 + 0.15 * unit()))
				# Shaker.
				if sea:
					var loud: Array = [1.0, 0.3, 0.5, 0.3, 0.8, 0.3, 0.5, 0.4, 1.0, 0.3, 0.5, 0.3, 0.8, 0.3, 0.6, 0.4]
					for half in 2:
						var g: float = loud[q * 2 + half]
						mix(b, note(SHAKER, 0), at + half * step / 2, 0.055 * g * (0.85 + 0.15 * unit()))
				else:
					var soft: Array = [0.9, 0.35, 0.5, 0.8, 0.35, 0.5, 0.9, 0.45]
					var g: float = soft[q]
					mix(b, note(SHAKER, 0), at, 0.06 * g * (0.85 + 0.15 * unit()))
				# Woodblock, three then two.
				if sea:
					var three := bar_no % 2 == 0 and (q == 0 or q == 3 or q == 6)
					var two := bar_no % 2 == 1 and (q == 2 or q == 4)
					if three or two:
						mix(b, note(BLOCK, 0), at, 0.09)
		if abort:
			return PackedByteArray()
		var m := 0.0
		for i in n:
			var v := absf(b[i])
			if v > m:
				m = v
		var gain := 0.8 / maxf(m, 0.000001) * 32767.0
		var out := PackedByteArray()
		out.resize(n * 2)
		for i in n:
			out.encode_s16(i * 2, int(b[i] * gain))
		return out
