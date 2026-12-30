extends Node
# Cruise Shipulator - a second-voyage player made of code.
#
# Run in a real window:
#   godot --path . -- --playtest=voyage --silent --fewboats --worn=80
#
# Where tests/playtester.gd follows the tour through a first cruise, this one starts on
# the test ship with every room 80% worn and too few lifeboats, and plays the things the
# tour never reaches: engineers and the shipyard, the lurgy and the Sick Bay, rowdy
# passengers and the Master-at-Arms, the forecast, pay rises, lifeboats, and saving.
#
# Every player action is a real mouse event sent through Input.parse_input_event() at
# the on-screen rect of the control, after checking that the control is on screen, not
# locked, and the thing under the pointer. What it SETS UP directly, because a script
# cannot wait for luck, is listed in SETUP below and printed with the result.
# Screenshots go to voyage_NN_name.png in the project folder (git ignores them).
# Saves go to user://playtest/, not the real slots (see SaveGame.stem).

const Engineering = preload("res://scripts/engineering.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Order = preload("res://scripts/order.gd")
const Roster = preload("res://scripts/roster.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const Ports = preload("res://scripts/ports.gd")

const SCREEN := Rect2(0, 0, 1280, 764)
const STEPS := {
	1: "Purser's Office: hire, list, dismiss, hire again",
	2: "Build a Sick Bay and hire its steward",
	3: "Forecast rows with and without engineer and cleaners",
	4: "BOARD warns once, then sails",
	5: "Shipyard call-out at sea, and the refusal",
	6: "Ill and rowdy passengers, a cure and an escort",
	7: "Cruise report and the shipyard's bill",
	8: "Save, New game, load",
	9: "Pay rises",
	10: "Lifeboats",
}

var g                          # game.gd. Read to see what a player would see; written only where SETUP says
var t := 0.0
var clicks := 0
var shot_n := 0
var step := 0
var fails := {}                # step -> Array of what went wrong
var passes := {}               # step -> number of checks that held
var setup_done: Array = []     # everything set directly rather than clicked, as it happened
var notes: Array = []          # things seen on the way that are worth a line in the result
var events_met: Array = []
var over := false
var steps: Dictionary = STEPS      # a pilot that extends this one (tests/playtester_weather.gd) brings its own steps,
var tag := "VOYAGE"             # its own name in the log,
var stem := "voyage"            # and its own screenshots


func _ready() -> void:
	run()


func _process(delta: float) -> void:
	t += delta
	if t > 900.0 and not over:
		check(false, "ran out of time (15 minutes)")
		finish()


# ---------------------------------------------------------------- saying and checking
func say(line: String) -> void:
	print("%s %6.1fs  %s" % [tag, t, line])


func begin(n: int) -> void:
	step = n
	say("---- STEP %d: %s" % [n, steps[n]])


func check(cond: bool, what: String) -> bool:
	if cond:
		passes[step] = int(passes.get(step, 0)) + 1
		say("   ok    %s" % what)
	else:
		if not fails.has(step):
			fails[step] = []
		fails[step].append(what)
		say("   FAIL  %s" % what)
	return cond


func faked(what: String) -> void:
	setup_done.append("step %d: %s" % [step, what])
	say("   SETUP %s" % what)


func note(what: String) -> void:
	notes.append("step %d: %s" % [step, what])
	say("   NOTE  %s" % what)


# ---------------------------------------------------------------- time
func frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame


func sleep(s: float) -> void:
	await get_tree().create_timer(s).timeout


func wait_for(cond: Callable, secs: float, what: String) -> bool:
	# Waits for something to come true on screen, answering any event popup on the way as a player would have to.
	var left := secs
	while left > 0.0:
		if is_instance_valid(g) and g.event_popup != null and g.event_popup.visible:
			await answer_event()
			left -= 0.3
			continue      # an event has a second page; what was waited for is not looked at across a popup
		if cond.call():
			return true
		await sleep(0.1)
		left -= 0.1
	say("   TIMEOUT after %ds waiting for %s" % [int(secs), what])
	return false


func answer_event() -> void:
	var bs: Array = []
	buttons_in(g.event_popup, bs)
	if bs.is_empty():
		await sleep(0.2)
		return
	if not events_met.has(g.event_popup.lbl_title.text):
		events_met.append(g.event_popup.lbl_title.text)
		await shot("event")
	await click_at(centre_of(bs[0]), "event popup \"%s\": %s" % [g.event_popup.lbl_title.text, bs[0].text.get_slice("\n", 0)])
	await sleep(0.3)


func buttons_in(n: Node, out: Array) -> void:
	for ch in n.get_children():
		if ch is CanvasItem and not ch.visible:
			continue
		if ch is Button and not ch.disabled and ch.is_visible_in_tree():
			out.append(ch)
		buttons_in(ch, out)


# ---------------------------------------------------------------- the mouse
func move(p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	Input.parse_input_event(mv)
	await frames(2)


func point_at(p: Vector2) -> void:
	# The deck ghost, the info box that hops aside and the Build shelf's slide all ask where the real pointer is,
	# which no made-up event can answer. For those few moves the pointer itself is put there.
	Input.warp_mouse(p)
	await move(p)
	await sleep(0.4)


func press(p: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
	clicks += 1
	await frames(3)


func click_at(p: Vector2, what: String) -> void:
	await move(p)
	say("click (%d, %d)  %s" % [int(p.x), int(p.y), what])
	await press(p)


func wheel(p: Vector2, down: bool) -> void:
	await move(p)
	for pressed in [true, false]:      # one notch: a wheel sends a press and a release, like any button
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
	await frames(3)


func centre_of(c: Control) -> Vector2:
	return c.global_position + c.size / 2.0


func under_pointer() -> String:
	var h: Control = get_viewport().gui_get_hovered_control()
	if h == null:
		return "the deck"
	return "%s (%s)" % [h.name, h.get_class()]


func reachable(c: Control, what: String) -> bool:
	# Is this control somewhere a player could click it? On screen, drawn, not locked, and nothing lying over its middle.
	if not check(c.is_visible_in_tree(), "%s is on screen" % what):
		return false
	var r := Rect2(c.global_position, c.size)
	check(SCREEN.encloses(r), "%s is wholly inside 1280x764 (it is at %s)" % [what, str(r)])
	if c is BaseButton and c.disabled:
		check(false, "%s is not disabled" % what)
		return false
	if c.get("locked") == true:
		check(false, "%s is not locked (\"%s\")" % [what, str(c.get("tip"))])
		return false
	await move(centre_of(c))
	var h: Control = get_viewport().gui_get_hovered_control()
	return check(h == c or (h != null and c.is_ancestor_of(h)), "%s is what the pointer is over (found %s)" % [what, under_pointer()])


func click_ctrl(c: Control, what: String) -> bool:
	var ok: bool = await reachable(c, what)
	if c.is_visible_in_tree():
		say("click (%d, %d)  %s" % [int(centre_of(c).x), int(centre_of(c).y), what])
		await press(centre_of(c))
	return ok


func shot(name: String) -> void:
	await frames(2)
	await RenderingServer.frame_post_draw
	shot_n += 1
	var img: Image = get_viewport().get_texture().get_image()
	var file := "%s_%02d_%s.png" % [stem, shot_n, name]
	img.save_png(ProjectSettings.globalize_path("res://" + file))
	say("shot  %s" % file)


# ---------------------------------------------------------------- reading the screen
func rows() -> Dictionary:
	# The details panel as laid out: label -> value for every row, and the paragraphs under "text".
	var out := {"text": []}
	for it in g.details.items:
		if str(it["k"]) == "row":
			out[str(it["l"])] = str(it["v"])
		elif str(it["k"]) == "text":
			out["text"].append(str(it["v"]))
	return out


func tannoy_said(bit: String) -> bool:
	for line in g.tannoy.history:
		if str(line).contains(bit):
			return true
	return false


func banner_whole(what: String) -> void:
	# Is the announcement on screen, and all of it? The banner grows to Tannoy.ROWS rows and no further.
	var need: int = g.tannoy.rows_of(g.tannoy.text, g.tannoy.AREA.size.x - 130.0, 15, 99)
	check(g.tannoy.showing() and SCREEN.encloses(g.tannoy.banner_rect()), "%s: the banner is on screen (%s)" % [what, str(g.tannoy.banner_rect())])
	check(need <= g.tannoy.ROWS, "%s: every word of it fits the banner (%d rows of a possible %d)" % [what, need, g.tannoy.ROWS])
	if g.details.visible:
		check(not g.tannoy.banner_rect().intersects(Rect2(g.details.global_position, g.details.size)), "%s: the banner is clear of the details panel" % what)


func details_fit(what: String) -> void:
	var r := Rect2(g.details.global_position, g.details.size)
	check(g.details.visible and SCREEN.encloses(r) and r.end.y <= 704.0, "%s: the details panel is on screen and clear of the bottom bar (%s)" % [what, str(r)])


func close_details() -> void:
	if g.details.visible and g.tool == "":
		await click_ctrl(g.details.btn_close, "the details panel's close button")
		await frames(3)


func set_speed(s: int) -> void:
	for pair in g.speed_buttons:
		if pair[0] == s:
			await click_ctrl(pair[1], "speed button %s" % pair[1].text)
	check(g.speed == s, "speed is %s" % ("paused" if s == 0 else "%dx" % s))


# ---------------------------------------------------------------- the Purser's Office
func open_office(tab: String) -> void:
	if not g.office.visible:
		await click_ctrl(g.menu.btn["crew"], "Crew on the bottom bar")
		await frames(3)
		check(g.office.visible, "the Purser's Office opens")
	if g.office.tab != tab:
		await click_ctrl(g.office.b["tab_" + tab], "the office's \"%s\" tab" % g.office.b["tab_" + tab].title)
		await sleep(0.35)
		check(g.office.tab == tab, "the office shows its %s page" % tab)


func close_office() -> void:
	if g.office.visible:
		await click_ctrl(g.office.b["close"], "the office's close button")
		await frames(3)
		check(not g.office.visible, "the Purser's Office closes")


func hire(role: String):
	# Hire the applicant on the card for this job. Returns the new crew member, or null.
	await open_office("hire")
	var jb = g.office.b["job_" + role]
	await click_ctrl(jb, "the \"%s\" job tab" % jb.title)
	await sleep(0.35)
	check(g.office.job == role, "the hiring card is for the %s" % Roster.job_name(role))
	var before: int = g.count_crew(role)
	var bill: float = g.wage_bill()
	var on_quay: int = g.office.waiting(role).size()
	if not check(on_quay > 0, "somebody is on the quay for %s" % Roster.job_name(role)):
		return null
	var who: String = str(g.office.waiting(role)[clampi(int(g.office.at[role]), 0, on_quay - 1)]["name"])
	await click_ctrl(g.office.b["hire"], "Hire (%s, %s)" % [who, g.office.b["hire"].sub])
	await sleep(0.35)
	check(g.count_crew(role) == before + 1, "%s count goes %d to %d" % [Roster.job_name(role), before, before + 1])
	check(is_equal_approx(g.wage_bill(), bill + float(g.WAGE[role])), "the wage bill rises by $%d to $%d" % [int(g.WAGE[role]), int(g.wage_bill())])
	check(jb.title.ends_with(str(on_quay - 1)), "the job tab now reads \"%s\"" % jb.title)
	var c = g.crew[-1]
	check(c.role == role and c.name == who, "%s is aboard as %s" % [who, Roster.job_name(role)])
	return c


func show_filter(f: String) -> void:
	await open_office("crew")
	var fb = g.office.b["f_" + f]
	await click_ctrl(fb, "the \"%s\" filter" % fb.title)
	await sleep(0.35)
	check(g.office.filt == f, "the crew list is filtered to \"%s\"" % fb.title)


func row_point(c, r: Rect2) -> Vector2:
	# The middle of a rect drawn inside the crew list, scrolled into view with the wheel if need be.
	var i: int = g.office.rows.find(c)
	var tries := 0
	while i >= 0 and tries < 30 and (i * g.office.ROW - g.office.scroll < 0.0 or (i + 1) * g.office.ROW - g.office.scroll > g.office.LIST.size.y):
		await wheel(g.office.list.global_position + g.office.LIST.size / 2.0, i * g.office.ROW - g.office.scroll > 0.0)
		tries += 1
	return g.office.list.global_position + Vector2(r.position.x + r.size.x / 2.0, i * g.office.ROW - g.office.scroll + 6.0 + 17.0)


func dismiss(c, confirm: bool = true) -> void:
	await show_filter(c.role)
	if not check(g.office.rows.has(c), "%s is in the list" % c.name):
		return
	var p: Vector2 = await row_point(c, g.office.dismiss_rect(0))
	await move(p)
	check(get_viewport().gui_get_hovered_control() == g.office.list, "the Dismiss button on %s's row is what the pointer is over (found %s)" % [c.name, under_pointer()])
	say("click (%d, %d)  Dismiss on %s's row" % [int(p.x), int(p.y), c.name])
	await press(p)
	await sleep(0.35)
	check(g.office.asking == c and g.office.modal.visible, "the office asks \"Dismiss %s?\"" % c.name)
	await shot("dismiss_%s" % c.role)
	var bill: float = g.wage_bill()
	if confirm:
		await click_ctrl(g.office.b["go"], "Dismiss, in the dialog")
		await sleep(0.35)
		check(not g.crew.has(c), "%s has gone" % c.name)
		check(is_equal_approx(g.wage_bill(), bill - c.wage), "the wage bill falls by $%d" % int(c.wage))
	else:
		await click_ctrl(g.office.b["keep"], "Keep them, in the dialog")
		await sleep(0.35)
		check(g.crew.has(c), "%s stays" % c.name)
	check(not g.office.modal.visible, "the dialog closes")


func crew_of(role: String) -> Array:
	return g.crew.filter(func(c): return c.role == role)


# ---------------------------------------------------------------- the deck
func tile_px(c: Vector2i) -> Vector2:
	return g.view.iso.to_view(g.centre(c))


func face_px(p) -> Vector2:
	# Where somebody is on the screen, chest high: the game knows them by their place on the flat grid.
	return g.view.iso.to_view(p.pos, 0.35)


func far_spot(type: String, way: float) -> Vector2i:
	# The place for one of these farthest to the right on the screen (way 1) or the left (-1), clear of the shelf and the banner.
	var best := Vector2i(-1, -1)
	var most := -1e9
	for y in g.GH:
		for x in g.hull_w:
			var px: Vector2 = tile_px(Vector2i(x, y))
			if px.x * way > most and px.y > 130.0 and px.y < 560.0 and px.x > 80.0 and g.can_place(type, Vector2i(x, y), g.door):
				most = px.x * way
				best = Vector2i(x, y)
	return best


func quiet_spot(r) -> Vector2:
	# Somewhere inside a room with nobody standing on it, so the click lands on the room and not on a passer-by.
	var best: Vector2 = tile_px(r.rect.position)
	var best_d := -1.0
	for y in r.rect.size.y:
		for x in r.rect.size.x:
			var p: Vector2 = tile_px(r.rect.position + Vector2i(x, y))
			var d := 999.0
			for q in g.pax:
				if q.state != g.ST_GONE and q.state != g.ST_ASHORE and q.state != g.ST_INSIDE:
					d = minf(d, face_px(q).distance_to(p))
			for q in g.crew:
				if q.state != g.ST_INSIDE:
					d = minf(d, face_px(q).distance_to(p))
			if d > best_d:
				best_d = d
				best = p
	return best


func click_room(r, what: String) -> void:
	var p: Vector2 = quiet_spot(r)
	if g.details.visible and Rect2(g.details.global_position, g.details.size).has_point(p):
		await close_details()
	await move(p)
	check(get_viewport().gui_get_hovered_control() == null, "nothing lies over %s (found %s)" % [what, under_pointer()])
	say("click (%d, %d)  %s" % [int(p.x), int(p.y), what])
	await press(p)
	await sleep(0.3)
	check(g.selected == r and g.details.visible and g.details.mode == "room", "%s is selected and its details open" % what)


func walkers() -> Array:
	# Passengers a player could point at: checked in, out on the main deck, clear of the panels, and nobody within a click of them.
	var out: Array = []
	for p in g.pax:
		if not p.checked_in or p.ill or p.rowdy or p.cabin == null or not (p.state == g.ST_WALK or p.state == g.ST_IDLE):
			continue
		if not g.seen(g.tile_of(p.pos)) or face_px(p).x < 260.0 or face_px(p).x > 900.0 or face_px(p).y < 130.0 or face_px(p).y > 660.0:
			continue
		var alone := true
		for q in g.pax:
			if q != p and q.state != g.ST_GONE and q.state != g.ST_ASHORE and q.state != g.ST_INSIDE and face_px(q).distance_to(face_px(p)) < 14.0:
				alone = false
		for q in g.crew:
			if q.state != g.ST_INSIDE and face_px(q).distance_to(face_px(p)) < 14.0:
				alone = false
		if alone:
			out.append(p)
	return out


func click_pax(p, what: String) -> void:
	await move(face_px(p))
	check(get_viewport().gui_get_hovered_control() == null, "nothing lies over %s (found %s)" % [what, under_pointer()])
	say("click (%d, %d)  %s" % [int(face_px(p).x), int(face_px(p).y), what])
	await press(face_px(p))
	await sleep(0.3)
	check(g.sel_pax == p and g.details.visible and g.details.mode == "pax", "%s is selected and their details open" % what)


func forecast_rows(tag: String) -> Dictionary:
	if not g.menu.show_forecast:
		await click_ctrl(g.menu.btn["forecast"], "the forecast on the bottom bar (\"%s %s\")" % [g.menu.btn["forecast"].title, g.menu.btn["forecast"].figure])
	await sleep(0.5)
	check(g.details.visible and g.details.mode == "forecast", "the forecast opens in the details panel (%s)" % tag)
	details_fit("forecast, %s" % tag)
	var r: Dictionary = rows()
	say("   forecast %s: %s" % [tag, str(r)])
	return r


func lifeboat_bar(where: String) -> void:
	var was := step
	step = 10
	check(g.lbl_status.text.contains("%d lifeboat seats" % g.pax_limit()), "%s, the top bar reads \"%s\"" % [where, g.lbl_status.text])
	check(SCREEN.encloses(Rect2(g.lbl_status.global_position, g.lbl_status.get_minimum_size())) and g.lbl_status.global_position.x + g.lbl_status.get_minimum_size().x < g.hud["tannoy"].global_position.x,
		"%s, the top bar's line stops short of the Tannoy button (ends at %d, button at %d)" % [where, int(g.lbl_status.global_position.x + g.lbl_status.get_minimum_size().x), int(g.hud["tannoy"].global_position.x)])
	check(g.menu.btn["cruise"].badge == "!" and g.menu.btn["cruise"].badge_hot, "%s, the Cruise button wears its \"!\" badge" % where)
	step = was


# ================================================================ the session
func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))      # the real pointer starts in the middle of the deck, wherever the last program left it: the info box hops away from it
	await sleep(1.5)
	var args := OS.get_cmdline_user_args()
	if not check(args.has("--fewboats") and g.boats_short() > 0, "started with --fewboats: %d beds, %d lifeboat seats" % [g.total_beds(), g.pax_limit()]):
		finish()
		return
	if not check(Engineering.count_shaky(g.rooms) > 0, "started with --worn=NN of 75 or more: %d rooms on their last legs" % Engineering.count_shaky(g.rooms)):
		finish()
		return
	step = 9
	var old_hands: Array = crew_of("steward")
	for c in old_hands:
		c.trips = 2
	faked("the %d stewards the test ship starts with have two cruises behind them (trips = 2), so the next homecoming earns them a stripe" % old_hands.size())
	step = 0
	say("Ship: %d rooms, %d beds, %d crew, $%d. Top bar: %s" % [g.rooms.size(), g.total_beds(), g.crew.size(), int(g.money), g.lbl_status.text])
	await shot("start")
	lifeboat_bar("in port")

	await step_1()
	await step_2()
	await step_3()
	await step_4()
	if g.phase == g.PH_PORT:
		check(false, "the ship never sailed, so the rest cannot be played")
		finish()
		return
	await at_sea()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_7()
	await step_9()
	await step_10()
	await step_8()
	finish()


func step_1() -> void:
	begin(1)
	await open_office("hire")
	await shot("office")
	var eng = await hire("engineer")
	await shot("hired_engineer")
	var off = await hire("officer")
	await shot("hired_officer")
	await open_office("crew")
	await sleep(0.3)
	check(g.office.b["tab_crew"].title == "Current crew: %d" % g.crew.size(), "the tab reads \"%s\"" % g.office.b["tab_crew"].title)
	check(g.office.b["f_engineer"].title == "Engineers: 1" and g.office.b["f_officer"].title == "Masters-at-Arms: 1", "the filters read \"%s\" and \"%s\"" % [g.office.b["f_engineer"].title, g.office.b["f_officer"].title])
	check(g.office.rows.has(eng) and g.office.rows.has(off), "both are in the crew list")
	var last_y: float = g.office.rows.size() * g.office.ROW
	check(is_zero_approx(fmod(g.office.LIST.size.y, g.office.ROW)), "the crew list shows whole rows: %d of them" % int(g.office.LIST.size.y / g.office.ROW))
	var at: int = g.office.rows.find(off)
	var top: float = at * g.office.ROW - g.office.scroll
	check(at >= 0 and top >= 0.0 and top + g.office.ROW <= g.office.LIST.size.y, "the list opens with the newest hire in view, no wheel needed (row %d of %d, scrolled %d)" % [at + 1, g.office.rows.size(), int(g.office.scroll)])
	await shot("crew_list")
	var p: Vector2 = await row_point(off, g.office.dismiss_rect(0))
	check(g.office.scroll > 0.0 or last_y <= g.office.LIST.size.y, "the mouse wheel scrolls the list to the last row (scroll %d)" % int(g.office.scroll))
	check(g.office.list.get_global_rect().has_point(p), "the Master-at-Arms's row is inside the list after scrolling")
	await shot("crew_list_scrolled")
	await dismiss(eng)
	await shot("after_dismiss")
	check(g.office.b["f_engineer"].title == "Engineers: 0", "the filter reads \"%s\"" % g.office.b["f_engineer"].title)
	await hire("engineer")
	await shot("rehired_engineer")
	await close_office()


func step_2() -> void:
	begin(2)
	await click_ctrl(g.menu.btn["build"], "Build on the bottom bar")
	await sleep(0.3)
	check(g.menu.open == "build" and g.menu.shelves["build"].visible, "the Build shelf opens")
	var tile = g.menu.tiles["sickbay"]
	await move(centre_of(tile))
	await sleep(0.5)
	check(g.menu.hovered == tile and g.menu.tip_key != "", "hovering the Sick Bay tile shows its tooltip")
	say("   tooltip: %s" % tile.tip.replace("\n", " | "))
	await shot("build_shelf_tip")
	await click_ctrl(tile, "the Sick Bay tile on the shelf")
	await sleep(0.3)
	check(g.tool == "sickbay", "the Sick Bay is in hand")
	check(g.menu.hovered == tile and g.menu.tip_key == "", "the tile in hand drops its tooltip: the info box says it all, and the deck above the shelf is in view")
	check(g.details.visible and g.details.mode == "build" and g.details.title == "Sick Bay", "the info box describes the Sick Bay")
	var r: Dictionary = rows()
	check(str(r.get("Staff", "")) == "Needs a steward to be the nurse" and str(r.get("Patients pay", "")) == "$35 a cure", "the info box says it needs a steward as nurse and charges $35 (%s / %s)" % [r.get("Staff", "?"), r.get("Patients pay", "?")])
	details_fit("Sick Bay in hand")
	check(g.details.global_position.y + g.details.size.y <= g.menu.shelves["build"].global_position.y, "the info box ends above the Build shelf (%d of %d)" % [int(g.details.global_position.y + g.details.size.y), int(g.menu.shelves["build"].global_position.y)])
	check(is_equal_approx(g.details.position.x, 944.0), "the info box starts top right")
	# Over to the right-hand end of the deck, under where the info box sits.
	var right := far_spot("sickbay", 1.0)
	await point_at(tile_px(right))
	check(g.hover == right, "the pointer is over deck square %s" % str(right))
	check(g.details.dodge and is_equal_approx(g.details.position.x, 16.0), "the info box hops to the left, out of the way")
	var ghost: Rect2 = g.room_px(Rect2i(right, g.DEFS["sickbay"]["size"]))
	check(not Rect2(g.details.global_position, g.details.size).intersects(ghost), "the info box is clear of the ghost")
	check(g.can_place("sickbay", right, g.door), "the ghost there is the mint \"Place Sick Bay\" one")
	await shot("ghost_right")
	# And back to the left, where it is going.
	var spot := far_spot("sickbay", -1.0)
	await point_at(tile_px(spot))
	check(g.hover == spot and g.can_place("sickbay", spot, g.door), "the pointer is over %s and the ghost fits there" % str(spot))
	check(not g.details.dodge and is_equal_approx(g.details.position.x, 944.0), "the info box hops back to the right")
	await shot("ghost_left")
	var money: float = g.money
	var n: int = g.rooms.size()
	await move(tile_px(spot) + Vector2(2, 0))      # the info box has just hopped away from under the pointer: a nudge, as a hand would give
	await move(tile_px(spot))
	check(get_viewport().gui_get_hovered_control() == null, "nothing lies over the deck there (found %s)" % under_pointer())
	await click_at(tile_px(spot), "the deck at %s, to place the Sick Bay" % str(spot))
	check(g.count_rooms("sickbay") == 1 and g.rooms.size() == n + 1, "a Sick Bay stands on the deck")
	check(is_equal_approx(g.money, money - float(g.DEFS["sickbay"]["cost"])), "it cost $%d" % int(g.DEFS["sickbay"]["cost"]))
	check(g.tool == "sickbay", "the Sick Bay is still in hand (\"Keep clicking for more\")")
	await move(tile_px(Vector2i(12, 14)))
	say("right-click (%d, %d)  to put the tool down" % [int(tile_px(Vector2i(12, 14)).x), int(tile_px(Vector2i(12, 14)).y)])
	await press(tile_px(Vector2i(12, 14)), MOUSE_BUTTON_RIGHT)
	check(g.tool == "", "a right-click puts it down")
	await click_ctrl(g.menu.btn["build"], "Build again, to shut the shelf")
	await sleep(0.3)
	check(g.menu.open == "", "the Build shelf shuts")
	var bay = null
	for room in g.rooms:
		if room.type == "sickbay":
			bay = room
	var staffed := 0
	for room in g.rooms:
		if g.STAFFED.has(room.type):
			staffed += 1
	check(staffed == g.count_crew("steward") + 1, "%d rooms need a steward and there are %d: one short" % [staffed, g.count_crew("steward")])
	await click_room(bay, "the new Sick Bay")
	check(g.details.sub == "In port. One steward short, so a room will stay closed.", "in port its top line reads \"%s\"" % g.details.sub)
	check(str(rows().get("Staff", "")) == "Nobody yet. %d stewards for %d rooms that need one." % [g.count_crew("steward"), staffed], "and Staff reads \"%s\"" % rows().get("Staff", "(missing)"))
	await shot("sickbay_in_port")
	await close_details()
	await hire("steward")
	await shot("hired_nurse")
	await close_office()
	await click_room(bay, "the Sick Bay, with a steward for it")
	check(g.details.sub == "In port. A steward opens it when you sail.", "now its top line reads \"%s\"" % g.details.sub)
	await shot("sickbay_staffed")
	await close_details()
	await hire("steward")
	note("a second steward was hired as well: the office's own advice is \"One or two spare will cover the breaks\", and the cure in step 6 needs the nurse at her post")
	await close_office()


func step_3() -> void:
	begin(3)
	var shaky: int = Engineering.count_shaky(g.rooms)
	var with: Dictionary = await forecast_rows("with an engineer and %d cleaners" % g.count_crew("cleaner"))
	check(not with.has("Shipyard") and not with.has("The lurgy"), "with them aboard there is no Shipyard row and no lurgy row")
	check(with.has("Profit") or with.has("Loss"), "the bottom line is there (%s)" % str(with.get("Profit", with.get("Loss", "?"))))
	await shot("forecast_with")
	var net_with: int = g.forecast_net()
	for c in crew_of("engineer") + crew_of("cleaner"):
		await dismiss(c)
	await close_office()
	var without: Dictionary = await forecast_rows("with no engineer and no cleaners")
	var yard := "$%d to mend %s" % [shaky * 200, "one room" if shaky == 1 else "%d rooms" % shaky]
	check(str(without.get("Shipyard", "")).replace(",", "") == yard, "the Shipyard row reads \"%s\" (wanted \"%s\")" % [without.get("Shipyard", "(missing)"), yard])
	var lurgy: String = str(without.get("The lurgy", ""))
	check(lurgy.begins_with("$") and lurgy.ends_with(" in refunds: no cleaners"), "the lurgy row reads \"%s\"" % (lurgy if lurgy != "" else "(missing)"))
	check(without.has("Profit") or without.has("Loss"), "the bottom line is still there (%s)" % str(without.get("Profit", without.get("Loss", "?"))))
	check(g.forecast_net() < net_with, "the forecast is worse without them (%d against %d)" % [g.forecast_net(), net_with])
	var fb = g.menu.btn["forecast"]
	await sleep(0.3)
	check(fb.figure.replace(",", "").ends_with("$%d" % absi(g.forecast_net())) and fb.title == ("Profit" if g.forecast_net() >= 0 else "Loss"), "the button on the bar agrees: \"%s %s\"" % [fb.title, fb.figure])
	await shot("forecast_without")
	await hire("cleaner")
	await hire("cleaner")
	await hire("engineer")
	await close_office()
	var again: Dictionary = await forecast_rows("with them hired again")
	check(not again.has("Shipyard") and not again.has("The lurgy"), "both rows go when they are hired again")
	await shot("forecast_again")


func step_4() -> void:
	begin(4)
	# The hold first, as the tour taught: otherwise the first press of Board is about the shopping.
	await click_ctrl(g.menu.btn["cruise"], "Cruise on the bottom bar")
	await sleep(0.3)
	check(g.menu.open == "cruise", "the Cruise shelf opens")
	await shot("cruise_shelf")
	await click_ctrl(g.menu.cruise["provisions"], "Provisions on the shelf")
	await sleep(0.4)
	check(g.prov_panel.visible, "the provisions panel opens")
	await click_ctrl(g.prov_panel.btn_auto, "Auto-fill")
	await sleep(0.3)
	await click_ctrl(g.prov_panel.btn_done, "Done")
	await sleep(0.3)
	check(not g.prov_panel.visible and int(g.prov.shortfall(g.expected_pax(), Ports.plan_days(g.stops).size())["total"]) <= 20, "the hold is stocked and the panel shut")
	for c in crew_of("engineer"):
		await dismiss(c)
	await close_office()
	check(g.count_crew("engineer") == 0 and Engineering.count_shaky(g.rooms) > 0, "no engineer aboard, and %d rooms on their last legs" % Engineering.count_shaky(g.rooms))
	var fc_net: int = g.forecast_net()
	say("   forecast before Board: %s" % g.forecast_line())
	await click_ctrl(g.menu.btn["board"], "BOARD")
	await sleep(0.5)
	check(g.phase == g.PH_PORT, "the first press does not sail")
	var warned: String = g.tannoy.text
	check(warned.contains("last legs") and warned.contains("no engineer aboard") and warned.ends_with("or press Board again and hope."), "the tannoy warns: \"%s\"" % warned)
	if fc_net < 0:
		check(warned.begins_with("This cruise is forecast to lose money"), "and says in the same breath that the forecast is a loss")
	banner_whole("Board's warning")
	await shot("board_warning")
	await click_ctrl(g.hud["tannoy"], "Tannoy on the top bar")
	await sleep(0.3)
	check(g.tannoy.log_open and str(g.tannoy.history[0]) == warned, "the tannoy's log opens with the warning on top")
	check(g.tannoy.rows_of(warned, 588.0, 13, 99) <= g.tannoy.LOG_ROWS, "and has room for all of it (%d rows of a possible %d)" % [g.tannoy.rows_of(warned, 588.0, 13, 99), g.tannoy.LOG_ROWS])
	await shot("tannoy_log")
	await click_ctrl(g.hud["tannoy"], "Tannoy again, to shut the log")
	check(not g.tannoy.log_open, "the log shuts")
	await click_ctrl(g.menu.btn["board"], "BOARD, the second time")
	await sleep(0.5)
	var presses := 2
	while g.phase == g.PH_PORT and presses < 5:
		note("press %d of Board did not sail either. The tannoy said: \"%s\" (forecast %d)" % [presses, g.tannoy.text, fc_net])
		await shot("board_press_%d" % presses)
		if g.prov_panel.visible:
			await click_ctrl(g.prov_panel.btn_done, "Done, on the provisions panel Board opened")
		await click_ctrl(g.menu.btn["board"], "BOARD, press %d" % (presses + 1))
		await sleep(0.5)
		presses += 1
	check(g.phase != g.PH_PORT, "the cruise starts")
	check(presses == 2, "it took two presses of Board (it took %d)" % presses)
	check(g.menu.btn["board"].locked, "BOARD is locked while the cruise is on")
	await shot("boarding")


func at_sea() -> void:
	begin(6)
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_SEA and g.day_t > 6.0, 90.0, "the ship to leave the quay")
	if not check(g.phase == g.PH_SEA, "at sea: %s" % g.lbl_status.text):
		return
	lifeboat_bar("at sea")
	await step_6()
	await step_5()
	begin(7)
	await close_details()
	await set_speed(4)
	lifeboat_bar("at sea, later")
	var st := {"shot": false}
	await wait_for(func():
		if not st["shot"] and not g.port_today.is_empty() and g.day_t > 20.0:
			st["shot"] = true
			shot("port_of_call")
		return g.phase == g.PH_REPORT, 420.0, "the cruise report")
	check(g.phase == g.PH_REPORT, "the cruise ends in a report")


func step_6() -> void:
	begin(6)
	var bay = null
	for room in g.rooms:
		if room.type == "sickbay":
			bay = room
	await wait_for(func(): return bay.worker != null and walkers().size() >= 2, 40.0, "a nurse in the Sick Bay and two passengers out on deck")
	await set_speed(0)
	var w: Array = walkers()
	if not check(w.size() >= 2, "two passengers are out on deck to point at (%d)" % w.size()):
		return
	var sick = w[0]
	var loud = w[w.size() - 1]
	check(g.sick_state() == "open", "the Sick Bay is open: %s is the nurse" % (bay.worker.name if bay.worker != null else "nobody"))
	g.fall_ill(sick)
	faked("one passenger given the lurgy with fall_ill(), rather than waiting for a filthy room to do it")
	loud.tipsy = Order.ROWDY_AT
	g.turn_rowdy(loud)
	faked("one passenger made rowdy with tipsy = %d and turn_rowdy(), rather than waiting for three trips to the Bar" % int(Order.ROWDY_AT))
	await sleep(0.4)
	check(tannoy_said("The nurse is in") or tannoy_said("Sick Bay"), "the tannoy announced the first case and what is being done")
	check(tannoy_said("Master-at-Arms"), "the tannoy announced the singer and the Master-at-Arms")
	await click_pax(sick, "the ill passenger")
	var r: Dictionary = rows()
	check(str(r.get("Health", "")) == "Has the lurgy. The nurse will see them.", "Health reads \"%s\"" % r.get("Health", "(missing)"))
	check(g.details.title == "Passenger" and r.has("Mood") and r.has("One of the"), "the usual rows are there too (\"%s\", one of the %s)" % [g.details.sub, r.get("One of the", "?")])
	details_fit("ill passenger")
	await shot("ill_passenger")
	await click_pax(loud, "the rowdy passenger")
	r = rows()
	check(g.details.sub == "Singing in the corridor", "the panel's top line reads \"%s\"" % g.details.sub)
	check(str(r.get("Drink", "")).begins_with("Three sheets to the wind"), "Drink reads \"%s\"" % r.get("Drink", "(missing)"))
	details_fit("rowdy passenger")
	await shot("rowdy_passenger")
	var treated: int = g.v_treated
	var escorted: int = g.v_escorted
	var takings: float = bay.income
	var seen_drink := {}
	var seen_sub := {}
	var st := {"shot": false}
	await set_speed(2)
	await wait_for(func():
		if g.sel_pax == loud and g.details.mode == "pax":
			seen_drink[str(rows().get("Drink", ""))] = true
			seen_sub[g.details.sub] = true
			if g.in_hand(loud) and not st["shot"]:
				st["shot"] = true
				shot("escort")
		return g.v_treated > treated and g.v_escorted > escorted, 120.0, "a cure and an escort")
	check(g.v_treated == treated + 1 and not sick.ill, "the Sick Bay cured them: treated %d to %d" % [treated, g.v_treated])
	check(is_equal_approx(bay.income, takings + Sickbay.FEE), "the Sick Bay took its $%d" % int(Sickbay.FEE))
	check(g.v_escorted == escorted + 1, "the Master-at-Arms saw the singer to bed: escorted %d to %d" % [escorted, g.v_escorted])
	say("   while watching the singer, Drink read: %s" % str(seen_drink.keys()))
	say("   and the top line read: %s" % str(seen_sub.keys()))
	var named := false
	for k in seen_drink:
		if str(k).contains("is on the way") or str(k).contains("being seen to bed by"):
			named = true
	check(named, "the singer's details named the Master-at-Arms on the way or at their elbow")
	check(seen_sub.has("Being walked to bed"), "and read \"Being walked to bed\" on the way")
	await set_speed(0)
	if g.sel_pax == loud:
		check(g.details.sub == "Sleeping it off" or not loud.rowdy, "afterwards the singer's top line reads \"%s\"" % g.details.sub)
		await shot("put_to_bed")
	if (sick.state == g.ST_WALK or sick.state == g.ST_IDLE) and g.seen(g.tile_of(sick.pos)):
		await click_pax(sick, "the cured passenger")
	if g.sel_pax == sick:
		check(str(rows().get("Health", "")) == "Getting over the lurgy. Off the bar and the shops for now.", "the cured passenger's Health reads \"%s\"" % rows().get("Health", "(missing)"))
		await shot("cured_passenger")
	else:
		note("the cured passenger was indoors, so their details afterwards were not read")
	await click_room(bay, "the Sick Bay")
	r = rows()
	check(str(r.get("Cured", "")) == "%d this cruise, at $35 each" % g.v_treated, "the Sick Bay's details read Cured: \"%s\"" % r.get("Cured", "(missing)"))
	check(r.has("The lurgy") and r.has("Condition"), "and carry the lurgy and Condition rows (%s / %s)" % [r.get("The lurgy", "?"), r.get("Condition", "?")])
	await shot("sickbay_at_sea")


func broken_rooms() -> Array:
	return g.rooms.filter(func(r): return Engineering.broken(r) and g.seen(r.rect.position))


func step_5() -> void:
	begin(5)
	await close_details()
	await set_speed(4)
	var natural: bool = await wait_for(func(): return not broken_rooms().is_empty(), 45.0, "a room to break down by itself")
	await set_speed(0)
	if not natural:
		var victim = null
		for r in g.rooms:
			if r.type == "toilet" and victim == null:
				victim = r
		victim.wear = Engineering.BROKEN
		g.breakdown(victim)
		faked("no room broke by itself in 45 seconds at 4x, so one Toilets was set to wear 100 and breakdown() called")
		await sleep(0.3)
	else:
		say("   a room broke down by itself: %s" % g.DEFS[broken_rooms()[0].type]["name"])
	check(tannoy_said("click the room to call the shipyard out for $350"), "the tannoy said how to mend it: click the room, $350")
	await shot("breakdown")
	var r1 = broken_rooms()[0]
	var name1: String = g.DEFS[r1.type]["name"]
	await click_room(r1, "the broken %s" % name1)
	check(g.details.sub == "Out of order: no engineer aboard", "its top line reads \"%s\"" % g.details.sub)
	check(str(rows().get("Condition", "")) == "Out of order", "Condition reads \"%s\"" % rows().get("Condition", "(missing)"))
	var act = g.details.btn_act
	check(act.visible and act.title == "Call out the shipyard: $350", "the button reads \"%s\"" % act.title)
	details_fit("broken room")
	await move(centre_of(act))
	await sleep(0.5)
	check(g.menu.hovered == act and g.menu.tip_key != "" and act.tip == "Mended on the spot, at sea prices. An engineer of your own does it for wages.", "its tooltip reads \"%s\"" % act.tip)
	check(g.menu.tipper.get_parent() == g.details.get_parent() and g.menu.tipper.get_index() > g.details.get_index(), "the tooltip is drawn over the details panel, not under it")
	check(not act.dear, "the button is drawn as affordable")
	await shot("callout_offer")
	var money: float = g.money
	await click_ctrl(act, "Call out the shipyard: $350")
	await sleep(0.4)
	check(is_equal_approx(g.money, money - 350.0), "money drops by exactly $350 (%d to %d)" % [int(money), int(g.money)])
	check(not Engineering.broken(r1) and r1.wear == 0.0, "the %s is mended (wear 0)" % name1)
	check(g.details.sub != "Out of order: no engineer aboard" and str(rows().get("Condition", "")) == "Shipshape", "its details now read \"%s\", Condition \"%s\"" % [g.details.sub, rows().get("Condition", "?")])
	check(g.details.btn_act.title == "Bulldoze this room", "the button is back to \"%s\"" % g.details.btn_act.title)
	check(g.tannoy.text.contains("The shipyard's launch has been alongside"), "the tannoy says so: \"%s\"" % g.tannoy.text)
	check(g.lbl_money.text == g.cash(g.money), "the top bar shows %s" % g.lbl_money.text)
	await shot("callout_done")
	await set_speed(1)
	var reopened: bool = await wait_for(func(): return g.room_open(r1) and (r1.inside.size() > 0 or r1.served > 0 or not g.STAFFED.has(r1.type)), 20.0, "the mended room to open")
	check(reopened and g.room_open(r1), "the %s is open again" % name1)
	await set_speed(0)
	# Now with the till empty.
	await close_details()
	var r2 = null
	for r in broken_rooms():
		if r != r1:
			r2 = r
	if r2 == null:
		for r in g.rooms:
			if r2 == null and r != r1 and Engineering.wears(r.type) and r.type != "sickbay" and g.seen(r.rect.position) and not Engineering.broken(r):
				r2 = r
		r2.wear = Engineering.BROKEN
		g.breakdown(r2)
		faked("a second room (%s) set to wear 100 and breakdown() called, to have something to be refused for" % g.DEFS[r2.type]["name"])
	var purse: float = g.money
	g.money = 120.0
	faked("money set to $120 for the refusal, and put back afterwards (it was $%d)" % int(purse))
	await sleep(0.4)
	var name2: String = g.DEFS[r2.type]["name"]
	await click_room(r2, "the broken %s" % name2)
	act = g.details.btn_act
	check(act.visible and act.title == "Call out the shipyard: $350", "the button still reads \"%s\"" % act.title)
	await move(centre_of(act))
	await sleep(0.5)
	check(g.menu.hovered == act and g.menu.tip_key != "" and act.tip == "You cannot afford the shipyard just now. They do not do credit at sea.", "its tooltip reads \"%s\"" % act.tip)
	check(act.dear, "the button is drawn as out of reach (dashed, like a room too dear to build)")
	await shot("callout_poor_tip")
	await click_ctrl(act, "Call out the shipyard, with $120")
	await sleep(0.4)
	check(is_equal_approx(g.money, 120.0) and Engineering.broken(r2), "nothing is charged and the %s stays out of order" % name2)
	check(g.tannoy.text == Engineering.no_credit(), "the tannoy refuses: \"%s\"" % g.tannoy.text)
	banner_whole("the refusal")
	await shot("callout_refused")
	g.money = purse
	await sleep(0.2)


func step_7() -> void:
	begin(7)
	await sleep(1.0)
	var rep: String = g.last_report
	var still: int = Engineering.count_broken(g.rooms)
	check(g.report_panel.visible and SCREEN.encloses(Rect2(g.report_panel.global_position, g.report_panel.size)), "the report is on screen")
	check(g.report_panel.global_position.y + g.report_panel.size.y <= g.menu.BAR_Y, "the report ends above the bottom bar")
	check(not g.tannoy.showing(), "the tannoy's banner is down while the report is open")
	for line in rep.split("\n"):
		if line.begins_with("Breakdowns") or line.begins_with("Taken ill") or line.begins_with("Rowdy") or line.begins_with("Profit") or line.begins_with("Passengers"):
			say("   report: %s" % line)
	check(rep.contains("\nBreakdowns: %d. " % g.v_breaks) and g.v_breaks > 0, "there is a Breakdowns line for %d" % g.v_breaks)
	check(still > 0 and rep.contains("%d still out of order: the shipyard will charge %s to mend %s." % [still, g.cash(still * 200.0), "it" if still == 1 else "them"]), "it carries the shipyard's bill for the %d still broken" % still)
	check(rep.contains("\nTaken ill: %d. Treated in the Sick Bay: %d." % [g.v_ill, g.v_treated]) and g.v_ill > 0, "there is a Taken ill line (%d ill, %d treated)" % [g.v_ill, g.v_treated])
	check(rep.contains("\nRowdy passengers: %d. Escorted to bed: %d." % [g.v_rowdy, g.v_escorted]) and g.v_rowdy > 0, "there is a Rowdy passengers line (%d rowdy, %d escorted)" % [g.v_rowdy, g.v_escorted])
	var body: RichTextLabel = g.report_panel.body
	var shown: String = g.report_panel.drawn_text()      # one column or two (scripts/report_view.gd)
	check(shown.contains("Breakdowns: ") and shown.contains("Taken ill: ") and shown.contains("Rowdy passengers: "), "all three are in the text the report draws")
	check(g.report_panel.fits() and g.report_panel.font_px >= 12 and body.get_content_height() <= int(body.size.y), "the report fits its sheet without scrolling (%d of %d px, %d lines)" % [body.get_content_height(), int(body.size.y), body.get_line_count()])
	var body_r := Rect2(body.global_position, body.size)
	check(not body_r.intersects(Rect2(g.btn_next.global_position, g.btn_next.size)), "the text area stops above the Back to port button")
	# One line cannot lie on another: every line of the sheet must start below the one before.
	var apart := true
	var prev := -1.0
	for i in body.get_line_count():
		var y: float = body.get_line_offset(i)
		if i > 0 and y < prev + 8.0:
			apart = false
		prev = y
	check(apart, "no two lines of the report share a height")
	await shot("report")
	var money: float = g.money
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(0.6)
	check(g.phase == g.PH_PORT and not g.report_panel.visible, "back in port")
	check(is_equal_approx(g.money, money - still * 200.0), "the shipyard took $%d (%d to %d)" % [still * 200, int(money), int(g.money)])
	check(Engineering.count_broken(g.rooms) == 0, "nothing is out of order any more")
	check(g.tannoy.text.contains("The shipyard has mended"), "the tannoy reads the bill out: \"%s\"" % g.tannoy.text)
	banner_whole("the homecoming announcement")
	await shot("home_again")


func step_9() -> void:
	begin(9)
	var asking: Array = g.crew.filter(func(c): return c.ask > 0.0)
	if not check(asking.size() >= 2, "at least two of the crew came home wanting a rise (%d)" % asking.size()):
		return
	check(g.tannoy.text.contains("would like a pay rise. See the Purser's Office."), "the tannoy sends you to the Purser's Office")
	var cb = g.menu.btn["crew"]
	await move(centre_of(cb))
	await sleep(0.5)
	check(cb.badge_hot and cb.tip.contains("of the crew would like a pay rise."), "the Crew button's badge is lit and its tooltip reads \"%s\"" % cb.tip.replace("\n", " | "))
	await shot("crew_button_tip")
	await show_filter("rise")
	check(g.office.b["f_rise"].title == "Pay rises: %d" % asking.size() and g.office.rows.size() == asking.size(), "the filter reads \"%s\" and lists them" % g.office.b["f_rise"].title)
	await shot("pay_rises")
	var lucky = g.office.rows[0]
	var unlucky = g.office.rows[1]
	var wage: float = lucky.wage
	var rise: float = lucky.ask
	var bill: float = g.wage_bill()
	var p: Vector2 = await row_point(lucky, g.office.pay_rect(0))
	await move(p)
	check(get_viewport().gui_get_hovered_control() == g.office.list, "the Pay button on %s's row is what the pointer is over" % lucky.name)
	say("click (%d, %d)  \"Pay $%d\" on %s's row" % [int(p.x), int(p.y), int(wage + rise), lucky.name])
	await press(p)
	await sleep(0.4)
	check(lucky.ask == 0.0 and is_equal_approx(lucky.wage, wage + rise), "%s is paid $%d a day, up from $%d" % [lucky.name, int(lucky.wage), int(wage)])
	check(is_equal_approx(g.wage_bill(), bill + rise), "the wage bill rises by $%d" % int(rise))
	check(not g.office.rows.has(lucky) and g.office.b["f_rise"].title == "Pay rises: %d" % (asking.size() - 1), "they leave the list, which now reads \"%s\"" % g.office.b["f_rise"].title)
	await shot("rise_granted")
	# "Not now" says no for this cruise. It changes what the row shows and nothing else: they wait as long as they would have anyway.
	var waited: int = unlucky.waited
	var np: Vector2 = await row_point(unlucky, g.office.wait_rect(0))
	await move(np)
	check(get_viewport().gui_get_hovered_control() == g.office.list, "the Not now button on %s's row is what the pointer is over" % unlucky.name)
	say("click (%d, %d)  \"Not now\" on %s's row" % [int(np.x), int(np.y), unlucky.name])
	await press(np)
	await sleep(0.4)
	check(unlucky.put_off and unlucky.ask > 0.0 and unlucky.waited == waited and g.crew.has(unlucky) and is_equal_approx(g.wage_bill(), bill + rise), "\"Not now\" leaves %s aboard, unpaid and still asking, and the wage bill where it was" % unlucky.name)
	check(g.office.rows.has(unlucky) and g.office.wait_words(unlucky) == ("Will ask once more." if Roster.PATIENCE - waited > 1 else "Leaves after this cruise."), "their row now reads: Told \"not now\". %s" % g.office.wait_words(unlucky))
	await shot("rise_put_off")
	# Pay is still there for a change of heart; Not now has gone, having been said.
	await press(np)
	await sleep(0.3)
	check(unlucky.put_off and unlucky.ask > 0.0 and g.office.asking == null, "a second click where Not now was does nothing")
	await dismiss(unlucky, false)
	check(unlucky.ask > 0.0 and g.crew.has(unlucky), "\"Keep them\" leaves %s aboard and still asking" % unlucky.name)
	await dismiss(unlucky, true)
	await sleep(0.3)
	check(g.office.b["f_rise"].title == "Pay rises: %d" % (asking.size() - 2), "the filter now reads \"%s\"" % g.office.b["f_rise"].title)
	await shot("rise_refused")
	await close_office()


func step_10() -> void:
	begin(10)
	lifeboat_bar("back in port")
	var cb = g.menu.btn["cruise"]
	await move(centre_of(cb))
	await sleep(0.5)
	check(g.menu.hovered == cb and cb.tip.contains("lifeboat seats for only %d. Buy Lifeboats in Dry Dock ($2500)" % g.pax_limit()), "the Cruise button's tooltip reads \"%s\"" % cb.tip)
	await shot("cruise_badge")
	await click_ctrl(cb, "Cruise on the bottom bar")
	await sleep(0.4)
	var dock = g.menu.cruise["dock"]
	check(dock.sub == "Lifeboats are full", "Dry Dock on the shelf reads \"%s\"" % dock.sub)
	await sleep(0.3)
	check(g.menu.tip_key == "", "with its shelf open the Cruise button's tooltip gets out of the shelf's way")
	await shot("cruise_shelf_boats")
	await move(centre_of(dock))
	await sleep(0.5)
	check(g.menu.hovered == dock and g.menu.tip_key != "" and dock.tip.contains("Buy Lifeboats in Dry Dock"), "Dry Dock's own tooltip reads \"%s\"" % dock.tip)
	await shot("dry_dock_tip")
	await click_ctrl(dock, "Dry Dock on the shelf")
	await sleep(0.4)
	check(g.refit_panel.visible, "the Dry Dock opens")
	var row: Dictionary = g.refit_panel.rows["lifeboats"]
	check(row["now"].text == "Seats for 24 passengers" and row["next"].text == "Seats for 48 passengers" and row["cost"].text == "$2,500", "the Lifeboats row reads now \"%s\", next \"%s\", %s" % [row["now"].text, row["next"].text, row["cost"].text])
	await shot("dry_dock")
	var money: float = g.money
	await click_ctrl(row["buy"], "Buy, on the Lifeboats row")
	await sleep(0.4)
	check(g.refit.level("lifeboats") == 1 and g.pax_limit() == 48, "lifeboats are at level 1: seats for %d" % g.pax_limit())
	check(is_equal_approx(g.money, money - 2500.0), "it cost $2,500 (%d to %d)" % [int(money), int(g.money)])
	check(row["now"].text == "Seats for 48 passengers", "the row now reads \"%s\"" % row["now"].text)
	await shot("dry_dock_bought")
	await click_ctrl(g.refit_panel.btn_done, "Done")
	await sleep(0.5)
	check(not g.refit_panel.visible, "the Dry Dock shuts")
	check(cb.badge == "" and not cb.badge_hot and cb.tip == "", "the Cruise button's badge has gone")
	check(g.lbl_status.text.contains("%d beds" % g.total_beds()) and not g.lbl_status.text.contains("lifeboat"), "the top bar reads \"%s\"" % g.lbl_status.text)
	await shot("badge_cleared")


func crew_sheet() -> Array:
	var out: Array = []
	for c in g.crew:
		out.append("%s|%s|%.2f|%d|%.2f|%d" % [c.name, c.role, c.wage, c.trips, c.ask, c.waited])
	out.sort()
	return out


func wear_sheet() -> Dictionary:
	var out := {}
	for r in g.rooms:
		out["%s@%d,%d" % [r.type, r.rect.position.x, r.rect.position.y]] = r.wear
	return out


func step_8() -> void:
	begin(8)
	await hire("engineer")
	await close_office()
	var crew_was: Array = crew_sheet()
	var wear_was: Dictionary = wear_sheet()
	var money: float = g.money
	var voyage: int = g.voyage
	var seats: int = g.pax_limit()
	var worn := 0
	for k in wear_was:
		if float(wear_was[k]) > 0.0:
			worn += 1
	check(worn > 0, "%d rooms carry some wear to be saved" % worn)
	await click_ctrl(g.hud["menu"], "Menu on the top bar")
	await sleep(0.4)
	check(g.menu_bg.visible, "the menu opens")
	var slot: Array = g.menu_rows[3]
	await shot("menu")
	await click_ctrl(slot[2], "Save, on the Slot 3 row")
	await sleep(0.5)
	check(SaveGame.exists(3) and SaveGame.path(3).begins_with("user://playtest/"), "slot 3 is written (in the playtest's own folder)")
	check(slot[1].text.begins_with("Slot 3: Cruise %d, " % voyage) and not slot[3].disabled, "the row reads \"%s\" and its Load button comes alive" % slot[1].text)
	check(g.tannoy.text == "Game saved in slot 3.", "the tannoy says \"%s\"" % g.tannoy.text)
	await shot("saved")
	var ng: Button = null
	for ch in g.menu_panel.get_children():
		if ch is Button and ch.text == "New game":
			ng = ch
	await click_ctrl(ng, "New game")
	await sleep(0.3)
	check(ng.text == "Sure? Click again", "it asks \"%s\"" % ng.text)
	await shot("new_game_sure")
	var old_id: int = g.get_instance_id()
	await click_ctrl(ng, "New game, again")
	var fresh: bool = await wait_for(func(): return is_instance_valid(g) and g.get_instance_id() != old_id and g.menu != null, 20.0, "a new game")
	await sleep(1.5)
	if not check(fresh and g.rooms.is_empty() and g.crew.is_empty() and g.voyage == 0, "a brand new game: no rooms, no crew, cruise 1"):
		return
	await shot("new_game")
	await click_ctrl(g.hud["menu"], "Menu on the top bar")
	await sleep(0.4)
	slot = g.menu_rows[3]
	check(slot[1].text.begins_with("Slot 3: Cruise %d, " % voyage), "Slot 3 is still listed: \"%s\"" % slot[1].text)
	await click_ctrl(slot[3], "Load, on the Slot 3 row")
	await sleep(0.8)
	check(not g.menu_bg.visible and g.phase == g.PH_PORT and g.voyage == voyage, "the save loads: in port, after cruise %d" % voyage)
	check(is_equal_approx(g.money, money), "money is the same ($%d)" % int(g.money))
	check(g.count_crew("engineer") == 1 and g.count_crew("officer") == 1, "one engineer and one Master-at-Arms aboard")
	check(crew_sheet() == crew_was, "every crew member is back with the same name, job, wage, service and request (%d of them)" % g.crew.size())
	check(g.count_rooms("sickbay") == 1, "the Sick Bay is there")
	var wear_now: Dictionary = wear_sheet()
	var same: bool = wear_now.size() == wear_was.size()
	for k in wear_was:
		if not wear_now.has(k) or absf(float(wear_now[k]) - float(wear_was[k])) > 0.001:
			same = false
			say("   wear differs at %s: %s against %s" % [k, str(wear_was[k]), str(wear_now.get(k, "(no room)"))])
	check(same, "every room is where it was with the wear it had (%d rooms, %d of them worn)" % [wear_now.size(), worn])
	check(g.pax_limit() == seats and g.boats_short() == 0, "the lifeboats bought are still bought (%d seats)" % g.pax_limit())
	check(g.tannoy.text.begins_with("Welcome back, Captain."), "the tannoy says \"%s\"" % g.tannoy.text)
	await shot("loaded")
	# And as a player would check it: the office, and a worn room.
	await open_office("crew")
	await sleep(0.3)
	check(g.office.b["f_engineer"].title == "Engineers: 1" and g.office.b["f_officer"].title == "Masters-at-Arms: 1", "the office reads \"%s\" and \"%s\"" % [g.office.b["f_engineer"].title, g.office.b["f_officer"].title])
	await shot("loaded_crew")
	await close_office()
	var most = null
	for r in g.rooms:
		if Engineering.wears(r.type) and r.rect.position.x < 26 and (most == null or r.wear > most.wear):
			most = r
	await click_room(most, "the most worn room, the %s" % g.DEFS[most.type]["name"])
	check(str(rows().get("Condition", "")) == Engineering.word(most) and most.wear > 0.0, "its Condition reads \"%s\" (wear %d%%)" % [rows().get("Condition", "(missing)"), int(most.wear)])
	await shot("loaded_room")


func finish() -> void:
	if over:
		return
	over = true
	await shot("end")
	for slot in 4:
		if SaveGame.path(slot).begins_with("user://playtest/") and SaveGame.exists(slot):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path(slot)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://playtest"))
	print("")
	var bad := 0
	for n in steps:
		var f: Array = fails.get(n, [])
		var state := "PASS" if f.is_empty() and int(passes.get(n, 0)) > 0 else ("FAIL" if not f.is_empty() else "NOT RUN")
		if state != "PASS":
			bad += 1
		print("%s STEP %2d  %-7s  %-56s  %d checks held%s" % [tag, n, state, steps[n], int(passes.get(n, 0)), "" if f.is_empty() else ", %d did not" % f.size()])
		for line in f:
			print("                 did not hold: %s" % line)
	for f in fails.get(0, []):
		bad += 1
		print("%s START    did not hold: %s" % [tag, f])
	print("")
	for line in setup_done:
		print("%s SETUP    %s" % [tag, line])
	for line in notes:
		print("%s NOTE     %s" % [tag, line])
	if not events_met.is_empty():
		print("%s EVENTS   answered with the first choice: %s" % [tag, ", ".join(PackedStringArray(events_met))])
	print("PLAYTEST %s: %s  (%d of %d steps; %d clicks, %d screenshots, %.0f seconds)" % [tag, "PASS" if bad == 0 else "FAIL", steps.size() - bad, steps.size(), clicks, shot_n, t])
	get_tree().quit(0 if bad == 0 else 1)
