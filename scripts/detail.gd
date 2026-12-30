extends RefCounted
# Cruise Shipulator - how much of the show to put on, for computers that find it hard going.
#
# Three settings, on the Menu and remembered in the settings file: automatic (the usual), everything, and simple.
# Simple draws the people thirty times a second instead of on every frame, the sea fifteen, and leaves out most of the
# rain and spray and the trimmings (steam, ripples, flies). It never touches the rules or the dice: the same cruise
# comes out the same.
# Automatic starts with everything and goes simple after three slow seconds running, and then stays simple until the
# game is closed: a computer that has just been let off half the work will always look as if it could cope.

const SECTION := "detail"
const AUTO := "auto"
const FULL := "full"
const SIMPLE := "simple"
const MODES := [AUTO, FULL, SIMPLE]
const SLOW := 0.028            # a second whose frames averaged longer than this (under 36 a second) is a slow one
const SECONDS := 3             # and this many running is enough
const WARM_UP := 8.0           # the first seconds, while the sounds are being made and the pictures loaded, do not count
const HICCUP := 0.5            # one frame this long is the window being dragged or the lid being opened, not a slow computer

static var tripped := false    # automatic has gone simple: for the session, New game and all

var mode := AUTO
var path := "user://settings.cfg"
var watching := true           # off for tests, timings and pictures
var up := 0.0
var second_t := 0.0
var second_n := 0
var slow_run := 0
var slow := SLOW


func setup(args: PackedStringArray, staged: bool) -> void:
	if args.has("--silent"):
		path = "user://settings_silent.cfg"
	watching = not staged
	slow = slow_for(DisplayServer.screen_get_refresh_rate())
	if not staged:
		read()
	for a in args:
		if a.begins_with("--detail=") and MODES.has(a.get_slice("=", 1)):      # for pictures and timings; nothing is saved
			mode = a.get_slice("=", 1)


static func slow_for(hertz: float) -> float:
	# A television that only shows thirty pictures a second is not a slow computer. Unknown (-1) counts as an ordinary screen.
	return maxf(SLOW, 1.3 / hertz) if hertz > 0.0 else SLOW


func read() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var m := str(cfg.get_value(SECTION, "mode", AUTO))      # a file from before there was a switch has no such section
		mode = m if MODES.has(m) else AUTO


func choose(m: String) -> void:
	# The switch on the Menu. Read the file again first: the sounds and the tour keep their own sections in it.
	mode = m
	forget()
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, "mode", mode)
	cfg.save(path)


func next() -> String:
	return MODES[(MODES.find(mode) + 1) % MODES.size()]


func low() -> bool:
	return mode == SIMPLE or (mode == AUTO and tripped)


func forget() -> void:
	second_t = 0.0
	second_n = 0
	slow_run = 0


func frame(delta: float, looking: bool) -> void:
	# Once a frame, with the real time it took. Nobody looking (another window in front) means the system may well be holding us back.
	if not watching or tripped or mode != AUTO:
		return
	up += delta
	if up < WARM_UP:
		return
	if not looking or delta > HICCUP:
		forget()
		return
	second_t += delta
	second_n += 1
	if second_t < 1.0:
		return
	slow_run = slow_run + 1 if second_t / second_n > slow else 0
	second_t = 0.0
	second_n = 0
	if slow_run >= SECONDS:
		tripped = true


func label() -> String:
	if mode == AUTO:
		return "Detail: automatic (simple just now)" if tripped else "Detail: automatic"
	return "Detail: simple" if mode == SIMPLE else "Detail: everything"


static func tip() -> String:
	return "Simple leaves out most of the rain, the steam and the flies, for computers that would rather not. Automatic decides for itself, once. The cruise is the same either way."
