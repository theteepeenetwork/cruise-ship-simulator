extends SceneTree
# Headless test for scripts/audio.gd. Nobody can listen in a test, so it measures instead:
# lengths, levels, clicks at the ends, loop seams, the two notes of the chime, rate limits,
# settings and the volume controls.
# Run:   godot --headless --path . -s tests/test_audio.gd
# Add    -- --dump    to also write every sound as a WAV file into ../audio_dump (next to the
# project folder, not in it) so a person can listen to them.

const GameAudio = preload("res://scripts/audio.gd")

const TEST_SETTINGS := "user://test_audio_settings.cfg"

# name -> [shortest, longest] in seconds
const ONE_SHOTS := {"chime": [1.0, 1.5], "build": [0.1, 0.5], "paint": [0.02, 0.12], "bulldoze": [0.3, 1.0],
	"error": [0.2, 0.6], "click": [0.02, 0.1], "money": [0.4, 1.0], "spend": [0.2, 0.6],
	"complaint1": [0.3, 0.9], "complaint2": [0.3, 0.9], "complaint3": [0.3, 0.9], "happy": [0.4, 1.2],
	"gong": [2.5, 4.0], "horn": [1.5, 2.2], "lift": [0.4, 1.2], "fanfare": [1.2, 1.9], "sad": [1.2, 2.0],
	"splash": [0.4, 1.2], "gull1": [0.8, 2.0], "gull2": [0.8, 2.0], "gull3": [0.8, 2.0], "clank": [0.8, 2.0],
	"clunk": [0.6, 1.3], "ratchet": [0.8, 1.4], "sneeze": [0.7, 1.3], "cure": [0.6, 1.3], "sing1": [1.2, 2.2], "sing2": [1.2, 2.2],
	"whistle": [0.5, 1.1], "ting": [0.9, 1.8], "thunder": [2.4, 4.0],
	"charter": [0.8, 1.5], "charter_won": [1.0, 1.8], "spa": [1.0, 2.0], "dinner": [1.0, 1.9], "fireworks": [2.8, 3.8]}
# The effects for breakdowns, the lurgy, rowdy passengers, Suites and the weather. They were added after the rest and
# a bad cruise sets all of them off at once, so each one has a long gap of its own.
const LATER_SOUNDS: Array[String] = ["clunk", "ratchet", "sneeze", "cure", "sing", "whistle", "ting", "thunder"]
const LOOPS := {"amb_port": [10.0, 40.0], "amb_sea": [10.0, 40.0], "music_port": [24.0, 60.0], "music_sea": [24.0, 60.0]}

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	run()


# One channel of a stream as floats between -1 and 1.
func samples(stream: AudioStreamWAV, channel := 0) -> PackedFloat32Array:
	var data := stream.data
	var width := 4 if stream.stereo else 2
	var out := PackedFloat32Array()
	out.resize(data.size() / width)
	for i in out.size():
		out[i] = data.decode_s16(i * width + channel * 2) / 32768.0
	return out


# How much of one frequency there is in a stretch of sound.
func goertzel(x: PackedFloat32Array, from: int, to: int, hz: float, rate: int) -> float:
	var k := 2.0 * cos(TAU * hz / rate)
	var s1 := 0.0
	var s2 := 0.0
	for i in range(from, to):
		var s0 := x[i] + k * s1 - s2
		s2 = s1
		s1 = s0
	return sqrt(maxf(0.0, s1 * s1 + s2 * s2 - k * s1 * s2)) / (to - from)


func landing(a: Node, sound: String) -> Dictionary:
	# How a sound lands at the speaker, in dB below full scale: its tallest sample, its level over its whole length and over its
	# loudest tenth of a second, each times its LEVEL. With how long it lasts, how far off centre it sits and how many samples clip.
	var x := samples(a.get_stream(sound))
	var m := measure(x)
	var key: String = sound if GameAudio.LEVEL.has(sound) else sound.left(sound.length() - 1)      # complaint1 plays at complaint's level
	var level: float = float(GameAudio.LEVEL.get(key, 0.6))
	var acc := 0.0
	var most := 0.0
	var sum := 0.0
	for i in x.size():
		sum += x[i]
		acc += x[i] * x[i]
		if i >= 3200:
			acc -= x[i - 3200] * x[i - 3200]
		most = maxf(most, acc)
	var held: float = sqrt(most / minf(3200.0, float(x.size())))
	return {"peak": linear_to_db(float(m["peak"]) * level), "rms": linear_to_db(float(m["rms"]) * level), "held": linear_to_db(held * level),
		"secs": float(x.size()) / 32000.0, "dc": sum / maxf(1.0, float(x.size())), "clipped": int(m["clipped"])}


func measure(x: PackedFloat32Array) -> Dictionary:
	var peak := 0.0
	var sum := 0.0
	var clipped := 0
	var jump := 0.0
	for i in x.size():
		var v := absf(x[i])
		peak = maxf(peak, v)
		sum += v * v
		if v >= 0.9999:
			clipped += 1
		if i > 0:
			jump = maxf(jump, absf(x[i] - x[i - 1]))
	return {"peak": peak, "rms": sqrt(sum / maxi(1, x.size())), "clipped": clipped, "jump": jump}


func run() -> void:
	# A settings file that already holds somebody else's section.
	var other := ConfigFile.new()
	other.set_value("video", "fullscreen", true)
	other.save(TEST_SETTINGS)

	var a: Node = GameAudio.new()
	a.settings_path = TEST_SETTINGS
	root.add_child(a)
	a.setup()
	print("setup() took %d ms" % a.setup_msec)
	check(a.setup_msec < 150, "setup: returns in under 150 ms (%d ms)" % a.setup_msec)
	for bus: String in ["Music", "SFX", "Ambience"]:
		var at := AudioServer.get_bus_index(bus)
		check(at != -1 and AudioServer.get_bus_send(at) == &"Master", "setup: bus %s exists and feeds Master" % bus)
	check(a.get_stream("chime") != null and a.get_stream("build") != null and a.get_stream("click") != null,
		"setup: the chime, build and click sounds exist the moment setup() returns")
	check(is_equal_approx(a.get_volume("master"), 0.8) and is_equal_approx(a.get_volume("music"), 0.45)
		and is_equal_approx(a.get_volume("sfx"), 0.8) and is_equal_approx(a.get_volume("ambience"), 0.5) and not a.is_muted(),
		"settings: defaults are master 0.8, music 0.45, effects 0.8, background 0.5, not muted")

	# Asked for before they exist: scene and a late sound.
	a.set_scene("port")
	a.play("gong")

	var waited := 0
	while not a.is_generated() and waited < 60000:
		await process_frame
		waited = Time.get_ticks_msec()
	check(a.is_generated(), "generation: everything is ready (background thread took %d ms)" % a.background_msec)
	print("background generation took %d ms" % a.background_msec)
	check(a.background_msec < 8000, "generation: the background work takes a few seconds at most")
	check(int(a.played.get("gong", 0)) == 1, "play: a sound asked for before it existed plays once it does")

	# ---------------------------------------------------------------- every sound
	print("%-12s %7s %6s %6s" % ["sound", "seconds", "peak", "rms"])
	for name: String in a.stream_names():
		var stream: AudioStreamWAV = a.get_stream(name)
		if stream == null:
			check(false, "%s: exists" % name)
			continue
		var looped := LOOPS.has(name)
		var limits: Array = LOOPS[name] if looped else ONE_SHOTS.get(name, [0.0, 0.0])
		var x := samples(stream)
		var secs := float(x.size()) / stream.mix_rate
		var m := measure(x)
		var peak: float = m["peak"]
		var rms: float = m["rms"]
		var jump: float = m["jump"]
		print("%-12s %7.2f %6.3f %6.3f" % [name, secs, peak, rms])
		check(stream.format == AudioStreamWAV.FORMAT_16_BITS and stream.mix_rate == 32000, "%s: 16-bit at 32 kHz" % name)
		check(secs >= float(limits[0]) and secs <= float(limits[1]), "%s: lasts %.2f s (expected %.2f to %.2f)" % [name, secs, limits[0], limits[1]])
		if stream.stereo:
			var right := measure(samples(stream, 1))
			peak = maxf(peak, float(right["peak"]))
			check(float(right["rms"]) > 0.01 and int(right["clipped"]) == 0, "%s: the right channel is alive and unclipped" % name)
		check(peak >= 0.2 and peak <= 0.95, "%s: peak %.3f is between 0.2 and 0.95" % [name, peak])
		check(rms > 0.005 and not is_nan(rms) and int(m["clipped"]) == 0, "%s: not silent, not NaN, never clipped" % name)
		if looped:
			check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_begin == 0 and stream.loop_end == x.size(),
				"%s: loops forward over its whole length" % name)
			for ch in (2 if stream.stereo else 1):
				var y := samples(stream, ch)
				var gap := absf(y[0] - y[y.size() - 1])
				check(gap <= float(measure(y)["jump"]), "%s: channel %d joins up at the loop point (step %.4f, largest inside %.4f)" % [name, ch, gap, measure(y)["jump"]])
		else:
			check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s: does not loop" % name)
			check(absf(x[0]) < 0.01 and absf(x[1]) < 0.05, "%s: starts from silence, so no click" % name)
			check(absf(x[x.size() - 1]) < 0.01 and absf(x[x.size() - 2]) < 0.02, "%s: ends in silence, so no click" % name)
			check(jump < 0.9, "%s: no jump between neighbouring samples bigger than %.2f" % [name, jump])
	check(a.get_stream("complaint") == a.get_stream("complaint1") and a.get_stream("complaint3") != null
		and a.get_stream("complaint4") == null and a.get_stream("kazoo") == null, "streams: three complaints, and unknown names give null")

	# ---------------------------------------------------------------- BING BONG
	var chime := samples(a.get_stream("chime"))
	var bing_g := goertzel(chime, 640, 11520, 783.99, 32000)  # 0.02 to 0.36 s
	var bing_eb := goertzel(chime, 640, 11520, 622.25, 32000)
	var bong_g := goertzel(chime, 14400, 30000, 783.99, 32000)  # 0.45 s onwards
	var bong_eb := goertzel(chime, 14400, 30000, 622.25, 32000)
	check(bing_g > bing_eb * 5.0, "chime: BING is a G5 (%.4f of 784 Hz against %.4f of 622 Hz)" % [bing_g, bing_eb])
	check(bong_eb > bong_g * 2.0, "chime: BONG is an E flat 5 (%.4f of 622 Hz against %.4f of 784 Hz)" % [bong_eb, bong_g])
	for wrong: float in [659.26, 523.25, 698.46, 880.0]:
		check(goertzel(chime, 640, 11520, wrong, 32000) < bing_g * 0.2 and goertzel(chime, 14400, 30000, wrong, 32000) < bong_eb * 0.2,
			"chime: and neither note is %d Hz" % int(wrong))
	var early := measure(chime.slice(0, 12800))
	var late := measure(chime.slice(32000, chime.size()))
	check(float(late["rms"]) < float(early["rms"]) * 0.25 and float(late["rms"]) > 0.001, "chime: rings on quietly after the second note")

	# ---------------------------------------------------------------- rate limits
	a.played.clear()
	a.clock_override = 100.0
	for i in 5:
		a.play("complaint")
	check(int(a.played.get("complaint", 0)) == 1, "limits: five complaints at once play as one")
	a.clock_override = 101.0
	a.play("complaint")
	check(int(a.played["complaint"]) == 1, "limits: still one a second later")
	a.clock_override = 101.3
	a.play("complaint")
	check(int(a.played["complaint"]) == 2, "limits: and a second one after 1.3 s")
	a.clock_override = 200.0
	a.play("build")
	a.clock_override = 200.03
	a.play("build")
	a.clock_override = 200.07
	a.play("build")
	check(int(a.played.get("build", 0)) == 2, "limits: build plays again after 0.07 s but not after 0.03 s")
	a.play("chime")
	a.clock_override = 201.0
	a.play("chime")
	a.clock_override = 201.6
	a.play("chime", 0.5)
	check(int(a.played.get("chime", 0)) == 2, "limits: the chime waits 1.5 s between announcements")
	a.clock_override = 300.0
	for i in 40:
		a.play("click")
		a.play("money")
		a.clock_override += 0.2
	check(int(a.played.get("click", 0)) == 40 and int(a.played.get("money", 0)) == 40, "play: forty clicks and forty coins in a row all start (the pool copes)")
	a.play("kazoo")
	a.play("")
	check(not a.played.has("kazoo") and not a.played.has(""), "play: unknown names are ignored")
	# ---------------------------------------------------------------- the newer effects: heard, but not a racket
	for name: String in LATER_SOUNDS:
		check(GameAudio.SOUNDS.has(name) and float(GameAudio.MIN_GAP.get(name, 0.0)) >= 3.0 and float(GameAudio.LEVEL.get(name, 1.0)) <= 0.7,
			"later: \"%s\" waits at least 3 s between plays (%.0f s) and is no louder than the gong" % [name, float(GameAudio.MIN_GAP.get(name, 0.0))])
	a.played.clear()
	a.clock_override = 400.0
	for i in 12:      # an outbreak: twelve passengers go green inside a minute
		a.play("sneeze")
		a.clock_override += 1.5
	check(int(a.played.get("sneeze", 0)) == 1, "later: twelve sneezes in eighteen seconds play as one")
	a.clock_override = 430.0
	a.play("sneeze")
	check(int(a.played.get("sneeze", 0)) == 2, "later: and a second one half a minute after the first")
	# The worst minute of a bad cruise: every system firing once a second for sixty seconds.
	a.played.clear()
	a.clock_override = 500.0
	for i in 60:
		for name: String in LATER_SOUNDS:
			a.play(name)
		a.clock_override += 1.0
	var racket := 0
	for name: String in LATER_SOUNDS:
		racket += int(a.played.get(name, 0))
	check(int(a.played.get("clunk", 0)) == 15 and int(a.played.get("sing", 0)) == 5 and int(a.played.get("whistle", 0)) == 8
		and int(a.played.get("sneeze", 0)) == 3 and int(a.played.get("thunder", 0)) == 3,
		"later: asked 60 times each in a minute, the clunk plays 15 times, the whistle 8, the singing 5, the sneeze and the thunder 3")
	check(racket <= 80, "later: 480 requests in a minute become %d sounds, not much more than one a second" % racket)
	# The same minute, sound by sound: each plays once at the start and then once every gap, and no oftener.
	var each := ""
	var each_ok := true
	for name: String in LATER_SOUNDS:
		var want: int = 1 + int(floor(59.0 / float(GameAudio.MIN_GAP[name])))
		each += "%s %d, " % [name, int(a.played.get(name, 0))]
		if int(a.played.get(name, 0)) != want:
			each_ok = false
	check(each_ok and int(a.played.get("ratchet", 0)) == 15 and int(a.played.get("cure", 0)) == 10 and int(a.played.get("ting", 0)) == 20, "later: every one of the eight keeps to its own gap (%s)" % each.trim_suffix(", "))
	# How loud each lands at the speaker: the tallest sample times its level, and the loudest tenth of a second.
	# None may clip, none may land harder than the gong (0.9 at its tallest), and held loudness stays under the ship's horn.
	var loud := ""
	var loud_ok := true
	for name: String in ["clunk", "ratchet", "sneeze", "cure", "sing1", "sing2", "whistle", "ting", "thunder"]:
		var x := samples(a.get_stream(name))
		var m := measure(x)
		var level: float = float(GameAudio.LEVEL.get("sing" if name.begins_with("sing") else name, 0.6))
		var acc := 0.0
		var most := 0.0
		for i in x.size():
			acc += x[i] * x[i]
			if i >= 3200:
				acc -= x[i - 3200] * x[i - 3200]
			most = maxf(most, acc)
		var held: float = sqrt(most / 3200.0) * level
		loud += "%s %.2f/%.2f, " % [name, float(m["peak"]) * level, held]
		if int(m["clipped"]) > 0 or float(m["peak"]) * level > 0.65 or held > 0.3:
			loud_ok = false
	check(loud_ok, "later: none clips, lands above 0.65 at its tallest or holds above 0.3 for a tenth of a second (%s)" % loud.trim_suffix(", "))
	# The newest by numbers, against the first set (the one people liked): how hard each lands at the speaker (its tallest sample, its
	# level over the whole sound and over its loudest tenth of a second, each times LEVEL), within 3 dB of what that set spans. The two
	# ticks (click, paint) and the two that are meant to be the loudest things aboard (gong, horn) are left out of the span, so it is not
	# as wide as the whole ship. And none clips, none leans off centre (DC), none goes on for more than four seconds.
	var span := {"peak": [0.0, -200.0], "rms": [0.0, -200.0], "held": [0.0, -200.0]}
	for name: String in ["chime", "build", "bulldoze", "error", "money", "spend", "complaint1", "complaint2", "complaint3", "happy", "lift", "fanfare", "sad", "splash", "gull1", "gull2", "gull3", "clank"]:
		var first: Dictionary = landing(a, name)
		for k in span:
			span[k] = [minf(float(span[k][0]), float(first[k])), maxf(float(span[k][1]), float(first[k]))]
	var numbers := ""
	var numbers_ok := true
	for name: String in ["charter", "charter_won", "spa", "dinner", "fireworks", "thunder"]:
		var newer: Dictionary = landing(a, name)
		numbers += "%s %.0f/%.0f/%.0f dB %.1fs, " % [name, float(newer["peak"]), float(newer["rms"]), float(newer["held"]), float(newer["secs"])]
		for k in span:
			if float(newer[k]) < float(span[k][0]) - 3.0 or float(newer[k]) > float(span[k][1]) + 3.0:
				numbers_ok = false
		if int(newer["clipped"]) > 0 or absf(float(newer["dc"])) > 0.005 or float(newer["secs"]) > 4.0:
			numbers_ok = false
	check(numbers_ok, "newest: each lands within 3 dB of the first set's span (peak %.0f to %.0f dB, level %.0f to %.0f, loudest tenth of a second %.0f to %.0f), unclipped, centred and under 4 s (%s)" % [
		float(span["peak"][0]), float(span["peak"][1]), float(span["rms"][0]), float(span["rms"][1]), float(span["held"][0]), float(span["held"][1]), numbers.trim_suffix(", ")])
	check(a.get_stream("sing") == a.get_stream("sing1") and a.get_stream("sing2") != null and a.get_stream("sing3") == null
		and a.get_stream("sing1").data != a.get_stream("sing2").data, "later: there are two tuneless songs, and they are different")
	# What each one is, as far as arithmetic can tell.
	var ting := samples(a.get_stream("ting"))
	check(goertzel(ting, 320, 16000, 2637.0, 32000) > goertzel(ting, 320, 16000, 1318.5, 32000) * 20.0
		and goertzel(ting, 320, 16000, 2637.0, 32000) > goertzel(ting, 320, 16000, 880.0, 32000) * 20.0, "ting: one high clear note, an E7")
	var pea := samples(a.get_stream("whistle"))
	var pea_hi := goertzel(pea, 6400, 16000, 2230.0, 32000)
	check(pea_hi > goertzel(pea, 6400, 16000, 1000.0, 32000) * 10.0 and pea_hi > goertzel(pea, 6400, 16000, 500.0, 32000) * 10.0, "whistle: a whistle, up at 2.2 kHz")
	check(float(measure(pea.slice(3700, 5200))["rms"]) < float(measure(pea.slice(6400, 16000))["rms"]) * 0.2, "whistle: two blasts with a breath between them")
	var rumble := samples(a.get_stream("thunder"))
	var low := 0.0
	var high := 0.0
	for hz: float in [40.0, 60.0, 80.0, 100.0, 120.0]:
		low += goertzel(rumble, 3200, 64000, hz, 32000)
	for hz: float in [1500.0, 2000.0, 3000.0, 4000.0, 6000.0]:
		high += goertzel(rumble, 3200, 64000, hz, 32000)
	check(low > high * 20.0, "thunder: a rumble, nearly all of it below 150 Hz")
	var song := samples(a.get_stream("sing1"))
	var in_tune := 0
	for hz: float in [196.0, 220.0, 246.94, 261.63, 293.66, 329.63]:      # G major, where a singer would be
		if goertzel(song, 0, song.size(), hz, 32000) > float(measure(song)["rms"]) * 0.25:
			in_tune += 1
	check(in_tune == 0, "sing: tuneless, with nothing held on a note of the scale")
	var bell := samples(a.get_stream("ratchet"))
	check(goertzel(bell, 15400, 26000, 1568.0, 32000) > goertzel(bell, 1000, 14000, 1568.0, 32000) * 4.0, "ratchet: the clicks come first and the bell (a G6) after")
	var nurse := samples(a.get_stream("cure"))
	check(goertzel(nurse, 0, 3500, 987.77, 32000) > goertzel(nurse, 0, 3500, 1975.5, 32000) * 3.0
		and goertzel(nurse, 7100, 20000, 1975.5, 32000) > goertzel(nurse, 7100, 20000, 987.77, 32000) * 3.0, "cure: the notes go up, from a B5 to the B above")
	var choo := samples(a.get_stream("sneeze"))
	check(float(measure(choo.slice(13200, 20000))["rms"]) > float(measure(choo.slice(0, 12000))["rms"]) * 1.5, "sneeze: the CHOO is louder than the two ahs before it")
	var drop := samples(a.get_stream("clunk"))
	check(float(measure(drop.slice(0, 3200))["rms"]) > float(measure(drop.slice(16000, drop.size()))["rms"]) * 4.0, "clunk: a thump first, and something small rolling away after")
	a.clock_override = -1.0
	for name: String in GameAudio.SOUNDS:
		check(GameAudio.MIN_GAP.has(name) and GameAudio.LEVEL.has(name) and a.get_stream(name) != null, "play: \"%s\" is a real sound with a gap and a level" % name)

	# ---------------------------------------------------------------- scenes
	for scene: String in ["sea", "port", "none", "sea", "nonsense"]:
		a.set_scene(scene)
		for i in 5:
			await process_frame
	check(a.get_scene() == "none", "scene: an unknown scene counts as none")
	a.set_scene("sea")
	check(a.get_scene() == "sea", "scene: set_scene remembers the scene")

	# ---------------------------------------------------------------- settings
	a.set_volume("music", 0.3)
	a.set_volume("sfx", 2.0)
	a.set_volume("ambience", 0.0)
	a.set_volume("tuba", 0.9)
	a.set_muted(true)
	a.set_music_enabled(false)
	check(is_equal_approx(a.get_volume("music"), 0.3) and is_equal_approx(a.get_volume("sfx"), 1.0) and a.get_volume("ambience") == 0.0
		and a.get_volume("tuba") == 0.0, "settings: volumes are clamped to 0..1 and unknown buses ignored")
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience")) <= -79.0, "settings: volume 0 is silent")
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")) == 0.0, "settings: volume 1 is 0 dB")
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	check(music_db < -15.0 and music_db > -30.0, "settings: volume 0.3 is a sensible %.1f dB" % music_db)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")) and a.is_muted(), "settings: mute mutes the Master bus")
	var saved := ConfigFile.new()
	check(saved.load(TEST_SETTINGS) == OK and is_equal_approx(float(saved.get_value("audio", "music", -1.0)), 0.3)
		and bool(saved.get_value("audio", "muted", false)) and not bool(saved.get_value("audio", "music_on", true)),
		"settings: every change is written to the file at once")
	check(bool(saved.get_value("video", "fullscreen", false)), "settings: and other sections of the file are left alone")

	# ---------------------------------------------------------------- controls
	var box: Control = a.make_controls()
	root.add_child(box)
	check(box is VBoxContainer and box.custom_minimum_size.x >= 280.0 and box.custom_minimum_size.x <= 320.0, "controls: a VBoxContainer about 300 px wide")
	var mute: CheckBox = box.get_node_or_null("Mute")
	check(mute != null and mute.text == "Mute" and mute.button_pressed, "controls: a Mute box, ticked because sound is muted")
	var labels := {"master": "Everything", "music": "Music", "sfx": "Effects", "ambience": "Sea & harbour"}
	for key: String in labels:
		var row: Node = box.get_node_or_null("Row_" + key)
		var slider: HSlider = null
		var label: Label = null
		if row != null:
			slider = row.get_node_or_null("Slider_" + key)
			label = row.get_child(0) as Label
		check(slider != null and label != null and label.text == str(labels[key]) and is_equal_approx(slider.value, a.get_volume(key))
			and slider.min_value == 0.0 and slider.max_value == 1.0, "controls: \"%s\" slider shows the current volume" % labels[key])
	if mute != null:
		mute.button_pressed = false
		check(not a.is_muted() and not AudioServer.is_bus_mute(0), "controls: unticking Mute unmutes")
	var music_slider: HSlider = box.get_node_or_null("Row_music/Slider_music")
	if music_slider != null:
		music_slider.value = 0.62
		check(is_equal_approx(a.get_volume("music"), 0.62), "controls: dragging the Music slider sets the music volume")
	box.queue_free()

	# ---------------------------------------------------------------- a second session
	a.queue_free()
	await process_frame
	await process_frame
	var b: Node = GameAudio.new()
	b.settings_path = TEST_SETTINGS
	root.add_child(b)
	b.setup()
	check(is_equal_approx(b.get_volume("music"), 0.62) and is_equal_approx(b.get_volume("sfx"), 1.0) and b.get_volume("ambience") == 0.0
		and not b.is_muted() and not b.is_music_enabled(), "settings: the next session starts with the saved settings")
	b.set_muted(true)
	var c: Node = GameAudio.new()
	c.settings_path = TEST_SETTINGS
	root.add_child(c)
	c.setup()
	check(c.is_muted() and AudioServer.is_bus_mute(0), "settings: including mute")
	var t0 := Time.get_ticks_msec()
	root.remove_child(b)
	root.remove_child(c)
	b.queue_free()
	c.queue_free()
	check(Time.get_ticks_msec() - t0 < 3000, "cleanup: taking the node out of the tree mid-generation stops the thread promptly (%d ms)" % (Time.get_ticks_msec() - t0))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	check(not FileAccess.file_exists(TEST_SETTINGS), "cleanup: the test settings file is gone")

	if OS.get_cmdline_user_args().has("--dump"):
		await dump()

	await process_frame
	await process_frame
	print("AUDIO: %s" % ["PASS" if failed == 0 else "FAIL (%d)" % failed])
	quit(0 if failed == 0 else 1)


# Write every sound to ../audio_dump as WAV, for listening to.
func dump() -> void:
	var folder := ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join("audio_dump")
	DirAccess.make_dir_recursive_absolute(folder)
	var a: Node = GameAudio.new()
	a.settings_path = TEST_SETTINGS
	root.add_child(a)
	a.setup()
	while not a.is_generated():
		await process_frame
	var written := 0
	for name: String in a.stream_names():
		var stream: AudioStreamWAV = a.get_stream(name)
		if stream != null and stream.save_to_wav(folder.path_join(name + ".wav")) == OK:
			written += 1
	root.remove_child(a)
	a.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	print("wrote %d WAV files to %s" % [written, folder])
