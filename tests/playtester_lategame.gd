extends "res://tests/playtester_weather.gd"
# Cruise Shipulator - the late game, played by a pilot made of code.
#
# Run in a real window:
#   godot --path . -- --playtest=lategame --silent
#
# It starts where a long game ends up: the big two-deck test ship (the careless one, which
# has deck to spare), Lifeboats at their largest, and $90,000. With real mouse events, the
# way tests/playtester_voyage.gd plays the rest, it builds Cabin Blocks past the lifeboat
# seats and reads the build card and the tannoy; tries the padlocked Spa and Captain's Table
# tiles below their rank, then builds both from the shelf and hires their stewards; reads
# what the Cruise button has to say when there are no bigger boats to buy, and the
# forecast's "The ship wants" row; buys Tenders in Dry Dock, turns to its Follies page, buys
# the Fireworks Barge, rests the real pointer on the Gazette's stars for their tooltip and throws
# the fireworks switch on the Cruise shelf (and again the morning after a display, when it must
# be free; the display itself is watched at 4x); opens the chart, finds a
# port still too small and one reached by tender, and plans a route through it; sails it,
# opening the Spa's panel and the Captain's Table's before and after the evening sitting, and
# reads the Shipping Gazette's stars in the top bar and its paragraph on the report;
# comes home to a commission that opens by itself, accepts it with a click, sails again and
# reads its conditions at sea and its line in the report; turns the Goals panel to its
# Earlier and Later pages and reads the tally in its footer; then saves, starts a New game
# and loads the save back.
# All along it checks that nothing lies over anything else, that every announcement fits
# the banner and that every panel is inside 1280x764.
# What it SETS UP rather than waits for is printed as LATEGAME SETUP lines.
# Screenshots go to lategame_NN_name.png in the project folder (git ignores them), and its
# saves to a "playtest" folder of their own, which it removes.

const Charters = preload("res://scripts/charters.gd")
const Seats = preload("res://scripts/seats.gd")
const Luxury = preload("res://scripts/luxury.gd")
const Forecast = preload("res://scripts/forecast.gd")

const LATE_STEPS := {
	1: "Cabin Blocks past the lifeboat seats: the build card, the tannoy",
	2: "The Spa and the Captain's Table: padlocked, then built",
	3: "The Cruise button, and what the ship wants",
	4: "Dry Dock: the bigger Hold, two sets of Tenders, and a folly",
	5: "The chart: a port too small, a port by tender, a route",
	6: "A cruise that anchors off; the Spa and the Table at sea",
	7: "A commission opens by itself, and is accepted with a click",
	8: "The chartered cruise: conditions at sea, the report's line",
	9: "Goals and its Later page, then save, New game and load",
}
const PURSE := 90000.0
const LETTER := "inspectors"
const LIMIT := 1500.0      # two cruises with most of 200 aboard take longer than the voyage pilot's quarter of an hour

var fee := 0.0
var kept := false
var built := {}            # "spa" and "table" -> the room, once it stands


func _ready() -> void:
	steps = LATE_STEPS
	tag = "LATEGAME"
	stem = "lategame"
	run()


func _process(delta: float) -> void:
	t += delta
	listen()
	if t > LIMIT and not over:
		check(false, "ran out of time (%d minutes)" % int(LIMIT / 60.0))
		finish()


# ---------------------------------------------------------------- reading the screen
func no_overlap(things: Array, what: String) -> void:
	# [name, Control] pairs: where each puts its ink, none may lie on another, and all must be on screen.
	var clash := ""
	var off := ""
	for i in things.size():
		var a: Rect2 = ink_of(things[i][1])
		if not SCREEN.encloses(a):
			off += "%s %s; " % [things[i][0], str(a)]
		for j in range(i + 1, things.size()):
			if a.intersects(ink_of(things[j][1])):
				clash += "%s on %s; " % [things[i][0], things[j][0]]
	check(clash == "", "%s: nothing lies on anything else (%d things)%s" % [what, things.size(), "" if clash == "" else ": " + clash])
	check(off == "", "%s: all of it is inside 1280x764%s" % [what, "" if off == "" else ": " + off])


func ink_of(c: Control) -> Rect2:
	# A label that wraps is as tall as its lines; one that does not is as wide as its words.
	if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF:
		var f: Font = c.get_theme_font("font")
		var fs: int = c.get_theme_font_size("font_size")
		var sz: Vector2 = f.get_multiline_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, c.size.x, fs)
		return Rect2(c.global_position, Vector2(minf(sz.x, c.size.x), sz.y))
	return ink(c)


func fits_box(l: Label, what: String) -> void:
	# A label with a box of a fixed size: do its words fit inside it?
	var r: Rect2 = ink_of(l)
	check(r.size.y <= l.size.y + 2.0 and r.size.x <= l.size.x + 2.0, "%s fits its box (%d by %d px of words in %d by %d)" % [what, int(r.size.x), int(r.size.y), int(l.size.x), int(l.size.y)])


func free_spot(type: String) -> Vector2i:
	# Somewhere on the main deck the room in hand would fit, clear of the panels, as a player would find by eye.
	for y in range(3, 16):
		for x in range(5, 31):
			var c := Vector2i(x, y)
			var px: Vector2 = tile_px(c)
			if px.x > 880.0 or px.y < 150.0 or px.y > 600.0:
				continue
			if g.can_place(type, c, g.door):
				return c
	return Vector2i(-1, -1)


func open_shelf() -> void:
	if g.menu.open != "cruise":
		await click_ctrl(g.menu.btn["cruise"], "Cruise on the bottom bar")
		await sleep(0.4)
	check(g.menu.open == "cruise", "the Cruise shelf is open")


func shut_shelf() -> void:
	if g.menu.open != "":
		await click_ctrl(g.menu.btn[g.menu.open], "%s again, to put the shelf away" % str(g.menu.open).capitalize())
		await sleep(0.3)


func board(what: String) -> bool:
	# Board, pressed until the ship sails: a warning costs one press, and is read out.
	await click_ctrl(g.menu.btn["board"], "BOARD")
	await sleep(0.5)
	var presses := 1
	while g.phase == g.PH_PORT and presses < 5:
		note("%s: press %d of Board did not sail. The tannoy said: \"%s\"" % [what, presses, g.tannoy.text])
		banner_whole("Board's warning")
		if g.prov_panel.visible:
			await click_ctrl(g.prov_panel.btn_done, "Done, on the provisions panel Board opened")
		await click_ctrl(g.menu.btn["board"], "BOARD, press %d" % (presses + 1))
		await sleep(0.5)
		presses += 1
	return check(g.phase != g.PH_PORT, "%s: the cruise starts (after %d presses)" % [what, presses])


# ================================================================ the session
func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))
	await sleep(1.5)
	step = 1
	if not check(g.phase == g.PH_PORT and g.upper_deck and g.total_beds() == 200 and g.refit.is_maxed("lifeboats") and g.refit.is_maxed("hull") and g.pax_limit() == 200,
			"started in port on the big two-deck test ship (--bigship=careless): %d beds, %d lifeboat seats, hull and Lifeboats at their largest" % [g.total_beds(), g.pax_limit()]):
		finish()
		return
	g.money = PURSE
	faked("the purse holds $90,000 (g.money)")
	for goal in g.career.GOALS:      # far enough up the ladder for the post to bring commissions
		if g.career.rank() < Charters.FROM_RANK - 1:
			g.career.done[goal["id"]] = true
	faked("enough goals are ticked off for the rank of %s (career.done), which is when commissions start to come" % g.career.rank_name())
	g.charters.forced = LETTER
	faked("the post will bring one particular letter, The Spotless Voyage (charters.forced), so that its conditions can be read at sea")
	g.weather.force = Weather.CALM
	faked("every forecast is calm (weather.force = CALM): this session is not about the weather")
	await frames(4)
	say("Ship: %d rooms, %d beds, %d seats, %d crew, $%d. Top bar: %s" % [g.rooms.size(), g.total_beds(), g.pax_limit(), g.crew.size(), int(g.money), g.lbl_status.text])
	await shot("start")
	await step_build()
	await step_luxury()
	await step_cruise_button()
	await step_dock()
	await step_chart()
	await step_first_cruise()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_letter()
	await step_chartered()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_goals_and_save()
	finish()


func step_build() -> void:
	begin(1)
	top_bar_clear("in port")
	await click_ctrl(g.menu.btn["build"], "Build on the bottom bar")
	await sleep(0.3)
	var tile = g.menu.tiles["cabins"]
	await click_ctrl(tile, "the Cabin Block tile on the shelf")
	await sleep(0.4)
	if not check(g.tool == "cabins" and g.details.visible and g.details.mode == "build", "a Cabin Block is in hand and the info box describes it"):
		return
	var r: Dictionary = rows()
	check(str(r.get("Lifeboat seats", "")) == "200, beds 200", "the card's Lifeboat seats row reads \"%s\"" % r.get("Lifeboat seats", "(missing)"))
	var card: Dictionary = Seats.card(g, "cabins")
	var para := ""
	for line in r["text"]:
		if str(line).begins_with("No seat for these beds"):
			para = str(line)
	check(para == str(card["note"]) and para.ends_with("The yard sells no bigger lifeboats.") and not para.contains("Dry Dock has more seats"), "and under it: \"%s\"" % para)
	details_fit("Cabin Block in hand, beds at the seats")
	check(g.details.global_position.y + g.details.size.y <= g.menu.shelves["build"].global_position.y, "the info box ends above the Build shelf (%d of %d)" % [int(g.details.global_position.y + g.details.size.y), int(g.menu.shelves["build"].global_position.y)])
	await shot("card_at_the_limit")
	var mark: String = newest()
	var built := 0
	for i in 2:
		var spot: Vector2i = free_spot("cabins")
		if not check(spot.x >= 0, "there is room on the main deck for Cabin Block %d" % (i + 1)):
			break
		await point_at(tile_px(spot))
		await move(tile_px(spot) + Vector2(2, 0))
		await move(tile_px(spot))
		check(g.hover == spot and g.can_place("cabins", spot, g.door), "the pointer is over %s and the ghost fits there" % str(spot))
		check(get_viewport().gui_get_hovered_control() == null, "nothing lies over the deck there (found %s)" % under_pointer())
		var beds: int = g.total_beds()
		var money: float = g.money
		await click_at(tile_px(spot), "the deck at %s, to place Cabin Block %d" % [str(spot), i + 1])
		await sleep(0.5)
		if check(g.total_beds() == beds + 4 and is_equal_approx(g.money, money - float(g.DEFS["cabins"]["cost"])), "a Cabin Block stands there: %d beds for %d seats, $%d paid" % [g.total_beds(), g.pax_limit(), int(g.DEFS["cabins"]["cost"])]):
			built += 1
		if i == 0:
			var want: String = Seats.line(204, 200, true, 0.0)
			check(g.tannoy.text == want and want == "That makes 204 beds for 200 lifeboat seats, and the yard sells no bigger boats. The law is unmoved by extra pillows.", "the tannoy says: \"%s\"" % g.tannoy.text)
			banner_whole("the lifeboat announcement")
			check(str(rows().get("Lifeboat seats", "")) == "200, beds 204", "the card follows: \"%s\"" % rows().get("Lifeboat seats", "(missing)"))
			await shot("past_the_limit")
	check(built == 2 and g.total_beds() == 208, "two built: %d beds" % g.total_beds())
	var times := 0
	for line in said_since(mark):
		if line.contains("lifeboat seats"):
			times += 1
	check(times == 1, "the tannoy said it once, not once a block (%d times)" % times)
	details_fit("Cabin Block in hand, beds past the seats")
	var out: Vector2 = tile_px(Vector2i(20, 9))
	await move(out)
	await press(out, MOUSE_BUTTON_RIGHT)
	check(g.tool == "", "a right-click puts the tool down")
	await shut_shelf()
	check(g.lbl_status.text.contains("Aboard 0 / 200 lifeboat seats"), "the top bar reads \"%s\"" % g.lbl_status.text)
	top_bar_clear("beds past the seats")
	await shot("two_blocks_too_many")


func step_cruise_button() -> void:
	begin(3)
	var cb = g.menu.btn["cruise"]
	var want: String = Seats.quiet_note(g)
	await move(centre_of(cb))
	await sleep(0.6)
	check(want == "208 beds and 200 lifeboat seats, the most the yard sells. The spare beds sell only when demand is short.", "the note for the Cruise button is \"%s\"" % want)
	check(g.menu.hovered == cb and cb.tip == want, "the Cruise button's tooltip reads \"%s\"" % cb.tip)
	check(cb.badge == "!" and not cb.badge_hot, "it wears a quiet \"!\": there is nothing to buy, so nothing to shout about")
	await shot("cruise_button_note")
	await open_shelf()
	var dock = g.menu.cruise["dock"]
	check(dock.sub == "No bigger boats", "Dry Dock on the shelf reads \"%s\"" % dock.sub)
	check(g.menu.cruise["voyage"].sub == "Pick the route" and Seats.route_note(g) == "", "the route (%s) still takes her: \"%s\"" % [str(g.stops), g.menu.cruise["voyage"].sub])
	var shelf: Array = []
	for k in g.menu.cruise:
		shelf.append([k, g.menu.cruise[k]])
	no_overlap(shelf, "the Cruise shelf")
	await move(centre_of(dock))
	await sleep(0.6)
	check(g.menu.hovered == dock and dock.tip == want, "Dry Dock's own tooltip says the same")
	await shot("cruise_shelf")
	var fr: Dictionary = await forecast_rows("208 beds, 200 seats")
	check(str(fr.get("Passengers", "")).contains("for 208 beds"), "the forecast's Passengers row reads \"%s\"" % fr.get("Passengers", "(missing)"))
	var tip := ""
	for line in fr["text"]:
		if str(line).contains("lifeboat"):
			tip = str(line)
	check(tip == g.boats_tip() and tip.ends_with("there are no bigger lifeboats to buy."), "and under it: \"%s\"" % tip)
	# What the ship wants: the rooms people queue for against the headcount about to sail. This is the careless ship, so it has a list.
	var pax: int = int(g.forecast()["pax"])
	var wants: Dictionary = Forecast.wants(g, pax)
	var row: String = str(fr.get("The ship wants", ""))
	check(row == str(wants["text"]) and row != "", "the forecast's The ship wants row reads \"%s\"" % (row if row != "" else "(missing)"))
	check(not bool(wants["ok"]) and row.ends_with(", for %d aboard" % pax) and row.contains(" of "), "it names what a ship of %d is short of, each against what she wants (%d kinds of room)" % [pax, (wants["short"] as Array).size()])
	for it in g.details.items:
		if str(it["k"]) == "row" and str(it["l"]) == "The ship wants":
			check(g.details.global_position.y + float(it["y"]) + float(it["h"]) <= g.details.global_position.y + g.details.size.y, "and the whole row is inside the panel (%d lines of it)" % roundi((float(it["h"]) - 13.0) / 20.0))
	await shot("forecast_past_the_seats")
	await close_details()


func step_dock() -> void:
	begin(4)
	await open_shelf()
	await click_ctrl(g.menu.cruise["dock"], "Dry Dock on the shelf")
	await sleep(0.5)
	if not check(g.refit_panel.visible, "the Dry Dock opens"):
		return
	var boats: Dictionary = g.refit_panel.rows["lifeboats"]
	check(boats["now"].text == "Seats for 200 passengers" and boats["next"].text == "Nothing left to bolt on" and boats["buy"].text == "Fitted" and boats["buy"].disabled, "the Lifeboats row reads \"%s\", \"%s\", and its button \"%s\"" % [boats["now"].text, boats["next"].text, boats["buy"].text])
	var hold: Dictionary = g.refit_panel.rows["hold"]
	check(g.refit.max_level("hold") == 5 and hold["now"].text == "Hold +1,640 units" and hold["buy"].text == "Fitted" and g.prov.capacity == 2000, "the Bigger Hold has five levels and is at the top: \"%s\", a hold of %d" % [hold["now"].text, g.prov.capacity])
	var everything: Array = []
	for id in g.refit_panel.rows:
		var row: Dictionary = g.refit_panel.rows[id]
		check(SCREEN.encloses(Rect2(row["panel"].global_position, row["panel"].size)), "the %s row is on screen" % id)
		for k in ["now", "next"]:
			fits_box(row[k], "%s: \"%s\"" % [id, row[k].text])
		everything.append([id, row["panel"]])
	everything.append(["Done", g.refit_panel.btn_done])
	no_overlap(everything, "the Dry Dock's rows")
	var t: Dictionary = g.refit_panel.rows["tenders"]
	check(t["next"].text == "Anchor off ports up to 60 too small" and t["cost"].text == "$9,000", "the Tenders row offers \"%s\" for %s" % [t["next"].text, t["cost"].text])
	await shot("dry_dock")
	var money: float = g.money
	await click_ctrl(t["buy"], "Buy, on the Tenders row")
	await sleep(0.4)
	check(g.refit.level("tenders") == 1 and is_equal_approx(g.money, money - 9000.0), "Tenders are fitted: $9,000 paid ($%d left)" % int(g.money))
	check(t["now"].text == "Anchor off ports up to 60 too small" and t["next"].text == "Anchor off ports up to 150 too small" and t["cost"].text == "$16,000", "the row moves on: now \"%s\", next \"%s\" for %s" % [t["now"].text, t["next"].text, t["cost"].text])
	await click_ctrl(t["buy"], "Buy again, on the Tenders row")
	await sleep(0.4)
	check(g.refit.is_maxed("tenders") and is_equal_approx(g.money, money - 25000.0) and Seats.reach(g) == 150, "and the bigger ones: $16,000 more ($%d left), a reach of %d" % [int(g.money), Seats.reach(g)])
	check(t["buy"].text == "Fitted" and t["buy"].disabled and t["next"].text == "Nothing left to bolt on", "the row is finished: \"%s\"" % t["next"].text)
	await shot("tenders_bought")
	await follies_page()
	await click_ctrl(g.refit_panel.btn_done, "Done")
	await sleep(0.5)
	check(not g.refit_panel.visible, "the Dry Dock shuts")
	await fireworks_switch()


func follies_page() -> void:
	# The Dry Dock's second page: what the Gazette thinks, five follies, and one of them bought with a click.
	var fo = g.follies
	var dock = g.refit_panel
	check(dock.tabs.size() == 3 and dock.page_on == 0 and not fo.page.visible, "the Dry Dock has three tabs, and opened on its upgrades")
	await click_ctrl(dock.tabs[1], "Follies, the tab in the Dry Dock's header")
	await sleep(0.5)
	if not check(dock.page_on == 1 and fo.page.is_visible_in_tree(), "the Follies page opens"):
		return
	var hidden := true
	for id in dock.rows:
		hidden = hidden and not dock.rows[id]["panel"].visible
	check(hidden, "and the upgrades are put away while it is up")
	check(fo.page.lbl_next.text == g.gazette.next_wants(g) and fo.page.lbl_next.text.begins_with("Next star wants: "), "the Gazette's strip says: \"%s\"" % fo.page.lbl_next.text)
	fits_box(fo.page.lbl_next, "the next-star sentence")
	fits_box(fo.page.lbl_stars, "\"%s\"" % fo.page.lbl_stars.text)
	var things: Array = [["the Gazette's strip", fo.page.strip]]
	for id in fo.page.rows:
		var row: Dictionary = fo.page.rows[id]
		check(SCREEN.encloses(Rect2(row["panel"].global_position, row["panel"].size)), "the %s row is on screen" % id)
		fits_box(row["does"], "%s: \"%s\"" % [id, row["does"].text])
		fits_box(row["why"], "%s: \"%s\"" % [id, row["why"].text])
		things.append([id, row["panel"]])
	things.append(["Done", dock.btn_done])
	things.append(["the Upgrades tab", dock.tabs[0]])
	things.append(["the Follies tab", dock.tabs[1]])
	things.append(["the funds", dock.lbl_funds])
	no_overlap(things, "the Follies page")
	fits_box(dock.lbl_summary, "the footer: \"%s\"" % dock.lbl_summary.text)
	fits_box(dock.lbl_hint, "the footer's hint: \"%s\"" % dock.lbl_hint.text)
	var heli: Dictionary = fo.page.rows["helipad"]
	var funnel: Dictionary = fo.page.rows["funnel"]
	check(g.gazette.stars < 4 and heli["buy"].disabled and heli["why"].text == "Needs four stars" and funnel["buy"].disabled and funnel["why"].text == "Needs five stars", "with %s the Helipad says \"%s\" and the Funnel \"%s\"" % [g.gazette.name_of(g.gazette.stars), heli["why"].text, funnel["why"].text])
	var barge: Dictionary = fo.page.rows["barge"]
	if g.money < 20000.0:
		g.money = 21000.0
		faked("the purse holds $21,000 (g.money): the Tenders took what the Fireworks Barge costs")
		await frames(3)
	check(barge["cost"].text == "$20,000" and not barge["buy"].disabled and barge["buy"].text == "Buy" and barge["why"].text == "", "the Fireworks Barge is %s, and can be bought" % barge["cost"].text)
	var money: float = g.money
	await shot("follies_page")
	await click_ctrl(barge["buy"], "Buy, on the Fireworks Barge row")
	await sleep(0.5)
	check(fo.has("barge") and fo.count() == 1 and is_equal_approx(g.money, money - 20000.0), "the barge is bought: $20,000 paid ($%d left)" % int(g.money))
	check(barge["buy"].text == "Fitted" and barge["buy"].disabled and barge["why"].text == "Fitted" and dock.lbl_funds.text.contains(str(int(g.money)).right(3)), "its row reads \"%s\", and the funds in the header moved (%s)" % [barge["why"].text, dock.lbl_funds.text])
	check(tannoy_said("The Fireworks Barge is tied on."), "the tannoy: \"%s\"" % g.tannoy.text)
	banner_whole("the barge's announcement")
	check(dock.lbl_summary.text.begins_with("1 of 5 follies fitted, for $20,000."), "the footer counts it: \"%s\"" % dock.lbl_summary.text)
	check(fo.lit, "and the fireworks are lit for the next cruise without being asked")
	await shot("barge_bought")
	await click_ctrl(dock.tabs[0], "Upgrades, the other tab")
	await sleep(0.4)
	check(dock.page_on == 0 and not fo.page.visible and dock.rows["tenders"]["panel"].visible, "the upgrades come back")


func fireworks_switch() -> void:
	# The switch on the Cruise shelf, thrown off and on again with the mouse; and the barge on the sea.
	var fo = g.follies
	check(fo.view.is_visible_in_tree() and SCREEN.has_point(fo.view.barge_at()) and fo.view.barge_at().y < g.menu.BAR_Y - 20.0, "the barge is drawn off the bow, at (%d, %d)" % [int(fo.view.barge_at().x), int(fo.view.barge_at().y)])
	await open_shelf()
	var sw = g.menu.cruise["fireworks"]
	check(sw.is_visible_in_tree() and SCREEN.encloses(Rect2(sw.global_position, sw.size)) and not sw.locked and sw.active, "Fireworks is on the Cruise shelf, on screen, and lit (\"%s\")" % sw.sub)
	var shelf_things: Array = []
	for id in g.menu.cruise:
		shelf_things.append([id, g.menu.cruise[id]])
	no_overlap(shelf_things, "the Cruise shelf, with its eighth button")
	await click_ctrl(sw, "Fireworks on the shelf: off")
	await sleep(0.4)
	check(not fo.lit and not sw.active and g.menu.open == "cruise", "the switch goes off, and the shelf stays open (\"%s\")" % sw.sub)
	var fr_off: Dictionary = g.forecast()
	await click_ctrl(sw, "Fireworks again: on")
	await sleep(0.4)
	check(fo.lit and sw.active and is_equal_approx(float(g.forecast()["costs"]) - float(fr_off["costs"]), 1200.0), "and on again (\"%s\"): the forecast's Money out is $1,200 more for it" % sw.sub)
	await shot("fireworks_switch")
	await shut_shelf()
	var badge: Control = g.hud["stars"]
	check(badge.is_visible_in_tree() and badge.tooltip_text.contains("Next star wants: "), "the top bar has the Gazette's stars; resting on them says: \"%s\"" % badge.tooltip_text.replace("\n", " / "))
	top_bar_clear("with the stars in the top bar")
	await star_tooltip()


func hover_port(id: String) -> void:
	var px: Vector2 = g.planner.global_position + g.planner._port_px(id)
	await move(px + Vector2(3, 0))
	await move(px)
	await sleep(0.3)
	check(g.planner.hovered == id, "the pointer is on %s" % Ports.get_port(id)["name"])


func step_chart() -> void:
	begin(5)
	await open_shelf()
	await click_ctrl(g.menu.cruise["voyage"], "Plan Voyage on the shelf")
	await sleep(0.6)
	var pl = g.planner
	if not check(pl.visible, "the chart opens"):
		return
	check(pl.ship_text == "Ship carries 200 (208 beds, 200 lifeboat seats)" and pl.beds == 200 and pl.reach == 150, "its header says \"%s\"" % pl.ship_text)
	var head := "Funds %s    %s    Reputation %d" % [pl._money(pl.money), pl.ship_text, int(round(pl.reputation))]
	var head_end: float = 236.0 + pl.font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	check(head_end <= pl.MAP.end.x, "and all of the header is on its strip (\"%s\" ends at %d of %d)" % [head, int(head_end), int(pl.MAP.end.x)])
	# A port she is too big for even with the boats running.
	await hover_port("lilo_lagoon")
	check(pl.lbl_port.text == "Lilo Lagoon" and pl.lbl_port_stats.text.contains("Takes ships up to 48. Yours carries 200: too big."), "Lilo Lagoon: \"%s\"" % pl.lbl_port_stats.text.replace("\n", " | "))
	await shot("chart_too_small")
	# And one she reaches by tender.
	await hover_port("sangria_sands")
	check(pl.lbl_port_stats.text.contains("(double, by tender)") and pl.lbl_port_stats.text.contains("Takes ships up to 120. Yours carries 200: by tender."), "Sangria Sands: \"%s\"" % pl.lbl_port_stats.text.replace("\n", " | "))
	check(pl.lbl_excursions.text.begins_with("Excursions by tender, a quarter fewer seats"), "its excursions are headed \"%s\"" % pl.lbl_excursions.text.get_slice("\n", 0))
	for l in [[pl.lbl_port_desc, "the port's description"], [pl.lbl_port_stats, "the port's figures"], [pl.lbl_excursions, "the excursions"]]:
		fits_box(l[0], l[1])
	if not pl.stops.is_empty():
		await click_ctrl(pl.btn_clear, "Clear route")
		await sleep(0.3)
	check(pl.stops.is_empty(), "the route is cleared")
	var px: Vector2 = pl.global_position + pl._port_px("sangria_sands")
	await move(px)
	await click_at(px, "Sangria Sands on the chart")
	await sleep(0.4)
	check(pl.stops == ["sangria_sands"], "Sangria Sands is on the route")
	check(pl.lbl_days.text.contains("Sangria Sands  (by tender)"), "the itinerary reads: %s" % pl.lbl_days.text.strip_edges().replace("\n", " | "))
	check(pl.lbl_problem.text == "" and not pl.btn_sail.disabled, "nothing is wrong with it, and it can be used")
	for l in [[pl.lbl_days, "the itinerary"], [pl.lbl_totals, "the totals"]]:
		fits_box(l[0], l[1])
	no_overlap([["port", pl.lbl_port], ["status", pl.lbl_port_status], ["description", pl.lbl_port_desc], ["figures", pl.lbl_port_stats], ["excursions", pl.lbl_excursions],
		["itinerary", pl.lbl_days], ["totals", pl.lbl_totals], ["undo", pl.btn_undo], ["clear", pl.btn_clear], ["use", pl.btn_sail]], "the chart's side panel")
	await shot("chart_by_tender")
	await click_ctrl(pl.btn_sail, "Use this itinerary")
	await sleep(0.6)
	check(not pl.visible and g.stops == ["sangria_sands"], "the route is set: %s" % str(g.stops))
	check(g.tannoy.text.begins_with("Itinerary set: 3 days"), "the tannoy says \"%s\"" % g.tannoy.text)
	var fr: Dictionary = await forecast_rows("a route by tender")
	check(str(fr.get("By tender", "")).begins_with("Sangria Sands: $") and str(fr.get("By tender", "")).ends_with("more in berth fees"), "the forecast has a By tender row: \"%s\"" % fr.get("By tender", "(missing)"))
	await shot("forecast_by_tender")
	await close_details()


func step_first_cruise() -> void:
	begin(6)
	await open_shelf()
	await click_ctrl(g.menu.cruise["provisions"], "Provisions on the shelf")
	await sleep(0.5)
	if check(g.prov_panel.visible, "the provisions panel opens"):
		await click_ctrl(g.prov_panel.btn_auto, "Auto-fill")
		await sleep(0.4)
		var hold: String = g.prov_panel.lbl_hold.text
		check(hold.contains(" of 2000 units used") and g.prov.total_units() > 780, "the hold reads \"%s\": more than the old hold of 780 could take" % hold)
		fits_box(g.prov_panel.lbl_hold, "the hold's line")
		check(g.prov.total_units() <= g.prov.capacity, "and it is not over-filled (%d of %d)" % [g.prov.total_units(), g.prov.capacity])
		await shot("provisions_for_200")
		await click_ctrl(g.prov_panel.btn_done, "Done")
		await sleep(0.3)
	await shut_shelf()
	var fc: Dictionary = g.forecast()
	say("   forecast: %d passengers, net $%d" % [int(fc["pax"]), g.forecast_net()])
	check(int(fc["pax"]) <= 200, "no more are booked than there are lifeboat seats (%d)" % int(fc["pax"]))
	if not await board("the first cruise"):
		return
	check(g.exc.tender.has("sangria_sands"), "Sangria Sands is down as a tender port for this cruise")
	await set_speed(4)
	await rooms_at_sea()
	var ok: bool = await wait_for(func(): return g.phase == g.PH_SEA and not g.port_today.is_empty(), 400.0, "the port day")
	if check(ok and str(g.port_today.get("id", "")) == "sangria_sands", "the ship reaches Sangria Sands"):
		await set_speed(1)
		check(tannoy_said("Anchored off Sangria Sands.") and tannoy_said("double for the anchorage. The tenders are running."), "the tannoy: \"%s\"" % (g.tannoy.text if g.tannoy.text.begins_with("Anchored") else "Anchored off Sangria Sands... (in the log)"))
		check(g.v_n <= 200 and g.v_n > 100, "%d aboard, for 200 seats" % g.v_n)
		top_bar_clear("at anchor")
		await shot("at_anchor")
	await fireworks_at_speed()
	await to_report(500.0)
	if g.phase != g.PH_REPORT:
		return
	var rep: String = await report_fits("the cruise by tender")
	check(not rep.contains("Charter"), "no commission was under way, and the report has no line about one")
	var lux_line: String = g.lux.report_line(g).strip_edges()
	check(lux_line.begins_with("Spa: ") and lux_line.contains("Captain's Table: ") and rep.contains(lux_line) and g.report_panel.drawn_text().contains(lux_line), "the report has the two rooms' line: \"%s\"" % lux_line)
	var star_line: String = g.gazette.report_line(g).strip_edges()
	var drawn: String = g.report_panel.drawn_text()
	check(not star_line.contains("\n") and star_line.begins_with("Shipping Gazette: %s" % g.gazette.name_of(g.gazette.stars)) and star_line.contains(". Next star wants: ") and rep.contains(star_line) and drawn.contains(star_line), "the report has the Gazette's paragraph: \"%s\"" % star_line)
	check(g.gazette.history.size() == 1 and g.gazette.stars >= 1 and g.gazette.stars <= 2 and g.report_panel.stars == g.gazette.stars, "one cruise on file: %s, and the row of stars at the head of the sheet shows as many (%d)" % [g.gazette.name_of(g.gazette.stars), g.report_panel.stars])
	check(g.follies.fired and tannoy_said("Fireworks off the starboard bow.") and rep.contains("%s\n" % g.follies.cost_note()) and drawn.contains("(fireworks $1,200)"), "the fireworks went up on the last evening: the tannoy said so, and the report has them beside Running costs")
	await shot("report_by_tender")


func fireworks_at_speed() -> void:
	# The last evening, at four times the speed: the display goes up over the ship, is paid for once, and is over before the report.
	var fo = g.follies
	await set_speed(4)
	var money := [0.0]
	var ok: bool = await wait_for(func():
		if not fo.fired:
			money[0] = g.money
		return fo.showing() and fo.show_t > 2.4, 500.0, "the fireworks")
	if not check(ok and fo.fired and g.speed == 4 and g.day == g.schedule.size() and g.day_t >= fo.FIREWORKS_AT * g.DAY_LEN, "the fireworks go up on the last evening, at 4x (day %d of %d, %d%% of it gone)" % [g.day, g.schedule.size(), int(100.0 * g.day_t / g.DAY_LEN)]):
		return
	check(tannoy_said("Fireworks off the starboard bow."), "the tannoy: \"%s\"" % g.tannoy.text)
	if g.tannoy.text.begins_with("Fireworks"):
		banner_whole("the fireworks' announcement")
	check(fo.view.is_visible_in_tree() and fo.shelf_sub() == "Gone up", "the display is on screen, and the shelf's switch reads \"%s\"" % fo.shelf_sub())
	await shot("fireworks_at_4x")
	var up: float = g.v_upkeep
	await wait_for(func(): return not fo.showing() or g.phase == g.PH_REPORT, 30.0, "the end of the display")
	check(not fo.showing() or g.phase == g.PH_REPORT, "and it is over in good time (the sky is %s)" % ("empty" if not fo.showing() else "still lit"))
	check(fo.fired and g.v_upkeep >= up and fo.cost_note() == "  (fireworks $1,200)", "paid for once: the report will have \"%s\"" % fo.cost_note().strip_edges())


func switch_after_a_display() -> void:
	# Home again, the morning after the fireworks: the switch on the Cruise shelf is free for the next cruise, and the forecast counts the next box.
	var fo = g.follies
	await open_shelf()
	var sw = g.menu.cruise["fireworks"]
	check(not fo.fired and not sw.locked and sw.active and sw.sub == "Lit: $1,200", "back in port the Fireworks switch is free again, and lit for the next cruise (\"%s\")" % sw.sub)
	var fr_on: Dictionary = g.forecast()
	await click_ctrl(sw, "Fireworks on the shelf: off, for the cruise to come")
	await sleep(0.4)
	check(not fo.lit and not sw.active and sw.sub == "Not lit" and is_equal_approx(float(fr_on["costs"]) - float(g.forecast()["costs"]), 1200.0), "a click switches them off (\"%s\"), and the forecast's Money out is $1,200 less" % sw.sub)
	await click_ctrl(sw, "Fireworks again: on")
	await sleep(0.4)
	check(fo.lit and sw.active and is_equal_approx(float(g.forecast()["costs"]), float(fr_on["costs"])), "and on again (\"%s\")" % sw.sub)
	await shut_shelf()


func star_tooltip() -> void:
	# The Gazette's stars in the top bar: the engine shows a tooltip where the real pointer rests, so the pointer is put there.
	var badge: Control = g.hud["stars"]
	if not await reachable(badge, "the Gazette's stars"):
		return
	await point_at(centre_of(badge))
	await sleep(1.4)
	var tip: Dictionary = tooltip_on_screen()
	if check(not tip.is_empty(), "a tooltip comes up when the pointer rests on the stars"):
		check(str(tip["text"]) == badge.tooltip_text and str(tip["text"]).begins_with("The Shipping Gazette gives her %s." % g.gazette.name_of(g.gazette.stars)) and str(tip["text"]).contains("\nNext star wants: "), "it reads \"%s\"" % str(tip["text"]).replace("\n", " / "))
		check(SCREEN.encloses(tip["rect"]), "all of it is on screen (%s)" % str(tip["rect"]))
		var lap: Rect2 = Rect2(tip["rect"]).intersection(Rect2(badge.global_position, badge.size))
		check(lap.get_area() <= 0.15 * badge.size.x * badge.size.y, "and it leaves the stars it describes in view (it laps %d by %d px of them)" % [int(lap.size.x), int(lap.size.y)])
	await shot("star_tooltip")
	Input.warp_mouse(Vector2(640.0, 400.0))      # the real pointer goes back to the middle of the deck
	await sleep(0.3)


func rooms_at_sea() -> void:
	# The first morning: each room's own panel. Then the evening, when the Captain's cards have gone out.
	var spa = built.get("spa")
	var table = built.get("table")
	if not check(spa != null and table != null, "both rooms were built, to be looked into at sea"):
		return
	var ok: bool = await wait_for(func(): return g.phase == g.PH_SEA and g.day == 1 and g.day_t > 8.0, 420.0, "the first morning at sea")
	if not check(ok and g.day_t < Luxury.CALL_AT * g.DAY_LEN, "at sea on the first morning (%s)" % g.lbl_status.text):
		return
	await set_speed(1)
	await click_room(spa, "the Spa")
	var r: Dictionary = rows()
	say("   the Spa's panel: %s" % str(r))
	check(g.details.title == "Spa" and str(r.get("Calmed", "")) == "%d this cruise, of %d treatments" % [g.lux.v_calmed, g.lux.v_spa] and r.has("Could use it"), "the Spa's panel has its two rows: Calmed \"%s\", Could use it \"%s\"" % [r.get("Calmed", "(missing)"), r.get("Could use it", "(missing)")])
	details_fit("the Spa's panel")
	await shot("spa_panel")
	await click_room(table, "the Captain's Table")
	r = rows()
	say("   the Captain's Table's panel: %s" % str(r))
	check(g.details.title == "Captain's Table" and str(r.get("This evening", "")) == "Invitations go out this evening", "the Captain's Table's panel says of this evening: \"%s\"" % r.get("This evening", "(missing)"))
	details_fit("the Captain's Table's panel, in the morning")
	await shot("table_panel_morning")
	await close_details()
	await set_speed(4)
	ok = await wait_for(func(): return g.phase == g.PH_SEA and (int(g.lux.asked.get(table, -1)) == g.day or g.day_t > Luxury.LAST_ORDERS * g.DAY_LEN or g.day > 1), 200.0, "the evening's invitations")
	await set_speed(1)
	if check(ok and int(g.lux.asked.get(table, -1)) == g.day, "the invitations went out (the table had its steward: %s)" % str(g.room_open(table))):
		check(tannoy_said("The Captain requests the pleasure of"), "the tannoy announced dinner: \"%s\"" % (g.tannoy.text if g.tannoy.text.begins_with("The Captain") else "The Captain requests the pleasure of... (in the log)"))
		if g.tannoy.text.begins_with("The Captain"):
			banner_whole("the dinner announcement")
		await sleep(2.0)
		await click_room(table, "the Captain's Table, in the evening")
		r = rows()
		var word: String = str(r.get("This evening", ""))
		check(word.begins_with("First sitting: ") or word.begins_with("Second sitting"), "its panel now says: \"%s\"" % word)
		details_fit("the Captain's Table's panel, in the evening")
		await shot("table_panel_evening")
		await close_details()
	await set_speed(4)


func tip_whole(b, what: String) -> void:
	# The bottom bar's own tooltip, as scripts/menu_bar.gd draws it for the button under the pointer: is all of it on screen, and clear of its button?
	var font: Font = ThemeDB.fallback_font
	var ts: Vector2 = font.get_multiline_string_size(b.tip, HORIZONTAL_ALIGNMENT_LEFT, 190, 13)
	var w: float = minf(210.0, ts.x + 20.0)
	var h: float = ts.y + 14.0
	var at := Vector2(clampf(b.global_position.x + (b.size.x - w) / 2.0, 4.0, 1276.0 - w), b.global_position.y - 9.0 - h)
	var box := Rect2(at, Vector2(w, h))
	check(g.menu.tip_key != "" and SCREEN.encloses(box) and not box.intersects(Rect2(b.global_position, b.size)), "%s: its tooltip is up, inside 1280x764 and clear of the tile (%s)" % [what, str(box)])
	if g.details.visible:
		check(not box.intersects(Rect2(g.details.global_position, g.details.size)), "%s: and clear of the info box" % what)


func step_luxury() -> void:
	begin(2)
	await click_ctrl(g.menu.btn["build"], "Build on the bottom bar")
	await sleep(0.3)
	check(g.menu.open == "build", "the Build shelf is open")
	check(g.career.rank() < int(Luxury.RANK["spa"]) and not g.lux.open_all, "the captain is a %s: not yet of a rank for either room" % g.career.rank_name())
	var money: float = g.money
	for type in Luxury.TYPES:
		var tile = g.menu.tiles[type]
		var room_name: String = str(g.DEFS[type]["name"])
		check(tile.is_visible_in_tree() and SCREEN.encloses(Rect2(tile.global_position, tile.size)), "the %s tile is on the shelf, inside 1280x764" % room_name)
		await move(centre_of(tile))
		await sleep(0.6)
		var want: String = "For a %s. Head office does not sign for a %s until then: see Goals." % [g.career.rank_name_at(int(Luxury.RANK[type])), room_name]
		check(tile.locked and g.menu.hovered == tile and tile.tip == want, "it is padlocked, and its tooltip says why: \"%s\"" % tile.tip)
		tip_whole(tile, "the padlocked %s tile" % room_name)
		say("click (%d, %d)  the padlocked %s tile" % [int(centre_of(tile).x), int(centre_of(tile).y), room_name])
		await press(centre_of(tile))
		await sleep(0.4)
		check(g.tool == "" and is_equal_approx(g.money, money) and g.count_rooms(type) == 0, "a click on it picks nothing up and costs nothing")
		await shot("%s_padlocked" % type)
	for goal in g.career.GOALS:
		if g.career.rank() < int(Luxury.RANK["table"]):
			g.career.done[goal["id"]] = true
	faked("more goals are ticked off, for the rank of %s (career.done): head office now signs for both rooms" % g.career.rank_name())
	await sleep(0.4)
	for type in [Luxury.TABLE, Luxury.SPA]:      # the bigger first: the careless deck has one gap that takes it
		var tile = g.menu.tiles[type]
		var room_name: String = str(g.DEFS[type]["name"])
		var cost: float = float(g.DEFS[type]["cost"])
		check(not tile.locked and not tile.dear, "the %s tile is no longer padlocked, and the purse runs to it" % room_name)
		await click_ctrl(tile, "the %s tile on the shelf" % room_name)
		await sleep(0.4)
		if not check(g.tool == type and g.details.visible and g.details.mode == "build", "a %s is in hand and the info box describes it" % room_name):
			continue
		var r: Dictionary = rows()
		say("   the card: %s" % str(r))
		check(str(r.get("Guests pay", "")).begins_with("$%d" % int(g.DEFS[type]["price"])) and not r.has("Rank"), "the card's Guests pay row reads \"%s\", and it has no Rank row now" % r.get("Guests pay", "(missing)"))
		check((r["text"] as Array).has(Luxury.card_text(type)), "and it says what the room is for")
		details_fit("%s in hand" % room_name)
		check(g.details.global_position.y + g.details.size.y <= g.menu.shelves["build"].global_position.y, "the info box ends above the Build shelf (%d of %d)" % [int(g.details.global_position.y + g.details.size.y), int(g.menu.shelves["build"].global_position.y)])
		await shot("card_%s" % type)
		var spot: Vector2i = free_spot(type)
		if not check(spot.x >= 0, "there is room on the main deck for a %s" % room_name):
			continue
		await point_at(tile_px(spot))
		await move(tile_px(spot) + Vector2(2, 0))
		await move(tile_px(spot))
		check(g.hover == spot and g.can_place(type, spot, g.door), "the pointer is over %s and the ghost fits there" % str(spot))
		check(get_viewport().gui_get_hovered_control() == null, "nothing lies over the deck there (found %s)" % under_pointer())
		money = g.money
		await click_at(tile_px(spot), "the deck at %s, to place the %s" % [str(spot), room_name])
		await sleep(0.5)
		if check(g.count_rooms(type) == 1 and is_equal_approx(g.money, money - cost), "a %s stands there: $%d paid, $%d left" % [room_name, int(cost), int(g.money)]):
			for room in g.rooms:
				if room.type == type:
					built[type] = room
	var out: Vector2 = tile_px(Vector2i(20, 9))
	await move(out)
	await press(out, MOUSE_BUTTON_RIGHT)
	check(g.tool == "", "a right-click puts the tool down")
	await shut_shelf()
	check(g.lux.aboard(g) and g.lux.spas == 1 and g.lux.tables == 1, "the ship has a Spa and a Captain's Table")
	await shot("both_built")
	# Each wants a steward of its own, from the Purser's Office.
	for i in built.size():
		if g.office.waiting("steward").is_empty():
			g.hire("steward")
			faked("nobody is on the quay for Steward, so one is hired without the office (g.hire)")
		else:
			await hire("steward")
	await close_office()
	var staffed := 0
	for room in g.rooms:
		staffed += 1 if g.STAFFED.has(room.type) else 0
	check(g.count_crew("steward") >= staffed, "there is a steward for every room that wants one (%d for %d)" % [g.count_crew("steward"), staffed])


func goals_page(gp, what: String) -> void:
	# One page of the Goals panel: three tiers of rows, none on another, every word inside its box.
	var things: Array = [["the page button", gp.btn_page], ["Done", gp.btn_done], ["the footer", gp.lbl_summary], ["the hint", gp.lbl_hint]]
	var shown := 0
	var tight := ""
	for h in gp.heads:
		if h.visible:
			things.append(["the heading %s" % h.text, h])
	for id in gp.rows:
		var row: Dictionary = gp.rows[id]
		if not row["panel"].visible:
			continue
		shown += 1
		things.append(["the row %s" % id, row["panel"]])
		for k in ["title", "reward", "desc", "progress"]:
			var l: Label = row[k]
			var words: Rect2 = ink_of(l)
			if words.size.x > l.size.x + 2.0 or words.size.y > l.size.y + 2.0:
				tight += "%s %s (%d by %d px in %d by %d); " % [id, k, int(words.size.x), int(words.size.y), int(l.size.x), int(l.size.y)]
		if ink_of(row["title"]).end.x > row["reward"].global_position.x + row["reward"].size.x - ink_of(row["reward"]).size.x:
			tight += "%s title runs into its reward; " % id
	no_overlap(things, what)
	check(tight == "", "%s: every title, reward, description and progress line fits its box (%d goals)%s" % [what, shown, "" if tight == "" else ": " + tight])
	for cell in gp.ladder:
		fits_box(cell["name"], "%s: the rank \"%s\"" % [what, cell["name"].text])


func step_letter() -> void:
	begin(7)
	var cp = g.charter_panel
	check(not cp.visible, "no letter yet: the ship is not home")
	var mark: String = newest()
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(1.2)
	if not check(g.phase == g.PH_PORT and cp.visible and g.charters.offer == LETTER and not g.charters.taken, "back in port, and a commission has opened by itself: \"%s\"" % cp.lbl_title.text):
		return
	var c: Dictionary = g.charters.current()
	fee = g.charters.fee()
	check(g.charters.size == g.ship_size() and is_equal_approx(fee, Charters.fee_for(c, 200, 3)) and g.charters.days == 3 and fee > 10000.0, "the fee is written for a ship of %d on the 3 days planned: %s" % [g.charters.size, Charters.cash(fee)])
	check(cp.lbl_kicker.text == "A COMMISSION  -  BY THE MORNING POST" and cp.lbl_title.text == "The Spotless Voyage", "it is headed \"%s\" / \"%s\"" % [cp.lbl_kicker.text, cp.lbl_title.text])
	var conds: Array = []
	for l in cp.box_conds.get_children():
		conds.append(str(l.text))
	say("   conditions: %s" % " | ".join(PackedStringArray(conds)))
	check(conds.size() == 3 and conds[0] == "-  Taken ill: 2 or fewer" and conds[1] == "-  Breakdowns: 2 or fewer" and conds[2] == "-  Rating: 70% or better", "the conditions are sized for 200: two may be ill and two things may break")
	check(cp.lbl_money.text == "Keep every condition and the fee is %s for the 3 days now planned, paid when you are home: a longer route pays more. Miss one and it is a forfeit of %s and 4 reputation." % [Charters.cash(fee), Charters.cash(fee * 0.25)], "the money line reads \"%s\"" % cp.lbl_money.text)
	var card := Rect2(cp.card.global_position, cp.card.size)
	check(SCREEN.encloses(card) and card.size.y < 700.0, "the card is inside 1280x764 (%s)" % str(card))
	var parts: Array = [["kicker", cp.lbl_kicker], ["title", cp.lbl_title], ["from", cp.lbl_from], ["letter", cp.lbl_letter], ["money", cp.lbl_money], ["accept", cp.btn_accept], ["decline", cp.btn_decline], ["later", cp.btn_later]]
	for l in cp.box_conds.get_children():
		parts.append(["condition", l])
	no_overlap(parts, "the letter")
	for p in parts:
		check(card.encloses(Rect2(p[1].global_position, p[1].size)), "the %s is inside the card" % p[0])
	await shot("letter_by_itself")
	await click_ctrl(cp.btn_later, "Decide later")
	await sleep(0.4)
	check(not cp.visible and g.charters.offer == LETTER and not g.charters.taken, "Decide later puts it on the desk, unanswered")
	await switch_after_a_display()
	var cb = g.menu.btn["cruise"]
	await move(centre_of(cb))
	await sleep(0.6)
	var want: String = "A charter is on offer: The Spotless Voyage, for %s. It goes elsewhere when you sail." % Charters.cash(fee)
	check(cb.badge == "!" and cb.badge_hot and cb.tip.contains(want), "the Cruise button now shouts, and says: \"%s\"" % cb.tip.replace("\n", " | "))
	await shot("letter_waiting")
	var fr: Dictionary = await forecast_rows("a letter on the desk")
	check(str(fr.get("Charter offered", "")) == "The Spotless Voyage, %s" % Charters.cash(fee), "the forecast's first row reads \"%s\"" % fr.get("Charter offered", "(missing)"))
	check(g.details.act == "charter" and g.details.btn_act.is_visible_in_tree() and g.details.btn_act.title == "Read the letter", "and its button reads \"%s\"" % g.details.btn_act.title)
	await click_ctrl(g.details.btn_act, "Read the letter")
	await sleep(0.4)
	check(cp.visible and cp.btn_accept.visible, "the letter opens again, still to be answered")
	mark = newest()
	await click_ctrl(cp.btn_accept, "Accept the commission")
	await sleep(0.5)
	check(not cp.visible and g.charters.taken, "accepted")
	check(g.tannoy.text == str(c["accept"]), "the tannoy says \"%s\"" % g.tannoy.text)
	banner_whole("the acceptance")
	await sleep(0.4)
	fr = rows()
	say("   forecast with the commission taken: %s" % str(fr))
	check(str(fr.get("Charter", "")) == "The Spotless Voyage, %s" % Charters.cash(fee) and str(fr.get("Taken ill", "")) == "2 or fewer" and str(fr.get("Breakdowns", "")) == "2 or fewer" and str(fr.get("Rating", "")) == "70% or better", "the forecast lists the commission and its three conditions")
	details_fit("the forecast with a commission")
	await shot("forecast_chartered")
	await close_details()
	await open_shelf()
	check(g.menu.cruise["charter"].sub == "Spotless Voyage" and not g.menu.cruise["charter"].locked, "the shelf's Charter button reads \"%s\"" % g.menu.cruise["charter"].sub)
	await click_ctrl(g.menu.cruise["charter"], "Charter on the shelf")
	await sleep(0.4)
	check(cp.visible and cp.lbl_kicker.text == "COMMISSION ACCEPTED" and not cp.btn_accept.visible and cp.btn_later.text == "Close", "it shows the letter again, accepted, with only \"%s\" to press" % cp.btn_later.text)
	await shot("letter_accepted")
	await click_ctrl(cp.btn_later, "Close")
	await sleep(0.3)


func step_chartered() -> void:
	begin(8)
	await stock_hold()
	var money: float = g.money
	if not await board("the chartered cruise"):
		return
	check(g.charters.taken and g.charters.size == mini(200, g.ship_size()), "the commission sails with her (written for %d)" % g.charters.size)
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_SEA and g.day_t > 20.0, 300.0, "the first morning at sea")
	if not check(g.phase == g.PH_SEA, "at sea: %s" % g.lbl_status.text):
		return
	await set_speed(1)
	var fr: Dictionary = await forecast_rows("at sea, under charter")
	check(str(fr.get("Charter", "")) == "The Spotless Voyage, %s" % Charters.cash(fee), "the forecast still heads with \"%s\"" % fr.get("Charter", "(missing)"))
	var ill: String = str(fr.get("Taken ill", ""))
	var broke: String = str(fr.get("Breakdowns", ""))
	check(ill == ("2 or fewer" if g.v_ill == 0 else "2 or fewer: %d so far" % g.v_ill) and broke == ("2 or fewer" if g.v_breaks == 0 else "2 or fewer: %d so far" % g.v_breaks), "the conditions count as she goes: Taken ill \"%s\", Breakdowns \"%s\" (%d ill, %d broken)" % [ill, broke, g.v_ill, g.v_breaks])
	details_fit("the forecast at sea, under charter")
	await shot("conditions_at_sea")
	await close_details()
	await to_report(600.0)
	if g.phase != g.PH_REPORT:
		return
	var rep: String = await report_fits("the chartered cruise")
	kept = bool(g.charters.result.get("kept", false))
	var line := ""
	for l in rep.split("\n"):
		if l.begins_with("Charter "):
			line = l
	if kept:
		check(line == "Charter kept: The Spotless Voyage. Fee of %s paid." % Charters.cash(fee), "the report says: \"%s\"" % line)
	else:
		check(line == "Charter lost: The Spotless Voyage (%s). Forfeit %s and 4 reputation." % [str(g.charters.result.get("miss", "")), Charters.cash(fee * 0.25)], "the report says: \"%s\"" % line)
		note("the commission was lost (%s): %d ill, %d breakdowns, rating %d%%. The careless ship has three engineers and nine cleaners for 200" % [str(g.charters.result.get("miss", "")), g.v_ill, g.v_breaks, int(g.rating)])
	check(g.report_panel.drawn_text().contains(line) and line != "", "and the line is in the text the report draws")
	check(g.charters.won + g.charters.lost == 1 and is_equal_approx(g.charters.earned, fee if kept else 0.0), "the tally: %d kept, %d lost, %s in fees" % [g.charters.won, g.charters.lost, Charters.cash(g.charters.earned)])
	say("   money: $%d before Board, $%d now" % [int(money), int(g.money)])
	await shot("report_chartered")


func step_goals_and_save() -> void:
	begin(9)
	var cp = g.charter_panel
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(1.2)
	check(g.phase == g.PH_PORT and cp.visible and not g.charters.taken and g.charters.offer == LETTER, "home again, and the next letter has opened by itself")
	if cp.visible:
		await click_ctrl(cp.btn_later, "Decide later")
		await sleep(0.4)
	await click_ctrl(g.hud["goals"], "Goals on the top bar")
	await sleep(0.6)
	var gp = g.career_panel
	if check(gp.visible, "the Goals panel opens"):
		var tally := " Charters kept: %d of 1, for %s." % [1 if kept else 0, g.career.money_text(fee if kept else 0.0)]
		check(gp.lbl_summary.text.ends_with(tally), "its footer ends \"%s\"" % tally.strip_edges())
		say("   footer: %s" % gp.lbl_summary.text)
		fits_box(gp.lbl_summary, "the footer's line")
		no_overlap([["summary", gp.lbl_summary], ["hint", gp.lbl_hint], ["Done", gp.btn_done]], "the Goals footer")
		await shot("goals_tally")
		# Five tiers, three columns: the panel opens one tier along for a captain past the first and two along for one past the second, and a button steps on to the last and then back to the first.
		var last: int = g.career.TIERS.size() - 3
		check(gp.btn_page.visible and gp.page == last and gp.btn_page.text == "<  Earlier goals", "with the first two tiers done it opens on the last page, and its button reads \"%s\"" % gp.btn_page.text)
		var heads_now: Array = gp.heads.filter(func(h): return h.visible).map(func(h): return h.text)
		check(gp.page == last and gp.btn_page.text == "<  Earlier goals" and heads_now == ["Floating Empire", "Ruling the Waves", "The Next Ship"], "the last page is headed %s, and the button reads \"%s\"" % [str(heads_now), gp.btn_page.text])
		goals_page(gp, "Goals, the last page")
		await shot("goals_last")
		await click_ctrl(gp.btn_page, "Earlier goals")
		await sleep(0.4)
		check(gp.page == 0 and gp.btn_page.text == "Later goals  >", "the first three tiers, and the button now reads \"%s\"" % gp.btn_page.text)
		var shown: Array = []
		for h in gp.heads:
			if h.visible:
				shown.append(h.text)
		check(shown == ["Finding Your Sea Legs", "Going Concern", "Floating Empire"], "its columns are headed %s" % str(shown))
		goals_page(gp, "Goals, the earlier page")
		await shot("goals_earlier")
		await click_ctrl(gp.btn_page, "Later goals")
		await sleep(0.4)
		shown = []
		for h in gp.heads:
			if h.visible:
				shown.append(h.text)
		check(gp.page == 1 and shown == ["Going Concern", "Floating Empire", "Ruling the Waves"], "Later goals turns to %s" % str(shown))
		var admiral := 0
		for goal in g.career.GOALS:
			if str(goal["tier"]) == "admiral" and gp.rows[goal["id"]]["panel"].visible:
				admiral += 1
		check(admiral == 9, "all nine of the Admiral's goals are on it (%d)" % admiral)
		check(gp.rows["cucumber_shortage"]["progress"].text != "" and gp.rows["top_table"]["progress"].text != "", "the Spa's and the Captain's Table's goals count what the first cruise did: \"%s\" and \"%s\"" % [gp.rows["cucumber_shortage"]["progress"].text, gp.rows["top_table"]["progress"].text])
		goals_page(gp, "Goals, the later page")
		await shot("goals_later")
		await click_ctrl(gp.btn_done, "Done")
		await sleep(0.4)
	# ---- save, New game, load
	var money: float = g.money
	var voyage: int = g.voyage
	var rooms: int = g.rooms.size()
	var crew: Array = crew_sheet()
	var won: int = g.charters.won
	var lost: int = g.charters.lost
	var earned: float = g.charters.earned
	var size: int = g.charters.size
	var spa_n: int = g.career.t_spa
	var covers: int = g.career.t_covers
	var stars: int = g.gazette.stars
	var on_file: int = g.gazette.history.size()
	var mean_was: float = g.gazette.mean()
	check(on_file == 2 and g.follies.count() == 1 and g.follies.has("barge") and g.follies.lit, "before the save: %s, two cruises on file, the Fireworks Barge and its switch on" % g.gazette.name_of(stars))
	await click_ctrl(g.hud["menu"], "Menu on the top bar")
	await sleep(0.4)
	check(g.menu_bg.visible, "the menu opens")
	var slot: Array = g.menu_rows[3]
	await click_ctrl(slot[2], "Save, on the Slot 3 row")
	await sleep(0.5)
	check(SaveGame.exists(3) and SaveGame.path(3).begins_with("user://playtest/"), "slot 3 is written (in the playtest's own folder)")
	check(g.tannoy.text == "Game saved in slot 3.", "the tannoy says \"%s\"" % g.tannoy.text)
	await shot("saved")
	var ng: Button = null
	for ch in g.menu_panel.get_children():
		if ch is Button and ch.text == "New game":
			ng = ch
	await click_ctrl(ng, "New game")
	await sleep(0.3)
	check(ng.text == "Sure? Click again", "it asks \"%s\"" % ng.text)
	var old_id: int = g.get_instance_id()
	await click_ctrl(ng, "New game, again")
	var fresh: bool = await wait_for(func(): return is_instance_valid(g) and g.get_instance_id() != old_id and g.menu != null, 20.0, "a new game")
	await sleep(1.5)
	if not check(fresh and g.rooms.is_empty() and g.crew.is_empty() and g.voyage == 0, "a brand new game: no rooms, no crew, cruise 1"):
		return
	check(g.charters.won == 0 and g.charters.lost == 0 and g.charters.earned == 0.0 and g.charters.offer == "" and not g.charters.taken and g.charters.size == 0, "the new game has no commission and no tally (%s)" % g.charters.summary())
	check(g.refit.level("tenders") == 0 and g.refit.level("hold") == 0 and g.refit.level("lifeboats") == 0 and g.prov.capacity == 360, "and nothing bought in Dry Dock: no Tenders, the hold she was launched with (%d)" % g.prov.capacity)
	check(not g.charter_panel.visible and g.menu.btn["cruise"].tip == "", "no letter is showing and the Cruise button has nothing to say")
	check(g.gazette.stars == 1 and g.gazette.history.is_empty() and g.gazette.fare_mult() == 1.0 and g.hud["stars"].tooltip_text == "The Shipping Gazette gives her one star.\nNext star wants: a cruise rated 60% or better.", "the new game has one star and no cruises on file: \"%s\"" % g.hud["stars"].tooltip_text.replace("\n", " / "))
	check(g.follies.count() == 0 and not g.follies.lit and not g.follies.fired and g.follies.shelf_sub() == "No barge yet" and g.follies.cruise_cost() == 0.0, "and no follies: the Fireworks switch reads \"%s\"" % g.follies.shelf_sub())
	await click_ctrl(g.hud["goals"], "Goals on the top bar")
	await sleep(0.6)
	check(g.career_panel.visible and not g.career_panel.lbl_summary.text.contains("Charters kept"), "the new game's Goals footer has no tally: \"%s\"" % g.career_panel.lbl_summary.text)
	await shot("new_game_goals")
	await click_ctrl(g.career_panel.btn_done, "Done")
	await sleep(0.4)
	await click_ctrl(g.hud["menu"], "Menu on the top bar")
	await sleep(0.4)
	slot = g.menu_rows[3]
	check(slot[1].text.begins_with("Slot 3: Cruise %d, " % voyage), "Slot 3 is still listed: \"%s\"" % slot[1].text)
	await click_ctrl(slot[3], "Load, on the Slot 3 row")
	await sleep(1.0)
	check(not g.menu_bg.visible and g.phase == g.PH_PORT and g.voyage == voyage, "the save loads: in port, after cruise %d" % voyage)
	check(is_equal_approx(g.money, money) and g.rooms.size() == rooms and g.total_beds() == 208 and g.upper_deck, "the money and the ship are the same ($%d, %d rooms, %d beds on two decks)" % [int(g.money), g.rooms.size(), g.total_beds()])
	check(g.lux.aboard(g) and g.lux.spas == 1 and g.lux.tables == 1 and g.career.t_spa == spa_n and g.career.t_covers == covers, "the Spa and the Captain's Table are back, and so are their tallies (%d treatments, %d dinners)" % [g.career.t_spa, g.career.t_covers])
	check(crew_sheet() == crew, "every crew member is back (%d of them)" % g.crew.size())
	check(g.gazette.stars == stars and g.gazette.history.size() == on_file and is_equal_approx(g.gazette.mean(), mean_was) and g.hud["stars"].tooltip_text.begins_with("The Shipping Gazette gives her %s." % g.gazette.name_of(stars)), "the Gazette's stars are back (%s), with both cruises on file" % g.gazette.name_of(g.gazette.stars))
	check(g.follies.count() == 1 and g.follies.has("barge") and g.follies.lit and not g.follies.fired and g.follies.shelf_sub() == "Lit: $1,200" and g.follies.view.is_visible_in_tree(), "and so is the Fireworks Barge, switched on (\"%s\")" % g.follies.shelf_sub())
	check(g.refit.is_maxed("tenders") and g.refit.is_maxed("hold") and g.refit.is_maxed("lifeboats") and g.prov.capacity == 2000 and g.pax_limit() == 200, "the Tenders, the Hold of %d and the Lifeboats are still fitted" % g.prov.capacity)
	check(g.stops == ["sangria_sands"], "the route by tender is still planned: %s" % str(g.stops))
	check(g.charters.won == won and g.charters.lost == lost and is_equal_approx(g.charters.earned, earned), "the tally is back: %d kept, %d lost, %s" % [g.charters.won, g.charters.lost, Charters.cash(g.charters.earned)])
	check(g.charters.offer == LETTER and not g.charters.taken and g.charters.size == size and is_equal_approx(g.charters.fee(), fee), "and so is the letter left on the desk, at the same fee (%s for a ship of %d)" % [Charters.cash(g.charters.fee()), g.charters.size])
	check(not g.charter_panel.visible, "it does not open by itself a second time: it was read before the save")
	var cb = g.menu.btn["cruise"]
	await move(centre_of(cb))
	await sleep(0.6)
	check(cb.badge_hot and cb.tip.contains("A charter is on offer: The Spotless Voyage"), "the Cruise button remembers it: \"%s\"" % cb.tip.replace("\n", " | "))
	top_bar_clear("loaded")
	every_banner_fits()
	await shot("loaded")
