extends "res://tests/playtester_lategame.gd"
# Cruise Shipulator - the Purser's Advice, followed by a pilot made of code who does as he is told.
#
# Run in a real window:
#   godot --path . -- --playtest=advice --silent
#
# It starts on the ordinary test ship with the launch lifeboats and a full purse, opens the Cruise shelf, reads the strip
# along its top, clicks it, and checks that the door it opens is the one that sells the thing: Dry Dock for Lifeboats, the
# Build shelf with the Buffet already in hand, the Purser's Office on the right trade, Provisions, the View shelf for an
# upper deck, Build again with the Stairs in hand, Dry Dock for Tenders when she has outgrown her route, for another
# gangway, and its Follies page. Each time it buys what was advised, with the mouse, and checks that the Purser stops
# asking for it. Then it sails a cruise and does the same from the button at the foot of the report.
# What it SETS UP rather than waits for is printed as ADVICE SETUP lines.
# Screenshots go to advice_NN_name.png in the project folder (git ignores them), and its saves to a "playtest" folder of
# their own, which it removes.

const Advice = preload("res://scripts/advice.gd")
const Gangways = preload("res://scripts/gangways.gd")

const ADVICE_STEPS := {
	1: "The strip on the Cruise shelf: Lifeboats, and Dry Dock",
	2: "A room she is short of: Build, with the tool in hand",
	3: "A steward for it, and one to relieve them: the Purser's Office",
	4: "Bare shelves last cruise: Provisions",
	5: "No deck left: View, a second deck, and stairs to it",
	6: "A port outgrown: Tenders",
	7: "A crowd at the gangway, and a folly: Dry Dock's two pages",
	8: "The button on the report",
}


func _ready() -> void:
	steps = ADVICE_STEPS
	tag = "ADVICE"
	stem = "advice"
	run()


# ---------------------------------------------------------------- reading the strip, and clicking it
func strip_says(id: String, begins: String, door: String) -> bool:
	# Opens the shelf and reads the strip: is this what he advises, can all of it be read, and does it say where a click goes?
	await open_shelf()
	await sleep(0.7)      # he looks twice a second
	var s = g.menu.advice_strip
	var a: Dictionary = g.advice.best(g)
	check(s.is_visible_in_tree() and s.title == Advice.say(a), "the strip is up and reads \"%s\"" % s.title)
	var ok: bool = check(str(a.get("id", "")) == id and s.title.begins_with(begins), "it is the rule \"%s\", and begins \"%s\"" % [id, begins])
	check(s.sub == door, "at its far end it says where a click goes: \"%s\"" % s.sub)
	check(strip_room(s) >= 0.0, "all of the line fits the strip (%d px to spare)" % int(strip_room(s)))
	return ok


func strip_room(s) -> float:
	# The strip draws its own words, at 13 pt or 12 (scripts/shelf_button.gd): what is left over at 12.
	var f: Font = ThemeDB.fallback_font
	var cut: int = s.title.find(": ")
	var words: float = s.heavy().get_string_size(s.title.substr(0, cut + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6.0 + f.get_string_size(s.title.substr(cut + 2), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	return s.size.x - 24.0 - (0.0 if s.sub == "" else f.get_string_size(s.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 30.0) - words


func click_strip() -> void:
	await click_ctrl(g.menu.advice_strip, "the Purser's strip")
	await sleep(0.5)


func buy_in_dock(id: String) -> void:
	# In the Dry Dock: Buy on that row, then Done.
	var row: Dictionary = g.refit_panel.rows[id]
	var paid: float = g.refit.spent()      # not the till: a goal may pay out on the same click
	var cost: float = g.refit.next_cost(id)
	var level: int = g.refit.level(id)
	await click_ctrl(row["buy"], "Buy, on the %s row" % id)
	await sleep(0.4)
	check(g.refit.level(id) == level + 1 and is_equal_approx(g.refit.spent(), paid + cost), "%s: level %d, for $%d" % [id, g.refit.level(id), int(cost)])


func shut_dock() -> void:
	await click_ctrl(g.refit_panel.btn_done, "Done")
	await sleep(0.4)
	check(not g.refit_panel.visible, "the Dry Dock shuts")


func place(what: String, c: Vector2i) -> void:
	# The tool the Purser put in hand, clicked on to the deck.
	await point_at(tile_px(c))
	await move(tile_px(c) + Vector2(2, 0))
	await move(tile_px(c))
	check(get_viewport().gui_get_hovered_control() == null, "nothing lies over the deck at %s (found %s)" % [str(c), under_pointer()])
	await click_at(tile_px(c), "the deck at %s, to place %s" % [str(c), what])
	await sleep(0.3)


func drop_tool() -> void:
	await press(tile_px(Vector2i(12, 9 + g.view_deck * g.DECK_OFF)), MOUSE_BUTTON_RIGHT)
	check(g.tool == "", "a right-click puts the tool down")


func open_spot(type: String) -> Vector2i:
	# Where the room would go on the deck in view, clear of the shelf and the info box.
	for y in range(3, 16):
		for x in range(5, 31):
			var c := Vector2i(x, y + g.view_deck * g.DECK_OFF)
			if g.can_place(type, c, g.door) and tile_px(c).x < 880.0 and tile_px(c).y > 150.0 and tile_px(c).y < 560.0:
				return c
	return Vector2i(-1, -1)


# ================================================================ the session
func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))
	await sleep(1.5)
	step = 1
	if not check(g.phase == g.PH_PORT and g.total_beds() == 40 and g.pax_limit() == 24 and not g.upper_deck, "started in port on the test ship with the launch lifeboats: %d beds, %d seats" % [g.total_beds(), g.pax_limit()]):
		finish()
		return
	g.money = 90000.0
	faked("the purse holds $90,000 (g.money)")
	g.weather.force = Weather.CALM
	faked("every forecast is calm (weather.force = CALM)")
	g.no_events = true
	faked("no events (g.no_events): this session is about one line of text")
	g.reputation = 85.0
	g.demand = 1.0
	faked("a reputation of 85, which sells every bed")
	await frames(4)
	await shelf_lifeboats()
	await shelf_build()
	await shelf_steward()
	await shelf_stores()
	await shelf_deck()
	await shelf_tenders()
	await shelf_gangway_and_folly()
	await from_the_report()
	finish()


func shelf_lifeboats() -> void:
	begin(1)
	if not await strip_says("lifeboats", "Purser's advice: Lifeboats, $2,500. 40 beds and 24 lifeboat seats: there is custom for 40, and 16 are turned away.", "Dry Dock"):
		return
	no_overlap([["the strip", g.menu.advice_strip], ["Voyage", g.menu.cruise["voyage"]], ["Dry Dock", g.menu.cruise["dock"]], ["Fireworks", g.menu.cruise["fireworks"]], ["the bottom bar's Build", g.menu.btn["build"]]], "the Cruise shelf with a strip")
	await shot("strip_lifeboats")
	await click_strip()
	check(g.refit_panel.visible and g.refit_panel.page_on == 0 and g.menu.open == "", "the Dry Dock opens at its first page, and the shelf is put away")
	await shot("dock_from_strip")
	await buy_in_dock("lifeboats")
	await shut_dock()
	check(g.advice.rule(g, "lifeboats").is_empty(), "with seats for all her beds he says no more about Lifeboats")


func shelf_build() -> void:
	begin(2)
	g.hire("steward")
	faked("a relief steward is aboard already (hire): he would ask for one first, and step 3 is about stewards")
	if not await strip_says("wants", "Purser's advice: a Buffet, $2,500. Buffets 1 of 2 for 40 aboard.", "Build"):
		return
	await click_strip()
	check(g.menu.open == "build" and g.tool == "buffet" and g.details.visible and g.details.mode == "build", "the Build shelf opens with a Buffet in hand and its card up")
	await shot("build_from_strip")
	var spot: Vector2i = open_spot("buffet")
	if check(spot.x >= 0, "there is deck for it, as he said"):
		await place("the Buffet", spot)
	check(g.count_rooms("buffet") == 2, "a second Buffet stands on the deck")
	await drop_tool()
	await shut_shelf()


func shelf_steward() -> void:
	begin(3)
	g.dismiss(crew_of("steward")[-1])
	faked("and is let go again (dismiss), so that a room is shut")
	if not await strip_says("steward", "Purser's advice: a steward, $60 a day. 7 rooms want one and there are 6: the rest stay shut.", "Purser's Office"):
		return
	await click_strip()
	check(g.office.visible and g.office.tab == "hire" and g.office.job == "steward" and g.menu.open == "", "the Purser's Office opens at its hiring page, on stewards")
	await shot("office_from_strip")
	var n: int = g.count_crew("steward")
	await click_ctrl(g.office.b["hire"], "Hire")
	await sleep(0.4)
	check(g.count_crew("steward") == n + 1 and g.advice.rule(g, "steward").is_empty(), "a seventh steward is aboard, and every room is open")
	await close_office()
	if not await strip_says("relief", "Purser's advice: a relief steward, $60 a day. 7 rooms, 7 stewards, and all of them sleep. She wants 1 to spare", "Purser's Office"):
		return
	await shot("strip_relief")
	await click_strip()
	check(g.office.visible and g.office.tab == "hire" and g.office.job == "steward", "the Purser's Office again, on stewards")
	await click_ctrl(g.office.b["hire"], "Hire")
	await sleep(0.4)
	check(g.count_crew("steward") == n + 2 and g.advice.rule(g, "relief").is_empty(), "an eighth, to relieve the others, and he asks for no more")
	await close_office()


func shelf_stores() -> void:
	begin(4)
	g.last_missed = 90
	faked("90 customers found a shelf empty last cruise (g.last_missed)")
	if not await strip_says("stores", "Purser's advice: stores for the hold, $", "Provisions"):
		return
	await shot("strip_stores")
	await click_strip()
	check(g.prov_panel.visible, "the provisions panel opens")
	await click_ctrl(g.prov_panel.btn_auto, "Auto-fill")
	await sleep(0.3)
	await click_ctrl(g.prov_panel.btn_done, "Done")
	await sleep(0.4)
	check(not g.prov_panel.visible and g.advice.rule(g, "stores").is_empty(), "with the hold filled he says no more about it")


func shelf_deck() -> void:
	begin(5)
	# Every clear stretch of deck is filled, as a ship that has grown fills it: with Crew Messes, and then walls where not even Toilets should go.
	var put := 0
	for kind in ["mess", "toilet"]:
		for i in 60:
			var s: Array = Advice.scan(g, kind)
			if s.is_empty():
				break
			if kind == "mess":
				g.place_room("mess", s[0], int(s[1]), true)
			else:
				g.walls[s[0]] = true
				g.rebuild_nav()
			put += 1
	faked("the main deck is filled: %d Crew Messes and walls where there was still room for Toilets (place_room, walls)" % put)
	if not await strip_says("wants", "Purser's advice: an upper deck, $6,000. There is no clear deck left for more Toilets. A second deck doubles it, and wants stairs.", "View"):
		return
	await shot("strip_upper_deck")
	await click_strip()
	check(g.menu.open == "view" and g.menu.viewb["deck"].is_visible_in_tree(), "the View shelf opens, with Add deck on it")
	await shot("view_from_strip")
	var money: float = g.money
	await click_ctrl(g.menu.viewb["deck"], "Add deck")
	await sleep(0.3)
	await click_ctrl(g.menu.viewb["deck"], "Add deck again, as the tannoy asks")
	await sleep(0.4)
	check(g.upper_deck and is_equal_approx(g.money, money - g.UPPER_COST), "there is an upper deck, for $%d" % int(g.UPPER_COST))
	if not await strip_says("stairs", "Purser's advice: Stairs, $300. The upper deck has no way up.", "Build"):
		return
	await shot("strip_stairs")
	await click_strip()
	check(g.menu.open == "build" and g.tool == "stairs", "the Build shelf opens with the Stairs in hand")
	var foot := Vector2i(-1, -1)
	for x in range(8, 26):
		for y in [9, 10, 8, 11]:
			var c := Vector2i(x, y + g.view_deck * g.DECK_OFF)
			var lo := Vector2i(x, y)
			if foot.x < 0 and g.walkable(lo) and g.walkable(lo + Vector2i(0, g.DECK_OFF)) and not g.reserved(lo):
				foot = c
	await place("the Stairs", foot)
	check(g.stairs.size() == 2, "a flight of stairs joins the decks")
	await shot("stairs_built")
	await drop_tool()
	await shut_shelf()
	if not await strip_says("wants", "Purser's advice: Toilets, $600. Toilets 2 of 3 for 40 aboard.", "Build"):
		return
	await click_ctrl(g.menu.btn["cruise"], "Cruise again, to put the shelf away")
	g.show_deck(0)
	faked("the main deck is brought back into view (show_deck), which is where a player might be looking")
	await strip_says("wants", "Purser's advice: Toilets, $600.", "Build")
	await click_strip()
	check(g.tool == "toilet" and g.view_deck == 1, "the Toilets are in hand, and the deck in view is the one with room for them")
	await place("the Toilets", open_spot("toilet"))
	check(g.count_rooms("toilet") == 3, "a third Toilets, upstairs")
	await shot("toilets_upstairs")
	await drop_tool()
	await shut_shelf()
	await click_ctrl(g.menu.btn["view"], "View")
	await sleep(0.3)
	await click_ctrl(g.menu.viewb["main"], "Main deck")
	await sleep(0.3)
	check(g.view_deck == 0, "back on the main deck")
	await shut_shelf()


func shelf_tenders() -> void:
	begin(6)
	var added := 0
	for i in 8:
		var s: Array = Advice.scan(g, "cabins")
		if g.total_beds() < 72 and not s.is_empty() and g.place_room("cabins", s[0], int(s[1]), true) != null:
			added += 1
	g.refit.set_level("lifeboats", 2)
	g.stops = ["flipflop_cay"]
	g.last_missed = 0      # step 4 planted 90 at an empty shelf, and stores come before everything else
	faked("%d more Cabin Blocks and Lifeboats for 80, and a route to Flip-Flop Cay, which takes 60 (place_room, set_level, stops): she carries %d" % [added, g.ship_size()])
	if not await strip_says("port", "Purser's advice: Tenders, $9,000. Flip-Flop Cay takes ships carrying up to 60, and she will not sail the route as planned.", "Dry Dock"):
		return
	check(g.menu.cruise["voyage"].sub == "A port is too small", "the Voyage button beside it says the same: \"%s\"" % g.menu.cruise["voyage"].sub)
	await shot("strip_tenders")
	await click_strip()
	check(g.refit_panel.visible and g.refit_panel.page_on == 0, "the Dry Dock opens")
	await buy_in_dock("tenders")
	await shot("tenders_bought")
	await shut_dock()
	check(g.advice.rule(g, "port").is_empty() and Ports.validate(g.stops, g.unlocked, g.ship_size(), Seats.reach(g)) == "", "the route will have her now, and he says no more about it")


func shelf_gangway_and_folly() -> void:
	begin(7)
	var paint: Dictionary = g.carpets.duplicate()
	g.carpets.clear()
	g.rebuild_nav()
	g.advice.order = ["corridor"]
	g.advice.carpet_from = 60
	faked("the carpets are taken up, the Purser's list is cut to the corridors, and he asks for them from 60 aboard and not 150")
	if await strip_says("corridor", "Purser's advice: Corridors, $%d. Not a square of carpet on a ship of %d." % [g.ship_size() * int(g.CARPET_COST), g.ship_size()], "Build"):
		await shot("strip_corridors")
		await click_strip()
		check(g.tool == "carpet", "the Build shelf opens with the Corridor tool in hand")
		await shot("corridor_in_hand")
		await drop_tool()
		await shut_shelf()
	g.carpets = paint
	g.rebuild_nav()
	g.advice.carpet_from = Advice.CARPET_FROM
	g.advice.order = ["gangway"]
	faked("the Purser's list is cut to the gangways (advice.order), which come after a good deal else")
	if await strip_says("gangway", "Purser's advice: a Second Gangway, $1,500. ", "Dry Dock"):
		await shot("strip_gangway")
		await click_strip()
		check(g.refit_panel.visible and g.refit_panel.page_on == 0, "the Dry Dock opens at its first page")
		await buy_in_dock("gangway")
		await shot("gangway_bought")
		await shut_dock()
		check(Gangways.count(g) == 2 and g.gangs.gates(g).size() == 2, "two gangways meet the deck, at %s" % str(g.gangs.gates(g)))
	var keep: Dictionary = g.refit.levels.duplicate()
	for up in Advice.YARD:
		g.refit.set_level(up, g.refit.max_level(up))
	g.apply_refit()
	g.advice.order = ["folly"]
	faked("everything in the yard is fitted for a moment and the list cut to the follies")
	if await strip_says("folly", "Purser's advice: a Fireworks Barge, $20,000.", "Dry Dock"):
		await click_strip()
		check(g.refit_panel.visible and g.refit_panel.page_on == 1, "the Dry Dock opens at its Follies page")
		await shot("follies_from_strip")
		await shut_dock()
	g.refit.levels = keep
	g.apply_refit()
	g.advice.order = Advice.ORDER


func from_the_report() -> void:
	begin(8)
	var first: Dictionary = g.advice.best(g)
	say("before sailing he advises: %s" % Advice.say(first))
	if not await board("the cruise"):
		return
	await sleep(6.0)
	await shot("boarding_two_gangways")
	await to_report(420.0)
	if g.phase != g.PH_REPORT:
		return
	await report_fits("the report")
	var b: Button = g.report_panel.advice_btn
	var a: Dictionary = g.advice.best(g)
	check(b.is_visible_in_tree() and b.text == Advice.say(a), "the button at its foot reads \"%s\"" % b.text)
	check(b.get_minimum_size().y <= b.size.y + 0.5, "all of it fits the button")
	await shot("report")
	await click_ctrl(b, "the Purser's button on the report")
	await sleep(0.6)
	check(g.phase == g.PH_PORT and not g.report_panel.visible, "the report is put away and she is home")
	door_is_open(a)
	await shot("door_from_report")


func door_is_open(a: Dictionary) -> void:
	var open: String = str(a.get("open", ""))
	if open.begins_with("build:"):
		check(g.menu.open == "build" and g.tool == open.substr(6), "Build is open with the %s in hand" % open.substr(6))
	elif open.begins_with("crew:"):
		check(g.office.visible and g.office.tab == "hire" and g.office.job == open.substr(5), "the Purser's Office is open on the %s" % open.substr(5))
	elif open == "stores":
		check(g.prov_panel.visible, "the provisions panel is open")
	elif open == "view":
		check(g.menu.open == "view", "the View shelf is open")
	else:
		check(g.refit_panel.visible and g.refit_panel.page_on == (1 if open == "follies" else 0), "the Dry Dock is open")
