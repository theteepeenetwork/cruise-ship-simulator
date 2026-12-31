extends RefCounted
# Cruise Shipulator - the built-in self-tests.
#
# `--autotest --savetest` builds the test ship and runs these against the real game: building by
# hand, pay rises, saving, breakdowns, the shipyard's call-out, the lurgy, rowdy passengers, Suites,
# the weather, lifeboat seats, tenders and charters. The stars and the follies have a file of their own (stars_tests.gd).
# Each prints one line ending in PASS or FAIL. The game (game.gd) owns everything they poke at;
# this file only does the poking, through `g`.

const Ships = preload("res://scripts/ships.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Events = preload("res://scripts/events.gd")
const Order = preload("res://scripts/order.gd")
const PaxScript = preload("res://scripts/passenger.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const Ports = preload("res://scripts/ports.gd")
const Charters = preload("res://scripts/charters.gd")
const Excursions = preload("res://scripts/excursions.gd")
const Forecast = preload("res://scripts/forecast.gd")
const Luxury = preload("res://scripts/luxury.gd")
const Roster = preload("res://scripts/roster.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const DecksTests = preload("res://scripts/decks_tests.gd")
const FurnitureTests = preload("res://scripts/furniture_tests.gd")
const StarsTests = preload("res://scripts/stars_tests.gd")
const AdviceTests = preload("res://scripts/advice_tests.gd")
const SeasonTests = preload("res://scripts/season_tests.gd")
const GangwayTests = preload("res://scripts/gangway_tests.gd")
const Seats = preload("res://scripts/seats.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")
const Tannoy = preload("res://scripts/tannoy.gd")
const Weather = preload("res://scripts/weather.gd")
const WeatherArt = preload("res://scripts/weather_art.gd")

var g


func setup(game) -> void:
	g = game


func fake_click(flat: Vector2) -> void:
	# A click on a place on deck, turned into the spot on the screen where the player would see it.
	g.view.look(0.0)
	var pos: Vector2 = g.view.iso.to_view(flat)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	g._unhandled_input(ev)
	fake_release(pos)


func fake_release(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	g._unhandled_input(ev)


func fake_drag(flat: Vector2) -> void:
	var pos: Vector2 = g.view.iso.to_view(flat)
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = pos
	g._unhandled_input(ev)


func input_self_test() -> void:
	# Drives the same handlers the mouse does, to check building by hand works.
	var ok := true
	var before: int = g.rooms.size()
	var walls_before: int = g.walls.size()
	g.tool = "toilet"
	fake_click(g.centre(Vector2i(12, 14)))
	ok = ok and g.rooms.size() == before + 1 and g.grid_room.has(Vector2i(13, 15))
	fake_click(g.centre(Vector2i(12, 14)))           # same spot again must be refused
	ok = ok and g.rooms.size() == before + 1
	g.tool = "wall"
	fake_click(g.centre(Vector2i(20, 15)))
	fake_drag(g.centre(Vector2i(21, 15)))
	fake_drag(g.centre(Vector2i(22, 15)))
	ok = ok and g.walls.has(Vector2i(20, 15)) and g.walls.has(Vector2i(22, 15)) and not g.walkable(Vector2i(21, 15))
	ok = ok and g.find_path(Vector2i(21, 14), Vector2i(21, 16)).size() > 3   # must walk round
	g.tool = "bulldoze"
	fake_click(g.centre(Vector2i(20, 15)))
	fake_drag(g.centre(Vector2i(21, 15)))
	fake_drag(g.centre(Vector2i(22, 15)))
	ok = ok and g.walls.size() == walls_before
	fake_click(g.centre(Vector2i(12, 14)))
	ok = ok and g.rooms.size() == before
	g.tool = ""
	g.selected = null
	# Planner round trip: open, buy a port, set a route, close.
	var keep_stops: Array = g.stops.duplicate()
	var keep_unlocked: Array = g.unlocked.duplicate()
	g.unlocked = Ports.free_ports()
	var keep_money: float = g.money
	g.open_planner()
	ok = ok and g.planner.visible
	g.money = 3000.0
	g._on_unlock("lilo_lagoon", 2500.0)
	ok = ok and g.unlocked.has("lilo_lagoon") and is_equal_approx(g.money, 500.0)
	g._on_unlock("columnopolis", 9000.0)
	ok = ok and not g.unlocked.has("columnopolis")
	g._on_itinerary(["flipflop_cay"])
	ok = ok and not g.planner.visible and g.stops == ["flipflop_cay"] and Ports.plan_days(g.stops).size() == 3
	g.stops = keep_stops
	g.unlocked = keep_unlocked
	g.money = keep_money
	print("INPUT SELF-TEST: ", "PASS" if ok else "FAIL")


func click_test() -> void:
	# At every zoom, from the whole ship to as close as it goes, on each deck: the middle and the four corners of each square, turned into a
	# place on the screen and back, must come out as the square it was. Walls do not come into it: what is picked is always the deck itself.
	var view = g.view
	var deck_was: int = g.view_deck
	var bad := 0
	var tried := 0
	view.look(0.0)
	for d in g.decks:
		g.view_deck = d
		view.whole = true
		view.look(1.0)
		var z: float = view.iso.zoom
		while z <= view.NEAREST:
			for x in g.GW:
				for y in g.GH:
					var c := Vector2i(x, y + d * g.DECK_OFF)
					if not g.is_deck(c):
						continue
					for off in [Vector2.ZERO, Vector2(-13, -13), Vector2(13, -13), Vector2(-13, 13), Vector2(13, 13)]:
						tried += 1
						if g.mouse_tile(view.iso.to_view(g.centre(c) + off)) != c:
							bad += 1
			view.zoom_by(1.12, Vector2(500 + d * 90, 300))
			if is_equal_approx(view.iso.zoom, z):
				break
			z = view.iso.zoom
	# People are clicked where they are seen: by the shoes, the middle or the hat.
	var missed := 0
	for up in [0.05, 0.5, 1.0]:
		var feet: Vector2 = g.centre(Vector2i(15, 9 + g.view_deck * g.DECK_OFF))
		var at: Vector2 = view.iso.to_view(feet, up)
		g.click_px = at
		if g.click_reach(feet) > 11.0:
			missed += 1
	view.whole = true
	g.view_deck = deck_was
	view.look(1.0)
	print("CLICK TEST: %s  (%d places on deck, %d picked wrong; %d of 3 people missed)" % ["PASS" if bad == 0 and missed == 0 and tried > 5000 else "FAIL", tried, bad, missed])


func old_saves(dirs: PackedStringArray) -> void:
	# --autotest --oldsaves=<folder>;<folder>: every save_N.json in each folder is loaded through the game's own loader and
	# compared with what the file says. The saves are read where they lie (SaveGame.stem), and nothing is written anywhere.
	var stem_was: String = SaveGame.stem
	var bad := 0
	var seen := 0
	for dir in dirs:
		SaveGame.stem = dir.replace("\\", "/").trim_suffix("/") + "/save_"
		for slot in 4:
			if not SaveGame.exists(slot):
				continue
			seen += 1
			var raw: Dictionary = SaveGame.read(slot)
			var name: String = SaveGame.path(slot)
			g.phase = g.PH_PORT
			g.money = -1.0
			if raw.is_empty() or not g.load_game(slot):
				bad += 1
				print("OLDSAVE FAIL  %s: the loader would not take it" % name)
				continue
			var wrong: Array = []
			if not is_equal_approx(g.money, float(raw.get("money", 0.0))):
				wrong.append("money %s against %s" % [g.money, raw.get("money")])
			if g.voyage != int(raw.get("voyage", 0)):
				wrong.append("cruise %d against %s" % [g.voyage, raw.get("voyage")])
			if not is_equal_approx(g.reputation, float(raw.get("reputation", 0.0))):
				wrong.append("reputation %s against %s" % [g.reputation, raw.get("reputation")])
			var want_rooms: Array = []
			for it in raw.get("rooms", []):
				want_rooms.append("%s@%s d%d" % [it.get("type"), str(SaveGame.cell_from(it.get("cell", [0, 0]))), int(it.get("door", 0))])
			var got_rooms: Array = []
			for r in g.rooms:
				got_rooms.append("%s@%s d%d" % [r.type, str(r.rect.position), r.door])
			want_rooms.sort()
			got_rooms.sort()
			if want_rooms != got_rooms:
				wrong.append("rooms: %d saved, %d loaded" % [want_rooms.size(), got_rooms.size()])
			var want_crew: Array = []
			if raw.get("crew") is Array:
				for c in raw["crew"]:
					want_crew.append("%s|%s|%.2f|%d" % [c.get("name"), c.get("job"), float(c.get("wage", 0.0)), int(c.get("trips", 0))])
			var got_crew: Array = []
			for c in g.crew:
				got_crew.append("%s|%s|%.2f|%d" % [c.name, c.role, c.wage, c.trips])
			want_crew.sort()
			got_crew.sort()
			if raw.get("crew") is Array and want_crew != got_crew:
				wrong.append("crew: %d saved, %d loaded" % [want_crew.size(), got_crew.size()])
			elif not (raw.get("crew") is Array) and g.crew.size() != int(raw.get("stewards", 0)) + int(raw.get("cleaners", 0)) + int(raw.get("engineers", 0)) + int(raw.get("officers", 0)):
				wrong.append("crew: %d loaded against the old head counts" % g.crew.size())
			var levels: Dictionary = {}
			if raw.get("refit") is Dictionary and (raw["refit"] as Dictionary).get("levels") is Dictionary:
				levels = raw["refit"]["levels"]
			var lv_text := ""
			for u in g.refit.UPGRADES:
				var id: String = u["id"]
				var want: int = int(levels.get(id, 0))
				lv_text += "%s %d " % [id, g.refit.level(id)]
				if g.refit.level(id) != want:
					wrong.append("refit %s at %d against %d" % [id, g.refit.level(id), want])
			if g.refit.level("tenders") != 0 and not levels.has("tenders"):
				wrong.append("tenders at %d in a save that never had them" % g.refit.level("tenders"))
			var had_charter: bool = raw.get("charters") is Dictionary
			if not had_charter and (g.charters.offer != "" or g.charters.taken or g.charters.won + g.charters.lost != 0 or g.charters.size != 0):
				wrong.append("a charter (%s) in a save that never had one" % g.charters.offer)
			# The Gazette and the follies: a save from before either has one star, no cruises on file, no follies and nothing lit; one that has them gets them back.
			var had_stars: bool = raw.get("gazette") is Dictionary
			if not had_stars and (g.gazette.stars != 1 or not g.gazette.history.is_empty() or g.gazette.fare_mult() != 1.0):
				wrong.append("%d stars in a save that never had any" % g.gazette.stars)
			elif had_stars and g.gazette.stars != clampi(int((raw["gazette"] as Dictionary).get("stars", 1)), 1, 5):
				wrong.append("%d stars against %s" % [g.gazette.stars, (raw["gazette"] as Dictionary).get("stars")])
			var had_follies: bool = raw.get("follies") is Dictionary and (raw["follies"] as Dictionary).get("owned") is Array
			if not had_follies and (g.follies.count() != 0 or g.follies.lit):
				wrong.append("%d follies in a save that never had any" % g.follies.count())
			elif had_follies and g.follies.count() != ((raw["follies"] as Dictionary)["owned"] as Array).size():
				wrong.append("%d follies against %d" % [g.follies.count(), ((raw["follies"] as Dictionary)["owned"] as Array).size()])
			var had_season: bool = raw.get("season") is Dictionary
			if not had_season and (g.season.card != "" or g.season.begun or not g.season.offers.is_empty() or not g.season.pennants.is_empty()):
				wrong.append("a Season in a save that never had one")
			elif had_season and (g.season.card != str(raw["season"].get("card", "")) or g.season.pennants.size() != (raw["season"].get("pennants", []) as Array).size() or g.season.log.size() != (raw["season"].get("log", []) as Array).size()):
				wrong.append("the Season is not the one saved")
			if g.follies.fired or g.follies.showing() or g.prov.dry != (g.charters.taken and g.charters.offer == "temperance" and g.charters.on):
				wrong.append("fireworks in the air, or the wrong shopping list, straight out of a save")
			if g.prov.capacity != 360.0 + g.refit.value("hold_bonus"):
				wrong.append("hold of %d against %d" % [int(g.prov.capacity), int(360.0 + g.refit.value("hold_bonus"))])
			seen += 0
			if not wrong.is_empty():
				bad += 1
			print("OLDSAVE %s  %s: cruise %d, $%d, %d rooms, %d beds, %d crew, %d seats, hold %d; refit %s; tenders %d; charter %s; %s, %d follies%s" % ["PASS" if wrong.is_empty() else "FAIL", name, g.voyage + 1, int(g.money), g.rooms.size(), g.total_beds(), g.crew.size(), g.pax_limit(), int(g.prov.capacity),
				lv_text.strip_edges(), g.refit.level("tenders"), ("\"%s\"" % g.charters.offer) if g.charters.offer != "" else "none", g.gazette.name_of(g.gazette.stars), g.follies.count(), "" if wrong.is_empty() else "\n     " + "; ".join(PackedStringArray(wrong))])
			if g.advice.listing:      # with --advice=list, what the Purser would say to whoever opened it
				print(g.advice.list(g))
	SaveGame.stem = stem_was
	print("OLDSAVES: %s  (%d saves read, %d did not come back whole)" % ["PASS" if bad == 0 and seen > 0 else "FAIL", seen, bad])


func save_self_test() -> void:
	click_test()
	# Save the demo ship, wreck it, load it back and compare.
	g.prices.set_level("bar", 3)
	g.refit.set_level("engines", 2)
	g.apply_refit()
	g.money = 12345.0
	g.voyage = 4
	var before := [g.rooms.size(), g.total_beds(), g.crew.size(), g.walls.size(), g.carpets.size(), int(g.money), g.voyage, g.prices.level("bar"), g.refit.level("engines"), g.hull_w, g.unlocked.size(), g.stops.size()]
	# Named crew: take one on from the quay, let one go, and expect the same people back.
	var hired: String = str(g.applicants[0]["name"])
	g.hire_applicant(g.applicants[0])
	g.dismiss(g.crew[0])
	# Service: three cruises earn a stripe and a request. One is paid, one is left waiting.
	g.hire_applicant(g.applicants[0])
	g.dismiss(g.crew[0])
	var was_auto: bool = g.autotest
	g.autotest = false
	g.stagger_rises = false
	var paid = g.crew[-2]
	var waiting = g.crew[-1]
	for i in 3:
		g.crew_homecoming()
	var sulking: float = paid.drain
	var asked_ok: bool = paid.ask == 6.0 and waiting.ask == 6.0 and g.rises_asked() == g.crew.size()
	g.pay_rise(paid)
	asked_ok = asked_ok and paid.wage == 66.0 and paid.ask == 0.0 and paid.drain < sulking and is_equal_approx(g.wage_bill(), (g.crew.size() - 2) * 60.0 + 126.0 - 15.0 * g.count_crew("cleaner"))
	# "Not now" is the same as saying nothing: the wait is no shorter and no longer, and the office can say which it was.
	var other = g.crew[0]      # asked too, and is simply ignored
	g.put_off_rise(waiting)
	g.put_off_rise(paid)      # nothing to put off: they have been paid
	var put_ok: bool = waiting.put_off and not paid.put_off and waiting.ask == 6.0 and waiting.waited == 0 and waiting.wage == 60.0 and g.office.wait_words(waiting) == "Will ask once more."
	g.crew_homecoming()
	put_ok = put_ok and not waiting.put_off and waiting.waited == 1 and other.waited == 1 and waiting.ask == 6.0 and g.crew.has(waiting) and g.crew.has(other)
	g.put_off_rise(waiting)
	put_ok = put_ok and waiting.put_off and g.office.wait_words(waiting) == "Leaves after this cruise."
	var names: Array = g.crew.map(func(c): return "%s/%s/%d/%s/%d/%d/%d/%d" % [c.name, c.role, c.pace, c.trait_id, c.trips, int(c.wage), int(c.ask), c.waited])
	var quay: int = g.applicants.size()
	var ok: bool = SaveGame.write(96, g.save_data())
	g.money = 1.0
	g.voyage = 0
	g.prices.set_level("bar", 0)
	while not g.rooms.is_empty():
		g.demolish(g.rooms[0])
	g.walls.clear()
	ok = ok and g.load_game(96)
	var after := [g.rooms.size(), g.total_beds(), g.crew.size(), g.walls.size(), g.carpets.size(), int(g.money), g.voyage, g.prices.level("bar"), g.refit.level("engines"), g.hull_w, g.unlocked.size(), g.stops.size()]
	SaveGame.remove(96)
	var names2: Array = g.crew.map(func(c): return "%s/%s/%d/%s/%d/%d/%d/%d" % [c.name, c.role, c.pace, c.trait_id, c.trips, int(c.wage), int(c.ask), c.waited])
	var stayed: int = g.crew.size()
	var sulker: String = g.crew[-1].name
	put_ok = put_ok and g.crew[-1].put_off and not g.crew[-2].put_off and not g.crew[0].put_off      # the answer is in the save, and only theirs
	var who_asks: int = g.rises_asked()
	g.crew_homecoming()
	g.autotest = was_auto
	g.stagger_rises = true
	var left_ok: bool = who_asks == stayed - 1 and g.crew.size() == 1 and not g.crew.any(func(c): return c.name == sulker) and g.crew[-1].wage == 66.0
	print("PAY RISE TEST: ", "PASS" if asked_ok and put_ok and left_ok else "FAIL", "  asked ", asked_ok, ", put off ", put_ok, ", left ", left_ok, ", wage bill ", int(g.wage_bill()))
	var crew_ok: bool = names == names2 and names2.any(func(n): return n.begins_with("%s/steward/%d/" % [hired, Roster.pace_of(hired)])) and g.applicants.size() == quay and quay == 38 + Roster.ENGINEERS.size() + Roster.OFFICERS.size() and g.crew[-1].face != ""
	print("CREW SAVE TEST: ", "PASS" if crew_ok else "FAIL", "  ", names2.size(), " aboard, ", g.applicants.size(), " on the quay, last hired ", g.crew[-1].name)
	print("SAVE SELF-TEST: ", "PASS" if ok and before == after else "FAIL", "  ", before, " -> ", after)
	breakdown_self_test()
	callout_self_test()
	sick_self_test()
	order_self_test()
	suite_self_test()
	specialist_self_test()
	weather_self_test()
	seats_self_test()
	tender_self_test()
	charter_self_test()
	luxury_self_test()
	StarsTests.new().run(g)      # the Shipping Gazette's stars and the follies: scripts/stars_tests.gd
	FurnitureTests.new().run(g)      # rooms of the player's own design: scripts/furniture_tests.gd
	DecksTests.new().run(g)      # indoors and out, and as many decks as she will carry: scripts/decks_tests.gd
	AdviceTests.new().run(g)     # the Purser's Advice: scripts/advice_tests.gd
	GangwayTests.new().run(g)    # the gangways: scripts/gangway_tests.gd
	SeasonTests.new().run(g)     # what the Purser learned, what the Gazette minded and the Season: scripts/season_tests.gd


func callout_self_test() -> void:
	# The shipyard call-out mends one broken room for its fee, and pay-rise requests
	# come a few at a time rather than all at once.
	var was_auto: bool = g.autotest
	var was_phase: int = g.phase
	g.autotest = false
	g.phase = g.PH_SEA
	var bar = first_room("bar")
	bar.wear = Engineering.BROKEN
	var had: float = g.money
	var out_ok: bool = not g.room_open(bar) and g.can_call_out(bar) and g.call_out(bar) and bar.wear == 0.0 and is_equal_approx(had - g.money, Engineering.CALLOUT_FEE) and not g.call_out(bar)
	# No money, no launch: the room stays broken and nothing is charged.
	bar.wear = Engineering.BROKEN
	var purse: float = g.money
	g.money = Engineering.CALLOUT_FEE - 1.0
	var skint_ok: bool = g.can_call_out(bar) and not g.call_out(bar) and Engineering.broken(bar) and g.money == Engineering.CALLOUT_FEE - 1.0 and g.lbl_tannoy.text.contains("cash")
	g.money = purse
	out_ok = out_ok and skint_ok
	g.phase = g.PH_PORT
	bar.wear = Engineering.BROKEN
	out_ok = out_ok and not g.can_call_out(bar)
	bar.wear = 0.0
	while g.crew.size() < 9:
		g.hire("steward")
	for c in g.crew:
		c.trips = Roster.STRIPE_EVERY - 1
		c.wage = float(g.WAGE[c.role])
		c.ask = 0.0
		c.waited = 0
	var cap: int = ceili(g.crew.size() / 4.0)
	g.crew_homecoming()
	var first_n: int = g.rises_asked()
	for c in g.crew:
		if c.ask > 0.0:
			g.pay_rise(c)
	g.crew_homecoming()
	var second_n: int = g.rises_asked()
	var paid_n: int = g.crew.filter(func(c): return c.wage > float(g.WAGE[c.role])).size()
	var rise_ok: bool = first_n == cap and second_n == cap and paid_n == cap
	var offer_ok: bool = offer_test()
	g.phase = was_phase
	g.autotest = was_auto
	print("CALL-OUT TEST: ", "PASS" if out_ok and rise_ok and offer_ok else "FAIL", "  call-out ", out_ok, ", rises ", first_n, " then ", second_n, " of ", g.crew.size(), ", offered ", offer_ok)


func offer_test() -> bool:
	# With no engineer aboard the tannoy offers the call-out: once a cruise for an ordinary room, every
	# time for the last Toilets, Buffet or thing to do. Board warns about a room that will not last the cruise, shaky
	# yet or not. And every one of those lines fits the banner's two rows.
	var was_wear: bool = g.wear_on
	var was_phase: int = g.phase
	var was_breaks: int = g.v_breaks
	g.wear_on = true
	g.phase = g.PH_SEA
	for c in g.crew.duplicate():
		if c.role == "engineer":
			g.dismiss(c)
	for r in g.rooms:
		r.wear = 0.0
		r.wear_from = -1.0
		r.queue.clear()
		r.inside.clear()
	g.v_breaks = 0
	var fee: String = "$%d" % int(Engineering.CALLOUT_FEE)
	var loos: Array = g.rooms.filter(func(r): return r.type == "toilet")
	var ok: bool = loos.size() == 2
	loos[0].wear = Engineering.BROKEN
	g.breakdown(loos[0])      # the first of the cruise, with other Toilets still open: the offer, once
	ok = ok and g.v_breaks == 1 and g.lbl_tannoy.text.contains(fee) and g.lbl_tannoy.text.contains("no engineer aboard") and not g.lbl_tannoy.text.contains("no others")
	var bar = first_room("bar")
	bar.wear = Engineering.BROKEN
	g.breakdown(bar)      # the second: nobody to mend it, and no need to say the price again
	ok = ok and g.lbl_tannoy.text.contains("no engineer aboard") and not g.lbl_tannoy.text.contains(fee)
	loos[1].wear = Engineering.BROKEN
	g.breakdown(loos[1])      # the last Toilets aboard: said again, and plainly
	ok = ok and g.lbl_tannoy.text.begins_with("BING BONG: The Toilets are out of order and there are no others") and g.lbl_tannoy.text.contains(fee) and g.lbl_tannoy.text.contains("no engineer aboard")
	var buffet = first_room("buffet")
	buffet.wear = Engineering.BROKEN
	g.breakdown(buffet)
	ok = ok and g.lbl_tannoy.text.contains("The Buffet is out of order and nothing else aboard serves food") and g.lbl_tannoy.text.contains(fee)
	var pool = first_room("pool")
	first_room("theatre").wear = Engineering.BROKEN
	pool.wear = Engineering.BROKEN
	g.breakdown(pool)      # the Bar and the Theatre have gone already: that was the last thing to do
	ok = ok and g.lbl_tannoy.text.contains("The Pool is out of order and there is nothing else aboard to do") and g.lbl_tannoy.text.contains(fee)
	g.hire("engineer")      # with one aboard it is the engineer's business, and the tannoy leaves the shipyard out of it
	var shop = first_room("shop")
	shop.wear = Engineering.BROKEN
	g.breakdown(shop)
	ok = ok and g.lbl_tannoy.text.contains("The Gift Shop ") and not g.lbl_tannoy.text.contains(fee) and not g.lbl_tannoy.text.contains("engineer aboard")
	g.dismiss(g.crew[-1])
	for r in g.rooms:
		r.wear = 0.0
	# ---- Board: on its last legs, or going fast enough to break before home
	var loo = loos[0]
	loo.wear = 60.0
	var unknown: bool = not Engineering.wont_last(loo)      # nobody knows how fast it is wearing
	loo.wear_from = 30.0
	var slow: bool = not Engineering.wont_last(loo)      # thirty a cruise: ninety by the next report
	loo.wear_from = 15.0
	var fast: bool = Engineering.wont_last(loo)      # forty-five a cruise: it will not get there
	var cabin = first_room("cabins")
	cabin.wear = 99.0
	ok = ok and unknown and slow and fast and not Engineering.wont_last(cabin)
	cabin.wear = 0.0
	var was_voyage: int = g.voyage
	g.phase = g.PH_PORT
	g.wear_warned = false
	g.start_voyage()      # the first press is a warning, not a sailing
	ok = ok and g.phase == g.PH_PORT and g.voyage == was_voyage and g.wear_warned and g.lbl_tannoy.text.contains("The Toilets will not see out another cruise like the last one, and there is no engineer aboard")
	g.wear_warned = false
	loo.wear = Engineering.SHAKY
	loo.wear_from = -1.0
	g.start_voyage()
	ok = ok and g.phase == g.PH_PORT and g.voyage == was_voyage and g.lbl_tannoy.text.contains("The Toilets are on their last legs and there is no engineer aboard")
	g.wear_warned = false
	ok = ok and Engineering.board_line(["Bar"], true).begins_with("The Bar is on its last legs and there") and Engineering.board_line(["Bar", "Pool"], true).begins_with("2 rooms are on their last legs and") \
		and Engineering.board_line(["Bar", "Pool"], false).begins_with("2 rooms will not see out")
	# ---- two rows of banner, and not a word over
	var said: Array = []
	for type in Engineering.WEAR:
		var room_name: String = g.DEFS[type]["name"]
		for i in Engineering.LINES.size():
			said.append(Engineering.line(i, room_name, 0, true))
		for need in Engineering.LAST:
			said.append(Engineering.line(0, room_name, 0, true, need))
		said.append(Engineering.board_line([room_name], true))
		said.append(Engineering.board_line([room_name], false))
	said.append(Engineering.board_line(["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k"], false))
	for t in said:
		if g.font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, Tannoy.AREA.size.x - 130.0, 15).y > g.font.get_height(15) * 2.0 + 1.0:
			ok = false
			print("   TOO LONG FOR THE TANNOY: ", t)
	loo.wear = 0.0
	for r in g.rooms:
		r.wear_from = -1.0
	g.complaints.clear()
	g.v_breaks = was_breaks
	g.wear_on = was_wear
	g.phase = was_phase
	return ok


func first_room(type: String):
	for r in g.rooms:
		if r.type == type:
			return r
	return null


func breakdown_self_test() -> void:
	# Wear a room right out through the door passengers leave by, see it shut, have an
	# engineer walk over and mend it, then take wear and the engineer through a save.
	var was_on: bool = g.wear_on
	g.wear_on = true
	for r in g.rooms:
		r.wear = 0.0
	g.v_breaks = 0
	g.complaints.clear()
	var pool = first_room("pool")
	var bar = first_room("bar")
	var need_visits: int = Engineering.visits_to_break("pool")
	var open_until := true
	for i in need_visits:
		open_until = open_until and g.room_open(pool) and g.v_breaks == 0
		if i == need_visits - 1:
			var waiting = PaxScript.new()      # somebody in the queue when it goes
			waiting.T = PaxTypes.get_type(PaxTypes.default_type())
			waiting.room = pool
			waiting.need = "fun"
			waiting.state = g.ST_QUEUE
			pool.queue.append(waiting)
		var p = PaxScript.new()
		p.type = PaxTypes.default_type()
		p.T = PaxTypes.get_type(p.type)
		p.room = pool
		p.need = "fun"
		p.state = g.ST_INSIDE
		pool.inside.append(p)
		g.leave_room(p)
	var shut_ok: bool = open_until and not g.room_open(pool) and Engineering.broken(pool) and g.v_breaks == 1 and pool.queue.is_empty() \
		and int(g.complaints.get(Engineering.grumble("Pool"), 0)) == 1 and g.lbl_tannoy.text.contains("The Pool ") and g.lbl_tannoy.text.contains("no engineer aboard")
	# Nobody aboard can mend it: it stays shut however long the crew are left to it.
	for i in 400:
		for c in g.crew:
			g.step_crew(c, 0.05)
	shut_ok = shut_ok and not g.room_open(pool)
	# An engineer goes to the broken room first, then to the worn one, and the job takes as long as the wear and the room are big:
	# a Bar (six tiles) at 55 is 55 points at the going rate; a broken Pool (sixteen tiles) is 100 points at eleven sixths of it, and ten seconds of staring.
	bar.wear = 55.0
	g.hire("engineer")
	var e = g.crew[-1]
	var first_job := ""
	var t_mend := 0.0
	var t_service := 0.0
	for i in 8000:
		g.step_crew(e, 0.05)
		if first_job == "" and e.room != null:
			first_job = "%s/%s" % [e.room.type, e.goal]
		if e.state == g.ST_INSIDE and e.goal == "mend":
			if e.room == pool:
				t_mend += 0.05
			else:
				t_service += 0.05
		if pool.wear == 0.0 and bar.wear == 0.0 and e.room == null:
			break
	var mend_ok: bool = first_job == "pool/mend" and g.room_open(pool) and pool.wear == 0.0 and bar.wear == 0.0 and pool.engineer == null and bar.engineer == null \
		and absf(t_mend - (100.0 * Engineering.SECS_PER_POINT * 11.0 / 6.0 + Engineering.MEND_EXTRA) * e.fix_mult) < 0.2 and absf(t_service - 55.0 * Engineering.SECS_PER_POINT * e.fix_mult) < 0.2 \
		and is_equal_approx(Engineering.size_mult(bar), 1.0) and Engineering.size_mult(first_room("toilet")) < 1.0 and t_mend > 3.0 * t_service and g.v_mends >= 2 and e.wage == float(g.WAGE["engineer"])
	# A room in fine fettle is left alone.
	bar.wear = Engineering.WORN - 1.0
	e.energy = 100.0      # rested: a long mend leaves them wanting the mess, which is not the point here
	e.state = g.ST_IDLE
	g.crew_decide(e)
	mend_ok = mend_ok and e.room == null
	# Through a save: one room worn, one broken, one engineer.
	bar.wear = 62.0
	pool.wear = Engineering.BROKEN
	var who: String = e.name
	var ok: bool = SaveGame.write(96, g.save_data())
	var old_save: Dictionary = g.save_data()      # and the same ship as a save from before any of this
	old_save.erase("engineers")
	for it in old_save["rooms"]:
		it.erase("wear")
	old_save["crew"] = (old_save["crew"] as Array).filter(func(c): return c["job"] != "engineer")
	old_save["applicants"] = (old_save["applicants"] as Array).filter(func(a): return a["job"] != "engineer")
	bar.wear = 0.0
	pool.wear = 0.0
	g.dismiss(e)
	ok = ok and g.load_game(96)
	bar = first_room("bar")
	pool = first_room("pool")
	var save_ok: bool = ok and bar.wear == 62.0 and pool.wear == Engineering.BROKEN and not g.room_open(pool) and g.count_crew("engineer") == 1 \
		and g.crew.any(func(c): return c.role == "engineer" and c.name == who and c.wage == float(g.WAGE["engineer"]))
	# Home port: the yard mends the broken one, bills for it, and leaves the worn one alone.
	var purse: float = g.money
	var yard_said: String = g.yard_repairs()
	var yard_ok: bool = g.money == purse - Engineering.YARD_FEE and pool.wear == 0.0 and bar.wear == 62.0 and yard_said.contains("$200") and g.yard_repairs() == "" and g.money == purse - Engineering.YARD_FEE
	ok = SaveGame.write(96, old_save) and g.load_game(96)
	SaveGame.remove(96)
	var worn_after := 0.0
	for r in g.rooms:
		worn_after += r.wear
	var old_ok: bool = ok and worn_after == 0.0 and g.count_crew("engineer") == 0 and g.applicants.filter(func(a): return a["job"] == "engineer").size() == Roster.ENGINEERS.size()
	# Dismissed half way through a mend: the room is still broken and nobody is mending it.
	# And nobody waits outside a broken room unless the engineer is nearly done.
	pool = first_room("pool")
	bar = first_room("bar")
	pool.wear = Engineering.BROKEN
	var fc_none: Dictionary = g.forecast()      # no engineer aboard and one room gone: the yard's fee is set aside
	bar.wear = Engineering.SHAKY
	var fc_two: Dictionary = g.forecast()
	g.hire("engineer")
	var e2 = g.crew[-1]
	var fc_eng: Dictionary = g.forecast()
	e2.room = pool
	e2.goal = "mend"
	e2.state = g.ST_INSIDE
	e2.timer = Engineering.NEARLY + 20.0
	pool.engineer = e2
	var far_off: bool = not g.mend_nearly_done(pool)
	var reader = test_pax()
	reader.room = pool
	reader.need = "fun"
	reader.state = g.ST_QUEUE
	pool.queue.append(reader)
	for i in 60:
		g.step_queue(reader, 0.05)
	var sign_ok: bool = far_off and reader.state == g.ST_IDLE and pool.queue.is_empty() and reader.thought == Engineering.grumble("Pool")
	e2.timer = Engineering.NEARLY - 1.0
	reader.state = g.ST_QUEUE
	reader.wait = 0.0
	pool.queue.append(reader)
	for i in 60:
		g.step_queue(reader, 0.05)
	sign_ok = sign_ok and g.mend_nearly_done(pool) and reader.state == g.ST_QUEUE and pool.queue.size() == 1
	pool.queue.clear()
	g.dismiss(e2)
	var sacked_ok: bool = pool.engineer == null and Engineering.broken(pool) and not g.mend_nearly_done(pool) and g.count_crew("engineer") == 0 and not g.room_open(pool)
	var fc_ok: bool = is_equal_approx(float(fc_none["yard"]), Engineering.YARD_FEE) and is_equal_approx(float(fc_two["yard"]), 2.0 * Engineering.YARD_FEE) and float(fc_eng["yard"]) == 0.0 \
		and is_equal_approx(float(fc_none["net"]) + float(fc_none["refunds"]), float(fc_eng["net"]) + float(fc_eng["refunds"]) + float(fc_eng["costs"]) - float(fc_none["costs"]) - Engineering.YARD_FEE) and Engineering.wears("sickbay") and Engineering.visits_to_break("sickbay") == 50
	pool.wear = 0.0
	bar.wear = 0.0
	g.wear_on = was_on
	print("BREAKDOWN TEST: ", "PASS" if shut_ok and mend_ok and save_ok and yard_ok and old_ok and sign_ok and sacked_ok and fc_ok else "FAIL", "  shut ", shut_ok, " after ", need_visits, " visits, mended ", mend_ok,
		" (", first_job, ", mend ", snappedf(t_mend, 0.1), "s, service ", snappedf(t_service, 0.1), "s), saved ", save_ok, ", yard ", yard_ok, ", old save ", old_ok, ", sign ", sign_ok, ", sacked ", sacked_ok, ", forecast ", fc_ok)


func test_pax(at: Vector2i = g.GANGWAY + Vector2i(1, 0)):
	# A checked-in Perfectly Ordinary Passenger with nothing on their mind, for the self-tests.
	var p = PaxScript.new()
	p.type = PaxTypes.default_type()
	p.T = PaxTypes.get_type(p.type)
	p.checked_in = true
	p.happy = 70.0
	p.pos = g.centre(at)
	for k in p.needs:
		p.needs[k] = 100.0
	p.cabin = first_room("cabins")
	return p


func test_visit(p, r, need: String) -> void:
	# Put somebody in a room and walk them out of it through the real door.
	p.room = r
	p.need = need
	p.state = g.ST_INSIDE
	r.inside.append(p)
	g.leave_room(p)


func sick_self_test() -> void:
	# The lurgy from end to end: caught in a filthy room, kept away from the fun, cured
	# and charged by the nurse, slept off without one, refunded at the gangway, and
	# nothing at all when the switch is off.
	var was_on: bool = g.sick_on
	var was_phase: int = g.phase
	var was_auto: bool = g.autotest
	g.autotest = false
	g.phase = g.PH_SEA
	g.pax.clear()
	g.complaints.clear()
	for r in g.rooms:
		r.dirt = 0.0
		r.wear = 0.0
		r.queue.clear()
		r.inside.clear()
	g.v_ill = 0
	g.v_treated = 0
	g.v_alone = 0
	g.v_sick_left = 0
	g.v_sick_refunds = 0.0
	g.sick_said = 0
	var loo = first_room("toilet")
	var mess_one: float = float(g.DIRT["toilet"]) * float(PaxTypes.get_type(PaxTypes.default_type())["mess"]) * g.refit.value("dirt_mult")

	# ---- the off-switch first: a filthy room, loaded dice, the event, the gangway. Nothing.
	g.sick_on = false
	g.sick_force = 0.0
	loo.dirt = g.FILTHY
	var o1 = test_pax()
	g.pax.append(o1)
	seed(4242)
	var want_next: float = randf()
	seed(4242)
	test_visit(o1, loo, "loo")
	var dice_untouched: bool = randf() == want_next      # the visit drew nothing from the dice
	var off_ok: bool = not o1.ill and is_equal_approx(loo.dirt, g.FILTHY + mess_one) and dice_untouched
	g.apply_effect({"type": "ill", "fraction": 1.0})
	off_ok = off_ok and not o1.ill and o1.thought == "Feeling green" and g.v_ill == 0
	o1.ill = true      # even somebody marked ill by hand is ignored
	o1.happy = 80.0
	var purse: float = g.money
	var refunds0: float = g.v_refunds
	g.step_pax(o1, 1.0)
	g.leave_ship(o1)
	off_ok = off_ok and g.money == purse and g.v_refunds == refunds0 and g.v_sick_left == 0 and o1.ill_t == 0.0 and Sickbay.report_line(g.v_ill, 0, 0, 0, 0.0) == ""
	g.pax.clear()

	# ---- catching it
	g.sick_on = true
	loo.dirt = g.FILTHY - 1.0
	var c0 = test_pax()
	test_visit(c0, loo, "loo")      # grubby is not filthy: safe, however the dice fall
	loo.dirt = g.FILTHY
	g.sick_force = 0.99
	var c1 = test_pax()
	test_visit(c1, loo, "loo")      # filthy, and lucky
	g.sick_force = 0.0
	loo.dirt = g.FILTHY
	var a = test_pax()
	g.pax.append(a)
	test_visit(a, loo, "loo")      # filthy, and not
	var hit_ok: bool = is_equal_approx(c1.happy - a.happy, Sickbay.CATCH_HIT) and a.frail_t == 0.0      # the same visit, ten points glummer
	var said: String = g.lbl_tannoy.text
	var catch_ok: bool = not c0.ill and not c1.ill and a.ill and g.v_ill == 1 and g.sick_said == 1 and said.contains("Build one") \
		and Sickbay.chance("toilet", g.FILTHY, g.FILTHY, g.DIRT) == 0.10 and Sickbay.chance("pool", g.FILTHY, g.FILTHY, g.DIRT) == 0.04 and Sickbay.chance("desk", 100.0, g.FILTHY, g.DIRT) == 0.0
	catch_ok = catch_ok and hit_ok
	test_visit(a, loo, "loo")      # already ill: not counted twice
	catch_ok = catch_ok and g.v_ill == 1
	loo.dirt = 10.0
	test_visit(a, loo, "loo")      # and an ill passenger is three times as hard on the Toilets
	var mess_ok: bool = is_equal_approx(loo.dirt, 10.0 + mess_one * Sickbay.TOILET_MESS)
	loo.dirt = 0.0
	g.sick_force = -1.0

	# ---- no fun while ill: a bored, well passenger makes for the fun; a bored, ill one for bed
	var well = test_pax()
	well.needs["fun"] = 5.0
	well.needs["shop"] = 5.0
	g.decide(well)
	a.needs["fun"] = 5.0
	a.needs["shop"] = 5.0
	a.state = g.ST_IDLE
	a.room = null
	a.tour = {"day": 1, "ashore": true, "want": true, "booked": {}}
	g.decide(a)
	var gripes: int = int(g.complaints.get(Sickbay.COMPLAINT, 0))
	var avoid_ok: bool = well.state == g.ST_WALK and well.need == "fun" and str(g.DEFS[well.room.type]["need"]) == "fun" \
		and a.state == g.ST_WALK and a.need == "sickbed" and a.room == a.cabin and not bool(a.tour["want"]) and gripes == 1 and g.sick_state() == "none"
	# In the queue for the bar when it strikes: out of the queue.
	var bar = first_room("bar")
	var b = test_pax()
	g.pax.append(b)
	b.room = bar
	b.need = "fun"
	b.state = g.ST_QUEUE
	bar.queue.append(b)
	g.fall_ill(b)
	avoid_ok = avoid_ok and b.ill and b.state == g.ST_IDLE and bar.queue.is_empty()
	g.pax.erase(b)

	# ---- getting over it alone: about a day and a half, glummer for it, one complaint
	var mood0: float = a.happy
	var t_alone := 0.0
	for i in 4000:
		if not a.ill:
			break
		g.step_pax(a, 0.05)
		t_alone += 0.05
	var alone_ok: bool = not a.ill and a.immune and g.v_alone == 1 and absf(t_alone - Sickbay.alone_time(g.DAY_LEN)) < 0.2 and a.happy < mood0 - 3.0 \
		and int(g.complaints.get(Sickbay.COMPLAINT, 0)) == 1 and g.v_treated == 0
	alone_ok = alone_ok and is_equal_approx(a.frail_t, Sickbay.frail_time(g.DAY_LEN))      # over it, but not yet up to a cocktail
	loo.dirt = g.FILTHY
	g.sick_force = 0.0
	a.state = g.ST_IDLE
	test_visit(a, loo, "loo")      # nobody catches it twice
	g.sick_force = -1.0
	loo.dirt = 0.0
	alone_ok = alone_ok and not a.ill and g.v_ill == 2      # a, and b from the bar queue

	# ---- the Sick Bay: shut without a nurse, then cures and charges
	var bay = g.place_room("sickbay", Vector2i(12, 3), 0, true)
	var z = test_pax()
	g.pax.append(z)
	g.fall_ill(z)
	z.happy = 60.0
	var shut_said: bool = g.sick_state() == "shut"
	g.decide(z)
	var shut_ok: bool = bay != null and shut_said and z.need == "sickbed" and bay.wanted > 0.0 and int(g.complaints.get(Sickbay.COMPLAINT, 0)) == 2
	g.hire("steward")
	var nurse = g.crew[-1]
	nurse.room = bay
	nurse.goal = "work"
	nurse.state = g.ST_INSIDE
	bay.worker = nurse
	z.state = g.ST_IDLE
	z.room = null
	z.need = ""
	z.pos = g.centre(g.GANGWAY + Vector2i(1, 0))
	z.cooldown["sick"] = 0.0
	purse = g.money
	var spend0: float = g.v_spend
	g.decide(z)
	var heading: bool = z.state == g.ST_WALK and z.room == bay and z.need == "sick" and g.sick_state() == "open"
	var mood_in := -1.0
	var t_bay := 0.0
	for i in 4000:
		if not z.ill:
			break
		if z.state == g.ST_INSIDE and z.room == bay:
			mood_in = z.happy
			t_bay += 0.05
		g.step_pax(z, 0.05)
	var cure_ok: bool = heading and not z.ill and z.immune and g.v_treated == 1 and is_equal_approx(g.money - purse, Sickbay.FEE) and is_equal_approx(g.v_spend - spend0, Sickbay.FEE) \
		and bay.income == Sickbay.FEE and bay.served == 1 and absf(z.happy - mood_in - Sickbay.CURE_JOY) < 0.05 and t_bay > 4.5 and t_bay < 7.5 \
		and int(g.complaints.get(Sickbay.COMPLAINT, 0)) == 2
	# Cured, and off the bar for half a day: bored stiff, they still do not go, and boredom waits for them.
	var frail_start: float = z.frail_t
	z.needs["fun"] = 5.0
	z.needs["shop"] = 5.0
	z.tour = {"day": 1, "ashore": true, "want": true, "booked": {}}
	z.state = g.ST_IDLE
	z.room = null
	g.decide(z)
	var frail_ok: bool = absf(frail_start - Sickbay.frail_time(g.DAY_LEN)) < 0.1 and g.off_colour(z) and z.need != "fun" and z.need != "shop" and z.need != "tour" and bar.queue.is_empty()
	z.state = g.ST_INSIDE      # parked somewhere harmless while the time passes
	z.room = z.cabin
	z.timer = 9999.0
	for i in int(Sickbay.frail_time(g.DAY_LEN) / 0.05) + 2:
		g.step_pax(z, 0.05)
	frail_ok = frail_ok and z.frail_t <= 0.0 and not g.off_colour(z) and float(z.needs["fun"]) > 4.9      # frozen until the last tick
	z.state = g.ST_IDLE
	z.room = null
	z.tour = {}
	z.needs["food"] = 100.0
	z.needs["loo"] = 100.0
	z.needs["rest"] = 100.0
	g.decide(z)
	frail_ok = frail_ok and z.state == g.ST_WALK and z.need == "fun"
	z.state = g.ST_IDLE
	# A broken Sick Bay cures nobody, and says so.
	bay.wear = Engineering.BROKEN
	var y = test_pax()
	g.pax.append(y)
	g.fall_ill(y)
	var bust_said: String = g.sick_state()
	g.decide(y)
	var bust_ok: bool = bust_said == "bust" and y.need == "sickbed" and Sickbay.line(0, "bust").contains("out of order") and Sickbay.WHERE.has("bust") and Sickbay.SPREAD.has("bust")
	bay.wear = 0.0
	# The nurse is dismissed with a patient on the couch: that one is seen out cured, the door shuts behind them.
	y.state = g.ST_INSIDE
	y.room = bay
	y.need = "sick"
	y.timer = 1.0
	bay.inside.append(y)
	g.dismiss(nurse)
	var shut_again: bool = bay.worker == null and g.sick_state() == "shut" and not g.crew.has(nurse)
	for i in 30:
		g.step_pax(y, 0.05)
	bust_ok = bust_ok and shut_again and not y.ill and g.v_treated == 2 and bay.inside.is_empty()
	# Bulldozed with one patient inside and one in the queue: both are put out on deck, still ill, and go to bed.
	var q1 = test_pax()
	var q2 = test_pax()
	for q in [q1, q2]:
		g.pax.append(q)
		g.fall_ill(q)
		q.room = bay
		q.need = "sick"
	q1.state = g.ST_INSIDE
	q1.timer = 3.0
	bay.inside.append(q1)
	q2.state = g.ST_QUEUE
	bay.queue.append(q2)
	# The room goes through a save like any other.
	var save_ok: bool = SaveGame.write(96, g.save_data())
	var no_bay: Dictionary = g.save_data()      # and a save from before there were Sick Bays has none to load
	no_bay["rooms"] = (no_bay["rooms"] as Array).filter(func(it): return it["type"] != "sickbay")
	g.demolish(bay)
	var treated_then: int = g.v_treated
	for i in 80:
		g.step_pax(q1, 0.05)
		g.step_pax(q2, 0.05)
	var dozed_ok: bool = bay.dead and q1.ill and q2.ill and g.v_treated == treated_then and g.sick_state() == "none" and q1.need == "sickbed" and q2.need == "sickbed" \
		and q1.room == q1.cabin and q2.state == g.ST_WALK
	g.pax.erase(q1)
	g.pax.erase(q2)
	g.phase = g.PH_PORT
	save_ok = save_ok and g.count_rooms("sickbay") == 0 and g.load_game(96) and g.count_rooms("sickbay") == 1 and first_room("sickbay").rect.position == Vector2i(12, 3)
	var n_rooms: int = g.rooms.size()
	save_ok = save_ok and SaveGame.write(96, no_bay) and g.load_game(96) and g.count_rooms("sickbay") == 0 and g.rooms.size() == n_rooms - 1
	SaveGame.remove(96)
	g.phase = g.PH_SEA

	# ---- the event makes it last, and the gangway pays out a quarter of the fare
	g.pax.clear()
	g.v_ill = 0
	g.sick_said = 0
	var e1 = test_pax()
	var e2 = test_pax()
	g.pax.append(e1)
	g.pax.append(e2)
	g.apply_effect({"type": "ill", "fraction": 1.0})
	var event_ok: bool = e1.ill and e2.ill and g.v_ill == 2 and e1.thought == Sickbay.THOUGHT and is_equal_approx(e1.happy, 70.0 - Events.ILL_HAPPY)
	e1.happy = 80.0      # ill, but not furious
	e2.happy = 80.0
	e2.ill = false
	purse = g.money
	refunds0 = g.v_refunds
	var furious0: int = g.v_furious
	g.leave_ship(e2)
	var refund_ok: bool = g.money == purse and g.v_refunds == refunds0
	g.leave_ship(e1)
	var owed: float = g.ticket_price * float(e1.T["fare"]) * Sickbay.REFUND_SHARE
	refund_ok = refund_ok and owed > 0.0 and is_equal_approx(purse - g.money, owed) and is_equal_approx(g.v_refunds - refunds0, owed) and is_equal_approx(g.v_sick_refunds, owed) \
		and g.v_sick_left == 1 and g.v_furious == furious0
	var words: String = Sickbay.report_line(6, 4, 1, 1, 48.0)
	var words_ok: bool = words == "Taken ill: 6. Treated in the Sick Bay: 4. Got over it in bed: 1. Still green at the gangway: 1, refunded $48." \
		and Sickbay.report_line(6, 4, 0, 0, 0.0) == "Taken ill: 6. Treated in the Sick Bay: 4." and Sickbay.line(1, "open").contains("nurse is in") and Sickbay.line(2, "shut").contains("no steward free")
	# The forecast sets refunds aside for the lurgy only on a ship with nobody to clean it.
	g.phase = g.PH_PORT
	g.hire("cleaner")      # one mop aboard is enough to say nothing
	var fc_mop: Dictionary = g.forecast()
	while g.count_crew("cleaner") > 0:
		g.fire("cleaner")
	var fc_filth: Dictionary = g.forecast()
	var guess_ok: bool = float(fc_mop["lurgy"]) == 0.0 and float(fc_filth["lurgy"]) > 0.0 \
		and is_equal_approx(float(fc_filth["lurgy"]), Sickbay.refund_guess(int(fc_filth["pax"]), g.quote_ticket(), Ports.plan_days(g.stops).size(), 0, false))
	g.sick_on = false
	guess_ok = guess_ok and float(g.forecast()["lurgy"]) == 0.0
	g.phase = g.PH_SEA
	g.pax.clear()
	g.complaints.clear()
	g.sick_on = was_on
	g.phase = was_phase
	g.autotest = was_auto
	print("SICK TEST: ", "PASS" if off_ok and catch_ok and mess_ok and avoid_ok and alone_ok and shut_ok and cure_ok and save_ok and event_ok and refund_ok and words_ok and frail_ok and bust_ok and dozed_ok and guess_ok else "FAIL",
		"  off-switch ", off_ok, ", caught ", catch_ok, ", toilet mess ", mess_ok, ", avoids fun ", avoid_ok, ", alone ", alone_ok, " (", snappedf(t_alone, 0.1), "s, mood ", snappedf(mood0, 0.1), " to ", snappedf(a.happy, 0.1),
		"), bay shut ", shut_ok, ", cured ", cure_ok, " (", snappedf(t_bay, 0.1), "s), saved ", save_ok, ", event ", event_ok, ", refund ", refund_ok, " ($", int(owed), "), words ", words_ok, ", frail ", frail_ok, ", bust ", bust_ok, ", bulldozed ", dozed_ok, ", forecast ", guess_ok)


func order_self_test() -> void:
	# Rowdy passengers from end to end: nothing at all with the switch off; tipsy at the Bar and
	# sober again with time, food and sleep; over the line and singing; the neighbours cross
	# about it once each; the headache; the Master-at-Arms and the walk to bed; and nobody
	# left stuck when the officer is dismissed or the cabin goes from under them.
	var was_on: bool = g.rowdy_on
	var was_sick: bool = g.sick_on
	g.quiet_under = 0
	var was_wear: bool = g.wear_on
	var was_phase: int = g.phase
	var was_auto: bool = g.autotest
	var was_day: int = g.day
	g.autotest = false
	g.sick_on = false
	g.wear_on = false
	g.phase = g.PH_SEA
	g.day = 1
	g.pax.clear()
	g.complaints.clear()
	for c in g.crew.duplicate():
		if c.role == "officer":
			g.dismiss(c)
	for r in g.rooms:
		r.dirt = 0.0
		r.wear = 0.0
		r.queue.clear()
		r.inside.clear()
	for c in g.crew:
		g.crew_release(c)
	g.rebuild_occ()
	g.v_rowdy = 0
	g.v_escorted = 0
	g.v_sobered = 0
	g.v_rowdy_gripes = 0
	g.v_rowdy_mood = 0.0
	g.rowdy_said = false
	g.prov.buy("drink", "", 60, Ports.HOME)      # something behind the bar
	g.prov.buy("food", "decent", 20, Ports.HOME)
	var bar = first_room("bar")
	var buffet = first_room("buffet")
	var one: float = Order.drink("bar", PaxTypes.default_type())
	var step := 0.05

	# ---- the off-switch first: drinks, a passenger marked rowdy by hand, an officer with nothing to do. Nothing.
	g.rowdy_on = false
	var o1 = test_pax(bar.entry)
	g.pax.append(o1)
	seed(4242)
	var want_next: float = randf()
	seed(4242)
	for i in 6:
		test_visit(o1, bar, "fun")
	var dice_untouched: bool = randf() == want_next      # six drinks drew nothing from the dice
	var off_ok: bool = dice_untouched and o1.tipsy == 0.0 and not o1.rowdy and g.v_rowdy == 0 and bar.served == 6
	var o2 = test_pax(bar.entry + Vector2i(1, 0))
	g.pax.append(o2)
	o1.rowdy = true      # even somebody marked rowdy by hand is ignored
	o1.hung_day = g.day
	o1.state = g.ST_IDLE
	o1.timer = 999.0
	var food0: float = float(o1.needs["food"])
	var dirt0: float = bar.dirt
	for i in 200:
		g.step_pax(o1, step)
	off_ok = off_ok and o1.rowdy_t == 0.0 and float(o1.needs["food"]) < food0 and o2.happy == 70.0 and g.complaints.is_empty() and bar.dirt == dirt0 and not g.hungover(o1) and g.v_sobered == 0
	g.hire("officer")
	var idle_officer = g.crew[-1]
	seed(4242)
	for i in 100:
		g.step_crew(idle_officer, step)
	off_ok = off_ok and randf() == want_next and idle_officer.charge == null and idle_officer.state == g.ST_IDLE and o1.escort == null \
		and Order.report_line(g.v_rowdy, g.v_escorted) == ""
	g.dismiss(idle_officer)
	g.pax.clear()

	# ---- tipsy builds at the Bar, less at the Casino, and fades: with time, with a plate of food, with a lie down
	g.rowdy_on = true
	var a = test_pax(bar.entry)
	g.pax.append(a)
	test_visit(a, bar, "fun")
	var build_ok: bool = a.tipsy == one and one == float(Order.DRINK["bar"]) and Order.drink("casino", a.type) < one and Order.drink("casino", a.type) > 0.0 \
		and Order.drink("bar", "party") > one and Order.drink("bar", "pensioner") < one and Order.drink("pool", a.type) == 0.0
	a.state = g.ST_IDLE
	a.timer = 999.0
	for i in 200:
		g.step_pax(a, step)
	var fade_ok: bool = absf(a.tipsy - (one - Order.FADE * 10.0)) < 0.05
	a.tipsy = 80.0
	test_visit(a, buffet, "food")
	fade_ok = fade_ok and is_equal_approx(a.tipsy, 80.0 - Order.BUFFET_SOAK)
	a.tipsy = 80.0
	test_visit(a, a.cabin, "rest")
	fade_ok = fade_ok and is_equal_approx(a.tipsy, 80.0 - Order.REST_SOAK)
	var dry_stock: Dictionary = g.prov.save_state()      # empty shelves: no drink, no tipsiness
	a.tipsy = 0.0
	while g.prov.units("drink") > 0:
		g.prov.consume("drink")
	test_visit(a, bar, "fun")
	build_ok = build_ok and a.tipsy == 0.0
	g.prov.load_state(dry_stock)
	g.complaints.clear()

	# ---- the threshold: three are merry, the fourth is one over the eight, and the tannoy says who is not coming
	a.tipsy = 0.0
	var before_line := true
	var visits := 0
	while not a.rowdy and visits < 20:
		before_line = before_line and g.v_rowdy == 0 and not g.rowdy_said
		test_visit(a, bar, "fun")
		visits += 1
	var turn_ok: bool = before_line and a.rowdy and visits == ceili(Order.ROWDY_AT / one) and g.v_rowdy == 1 and g.rowdy_said and a.thought == Order.SONG \
		and g.lbl_tannoy.text.contains("no Master-at-Arms") and g.order_state() == "none" and g.rowdy_aboard() == 1
	g.turn_rowdy(a)
	turn_ok = turn_ok and g.v_rowdy == 1      # not counted twice
	# One singer is the most a ship this empty gets in a cruise: the next drinker stops at merry.
	var merry = test_pax(bar.entry)
	g.pax.append(merry)
	for i in 8:
		test_visit(merry, bar, "fun")
	turn_ok = turn_ok and not merry.rowdy and g.v_rowdy == 1 and merry.tipsy == Order.ROWDY_AT - 1.0 and Order.most(2) == 1 and Order.most(13) == 1 and Order.most(32) == 4 and Order.most(0) == 1
	g.pax.erase(merry)
	# A rowdy passenger uses no rooms, however bored, and loses the trip ashore.
	a.needs["fun"] = 5.0
	a.tour = {"day": 1, "ashore": true, "want": true, "booked": {}}
	a.state = g.ST_IDLE
	g.decide(a)
	turn_ok = turn_ok and a.room == null and a.need == "" and (a.state == g.ST_IDLE or (a.state == g.ST_WALK and a.goal == "wander")) and not bool(a.tour["want"])
	a.needs["fun"] = 100.0

	# ---- the neighbours: near ones lose mood every verse and complain once; far ones, party people and anyone indoors do not
	a.state = g.ST_IDLE
	a.timer = 999.0
	a.pos = g.centre(bar.entry)
	a.rowdy_pulse = Order.PULSE
	a.rowdy_t = 0.0
	var near = test_pax(bar.entry)
	near.pos = a.pos + Vector2(g.TILE * 1.5, 0)
	var far = test_pax(bar.entry)
	far.pos = a.pos + Vector2(g.TILE * (Order.REACH + 1.5), 0)
	var reveller = test_pax(bar.entry)
	reveller.type = "party"
	reveller.T = PaxTypes.get_type("party")
	reveller.pos = a.pos + Vector2(0, g.TILE)
	var indoors = test_pax(bar.entry)
	indoors.pos = a.pos
	indoors.state = g.ST_INSIDE
	for q in [near, far, reveller, indoors]:
		g.pax.append(q)
	var all_dirt := 0.0
	for r in g.rooms:
		all_dirt += r.dirt
	var food_then: float = float(a.needs["food"])
	for i in int((Order.PULSE * 3.0 + 1.0) / step):
		g.step_pax(a, step)
	var dirt_now := 0.0
	for r in g.rooms:
		dirt_now += r.dirt
	var verse_ok: bool = absf(near.happy - (70.0 - 3.0 * Order.HIT)) < 0.01 and far.happy == 70.0 and reveller.happy == 70.0 and indoors.happy == 70.0 \
		and int(g.complaints.get(Order.COMPLAINT, 0)) == 1 and g.v_rowdy_gripes == 1 and absf(g.v_rowdy_mood - 3.0 * Order.HIT) < 0.01 and near.thought == Order.COMPLAINT \
		and absf(dirt_now - all_dirt - 3.0 * Order.MESS * g.refit.value("dirt_mult")) < 0.01 and float(a.needs["food"]) == food_then
	# A second singer costs the same neighbour the same mood, but it is still one complaint in the book.
	var b = test_pax(bar.entry)
	b.pos = a.pos + Vector2(g.TILE, g.TILE)
	g.pax.append(b)
	b.tipsy = Order.ROWDY_AT
	g.turn_rowdy(b)
	b.state = g.ST_IDLE
	b.timer = 999.0
	a.rowdy_pulse = 999.0
	for i in int((Order.PULSE * 2.0 + 1.0) / step):
		g.step_pax(b, step)
	verse_ok = verse_ok and int(g.complaints.get(Order.COMPLAINT, 0)) == 1 and g.v_rowdy_gripes == 1 and absf(near.happy - (70.0 - 5.0 * Order.HIT)) < 0.01 and g.v_rowdy == 2 \
		and absf(g.v_rowdy_mood - 5.0 * Order.HIT) < 0.01 and near.rowdy_by.size() == 2
	g.pax.erase(b)
	for q in [near, far, reveller, indoors]:
		g.pax.erase(q)

	# ---- left alone: sober after a sea day, with a headache, and nothing spent until tomorrow
	a.rowdy_t = 0.0
	a.happy = 70.0
	var t_alone := 0.0
	for i in 4000:
		if not a.rowdy:
			break
		g.step_pax(a, step)
		t_alone += step
	var crash: float = 70.0 - a.happy
	var alone_ok: bool = not a.rowdy and absf(t_alone - Order.alone_time(g.DAY_LEN)) < 0.2 and crash > Order.HANGOVER - 2.5 and crash <= Order.HANGOVER and a.tipsy == 0.0 \
		and g.v_sobered == 1 and a.thought == Order.HEADACHE and g.hungover(a) and g.v_escorted == 0
	a.needs["fun"] = 5.0
	a.needs["shop"] = 5.0
	a.state = g.ST_IDLE
	a.room = null
	g.decide(a)
	var skint: bool = not (a.room != null and str(g.DEFS[a.room.type]["need"]) in ["fun", "shop"])
	g.day = 2      # tomorrow is another day
	a.state = g.ST_IDLE
	a.room = null
	a.need = ""
	g.decide(a)
	alone_ok = alone_ok and skint and not g.hungover(a) and a.state == g.ST_WALK and a.room != null and str(g.DEFS[a.room.type]["need"]) in ["fun", "shop"]
	g.day = 1
	g.pax.erase(a)

	# ---- the Master-at-Arms: notices, walks over, takes them to their cabin, and it is over in a fraction of the time
	g.hire("officer")
	var e = g.crew[-1]
	e.energy = 100.0
	e.pos = g.centre(g.GANGWAY + Vector2i(1, 0))
	g.rowdy_said = false
	var z = test_pax(bar.entry)
	g.pax.append(z)
	z.tipsy = Order.ROWDY_AT
	g.turn_rowdy(z)
	var said_coming: bool = g.lbl_tannoy.text.contains("on the way") and g.order_state() == "coming"
	z.happy = 70.0
	z.state = g.ST_IDLE
	z.timer = 0.2
	var t_noticed := -1.0
	var t_escort := 0.0
	var saw_collar := false
	var saw_hand := false
	var saw_bed := false
	var tired0: float = e.energy
	for i in 4000:
		if not z.rowdy:
			break
		g.rebuild_occ()
		g.step_pax(z, step)
		g.step_crew(e, step)
		t_escort += step
		if t_noticed < 0.0 and e.charge == z:
			t_noticed = t_escort
		saw_collar = saw_collar or (e.goal == "collar" and z.escort == e and not g.in_hand(z))
		saw_hand = saw_hand or (g.in_hand(z) and e.goal == "escort" and e.room == z.cabin)
		saw_bed = saw_bed or (g.asleep_it_off(z) and z.cabin.inside.has(z) and e.charge == null and z.escort == null)
	var escort_ok: bool = said_coming and not z.rowdy and saw_collar and saw_hand and saw_bed and t_noticed >= Order.NOTICE - 0.1 and t_escort < Order.alone_time(g.DAY_LEN) * 0.75 \
		and g.v_escorted == 1 and g.v_sobered == 1 and absf(70.0 - z.happy - Order.BED_HIT) < 2.0 and not g.hungover(z) and z.tipsy == 0.0 and e.charge == null and z.escort == null \
		and e.energy < tired0 and e.wage == float(g.WAGE["officer"]) and not z.cabin.inside.has(z)
	# They tire and take breaks like anyone else: a tired one makes for the Crew Mess and leaves the singer to it.
	var z0 = test_pax(bar.entry)
	g.pax.append(z0)
	z0.tipsy = Order.ROWDY_AT
	g.turn_rowdy(z0)
	z0.rowdy_t = Order.NOTICE * 4.0
	z0.state = g.ST_IDLE
	z0.timer = 999.0
	g.crew_release(e)
	e.energy = g.TIRED - 1.0
	g.crew_decide(e)
	var break_ok: bool = e.charge == null and z0.escort == null and (e.goal == "rest" or e.goal == "skulk") and g.order_state() == "break"
	g.crew_release(e)
	e.energy = 100.0
	g.pax.erase(z0)
	g.pax.erase(z)

	# ---- dismissed on the way over, and dismissed with a passenger by the elbow: nobody is left stuck
	var z2 = test_pax(bar.entry)
	g.pax.append(z2)
	z2.tipsy = Order.ROWDY_AT
	g.turn_rowdy(z2)
	z2.rowdy_t = Order.NOTICE * 4.0
	z2.state = g.ST_IDLE
	z2.timer = 999.0
	e.pos = g.centre(g.GANGWAY + Vector2i(1, 0))
	for i in 200:
		g.step_crew(e, step)
		if e.goal == "collar":
			break
	var on_way: bool = e.goal == "collar" and z2.escort == e and e.charge == z2
	g.dismiss(e)
	var stuck_ok: bool = on_way and z2.escort == null and e.charge == null and not g.crew.has(e) and z2.rowdy
	g.hire("officer")
	e = g.crew[-1]
	e.energy = 100.0
	for i in 2000:
		g.rebuild_occ()
		g.step_pax(z2, step)
		g.step_crew(e, step)
		if g.in_hand(z2):
			break
	var held: bool = g.in_hand(z2) and e.goal == "escort"
	g.dismiss(e)
	stuck_ok = stuck_ok and held and z2.escort == null and not g.in_hand(z2) and e.charge == null and z2.rowdy and z2.state == g.ST_IDLE and z2.timer <= 0.5
	for i in 40:
		g.step_pax(z2, step)
	stuck_ok = stuck_ok and (z2.state == g.ST_WALK or z2.timer < 5.0) and z2.rowdy      # off again, singing

	# ---- the cabin they were being walked to is bulldozed: the officer lets go, and the passenger sobers up the slow way
	var doomed = null
	for r in g.rooms:
		if r.type == "cabins" and r != first_room("cabins"):
			doomed = r
	z2.cabin = doomed
	z2.rowdy_t = Order.NOTICE * 4.0
	g.hire("officer")
	e = g.crew[-1]
	e.energy = 100.0
	for i in 2000:
		g.rebuild_occ()
		g.step_pax(z2, step)
		g.step_crew(e, step)
		if g.in_hand(z2):
			break
	var held2: bool = g.in_hand(z2) and e.room == doomed
	g.phase = g.PH_PORT      # the only time cabins can go
	g.demolish(doomed)
	g.phase = g.PH_SEA
	for i in 200:
		g.rebuild_occ()
		g.step_pax(z2, step)
		g.step_crew(e, step)
	var doomed_ok: bool = doomed != null and held2 and doomed.dead and e.charge == null and e.room == null and z2.escort == null and z2.rowdy and not g.in_hand(z2) \
		and (z2.state == g.ST_WALK or z2.state == g.ST_IDLE) and e.goal != "escort" and e.goal != "collar"
	z2.rowdy_t = Order.alone_time(g.DAY_LEN) - 1.0
	for i in 60:
		g.step_pax(z2, step)
		g.step_crew(e, step)
	doomed_ok = doomed_ok and not z2.rowdy and g.v_sobered == 2 and g.hungover(z2) and e.charge == null
	g.dismiss(e)
	g.pax.clear()

	var edge: Dictionary = order_edges()
	var edges_ok: bool = not edge.values().has(false)

	# ---- through a save: one Master-at-Arms from the quay, with service behind them. Then the same ship as a save from before the job existed.
	var on_quay: Array = g.applicants.filter(func(ap): return ap["job"] == "officer")
	var save_ok: bool = on_quay.size() == Roster.OFFICERS.size()
	g.hire_applicant(on_quay[0])
	var o = g.crew[-1]
	o.trips = 4
	o.wage = float(g.WAGE["officer"]) + Roster.raise_for(float(g.WAGE["officer"]))
	g.crew_tune(o)
	var who: String = o.name
	var kept: String = "%s/%s/%d/%s/%d/%d" % [o.name, o.role, o.pace, o.trait_id, o.trips, int(o.wage)]
	g.last_rowdy = 3
	g.phase = g.PH_PORT
	var crew_n: int = g.crew.size()
	save_ok = save_ok and SaveGame.write(96, g.save_data())
	var old_save: Dictionary = g.save_data()
	old_save.erase("officers")
	old_save.erase("last_rowdy")
	old_save["crew"] = (old_save["crew"] as Array).filter(func(c): return c["job"] != "officer")
	old_save["applicants"] = (old_save["applicants"] as Array).filter(func(ap): return ap["job"] != "officer")
	g.dismiss(o)
	g.last_rowdy = 0
	save_ok = save_ok and g.load_game(96) and g.crew.size() == crew_n and g.count_crew("officer") == 1 and g.last_rowdy == 3 \
		and g.crew.any(func(c): return "%s/%s/%d/%s/%d/%d" % [c.name, c.role, c.pace, c.trait_id, c.trips, int(c.wage)] == kept) \
		and g.applicants.filter(func(ap): return ap["job"] == "officer").size() == Roster.OFFICERS.size() - 1 and not g.applicants.any(func(ap): return ap["name"] == who)
	var old_ok: bool = SaveGame.write(96, old_save) and g.load_game(96) and g.crew.size() == crew_n - 1 and g.count_crew("officer") == 0 and g.last_rowdy == 0 \
		and g.applicants.filter(func(ap): return ap["job"] == "officer").size() == Roster.OFFICERS.size() and g.applicants.any(func(ap): return ap["name"] == who)
	SaveGame.remove(96)

	# ---- the words
	var lines := {}
	for i in Order.LINES.size():
		lines[Order.line(i, "none")] = true
	var words_ok: bool = Order.report_line(5, 3) == "Rowdy passengers: 5. Escorted to bed: 3." and Order.report_line(0, 0) == "" and lines.size() >= 4 \
		and Order.line(1, "coming").contains("on the way") and Order.line(2, "break").contains("tea break") and Order.how(0, 0) == "none" and Order.how(2, 1) == "coming" and Order.how(2, 2) == "break" \
		and Order.hint(4, 0).begins_with("4 passengers turned rowdy last cruise") and Order.hint(4, 1) == "" and Order.hint(0, 0) == "" \
		and Roster.job_name("officer") == "Master-at-Arms" and Roster.job_name("steward") == "Steward"
	g.pax.clear()
	g.complaints.clear()
	g.rowdy_on = was_on
	g.quiet_under = Order.QUIET_UNDER
	g.sick_on = was_sick
	g.wear_on = was_wear
	g.phase = was_phase
	g.autotest = was_auto
	g.day = was_day
	print("ORDER TEST: ", "PASS" if off_ok and build_ok and fade_ok and turn_ok and verse_ok and alone_ok and escort_ok and break_ok and stuck_ok and doomed_ok and save_ok and old_ok and words_ok and edges_ok else "FAIL",
		"  off-switch ", off_ok, ", builds ", build_ok, ", fades ", fade_ok, ", turns rowdy ", turn_ok, " (", visits, " drinks), neighbours ", verse_ok, ", sobers alone ", alone_ok, " (", snappedf(t_alone, 0.1), "s, mood -", snappedf(crash, 0.1),
		"), escorted ", escort_ok, " (noticed ", snappedf(t_noticed, 0.1), "s, over in ", snappedf(t_escort, 0.1), "s), break ", break_ok, ", dismissed ", stuck_ok, ", cabin bulldozed ", doomed_ok, ", saved ", save_ok, ", old save ", old_ok, ", words ", words_ok,
		", ill and rowdy ", edge["ill"], ", tired mid-arrest ", edge["tired"], ", gangway ", edge["gangway"], ", twenty ", edge["twenty"], ", queued ", edge["queued"], ", stripes ", edge["stripes"], ", decks ", edge["decks"])


func order_edges() -> Dictionary:
	# The awkward corners, called by order_self_test at sea with the switch on, nobody aboard and no
	# Master-at-Arms: rowdy and ill at once, the gangway in the middle of an arrest, the ship that
	# reaches twenty passengers, turning rowdy in a queue or indoors, stripes, and a cabin upstairs.
	var out := {}
	var step := 0.05
	var bar = first_room("bar")
	var keep_money: float = g.money
	var keep_gone := [g.v_left, g.v_happy_sum, g.v_furious, g.v_refunds, g.v_sick_left, g.v_sick_refunds, g.v_ill]
	g.v_rowdy = 0
	g.v_escorted = 0
	if g.prov.units("drink") < 20:
		g.prov.buy("drink", "", 40, Ports.HOME)
	g.hire("officer")
	var e = g.crew[-1]
	e.energy = 100.0
	e.pos = g.centre(g.GANGWAY + Vector2i(1, 0))

	# ---- rowdy and ill at once: the last drink goes down as the prawn comes up. They roam, are seen to bed
	# by an officer on their last legs, and wake up sober and still ill.
	g.sick_on = true
	var s = test_pax(bar.entry)
	g.pax.append(s)
	var ill_ok: bool = g.fall_ill(s)
	s.tipsy = Order.ROWDY_AT - 1.0
	test_visit(s, bar, "fun")
	ill_ok = ill_ok and s.rowdy and s.ill and g.v_rowdy == 1
	s.state = g.ST_IDLE
	g.decide(s)
	ill_ok = ill_ok and s.room == null and s.need == "" and (s.state == g.ST_IDLE or s.goal == "wander")      # singing, not queueing for the nurse
	s.rowdy_t = Order.NOTICE * 4.0
	var green_in_hand := false
	var tea_after := false
	for i in 4000:
		if not s.rowdy:
			break
		g.rebuild_occ()
		g.step_pax(s, step)
		g.step_crew(e, step)
		if g.in_hand(s) and not green_in_hand:
			green_in_hand = true
			e.energy = 0.5      # dead on their feet with a passenger by the elbow: the job is finished first
		tea_after = tea_after or (g.asleep_it_off(s) and (e.goal == "rest" or e.goal == "skulk"))
	ill_ok = ill_ok and green_in_hand and not s.rowdy and s.ill and g.v_escorted == 1 and e.charge == null
	s.state = g.ST_IDLE
	g.decide(s)
	ill_ok = ill_ok and s.need == "sickbed" and s.goal == "cabin"      # no Sick Bay on this ship: back to bed, for a different reason
	out["tired"] = green_in_hand and tea_after      # and only then the tea break
	out["ill"] = ill_ok
	g.crew_release(e)
	e.energy = 100.0

	# ---- the gangway: one asleep, one by the elbow, one ill. Everybody is let go and everybody leaves.
	var u = test_pax(bar.entry)
	var w = test_pax(bar.entry)
	for q in [u, w]:
		g.pax.append(q)
		q.tipsy = Order.ROWDY_AT
		g.turn_rowdy(q)
		q.state = g.ST_IDLE
		q.timer = 999.0
	e.pos = g.centre(u.cabin.entry)
	u.pos = e.pos + Vector2(8, 0)
	e.charge = u
	u.escort = e
	g.take_in_hand(e, u)
	for i in 400:
		if g.asleep_it_off(u):
			break
		g.rebuild_occ()
		g.step_pax(u, step)
		g.step_crew(e, step)
	var abed: bool = g.asleep_it_off(u) and u.cabin.inside.has(u)
	w.pos = e.pos + Vector2(8, 0)
	w.rowdy_t = Order.NOTICE * 4.0
	for i in 400:
		if g.in_hand(w):
			break
		g.rebuild_occ()
		g.step_pax(w, step)
		g.step_crew(e, step)
	var held: bool = g.in_hand(w) and e.charge == w and g.asleep_it_off(u)
	s.ill_t = 0.0
	g.v_left = 0
	g.v_furious = 0
	g.v_sick_left = 0
	g.phase = g.PH_DISEMBARK
	g.begin_disembark()
	var let_go: bool = e.charge == null and w.escort == null and not g.in_hand(w) and u.state == g.ST_IDLE and not u.cabin.inside.has(u) and w.rowdy and u.rowdy
	var no_arrests := true
	for i in 3000:
		if g.v_left == 3:
			break
		g.rebuild_occ()
		for q in [s, u, w]:
			g.step_pax(q, step)
		g.step_crew(e, step)
		no_arrests = no_arrests and e.charge == null and e.goal != "collar" and e.goal != "escort"
	out["gangway"] = abed and held and let_go and no_arrests and g.v_left == 3 and s.state == g.ST_GONE and u.state == g.ST_GONE and w.state == g.ST_GONE \
		and g.v_furious == 0 and g.v_sick_left == 1      # singing at the gangway costs nothing; being green there still does
	g.phase = g.PH_SEA
	g.pax.clear()
	g.crew_release(e)
	g.sick_on = false
	for r in g.rooms:
		r.dirt = 0.0
		r.inside.clear()
		r.queue.clear()

	# ---- twenty aboard: with nineteen the fourth drink stops at merry; the twentieth up the gangway changes that,
	# and then it is one singer in seven and no more
	g.quiet_under = Order.QUIET_UNDER
	g.v_rowdy = 0
	for i in Order.QUIET_UNDER - 1:
		g.pax.append(test_pax(bar.entry))
	for q in g.pax:
		q.state = g.ST_IDLE
		q.timer = 999.0
	g.pax[0].tipsy = Order.ROWDY_AT - 1.0
	test_visit(g.pax[0], bar, "fun")
	var polite: bool = not g.pax[0].rowdy and g.pax[0].tipsy == Order.ROWDY_AT - 1.0 and g.v_rowdy == 0 and not Order.rowdy(g.pax[0].tipsy)
	g.pax.append(test_pax(bar.entry))
	test_visit(g.pax[0], bar, "fun")
	var crossed: bool = g.pax[0].rowdy and g.v_rowdy == 1
	for i in [1, 2, 3]:
		g.pax[i].tipsy = Order.ROWDY_AT - 1.0
		test_visit(g.pax[i], bar, "fun")
	out["twenty"] = polite and crossed and g.pax.size() == Order.QUIET_UNDER and Order.most(g.pax.size()) == 2 and g.pax[1].rowdy and not g.pax[2].rowdy and not g.pax[3].rowdy and g.v_rowdy == 2
	g.quiet_under = 0
	g.pax.clear()

	# ---- turning rowdy in a queue, and indoors: out of the queue at once, out of the room when they are done, and off down the corridor
	var q1 = test_pax(bar.entry)
	g.pax.append(q1)
	q1.room = bar
	q1.need = "fun"
	q1.state = g.ST_QUEUE
	bar.queue.append(q1)
	q1.tipsy = Order.ROWDY_AT
	g.turn_rowdy(q1)
	var queue_ok: bool = q1.rowdy and not bar.queue.has(q1) and q1.state == g.ST_IDLE
	var pool = first_room("pool")
	var q2 = test_pax(pool.entry)
	g.pax.append(q2)
	q2.room = pool
	q2.need = "fun"
	q2.state = g.ST_INSIDE
	q2.timer = 1.0
	pool.inside.append(q2)
	q2.tipsy = Order.ROWDY_AT
	g.turn_rowdy(q2)
	for i in 60:
		g.rebuild_occ()
		g.step_pax(q1, step)
		g.step_pax(q2, step)
	out["queued"] = queue_ok and q2.rowdy and not pool.inside.has(q2) and q2.room == null and q2.need == "" and q1.room == null \
		and (q1.state == g.ST_WALK or q1.state == g.ST_IDLE) and (q2.state == g.ST_WALK or q2.state == g.ST_IDLE)
	g.pax.clear()

	# ---- stripes: a Master-at-Arms earns one like anybody, asks for the rise, tires slower once paid, and walks out if ignored, letting go of whoever they had
	var others: Array = g.crew.duplicate()
	others.erase(e)
	g.crew = [e]
	e.trips = Roster.STRIPE_EVERY - 1
	var base: float = float(g.WAGE["officer"])
	g.crew_homecoming()
	var rise_ok: bool = e.trips == Roster.STRIPE_EVERY and e.ask == Roster.raise_for(base) and g.rises_asked() == 1 and is_equal_approx(e.drain, Roster.STRIPE_DRAIN * Roster.SULK_DRAIN)
	g.pay_rise(e)
	rise_ok = rise_ok and e.wage == base + Roster.raise_for(base) and e.ask == 0.0 and is_equal_approx(e.drain, Roster.STRIPE_DRAIN)
	e.trips = Roster.STRIPE_EVERY * 2 - 1
	g.crew_homecoming()
	rise_ok = rise_ok and e.ask == Roster.raise_for(base)
	var z = test_pax(bar.entry)
	g.pax.append(z)
	z.tipsy = Order.ROWDY_AT
	g.turn_rowdy(z)
	e.charge = z
	z.escort = e
	e.goal = "collar"
	for i in Roster.PATIENCE:
		g.crew_homecoming()
	out["stripes"] = rise_ok and not g.crew.has(e) and z.escort == null and e.charge == null
	g.crew = others
	g.pax.clear()

	# ---- a cabin on the other deck: up the stairs with a passenger in tow, and then again by lift
	g.phase = g.PH_PORT
	var build_money: float = g.money
	g.decks = 2
	g.rebuild_nav()
	var foot := Vector2i(16, 5)
	var head: Vector2i = foot + Vector2i(0, g.DECK_OFF)
	g.levels.link(foot, head)
	var up = g.place_room("cabins", Vector2i(15, g.DECK_OFF), 0, true)
	g.rebuild_nav()
	g.phase = g.PH_SEA
	var decks_ok: bool = up != null and g.deck_of(up.entry) == 1
	for by_lift in [false, true]:
		if by_lift:
			g.lifts[foot] = g.new_lift()
		g.hire("officer")
		var f = g.crew[-1]
		f.energy = 100.0
		var x = test_pax(bar.entry)
		g.pax.append(x)
		x.cabin = up
		x.tipsy = Order.ROWDY_AT
		g.turn_rowdy(x)
		x.rowdy_t = Order.NOTICE * 4.0
		x.state = g.ST_IDLE
		x.timer = 999.0
		var was_bedded: int = g.v_escorted
		var towed_up := false
		var t_up := 0.0
		for i in 4000:
			if not x.rowdy:
				break
			g.rebuild_occ()
			g.clock += step
			g.update_lifts(step)
			g.step_pax(x, step)
			g.step_crew(f, step)
			t_up += step
			towed_up = towed_up or (g.in_hand(x) and g.deck_of(g.tile_of(f.pos)) == 1 and g.deck_of(g.tile_of(x.pos)) == 1)
		decks_ok = decks_ok and towed_up and not x.rowdy and g.v_escorted == was_bedded + 1 and g.deck_of(g.tile_of(x.pos)) == 1 and f.charge == null and not f.riding \
			and t_up < Order.alone_time(g.DAY_LEN) and (not by_lift or int(g.lifts[foot]["carried"]) >= 1)
		g.pax.clear()
		g.dismiss(f)
	out["decks"] = decks_ok
	g.phase = g.PH_PORT
	g.reset_lifts()
	g.lifts.erase(foot)
	g.stairs.erase(foot)
	g.stairs.erase(head)
	if up != null:
		g.demolish(up)
	g.decks = 1
	g.rebuild_nav()
	for r in g.rooms:
		g.compute_spots(r)
	g.money = build_money
	g.phase = g.PH_SEA

	g.money = keep_money
	g.v_left = keep_gone[0]
	g.v_happy_sum = keep_gone[1]
	g.v_furious = keep_gone[2]
	g.v_refunds = keep_gone[3]
	g.v_sick_left = keep_gone[4]
	g.v_sick_refunds = keep_gone[5]
	g.v_ill = keep_gone[6]
	return out


func swell_pax(suite, at: Vector2i = g.GANGWAY + Vector2i(1, 0)):
	# A checked-in Suite guest with nothing on their mind, whose Suite is the one given.
	var p = test_pax(at)
	p.type = Suites.GUEST
	p.T = PaxTypes.get_type(p.type)
	p.cabin = suite
	return p


func gangway(moods: Array, swells: int, suite) -> float:
	# A whole ship's company walks off with the moods given, the first `swells` of them Suite guests,
	# and the real end of the cruise is worked out. Returns the reputation the ship comes home with.
	g.pax.clear()
	g.phase = g.PH_DISEMBARK
	g.voyage = 5
	g.reputation = 60.0
	g.v_happy_sum = 0.0
	g.v_left = 0
	g.v_rep = 0.0
	g.v_n = moods.size()
	g.v_suite_n = swells
	g.v_suite_left = 0
	g.v_suite_happy = 0
	g.v_suite_cross = 0
	g.v_suite_mood = 0.0
	for i in moods.size():
		var p = swell_pax(suite) if i < swells else test_pax()
		p.happy = float(moods[i])
		g.leave_ship(p)
	g.finish_voyage()
	g.report_panel.visible = false
	g.game_over = false
	return g.reputation


func suite_edges(s1, s2) -> Dictionary:
	# The awkward corners, called by suite_self_test at sea with two Suites built and nobody aboard:
	# refunds that stack, a Suite guest who is ill, one who is rowdy, a grubby Suite, a Suite upstairs,
	# too few lifeboats, the two reputations the brochure quotes, and a ship with more Suite beds than seats.
	var out := {}
	var step := 0.05
	var keep_money: float = g.money
	var keep_gone := [g.v_left, g.v_happy_sum, g.v_furious, g.v_refunds, g.v_sick_left, g.v_sick_refunds, g.v_ill, g.v_suite_left, g.v_suite_mood, g.v_suite_happy, g.v_suite_cross, g.v_escorted, g.v_rowdy]
	var keep_rep: float = g.reputation
	var keep_demand: float = g.demand
	g.sick_on = true

	# ---- refunds: furious and green at once, and nobody is handed back more than they paid
	var paid: float = Suites.fare(g.ticket_price)
	var both = swell_pax(s1)
	both.happy = 5.0
	both.ill = true
	var back0: float = g.v_refunds
	var green0: int = g.v_sick_left
	g.leave_ship(both)
	var refund_ok: bool = is_equal_approx(g.v_refunds - back0, paid) and is_equal_approx(keep_money - g.money, paid) and g.v_sick_left == green0 + 1
	var glum = swell_pax(s1)      # cross and green, but not furious: the lurgy's quarter, of the Suite fare
	glum.happy = 45.0
	glum.ill = true
	back0 = g.v_refunds
	g.leave_ship(glum)
	refund_ok = refund_ok and is_equal_approx(g.v_refunds - back0, Sickbay.refund(paid)) and Sickbay.refund(paid) < paid
	var plain = test_pax()      # an ordinary passenger still gets both: half and a quarter
	plain.happy = 5.0
	plain.ill = true
	back0 = g.v_refunds
	g.leave_ship(plain)
	var plain_paid: float = g.ticket_price * float(plain.T["fare"])
	refund_ok = refund_ok and is_equal_approx(g.v_refunds - back0, plain_paid * 0.5 + Sickbay.refund(plain_paid)) and g.v_refunds - back0 < plain_paid
	out["refund"] = refund_ok
	g.money = keep_money

	# ---- ill: bed rest means their own Suite, and nobody else's bed
	g.pax.clear()
	var ill = swell_pax(s2, Vector2i(12, 9))
	g.pax.append(ill)
	ill.ill = true
	ill.ill_griped = true
	ill.cooldown["sick"] = 999.0      # no nurse to be had
	g.sick_decide(ill)
	var ill_ok: bool = ill.state == g.ST_WALK and ill.need == "sickbed" and ill.room == s2
	for i in 1200:
		if ill.state == g.ST_INSIDE:
			break
		g.rebuild_occ()
		g.step_pax(ill, step)
	out["ill"] = ill_ok and ill.state == g.ST_INSIDE and ill.room == s2 and s2.inside.has(ill)
	s2.inside.clear()
	g.pax.clear()

	# ---- grubby: their own Suite half as dirty as anyone else would mind, and a filthy one can make them ill
	g.complaints.clear()
	var host = swell_pax(s1)
	s1.dirt = g.FILTHY * 0.6
	g.sick_force = 0.0
	var ill0: int = g.v_ill
	test_visit(host, s1, "rest")
	var dirt_ok: bool = int(g.complaints.get("Disgusting state of the Suite", 0)) == 1 and not host.ill and g.v_ill == ill0
	s1.dirt = g.FILTHY
	test_visit(host, s1, "rest")
	out["dirt"] = dirt_ok and host.ill and g.v_ill == ill0 + 1 and g.DIRT.has("suite") and not Engineering.wears("suite")
	g.sick_force = -1.0
	s1.dirt = 0.0
	g.complaints.clear()
	g.sick_on = false

	# ---- rowdy: the Master-at-Arms walks them to the Suite, not to a cabin
	var bar = first_room("bar")
	g.hire("officer")
	var f = g.crew[-1]
	f.energy = 100.0
	var x = swell_pax(s2, bar.entry)
	g.pax.append(x)
	x.tipsy = Order.ROWDY_AT
	g.turn_rowdy(x)
	x.rowdy_t = Order.NOTICE * 4.0
	x.state = g.ST_IDLE
	x.timer = 999.0
	var bedded0: int = g.v_escorted
	var slummed := false
	var where = null
	for i in 4000:
		if not x.rowdy:
			break
		g.rebuild_occ()
		g.clock += step
		g.step_pax(x, step)
		g.step_crew(f, step)
		if x.state == g.ST_INSIDE and x.room != null:
			where = x.room
			slummed = slummed or x.room.type == "cabins"
	out["rowdy"] = not x.rowdy and g.v_escorted == bedded0 + 1 and where == s2 and not slummed and f.charge == null
	g.pax.clear()
	s2.inside.clear()
	g.dismiss(f)

	# ---- a Suite on the other deck: up the stairs for a lie down, and then again by lift
	g.phase = g.PH_PORT
	var build_money: float = g.money
	g.decks = 2
	g.rebuild_nav()
	var foot := Vector2i(16, 5)
	var head: Vector2i = foot + Vector2i(0, g.DECK_OFF)
	g.levels.link(foot, head)
	var up = g.place_room("suite", Vector2i(15, g.DECK_OFF), 0, true)
	g.rebuild_nav()
	g.phase = g.PH_SEA
	var decks_ok: bool = up != null and g.deck_of(up.entry) == 1 and g.suite_beds() == 3 * Suites.BEDS
	for by_lift in [false, true]:
		if by_lift:
			g.lifts[foot] = g.new_lift()
		var u = swell_pax(up, Vector2i(12, 9))
		g.pax.append(u)
		u.needs["rest"] = 10.0
		u.state = g.ST_IDLE
		u.timer = 0.0
		var rested := false
		for i in 4000:
			g.rebuild_occ()
			g.clock += step
			g.update_lifts(step)
			g.step_pax(u, step)
			if u.state == g.ST_INSIDE and u.room == up:
				rested = true
				break
		decks_ok = decks_ok and rested and g.deck_of(g.tile_of(u.pos)) == 1 and int(g.complaints.get(Suites.COMPLAINT, 0)) == 0 and (not by_lift or int(g.lifts[foot]["carried"]) >= 1)
		up.inside.clear()
		g.pax.clear()
	out["decks"] = decks_ok
	g.phase = g.PH_PORT
	g.reset_lifts()
	g.lifts.erase(foot)
	g.stairs.erase(foot)
	g.stairs.erase(head)
	if up != null:
		g.demolish(up)
	g.decks = 1
	g.rebuild_nav()
	for r in g.rooms:
		g.compute_spots(r)
	g.money = build_money

	# ---- the two reputations in the brochure, to the point: none at 40, all at 70, and no half guests either side
	g.reputation = Suites.SELLS_FROM
	var edge_ok: bool = g.suite_bookings() == 0 and Suites.booking_text(g.suite_beds(), g.reputation).begins_with("None sold")
	g.reputation = Suites.SELLS_FROM + 0.01
	edge_ok = edge_ok and g.suite_bookings() == 0
	g.reputation = Suites.SELLS_OUT - 0.01
	edge_ok = edge_ok and g.suite_bookings() == g.suite_beds()      # four beds round up to sold out a shade early
	g.reputation = Suites.SELLS_OUT
	edge_ok = edge_ok and g.suite_bookings() == g.suite_beds() and Suites.booking_text(g.suite_beds(), g.reputation) == "Sold out"
	edge_ok = edge_ok and Suites.booked(100, Suites.SELLS_OUT - 0.01) == 100 and Suites.booked(100, Suites.SELLS_OUT - 0.3) == 99 and Suites.booked(100, Suites.SELLS_FROM + 0.3) == 1 and Suites.booked(0, 100.0) == 0
	out["edge"] = edge_ok

	# ---- too few lifeboats: Suite guests are seated first, and every figure the player is shown agrees
	g.reputation = 80.0
	g.demand = 1.0
	var was_boats: int = g.refit.level("lifeboats")
	g.refit.set_level("lifeboats", 0)
	g.apply_refit()
	var seats: int = g.pax_limit()
	var fc: Dictionary = g.forecast()
	var boats_ok: bool = g.total_beds() > seats and g.bookings() == seats and int(fc["pax"]) == seats and int(fc["suite_pax"]) == 4 and g.forecast_line().contains("Lifeboats seat only %d" % seats) and g.boats_tip().contains("%d beds" % g.total_beds())
	# More Suite beds than seats (a ship that is nearly all Suites): the seats cap them, and the words say why.
	boats_ok = boats_ok and Suites.booking_text(30, 80.0, seats) == "%d of 30 beds sold: the lifeboats are full" % seats and Suites.booking_text(30, 80.0, 30) == "Sold out" and Suites.booking_text(30, 80.0) == "Sold out" \
		and Suites.booking_text(4, 30.0, 0).begins_with("None sold") and Suites.booking_text(4, 60.0, 3).begins_with("3 of 4 beds sold.")
	g.refit.set_level("lifeboats", was_boats)
	g.apply_refit()
	out["boats"] = boats_ok
	g.money = build_money
	g.phase = g.PH_SEA

	for r in [s1, s2]:
		r.dirt = 0.0
		r.inside.clear()
	g.pax.clear()
	g.complaints.clear()
	g.reputation = keep_rep
	g.demand = keep_demand
	g.money = keep_money
	g.v_left = keep_gone[0]
	g.v_happy_sum = keep_gone[1]
	g.v_furious = keep_gone[2]
	g.v_refunds = keep_gone[3]
	g.v_sick_left = keep_gone[4]
	g.v_sick_refunds = keep_gone[5]
	g.v_ill = keep_gone[6]
	g.v_suite_left = keep_gone[7]
	g.v_suite_mood = keep_gone[8]
	g.v_suite_happy = keep_gone[9]
	g.v_suite_cross = keep_gone[10]
	g.v_escorted = keep_gone[11]
	g.v_rowdy = keep_gone[12]
	return out


func suite_self_test() -> void:
	# Suites from end to end: nothing at all on a ship without one; sold by reputation, and more steeply
	# than cabins; the premium fare charged, counted and refunded; guests who board first and live only
	# in their own Suite; double the spending aboard and ashore; less patience with dirt, queues and
	# singing; what they do to the ship's name both ways; a Suite that cannot go while it is sold, and
	# guests who cope when it does; lifeboat seats; the forecast; and the save file.
	var was_phase: int = g.phase
	var was_auto: bool = g.autotest
	var was_rep: float = g.reputation
	var was_demand: float = g.demand
	var was_sick: bool = g.sick_on
	var was_rowdy: bool = g.rowdy_on
	var was_wear: bool = g.wear_on
	var was_voyage: int = g.voyage
	var was_boats: int = g.refit.level("lifeboats")
	g.autotest = false
	g.sick_on = false
	g.wear_on = false
	g.rowdy_on = true
	g.phase = g.PH_PORT
	g.pax.clear()
	g.complaints.clear()
	for r in g.rooms:
		r.dirt = 0.0
		r.wear = 0.0
		r.queue.clear()
		r.inside.clear()
		r.residents.clear()
	for c in g.crew:
		g.crew_release(c)
	if g.count_crew("steward") == 0:
		g.hire("steward")
	g.rebuild_occ()
	g.career = load("res://scripts/career.gd").new()      # the cruises below are not for the record
	g.reputation = 60.0
	g.demand = 0.8
	var days: int = Ports.plan_days(g.stops).size()

	# ---- no Suite aboard: nothing is sold, nothing is forecast, and the dice are not touched
	seed(4242)
	var want_next: float = randf()
	seed(4242)
	var b0: int = g.bookings()
	var fc0: Dictionary = g.forecast()
	var none_ok: bool = randf() == want_next and g.count_rooms("suite") == 0 and g.suite_beds() == 0 and g.suite_bookings() == 0 and g.total_beds() == g.cabin_beds() \
		and b0 == maxi(1, mini(int(round(g.total_beds() * g.fill())), g.pax_limit())) and int(fc0["suite_pax"]) == 0 and is_equal_approx(float(fc0["income"]), b0 * g.quote_ticket() + b0 * days * Forecast.SPEND * Forecast.spend_lift(g, b0))
	g.reputation = 100.0
	none_ok = none_ok and g.suite_bookings() == 0 and g.bookings() == b0 and Suites.report_line(0, 0, 0, 0.0) == ""
	var plain = test_pax()
	plain.happy = 95.0
	g.leave_ship(plain)      # an ordinary passenger, however pleased, is nobody's Suite guest
	none_ok = none_ok and g.v_suite_left == 0 and g.v_suite_happy == 0 and not Suites.is_guest(PaxTypes.default_type()) and not PaxTypes.ids().has(Suites.GUEST)

	# ---- bookings: by reputation, and steeper than the cabins
	var s1 = g.place_room("suite", Vector2i(25, 0), 0, true)
	var s2 = g.place_room("suite", Vector2i(28, 0), 0, true)
	var book_ok: bool = s1 != null and s2 != null
	if not book_ok:
		print("SUITE TEST: FAIL  the test ship has no room for two Suites at (25, 0) and (28, 0)")
		return
	book_ok = g.suite_beds() == 2 * Suites.BEDS and g.total_beds() == g.cabin_beds() + 4 and int(g.DEFS["suite"]["cap"]) == Suites.BEDS and g.DEFS["suite"]["size"] == g.DEFS["cabins"]["size"]
	var sold := {}
	for rep in [10, 20, 40, 50, 60, 70, 75, 80, 100]:
		g.reputation = float(rep)
		sold[rep] = g.suite_bookings()
	book_ok = book_ok and sold[10] == 0 and sold[20] == 0 and sold[40] == 0 and sold[50] == 1 and sold[60] == 3 and sold[70] == 4 and sold[75] == 4 and sold[80] == 4 and sold[100] == 4
	# One star sells no Suite while the cabins are still two fifths full; from there the Suites climb more than twice as fast.
	book_ok = book_ok and Suites.fill(20.0) == 0.0 and clampf(0.2 + 20.0 / 100.0, 0.2, 1.0) > 0.3 and (Suites.fill(Suites.SELLS_OUT) - Suites.fill(Suites.SELLS_FROM)) > 2.0 * (Suites.SELLS_OUT - Suites.SELLS_FROM) / 100.0
	g.reputation = 80.0
	g.demand = 1.0
	var n: int = g.bookings()
	book_ok = book_ok and n == mini(int(round(g.cabin_beds() * g.fill())) + 4, g.pax_limit())

	# ---- lifeboats: seats cap everybody, and Suite guests are seated first
	g.refit.set_level("lifeboats", 0)
	g.apply_refit()
	var seats: int = g.pax_limit()
	var boats_ok: bool = g.total_beds() > seats and g.bookings() == seats and g.suite_bookings() == 4 and g.boats_short() == g.total_beds() - seats
	g.refit.set_level("lifeboats", g.refit.max_level("lifeboats"))
	g.apply_refit()
	boats_ok = boats_ok and g.bookings() == n and g.pax_limit() >= n

	# ---- the forecast counts their fares and their spending
	var quote: float = g.quote_ticket()
	var fc: Dictionary = g.forecast()
	var each: float = Forecast.SPEND * Forecast.spend_lift(g, n)      # what a head spends a day on this ship (scripts/forecast.gd)
	var extra: float = 4 * quote * (Suites.fare_mult() - 1.0) + 4 * days * each * (Suites.spend_mult() - 1.0)
	var fc_ok: bool = int(fc["suite_pax"]) == 4 and int(fc["pax"]) == n and is_equal_approx(float(fc["income"]), n * quote + n * days * each + extra) and extra > 4 * quote \
		and is_equal_approx(Suites.extra_income(4, quote, days, each), extra) and float(fc["refunds"]) > float(g.fury_guess(n)["share"]) * n * quote * 0.5

	# ---- sailing: the premium fare is charged and counted, they board first, and each has a bed in a Suite
	for flag in ["crew_warned", "stairs_warned", "loss_warned", "prov_warned", "wear_warned"]:
		g.set(flag, true)      # every warning has been heard
	var purse: float = g.money
	g.start_voyage()
	var fare_ok: bool = g.phase == g.PH_BOARDING and g.v_n == n and g.v_suite_n == 4 and g.mix_all.count(Suites.GUEST) == 4 and g.mix_all.size() == n and not g.pax_mix.has(Suites.GUEST) and g.pax_mix.size() == n - 4
	var plain_fares := 0.0
	for tid in g.pax_mix:
		plain_fares += g.ticket_price * float(PaxTypes.get_type(tid)["fare"])
	fare_ok = fare_ok and Suites.fare_mult() >= 2.0 and is_equal_approx(g.ticket_price, quote) and is_equal_approx(g.v_suite_fares, 4 * Suites.fare_mult() * g.ticket_price) \
		and is_equal_approx(g.v_tickets, plain_fares + g.v_suite_fares) and is_equal_approx(g.money, purse + g.v_tickets)
	for i in n:
		g.spawn_passenger()
	var swells: Array = g.pax.filter(func(p): return Suites.is_guest(p.type))
	var own_ok: bool = swells.size() == 4 and g.pax.size() == n and Suites.is_guest(g.pax[0].type) and Suites.is_guest(g.pax[3].type) and not Suites.is_guest(g.pax[4].type) \
		and swells.all(func(p): return p.cabin != null and p.cabin.type == "suite" and p.cabin.residents.has(p)) and s1.residents.size() == 2 and s2.residents.size() == 2 \
		and g.pax.all(func(p): return Suites.is_guest(p.type) or (p.cabin != null and p.cabin.type == "cabins"))
	var back0: float = g.v_refunds
	swells[0].happy = 10.0
	g.leave_ship(swells[0])      # furious: an ordinary passenger gets half back; a Suite guest, the lot
	fare_ok = fare_ok and is_equal_approx(g.v_refunds - back0, Suites.fare(g.ticket_price) * Suites.REFUND) and Suites.REFUND > 0.5 and g.v_suite_cross == 1
	g.to_spawn = 0
	g.pax.clear()
	g.phase = g.PH_SEA

	# ---- spending: double at the till, and the private car ashore
	var pool = first_room("pool")
	var reg = test_pax()
	var sw = swell_pax(s1)
	var spend0: float = g.v_spend
	g.v_suite_spend = 0.0
	test_visit(reg, pool, "fun")
	var paid_r: float = g.v_spend - spend0
	test_visit(sw, pool, "fun")
	var paid_s: float = g.v_spend - spend0 - paid_r
	var spend_ok: bool = paid_r > 0.0 and Suites.spend_mult() >= 2.0 and is_equal_approx(paid_s, paid_r * Suites.spend_mult()) and is_equal_approx(g.v_suite_spend, paid_s) and is_equal_approx(pool.income, paid_r + paid_s)
	var trip_ok := false
	var port_i := -1
	for i in g.schedule.size():
		if port_i < 0 and str(g.schedule[i]["type"]) == "port":
			port_i = i
	if port_i >= 0:
		g.day = port_i      # the Tour Desk is selling tomorrow's port
		g.port_today = {}
		var target: Dictionary = g.tour_target()
		if not target.is_empty() and g.exc.offer(str(target["port"])).is_empty():
			g.exc.auto_plan(g.stops)
		for attempt in 80:
			if target.is_empty():
				break
			sw.tour = {"day": int(target["day"]), "ashore": true, "want": true, "booked": {}}
			var exc0: float = g.v_exc
			var brochure0: float = g.exc.total_margin()
			if g.book_excursion(sw):
				var b: Dictionary = sw.tour["booked"]
				var listed := 0.0
				for ex in g.exc.offer(str(target["port"])):
					if str(ex["name"]) == str(b["name"]):
						listed = float(ex["price"])
				trip_ok = listed > 0.0 and is_equal_approx(float(b["price"]), listed * Suites.TRIP_MULT) and is_equal_approx(g.v_exc - exc0, float(b["price"]) - float(b["cost"])) and is_equal_approx(g.exc.total_margin() - brochure0, g.v_exc - exc0)
				g.refund_trip(sw)      # and all of it comes back if they miss the car
				trip_ok = trip_ok and is_equal_approx(g.v_exc, exc0) and is_equal_approx(g.exc.total_margin(), brochure0)      # the report's row and its sentence
				break
	spend_ok = spend_ok and trip_ok

	# ---- fussier: a room an ordinary passenger shrugs at, and a queue they would have sat out
	g.complaints.clear()
	var grubby: float = g.FILTHY * 0.75
	pool.dirt = grubby
	test_visit(test_pax(), pool, "fun")
	var shrugged: bool = g.complaints.is_empty()
	pool.dirt = grubby
	var sw2 = swell_pax(s1)
	test_visit(sw2, pool, "fun")
	var fuss_ok: bool = shrugged and int(g.complaints.get("Disgusting state of the Pool", 0)) == 1 and float(sw2.T["dirt_tolerance"]) < 0.75 and grubby > g.FILTHY * float(sw2.T["dirt_tolerance"])
	pool.dirt = 0.0
	var waiting: Array = [test_pax(pool.entry), test_pax(pool.entry), swell_pax(s1, pool.entry)]
	for q in waiting:
		q.room = pool
		q.need = "fun"
		q.state = g.ST_QUEUE
		q.wait = g.PATIENCE * 0.8      # long enough for one of them
		pool.queue.append(q)
	var gave0: int = pool.giveups
	g.step_queue(waiting[1], 0.05)
	g.step_queue(waiting[2], 0.05)
	fuss_ok = fuss_ok and pool.queue.has(waiting[1]) and not pool.queue.has(waiting[2]) and pool.giveups == gave0 + 1 and waiting[2].state == g.ST_IDLE \
		and int(g.complaints.get("Queue for the Pool!", 0)) == 1 and float(waiting[2].T["patience"]) < 0.8
	pool.queue.clear()

	# ---- singing in the corridor: the same verse costs a Suite guest far more
	g.pax.clear()
	var singer = test_pax(Vector2i(12, 9))
	singer.rowdy = true
	var near_r = test_pax(Vector2i(13, 9))
	var near_s = swell_pax(s1, Vector2i(11, 9))
	for p in [singer, near_r, near_s]:
		g.pax.append(p)
	g.rowdy_verse(singer)
	var lost_r: float = 70.0 - near_r.happy
	var lost_s: float = 70.0 - near_s.happy
	var sing_ok: bool = is_equal_approx(lost_r, Order.HIT) and is_equal_approx(lost_s, Order.HIT * Suites.ROWDY_MULT * float(near_s.T["fuss"])) and lost_s > lost_r * 2.0
	g.pax.clear()
	g.complaints.clear()

	# ---- the ship's name: the same moods at the gangway, with and without a Suite ticket in their pockets
	var keep_money: float = g.money
	var crowd: Array = [60, 60, 60, 60, 60, 60, 60, 60, 60, 60]
	var up: float = gangway([90, 90] + crowd, 2, s1) - gangway([90, 90] + crowd, 0, s1)
	var happy_line: bool = g.last_report.contains("Suites:") == false      # the second of those had no Suite guests: no line
	gangway([90, 90] + crowd, 2, s1)
	happy_line = happy_line and g.last_report.contains("Suites: 2 guests, 2 went home happy. Word gets round: reputation +2.") and g.career.t_swells == 4
	var down: float = gangway([40, 40] + crowd, 2, s1) - gangway([40, 40] + crowd, 0, s1)
	var middling: float = gangway([60, 60] + crowd, 2, s1) - gangway([60, 60] + crowd, 0, s1)
	var mob: Array = []
	for i in 12:
		mob.append(40)
	var capped: float = gangway(mob, 12, s1) - gangway(mob, 0, s1)
	var rep_ok: bool = is_equal_approx(up, 2.0 * Suites.REP_UP) and is_equal_approx(down, -2.0 * Suites.REP_DOWN) and is_zero_approx(middling) and is_equal_approx(capped, -Suites.REP_CAP) \
		and Suites.REP_DOWN > Suites.REP_UP and happy_line and Suites.verdict(Suites.HAPPY_AT) == 1 and Suites.verdict(Suites.HAPPY_AT - 0.1) == 0 and Suites.verdict(Suites.CROSS_BELOW) == 0 and Suites.verdict(Suites.CROSS_BELOW - 0.1) == -1
	# One cross Suite guest among forty costs the ship's name more than their own mood does on the ratings sheet.
	rep_ok = rep_ok and Suites.REP_DOWN > 0.6 * (60.0 - 40.0) / 40.0 and Suites.REP_UP > 0.6 * (90.0 - 60.0) / 40.0
	g.money = keep_money
	g.phase = g.PH_SEA
	g.pax.clear()

	# ---- the awkward corners
	var edge: Dictionary = suite_edges(s1, s2)
	var edges_ok: bool = edge.values().all(func(v): return v)

	# ---- they rest in their own Suite and nowhere else
	var h = swell_pax(s1, Vector2i(12, 9))
	g.pax.append(h)
	h.needs["rest"] = 10.0
	g.seek(h, "rest")
	var rest_ok: bool = h.state == g.ST_WALK and h.goal == "cabin" and h.room == s1 and g.pick_room(h, "rest") == null
	var other = swell_pax(s2, Vector2i(12, 9))
	other.needs["rest"] = 10.0
	g.seek(other, "rest")
	rest_ok = rest_ok and other.room == s2
	var lodger = test_pax(Vector2i(12, 9))
	lodger.needs["rest"] = 10.0
	g.seek(lodger, "rest")
	rest_ok = rest_ok and lodger.room != null and lodger.room.type == "cabins"
	test_visit(other, s2, "rest")
	rest_ok = rest_ok and float(other.needs["rest"]) == 100.0 and is_equal_approx(s2.dirt, float(g.DIRT["suite"]) * float(other.T["mess"]) * g.refit.value("dirt_mult"))

	# ---- a sold Suite stays; and if it goes all the same, its guests cope as cabin passengers do: they complain, and carry on
	var cash0: float = g.money
	g.demolish(s1)
	var bull_ok: bool = not s1.dead and g.rooms.has(s1) and g.lbl_tannoy.text.contains(Suites.SOLD) and g.money == cash0 and h.state == g.ST_WALK and h.room == s1
	g.phase = g.PH_PORT      # the only time a Suite can go
	g.demolish(s1)
	g.phase = g.PH_SEA
	bull_ok = bull_ok and s1.dead and not g.rooms.has(s1) and is_equal_approx(g.money, cash0 + float(g.DEFS["suite"]["cost"]) * 0.5) and g.suite_beds() == Suites.BEDS
	var slummed := false
	for i in 600:      # half a minute with nowhere to lie down
		g.rebuild_occ()
		g.step_pax(h, 0.05)
		if h.room != null and not h.room.dead and g.BERTHS.has(h.room.type):
			slummed = true      # somebody else's bed
	bull_ok = bull_ok and not slummed and int(g.complaints.get(Suites.COMPLAINT, 0)) >= 1 and int(g.complaints.get("Can't get to my cabin!", 0)) == 0 and h.state != g.ST_GONE and h.cabin == s1 and h.happy < 70.0
	g.pax.clear()
	g.complaints.clear()

	# ---- the save file: a Suite is a room like any other, and a save from before there were any still loads
	g.phase = g.PH_PORT
	for r in g.rooms:
		r.residents.clear()
		r.inside.clear()
		r.queue.clear()
	var cell: Vector2i = s2.rect.position
	var rooms_n: int = g.rooms.size()
	var beds: int = g.total_beds()
	var data: Dictionary = g.save_data()
	var save_ok: bool = SaveGame.write(96, data)
	g.demolish(s2)
	save_ok = save_ok and g.count_rooms("suite") == 0 and g.load_game(96)
	var back = first_room("suite")
	save_ok = save_ok and g.count_rooms("suite") == 1 and back != null and back.rect.position == cell and back.door == 0 and g.rooms.size() == rooms_n and g.total_beds() == beds and g.suite_beds() == Suites.BEDS and g.career.t_swells == 4
	var old: Dictionary = data.duplicate(true)
	old["rooms"] = (old["rooms"] as Array).filter(func(it): return str(it["type"]) != "suite")
	(old["career"] as Dictionary).erase("t_swells")
	for it in old["crew"]:
		(it as Dictionary).erase("put_off")
	var old_ok: bool = SaveGame.write(96, old) and g.load_game(96) and g.count_rooms("suite") == 0 and g.rooms.size() == rooms_n - 1 and g.total_beds() == beds - Suites.BEDS and g.suite_bookings() == 0 and g.career.t_swells == 0 \
		and not g.crew.any(func(c): return c.put_off)
	SaveGame.remove(96)

	var words_ok: bool = Suites.report_line(4, 3, 0, 2.4) == "Suites: 4 guests, 3 went home happy. Word gets round: reputation +2." and Suites.report_line(2, 0, 0, 0.0) == "Suites: 2 guests, 0 went home happy." \
		and Suites.report_line(1, 0, 1, -2.0) == "Suites: 1 guest, 0 went home happy, 1 went home cross. Word gets round: reputation -2." \
		and Suites.booking_text(4, 80.0) == "Sold out" and Suites.booking_text(4, 30.0).begins_with("None sold") and Suites.booking_text(4, 60.0).begins_with("3 of 4 beds sold") and Suites.mult_text() == "2.5"
	g.refit.set_level("lifeboats", was_boats)
	g.apply_refit()
	g.reputation = was_rep
	g.demand = was_demand
	g.sick_on = was_sick
	g.rowdy_on = was_rowdy
	g.wear_on = was_wear
	g.voyage = was_voyage
	g.phase = was_phase
	g.autotest = was_auto
	print("SUITE TEST: ", "PASS" if none_ok and book_ok and boats_ok and fc_ok and fare_ok and own_ok and spend_ok and fuss_ok and sing_ok and rep_ok and rest_ok and bull_ok and save_ok and old_ok and words_ok and edges_ok else "FAIL",
		"  no suite ", none_ok, ", bookings ", book_ok, " (", sold[20], " at 20%, ", sold[60], " at 60%, ", sold[80], " at 80%), lifeboats ", boats_ok, " (", seats, " seats), forecast ", fc_ok, ", fare ", fare_ok, " (x", Suites.mult_text(),
		"), boards first into own suite ", own_ok, ", double spend ", spend_ok, " ($", snappedf(paid_r, 0.01), " and $", snappedf(paid_s, 0.01), ", trip ", trip_ok, "), fussier ", fuss_ok, ", singing ", sing_ok, " (mood -", snappedf(lost_r, 0.1), " and -", snappedf(lost_s, 0.1),
		"), reputation ", rep_ok, " (", "%+.1f" % up, " and ", "%+.1f" % down, ", capped ", "%+.1f" % capped, "), rests in own suite ", rest_ok, ", bulldozed ", bull_ok, ", saved ", save_ok, ", old save ", old_ok, ", words ", words_ok, ", edges ", edges_ok, " ", edge)


func specialist_self_test() -> void:
	# What the two specialists are paid, what each brings besides, and what becomes of
	# an engineer and a Master-at-Arms hired when they cost more.
	var was_wear: bool = g.wear_on
	for c in g.crew.duplicate():
		if c.role == "engineer" or c.role == "officer":
			g.dismiss(c)
	g.phase = g.PH_PORT
	# ---- the engines in tune
	g.wear_on = true
	var plain: float = g.FUEL_PER_BED * g.refit.value("fuel_mult")
	var fc_none: Dictionary = g.forecast()
	var none_ok: bool = is_equal_approx(g.fuel_per_bed(), plain)
	g.hire("engineer")
	var e = g.crew[-1]
	var fc_one: Dictionary = g.forecast()
	var one: float = g.fuel_per_bed()
	g.hire("engineer")
	var two: float = g.fuel_per_bed()
	g.dismiss(g.crew[-1])
	g.wear_on = false
	var off: float = g.fuel_per_bed()
	g.wear_on = true
	var days: float = Ports.plan_days(g.stops).size()
	var fuel_ok: bool = none_ok and is_equal_approx(one, plain * Engineering.TUNED) and is_equal_approx(two, one) and is_equal_approx(off, plain) and Engineering.TUNED == 0.80 \
		and Engineering.fuel_mult(0) == 1.0 and Engineering.fuel_mult(3) == Engineering.TUNED \
		and absf((float(fc_none["costs"]) - float(fc_one["costs"])) - (plain * (1.0 - Engineering.TUNED) * g.total_beds() * days - e.wage * (days + 0.9))) < 0.5
	# ---- what they are paid
	g.hire("officer")
	var o = g.crew[-1]
	var pay_ok: bool = e.wage == 60.0 and o.wage == 55.0 and float(g.WAGE["engineer"]) == 60.0 and float(g.WAGE["officer"]) == 55.0 and Roster.raise_for(60.0) == 6.0 and Roster.raise_for(55.0) == 6.0 \
		and float(g.WAGE["steward"]) == 60.0 and float(g.WAGE["cleaner"]) == 45.0
	# ---- order restored: everybody the singer had annoyed cheers up, once
	g.pax.clear()
	var z = test_pax()
	z.rowdy = true
	var near = test_pax(g.GANGWAY + Vector2i(2, 0))
	var far = test_pax(g.GANGWAY + Vector2i(12, 0))
	var deaf = test_pax(g.GANGWAY + Vector2i(2, 0))
	var topped = test_pax(g.GANGWAY + Vector2i(2, 0))
	for q in [z, near, far, deaf, topped]:
		q.happy = 50.0
		q.thought_t = 0.0
		g.pax.append(q)
	topped.happy = 98.0
	for q in [near, far, topped]:
		q.rowdy_by[z.get_instance_id()] = 9.0      # two verses' worth
	var cheered: int = Order.relief(z, g.pax, g.TILE)
	var again: int = Order.relief(z, g.pax, g.TILE)
	var relief_ok: bool = cheered == 3 and again == 0 and near.happy == 54.5 and far.happy == 54.5 and deaf.happy == 50.0 and z.happy == 50.0 and topped.happy == 100.0 \
		and near.thought == Order.ABOUT_TIME and far.thought != Order.ABOUT_TIME and deaf.thought != Order.ABOUT_TIME and near.rowdy_by.size() == 1 and Order.RELIEF == 0.5
	# And through the game: one verse costs a neighbour the going rate, and the arrest hands half of it back.
	g.pax.clear()
	var was_rowdy: bool = g.rowdy_on
	g.rowdy_on = true
	z.pos = g.centre(g.GANGWAY + Vector2i(3, 0))
	near.pos = g.centre(g.GANGWAY + Vector2i(4, 0))
	near.happy = 70.0
	near.rowdy_by.clear()
	g.pax.append(z)
	g.pax.append(near)
	g.rowdy_verse(z)
	var cost: float = 70.0 - near.happy
	g.take_in_hand(o, z)
	relief_ok = relief_ok and cost >= Order.HIT and is_equal_approx(near.happy, 70.0 - cost * (1.0 - Order.RELIEF)) and near.happy < 70.0
	z.escort = null
	g.crew_release(o)
	g.rowdy_on = was_rowdy
	g.pax.clear()
	# ---- a save from when they cost $70 and $65: back on today's wage, keeping every rise they had been paid
	e.trips = 7
	e.wage = 77.0      # one rise paid at the old rate
	e.ask = 7.0        # and another asked for
	o.wage = 65.0
	var names := [e.name, o.name]
	var stew = null
	for c in g.crew:
		if c.role == "steward" and stew == null:
			stew = c
	var stew_was: float = stew.wage
	var new_save: Dictionary = g.save_data()
	var old_save: Dictionary = g.save_data()
	old_save.erase("pay")
	var ok: bool = new_save.get("pay") == 2 and SaveGame.write(96, old_save) and g.load_game(96)
	var back := {}
	for c in g.crew:
		back[c.name] = c
	var old_ok: bool = ok and back.has(names[0]) and back.has(names[1]) and back[names[0]].wage == 66.0 and back[names[0]].ask == 6.0 and back[names[0]].trips == 7 and back[names[1]].wage == 55.0 and back[names[1]].ask == 0.0 \
		and back[stew.name].wage == stew_was
	# A crew list written out by hand as the old game wrote it: every rung of the old ladder, somebody asking, somebody put off,
	# and two who were never specialists. Loaded, saved as today's game saves it and loaded again, then the old file once more:
	# the wages come down once, and only once.
	var hand: Dictionary = g.save_data()
	hand.erase("pay")
	hand["crew"] = [
		{"name": "Engineer Nought", "job": "engineer", "trips": 1, "wage": 70.0, "ask": 0.0},
		{"name": "Engineer One", "job": "engineer", "trips": 3, "wage": 77.0, "ask": 0.0},
		{"name": "Engineer Two", "job": "engineer", "trips": 6, "wage": 84.0, "ask": 7.0, "waited": 1},
		{"name": "Engineer Three", "job": "engineer", "trips": 9, "wage": 91.0, "ask": 0.0},
		{"name": "Officer Nought", "job": "officer", "trips": 2, "wage": 65.0, "ask": 0.0},
		{"name": "Officer One", "job": "officer", "trips": 4, "wage": 72.0, "ask": 7.0, "waited": 1, "put_off": true},
		{"name": "Officer Three", "job": "officer", "trips": 9, "wage": 86.0, "ask": 0.0},
		{"name": "Steward One", "job": "steward", "trips": 3, "wage": 66.0, "ask": 6.0},
		{"name": "Cleaner One", "job": "cleaner", "trips": 3, "wage": 50.0, "ask": 0.0}]
	var want := {"Engineer Nought": [60.0, 0.0], "Engineer One": [66.0, 0.0], "Engineer Two": [72.0, 6.0], "Engineer Three": [78.0, 0.0],
		"Officer Nought": [55.0, 0.0], "Officer One": [61.0, 6.0], "Officer Three": [73.0, 0.0], "Steward One": [66.0, 6.0], "Cleaner One": [50.0, 0.0]}
	var hand_ok: bool = Roster.raise_for(70.0) == 7.0 and Roster.raise_for(65.0) == 7.0      # what a rise was worth then
	var sheets := []
	for pass_no in 3:
		# 0: the old file. 1: what the game saves after loading it (stamped "pay"). 2: the old file again.
		var file: Dictionary = hand if pass_no != 1 else g.save_data()
		hand_ok = hand_ok and (file.has("pay") == (pass_no == 1)) and SaveGame.write(96, file) and g.load_game(96) and g.crew.size() == want.size()
		var sheet := {}
		for c in g.crew:
			sheet[c.name] = [c.wage, c.ask]
			hand_ok = hand_ok and want.has(c.name) and c.wage == float(want[c.name][0]) and c.ask == float(want[c.name][1])
			if c.name == "Engineer Two" or c.name == "Officer One":
				hand_ok = hand_ok and c.waited == 1 and c.put_off == (c.name == "Officer One")
		sheets.append(sheet)
	hand_ok = hand_ok and sheets[0] == sheets[1] and sheets[1] == sheets[2] and is_equal_approx(g.wage_bill(), 581.0)
	old_ok = old_ok and hand_ok
	ok = SaveGame.write(96, new_save) and g.load_game(96)
	back = {}
	for c in g.crew:
		back[c.name] = c
	var new_ok: bool = ok and back[names[0]].wage == 77.0 and back[names[0]].ask == 7.0 and back[names[1]].wage == 65.0      # saved since the change: left exactly as it was
	SaveGame.remove(96)
	var sums_ok: bool = Roster.rebase("engineer", 70.0, 0.0, g.WAGE) == {"wage": 60.0, "ask": 0.0} and Roster.rebase("engineer", 91.0, 7.0, g.WAGE) == {"wage": 78.0, "ask": 6.0} \
		and Roster.rebase("officer", 71.5, 6.5, g.WAGE) == {"wage": 61.0, "ask": 6.0} and Roster.rebase("steward", 66.0, 6.0, g.WAGE) == {"wage": 66.0, "ask": 6.0} and Roster.rebase("engineer", 500.0, 0.0, g.WAGE)["wage"] == 78.0
	for c in g.crew.duplicate():
		if c.role == "engineer" or c.role == "officer":
			g.dismiss(c)
	g.wear_on = was_wear
	print("SPECIALIST TEST: ", "PASS" if fuel_ok and pay_ok and relief_ok and old_ok and new_ok and sums_ok else "FAIL", "  tuned engines ", fuel_ok, " ($", snappedf(plain, 0.01), " a bed, $", snappedf(one, 0.01), " with an engineer), wages ", pay_ok,
		", relief ", relief_ok, " (", cheered, " cheered, a verse costs ", snappedf(cost, 0.1), " and ", snappedf(cost * Order.RELIEF, 0.1), " comes back), old save ", old_ok, " (engineer $77 asking $7 -> $66 asking $6, officer $65 -> $55; nine by hand, loaded three times ", hand_ok, "), new save ", new_ok, ", sums ", sums_ok)


func weather_self_test() -> void:
	# The weather from end to end: nothing at all when it is off, the forecast, the long
	# way round and its bill, a storm day (queasy passengers, the Pool shut, the rooms
	# shaken), what helps, the words, and through a save old and new.
	var w = g.weather
	var was := [w.on, w.force, w.captain, g.wear_on, g.voyage, g.refit.level("stabilisers"), g.autotest]
	var bis: float = Weather.BISCUITS if g.count_rooms("sickbay") > 0 else 1.0
	g.pax.clear()
	g.complaints.clear()
	g.closed_until.erase("pool")
	g.phase = g.PH_PORT
	g.voyage = 3
	g.refit.set_level("stabilisers", 0)
	w.force = -1
	w.captain = ""
	w.roll = 0.99
	w.prev = Weather.CALM
	w.go_round = false
	# ---- switched off: no forecast, no bill, no green faces
	w.on = false
	var fc_off: Dictionary = g.forecast()
	for i in 40:
		g.pax.append(test_pax())
	w.sail(g)
	g.phase = g.PH_SEA
	g.port_today = {}
	w.day_begins(g)
	var off_ok: bool = w.outlook(g) == Weather.CALM and w.cost_ahead(g) == 0.0 and w.loo_load(g) == 1.0 and not w.posted(g) and w.today == Weather.CALM and w.v_rough == 0 \
		and not g.pax.any(func(p): return p.queasy) and w.joy("pool") == 1.0 and w.report_line() == "" and w.status(g) == "" and float(fc_off["weather"]) == 0.0 and g.room_open(first_room("pool"))
	var a = Weather.new()
	var b = Weather.new()
	var c = Weather.new()
	a.setup(PackedStringArray(["--weather", "--seed=7"]), true)
	b.setup(PackedStringArray(["--seed=7", "--weather=round"]), true)
	c.setup(PackedStringArray(["--seed=7"]), true)
	off_ok = off_ok and a.on and b.on and not c.on and a.roll == b.roll and a.captain == "" and b.captain == "round" and Weather.new().on
	g.phase = g.PH_PORT
	g.pax.clear()
	# ---- the forecast: half the weeks calm, about a third choppy, the rest a storm; never two storms running; kinder waters; a calm maiden voyage
	w.on = true
	var tally := [0, 0, 0]
	for i in 1000:
		tally[Weather.state_for(i / 1000.0, Weather.CALM)] += 1
	var fore_ok: bool = tally == [500, 320, 180] and Weather.state_for(0.99, Weather.STORM) == Weather.CHOPPY and Weather.state_for(0.6, Weather.STORM) == Weather.CHOPPY \
		and Weather.roughness(["flipflop_cay"]) == 0.0 and Weather.roughness(["flipflop_cay", "crumblios"]) == 0.05 and Weather.roughness(["nippy_haven", "flipflop_cay"]) == 0.14 and Weather.roughness([]) == 0.0 \
		and w.outlook(g) == Weather.STORM and w.posted(g) and w.forecast_text(g).begins_with("Storm: the Pool shut, %d%% queasy" % roundi(35.0 * bis))
	w.prev = Weather.STORM
	fore_ok = fore_ok and w.outlook(g) == Weather.CHOPPY
	w.prev = Weather.CALM
	g.voyage = 0
	fore_ok = fore_ok and w.outlook(g) == Weather.CALM and not w.posted(g)
	g.voyage = 3
	for i in 60:      # home from a storm sixty times: the next forecast is never another
		w.outlook_was = Weather.STORM
		w.go_round = true
		w.home(g)
		fore_ok = fore_ok and w.outlook(g) < Weather.STORM and w.prev == Weather.STORM and not w.go_round and w.roll >= 0.0 and w.roll < 1.0
	w.roll = 0.99
	w.prev = Weather.CALM
	# ---- the long way round: one step calmer, for fuel by the sea day and the bed, and the forecast owns up to both
	var sea: int = Weather.sea_days(g.stops)
	var days: float = Ports.plan_days(g.stops).size()
	var bill: float = roundf(sea * (Weather.ROUND_DAY + Weather.ROUND_BED * g.total_beds()))      # $30 a sea day and $2.25 a bed: $240 for 40 beds and two days at sea
	var fc_storm: Dictionary = g.forecast()
	var load_storm: float = w.loo_load(g)
	var text_storm: String = w.button_text(g)
	w.toggle(g)
	var fc_round: Dictionary = g.forecast()
	var round_ok: bool = sea >= 1 and is_equal_approx(2.0 * (Weather.ROUND_DAY + Weather.ROUND_BED * 40.0), 240.0) and w.go_round and w.ahead(g) == Weather.CHOPPY and is_equal_approx(w.round_cost(g), bill) and is_equal_approx(float(fc_round["weather"]), bill) and float(fc_storm["weather"]) == 0.0 \
		and is_equal_approx(float(fc_round["costs"]) - float(fc_storm["costs"]), bill) and text_storm == "Go round it: $%d of fuel" % int(bill) and w.button_text(g) == "Sail straight through after all" \
		and is_equal_approx(load_storm, 1.0 + 0.35 * bis * (Weather.LOO - 1.0) * sea / days) and is_equal_approx(w.loo_load(g), 1.0 + 0.12 * bis * (Weather.LOO - 1.0) * sea / days) \
		and float(fc_storm["refunds"]) >= float(fc_off["refunds"]) and float(fc_storm["net"]) <= float(fc_off["net"]) and w.forecast_text(g).begins_with("Going round the storm: a chop instead") and w.advice(g) != ""
	w.toggle(g)
	round_ok = round_ok and not w.go_round and w.ahead(g) == Weather.STORM
	# The weather glass in the top bar says what is coming, and a click on it opens the forecast like the forecast's own button.
	var glass = g.hud["glass"]
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	g.menu.show_forecast = false
	glass._gui_input(press)
	var glass_ok: bool = g.menu.show_forecast and w.glass_tip(g).contains("storm") and w.glass_tip(g).ends_with("Click for the forecast.")
	glass._gui_input(press)
	round_ok = round_ok and glass_ok and not g.menu.show_forecast
	# The forecast panel has a Weather row and one button: the long way round, and back again.
	g.tool = ""
	g.selected = null
	g.sel_pax = null
	g.sel_crew = null
	g.menu.show_forecast = true
	g.details.refresh()
	var row_storm: Array = g.details.items.filter(func(it): return it.get("k") == "row" and it.get("l") == "Weather")
	var panel_ok: bool = g.details.mode == "forecast" and g.details.act == "course" and g.details.btn_act.title == text_storm and row_storm.size() == 1 and str(row_storm[0]["v"]).begins_with("Storm: the Pool shut") \
		and not g.details.items.any(func(it): return it.get("l") == "Going round")
	g.details.do_act()
	g.details.refresh()
	panel_ok = panel_ok and w.go_round and g.details.btn_act.title == "Sail straight through after all" and g.details.items.any(func(it): return it.get("l") == "Going round" and str(it.get("v")).begins_with("$%d of fuel" % int(bill))) \
		and g.details.items.any(func(it): return it.get("l") == "Weather" and str(it.get("v")).begins_with("Going round the storm"))
	g.details.do_act()
	g.details.refresh()
	panel_ok = panel_ok and not w.go_round and g.details.btn_act.title == text_storm
	g.menu.show_forecast = false
	g.details.refresh()
	round_ok = round_ok and panel_ok
	g.autotest = false      # the warning at the gangway is for a captain, not a test run
	var word: String = w.board_word(g)
	var word2: String = w.board_word(g, true)
	round_ok = round_ok and word.contains("$%d" % int(bill)) and word2 == word and w.board_word(g) == ""
	# With another warning to give: the storm goes ahead of it in a few words if the banner has room, keeps for the
	# next press if it has not, and is only marked as said when it has been.
	w.warned = false
	var other: Array = ["The Toilets will not see out another cruise."]
	var with_room: Array = w.board_warns(g, other, func(_t): return true)
	var room_ok: bool = with_room.size() == 2 and with_room[0] == Weather.BOARD_ALSO and with_room[1] == other[0] and w.warned
	w.warned = false
	var no_room: Array = w.board_warns(g, other, func(_t): return false)
	room_ok = room_ok and no_room == other and not w.warned
	var alone: Array = w.board_warns(g, [], func(_t): return false)
	room_ok = room_ok and alone.size() == 1 and alone[0] == word and w.warned and w.board_warns(g, other, func(_t): return true) == other
	round_ok = round_ok and room_ok
	g.autotest = true
	w.captain = "round"      # the test captain who goes round storms
	var purse: float = g.money
	w.sail(g)
	round_ok = round_ok and g.money == purse - bill and w.v_cost == bill and w.sailing == Weather.CHOPPY and w.outlook_was == Weather.STORM and w.go_round
	g.money = purse
	w.captain = ""           # and the one who sails through everything
	w.sail(g)
	round_ok = round_ok and g.money == purse and w.v_cost == 0.0 and w.sailing == Weather.STORM and not w.go_round
	# ---- a storm day at sea
	g.wear_on = true
	g.phase = g.PH_SEA
	g.port_today = {}
	var pool = first_room("pool")
	var bar = first_room("bar")
	pool.wear = Engineering.BROKEN - 3.0
	bar.wear = 10.0
	for i in 200:
		g.pax.append(test_pax())
	var swimmer = g.pax[0]
	swimmer.room = pool
	swimmer.need = "fun"
	swimmer.state = g.ST_QUEUE
	pool.queue.append(swimmer)
	var towel = g.pax[1]      # on the way to the Pool
	towel.room = pool
	towel.need = "fun"
	towel.state = g.ST_WALK
	var drinker = g.pax[2]    # and one on the way to the Bar, who carries on
	drinker.room = bar
	drinker.need = "fun"
	drinker.state = g.ST_WALK
	g.autotest = false      # (keeps the ROUGH: line out of the test output)
	w.day_begins(g)
	var turned_ok: bool = towel.state == g.ST_IDLE and towel.room == null and drinker.state == g.ST_WALK and drinker.room == bar
	drinker.state = g.ST_IDLE
	drinker.room = null
	var green: int = g.pax.filter(func(p): return p.queasy).size()
	var want: float = 200.0 * 0.35 * bis
	var storm_ok: bool = w.today == Weather.STORM and green == w.v_queasy and absf(green - want) <= 35.0 and w.v_rough == 1 and w.v_shut == 1 and not g.room_open(pool) and is_equal_approx(float(g.closed_until["pool"]), g.DAY_LEN) \
		and pool.queue.is_empty() and swimmer.state == g.ST_IDLE and pool.wear == Engineering.BROKEN - 1.0 and not Engineering.broken(pool) and bar.wear == 10.0 + 6.0 and w.joy("pool") == 0.0 and w.joy("bar") == 1.0 \
		and g.lbl_tannoy.text.contains("Pool") and w.status(g) == ", storm" and g.pax.any(func(p): return p.thought == Weather.THOUGHT) and turned_ok
	# A queasy passenger: the Toilets twice as often, less appetite, and the mood goes with it. The rowdy and the ill have troubles of their own.
	var q = test_pax()
	var r = test_pax()
	for p in [q, r]:
		p.queasy = true
		p.needs["loo"] = 100.0
		p.needs["food"] = 50.0
	r.rowdy = true
	w.pax_tick(g, q, 10.0)
	w.pax_tick(g, r, 10.0)
	var dec: Dictionary = q.T["decay"]
	var tick_ok: bool = absf((100.0 - float(q.needs["loo"])) - float(g.DECAY["loo"]) * float(dec["loo"]) * 1.0 * 10.0) < 0.001 and absf((float(q.needs["food"]) - 50.0) - float(g.DECAY["food"]) * float(dec["food"]) * 0.6 * 10.0) < 0.001 \
		and absf(q.happy - (70.0 - 0.04 * 10.0)) < 0.001 and float(r.needs["loo"]) == 100.0 and r.happy == 70.0
	var q2 = test_pax()
	var s2 = test_pax()
	q2.queasy = true
	g.step_pax(q2, 0.05)      # and through the game's own step
	g.step_pax(s2, 0.05)
	tick_ok = tick_ok and float(q2.needs["loo"]) < float(s2.needs["loo"]) and q2.happy < s2.happy
	# A chop: one in five, the Pool open and half the fun, a gentler shake.
	g.closed_until.erase("pool")
	w.sailing = Weather.CHOPPY
	bar.wear = 10.0
	w.day_begins(g)
	var green2: int = g.pax.filter(func(p): return p.queasy).size()
	var chop_ok: bool = w.today == Weather.CHOPPY and absf(green2 - 200.0 * 0.12 * bis) <= 20.0 and g.room_open(pool) and w.joy("pool") == 0.5 and bar.wear == 12.0 and w.v_shut == 1 and w.v_rough == 2
	# A day in port: the ship is tied up and nobody is queasy.
	g.port_today = Ports.get_port("flipflop_cay")
	w.day_begins(g)
	chop_ok = chop_ok and w.today == Weather.CALM and not g.pax.any(func(p): return p.queasy) and w.joy("pool") == 1.0 and w.v_rough == 2
	g.port_today = {}
	# ---- what helps: stabilisers, and a Sick Bay's ginger biscuits
	var shares := []
	for lv in 3:
		g.refit.set_level("stabilisers", lv)
		shares.append(w.queasy_share(g, Weather.STORM))
	g.refit.set_level("stabilisers", 0)
	var help_ok: bool = is_equal_approx(shares[0], 0.35 * bis) and is_equal_approx(shares[1], 0.21 * bis) and is_equal_approx(shares[2], 0.105 * bis) and is_equal_approx(w.queasy_share(g, Weather.CHOPPY), 0.12 * bis) and Weather.LOO == 2.0 \
		and w.queasy_share(g, Weather.CALM) == 0.0 and Weather.BISCUITS == 0.8 and Weather.refit_note().contains("40%") and Weather.refit_note().contains("70%")
	# ---- the words
	w.outlook_was = Weather.STORM
	w.sailing = Weather.STORM
	w.v_cost = 0.0
	w.v_rough = 2
	w.v_queasy = 19
	var line_through: String = w.report_line()
	w.v_cost = 220.0
	w.sailing = Weather.CHOPPY
	var line_round: String = w.report_line()
	w.outlook_was = Weather.CHOPPY
	w.sailing = Weather.CALM
	w.v_rough = 0
	var line_calm: String = w.report_line()
	var words_ok: bool = line_through == "Weather: sailed through a storm. 2 rough days, 19 queasy." and line_round == "Weather: went round a storm for $220 of fuel and met a chop instead. 2 rough days, 19 queasy." \
		and line_calm == "Weather: went round a chop for $220 of fuel." and Weather.MORNING[1].size() >= 3 and Weather.MORNING[2].size() >= 3 and Weather.POSTED.size() == 3 and Weather.tip() != "" \
		and w.summary().begins_with("WEATHER: forecast choppy, went round, met calm")
	w.outlook_was = Weather.CALM
	w.v_cost = 0.0
	words_ok = words_ok and w.report_line() == ""
	# ---- through a save, then the same ship as a save from before there was weather, then one with nonsense in it
	g.pax.clear()
	g.closed_until.erase("pool")
	pool.wear = 0.0
	bar.wear = 0.0
	g.phase = g.PH_PORT
	w.roll = 0.9
	w.prev = Weather.CHOPPY
	w.go_round = true
	var ok: bool = SaveGame.write(96, g.save_data())
	var old_save: Dictionary = g.save_data()
	old_save.erase("weather")
	var silly: Dictionary = g.save_data()
	silly["weather"] = {"roll": "lots", "prev": 99, "round": 7}
	w.roll = 0.1
	w.prev = Weather.CALM
	w.go_round = false
	ok = ok and g.load_game(96)
	var save_ok: bool = ok and is_equal_approx(w.roll, 0.9) and w.prev == Weather.CHOPPY and w.go_round and w.today == Weather.CALM
	ok = SaveGame.write(96, old_save) and g.load_game(96)
	var old_ok: bool = ok and w.prev == Weather.CALM and not w.go_round and w.roll >= 0.0 and w.roll < 1.0 and w.today == Weather.CALM and w.v_cost == 0.0
	ok = SaveGame.write(96, silly) and g.load_game(96)
	old_ok = old_ok and ok and w.prev == Weather.STORM and not w.go_round and w.roll >= 0.0 and w.roll < 1.0
	SaveGame.remove(96)
	var edges: Dictionary = weather_edges()
	var edges_ok: bool = not edges.values().has(false)
	w.on = was[0]
	w.force = was[1]
	w.captain = was[2]
	g.wear_on = was[3]
	g.voyage = was[4]
	g.refit.set_level("stabilisers", was[5])
	g.autotest = was[6]
	w.prev = Weather.CALM
	w.go_round = false
	print("WEATHER TEST: ", "PASS" if off_ok and fore_ok and round_ok and storm_ok and tick_ok and chop_ok and help_ok and words_ok and save_ok and old_ok and edges_ok else "FAIL", "  off-switch ", off_ok, ", forecast ", fore_ok, " (", tally[0] / 10, "/", tally[1] / 10, "/", tally[2] / 10,
		"% calm/choppy/storm), goes round ", round_ok, " ($", int(bill), " for ", sea, " sea days and ", g.total_beds(), " beds), storm day ", storm_ok, " (", green, " of 200 queasy, Pool shut), queasy ", tick_ok, ", chop ", chop_ok, " (", green2,
		" of 200), stabilisers ", help_ok, " (", roundi(shares[0] * 100.0), "/", roundi(shares[1] * 100.0), "/", roundi(shares[2] * 100.0), "%), words ", words_ok, ", saved ", save_ok, ", old save ", old_ok, ", edges ", edges_ok, " ", edges)


func weather_edges() -> Dictionary:
	# The corners of the weather: the maiden voyage as the game really sails it, a captain with no money,
	# rooms a whisker from breaking, a Pool that is out of order, bulldozed or was never built, passengers
	# with more than one thing wrong with them, the random storm, and saves made before and since.
	var w = g.weather
	var out := {}
	var purse: float = g.money
	g.pax.clear()
	g.closed_until.clear()
	g.wear_on = true
	g.autotest = false
	g.phase = g.PH_PORT
	g.port_today = {}
	w.on = true
	w.force = -1
	w.force_at = 0
	w.captain = ""
	w.prev = Weather.CALM
	w.under_way = false
	# ---- the maiden voyage is calm, in port and at the moment of sailing (when Board has already counted the cruise)
	w.roll = 0.99
	w.go_round = true
	g.voyage = 0
	var port_calm: bool = w.outlook(g) == Weather.CALM and not w.posted(g) and w.cost_ahead(g) == 0.0 and w.button_text(g) == ""
	g.voyage = 1      # what start_boarding() does before it asks the weather
	w.sail(g)
	out["maiden"] = port_calm and w.outlook_was == Weather.CALM and w.sailing == Weather.CALM and w.v_cost == 0.0 and not w.go_round and g.money == purse and w.outlook(g) == Weather.CALM
	w.home(g)
	w.roll = 0.99
	out["maiden"] = out["maiden"] and w.outlook(g) == Weather.STORM and w.posted(g)      # and cruise 2 can be anything
	w.sail(g)      # as cruise 1 again, to see the forced kind: --outlook=storm@3 is a storm on cruise 3 and calm otherwise
	w.home(g)
	w.force = Weather.STORM
	w.force_at = 3
	g.voyage = 1
	var at_two: int = w.outlook(g)
	g.voyage = 2
	var at_three: int = w.outlook(g)
	g.voyage = 3
	w.sail(g)
	out["one storm"] = at_two == Weather.CALM and at_three == Weather.STORM and w.outlook_was == Weather.STORM and w.outlook(g) == Weather.STORM
	w.home(g)
	out["one storm"] = out["one storm"] and w.outlook(g) == Weather.CALM
	w.force = -1
	w.force_at = 0
	# ---- every route there is has at least two days at sea, so the long way round is never free and never pointless
	var sea_ok: bool = Weather.sea_days([]) == 2
	for id in Ports.ids():
		sea_ok = sea_ok and Weather.sea_days([str(id)]) >= 2
	out["sea days"] = sea_ok
	# ---- no money: the long way round is fuel, and fuel goes on the account like the rest of the running costs
	g.voyage = 3
	w.roll = 0.99
	w.prev = Weather.CALM
	var bill: float = w.round_cost(g)
	g.money = 10.0
	w.toggle(g)
	var owed: float = float(g.forecast()["weather"])
	w.sail(g)
	out["broke"] = bill > 10.0 and owed == bill and w.go_round and w.sailing == Weather.CHOPPY and is_equal_approx(g.money, 10.0 - bill) and w.v_cost == bill
	g.money = purse
	# ---- lifeboats: the bill is by the bed, however few seats there are
	var boats: int = g.refit.level("lifeboats")
	g.refit.set_level("lifeboats", 0)
	g.apply_refit()
	out["few boats"] = w.round_cost(g) == bill
	g.refit.set_level("lifeboats", boats)
	g.apply_refit()
	# ---- a storm day: a broken Pool stays broken, and a room within a point of breaking is not mended by the shaking
	var pool = first_room("pool")
	var bar = first_room("bar")
	var loo = first_room("toilet")
	var pool_at := [pool.rect.position, pool.door]
	g.phase = g.PH_SEA
	w.go_round = false
	w.sailing = Weather.STORM
	w.outlook_was = Weather.STORM
	w.v_shut = 0
	pool.wear = Engineering.BROKEN
	bar.wear = Engineering.BROKEN - 0.5
	loo.wear = Engineering.BROKEN - 2.0
	for i in 40:
		g.pax.append(test_pax())
	w.day_begins(g)
	out["worn"] = pool.wear == Engineering.BROKEN and Engineering.broken(pool) and not g.room_open(pool) and bar.wear == Engineering.BROKEN - 0.5 and not Engineering.broken(bar) \
		and loo.wear == Engineering.BROKEN - 1.0 and w.v_shut == 1
	pool.wear = 0.0
	out["worn"] = out["worn"] and not g.room_open(pool)      # mended in a storm, and still shut: it is the weather now
	bar.wear = 0.0
	loo.wear = 0.0
	# ---- at sea the purser neither saves nor loads, storm or no storm
	out["no save"] = not g.save_game(96) and not g.load_game(96) and not SaveGame.exists(96) and w.today == Weather.STORM and w.sailing == Weather.STORM
	# ---- queasy and something else besides: the ill and the rowdy have troubles of their own, a Suite guest is as green as anybody
	var both = test_pax()
	var swell = swell_pax(first_room("cabins"))
	var plain = test_pax()
	for p in [both, swell, plain]:
		p.queasy = true
		p.needs["loo"] = 100.0
	both.ill = true
	both.rowdy = true
	for p in [both, swell, plain]:
		w.pax_tick(g, p, 10.0)
	out["combined"] = float(both.needs["loo"]) == 100.0 and both.happy == 70.0 and float(swell.needs["loo"]) < 100.0 and swell.happy < 70.0 and plain.happy == swell.happy
	var were := [g.sick_on, g.rowdy_on]
	g.sick_on = true
	g.rowdy_on = true
	var loo_was: float = float(both.needs["loo"])
	for i in 20:
		g.step_pax(both, 0.05)      # and the game's own step does not trip over all three at once: the lurgy's drain, not the sea's
	out["combined"] = out["combined"] and both.queasy and both.ill and both.happy < 70.0 and both.happy > 70.0 - 2.0 * (Sickbay.DRAIN + 1.2) and float(both.needs["loo"]) <= loo_was
	g.sick_on = were[0]
	g.rowdy_on = were[1]
	# ---- the random storm ("A Bit of Weather") keeps off a cruise the forecast has already spoken for
	var ctx: Dictionary = g.build_event_ctx()
	var skipped: bool = ctx["skip"] == ["storm"] and Events.event_weight(Events.get_event("storm"), ctx) == 0.0 and Events.event_weight(Events.get_event("tummy_bug"), ctx) > 0.0
	w.outlook_was = Weather.CALM
	ctx = g.build_event_ctx()
	out["event"] = skipped and ctx["skip"] == [] and Events.event_weight(Events.get_event("storm"), ctx) > 0.0
	w.outlook_was = Weather.STORM
	# ---- the Pool bulldozed in the middle of a storm, with somebody in it; then the next morning on a ship with no Pool
	g.closed_until.clear()
	var bather = g.pax[0]
	bather.room = pool
	bather.need = "fun"
	bather.state = g.ST_INSIDE
	pool.inside.append(bather)
	var before: float = g.money
	g.demolish(pool)
	var refund: float = g.money - before
	for i in 20:
		g.step_pax(bather, 0.05)
	w.v_shut = 0
	g.lbl_tannoy.text = ""
	w.day_begins(g)
	out["no pool"] = g.count_rooms("pool") == 0 and refund > 0.0 and bather.state != g.ST_INSIDE and bather.room != pool and w.today == Weather.STORM and w.v_shut == 0 and not w.has_outdoor(g) \
		and not g.lbl_tannoy.text.contains("Pool") and g.lbl_tannoy.text != "" and not w.glass_tip(g).contains("Pool") and Weather.MORNING_DRY[1].size() == Weather.MORNING[1].size() \
		and Weather.MORNING_DRY[2].size() == Weather.MORNING[2].size() and not "".join(Weather.MORNING_DRY[1] + Weather.MORNING_DRY[2]).contains("Pool")
	g.phase = g.PH_PORT
	w.under_way = false
	w.roll = 0.99
	w.prev = Weather.CALM
	var dry_storm: String = w.forecast_text(g)
	w.roll = 0.6
	out["no pool"] = out["no pool"] and dry_storm.begins_with("Storm: ") and not dry_storm.contains("Pool") and w.forecast_text(g).begins_with("Choppy: ") and not w.forecast_text(g).contains("Pool")
	g.money = before
	pool = g.place_room("pool", pool_at[0], pool_at[1], true)
	g.rebuild_nav()
	out["no pool"] = out["no pool"] and pool != null and w.forecast_text(g).contains("the Pool half the fun")
	if pool != null:
		g.compute_spots(pool)
	g.pax.clear()
	g.closed_until.clear()
	# ---- the lightning can be drawn: an outline whose edges cross is refused by the engine, with an error on every flash
	out["bolt"] = Geometry2D.triangulate_polygon(WeatherArt.bolt(1200.0)).size() >= 9 and Geometry2D.triangulate_polygon(WeatherArt.glass_bolt(Vector2(16.0, 21.0))).size() >= 9
	# ---- a save from before there was weather gets one forecast, however often it is loaded; and "go round", once chosen, is still chosen after a load
	w.sailing = Weather.CALM
	w.outlook_was = Weather.CALM
	w.today = Weather.CALM
	g.money = purse
	var old_save: Dictionary = g.save_data()
	old_save.erase("weather")
	var rolls := []
	for i in 3:
		if i == 2:
			old_save["money"] = purse + 1.0      # a different save: a different forecast
		SaveGame.write(96, old_save)
		g.load_game(96)
		rolls.append(w.roll)
	out["old save"] = rolls[0] == rolls[1] and rolls[2] != rolls[0] and rolls[0] >= 0.0 and rolls[0] < 1.0 and not w.go_round and not w.under_way
	g.money = purse
	w.roll = 0.99
	w.prev = Weather.CALM
	w.go_round = false
	w.toggle(g)
	var net_round: int = g.forecast_net()
	SaveGame.write(96, g.save_data())
	w.go_round = false
	g.load_game(96)
	out["paid save"] = w.go_round and w.outlook(g) == Weather.STORM and w.ahead(g) == Weather.CHOPPY and g.forecast_net() == net_round and g.money == purse and w.button_text(g) == "Sail straight through after all"
	SaveGame.remove(96)
	w.go_round = false
	g.autotest = true
	return out


# ================================================================ seats, tenders and charters
class FullDock:
	# A Dry Dock with nothing left to sell, for the ship below.
	func is_maxed(_id: String) -> bool:
		return true
	func next_cost(_id: String) -> float:
		return 0.0


class FullShip:
	# As much of a ship as scripts/seats.gd asks about: one with every lifeboat the yard sells and beds to spare.
	var beds := 240
	var seats := 200
	var refit := FullDock.new()
	func total_beds() -> int:
		return beds
	func pax_limit() -> int:
		return seats


class Ranked:
	var at := 0
	func rank() -> int:
		return at


class Desk:
	# As much of the game as Charters.open_for() asks about.
	var career := Ranked.new()


func spare_spots(n: int) -> Array:
	# Empty places for a Cabin Block on the test ship, indoors: along the top rail, and then in the space across the corridor.
	var out: Array = []
	for y in [0, 14]:
		var x: int = Ships.wall_at(0) + 1
		while x < g.hull_w and out.size() < n:
			if g.can_place("cabins", Vector2i(x, y), 0):
				out.append(Vector2i(x, y))
				x += 2
			x += 1
	return out


func seats_self_test() -> void:
	# Lifeboat seats against beds, from the sums to the words: what the ship carries, what a bed past the seats
	# is worth (something while demand is short, nothing once every seat is sold), the row and the line on the
	# build cards, the tannoy saying it once in a stay in port, the note when the yard has no bigger boats, and
	# a port measuring the ship by her people and not her empty beds.
	var was := [g.phase, g.autotest, g.reputation, g.demand, g.money, g.refit.level("lifeboats"), g.stops.duplicate(), g.unlocked.duplicate(), g.lbl_tannoy.text]
	g.phase = g.PH_PORT
	g.autotest = false
	g.pax.clear()
	var sums_ok: bool = Seats.carried(196, 200) == 196 and Seats.carried(240, 200) == 200 and Seats.spare(240, 200) == 40 and Seats.spare(196, 200) == 0 \
		and Seats.beds_of(g, "cabins") == 4 and Seats.beds_of(g, "suite") == Suites.BEDS and Seats.beds_of(g, "buffet") == 0
	# ---- seats to spare: the card shows the two figures and has nothing more to say
	g.refit.set_level("lifeboats", g.refit.max_level("lifeboats"))
	g.apply_refit()
	var beds: int = g.total_beds()
	var roomy: Dictionary = Seats.card(g, "cabins")
	var card_ok: bool = g.pax_limit() == 200 and not roomy["over"] and str(roomy["note"]) == "" and str(roomy["label"]) == "Lifeboat seats" and str(roomy["value"]) == "200, beds %d" % beds and g.ship_size() == beds
	# ---- too few boats: the card goes coral, and says truly what the bed would do
	g.refit.set_level("lifeboats", 0)
	g.apply_refit()
	var seats: int = g.pax_limit()
	g.reputation = 80.0
	g.demand = 1.0
	var full: Dictionary = Seats.card(g, "cabins")
	card_ok = card_ok and beds > seats and full["over"] and str(full["value"]) == "%d, beds %d" % [seats, beds] and g.bookings() == seats \
		and str(full["note"]) == "No seat for these beds, and every seat is sold already: they would sail empty. Dry Dock has more seats for $%d." % int(g.refit.next_cost("lifeboats")) and g.ship_size() == seats
	g.demand = 0.3      # a ship nobody has heard of: beds sell slowly, and one more block is a few more tickets
	var sold_few: int = g.bookings()
	var short: Dictionary = Seats.card(g, "cabins")
	card_ok = card_ok and sold_few < seats and str(short["note"]).begins_with("No seat for these beds: they sell only when demand is short, as it is now (%d of %d seats booked)." % [sold_few, seats])
	var swell: Dictionary = Seats.card(g, "suite")
	card_ok = card_ok and swell["over"] and str(swell["note"]).begins_with("No seat for these beds: they sell only when demand is short") and str(swell["value"]) == str(short["value"])
	g.demand = 1.0      # every seat sold: a Suite guest is seated first, so takes a seat from the cabins
	card_ok = card_ok and Suites.fill(g.reputation) > 0.0 and str(Seats.card(g, "suite")["note"]).begins_with("No spare seat for these beds. Suite guests are seated first")
	g.demand = 0.3
	# ---- and it is true: with demand short a block past the seats sells tickets; with every seat sold it sells none
	var spots: Array = spare_spots(2)
	if spots.size() < 2:
		print("SEATS TEST: FAIL  the test ship has no room for two more Cabin Blocks on the top rail")
		return
	g.seats.home()
	g.lbl_tannoy.text = ""
	g.money = 99999.0
	var c1 = g.place_room("cabins", spots[0], 0)
	var said1: String = g.lbl_tannoy.text
	var rule_ok: bool = c1 != null and g.total_beds() == beds + 4 and g.bookings() > sold_few and g.bookings() <= seats
	g.demand = 1.0
	rule_ok = rule_ok and g.bookings() == seats and g.bookings() == mini(int(round(g.cabin_beds() * g.fill())) + g.suite_bookings(), seats)
	# ---- the tannoy says so once in a stay in port, and again after the next cruise
	g.lbl_tannoy.text = ""
	var c2 = g.place_room("cabins", spots[1], 0)
	var said2: String = g.lbl_tannoy.text
	var want: String = "BING BONG: " + Seats.line(beds + 4, seats, false, g.refit.next_cost("lifeboats"))
	var want2: String = "BING BONG: " + Seats.line(beds + 8, seats, false, g.refit.next_cost("lifeboats"))
	var once_ok: bool = c2 != null and g.seats.said and ((said1 == want and said2 != want2) or (said1 != want and said2 == want2)) and want.contains("%d beds for %d lifeboat seats" % [beds + 4, seats])
	g.lbl_tannoy.text = ""
	g.seats.placed(g, "cabins", false)
	once_ok = once_ok and g.lbl_tannoy.text == ""
	g.seats.home()
	g.seats.placed(g, "cabins", true)      # the tannoy is busy with a goal: it waits its turn
	once_ok = once_ok and g.lbl_tannoy.text == "" and not g.seats.said
	g.seats.placed(g, "buffet", false)     # not a room with beds in it
	once_ok = once_ok and g.lbl_tannoy.text == ""
	g.seats.placed(g, "cabins", false)
	once_ok = once_ok and g.lbl_tannoy.text.contains("%d beds for %d lifeboat seats" % [beds + 8, seats]) and g.seats.said
	# ---- the forecast's one line, and the yard with nothing bigger to sell
	var top := FullShip.new()
	var words_ok: bool = g.forecast_line().ends_with(" Lifeboats seat only %d: more in Dry Dock." % seats) and Seats.forecast_tail(top) == " Lifeboats seat only 200, and the yard sells none bigger." \
		and Seats.quiet_note(g) == "" and Seats.quiet_note(top) == "240 beds and 200 lifeboat seats, the most the yard sells. The spare beds sell only when demand is short." \
		and Seats.line(240, 200, true, 0.0).contains("the yard sells no bigger boats") and Seats.more(top) == "The yard sells no bigger lifeboats." \
		and Seats.ship_text(196, 200) == "Ship carries 196" and Seats.ship_text(240, 200) == "Ship carries 200 (240 beds, 200 lifeboat seats)"
	top.beds = 200
	words_ok = words_ok and Seats.quiet_note(top) == "" and Seats.forecast_tail(top) == ""
	# ---- a port counts people: beds nobody may sell do not keep her out, and the map is given her own figure
	var free: Array = Ports.free_ports()
	var port_ok: bool = Ports.validate(["flipflop_cay"], free, 80) != "" and Ports.validate(["flipflop_cay"], free, Seats.carried(80, 60)) == "" \
		and Ports.validate(["flipflop_cay"], free, 61).contains("Your ship carries 61 and will not fit in Flip-Flop Cay (max 60)")
	g.unlocked = free.duplicate()
	g.stops = ["flipflop_cay"]
	g.open_planner()      # still on the launch lifeboats, with more beds than seats
	port_ok = port_ok and g.total_beds() > seats and g.planner.beds == seats and g.planner.ship_text == "Ship carries %d (%d beds, %d lifeboat seats)" % [seats, g.total_beds(), seats] and not g.planner.btn_sail.disabled
	g.planner.close()
	g.planner.visible = false
	for r in [c1, c2]:
		if r != null:
			g.demolish(r)
	g.seats.home()
	g.phase = was[0]
	g.autotest = was[1]
	g.reputation = was[2]
	g.demand = was[3]
	g.money = was[4]
	g.refit.set_level("lifeboats", was[5])
	g.apply_refit()
	g.stops = was[6]
	g.unlocked = was[7]
	g.lbl_tannoy.text = was[8]
	print("SEATS TEST: ", "PASS" if sums_ok and card_ok and rule_ok and once_ok and words_ok and port_ok and g.total_beds() == beds else "FAIL",
		"  sums ", sums_ok, ", build card ", card_ok, " (", full["value"], "), sells only when short ", rule_ok, " (", sold_few, " then ", seats, " of ", seats, " seats), tannoy once ", once_ok, ", words ", words_ok, ", port counts people ", port_ok)


func tender_self_test() -> void:
	# Tenders from end to end: the Dry Dock's two levels, which ports they open, the doubled berth fee in the
	# sums, the forecast and at the anchorage itself, a quarter fewer seats on every excursion there, what the
	# map is told, and through a save old and new.
	var was := [g.phase, g.autotest, g.reputation, g.demand, g.money, g.refit.level("lifeboats"), g.stops.duplicate(), g.unlocked.duplicate(), g.lbl_tannoy.text, g.refit.level("tenders"), g.voyage, g.weather.on]
	g.phase = g.PH_PORT
	g.autotest = false
	g.weather.on = false
	g.pax.clear()
	var up: Dictionary = g.refit.get_upgrade("tenders")
	g.refit.set_level("tenders", 0)
	var dock_ok: bool = not up.is_empty() and str(up["key"]) == "tender_beds" and g.refit.max_level("tenders") == 2 and g.refit.value("tender_beds") == 0.0 and g.refit.next_cost("tenders") == 9000.0 \
		and g.refit.value_at("tenders", 1) == 60.0 and g.refit.value_at("tenders", 2) == 150.0 and g.refit.ids().size() == 11 and Seats.reach(g) == 0
	g.refit.set_level("tenders", 1)
	dock_ok = dock_ok and g.refit.next_cost("tenders") == 16000.0 and Seats.reach(g) == 60
	g.refit.set_level("tenders", 2)
	dock_ok = dock_ok and g.refit.is_maxed("tenders") and Seats.reach(g) == 150
	# ---- which ports: alongside if she fits, at anchor if she is too big by no more than the tenders' reach
	var rule_ok: bool = Ports.access("flipflop_cay", 60, 0) == "berth" and Ports.access("flipflop_cay", 61, 0) == "" and Ports.access("flipflop_cay", 120, 60) == "tender" and Ports.access("flipflop_cay", 121, 60) == "" \
		and Ports.access("flipflop_cay", 210, 150) == "tender" and Ports.access("flipflop_cay", 211, 150) == "" and Ports.access("port_sunburn", 400, 0) == "berth" and Ports.access("nowhere", 10, 0) == ""
	var free: Array = Ports.free_ports()
	rule_ok = rule_ok and Ports.validate(["flipflop_cay"], free, 100) != "" and Ports.validate(["flipflop_cay"], free, 100, 60) == "" and Ports.validate(["flipflop_cay"], free, 130, 60) != "" \
		and Ports.tender_stops(["flipflop_cay", "sangria_sands"], 100, 60).keys() == ["flipflop_cay"] and Ports.tender_stops(["flipflop_cay"], 50, 60).is_empty() \
		and Ports.misfit(["sangria_sands", "flipflop_cay"], 130, 60) == "flipflop_cay" and Ports.misfit(["sangria_sands", "flipflop_cay"], 100, 60) == ""
	# ---- the fee is double there, and nowhere else
	var fee_ok: bool = Ports.TENDER_FEE == 2.0 and Ports.berth_fee("flipflop_cay", 100, 60) == 500.0 and Ports.berth_fee("flipflop_cay", 50, 60) == 250.0 and Ports.berth_fee("flipflop_cay") == 250.0 \
		and Ports.itinerary_fees(["flipflop_cay", "sangria_sands"], 100, 60) == 850.0 and Ports.itinerary_fees(["flipflop_cay", "sangria_sands"]) == 600.0
	# ---- a ship of 52 and Lilo Lagoon, which takes 48: no way in, then a way in at a price
	var most: int = int(Ports.get_port("lilo_lagoon")["max_beds"])
	var spots: Array = spare_spots(maxi(1, ceili((most + 1 - g.total_beds()) / 4.0)))
	for at in spots:
		g.place_room("cabins", at, 0, true)
	if g.total_beds() <= most:
		print("TENDER TEST: FAIL  the test ship has no room for the Cabin Blocks that would make her too big for Lilo Lagoon")
		return
	g.refit.set_level("lifeboats", g.refit.max_level("lifeboats"))
	g.refit.set_level("tenders", 0)
	g.apply_refit()
	g.unlocked = free.duplicate()
	g.unlocked.append("lilo_lagoon")
	g.stops = ["lilo_lagoon"]
	var size: int = g.ship_size()
	var lagoon: float = float(Ports.get_port("lilo_lagoon")["fee"])
	var ship_ok: bool = size > most and size - most <= 60 and Ports.validate(g.stops, g.unlocked, size, Seats.reach(g)) != "" and Seats.route_note(g).contains("Lilo Lagoon takes ships carrying up to %d, and yours now carries %d" % [most, size]) \
		and Seats.route_note(g).ends_with("Tenders from Dry Dock would get you in.")
	var plain: Dictionary = g.forecast()
	g.refit.set_level("tenders", 1)
	var fc: Dictionary = g.forecast()
	var mult: float = g.refit.value("port_fee_mult")
	ship_ok = ship_ok and Ports.validate(g.stops, g.unlocked, size, Seats.reach(g)) == "" and Seats.route_note(g) == "" and float(plain["tender"]) == 0.0 and is_equal_approx(float(fc["tender"]), lagoon * mult) \
		and is_equal_approx(float(fc["costs"]) - float(plain["costs"]), lagoon * mult)
	# ---- the map is told: her size, her reach, and the port by tender
	g.open_planner()
	var map_ok: bool = g.planner.beds == size and g.planner.reach == 60 and not g.planner.btn_sail.disabled and g.planner.lbl_problem.text == ""
	g.planner._click_port("lilo_lagoon")
	g.planner._click_port("lilo_lagoon")
	map_ok = map_ok and g.planner.lbl_days.text.contains("Lilo Lagoon  (by tender)") and g.planner.lbl_port_stats.text.contains("Takes ships up to %d. Yours carries %d: by tender." % [most, size]) and g.planner.lbl_port_stats.text.contains("(double, by tender)")
	g.planner.close()
	g.planner.visible = false
	g.stops = ["lilo_lagoon"]
	# ---- excursions there have three quarters of their seats
	g.exc.tender = {}
	var whole: Array = []
	for ex in g.exc.all_for("lilo_lagoon"):
		whole.append(int(ex["capacity"]))
	g.exc.tender = {"lilo_lagoon": true}
	var trips_ok: bool = not whole.is_empty() and Ports.TENDER_SEATS == 0.75
	var i := 0
	var caps := ""
	for ex in g.exc.all_for("lilo_lagoon"):
		var now: int = int(ex["capacity"])
		trips_ok = trips_ok and now == maxi(1, int(floor(whole[i] * 0.75))) and now < whole[i]
		caps += "%s%d to %d" % ["" if i == 0 else ", ", whole[i], now]
		i += 1
	g.exc.tender = {}
	# ---- sailing: the game knows which ports are by tender, charges double at the anchorage and says so
	for flag in ["crew_warned", "stairs_warned", "loss_warned", "prov_warned", "wear_warned"]:
		g.set(flag, true)
	g.reputation = 80.0
	g.demand = 1.0
	g.start_voyage()
	var sail_ok: bool = g.phase == g.PH_BOARDING and g.exc.tender.has("lilo_lagoon")
	g.to_spawn = 0
	g.pax.clear()
	g.phase = g.PH_SEA
	var port_day := 0
	for d in g.schedule.size():
		if port_day == 0 and str(g.schedule[d]["type"]) == "port":
			port_day = d + 1
	var fees0: float = g.v_fees
	var purse: float = g.money
	g.day = port_day
	g.start_day()
	sail_ok = sail_ok and port_day > 0 and is_equal_approx(g.v_fees - fees0, 2.0 * lagoon * mult) and is_equal_approx(purse - g.money, 2.0 * lagoon * mult) \
		and g.lbl_tannoy.text == "BING BONG: Anchored off Lilo Lagoon. Berth fee $%d, double for the anchorage. The tenders are running." % int(2.0 * lagoon * mult)
	g.port_today = {}
	g.phase = g.PH_PORT
	g.closed_until.clear()
	g.schedule = []
	g.day = 0
	g.exc.tender = {}
	# ---- the save file: tenders are an upgrade like the others, and a save from before there were any has none
	var data: Dictionary = g.save_data()
	var save_ok: bool = SaveGame.write(96, data)
	g.refit.set_level("tenders", 0)
	save_ok = save_ok and g.load_game(96) and g.refit.level("tenders") == 1 and Seats.reach(g) == 60
	var old: Dictionary = data.duplicate(true)
	var kept := false
	for key in old.keys():
		if old[key] is Dictionary and (old[key] as Dictionary).has("tenders"):
			(old[key] as Dictionary).erase("tenders")
			kept = true
		elif old[key] is Dictionary:
			for k2 in (old[key] as Dictionary).keys():
				if old[key][k2] is Dictionary and (old[key][k2] as Dictionary).has("tenders"):
					(old[key][k2] as Dictionary).erase("tenders")
					kept = true
	var old_ok: bool = kept and SaveGame.write(96, old) and g.load_game(96) and g.refit.level("tenders") == 0 and Seats.reach(g) == 0 and g.refit.level("lifeboats") == g.refit.max_level("lifeboats")
	SaveGame.remove(96)
	for r in g.rooms.duplicate():
		if spots.has(r.rect.position):
			g.demolish(r)
	g.phase = was[0]
	g.autotest = was[1]
	g.reputation = was[2]
	g.demand = was[3]
	g.money = was[4]
	g.refit.set_level("lifeboats", was[5])
	g.refit.set_level("tenders", was[9])
	g.apply_refit()
	g.stops = was[6]
	g.unlocked = was[7]
	g.lbl_tannoy.text = was[8]
	g.voyage = was[10]
	g.weather.on = was[11]
	print("TENDER TEST: ", "PASS" if dock_ok and rule_ok and fee_ok and ship_ok and map_ok and trips_ok and sail_ok and save_ok and old_ok else "FAIL",
		"  dry dock ", dock_ok, " ($9000 for 60, $16000 for 150), which ports ", rule_ok, ", double fee ", fee_ok, ", a ship of ", size, " at a port for ", most, " ", ship_ok, " (forecast +$", int(float(fc["tender"])),
		"), map ", map_ok, ", excursion seats ", trips_ok, " (", caps, "), at anchor ", sail_ok, ", saved ", save_ok, ", old save ", old_ok)


func charter_self_test() -> void:
	# Charters from end to end: nothing at all when they are off; the eight letters and their sums; the post by
	# rank and by its own dice; what fits which ship; accepting, declining and letting one lapse; the two that
	# change the cruise itself (a padlocked Bar, tickets left in the drawer); the judging, the fee, the forfeit
	# and the report; the words the panels are given; and through a save old and new.
	var keep = g.charters
	var was := [g.phase, g.autotest, g.reputation, g.demand, g.money, g.voyage, g.lbl_tannoy.text, g.rating, g.ticket_price, g.stops.duplicate(), g.unlocked.duplicate(), g.weather.on]
	g.phase = g.PH_PORT
	g.pax.clear()
	g.closed_until.clear()
	g.weather.on = false
	# ---- switched off: no post, no stats, no cap, no line, and the dice of the game untouched
	var off = Charters.new()
	off.setup(PackedStringArray(["--seed=7"]), true)
	g.charters = off
	seed(777)
	var next: float = randf()
	seed(777)
	off.home(g)
	off.sail(g)
	var cash0: float = g.money
	var off_ok: bool = not off.on and off.offer == "" and off.stats(g).is_empty() and off.pax_cap(g) == Charters.NO_CAP and off.settle(g) == "" and off.rows(g).is_empty() and off.note(g) == "" and off.act(g) == "" \
		and not off.shuts("bar") and g.money == cash0 and randf() == next and not g.career_stats(true).has("charters_won") and Charters.new().on
	var live = Charters.new()
	live.setup(PackedStringArray(["--seed=7", "--charters"]), true)
	off_ok = off_ok and live.on and live.auto and live.quiet
	# ---- the letters: eight of them, a fee that follows the ship and the length of the cruise, a quarter of it forfeit with 3 to 6 reputation
	var data_ok: bool = Charters.CHARTERS.size() == 8
	var ids := {}
	for c in Charters.CHARTERS:
		ids[str(c["id"])] = true
		data_ok = data_ok and not c.has("fee") and float(c["worth"]) >= 0.9 and float(c["worth"]) <= 2.0 and Charters.fee_for(c, 40) >= 3600.0 and Charters.fee_for(c, 40) <= 8000.0 and Charters.fee_for(c, 200) >= 26600.0 and Charters.fee_for(c, 200) <= 59200.0 \
			and is_equal_approx(Charters.forfeit_for(c, 132, 5), Charters.fee_for(c, 132, 5) * 0.25) and Charters.fee_for(c, 72, 7) > Charters.fee_for(c, 72, 3) and Charters.fee_for(c, 72, 3) == Charters.fee_for(c, 72) and float(c["rep"]) >= 3.0 and float(c["rep"]) <= 6.0 \
			and not (c["conds"] as Array).is_empty() and str(c["letter"]).length() > 80 and str(c["accept"]) != "" and Charters.find(str(c["id"])) == c
		for cond in c["conds"]:
			data_ok = data_ok and (cond as Array).size() == 6 and (str(cond[1]) == ">=" or str(cond[1]) == "<=")
	data_ok = data_ok and ids.size() == 8 and Charters.find("nobody").is_empty() and Charters.cash(16000.0) == "$16,000" and Charters.cash(1750.0) == "$1,750"
	# The sums themselves: $160 a seat past the first 15 (never fewer than 12 seats' worth), times the worth, times (days + 3) / 6, to the nearest $200.
	var coupon: Dictionary = Charters.find("thrift")
	data_ok = data_ok and Charters.fee_for(coupon, 40) == 4800.0 and Charters.fee_for(coupon, 200) == 35600.0 and Charters.fee_for(coupon, 200, 7) == 59200.0 and Charters.fee_for(coupon, 10) == 2400.0 and Charters.fee_for(coupon, 27) == 2400.0 \
		and Charters.fee_for(coupon, 40, 99) == Charters.fee_for(coupon, 40, Ports.MAX_DAYS) and Charters.fee_for(Charters.find("recluse"), 40) == 8000.0 and Charters.forfeit_for(coupon, 40) == 1200.0
	# And the conditions that follow the ship: an eighth of her seats may come home furious, a hundredth ill or broken, and three tickets wanted for every ten seats.
	var maps: Dictionary = Charters.find("cartographers")
	var stones: Dictionary = Charters.find("antiquarians")
	data_ok = data_ok and Charters.need_of(maps, maps["conds"][1], 40) == 5.0 and Charters.need_of(maps, maps["conds"][1], 200) == 25.0 and Charters.need_of(maps, maps["conds"][0], 200) == 7.0 \
		and Charters.want_text(maps, maps["conds"][1], 200) == "25 or fewer" and Charters.want_text(maps, maps["conds"][1], 7) == "none" and Charters.want_text(maps, maps["conds"][0], 200) == "7 days or more" \
		and Charters.need_of(stones, stones["conds"][1], 40) == 24.0 and Charters.need_of(stones, stones["conds"][1], 200) == 60.0 and Charters.want_text(stones, stones["conds"][1], 200) == "60 or more" and Charters.want_text(stones, stones["conds"][1], 40) == "24 or more"
	# ---- the post: from the third rank, on dice of its own, and never the same letter twice running
	var desk := Desk.new()
	var ch = Charters.new()
	ch.setup(PackedStringArray(["--seed=7"]), true)
	ch.on = true
	g.charters = ch
	var post_ok: bool = not ch.open_for(desk) and Charters.FROM_RANK == 3
	desk.career.at = 1
	post_ok = post_ok and not ch.open_for(desk)
	desk.career.at = 2
	post_ok = post_ok and ch.open_for(desk)
	var real_rank: int = g.career.rank()
	ch.home(g)
	post_ok = post_ok and (ch.offer == "") == (real_rank < 2)
	var a = Charters.new()
	var b = Charters.new()
	a.setup(PackedStringArray(["--seed=7", "--charters"]), true)
	b.setup(PackedStringArray(["--charters", "--seed=7"]), true)
	var seen := {}
	var before := ""
	for i in 40:
		a.home(g)
		b.home(g)
		post_ok = post_ok and a.offer != "" and a.offer == b.offer and a.offer != before and a.fits(g, a.current())
		before = a.offer
		seen[a.offer] = true
	post_ok = post_ok and seen.size() >= 3
	# ---- what fits: no Duchess without six Suite beds, no storm chasers without a storm, no antiquarians without two ruins
	var fit_ok: bool = (g.count_rooms("suite") * Suites.BEDS >= 6) == ch.fits(g, Charters.find("duchess")) and not ch.fits(g, Charters.find("storm")) \
		and ch.fits(g, Charters.find("cartographers")) and ch.fits(g, Charters.find("thrift")) and ch.fits(g, Charters.find("recluse")) and ch.fits(g, Charters.find("inspectors"))
	g.unlocked = Ports.free_ports()
	fit_ok = fit_ok and not ch.fits(g, Charters.find("antiquarians"))
	g.unlocked.append("scaffoldia")
	g.unlocked.append("crumblios")
	fit_ok = fit_ok and ch.fits(g, Charters.find("antiquarians")) and ch.fits(g, Charters.find("temperance")) == (g.count_rooms("bar") + g.count_rooms("casino") > 0)
	var forced = Charters.new()
	forced.setup(PackedStringArray(["--charters", "--charter=storm", "--seed=7"]), true)
	forced.home(g)
	fit_ok = fit_ok and forced.offer == "storm"
	# ---- an answer: accept, decline, or let it go when the ship sails
	g.autotest = false
	g.lbl_tannoy.text = ""
	ch.offer = "thrift"
	ch.taken = false
	ch.size = 0      # a letter with no size is measured when it is first read
	var ask: Array = ch.rows(g)
	var tf: float = Charters.fee_for(coupon, g.ship_size(), Ports.plan_days(g.stops).size())
	var tf_text: String = Charters.cash(tf)
	var answer_ok: bool = ch.size == g.ship_size() and ch.days == Ports.plan_days(g.stops).size() and ch.fee() == tf and tf >= 2400.0 and ch.forfeit() == tf * 0.25 \
		and ask.size() == 1 and str(ask[0][0]) == "Charter offered" and str(ask[0][1]) == "The Coupon Club, " + tf_text and ch.act(g) == "Read the letter" and ch.note(g).begins_with("A charter is on offer: The Coupon Club, for %s." % tf_text) \
		and ch.shelf_sub() == "A letter is waiting" and ch.pax_cap(g) == Charters.NO_CAP
	ch.accept(g)
	var terms: Array = ch.rows(g)
	answer_ok = answer_ok and ch.taken and g.lbl_tannoy.text == "BING BONG: " + str(Charters.find("thrift")["accept"]) and terms.size() == 3 and str(terms[0][0]) == "Charter" and str(terms[1][0]) == "Ticket price" and str(terms[1][1]) == "Cheap or lower" \
		and ch.act(g) == "" and ch.note(g) == "" and ch.shelf_sub() == "Coupon Club"
	ch.decline(g)      # too late to decline: it is accepted
	answer_ok = answer_ok and ch.offer == "thrift" and ch.taken
	ch.taken = false
	ch.decline(g)
	answer_ok = answer_ok and ch.offer == "" and g.lbl_tannoy.text == "BING BONG: " + Charters.DECLINED and ch.rows(g).is_empty() and ch.shelf_sub() == "Commissions"
	ch.offer = "thrift"
	ch.sail(g)      # unanswered: gone
	answer_ok = answer_ok and ch.offer == "" and not ch.taken
	# The fee follows the route while she is in port, and the ship that sails if she has been cut down since the letter came.
	ch.offer = "thrift"
	ch.taken = true
	var route_was: Array = g.stops.duplicate()
	g.stops = []
	var short_fee: float = ch.fee() if ch.rows(g).size() > 0 else -1.0
	g.stops = route_was
	ch.measure(g)
	answer_ok = answer_ok and short_fee == Charters.fee_for(coupon, g.ship_size(), Ports.plan_days([]).size()) and short_fee < tf and ch.fee() == tf
	ch.size = g.ship_size() + 40      # as if the letter had come to a bigger ship
	var big_fee: float = ch.fee()
	ch.sail(g)
	answer_ok = answer_ok and big_fee > tf and ch.size == g.ship_size() and ch.fee() == tf
	g.phase = g.PH_SEA
	g.stops = []
	ch.measure(g)      # at sea the length is settled: a route planned for next time changes nothing
	answer_ok = answer_ok and ch.fee() == tf
	g.stops = route_was
	g.phase = g.PH_PORT
	g.closed_until.clear()
	ch.offer = ""
	ch.taken = false
	# ---- the two that change the cruise: a padlocked Bar and Casino, and four tickets in ten left in the drawer
	g.reputation = 80.0
	g.demand = 1.0
	var sold: int = g.bookings()
	ch.offer = "recluse"
	ch.taken = true
	var hush: int = g.bookings()
	var cruise_ok: bool = ch.pax_cap(g) == int(floor(g.ship_size() * 0.6)) and hush == mini(sold, ch.pax_cap(g)) and hush < sold and int(g.forecast()["pax"]) == hush
	ch.offer = "temperance"
	var bar = first_room("bar")
	var open_was: bool = bar != null and g.room_open(bar)
	cruise_ok = cruise_ok and g.bookings() == sold and bar != null and not ch.shuts("pool")
	ch.sail(g)
	cruise_ok = cruise_ok and ch.shuts("bar") and ch.shuts("casino") and not g.room_open(bar) and float(g.closed_until.get("casino", 0.0)) > g.DAY_LEN
	# Nobody is to be served a drink, so the shopping list wants none, whatever else it wants.
	var thirst: Dictionary = g.prov.shortfall(40, 3)
	cruise_ok = cruise_ok and g.prov.dry and int(thirst["drink"]) == 0 and int(thirst["total"]) == int(thirst["food"]) + int(thirst["gifts"])
	g.closed_until["bar"] = 1.0
	ch.day_begins(g)      # and every morning after
	cruise_ok = cruise_ok and float(g.closed_until["bar"]) > g.DAY_LEN
	g.closed_until.clear()
	ch.taken = false
	ch.lock_up(g)
	ch.larder(g)
	cruise_ok = cruise_ok and g.closed_until.is_empty() and g.room_open(bar) == open_was and not g.prov.dry
	# The forecast knows what a padlock costs: about half of what the shut rooms take, and nothing for any other commission or one not yet accepted.
	ch.offer = "temperance"
	ch.taken = false
	ch.settled = false
	var open_in: float = float(g.forecast()["income"])
	var all_w := 0.0
	var shut_w := 0.0
	for r in g.rooms:
		all_w += float(Charters.TAKINGS.get(r.type, 0.0))
		shut_w += float(Charters.TAKINGS.get(r.type, 0.0)) if (r.type == "bar" or r.type == "casino") else 0.0
	cruise_ok = cruise_ok and ch.spend_share(g) == 1.0
	ch.taken = true
	var dry: float = ch.spend_share(g)
	var dry_in: float = float(g.forecast()["income"])
	var fc_days: int = Ports.plan_days(g.stops).size()
	cruise_ok = cruise_ok and shut_w > 0.0 and is_equal_approx(dry, 1.0 - 0.5 * shut_w / all_w) and dry < 1.0 and dry > 0.5 and absf((open_in - dry_in) - int(g.forecast()["pax"]) * fc_days * Forecast.SPEND * Forecast.spend_lift(g, int(g.forecast()["pax"])) * (1.0 - dry)) < 1.0
	ch.offer = "thrift"
	cruise_ok = cruise_ok and ch.spend_share(g) == 1.0 and is_equal_approx(float(g.forecast()["income"]), open_in)
	ch.offer = "temperance"
	ch.settled = true
	cruise_ok = cruise_ok and ch.spend_share(g) == 1.0
	ch.settled = false
	ch.taken = false
	# ---- the judging: every condition kept, or the first one missed, in a few words
	var duchess: Dictionary = Charters.find("duchess")
	var judge_ok: bool = Charters.judge(duchess, {"suite_happy": 6, "rating": 75.0, "sang_on": 0, "rowdy": 9}) == "" and Charters.judge(duchess, {"suite_happy": 6, "rating": 85.0, "sang_on": 2}) == "2 left singing" \
		and Charters.judge(duchess, {"suite_happy": 5, "rating": 99.0, "sang_on": 0}) == "5 Suite guests happy" and Charters.judge(duchess, {"suite_happy": 6, "rating": 74.9, "sang_on": 0}) == "rating 74%" \
		and Charters.judge(maps, {"days": 7, "furious": 5}, 40) == "" and Charters.judge(maps, {"days": 7, "furious": 6}, 40) == "6 furious" and Charters.judge(maps, {"days": 7, "furious": 25}, 200) == "" and Charters.judge(maps, {"days": 7, "furious": 26}, 200) == "26 furious" \
		and Charters.judge(Charters.find("inspectors"), {"ill": 2, "breakdowns": 2, "rating": 70.0}, 200) == "" and Charters.judge(Charters.find("inspectors"), {"ill": 0, "breakdowns": 3, "rating": 80.0}, 200) == "3 breakdowns" and Charters.judge(Charters.find("inspectors"), {"ill": 1, "breakdowns": 0, "rating": 80.0}, 99) == "1 taken ill" \
		and Charters.judge(stones, {"ruins_ports": 2, "tours_sold": 59}, 200) == "59 excursion tickets" and Charters.judge(stones, {"ruins_ports": 2, "tours_sold": 60, "rating": 65.0}, 200) == "" and Charters.judge(stones, {"ruins_ports": 2, "tours_sold": 24, "rating": 65.0}, 40) == "" and Charters.judge(stones, {"ruins_ports": 2, "tours_sold": 24, "rating": 2.0}, 40) == "rating 2%" \
		and Charters.judge(Charters.find("storm"), {"storm_through": 0, "rating": 90.0}) == "went round the storm" and Charters.judge(Charters.find("storm"), {"storm_through": 1, "rating": 70.0}) == "" \
		and Charters.judge(Charters.find("cartographers"), {"days": 7, "furious": 0}) == "" and Charters.judge(Charters.find("cartographers"), {"days": 6, "furious": 0}) == "6 days" \
		and Charters.judge(Charters.find("inspectors"), {"ill": 0, "breakdowns": 1, "rating": 80.0}) == "1 breakdowns" and Charters.judge(Charters.find("antiquarians"), {"ruins_ports": 2, "tours_sold": 23}) == "23 excursion tickets" \
		and Charters.judge(Charters.find("temperance"), {"rating": 70.0}) == "" and Charters.judge(Charters.find("recluse"), {"rating": 79.0}) == "rating 79%" \
		and Charters.judge(Charters.find("recluse"), {"rating": 80.0}, 100) == "" and Charters.judge(Charters.find("recluse"), {"rating": 89.0}, 101) == "rating 89%" and Charters.judge(Charters.find("recluse"), {"rating": 90.0}, 101) == "" \
		and Charters.want_text(duchess, duchess["conds"][1], 100) == "75% or better" and Charters.want_text(duchess, duchess["conds"][1], 101) == "80% or better"
	# Docking: a singer a Master-at-Arms has by the elbow, or is on the way to, or who started that second, is not "left singing". One nobody came for is.
	var was_pax: Array = g.pax
	var was_rowdy: Array = [g.v_rowdy, g.v_escorted]
	g.pax = []
	for i in 4:
		var singer = test_pax()
		singer.rowdy = true
		singer.rowdy_t = [30.0, 30.0, Order.NOTICE - 1.0, 30.0][i]
		g.pax.append(singer)
	g.pax[0].escort = RefCounted.new()      # being walked to bed
	g.pax[3].state = g.ST_GONE       # went ashore singing at some earlier port, as it were
	g.v_rowdy = 6
	g.v_escorted = 2
	ch.in_hand = 0
	judge_ok = judge_ok and ch.on and int(ch.stats(g)["sang_on"]) == 4
	ch.docked(g)
	judge_ok = judge_ok and ch.in_hand == 2 and int(ch.stats(g)["sang_on"]) == 2
	g.pax[1].escort = RefCounted.new()
	ch.docked(g)
	judge_ok = judge_ok and ch.in_hand == 3 and int(ch.stats(g)["sang_on"]) == 1
	ch.in_hand = 0
	g.pax = was_pax
	g.v_rowdy = was_rowdy[0]
	g.v_escorted = was_rowdy[1]
	# ---- the reckoning: the fee, or the forfeit and the ship's name, and a line for the report either way
	g.rating = 80.0
	g.reputation = 70.0
	ch.offer = "thrift"
	ch.taken = true
	ch.settled = false
	ch.fare = 1
	ch.won = 0
	ch.lost = 0
	ch.earned = 0.0
	var purse: float = g.money
	ch.measure(g)
	var kept_line: String = ch.settle(g)
	var pay_ok: bool = ch.fee() == tf and kept_line == "Charter kept: The Coupon Club. Fee of %s paid.\n" % tf_text and is_equal_approx(g.money, purse + tf) and g.reputation == 70.0 and ch.won == 1 and ch.lost == 0 and ch.earned == tf \
		and ch.settle(g) == "" and is_equal_approx(g.money, purse + tf) and ch.result == {"id": "thrift", "kept": true, "miss": ""}
	ch.settled = false
	ch.fare = 2
	var lost_line: String = ch.settle(g)
	pay_ok = pay_ok and lost_line == "Charter lost: The Coupon Club (fares were not Cheap). Forfeit %s and 3 reputation.\n" % Charters.cash(tf * 0.25) and is_equal_approx(g.money, purse + tf - tf * 0.25) and is_equal_approx(g.reputation, 67.0) \
		and is_equal_approx(g.demand, 0.87) and ch.won == 1 and ch.lost == 1 and int(g.career_stats(true)["charters_won"]) == 1 and int(g.career_stats(true)["charters_lost"]) == 1 and float(g.career_stats(true)["charters_fees"]) == tf
	# The Duchess is accepted and the Suites are then bulldozed (this ship has none): lost, in so many words, and nothing falls over.
	ch.offer = "duchess"
	ch.taken = true
	ch.settled = false
	var purse_d: float = g.money
	var no_suites: String = ch.settle(g)
	pay_ok = pay_ok and g.count_rooms("suite") == 0 and no_suites.begins_with("Charter lost: The Duchess's Birthday (0 Suite guests happy). Forfeit ") and is_equal_approx(g.money, purse_d - ch.forfeit()) and ch.lost == 2
	ch.lost = 1
	g.money = purse_d
	g.reputation = 67.0
	g.demand = 0.87
	# Declining for ever: fifty homecomings, fifty letters sent back. The post keeps coming, never the same letter twice running, and the tally does not move.
	var postman = Charters.new()
	postman.setup(PackedStringArray(["--seed=7"]), true)
	postman.on = true
	postman.auto = true      # any rank
	var came := 0
	var twice := 0
	var prev_letter := ""
	for i in 50:
		postman.home(g)
		came += 1 if postman.offer != "" else 0
		twice += 1 if postman.offer == prev_letter else 0
		prev_letter = postman.offer
		var asked: float = postman.fee() if postman.rows(g).size() == 1 else -1.0
		postman.decline(g)
		pay_ok = pay_ok and asked > 0.0 and postman.offer == "" and postman.rows(g).is_empty() and postman.settle(g) == "" and postman.pax_cap(g) == Charters.NO_CAP
	pay_ok = pay_ok and came == 50 and twice == 0 and postman.won == 0 and postman.lost == 0 and postman.earned == 0.0 and is_equal_approx(g.money, purse_d)
	g.open_career()      # and the Goals panel keeps the tally
	pay_ok = pay_ok and g.career_panel.lbl_summary.text.contains(" Charters kept: 1 of 2, for ") and g.career_panel.lbl_summary.text.contains(tf_text)
	g.career_panel.visible = false
	g.money = purse
	# A real end of cruise: ten contented passengers walk off a cruise too short for the Cartographers, and the report says so.
	ch.offer = "cartographers"
	ch.taken = true
	ch.settled = false
	g.career = load("res://scripts/career.gd").new()      # not for the record
	var crowd: Array = [80, 80, 80, 80, 80, 80, 80, 80, 80, 80]
	var home_rep: float = gangway(crowd, 0, null)
	var days: int = g.schedule.size()
	pay_ok = pay_ok and days < 7 and g.last_report.contains("Charter lost: The Long Way Round (%d days). Forfeit %s and 4 reputation." % [days, Charters.cash(ch.forfeit())]) and ch.forfeit() == Charters.forfeit_for(maps, g.ship_size(), ch.days) and ch.forfeit() >= 600.0 and is_equal_approx(home_rep, 0.6 * 80.0 + 0.4 * 60.0 - 4.0) and ch.lost == 2 and ch.settled
	g.phase = g.PH_SEA
	ch.settled = false
	ch.offer = "inspectors"
	g.v_ill = 0
	g.v_breaks = 0
	var live_rows: Array = ch.rows(g)
	g.v_ill = 3
	var ill_rows: Array = ch.rows(g)
	var words_ok: bool = live_rows.size() == 4 and str(live_rows[1][1]) == "nobody" and not live_rows[1][2] and str(ill_rows[1][1]) == "nobody: 3 so far" and ill_rows[1][2] and not ill_rows[2][2] and str(ill_rows[3][1]) == "70% or better"
	g.v_ill = 0
	g.phase = g.PH_PORT
	ch.offer = ""
	desk.career.at = 0
	words_ok = words_ok and ch.shelf_tip(g) != "" and ch.summary().begins_with("charters on, offer none")
	# ---- the save file: the letter, the answer and the tally; and a save from before there were any has none
	ch.offer = "duchess"
	ch.taken = true
	ch.settled = false
	ch.last = "duchess"
	ch.fare = 1
	var state: Dictionary = ch.save_state()
	var back = Charters.new()
	back.load_state(state)
	var save_ok: bool = back.offer == "duchess" and back.taken and back.last == "duchess" and back.won == ch.won and back.lost == ch.lost and back.earned == ch.earned and back.fare == 1 and int(state["size"]) == ch.size and back.size == ch.size and ch.size > 0
	back.load_state({})
	save_ok = save_ok and back.offer == "" and not back.taken and back.won == 0 and back.lost == 0 and back.earned == 0.0 and back.fare == 2 and back.size == 0
	back.load_state({"offer": "thrift", "size": "enormous"})      # a letter saved before fees followed the ship: she is measured when it is next read
	save_ok = save_ok and back.offer == "thrift" and back.size == 0 and back.rows(g).size() == 1 and back.size == g.ship_size() and back.fee() == tf
	back.load_state({"offer": "the moon", "taken": true, "won": -4, "lost": "lots", "earned": -1.0})
	save_ok = save_ok and back.offer == "" and not back.taken and back.won == 0 and back.lost == 0 and back.earned == 0.0
	var data: Dictionary = g.save_data()
	save_ok = save_ok and (data.get("charters") as Dictionary) == state and SaveGame.write(96, data)
	var won_was: int = ch.won
	ch.offer = ""
	ch.taken = false
	ch.won = 0
	save_ok = save_ok and g.load_game(96) and g.charters == ch and ch.offer == "duchess" and ch.taken and ch.won == won_was
	# The Temperance Outing, accepted, saved and loaded in port: the shopping list still wants no drink, and auto-fill buys none.
	ch.offer = "temperance"
	ch.taken = true
	ch.settled = false
	ch.larder(g)
	var dry_ok: bool = g.prov.dry and SaveGame.write(96, g.save_data())
	ch.offer = ""
	ch.taken = false
	ch.larder(g)
	dry_ok = dry_ok and not g.prov.dry and g.load_game(96) and ch.offer == "temperance" and ch.taken and g.prov.dry
	var dry_plan: Dictionary = g.prov.autofill_plan(40, 3, "decent", "", 100000.0)
	dry_ok = dry_ok and int(dry_plan["drink"]) == 0 and int(dry_plan["food"]) > 0 and int(g.prov.shortfall(40, 3)["drink"]) == 0
	ch.offer = "duchess"      # and a commission that shuts nothing, loaded the same way, leaves the list alone
	dry_ok = dry_ok and SaveGame.write(96, g.save_data()) and g.load_game(96) and ch.offer == "duchess" and not g.prov.dry and int(g.prov.autofill_plan(40, 3, "decent", "", 100000.0)["drink"]) > 0
	save_ok = save_ok and dry_ok
	var old: Dictionary = data.duplicate(true)
	old.erase("charters")
	var old_ok: bool = SaveGame.write(96, old) and g.load_game(96) and ch.offer == "" and not ch.taken and ch.won == 0 and ch.lost == 0 and ch.rows(g).is_empty()
	SaveGame.remove(96)
	g.charters = keep
	g.report_panel.visible = false
	g.closed_until.clear()
	g.phase = was[0]
	g.autotest = was[1]
	g.reputation = was[2]
	g.demand = was[3]
	g.money = was[4]
	g.voyage = was[5]
	g.lbl_tannoy.text = was[6]
	g.rating = was[7]
	g.ticket_price = was[8]
	g.stops = was[9]
	g.unlocked = was[10]
	g.weather.on = was[11]
	print("CHARTER TEST: ", "PASS" if off_ok and data_ok and post_ok and fit_ok and answer_ok and cruise_ok and judge_ok and pay_ok and words_ok and save_ok and old_ok else "FAIL",
		"  off-switch ", off_ok, ", eight letters ", data_ok, ", the post ", post_ok, " (", seen.size(), " different in 40), fits the ship ", fit_ok, ", accept decline lapse ", answer_ok, ", padlock and headcount ", cruise_ok, " (", hush, " of ", sold,
		" tickets), judging ", judge_ok, ", fee and forfeit ", pay_ok, ", words ", words_ok, ", saved ", save_ok, ", dry after a reload ", dry_ok, ", old save ", old_ok)


func luxury_self_test() -> void:
	# The Spa and the Captain's Table (scripts/luxury.gd) from end to end: nothing at all on a ship with neither, dice
	# included; the rank each wants; what a treatment and a dinner do, and to whom; who is asked to dinner and in what
	# order; the forecast; the career totals; and the save file, with a save from before either existed.
	# Then the two things that came with them: "The ship wants", and excursion seats that follow the headcount.
	var was := [g.phase, g.autotest, g.money, g.day, g.day_t, g.career, g.lux.open_all, g.reputation, g.voyage, g.wear_on]
	g.autotest = false
	g.wear_on = true
	g.phase = g.PH_SEA
	g.pax.clear()
	g.complaints.clear()
	g.closed_until.clear()
	for r in g.rooms:
		r.dirt = 0.0
		r.wear = 0.0
		r.queue.clear()
		r.inside.clear()
	g.career = load("res://scripts/career.gd").new()
	g.day = 1
	g.day_t = 0.1 * g.DAY_LEN

	# ---- neither aboard: nobody is interested, nothing is forecast, and the dice are not touched
	var none_ok: bool = g.count_rooms("spa") == 0 and g.count_rooms("table") == 0 and not g.lux.aboard(g)
	var cross = test_pax()
	cross.happy = 20.0
	cross.queasy = true
	g.pax.append(cross)
	seed(777)
	var want_next: float = randf()
	seed(777)
	g.lux.sail(g)
	g.lux.tick(g)
	none_ok = none_ok and not g.lux.wants(g, cross) and float(g.lux.takings_guess(g, 80, 5, 4)["total"]) == 0.0 and g.lux.report_line(g) == "" and randf() == want_next
	var fc0: Dictionary = g.forecast()
	none_ok = none_ok and float(fc0["luxury"]) == 0.0 and g.lux.stats(true) == {"spa_visits": 0, "covers": 0} and cross.queasy and cross.happy == 20.0

	# ---- rank: head office signs for neither until the captain has got somewhere; a save, or a test, builds what it likes
	g.lux.open_all = false
	g.money = 50000.0
	var rank_ok: bool = g.career.rank() == 0 and not g.lux.may_build(g, "spa") and not g.lux.may_build(g, "table") and g.lux.may_build(g, "buffet")
	rank_ok = rank_ok and g.place_room("spa", Vector2i(27, 3), 0) == null and g.place_room("table", Vector2i(31, 12), 2) == null and g.money == 50000.0 and g.rooms.all(func(r): return not Luxury.TYPES.has(r.type))
	rank_ok = rank_ok and g.lux.lock_tip(g, "spa").contains("Captain of Some Repute") and g.lux.refusal(g, "table").contains("Commodore of Cocktails")
	for goal in g.career.GOALS:      # sixteen anchors make a Captain of Some Repute, twenty-eight a Commodore
		if g.career.anchors() < 16:
			g.career.done[goal["id"]] = true
	rank_ok = rank_ok and g.career.rank() == 3 and g.lux.may_build(g, "spa") and not g.lux.may_build(g, "table")
	var spa = g.place_room("spa", Vector2i(27, 3), 0)
	rank_ok = rank_ok and spa != null and g.money == 50000.0 - 9000.0
	for goal in g.career.GOALS:
		if g.career.anchors() < 28:
			g.career.done[goal["id"]] = true
	rank_ok = rank_ok and g.career.rank() == 4 and g.lux.may_build(g, "table")
	var table = g.place_room("table", Vector2i(31, 12), 2)
	rank_ok = rank_ok and table != null and g.money == 50000.0 - 21000.0
	if spa == null or table == null:
		print("LUXURY TEST: FAIL  the test ship has no room for a Spa at (27, 3) and a Captain's Table at (31, 12)")
		return
	rank_ok = rank_ok and g.DEFS["spa"]["size"] == Vector2i(4, 3) and g.DEFS["table"]["size"] == Vector2i(5, 3) and g.STAFFED.has("spa") and g.STAFFED.has("table") and g.lux.aboard(g) and g.lux.spas == 1 and g.lux.tables == 1 \
		and Engineering.WEAR.has("spa") and Engineering.WEAR.has("table") and g.BUILD_ORDER.has("spa") and g.BUILD_ORDER.has("table") and not g.career_stats(false)["rooms"].has("spa")
	g.career = load("res://scripts/career.gd").new()
	g.lux.open_all = true

	# ---- the Spa: shut without a steward; then the cross and the queasy are put right, once a day, and the well-off go for pleasure
	g.lux.sail(g)
	var spa_ok: bool = not g.room_open(spa) and not g.lux.wants(g, cross) and float(cross.cooldown.get("spa", 0.0)) > 0.0 and spa.wanted > 0.0
	cross.cooldown.clear()
	while g.count_crew("steward") < 2:
		g.hire("steward")
	var stewards: Array = g.crew.filter(func(c): return c.role == "steward")
	spa.worker = stewards[0]
	var cash: float = g.money
	spa_ok = spa_ok and g.room_open(spa) and g.lux.wants(g, cross) and cross.need == "spa" and cross.room == spa
	test_visit(cross, spa, "spa")
	spa_ok = spa_ok and not cross.queasy and is_equal_approx(cross.happy, Luxury.SERENE) and cross.spa_day == g.day and is_equal_approx(g.money, cash + 40.0) and g.lux.v_spa == 1 and g.lux.v_calmed == 1 and spa.served == 1 and spa.wear > 0.0
	var mild = test_pax()      # merely out of sorts: the usual lift
	mild.happy = 49.0
	test_visit(mild, spa, "spa")
	spa_ok = spa_ok and is_equal_approx(mild.happy, 49.0 + Luxury.CALM) and g.lux.v_spa == 2 and g.lux.v_calmed == 2
	g.lux.v_spa = 1
	g.lux.v_calmed = 1
	g.lux.v_spa_take -= 40.0
	spa.served = 1
	cross.happy = 20.0
	cross.state = g.ST_IDLE
	spa_ok = spa_ok and not g.lux.wants(g, cross)      # one a day
	g.day = 2
	spa_ok = spa_ok and g.lux.wants(g, cross)
	g.day = 1
	var content = test_pax()      # an ordinary passenger in an ordinary mood has no business there
	g.pax.append(content)
	spa_ok = spa_ok and not g.lux.wants(g, content)
	var roller = test_pax()
	roller.type = "roller"
	roller.T = PaxTypes.get_type("roller")
	roller.needs["fun"] = 60.0
	g.pax.append(roller)
	cash = g.money
	spa_ok = spa_ok and g.lux.wants(g, roller)
	test_visit(roller, spa, "spa")
	spa_ok = spa_ok and is_equal_approx(roller.happy, 70.0 + Luxury.TREAT) and is_equal_approx(g.money, cash + 40.0 * float(roller.T["spend"])) and g.lux.v_spa == 2 and g.lux.v_calmed == 1 and roller.needs["fun"] == 100.0
	var hungry = test_pax()
	hungry.happy = 20.0
	hungry.needs["food"] = 35.0
	spa_ok = spa_ok and not g.lux.wants(g, hungry)      # first things first
	# A deck full of cross people does not descend on three couches: six may be in it, waiting or on their way, and the rest look again later.
	g.pax.clear()
	g.lux.bound_at = -1.0
	var went := 0
	for i in 20:
		var grump = test_pax()
		grump.happy = 10.0
		g.pax.append(grump)
		if g.lux.wants(g, grump):
			went += 1
		elif float(grump.cooldown.get("spa", 0.0)) <= 0.0:
			spa_ok = false
	spa_ok = spa_ok and went == 6 and g.lux.expected(g, spa) == 6
	g.day_t += 1.0      # counted afresh, and it is still six
	spa_ok = spa_ok and g.lux.expected(g, spa) == 6
	g.day_t -= 1.0
	g.pax.clear()
	var took_spa: float = g.lux.v_spa_take

	# ---- the Captain's Table: one sitting an evening on this ship, Suite guests first, then the purse, then the crossest
	g.pax.clear()
	var guests: Array = []
	for i in 12:
		var p = test_pax()
		p.happy = 60.0 + i
		p.state = g.ST_IDLE
		p.timer = 5.0
		guests.append(p)
		g.pax.append(p)
	for i in 2:      # two Suite guests, and one of the cabin passengers is a Penny-Pincher
		guests[10 + i].type = Suites.GUEST
		guests[10 + i].T = PaxTypes.get_type(Suites.GUEST)
	guests[0].type = "pincher"
	guests[0].T = PaxTypes.get_type("pincher")
	guests[9].ill = true
	g.day_t = 0.2 * g.DAY_LEN
	g.lux.tick(g)
	var table_ok: bool = not g.pax.any(func(p): return p.dine != null) and table.wanted == 0.0      # not yet
	g.day_t = 0.42 * g.DAY_LEN
	g.lux.tick(g)
	table_ok = table_ok and table.wanted > 0.0 and not g.pax.any(func(p): return p.dine != null)      # calls for its steward first
	g.day_t = 0.5 * g.DAY_LEN
	g.lux.tick(g)
	table_ok = table_ok and not g.pax.any(func(p): return p.dine != null)      # and does not sit without one
	table.worker = stewards[1]
	g.lux.tick(g)
	var asked: Array = g.pax.filter(func(p): return p.dine == table)
	table_ok = table_ok and asked.size() == 8 and asked.has(guests[10]) and asked.has(guests[11]) and not asked.has(guests[0]) and not asked.has(guests[9]) \
		and asked.has(guests[1]) and asked.has(guests[6]) and not asked.has(guests[7]) and not asked.has(guests[8]) and guests[1].timer == 0.0
	g.lux.tick(g)
	table_ok = table_ok and g.pax.filter(func(p): return p.dine == table).size() == 8      # asked once
	guests[10].needs["loo"] = 30.0      # the Captain can wait for a guest who is looking for the Toilets
	table_ok = table_ok and not g.lux.wants(g, guests[10]) and guests[10].dine == table
	guests[10].needs["loo"] = 100.0
	table_ok = table_ok and g.lux.wants(g, guests[10]) and guests[10].need == "dine" and guests[10].room == table
	if g.prov.units("food") < 10:
		g.prov.buy("food", "decent", 20, str(g.unlocked[0]))
	var food0: int = g.prov.units("food")
	cash = g.money
	guests[10].needs["food"] = 40.0
	test_visit(guests[10], table, "dine")
	var bill: float = g.money - cash
	table_ok = table_ok and guests[10].dine == null and guests[10].dined_day == g.day and guests[10].needs["food"] == 100.0 and guests[10].happy >= 70.0 + Luxury.DINE + Luxury.DINE_SUITE - 0.01 \
		and bill >= 60.0 * Suites.spend_mult() * 0.5 and g.lux.v_covers == 1 and g.lux.v_suite_covers == 1 and g.prov.units("food") == food0 - 1
	cash = g.money
	test_visit(guests[1], table, "dine")
	table_ok = table_ok and is_equal_approx(guests[1].happy - 61.0, guests[10].happy - 70.0 - Luxury.DINE_SUITE) and g.money - cash < bill and g.lux.v_covers == 2 and g.lux.v_suite_covers == 1
	g.day_t = 0.9 * g.DAY_LEN      # too late: an invitation not taken up lapses
	table_ok = table_ok and not g.lux.wants(g, guests[2]) and guests[2].dine == null
	g.day = 2
	g.day_t = 0.5 * g.DAY_LEN
	g.lux.tick(g)
	table_ok = table_ok and guests[10].dine == table and g.pax.filter(func(p): return p.dine == table).size() == 8      # and again tomorrow
	# With more than a hundred aboard, a second sitting: eight other people, asked a while after the first. With a hundred, nothing of the kind.
	var sit_why := ""
	var was_n: int = g.v_n
	var crowd: Array = []
	for i in 10:
		var p = test_pax()
		p.happy = 90.0
		p.state = g.ST_IDLE
		p.timer = 5.0
		crowd.append(p)
		g.pax.append(p)
	var early: Array = g.pax.filter(func(p): return p.dine == table)
	g.v_n = 100
	g.day_t = (0.5 + Luxury.SECOND_GAP + 0.01) * g.DAY_LEN
	g.lux.tick(g)
	if g.lux.sittings(g) != 1 or g.pax.filter(func(p): return p.dine == table).size() != 8 or g.lux.said_second:
		sit_why += " two sittings for a hundred"
	g.v_n = 101
	g.day_t = (0.5 + Luxury.SECOND_GAP - 0.01) * g.DAY_LEN
	g.lux.tick(g)
	if g.lux.sittings(g) != 2 or g.pax.filter(func(p): return p.dine == table).size() != 8:
		sit_why += " second cards too soon"
	g.day_t = (0.5 + Luxury.SECOND_GAP + 0.01) * g.DAY_LEN
	var waiter = table.worker
	table.worker = null
	table.wanted = 0.0
	g.lux.tick(g)
	if table.wanted <= 0.0 or g.pax.filter(func(p): return p.dine == table).size() != 8:
		sit_why += " sat without a steward"
	table.worker = waiter
	g.lux.tick(g)
	g.lux.tick(g)
	var both: Array = g.pax.filter(func(p): return p.dine == table)
	if both.size() != 16 or not early.all(func(p): return both.has(p)) or not g.lux.said_second:
		sit_why += " %d asked over two sittings" % both.size()
	g.day_t = 0.9 * g.DAY_LEN      # a card for the second sitting is good for a little longer
	if not g.lux.wants(g, crowd[0]) or crowd[0].room != table:
		sit_why += " second card refused"
	g.day_t = 0.05 * g.DAY_LEN      # coffee after midnight is still last night's dinner
	g.day = 3
	g.lux.leave(g, crowd[1], table)
	if crowd[1].dined_day != 2:
		sit_why += " dined on the wrong day"
	if not g.lux.report_line(g).contains("3 dinners in two sittings an evening, $") or not g.lux.sittings_words(g).contains("16 covers"):
		sit_why += " words"
	g.lux.v_covers -= 1
	g.day = 2
	g.day_t = 0.5 * g.DAY_LEN
	g.v_n = was_n
	for p in crowd:
		g.pax.erase(p)
	table_ok = table_ok and sit_why == ""
	var g100: float = float(g.lux.takings_guess(g, 100, 5, 0)["table"])
	var g101: float = float(g.lux.takings_guess(g, 101, 5, 0)["table"])
	table_ok = table_ok and g101 > g100 * 1.4 and g101 < g100 * 1.7

	# ---- the cruise: the report, the forecast, and the career totals
	var line: String = g.lux.report_line(g)
	var words_ok: bool = line.begins_with("Spa: 2 treatments, 1 of them to calm somebody down, $%d. Captain's Table: 2 dinners, $" % int(took_spa)) and line.ends_with("\n") \
		and g.lux.summary().begins_with("LUXURY: 1 Spa, 2 treatments (1 to calm)") and g.lux.stats(true) == {"spa_visits": 2, "covers": 2} and g.lux.stats(false) == {"spa_visits": 0, "covers": 0} \
		and g.room_tip("spa").contains("queasy") and g.room_tip("table").contains("Suite guests") and str(g.NEED_WORD.get("spa", "")) != "" and str(g.NEED_WORD.get("dine", "")) != ""
	var guess: Dictionary = g.lux.takings_guess(g, 80, 5, 4)
	var bare: Dictionary = g.lux.takings_guess(g, 80, 5, 0)
	var fc_ok: bool = float(guess["spa"]) > 0.0 and float(guess["table"]) > float(bare["table"]) and float(bare["table"]) > 0.0 and is_equal_approx(float(guess["total"]), float(guess["spa"]) + float(guess["table"])) \
		and float(g.lux.takings_guess(g, 0, 5, 0)["total"]) == 0.0
	g.phase = g.PH_PORT
	var fc1: Dictionary = g.forecast()
	fc_ok = fc_ok and float(fc1["luxury"]) > 0.0 and is_equal_approx(float(fc1["luxury"]), float(fc1["spa"]) + float(fc1["table"])) and float(fc1["income"]) > float(fc1["luxury"])
	var st: Dictionary = g.career_stats(true)
	var career_ok: bool = int(st["spa_visits"]) == 2 and int(st["covers"]) == 2
	g.career.record_cruise(st)
	career_ok = career_ok and g.career.t_spa == 2 and g.career.t_covers == 2

	# ---- the save file: the rooms and the totals come back, and a save from before there were any loads with none
	g.pax.clear()
	for r in g.rooms:
		r.inside.clear()
		r.queue.clear()
	var rooms_n: int = g.rooms.size()
	var data: Dictionary = g.save_data()
	var save_ok: bool = SaveGame.write(96, data) and int((data["career"] as Dictionary).get("t_spa", -1)) == 2 and int((data["career"] as Dictionary).get("t_covers", -1)) == 2
	g.demolish(spa)
	g.demolish(table)
	g.career.t_spa = 0
	g.career.t_covers = 0
	g.lux.open_all = false      # a save may hold what the rank would not let you build again
	save_ok = save_ok and not g.lux.aboard(g) and g.load_game(96) and g.count_rooms("spa") == 1 and g.count_rooms("table") == 1 and g.rooms.size() == rooms_n and g.lux.aboard(g) \
		and first_room("spa").rect == Rect2i(27, 3, 4, 3) and first_room("table").rect == Rect2i(31, 12, 5, 3) and g.career.t_spa == 2 and g.career.t_covers == 2
	var old: Dictionary = data.duplicate(true)
	old["rooms"] = (old["rooms"] as Array).filter(func(it): return not Luxury.TYPES.has(str(it["type"])))
	(old["career"] as Dictionary).erase("t_spa")
	(old["career"] as Dictionary).erase("t_covers")
	var old_ok: bool = SaveGame.write(96, old) and g.load_game(96) and g.count_rooms("spa") == 0 and g.count_rooms("table") == 0 and g.rooms.size() == rooms_n - 2 and not g.lux.aboard(g) \
		and g.career.t_spa == 0 and g.career.t_covers == 0 and g.career.goal_count() == 35 and g.career.rank_count() == 7
	var odd = load("res://scripts/career.gd").new()
	odd.load_state({"t_spa": "plenty", "t_covers": -3})
	old_ok = old_ok and odd.t_spa == 0 and odd.t_covers == 0
	SaveGame.remove(96)

	# ---- the awkward cases: two of each, a guest who calls at the Toilets first, an empty larder, no steward, the bulldozer in the middle of dinner, and no saving at sea
	g.phase = g.PH_SEA
	g.day = 3
	g.day_t = 0.5 * g.DAY_LEN
	g.lux.open_all = true
	g.lux.sail(g)
	var spa_a = g.place_room("spa", Vector2i(27, 3), 0, true)
	var spa_b = g.place_room("spa", Vector2i(18, 13), 2, true)
	var tab_a = g.place_room("table", Vector2i(31, 12), 2, true)
	var tab_b = g.place_room("table", Vector2i(24, 14), 2, true)
	var edge_ok: bool = spa_a != null and spa_b != null and tab_a != null and tab_b != null and g.lux.aboard(g) and g.lux.spas == 2 and g.lux.tables == 2
	var edge_why := ""
	if edge_ok:
		while g.count_crew("steward") < 4:
			g.hire("steward")
		var four: Array = g.crew.filter(func(c): return c.role == "steward")
		spa_a.worker = four[0]
		spa_b.worker = four[1]
		tab_a.worker = four[2]
		tab_b.worker = four[3]
		# Two Captain's Tables: eight cards from each, to sixteen different people.
		var diners: Array = []
		for i in 20:
			var p = test_pax()
			p.state = g.ST_IDLE
			p.timer = 5.0
			p.happy = 50.0 + i
			diners.append(p)
			g.pax.append(p)
		g.lux.tick(g)
		var at_a: Array = diners.filter(func(p): return p.dine == tab_a)
		var at_b: Array = diners.filter(func(p): return p.dine == tab_b)
		if not (at_a.size() == 8 and at_b.size() == 8 and g.lux.said_dinner):
			edge_why += " two tables (%d and %d asked)" % [at_a.size(), at_b.size()]
		# A guest who could do with the Toilets calls there on the way, card in hand; then goes in, and is not bored on the way or after.
		var first = at_a[0]
		first.needs["loo"] = Luxury.FRESHEN - 10.0
		if not (g.lux.wants(g, first) and first.need == "loo" and first.room != null and first.room.type == "toilet" and first.dine == tab_a):
			edge_why += " the Toilets first"
		first.state = g.ST_IDLE
		first.room = null
		first.need = ""
		first.needs["loo"] = 100.0
		first.needs["fun"] = 10.0
		first.needs["rest"] = 50.0
		if not (g.lux.wants(g, first) and first.need == "dine" and first.room == tab_a and is_equal_approx(first.needs["fun"], Luxury.DRESSING)):
			edge_why += " then dinner"
		test_visit(first, tab_a, "dine")
		if not (is_equal_approx(first.needs["fun"], Luxury.DRESSING + Luxury.TABLE_FUN) and is_equal_approx(first.needs["rest"], 50.0 + Luxury.TABLE_REST) and first.needs["food"] == 100.0):
			edge_why += " an evening out"
		# An empty larder: an apology, no bill, and the guest thinks less of the ship. It still counts as a dinner sat through.
		for tier in (g.prov.stock.get("food", {}) as Dictionary).keys():
			g.prov.stock["food"][tier] = 0
		var second = at_a[1]
		var mood0: float = second.happy
		var covers0: int = g.lux.v_covers
		cash = g.money
		test_visit(second, tab_a, "dine")
		if not (g.prov.units("food") == 0 and is_equal_approx(g.money, cash) and second.happy < mood0 and g.lux.v_covers == covers0 + 1 and second.dined_day == g.day and int(g.complaints.get("The Captain's Table served an apology", 0)) >= 1):
			edge_why += " empty larder"
		# The bulldozer in the middle of dinner: whoever is at the table, or on the way to it, is turned out and thinks again; half the price comes back.
		var seated = at_b[0]
		var coming = at_b[1]
		seated.room = tab_b
		seated.need = "dine"
		seated.state = g.ST_INSIDE
		tab_b.inside.append(seated)
		var set_off: bool = g.lux.wants(g, coming) and coming.state == g.ST_WALK and coming.room == tab_b
		cash = g.money
		g.demolish(tab_b)
		g.step_walk(coming, 0.1)
		var turned_out: bool = tab_b.dead and g.lux.aboard(g) and g.lux.tables == 1 and seated.state == g.ST_IDLE and coming.state == g.ST_IDLE and is_equal_approx(g.money, cash + 6000.0)
		for p in [seated, coming]:
			p.timer = 0.0
			g.decide(p)
			turned_out = turned_out and p.dine == null and p.need != "dine" and not (p.state == g.ST_WALK and p.room == tab_b)
		g.lux.tick(g)
		if not (set_off and turned_out and at_b.all(func(p): return p.dine == null or p == seated or p == coming or not g.lux.wants(g, p))):
			edge_why += " table pulled down"
		# No steward by last orders: no dinner, and the tannoy owns up, once.
		g.lux.asked.clear()
		tab_a.worker = null
		g.day_t = (Luxury.LAST_ORDERS - 0.01) * g.DAY_LEN
		g.lux.tick(g)
		if not (g.lux.said_shut and tab_a.wanted > 0.0 and not g.lux.asked.has(tab_a)):
			edge_why += " no steward"
		g.day_t = 0.3 * g.DAY_LEN
		# Two Spas: a deck of cross people fills both, six bound for each, and nobody queues at one while the other stands empty.
		g.pax.clear()
		g.lux.bound_at = -1.0
		var off := 0
		var grumps: Array = []
		for i in 20:
			var grump = test_pax()
			grump.happy = 10.0
			g.pax.append(grump)
			grumps.append(grump)
			if g.lux.wants(g, grump):
				off += 1
		if not (off == 12 and g.lux.expected(g, spa_a) == 6 and g.lux.expected(g, spa_b) == 6):
			edge_why += " two spas (%d set off, %d and %d)" % [off, g.lux.expected(g, spa_a), g.lux.expected(g, spa_b)]
		# And the bulldozer in the middle of a treatment.
		var couch = grumps.filter(func(p): return p.room == spa_a)[0]
		var walker = grumps.filter(func(p): return p.room == spa_a)[1]
		couch.state = g.ST_INSIDE
		spa_a.inside.append(couch)
		g.demolish(spa_a)
		g.step_walk(walker, 0.1)
		var spa_gone: bool = spa_a.dead and g.lux.aboard(g) and g.lux.spas == 1 and couch.state == g.ST_IDLE and walker.state == g.ST_IDLE and couch.spa_day != g.day
		g.day_t += 1.0
		for p in [couch, walker]:
			p.timer = 0.0
			p.cooldown.clear()
			g.decide(p)
			spa_gone = spa_gone and p.need != "spa" and not (p.state == g.ST_WALK and p.room == spa_a)
		if not (spa_gone and g.lux.expected(g, spa_b) <= 6):
			edge_why += " spa pulled down"
		# The purser does the books in port: there is no save in the middle of a sitting to come back to.
		if g.save_game(96) or SaveGame.exists(96):
			edge_why += " saved at sea"
		g.pax.clear()
		for r in [spa_b, tab_a]:
			r.inside.clear()
			r.queue.clear()
			g.demolish(r)
		edge_ok = edge_why == "" and not g.lux.aboard(g)
	g.phase = g.PH_PORT

	# ---- "The ship wants": what a headcount wants of the rooms people queue for, and what is short
	var w40: Dictionary = Forecast.wants_for(40, true)
	var w200: Dictionary = Forecast.wants_for(200, true)
	var wants_ok: bool = w40 == {"buffet": 2, "toilet": 3, "fun": 40, "desk": 1, "shop": 1} and w200 == {"buffet": 8, "toilet": 14, "fun": 200, "desk": 3, "shop": 3} \
		and int(Forecast.wants_for(200, false)["desk"]) == 0 and int(Forecast.wants_for(0, true)["buffet"]) == 0
	var have: Dictionary = Forecast.ship_has(g)
	wants_ok = wants_ok and int(have["buffet"]) == g.count_rooms("buffet") and int(have["toilet"]) == g.count_rooms("toilet") and int(have["shop"]) == g.count_rooms("shop") + g.count_rooms("boutique") \
		and int(have["fun"]) == int(floor(11.8125 * g.count_rooms("bar") + 18.5625 * g.count_rooms("pool") + 74.375 * g.count_rooms("theatre") + 20.0 * g.count_rooms("casino"))) \
		and is_equal_approx(Forecast.amuses(g, "theatre"), 74.375) and Forecast.amuses(g, "buffet") == 0.0 and Forecast.amuses(g, "spa") == 0.0
	var few: Dictionary = Forecast.wants(g, 1)
	var many: Dictionary = Forecast.wants(g, 400)
	wants_ok = wants_ok and bool(few["ok"]) and str(few["text"]) == "Nothing more for 1 aboard" and not bool(many["ok"]) and str(many["text"]).begins_with("Buffets %d of 16, " % g.count_rooms("buffet")) \
		and str(many["text"]).ends_with(", for 400 aboard") and str(many["text"]).contains("things to do for %d of 400" % int(have["fun"])) and str(many["text"]).contains("shops %d of 5" % int(have["shop"])) == (int(have["shop"]) > 0) \
		and (many["short"] as Array).size() == 3 + (1 if int(have["desk"]) > 0 else 0) + (1 if int(have["shop"]) > 0 else 0) and str(many["text"]).contains("Tour Desks") == (int(have["desk"]) > 0)
	# A ship with no Tour Desk and no shop has no queue at either: the row leaves them be. One of each for 400 is another matter.
	var queued: Array = g.rooms.filter(func(r): return r.type == "desk" or r.type == "shop" or r.type == "boutique")
	for r in queued:
		g.rooms.erase(r)
	wants_ok = wants_ok and not str(Forecast.wants(g, 400)["text"]).contains("Tour Desk") and not str(Forecast.wants(g, 400)["text"]).contains("shop") and (Forecast.wants(g, 400)["short"] as Array).size() == 3
	for r in queued:
		g.rooms.append(r)

	# ---- excursion seats: what the brochure lists for a ship of forty or fewer, and more in proportion past that
	var seats_ok: bool = Excursions.seats_for(12, 1) == 12 and Excursions.seats_for(12, 40) == 12 and Excursions.seats_for(12, 41) == 13 and Excursions.seats_for(12, 80) == 24 and Excursions.seats_for(12, 200) == 60 and Excursions.seats_for(10, 72) == 18
	var port: String = str(g.unlocked[0])
	for id in g.unlocked:
		if not g.exc.all_for(str(id)).is_empty():
			port = str(id)
			break
	var keep_carried: int = g.exc.carried
	var keep_tender: Dictionary = g.exc.tender
	g.exc.fit({}, 40)
	var small: Array = g.exc.all_for(port).map(func(e): return int(e["capacity"]))
	g.exc.fit({}, 0)
	seats_ok = seats_ok and small == g.exc.all_for(port).map(func(e): return int(e["capacity"])) and not small.is_empty()
	g.exc.fit({}, 200)
	var big: Array = g.exc.all_for(port).map(func(e): return int(e["capacity"]))
	g.exc.fit({port: true}, 200)
	var boats: Array = g.exc.all_for(port).map(func(e): return int(e["capacity"]))
	for i in small.size():
		seats_ok = seats_ok and big[i] == small[i] * 5 and boats[i] == maxi(1, int(floor(big[i] * Ports.TENDER_SEATS)))
	g.exc.fit(keep_tender, keep_carried)

	g.phase = was[0]
	g.autotest = was[1]
	g.money = was[2]
	g.day = was[3]
	g.day_t = was[4]
	g.career = was[5]
	g.lux.open_all = was[6]
	g.reputation = was[7]
	g.voyage = was[8]
	g.wear_on = was[9]
	for r in g.rooms:
		r.wear = 0.0
	g.lux.sail(g)
	print("LUXURY TEST: ", "PASS" if none_ok and rank_ok and spa_ok and table_ok and words_ok and fc_ok and career_ok and save_ok and old_ok and edge_ok and wants_ok and seats_ok else "FAIL",
		"  neither aboard ", none_ok, ", rank ", rank_ok, ", spa ", spa_ok, ", captain's table ", table_ok, sit_why, " (", asked.size(), " asked, a Suite guest's bill $", snappedf(bill, 0.01), "), words ", words_ok, ", forecast ", fc_ok,
		" ($", int(guess["spa"]), " and $", int(guess["table"]), " for 80 over 5 days), career totals ", career_ok, ", saved ", save_ok, ", old save ", old_ok, ", awkward cases ", edge_ok, edge_why, ", the ship wants ", wants_ok, ", excursion seats ", seats_ok, " (", small, " -> ", big, " -> ", boats, ")")
