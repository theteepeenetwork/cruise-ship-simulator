extends RefCounted
# Cruise Shipulator - the self-test for the next ship: what each hull does differently, the handover, the copy written
# before it, and the Hall of Ships.
#
# Run last of all by `--autotest --savetest` (scripts/selftests.gd), on the real test ship, which it leaves changed.
# Its files go in a folder of their own, which it empties. Three lines, each ending in PASS or FAIL.

const Advice = preload("res://scripts/advice.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Forecast = preload("res://scripts/forecast.gd")
const Hulls = preload("res://scripts/hulls.gd")
const Ports = preload("res://scripts/ports.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const Seats = preload("res://scripts/seats.gd")

const FOLDER := "user://halltest"

var g
var why := ""


func note(ok: bool, what: String) -> bool:
	if not ok:
		why += " [" + what + "]"
	return ok


func run(game) -> void:
	g = game
	var stem: String = SaveGame.stem
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	SaveGame.stem = FOLDER + "/save_"
	sweep()
	g.phase = g.PH_PORT
	g.hall.on = true
	hulls()
	handover()
	hall()
	sweep()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FOLDER))
	SaveGame.stem = stem


func sweep() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for f in dir.get_files():
			dir.remove(f)
		for f in dir.get_directories():
			dir.remove(f)


func become(id: String) -> void:
	# The same ship on another hull, for the sums.
	g.hull = id
	Hulls.fit(g.refit, id)
	g.advice.cached_at = -1.0


# ---------------------------------------------------------------- what each hull does differently
func hulls() -> void:
	why = ""
	var ok := true
	g.gazette.stars = 2
	g.stops = ["sangria_sands"]
	g.reputation = 60.0
	g.demand = 0.8
	become("")
	var fare: float = g.quote_ticket()
	var fuel: float = g.fuel_per_bed()
	var fill: float = g.fill()
	var seats_top: int = g.refit.max_level("lifeboats")
	ok = note(Hulls.num(g, "fare") == 1.0 and Hulls.can(g, "second_deck") and not Hulls.sea_legs(g) and Hulls.draw(g) == 1.0 and Hulls.pays_berths(g), "the first ship is plain") and ok
	for id in Hulls.FOR_SALE:
		var h: Dictionary = Hulls.find(id)
		ok = note((h["gives"] as Array).size() == 2 and (h["takes"] as Array).size() >= 2 and (h["takes"] as Array).size() <= 3 and str(h["line"]) != "", "%s has her words" % id) and ok

	become("duchess")
	ok = note(is_equal_approx(g.quote_ticket(), fare * 1.25) and is_equal_approx(g.fuel_per_bed(), fuel) and is_equal_approx(g.fill(), fill), "the Duchess's fares") and ok
	ok = note(int(g.refit.value_at("lifeboats", g.refit.max_level("lifeboats"))) == 110 and Advice.most_seats(g) == 110, "her seats stop at 110") and ok
	var level_was: int = g.refit.level("lifeboats")
	g.refit.set_level("lifeboats", 9)
	ok = note(g.refit.level("lifeboats") == 3 and g.refit.capped("lifeboats") and g.refit.next_cost("lifeboats") < 0.0 and Seats.more(g) == "This hull takes no more lifeboats.", "and no more are sold: level %d" % g.refit.level("lifeboats")) and ok
	g.open_refit()
	ok = note(str(g.refit_panel.rows["lifeboats"]["next"].text).contains("Duchess") and g.refit_panel.rows["lifeboats"]["buy"].disabled, "the Dry Dock's card says why") and ok
	g.refit_panel.close()
	g.refit.set_level("lifeboats", level_was)
	var had: bool = g.upper_deck
	var purse: float = g.money
	g.upper_deck = false
	g.money = 90000.0
	g.deck_ask = true
	g.deck_button()
	g.deck_button()
	ok = note(not g.upper_deck and g.money == 90000.0, "no second deck at any price") and ok
	g.menu.set_open("view")
	g.menu.refresh(0.0)
	ok = note(g.menu.viewb["deck"].locked and str(g.menu.viewb["deck"].tip).contains("Duchess"), "the View shelf says so") and ok
	g.menu.set_open("")
	g.refit.set_level("hull", 1)
	var more: Dictionary = g.advice.more_deck(g, "wants", "Bar")
	g.refit.set_level("hull", 9)
	ok = note((more.is_empty() or str(more["do"][0]) == "refit") and g.advice.more_deck(g, "wants", "Bar").is_empty(), "the Purser never sends her to the yard for one: %s" % str(more)) and ok
	become("")
	ok = note(str(g.advice.more_deck(g, "wants", "Bar").get("do", [""])[0]) == "deck", "but does the first ship") and ok
	g.upper_deck = had
	g.money = purse

	become("grimsby")
	ok = note(is_equal_approx(g.fuel_per_bed(), fuel * 1.5) and is_equal_approx(g.quote_ticket(), fare), "Grimsby's fuel") and ok
	var room = null
	for r in g.rooms:
		if Engineering.wears(r.type):
			room = r
	if room != null:
		room.wear = 0.0
		Engineering.use(room)
		var plain: float = room.wear
		room.wear = 0.0
		Engineering.use(room, Hulls.num(g, "wear"))
		ok = note(is_equal_approx(room.wear, plain * 1.5), "and her wear") and ok
		room.wear = 0.0
	# ---- rooms that wear faster want more engineers, and the Purser counts for that
	ok = note(is_equal_approx(Hulls.engineer_beds(g, Advice.BEDS_AT_MOST), Advice.BEDS_AT_MOST / 1.5) and str(Hulls.find("grimsby")["takes"][0]).contains("half as fast again"), "more engineers for her, and words that match the sum") and ok

	become("")
	ok = note(Hulls.engineer_beds(g, Advice.BEDS_AT_MOST) == Advice.BEDS_AT_MOST and Hulls.fun(g, "pool") == 1.0, "as many engineers and as much Pool as ever on the first ship") and ok
	var swim: float = Forecast.amuses(g, "pool")
	var bar: float = Forecast.amuses(g, "bar")
	var all_aboard: Array = g.career.goals_view(g.career_stats(false)).filter(func(v): return v["barred"])
	become("duchess")
	var shut_out: Array = g.career.goals_view(g.career_stats(false)).filter(func(v): return v["barred"] and not v["done"]).map(func(v): return v["id"])
	ok = note(all_aboard.is_empty() and shut_out == ["full_muster"], "200 aboard is not asked of a hull that seats 110: %s" % str(shut_out)) and ok
	become("reluctant")
	ok = note(is_equal_approx(Forecast.amuses(g, "pool"), swim * 0.5) and is_equal_approx(Forecast.amuses(g, "bar"), bar), "half the fun in her Pools, and all of it in her Bars") and ok
	ok = note(is_equal_approx(g.quote_ticket(), fare * 0.9), "and her fares a tenth lower") and ok
	var named: Array = Advice.worth_naming(g)
	become("")
	ok = note(not named.has("pool") and named.has("theatre") and Advice.worth_naming(g).has("pool"), "so the Purser names a Theatre: %s" % str(named)) and ok
	become("reluctant")
	ok = note(is_equal_approx(g.fill(), fill * 0.75) and is_equal_approx(Hulls.draw_of("reluctant", ["sangria_sands", "nippy_haven"]), 0.875) and Hulls.draw_of("reluctant", []) == 1.0, "Reluctant and the tropics") and ok
	ok = note(Ports.berth_fee("nippy_haven", 40, 0, Hulls.text(g, "free_region")) == 0.0 and Ports.berth_fee("nippy_haven", 40, 0) == 650.0 and Ports.berth_fee("sangria_sands", 40, 0, "fjords") > 0.0, "free fjords") and ok
	var w = g.weather
	var w_on: bool = w.on
	w.on = true
	ok = note(Hulls.sea_legs(g) and w.queasy_share(g, w.STORM) == 0.0 and w.toll(g, w.STORM, 40, 40, 20000.0)["now"] == 0.0 if w.has_method("toll") and w.get_method_argument_count("toll") == 5 else w.queasy_share(g, w.STORM) == 0.0, "rough seas turn nobody green") and ok
	w.on = w_on
	ok = note(not g.season.fits(g, g.season.find("net")) and g.refit.text_at("stabilisers", 1).find(",") < 0, "no net wanted") and ok
	g.stops = ["nippy_haven"]
	ok = note(not Hulls.pays_berths(g), "nothing for a Harbour Pilot to say") and ok
	g.stops = ["sangria_sands"]
	g.money = 60000.0
	var waters: Dictionary = g.advice.rule(g, "waters")
	ok = note(not waters.is_empty() and str(Ports.get_port(str(waters["do"][1]))["region"]) != "tropics", "the Purser names other waters: %s" % str(waters)) and ok
	become("")
	ok = note(g.advice.rule(g, "waters").is_empty(), "and none to a ship that sells anywhere") and ok
	ok = note(g.refit.max_level("lifeboats") == seats_top and is_equal_approx(g.quote_ticket(), fare), "and the first ship is as she was") and ok
	print("HULL TEST: ", "PASS" if ok else "FAIL", "  three hulls, one table", why)


# ---------------------------------------------------------------- the handover
func career_words() -> String:
	return JSON.stringify([g.career.save_state(), g.career.rank(), g.season.pennants, g.unlocked])


func differs(a: String, b: String) -> String:
	# Where two of those part company, in a few words, for the line that says FAIL.
	if a == b:
		return ""
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return "%s | %s" % [a.substr(maxi(0, i - 60), 110), b.substr(maxi(0, i - 60), 110)]


func whole() -> String:
	# Everything a save holds. The people on the quay by name: what the papers of one who has never been read are filled in with depends on when.
	var d: Dictionary = g.save_data()
	d["applicants"] = (d["applicants"] as Array).map(func(a): return a["name"])
	return JSON.stringify(JSON.parse_string(JSON.stringify(d)))


func names() -> Array:
	return g.crew.map(func(c): return "%s/%s/%d/%d/%s" % [c.name, c.role, c.trips, int(c.wage), c.trait_id])


func handover() -> void:
	why = ""
	var page = g.hall.page
	g.hall.load_state({})
	g.gazette.on = true
	g.gazette.stars = 3
	g.money = 900000.0
	g.voyage = 34
	g.season.pennants = ["tour", "dry"]
	g.season.card = ""
	g.unlocked = ["port_sunburn", "flipflop_cay", "sangria_sands", "nippy_haven", "toga_major"]
	g.career.done["maiden"] = true
	while g.crew.size() < 5:
		g.hire("steward")
	for i in 3:
		g.crew[i].trips = 4 + i
		g.crew[i].wage = 66.0
	# ---- not on three stars, not on a dollar short, not at sea
	var gate := note(not g.hall.ready(g) and g.hall.block_reason(g) == "Needs four stars" and g.hall.hand_over(g, "duchess", g.crew.slice(0, 3)) != "", "three stars are not enough")
	g.gazette.stars = 5
	g.money = 749999.0
	gate = note(not g.hall.ready(g) and g.hall.block_reason(g) == "$1 short" and g.hall.hand_over(g, "duchess", g.crew.slice(0, 3)) != "", "a dollar short: %s" % g.hall.block_reason(g)) and gate
	g.money = 900000.0
	g.phase = g.PH_SEA
	gate = note(not g.hall.ready(g) and g.hall.hand_over(g, "duchess", g.crew.slice(0, 3)) != "", "not at sea") and gate
	g.phase = g.PH_PORT
	gate = note(g.hall.ready(g) and g.hall.hand_over(g, "duchess", g.crew.slice(0, 2)) != "" and g.hall.hand_over(g, "duchess", [g.crew[0], g.crew[0], g.crew[1]]) != "" and g.hall.hand_over(g, "titanic", g.crew.slice(0, 3)) != "" and g.hall.hand_over(g, "", g.crew.slice(0, 3)) != "", "three different people, and a hull that exists") and gate
	gate = note(SaveGame.kept().is_empty() and g.hull == "" and g.money == 900000.0 and g.hall.ships.is_empty(), "and nothing was written or changed") and gate

	# ---- a copy that cannot be written: nothing is handed over
	var before: String = whole()
	var block: String = SaveGame.path(SaveGame.KEPT) + ".tmp"      # a folder where the copy's file wants to be: the disk says no
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(block))
	var failed: String = g.hall.hand_over(g, "duchess", g.crew.slice(0, 3))
	var fail_ok := note(failed.contains("copy") and failed.contains("nothing has been handed over") and whole() == before and SaveGame.kept().is_empty() and g.hall.ships.is_empty(), "a failed copy changes nothing: %s" % failed)
	g.open_refit()      # and the page says so, and stays where it is
	g.refit_panel.show_page(2)
	page.choose("duchess")
	for c in g.crew.slice(0, 3):
		page.pick(c)
	page.btn_retire.pressed.emit()
	fail_ok = note(page.ask.visible, "the second question") and fail_ok
	page.btn_yes.pressed.emit()
	fail_ok = note(g.hull == "" and page.sheet.visible and page.lbl_problem.text.contains("could not be written") and whole() == before, "the page says why") and fail_ok
	DirAccess.remove_absolute(ProjectSettings.globalize_path(block))
	g.refit_panel.close()

	# ---- the real thing, by its buttons: one yes is not enough
	g.open_refit()
	g.refit_panel.show_page(2)
	var ask_ok := note(page.shelf.visible and not page.sheet.visible and not page.cards["duchess"]["btn"].disabled, "three hulls on show")
	page.cards["duchess"]["btn"].pressed.emit()
	ask_ok = note(page.sheet.visible and page.btn_retire.disabled, "the handover sheet, and nobody picked yet") and ask_ok
	var who: Array = g.crew.slice(0, 3)
	for c in who:
		page.hand_buttons[c].pressed.emit()
	page.hand_buttons[g.crew[3]].pressed.emit()      # a fourth is not taken
	ask_ok = note(page.picked == who and not page.btn_retire.disabled and page.lbl_comes.text.contains("$20,000") and page.lbl_stays.text.contains("till"), "three picked, both lists written") and ask_ok
	page.btn_retire.pressed.emit()
	ask_ok = note(page.ask.visible and g.hull == "" and SaveGame.kept().is_empty(), "the first yes does nothing by itself") and ask_ok
	page.btn_no.pressed.emit()
	ask_ok = note(not page.ask.visible and g.hull == "" and whole() == before, "and no is no") and ask_ok
	var career_was: String = career_words()
	var people: Array = names().slice(0, 3)
	g.hall.best = 88.4
	g.hall.most = 5
	before = whole()
	page.btn_retire.pressed.emit()
	page.btn_yes.pressed.emit()
	var done_ok := note(g.hull == "duchess" and g.money == 20000.0 and g.voyage == 0 and g.rooms.is_empty() and not g.upper_deck and g.phase == g.PH_PORT and not g.refit_panel.visible, "the Duchess, $20,000 and an empty deck")
	done_ok = note(career_words() == career_was, "rank, goals, pennants and berthing rights as they were: %s" % differs(career_words(), career_was)) and done_ok
	done_ok = note(names() == people, "and the three: %s" % str(names())) and done_ok
	done_ok = note(is_equal_approx(g.reputation, 75.0) and g.hall.gift and g.gazette.stars == 1 and g.follies.count() == 0 and g.refit.spent() == 0.0 and g.refit.max_level("lifeboats") == 3 and g.season.card == "" and not g.charters.taken, "70 reputation, five more for the five stars, and nothing else: %.1f" % g.reputation) and done_ok
	var old: Dictionary = g.hall.ships[0]
	done_ok = note(g.hall.ships.size() == 1 and str(old["hull"]) == "" and is_equal_approx(float(old["rating"]), 88.4) and int(old["stars"]) == 5 and int(old["cruises"]) == 34 and old["pennants"] == ["tour", "dry"] and int(old["copy"]) == SaveGame.KEPT, "she is in the Hall: %s" % str(old)) and done_ok

	# ---- the new ship saves and loads
	var ship: String = whole()
	var kept_ok := note(SaveGame.write(94, g.save_data()) and g.load_game(94) and whole() == ship, "retire, save, load: all as it was: %s" % differs(whole(), ship))
	# ---- the copy is not to be written over
	kept_ok = note(SaveGame.kept() == [SaveGame.KEPT] and SaveGame.path(SaveGame.KEPT) == FOLDER + "/retired_1.json" and not SaveGame.write(SaveGame.KEPT, g.save_data()), "nothing writes over the copy") and kept_ok
	# ---- a second time: three stars will do, two will not, and the five points are not given twice
	g.hall.record(g)
	g.gazette.stars = 2
	g.money = 750000.0
	g.voyage = 29
	kept_ok = note(g.hall.block_reason(g) == "Needs three stars" and not g.hall.ready(g) and g.hall.hand_over(g, "grimsby", g.crew.slice(0, 3)) != "" and g.hull == "duchess", "two stars are not enough for the second ship") and kept_ok
	g.gazette.stars = 3
	while g.crew.size() < 4:
		g.hire("steward")
	kept_ok = note(not g.hall.offers(g).has("duchess") and g.hall.offers(g).size() == 2 and g.hall.hand_over(g, "grimsby", [g.crew[0], g.crew[1], g.crew[3]]) == "", "and again, to another") and kept_ok
	kept_ok = note(g.hull == "grimsby" and g.reputation == 60.0 and g.upper_deck and g.lifts.size() == 2 and g.stairs.size() == 4 and g.hall.ships.size() == 2 and SaveGame.kept() == [SaveGame.KEPT, SaveGame.KEPT + 1] and int(g.hall.stats(g)["hulls_sailed"]) == 2 and (g.hall.ships[1]["pennants"] as Array).is_empty(), "Grimsby, her deck and two lifts; a second copy beside the first; and the Duchess won no pennants of her own") and kept_ok
	# ---- and the first ship is still there, from the Ship's Log
	g.open_menu()
	var row = g.hall.log_row
	kept_ok = note(row.visible and row.slots.size() == 2 and str(row.lbl.text).contains("Duchess") and row.btn_older.visible, "both in the Ship's Log: %s" % row.lbl.text) and kept_ok
	row.btn_older.pressed.emit()
	kept_ok = note(str(row.lbl.text).contains("Adequate"), "the first one: %s" % row.lbl.text) and kept_ok
	row.btn_load.pressed.emit()
	kept_ok = note(g.hull == "grimsby" and str(row.btn_load.text).begins_with("Sure"), "asked twice") and kept_ok
	row.btn_load.pressed.emit()
	kept_ok = note(g.hull == "" and not g.menu_bg.visible and whole() == before and g.hall.ships.is_empty(), "and she is back, to the last cushion: %s" % differs(whole(), before)) and kept_ok
	SaveGame.remove(94)
	# ---- a copy somebody has deleted: its number is not given to another ship, and the Hall stops promising it
	g.load_game(SaveGame.KEPT + 1)
	SaveGame.remove(SaveGame.KEPT)
	g.gazette.stars = 3
	g.money = 750000.0
	SaveGame.remove(SaveGame.KEPT + 1)
	var short: Array = g.crew.slice(0, 1)      # and with one of the crew left, she brings the one
	g.crew = short
	var gap_ok := note(g.hall.hands_wanted(g) == 1 and str(g.hall.comes(g)).contains("The one crew member") and g.hall.hand_over(g, "reluctant", short) == "" and g.crew.size() == 1, "one hand is all she has, and she brings it")
	gap_ok = note(int(g.hall.ships[-1]["copy"]) == SaveGame.KEPT + 1 and SaveGame.kept() == [SaveGame.KEPT + 1], "copy 2 after a copy 1 the Hall remembers: %s" % str(SaveGame.kept())) and gap_ok
	# ---- the autosave's file is blocked: she is handed over, copy and all, and told to save
	g.gazette.stars = 3
	g.money = 750000.0
	var trying: bool = g.autotest
	g.autotest = false
	var stuck: String = SaveGame.path(0) + ".tmp"
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(stuck))
	gap_ok = note(g.hall.hand_over(g, "duchess", g.crew.slice(0, 1)) == "" and str(g.tannoy.queue if "queue" in g.tannoy else g.lbl_tannoy.text).contains("autosave could not be written"), "a failed autosave is owned up to") and gap_ok
	DirAccess.remove_absolute(ProjectSettings.globalize_path(stuck))
	g.autotest = trying
	print("HANDOVER TEST: ", "PASS" if gate and fail_ok and ask_ok and done_ok and kept_ok and gap_ok else "FAIL", "  gate ", gate, ", failed copy ", fail_ok, ", asked twice ", ask_ok, ", handed over ", done_ok, ", copies ", kept_ok, ", gaps ", gap_ok, why)


# ---------------------------------------------------------------- the Hall, the advice and old saves
func hall() -> void:
	why = ""
	# ---- a save from before there were hulls is the first ship, with nobody retired
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.save_data()))
	d.erase("hull")
	d.erase("hall")
	d["career"]["best"] = {"rating": 91.0}
	g.load_data(d)
	var ok := note(g.hull == "" and g.hall.ships.is_empty() and not g.hall.gift and is_equal_approx(float(g.hall.entry(g)["rating"]), 91.0) and g.refit.max_level("lifeboats") > 3, "an old save: the first ship, and her best from the career's file")
	d["hull"] = "titanic"
	d["hall"] = {"ships": ["x", {"hull": 7, "rating": "lots", "stars": 99, "copy": -4}], "best": "high", "gift": 1, "had": "none"}
	g.load_data(d)
	ok = note(g.hull == "" and g.hall.ships.size() == 1 and int(g.hall.ships[0]["stars"]) == 5 and int(g.hall.ships[0]["copy"]) == 0 and not g.hall.gift, "rubbish is shrugged off") and ok
	# ---- the walls, a full one and one over
	g.hall.ships = []
	for i in 7:
		g.hall.ships.append({"hull": ["", "duchess", "grimsby", "reluctant"][i % 4], "rating": 70.0 + i, "stars": 1 + i % 5, "cruises": 20 + i, "seats": 110, "pennants": ["tour", "cold", "dry", "skeleton", "people", "quiet", "shipshape", "net"] if i == 6 else [], "copy": 0})
	g.hall.panel.open()
	ok = note(g.hall.panel.visible and g.modal_open() and g.open_panel_name() == "hall" and g.hall.panel.wall == 1 and g.hall.panel.btn_prev.visible and not g.hall.panel.btn_prev.disabled, "seven ships and the one afloat are two walls") and ok
	g.hall.panel.btn_prev.pressed.emit()
	ok = note(g.hall.panel.wall == 0 and g.hall.panel.btn_prev.disabled, "the first wall") and ok
	g.hall.panel.btn_close.pressed.emit()
	ok = note(not g.hall.panel.visible, "and out again") and ok
	# ---- the Purser: named last, optional, dropped when he has said it, and never on three stars
	var adv = g.advice
	adv.said = {}
	g.refit.max_all()
	g.apply_refit()
	g.phase = g.PH_PORT
	g.gazette.stars = 5
	g.money = 800000.0
	g.voyage = 40
	var a: Dictionary = adv.rule(g, "command")
	ok = note(Advice.ORDER[-1] == "command" and not a.is_empty() and str(a["why"]).begins_with("Optional") and str(a["why"]).contains("stays with her") and str(a["open"]) == "command", "the Purser may name it: %s" % str(a.get("why", ""))) and ok
	g.gazette.stars = 2
	ok = note(adv.rule(g, "command").is_empty(), "not on two stars") and ok
	g.gazette.stars = 3
	ok = note(not adv.rule(g, "command").is_empty(), "three will do for a later ship") and ok
	var walls: Array = g.hall.ships
	g.hall.ships = []
	ok = note(adv.rule(g, "command").is_empty(), "but not for the first") and ok
	g.hall.ships = walls
	g.gazette.stars = 5
	g.money = 700000.0
	ok = note(adv.rule(g, "command").is_empty(), "nor before the money is there") and ok
	g.money = 800000.0
	adv.go(g, a)
	ok = note(g.refit_panel.visible and g.refit_panel.page_on == 2 and g.hall.page.visible, "his line opens the page") and ok
	g.refit_panel.close()
	# ---- one deck fills up: the Spa and the Captain's Table before more beds, on the hull that will never have another
	var usual: Array = adv.order_for(g)
	become("duchess")
	var one_deck: Array = adv.order_for(g)
	become("")
	ok = note(usual == adv.order and usual.find("rank") > usual.find("cabins") and one_deck.find("rank") == one_deck.find("cabins") - 1 and one_deck.size() == usual.size(), "luxuries before beds on one deck, and only there") and ok
	print("HALL TEST: ", "PASS" if ok else "FAIL", "  old saves, two walls, the Purser's word", why)
