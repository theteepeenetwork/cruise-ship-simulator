extends Control
# A sound board for scripts/audio.gd: a button for every effect, the three scenes, and the
# volume controls. It uses its own settings file, so it will not change the game's volumes.
# Run:   godot --path . res://tests/audio_preview.tscn
#        add  -- --smoke  to start muted, try everything once and quit (a check for errors).

const GameAudio = preload("res://scripts/audio.gd")

var audio: Node
var status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var smoke := OS.get_cmdline_user_args().has("--smoke")
	audio = GameAudio.new()
	audio.settings_path = "user://audio_preview_settings.cfg"
	add_child(audio)
	audio.setup()
	if smoke:
		AudioServer.set_bus_mute(0, true)

	var page := VBoxContainer.new()
	page.position = Vector2(24, 20)
	page.add_theme_constant_override("separation", 14)
	add_child(page)
	status = Label.new()
	page.add_child(status)

	var grid := GridContainer.new()
	grid.columns = 4
	page.add_child(grid)
	for sound: String in GameAudio.SOUNDS:
		var b := Button.new()
		b.text = sound
		b.custom_minimum_size = Vector2(150, 34)
		b.pressed.connect(audio.play.bind(sound))
		grid.add_child(b)
	for extra: String in ["gull", "clank"]:
		var b := Button.new()
		b.text = extra + " (harbour)"
		b.custom_minimum_size = Vector2(150, 34)
		b.pressed.connect(audio.play.bind(extra))
		grid.add_child(b)

	var scenes := HBoxContainer.new()
	page.add_child(scenes)
	for scene: String in ["port", "sea", "none"]:
		var b := Button.new()
		b.text = "Scene: " + scene
		b.custom_minimum_size = Vector2(150, 34)
		b.pressed.connect(audio.set_scene.bind(scene))
		scenes.add_child(b)
	var music := CheckBox.new()
	music.text = "Music"
	music.button_pressed = audio.is_music_enabled()
	music.toggled.connect(audio.set_music_enabled)
	scenes.add_child(music)

	page.add_child(audio.make_controls())

	if smoke:
		await audio.generated
		for sound: String in GameAudio.SOUNDS:
			audio.play(sound)
		for scene: String in ["port", "sea", "port", "none", "sea"]:
			audio.set_scene(scene)
			await get_tree().create_timer(0.7).timeout
		audio.set_music_enabled(false)
		await get_tree().create_timer(0.3).timeout
		audio.set_music_enabled(true)
		print("AUDIO PREVIEW SMOKE: DONE")
		get_tree().quit()


func _process(_delta: float) -> void:
	if audio.is_generated():
		status.text = "Ready. Made in %d ms up front and %d ms in the background. Scene: %s" % [audio.setup_msec, audio.background_msec, audio.get_scene()]
	else:
		status.text = "Still making the longer sounds..."
