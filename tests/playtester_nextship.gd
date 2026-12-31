extends "res://tests/playtester_advice.gd"
# Cruise Shipulator - a ship retired, another taken, and the first one fetched back, by a pilot made of code with a real mouse.
#
# Run in a real window:
#   godot --path . -- --playtest=nextship --bigship --silent
#
# It starts on the big two-deck ship. It opens the Dry Dock's third page before it can afford a new command and reads how far off that is; is given the money;
# picks the Duchess, three of the crew, says yes, no, and then yes twice; does what the Purser says to an empty paddle
# steamer until she is worth sailing; sails her once; visits the Hall of Ships; retires her too, on three stars, for the
# Spirit of Grimsby; and loads the first ship's copy from the Ship's Log.
# What it SETS UP rather than waits for (four stars and $750,000, for two) is printed as NEXTSHIP SETUP lines.
# Screenshots go to nextship_NN_name.png in the project folder (git ignores them), and its saves to a "playtest" folder of
# their own, which it removes.

const Hall = preload("res://scripts/hall.gd")
const Hulls = preload("res://scripts/hulls.gd")

const NEXT_STEPS := {
	1: "The Dry Dock's third page, before there is the money",
	2: "The Purser names it, and the hull and three crew are picked",
	3: "Two confirmations, and a no between them",
	4: "An empty paddle steamer, filled as the Purser says",
	5: "Her first cruise",
	6: "The Hall of Ships and the goal",
	7: "A second ship retired, on three stars",
	8: "The first ship back again, from the Ship's Log",
}
const HULL := "duchess"

var was := {}


func _ready() -> void:
	steps = NEXT_STEPS
	tag = "NEXTSHIP"
	stem = "nextship"
	run()


func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))
	await sleep(1.5)
	step = 1
	if not check(g.phase == g.PH_PORT and g.hull == "" and g.crew.size() > 3 and g.hall.ships.is_empty(), "started in port on the first ship, with %d crew and an empty Hall" % g.crew.size()):
		finish()
		return
	g.gazette.stars = 4
	g.money = 612000.0
	g.voyage = 31
	g.hall.best = 87.0
	for i in g.crew.size():
		g.crew[i].trips = [12, 7, 3, 1][i % 4]
	faked("four stars, $612,000, thirty-one cruises behind her, the best of them rated 87, and a crew with stripes (gazette.stars, money, voyage, hall.best, crew.trips)")
	for goal in g.career.GOALS:
		if str(goal["tier"]) != "captaincy" and str(goal["id"]) != "five_star":
			g.career.done[goal["id"]] = true
	g.season.pennants = ["tour", "dry"]
	faked("the goals such a captain would have, and two pennants (career.done, season.pennants)")
	g.weather.force = Weather.CALM
	g.no_events = true
	g.charters.on = false
	g.season.on = false
	faked("calm forecasts, no events, no letters")
	await frames(4)
	await step_page()
	await step_pick()
	await step_confirm()
	if g.hull != HULL:
		finish()
		return
	await step_fill()
	await step_sail()
	if g.voyage != 1:
		finish()
		return
	await step_hall()
	await step_again()
	if g.hull != "grimsby":
		finish()
		return
	await step_back()
	finish()


func open_page() -> void:
	await open_shelf()
	await click_ctrl(g.menu.cruise["dock"], "Dry Dock on the shelf")
	await sleep(0.5)
	check(g.refit_panel.visible, "the Dry Dock opens")
	await click_ctrl(g.refit_panel.tabs[2], "New command, the third page")
	await sleep(0.5)
	check(g.hall.page.is_visible_in_tree(), "the third page is up")


func step_page() -> void:
	begin(1)
	await open_page()
	var p = g.hall.page
	say("   the strip: %s | %s | %s" % [p.lbl_far.text, p.lbl_money.text, p.lbl_stars.text])
	check(p.lbl_money.text.contains("$612,000") and p.lbl_money.text.contains("$750,000"), "it shows how far along she is: \"%s\"" % p.lbl_money.text)
	for id in p.cards:
		check(p.cards[id]["btn"].disabled and SCREEN.encloses(ink_of(p.cards[id]["btn"])), "%s is on show and cannot be had yet" % Hulls.title(id))
	await shot("not_yet")
	await shut_dock()


func step_pick() -> void:
	begin(2)
	g.money = 750000.0
	faked("the last $138,000 (g.money)")
	for up in Advice.YARD:
		g.refit.set_level(up, g.refit.max_level(up))
	g.apply_refit()
	g.advice.order = ["command"]
	faked("everything in the yard is fitted, and the Purser's list is cut to the new command, which he names last of all (advice.order)")
	if await strip_says("command", "Purser's advice: a new command, $750,000", "Dry Dock"):
		await shot("strip_command")
		await click_strip()
	else:
		await open_page()
	g.advice.order = Advice.ORDER
	var p = g.hall.page
	if not check(g.refit_panel.visible and p.is_visible_in_tree() and p.shelf.visible, "the page is open, and the three hulls are on show"):
		return
	await shot("three_hulls")
	await click_ctrl(p.cards[HULL]["btn"], "the Duchess's button")
	await sleep(0.5)
	check(p.sheet.visible and p.btn_retire.disabled, "the handover sheet, and nothing to press until three are picked")
	for l in Hall.COMES:
		check(p.lbl_comes.text.contains(l), "comes along: %s" % l)
	for l in Hall.STAYS:
		check(p.lbl_stays.text.contains(l), "stays: %s" % l)
	fits_box(p.lbl_comes, "what comes along")
	fits_box(p.lbl_stays, "what stays")
	for i in [0, 3, 4]:
		var b: Button = p.hands_box.get_child(i)
		await click_ctrl(b, b.text.replace("\n", ", "))
		await sleep(0.2)
	check(p.picked.size() == 3 and not p.btn_retire.disabled, "three are picked: %s" % str(p.picked.map(func(c): return c.name)))
	await shot("handover_sheet")


func step_confirm() -> void:
	begin(3)
	var p = g.hall.page
	was = {"money": g.money, "voyage": g.voyage, "rooms": g.rooms.size(), "beds": g.total_beds(), "crew": crew_sheet(), "rank": g.career.rank(), "done": g.career.done_count(), "names": p.picked.map(func(c): return c.name)}
	await click_ctrl(p.btn_retire, "Retire her")
	await sleep(0.4)
	check(p.ask.visible and g.hull == "" and SaveGame.kept().is_empty(), "the first press only asks: \"%s\"" % p.lbl_ask.text.replace("\n", " / "))
	check(p.lbl_ask.text.contains("copy"), "and says there will be a copy of the save")
	fits_box(p.lbl_ask, "the question")
	await shot("second_question")
	await click_ctrl(p.btn_no, "No")
	await sleep(0.3)
	check(not p.ask.visible and g.hull == "" and g.money == float(was["money"]) and SaveGame.kept().is_empty(), "no is no: nothing has changed")
	await click_ctrl(p.btn_retire, "Retire her, again")
	await sleep(0.3)
	await click_ctrl(p.btn_yes, "Yes")
	await sleep(1.0)
	check(g.hull == HULL and g.money == Hall.START and g.rooms.is_empty() and g.voyage == 0, "she is the Duchess, with $%d and an empty deck" % int(g.money))
	var came: Array = g.crew.map(func(c): return c.name)
	came.sort()
	was["names"].sort()
	check(came == was["names"], "the three came along: %s" % str(g.crew.map(func(c): return c.name)))
	check(g.career.rank() == int(was["rank"]) and g.season.pennants == ["tour", "dry"], "and the rank and the pennants")
	check(SaveGame.kept().size() == 1 and SaveGame.path(SaveGame.kept()[0]) == "user://playtest/retired_1.json" and FileAccess.file_exists("user://playtest/retired_1.json"), "the copy is in a file of its own")
	say("   tannoy: \"%s\"" % g.tannoy.text)
	banner_whole("the handover")
	await shot("empty_duchess")


func step_fill() -> void:
	begin(4)
	await click_ctrl(g.menu.btn["build"], "Build on the bottom bar")
	await sleep(0.3)
	for type in ["checkin", "cabins", "cabins", "cabins"]:
		await click_ctrl(g.menu.tiles[type], "the %s tile" % type)
		await sleep(0.3)
		var spot: Vector2i = open_spot(type)
		var n: int = g.rooms.size()
		await place(type, spot)
		check(g.rooms.size() == n + 1, "%s is built" % type)
		await drop_tool()
	await shut_shelf()
	for i in 24:
		if g.menu.open != "cruise":
			await open_shelf()
		await sleep(0.7)
		var a: Dictionary = g.advice.best(g, g.money - 700.0)
		var top: Dictionary = g.advice.best(g)
		if a.is_empty() or not a["afford"] or str(a.get("id", "")) != str(top.get("id", "")) or str(a["id"]) == "stores":
			break
		say("   advice %d: %s" % [i + 1, Advice.say(top)])
		check(not Advice.say(top).contains("upper deck"), "never an upper deck")
		var open: String = str(top["open"])
		await click_strip()
		if open.begins_with("build:"):
			var type: String = open.substr(6)
			var spot: Vector2i = open_spot(type)
			if not check(g.tool == type and spot.x >= 0, "%s in hand, and room for it" % type):
				break
			var n: int = g.rooms.size()
			await place(type, spot)
			if not check(g.rooms.size() == n + 1, "%s is built" % type):
				break
			await drop_tool()
			await shut_shelf()
		elif open.begins_with("crew:"):
			var crew: int = g.crew.size()
			await click_ctrl(g.office.b["hire"], "Hire")
			await sleep(0.3)
			var hired: bool = check(g.crew.size() == crew + 1, "%s is hired" % open.substr(5))
			await close_office()
			if not hired:
				break
		elif open == "dock":
			await buy_in_dock(str(top["do"][1]))
			await shut_dock()
		else:
			note("the pilot does not follow \"%s\"" % open)
			break
	await shut_shelf()
	check(g.total_beds() > 0 and g.count_rooms("buffet") > 0, "she has %d beds and somewhere to eat, with $%d left" % [g.total_beds(), int(g.money)])
	await shot("duchess_fitted")


func step_sail() -> void:
	begin(5)
	await stock_hold()
	if not await board("the Duchess's first cruise"):
		return
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_SEA and g.day_t > 20.0, 300.0, "the first morning at sea")
	await set_speed(1)
	await sleep(1.0)
	await shot("duchess_at_sea")
	await to_report(500.0)
	if g.phase != g.PH_REPORT:
		return
	await report_fits("her first cruise")
	check(g.career.done.has("second_command") or g.last_report.contains("Second Command"), "Second Command is ticked off")
	await shot("first_report")
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(1.4)
	check(g.phase == g.PH_PORT and g.voyage == 1, "home, one cruise sailed")


func step_hall() -> void:
	begin(6)
	await click_ctrl(g.hud["goals"], "Goals on the top bar")
	await sleep(0.5)
	var gp = g.career_panel
	check(gp.visible and gp.heads.any(func(h): return h.visible and h.text == "The Next Ship"), "Goals opens with The Next Ship on it")
	goals_page(gp, "Goals, the last page")
	await shot("goals")
	await click_ctrl(gp.btn_done, "Done")
	await sleep(0.4)
	await open_page()
	await click_ctrl(g.hall.page.btn_hall, "Hall of Ships, on the page")
	await sleep(0.6)
	var p = g.hall.panel
	check(p.visible and p.shown().size() == 2 and str(p.shown()[0]["hull"]) == "" and int(p.shown()[0]["cruises"]) == int(was["voyage"]) and p.shown()[0]["pennants"] == ["tour", "dry"], "the Hall has the first ship, her %d cruises and both pennants, and the Duchess still afloat" % int(was["voyage"]))
	await shot("hall")
	await click_ctrl(p.btn_close, "out of the Hall")
	await sleep(0.4)
	check(not p.visible and g.refit_panel.visible, "and back to the Dry Dock")
	await shut_dock()


func step_again() -> void:
	begin(7)
	var p = g.hall.page
	g.gazette.stars = 2
	g.money = 760000.0
	g.hall.best = 77.0
	faked("two stars and $760,000 (gazette.stars, money, hall.best)")
	await open_page()
	check(p.lbl_stars.text == "She has two of the three it takes" and p.cards["grimsby"]["why"].text == "Needs three stars" and p.cards[HULL]["btn"].text == "You are standing on her", "three stars are asked of a second ship: \"%s\"" % p.lbl_stars.text)
	await shot("three_wanted")
	await shut_dock()
	g.gazette.stars = 3
	faked("the third star (gazette.stars)")
	await open_page()
	check(not p.cards["grimsby"]["btn"].disabled and not p.cards["reluctant"]["btn"].disabled and p.cards[HULL]["btn"].disabled, "two hulls to choose from, and not the one she is")
	await click_ctrl(p.cards["grimsby"]["btn"], "the Spirit of Grimsby's button")
	await sleep(0.5)
	for i in 3:
		await click_ctrl(p.hands_box.get_child(i), "hand %d" % (i + 1))
		await sleep(0.2)
	var before := {"anchors": g.career.anchors(), "done": g.career.done_count(), "pennants": g.season.pennants.duplicate(), "names": p.picked.map(func(c): return c.name)}
	check(before["names"].size() == 3, "three more picked: %s" % str(before["names"]))
	await click_ctrl(p.btn_retire, "Retire her")
	await sleep(0.4)
	fits_box(p.lbl_ask, "the second ship's question")
	await shot("second_time_question")
	await click_ctrl(p.btn_yes, "Yes")
	await sleep(1.0)
	var came: Array = g.crew.map(func(c): return c.name)
	came.sort()
	before["names"].sort()
	check(g.hull == "grimsby" and g.money == Hall.START and g.voyage == 0 and g.rooms.is_empty() and g.upper_deck and g.lifts.size() == 2, "she is the Spirit of Grimsby, with $%d, two decks and two lifts" % int(g.money))
	check(came == before["names"] and g.career.anchors() == int(before["anchors"]) and g.career.done_count() == int(before["done"]) and g.season.pennants == before["pennants"], "the three came, and not an anchor or a pennant more or less")
	check(SaveGame.kept().size() == 2 and g.hall.ships.size() == 2 and str(g.hall.ships[1]["hull"]) == HULL and (g.hall.ships[1]["pennants"] as Array).is_empty() and int(g.hall.ships[1]["cruises"]) == 1, "two copies and two ships in the Hall, and the Duchess claims no pennant of the first ship's")
	banner_whole("the second handover")
	await shot("empty_grimsby")
	await open_page()
	await click_ctrl(g.hall.page.btn_hall, "Hall of Ships, on the page")
	await sleep(0.6)
	check(g.hall.panel.shown().size() == 3, "two in the Hall and one afloat")
	await shot("hall_two")
	await click_ctrl(g.hall.panel.btn_close, "out of the Hall")
	await sleep(0.3)
	await shut_dock()


func step_back() -> void:
	begin(8)
	await click_ctrl(g.hud["menu"], "Menu on the top bar")
	await sleep(0.5)
	var row = g.hall.log_row
	check(g.menu_bg.visible and row.is_visible_in_tree() and SCREEN.encloses(Rect2(g.menu_panel.global_position, g.menu_panel.size)), "the Ship's Log has a line for her, and still fits the screen")
	check(row.lbl.get_theme_font("font").get_string_size(row.lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= row.lbl.size.x, "all of it can be read: \"%s\"" % row.lbl.text)
	check(row.lbl.text.begins_with("Copy 2, Duchess"), "the newest first")
	await click_ctrl(row.btn_older, "Next copy")
	await sleep(0.3)
	check(row.lbl.text.begins_with("Copy 1, Adequate"), "and then the first ship: \"%s\"" % row.lbl.text)
	await shot("ships_log")
	await click_ctrl(row.btn_load, "Load, on her line")
	await sleep(0.3)
	check(g.hull == "grimsby" and row.btn_load.text.begins_with("Sure"), "it asks: \"%s\" \"%s\"" % [row.btn_load.text, row.note.text])
	await shot("log_sure")
	await click_ctrl(row.btn_load, "Load, again")
	await sleep(1.0)
	check(not g.menu_bg.visible and g.hull == "" and g.money == float(was["money"]) and g.voyage == int(was["voyage"]) and g.rooms.size() == int(was["rooms"]) and g.total_beds() == int(was["beds"]) and crew_sheet() == was["crew"], "the first ship is back: $%d, %d rooms, %d beds, %d crew, %d cruises" % [int(g.money), g.rooms.size(), g.total_beds(), g.crew.size(), g.voyage])
	check(g.hall.ships.is_empty() and FileAccess.file_exists("user://playtest/retired_1.json"), "the Hall is as it was before, and the copy is still in its file")
	await shot("first_ship_back")
