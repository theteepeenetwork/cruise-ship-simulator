extends SceneTree
# Headless test for scripts/guide.gd, the first-voyage tour.
# Run:  godot --headless --path . -s tests/test_guide.gd

const Guide = preload("res://scripts/guide.gd")

const SCREEN := Rect2(0, 0, 1280, 764)
const DT := 0.1

var failed := 0
var signals: Array = []        # every finished(skipped) received, in order
var layout_faults: Array = []  # filled by look() whenever the bubble is somewhere it should not be


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func words(text: String) -> int:
	return text.split(" ", false).size()


# The HUD as scripts/game.gd lays it out.
func hud() -> Dictionary:
	var t := {}
	var order := ["checkin", "cabins", "buffet", "toilet", "bar", "theatre", "shop", "pool", "mess", "desk", "boutique", "casino"]
	for i in order.size():
		t["build:" + str(order[i])] = Rect2(8.0 + 81.0 * i, 650, 79, 44)
	t["hire_steward"] = Rect2(262, 706, 96, 32)
	t["hire_cleaner"] = Rect2(406, 706, 96, 32)
	t["provisions"] = Rect2(680, 706, 82, 32)
	t["board"] = Rect2(1132, 706, 138, 32)
	t["speed"] = Rect2(1096, 4, 177, 32)
	t["info"] = Rect2(10, 742, 1260, 20)
	t["deck"] = Rect2(70, 284, 180, 120)
	t["gangway"] = Rect2(10, 344, 30, 30)
	t["tannoy"] = Rect2(620, 10, 315, 24)
	t["report"] = Rect2(340, 44, 600, 714)
	t["report_next"] = Rect2(550, 716, 180, 36)
	t["goals"] = Rect2(944, 4, 70, 32)
	t["menu"] = Rect2(1018, 4, 70, 32)
	return t


func state(extra: Dictionary = {}, rooms: Dictionary = {}) -> Dictionary:
	var s := {
		"phase": 0, "rooms": {"checkin": 0, "cabins": 0, "buffet": 0, "toilet": 0}, "beds": 0,
		"stewards": 0, "stewards_needed": 0, "cleaners": 0, "money": 20000.0, "tool": "",
		"forecast_net": 0.0, "stocked": false, "panel": "", "voyage": 0, "speed": 1, "day": 0,
	}
	for k in rooms:
		s["rooms"][k] = rooms[k]
	for k in extra:
		s[k] = extra[k]
	return s


func new_guide() -> Control:
	var g: Control = Guide.new()
	root.add_child(g)
	g.finished.connect(func(skipped: bool) -> void: signals.append(skipped))
	return g


# Tick once and check the bubble is where it is allowed to be.
func look(g: Control, s: Dictionary, t: Dictionary, dt: float = DT) -> void:
	g.tick(dt, s, t)
	if not g.is_showing():
		return
	var b: Rect2 = g.bubble_rect()
	var id: String = g.step_id()
	if not SCREEN.encloses(b):
		layout_faults.append("%s: bubble %s leaves the screen" % [id, b])
	var tr: Rect2 = g.target_rect()
	if tr.size.x > 0.0 and b.intersects(tr):
		layout_faults.append("%s: bubble %s covers its target %s" % [id, b, tr])
	for c in g.holder.get_children():
		if c is Control and c.visible:
			var r := Rect2(b.position + c.position, c.size)
			if not b.grow(0.5).encloses(r):
				layout_faults.append("%s: %s %s pokes out of the bubble %s" % [id, c.get_class(), r, b])
	if words(g.prompt_text()) > Guide.WORD_LIMIT:
		layout_faults.append("%s: prompt is %d words" % [id, words(g.prompt_text())])


func press(b: Button) -> void:
	b.pressed.emit()


func _init() -> void:
	var t := hud()

	# ---- the node itself
	var g := new_guide()
	check(g.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the root ignores the mouse, so clicks reach the game")
	check(g.holder.mouse_filter == Control.MOUSE_FILTER_IGNORE and g.lbl_text.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and g.lbl_hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and g.lbl_progress.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"the bubble's words ignore the mouse too")
	var takers := 0
	for c in g.holder.get_children():
		if c is Control and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			takers += 1
			if not (c is Button):
				takers += 100
	check(takers == 2, "only the two buttons take clicks")
	check(not g.is_active() and not g.visible and g.step_id() == "", "nothing shows before start()")
	g.tick(DT, state(), t)
	check(not g.is_showing(), "tick() before start() does nothing")

	# ---- the copy
	var longest := 0
	var worst := ""
	for k in Guide.COPY:
		var n := words(str(Guide.COPY[k]))
		if n > longest:
			longest = n
			worst = k
	for k in Guide.HINTS:
		var n := words(str(Guide.HINTS[k]))
		if n > longest:
			longest = n
			worst = "hint " + k
	check(longest <= 30, "no prompt is over 30 words (longest: %s, %d)" % [worst, longest])
	var ids: Array = []
	for st in Guide.STEPS:
		ids.append(st["id"])
		var id: String = st["id"]
		var has_copy: bool = Guide.COPY.has(id) or Guide.COPY.has(id + "_pick") or Guide.COPY.has(id + "_open") or Guide.COPY.has(id + "_good")
		if not has_copy:
			check(false, "step %s has copy" % id)
	check(str(Guide.COPY["cabins_pick"]).contains("FOUR") and str(Guide.COPY["cabins_pick"]).contains("cannot pay its way")
		and str(Guide.COPY["cabins_place"]).contains("Four blocks"), "the cabins prompt says plainly how many: four, or the ship cannot pay its way")

	# ---- the whole tour, in order
	var seen: Array = []
	var note := func() -> void:
		var id: String = g.step_id()
		if g.is_showing() and (seen.is_empty() or seen[seen.size() - 1] != id):
			seen.append(id)
	g.start()
	check(g.is_active() and g.visible, "start() switches it on")
	var s := state()
	look(g, s, t)
	note.call()
	check(g.step_id() == "welcome" and g.is_showing(), "it opens with the welcome")
	check(g.btn_main.visible and g.btn_main.text == "Show me the ropes" and g.btn_skip.visible and g.btn_skip.text == "Skip tour", "welcome offers 'Show me the ropes' and 'Skip tour'")
	check(g.counter() == "1 of 13", "the counter reads 1 of 13")
	for i in 400:
		look(g, s, t)
	check(g.step_id() == "welcome", "the welcome waits for its button")
	press(g.btn_main)
	look(g, s, t)
	note.call()
	check(g.step_id() == "checkin" and g.target_rect() == t["build:checkin"], "then check-in, pointing at its build button")
	check(not g.btn_main.visible and g.btn_skip.visible, "an action step has no Next button, only Skip")
	check(g.hint_text() == "", "no hint at first")
	s["tool"] = "checkin"
	look(g, s, t)
	check(g.target_rect() == t["deck"] and g.prompt_text() == Guide.COPY["checkin_place"], "with the tool in hand it points at the deck")
	var no_deck := t.duplicate()
	no_deck.erase("deck")
	look(g, s, no_deck)
	check(g.target_rect() == t["gangway"], "and at the gangway if no stretch of deck is suggested")
	for i in 260:
		look(g, s, t)
	check(g.hint_text() == Guide.HINTS["checkin"], "after 25 seconds stuck it adds one hint line")
	s = state({"tool": ""}, {"checkin": 1})
	look(g, s, t)
	note.call()
	check(g.step_id() == "cabins" and g.progress_text() == "Cabin Blocks: 0 of 4" and g.hint_text() == "", "check-in built: on to cabins, 0 of 4, hint gone")
	s["rooms"]["cabins"] = 2
	s["tool"] = "cabins"
	look(g, s, t)
	check(g.step_id() == "cabins" and g.progress_text() == "Cabin Blocks: 2 of 4", "two blocks is not enough: 2 of 4")
	s["rooms"]["cabins"] = 4
	look(g, s, t)
	note.call()
	check(g.step_id() == "buffet", "three blocks: on to the buffet")
	s["rooms"]["buffet"] = 1
	look(g, s, t)
	note.call()
	check(g.step_id() == "toilet" and g.target_rect() == t["build:toilet"], "then toilets, pointing at the Toilets button even with the cabins tool still held")
	s["tool"] = "toilet"
	look(g, s, t)
	check(g.target_rect() == t["deck"], "Toilets tool picked: it points at the deck")
	s["tool"] = ""
	s["rooms"]["toilet"] = 1
	look(g, s, t)
	note.call()
	check(g.step_id() == "bar" and g.target_rect() == t["build:bar"] and g.prompt_text().contains("Bar"), "then a Bar, because bored passengers want refunds")
	s["tool"] = "bar"
	look(g, s, t)
	check(g.target_rect() == t["deck"], "Bar tool picked: it points at the deck")
	s["tool"] = ""
	s["rooms"]["bar"] = 1
	s["stewards_needed"] = 2
	look(g, s, t)
	note.call()
	check(g.step_id() == "stewards" and g.prompt_text().contains("Hire 2 more") and g.progress_text() == "Stewards: 0 of 2", "stewards: two needed, none hired")
	s["stewards"] = 1
	look(g, s, t)
	check(g.step_id() == "stewards" and g.prompt_text().contains("Hire 1 more") and g.progress_text() == "Stewards: 1 of 2", "one hired, one to go")
	s["stewards"] = 2
	look(g, s, t)
	note.call()
	check(g.step_id() == "cleaner" and g.target_rect() == t["hire_cleaner"], "then a cleaner")
	s["cleaners"] = 1
	look(g, s, t)
	note.call()
	check(g.step_id() == "provisions" and g.target_rect() == t["provisions"], "then provisions, pointing at the button")
	s["panel"] = "provisions"
	look(g, s, t)
	check(g.is_showing() and g.prompt_text() == Guide.COPY["provisions_fill"] and g.target_rect() == Guide.PROV_AUTO, "panel open: it points at Auto-fill")
	var with_auto := t.duplicate()
	with_auto["provisions_auto"] = Rect2(500, 600, 300, 50)
	look(g, s, with_auto)
	check(g.target_rect() == Rect2(500, 600, 300, 50), "or wherever the game says Auto-fill is")
	s["stocked"] = true
	look(g, s, t)
	check(g.step_id() == "provisions" and g.prompt_text() == Guide.COPY["provisions_close"] and g.target_rect() == Guide.PROV_DONE, "stocked: it asks for the panel to be closed")
	s["panel"] = ""
	s["forecast_net"] = 412.0
	look(g, s, t)
	note.call()
	check(g.step_id() == "forecast" and g.target_rect() == t["info"] and g.prompt_text().contains("profit of $412"), "then the forecast, with praise for a profit")
	check(g.btn_main.visible and g.btn_main.text == "Got it", "the forecast has a Got it button")
	check(g.bubble_rect().end.y <= Guide.BOTTOM_HUD, "pointing at the info line, the bubble stays up on the deck")
	s["forecast_net"] = -300.0
	look(g, s, t)
	check(g.prompt_text() == Guide.COPY["forecast_bad"] and g.prompt_text().contains("another Cabin Block"), "a forecast loss says to build another cabin block")
	check(not g.btn_main.visible and g.target_rect() == t["build:cabins"], "and points at the Cabin Block button, with no button to wave it away")
	s["tool"] = "cabins"
	look(g, s, t)
	check(g.target_rect() == t["deck"] and g.prompt_text() == Guide.COPY["forecast_bad_place"], "cabins in hand: it points at the deck")
	s["tool"] = ""
	s["forecast_net"] = 412.0
	s["tool"] = "bar"
	look(g, s, t)
	check(g.prompt_text() == Guide.COPY["forecast_tool"], "a tool in hand hides the forecast, so it says to put it away")
	s["tool"] = ""
	press(g.btn_main)
	look(g, s, t)
	note.call()
	check(g.step_id() == "board" and g.target_rect() == t["board"] and g.counter() == "11 of 13", "then BOARD, 11 of 13")
	s["phase"] = 1
	s["voyage"] = 1
	look(g, s, t)
	note.call()
	check(g.step_id() == "sea_boarding" and g.is_showing() and g.target_rect() == t["tannoy"], "boarding: the tannoy prompt")
	check(g.bubble_rect().position.y >= Guide.TOP_BAR, "pointing at the top bar, the bubble sits below it")
	for i in 110:
		look(g, s, t)
	check(g.is_showing(), "it is still up after 11 seconds")
	for i in 15:
		look(g, s, t)
	check(not g.is_showing() and g.step_id() == "sea_speed", "and gone by itself after 12, waiting for the open sea")
	for i in 100:
		look(g, s, t)
	check(not g.is_showing(), "nothing more while boarding")
	s["phase"] = 2
	s["day"] = 1
	for i in 40:
		look(g, s, t)
	note.call()
	check(g.is_showing() and g.step_id() == "sea_speed" and g.target_rect() == t["speed"], "at sea: the speed buttons")
	press(g.btn_main)
	for i in 100:
		look(g, s, t)
	check(not g.is_showing() and g.step_id() == "sea_minds", "the next prompt waits for day 2")
	s["day"] = 2
	look(g, s, t)
	note.call()
	check(g.is_showing() and g.step_id() == "sea_minds", "day 2: click a passenger")
	s["panel"] = "event"
	look(g, s, t)
	check(not g.is_showing() and g.step_id() == "sea_minds", "it steps aside while an event popup is open")
	s["panel"] = ""
	look(g, s, t)
	check(g.is_showing(), "and comes back")
	press(g.btn_main)
	s["phase"] = 3
	for i in 50:
		look(g, s, t)
	check(not g.is_showing() and g.is_active(), "quiet while they disembark")
	s["phase"] = 4
	s["panel"] = "report"
	look(g, s, t)
	note.call()
	check(g.is_showing() and g.step_id() == "report_stars" and g.target_rect() == t["report"], "the report: stars first")
	check(not g.bubble_rect().intersects(t["report"]), "beside the report, not on it")
	press(g.btn_main)
	for i in 10:
		look(g, s, t)
	note.call()
	check(g.step_id() == "report_money" and g.is_showing(), "then profit and complaints")
	press(g.btn_main)
	for i in 10:
		look(g, s, t)
	note.call()
	check(g.step_id() == "report_wear" and g.prompt_text().contains("engineer"), "then a word about wear and the engineer")
	press(g.btn_main)
	for i in 10:
		look(g, s, t)
	note.call()
	check(g.step_id() == "report_decks" and g.prompt_text().contains("another deck on top") and g.prompt_text().contains("bigger ship"), "then more decks, and a bigger ship")
	check(g.target_rect() == t["report"] and not g.bubble_rect().intersects(t["report"]), "still beside the report")
	press(g.btn_main)
	for i in 10:
		look(g, s, t)
	note.call()
	check(g.step_id() == "farewell" and g.prompt_text() == "That's the tour. The ship is yours, Captain.", "then the farewell")
	check(g.target_rect() == t["report_next"] and not g.bubble_rect().intersects(t["report"]), "pointing at the continue button from beside the report")
	check(signals.is_empty(), "no finished signal yet")
	press(g.btn_main)
	check(signals == [false], "finished(false) at the end of the tour")
	check(not g.is_active() and not g.visible and g.step_id() == "", "and it is gone")
	check(seen == ids, "every step appeared, in order: %s" % ", ".join(seen))
	g.tick(DT, s, t)
	check(signals.size() == 1, "it only finishes once")
	g.free()

	# ---- doing things out of order
	signals.clear()
	g = new_guide()
	g.start()
	look(g, state(), t)
	press(g.btn_main)
	s = state({"stewards": 2, "stewards_needed": 2, "cleaners": 1}, {"checkin": 1, "cabins": 4, "buffet": 1})
	look(g, s, t)
	check(g.step_id() == "toilet", "built and hired out of order: straight to the one thing missing")
	s["rooms"]["toilet"] = 1
	s["rooms"]["bar"] = 1
	s["stocked"] = true
	look(g, s, t)
	check(g.step_id() == "forecast", "already stocked: provisions is skipped")
	s["phase"] = 1
	s["voyage"] = 1
	look(g, s, t)
	check(g.step_id() == "sea_boarding" and g.is_showing(), "sailing early skips the rest of the port steps")
	s["phase"] = 4
	look(g, s, t)
	check(g.step_id() == "report_stars" and g.is_showing(), "a report on screen skips any at-sea prompts left over")
	s["phase"] = 0
	s["panel"] = ""
	look(g, s, t)
	check(signals == [false] and not g.is_active(), "back in port after the first cruise ends the tour")
	g.free()

	signals.clear()
	g = new_guide()
	g.start()
	look(g, state({"phase": 2, "voyage": 1, "day": 1}), t)
	check(g.step_id() == "sea_boarding" and g.is_showing(), "started at sea, it skips the port steps and the welcome")
	g.free()

	# ---- other panels
	signals.clear()
	g = new_guide()
	g.start()
	look(g, state(), t)
	press(g.btn_main)
	look(g, state({"panel": "planner"}), t)
	check(g.is_active() and not g.is_showing() and g.bubble_rect() == Rect2(), "it hides while the voyage planner is open")
	look(g, state({"panel": "provisions"}), t)
	check(not g.is_showing(), "and under the provisions panel when that is not the current step")
	look(g, state(), t)
	check(g.is_showing() and g.step_id() == "checkin", "and returns when the panel closes")

	# ---- skipping
	check(signals.is_empty(), "no signal so far")
	press(g.btn_skip)
	check(signals == [true] and not g.is_active() and not g.visible, "Skip tour emits finished(true) and hides it")
	g.tick(DT, state(), t)
	check(not g.is_showing() and signals.size() == 1, "nothing after a skip")
	g.free()

	signals.clear()
	g = new_guide()
	g.start()
	look(g, state(), t)
	press(g.btn_skip)
	check(signals == [true], "skipping works from the welcome too")
	g.start()
	look(g, state(), t)
	check(g.is_showing() and g.step_id() == "welcome", "start() begins again from the top")
	g.stop()
	check(not g.is_active() and not g.visible and not g.is_showing() and g.step_id() == "", "stop() hides it")
	check(signals == [true], "and stop() sends no signal")
	g.tick(DT, state(), t)
	check(not g.is_showing(), "ticks after stop() do nothing")

	# ---- missing state and missing targets
	g.start()
	g.tick(DT, {}, {})
	check(g.is_showing() and g.step_id() == "welcome", "an empty state does not upset it")
	var b: Rect2 = g.bubble_rect()
	check(absf(b.get_center().x - 640.0) < 1.0 and b.position.y > Guide.TOP_BAR and b.end.y < Guide.BOTTOM_HUD, "no target: the bubble is centred over the deck")
	check(g.target_rect() == Rect2(), "and points at nothing")
	press(g.btn_main)
	for id in ids:
		if id == "welcome":
			continue
		g.jump_to(id)
		var ph := 0
		if str(id).begins_with("sea_"):
			ph = 2
		elif str(id).begins_with("report") or id == "farewell":
			ph = 4
		look(g, {"phase": ph, "day": 3}, {})
		if not (g.is_showing() and g.step_id() == id and SCREEN.encloses(g.bubble_rect())):
			check(false, "step %s shows on screen with no targets and a bare state" % id)
	check(true, "every step can show with no targets and a bare state")
	g.stop()

	# ---- placement: never on the target, never off the screen
	var sizes := [Vector2(330, 110), Vector2(330, 190), Vector2(290, 150)]
	var spots: Array = []
	for x in [0.0, 8.0, 300.0, 600.0, 900.0, 1180.0, 1240.0]:
		for y in [0.0, 4.0, 60.0, 200.0, 350.0, 500.0, 600.0, 650.0, 706.0, 742.0]:
			for sz in [Vector2(40, 22), Vector2(79, 44), Vector2(180, 120), Vector2(138, 32)]:
				spots.append(Rect2(Vector2(x, y), sz).intersection(SCREEN))
	for name in t:
		spots.append(t[name])
	spots.append(Rect2(0, 0, 1280, 40))        # the whole top bar
	spots.append(Rect2(0, 646, 1280, 118))     # the whole bottom strip
	var bad := 0
	var hud_hits := 0
	var first_bad := ""
	for tr in spots:
		for bs in sizes:
			for free in [false, true]:
				var got: Dictionary = g.place(bs, tr, true, "", [], free)
				var r: Rect2 = got["rect"]
				if not SCREEN.encloses(r) or r.intersects(tr) or r.size != bs or str(got["side"]) == "":
					bad += 1
					if first_bad == "":
						first_bad = "%s for target %s" % [r, tr]
				# Pointing at a HUD button from the deck side keeps the bubble off the HUD bars.
				if not free and (tr.position.y >= Guide.BOTTOM_HUD or tr.end.y <= Guide.TOP_BAR) and tr.size.x < 400.0:
					if r.end.y > Guide.BOTTOM_HUD or r.position.y < Guide.TOP_BAR:
						hud_hits += 1
	check(bad == 0, "%d placements tried: all on screen, none covering the target %s" % [spots.size() * sizes.size() * 2, first_bad])
	var squeezed: Dictionary = g.place(Vector2(330, 190), Rect2(190, 102, 900, 560), true)
	check(SCREEN.encloses(squeezed["rect"]), "a target that leaves no room still gets a bubble on screen")
	check(hud_hits == 0, "bubbles pointing into the HUD bars stand on the deck (%d did not)" % hud_hits)
	var side_of_board: Dictionary = g.place(Vector2(330, 120), t["board"], true)
	check(str(side_of_board["side"]) == "bottom", "above a bottom-row button, the pointer leaves the bubble's bottom edge")
	var side_of_speed: Dictionary = g.place(Vector2(330, 120), t["speed"], true)
	check(str(side_of_speed["side"]) == "top", "below a top-bar button, it leaves the top edge")
	g.free()

	check(layout_faults.is_empty(), "the bubble stayed on screen, off its target and around its own words on every tick%s" % ("" if layout_faults.is_empty() else ": " + str(layout_faults[0])))

	print("GUIDE: %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)
