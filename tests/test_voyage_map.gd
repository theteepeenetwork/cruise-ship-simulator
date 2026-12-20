extends SceneTree
# Headless checks for the planner's click logic and signals (no rendering needed).
# Run:  godot --headless --path . -s tests/test_voyage_map.gd

const VoyageMap = preload("res://scripts/voyage_map.gd")
const Ports = preload("res://scripts/ports.gd")

var fails := 0
var got_confirm: Array = []
var got_unlock: Array = []
var got_cancel := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	var m: Control = VoyageMap.new()
	root.add_child(m)
	m.itinerary_confirmed.connect(func(s: Array) -> void: got_confirm = [s])
	m.unlock_requested.connect(func(id: String, cost: float) -> void: got_unlock = [id, cost])
	m.cancelled.connect(func() -> void: got_cancel += 1)
	check(not m.visible, "hidden until opened")
	var free: Array = Ports.free_ports()
	m.open(5000.0, free, 40, 60.0, ["flipflop_cay"])
	check(m.visible and m.mouse_filter == Control.MOUSE_FILTER_STOP, "open shows it and it stops the mouse")
	m._click_port("sangria_sands")
	check(m.get_stops() == ["flipflop_cay", "sangria_sands"], "clicking an unlocked port appends it")
	m._click_port("sangria_sands")
	check(m.get_stops() == ["flipflop_cay"], "clicking the last stop again removes it")
	m._click_port(Ports.HOME)
	check(m.get_stops() == ["flipflop_cay"], "clicking home does not add a stop")
	m._click_port("toga_major")
	check(m.get_stops() == ["flipflop_cay"] and m.btn_unlock.visible and m.btn_unlock.disabled, "locked port: unlock offered but too dear at $5,000")
	m._click_port("lilo_lagoon")
	check(m.btn_unlock.visible and not m.btn_unlock.disabled, "affordable locked port: unlock enabled")
	m.btn_unlock.pressed.emit()
	check(got_unlock == ["lilo_lagoon", 2500.0] and m.money == 5000.0, "unlock_requested emitted, money untouched")
	var now: Array = free.duplicate()
	now.append("lilo_lagoon")
	m.set_unlocked(now, 2500.0)
	check(not m.btn_unlock.visible and m.money == 2500.0, "set_unlocked refreshes the panel")
	m._click_port("lilo_lagoon")
	check(m.get_stops() == ["flipflop_cay", "lilo_lagoon"] and not m.btn_sail.disabled, "newly unlocked port can be added")
	m.btn_sail.pressed.emit()
	check(got_confirm == [["flipflop_cay", "lilo_lagoon"]], "itinerary_confirmed carries the stops")
	m.btn_undo.pressed.emit()
	check(m.get_stops() == ["flipflop_cay"], "undo removes the last stop")
	m.btn_clear.pressed.emit()
	check(m.get_stops().is_empty() and not m.btn_sail.disabled and m.btn_undo.disabled, "clear empties the route; nowhere cruise still sailable")
	for i in 3:
		m._click_port("flipflop_cay")
		m._click_port("sangria_sands")
	check(m.btn_sail.disabled and m.lbl_problem.text != "", "over-long route disables Set sail and shows why")
	got_confirm = []
	m._on_sail()
	check(got_confirm.is_empty(), "invalid route cannot be confirmed")
	m.open(5000.0, free, 80, 60.0, ["flipflop_cay"])
	check(m.btn_sail.disabled, "ship too big for a preselected stop disables Set sail")
	m._on_cancel()
	check(got_cancel == 1, "cancel emits cancelled")
	m.close()
	check(not m.visible, "close hides it")
	print("VOYAGE MAP TESTS: " + ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit()
