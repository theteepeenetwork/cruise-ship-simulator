extends "res://tests/playtester_advice.gd"
# Cruise Shipulator - a swap, what the Gazette minded, a Season and a pennant, by a pilot made of code with a real mouse.
#
# Run in a real window:
#   godot --path . -- --playtest=season --bigship --less=theatre:1 --silent
#
# It starts on the big two-deck ship, one Theatre short and with no clear deck left for it. The Purser's strip names the
# room that could make way; the pilot clicks it, reads the card, leaves it, clicks again and does both. It sails a cruise,
# reads what the Gazette minded on the report, comes home to two cards on the desk, picks one with a click, reads its
# conditions in the forecast in port and at sea and on the Cruise shelf, and brings the fifth cruise home: a won line on
# the report, a pennant off the starboard bow, the same pennant in Goals, and two more cards.
# What it SETS UP rather than waits for (four of the five cruises, for one) is printed as SEASON SETUP lines.
# Screenshots go to season_NN_name.png in the project folder (git ignores them), and its saves to a "playtest" folder of
# their own, which it removes.

const Season = preload("res://scripts/season.gd")

const SEASON_STEPS := {
	1: "The Purser names a swap: the card, and both halves done",
	2: "A cruise, and what the Gazette minded",
	3: "Two cards on the desk, and one picked with a click",
	4: "The fifth cruise: conditions at sea, and the report",
	5: "A pennant on the ship and in Goals, and two more cards",
}
const CARD := "people"


func _ready() -> void:
	steps = SEASON_STEPS
	tag = "SEASON"
	stem = "season"
	run()


func inside(c: Control, card: Control, what: String) -> void:
	check(Rect2(card.global_position, card.size).grow(1.0).encloses(ink_of(c)), "%s is inside the card" % what)


func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))
	await sleep(1.5)
	step = 1
	if not check(g.phase == g.PH_PORT and g.upper_deck and g.total_beds() == 200 and g.count_rooms("theatre") == 1, "started in port on the big ship, a Theatre short: %d beds, %d Theatres" % [g.total_beds(), g.count_rooms("theatre")]):
		finish()
		return
	g.money = 90000.0
	faked("the purse holds $90,000 (g.money)")
	for goal in g.career.GOALS:
		if g.career.rank() < Season.FROM_RANK:
			g.career.done[goal["id"]] = true
	faked("enough goals are ticked off for the rank of %s (career.done), which is when the Gazette first writes" % g.career.rank_name())
	g.charters.on = false
	faked("no commissions in the post (charters.on)")
	g.weather.force = Weather.CALM
	faked("every forecast is calm (weather.force = CALM)")
	g.no_events = true
	faked("no events (g.no_events)")
	for sd in 500:
		g.season.rng.seed = sd
		g.season.deal(g)
		if g.season.offers[0] == CARD:
			g.season.rng.seed = sd
			break
	g.season.offers = []
	faked("the Gazette's dice are loaded, so that The People's Ship is one of the two cards (season.rng)")
	await frames(4)
	await step_swap()
	await step_minded()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_cards()
	await step_fifth()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_pennant()
	finish()


func step_swap() -> void:
	begin(1)
	var walls := 0
	while not Advice.scan(g, "theatre").is_empty():
		g.walls[Advice.scan(g, "theatre")[0]] = true
		g.rebuild_nav()
		walls += 1
	g.advice.order = ["theatre"]
	faked("%d walls stand where a Theatre would still have gone, and the Purser's list is cut to Theatres (walls, advice.order)" % walls)
	if not await strip_says("theatre", "Purser's advice: a Theatre, $", "Show me"):
		return
	await shot("strip_swap")
	await click_strip()
	var p = g.swap_panel
	if not check(p.visible and g.menu.open == "", "the card opens and the shelf is put away"):
		return
	var s: Dictionary = p.swap
	var kind: String = s["room"].type
	var had: int = g.count_rooms(kind)
	check(["pool", "bar", "casino", "shop"].has(kind) and had > 1, "it is a %s that goes, one of %d" % [kind, had])
	say("   the card: %s | %s" % [p.lbl_title.text, p.lbl_sum.text.replace("\n", " | ")])
	check(p.lbl_sum.text.contains("$%s" % g.charters.cash(float(s["cost"])).trim_prefix("$")) and p.lbl_sum.text.contains("To pay"), "it shows the cost, the refund and what is left to pay")
	for c in [["the title", p.lbl_title], ["the sum", p.lbl_sum], ["Do both", p.btn_do], ["Leave it", p.btn_leave]]:
		inside(c[1], p.card, c[0])
	check(SCREEN.encloses(Rect2(p.card.global_position, p.card.size)) and not Rect2(p.card.global_position, p.card.size).intersects(p.both()), "the card is on the screen and does not cover the site")
	await shot("swap_card")
	var rooms: int = g.rooms.size()
	var till: float = g.money
	await click_ctrl(p.btn_leave, "Leave it")
	await sleep(0.4)
	check(not p.visible and g.rooms.size() == rooms and g.money == till, "left alone: nothing pulled down, nothing paid")
	await open_shelf()
	await sleep(0.7)
	await click_strip()
	await click_ctrl(p.btn_do, "Do both")
	await sleep(0.5)
	check(not p.visible and g.rooms.size() == rooms and g.count_rooms("theatre") == 2 and g.count_rooms(kind) == had - 1, "one press does both: %d Theatres, %d of the other" % [g.count_rooms("theatre"), g.count_rooms(kind)])
	check(is_equal_approx(till - g.money, float(s["cost"]) - float(s["refund"])), "and the till is down $%d" % int(till - g.money))
	check(g.total_beds() == 200, "no beds went with it")
	await shot("swap_done")
	g.advice.order = Advice.ORDER


func step_minded() -> void:
	begin(2)
	await stock_hold()
	if not await board("the first cruise"):
		return
	await to_report(700.0)
	if g.phase != g.PH_REPORT:
		return
	var rep: String = await report_fits("the first cruise")
	var at: int = rep.find("What the Gazette minded:")
	if check(at >= 0, "the report says what the Gazette minded"):
		var lines: PackedStringArray = rep.substr(at).split("\n").slice(1, 4)
		for l in lines:
			check(l.begins_with("  ") and l.contains(" a head. ") and l.ends_with(".") and g.report_panel.drawn_text().contains(l.strip_edges()), "\"%s\"" % l.strip_edges())
	check(not rep.contains("Season"), "and nothing yet about a Season")
	await shot("minded")


func step_cards() -> void:
	begin(3)
	var p = g.season_panel
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(1.4)
	if not check(g.phase == g.PH_PORT and p.visible and g.season.offers.size() == 2 and p.picks.size() == 2, "home, and two cards have opened by themselves: %s" % str(g.season.offers)):
		return
	check(SCREEN.encloses(Rect2(p.card.global_position, p.card.size)), "the panel is inside 1280x764")
	no_overlap([["title", p.lbl_title], ["intro", p.lbl_intro], ["first Pick", p.picks[0]], ["second Pick", p.picks[1]], ["rail", p.rail], ["rail's words", p.lbl_rail], ["later", p.btn_close]], "the desk")
	await shot("two_cards")
	await click_ctrl(p.btn_close, "Decide later")
	await sleep(0.3)
	await open_shelf()
	check(g.menu.btn["cruise"].badge == "!" and g.menu.cruise["season"].sub == "Pick a card" and not g.menu.cruise["season"].locked, "put off, the Cruise button shouts and the shelf says \"%s\"" % g.menu.cruise["season"].sub)
	await shot("shelf_with_cards")
	await click_ctrl(g.menu.cruise["season"], "Season on the shelf")
	await sleep(0.4)
	check(p.visible, "the desk is back")
	var which: int = g.season.offers.find(CARD)
	await click_ctrl(p.picks[which], "Sail for this one, on The People's Ship")
	await sleep(0.5)
	check(not p.visible and g.season.card == CARD and g.tannoy.text.begins_with("The Season is on: The People's Ship."), "picked, and the tannoy says \"%s\"" % g.tannoy.text)
	banner_whole("the pick")
	var fr: Dictionary = await forecast_rows("a card picked")
	check(str(fr.get("Season", "")) == "The People's Ship, 1 of 5" and str(fr.get("Tickets", "")) == "too dear for the Season", "the forecast heads with it, and says the tickets are too dear")
	await close_details()
	g.prices.set_level("fare", Season.CHEAP)
	faked("tickets go down to Cheap (prices.set_level)")
	fr = await forecast_rows("at Cheap")
	check(str(fr.get("Tickets", "")) == "Cheap or lower", "now it reads \"%s\"" % fr.get("Tickets", ""))
	details_fit("the forecast with a Season")
	await shot("season_in_port")
	await close_details()


func step_fifth() -> void:
	begin(4)
	for i in 4:
		g.season.log.append({"r": 92.0, "regions": ["ruins"], "fjords": 0, "dry": 0, "over": 0, "dear": 0, "sang": 0, "broken": 0, "dodged": 0})
	faked("four cruises of it are written up at 92% (season.log); the fifth is sailed")
	await stock_hold()
	if not await board("the fifth cruise"):
		return
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_SEA and g.day_t > 20.0, 300.0, "the first morning at sea")
	await set_speed(1)
	var fr: Dictionary = await forecast_rows("at sea")
	check(str(fr.get("Season", "")) == "The People's Ship, 5 of 5" and str(fr.get("Tickets", "")) == "Cheap or lower" and str(fr.get("Mean rating", "")).begins_with("92% so far, wants "), "at sea the forecast has the card and how it stands: \"%s\"" % fr.get("Mean rating", "(missing)"))
	details_fit("the forecast at sea, with a Season")
	await shot("season_at_sea")
	await close_details()
	await to_report(700.0)
	if g.phase != g.PH_REPORT:
		return
	var rep: String = await report_fits("the fifth cruise")
	check(rep.contains("Season won: The People's Ship.") and g.report_panel.drawn_text().contains("Season won: The People's Ship.") and g.season.pennants == [CARD], "the report has it won, at a rating of %d%% on the last" % int(g.rating))
	await shot("season_won")


func step_pennant() -> void:
	begin(5)
	var p = g.season_panel
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(1.4)
	check(p.visible and g.season.offers.size() == 2 and not g.season.offers.has(CARD), "two more cards, and not the one just won: %s" % str(g.season.offers))
	check(p.lbl_rail.text.begins_with("1 of 8 pennants"), "the rail reads \"%s\"" % p.lbl_rail.text)
	await click_ctrl(p.btn_close, "Decide later")
	await sleep(0.4)
	var flags = null
	for c in g.view.get_children():
		if c.has_method("ends"):
			flags = c
	if check(flags != null and flags.is_visible_in_tree() and flags.drawn, "a pennant flies on its line off the bow"):
		for e in flags.ends():
			check(SCREEN.has_point(flags.get_global_transform_with_canvas() * e), "the end of its line is on the screen, at %s" % str(flags.get_global_transform_with_canvas() * e))
	await shot("pennant_on_the_ship")
	await click_ctrl(g.hud["goals"], "Goals on the top bar")
	await sleep(0.5)
	check(g.career_panel.visible and g.career_panel.stats.get("pennants", []) == [CARD], "Goals has it on the rail")
	await shot("pennant_in_goals")
	await click_ctrl(g.career_panel.btn_done, "Done")
