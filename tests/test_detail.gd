extends SceneTree
# Headless test for scripts/detail.gd: when automatic goes simple, that it stays there, and what is remembered.
# Run:  godot --headless --path . -s tests/test_detail.gd

const Detail = preload("res://scripts/detail.gd")
const PATH := "user://test_detail.cfg"

var failed := 0


func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func fresh():
	Detail.tripped = false
	var d = Detail.new()
	d.path = PATH
	d.up = Detail.WARM_UP
	return d


func run(d, delta: float, seconds: float, looking: bool = true) -> void:
	for i in int(ceil(seconds / delta)):
		d.frame(delta, looking)


func _init() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var d = fresh()
	run(d, 1.0 / 60.0, 60.0)
	run(d, 1.0 / 40.0, 60.0)
	check(not d.low(), "a minute at 60 frames a second and a minute at 40 change nothing")
	run(d, 1.0 / 20.0, 2.0)
	run(d, 1.0 / 60.0, 1.2)
	run(d, 1.0 / 20.0, 2.0)
	check(not d.low(), "two slow seconds, a good one and two more slow ones are not three running")
	d = fresh()
	run(d, 1.0 / 20.0, 3.5)
	check(d.low() and d.label().contains("simple"), "three slow seconds running and it goes simple, and says so")
	run(d, 1.0 / 120.0, 120.0)
	check(d.low(), "and does not flap back, however fast it then runs")
	var again = Detail.new()
	check(again.low(), "nor when a new game is started")
	d.choose(Detail.FULL)
	check(not d.low(), "the switch can overrule it")
	run(d, 1.0 / 10.0, 30.0)
	check(not d.low(), "and Everything means everything, however slow")
	d = fresh()
	run(d, 1.0 / 20.0, 30.0, false)
	check(not d.low(), "a window nobody is looking at does not count")
	for i in 20:
		d.frame(0.9, true)
	check(not d.low(), "nor do hiccups of most of a second")
	d.up = 0.0
	run(d, 1.0 / 10.0, Detail.WARM_UP - 1.0)
	check(not d.low(), "nor does warming up")
	check(Detail.slow_for(60.0) == Detail.SLOW and Detail.slow_for(-1.0) == Detail.SLOW and Detail.slow_for(120.0) == Detail.SLOW and Detail.slow_for(30.0) > 1.0 / 30.0, "a screen that only manages thirty a second is not held against the computer")
	d.watching = false
	d.up = 99.0
	run(d, 1.0 / 10.0, 30.0)
	check(not d.low(), "and a staged ship is never judged")

	# ---- the settings file
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", 0.4)
	cfg.set_value("guide", "done", true)
	cfg.save(PATH)
	d = fresh()
	d.read()
	check(d.mode == Detail.AUTO, "a settings file from before the switch reads as automatic")
	d.choose(d.next())
	d.choose(d.next())
	check(d.mode == Detail.SIMPLE and d.low(), "round the switch twice is simple")
	var e = fresh()
	e.read()
	check(e.mode == Detail.SIMPLE, "and it is remembered")
	cfg = ConfigFile.new()
	cfg.load(PATH)
	check(is_equal_approx(float(cfg.get_value("audio", "master", 0.0)), 0.4) and bool(cfg.get_value("guide", "done", false)), "without disturbing the sound or the tour")
	cfg.set_value("detail", "mode", 7)
	cfg.save(PATH)
	e.read()
	check(e.mode == Detail.AUTO, "nonsense in the file reads as automatic")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Detail.tripped = false
	print("")
	print("DETAIL: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
