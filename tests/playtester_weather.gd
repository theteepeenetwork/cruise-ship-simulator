extends "res://tests/playtester_voyage.gd"
# Cruise Shipulator - two rough cruises, played by a pilot made of code.
#
# Run in a real window:
#   godot --path . -- --playtest=weather --silent
#
# It starts on the test ship with a storm forecast and plays the weather with real mouse
# events, the way tests/playtester_voyage.gd plays the rest: the weather glass and its
# tooltip, the forecast and what it says a storm costs, "Go round it" and back again, a
# cruise the long way round (the fuel is paid at the gangway and the ship meets a chop),
# the homecoming and the next forecast, then a second cruise straight through the storm:
# Board's warning, the thunder, the Pool shut, a queasy passenger, and the report.
# All along it checks that nothing lies over the top bar's buttons, that every announcement
# fits the banner's four rows and that the forecast and the report fit their panels.
# What it SETS UP rather than waits for is printed as WEATHER SETUP lines.
# Screenshots go to weather_NN_name.png in the project folder (git ignores them), and its
# saves to a "playtest" folder of their own, which it removes.

const Weather = preload("res://scripts/weather.gd")

const WEATHER_STEPS := {
	1: "The weather glass: its place in the top bar, its tooltip, a click",
	2: "The forecast for a storm, and Go round it",
	3: "The long way round: the fuel at the gangway, a chop at sea",
	4: "The report, the homecoming and the next forecast",
	5: "Straight through: Board's warning, the Pool shut, the queasy",
	6: "The storm's report, and every announcement in four rows",
}

var bill := 0.0


func _ready() -> void:
	steps = WEATHER_STEPS
	tag = "WEATHER"
	stem = "weather"
	run()


# ---------------------------------------------------------------- reading the screen
func ink(c: Control) -> Rect2:
	# Where a control actually puts something on screen: a label is as wide as its words, not its box.
	if c is Label:
		return Rect2(c.global_position, c.get_minimum_size())
	return Rect2(c.global_position, c.size)


func top_bar_clear(when: String) -> void:
	# Nothing in the top bar may lie on anything else in it: the glass beside the Tannoy button least of all.
	var glass: Control = g.hud["glass"]
	var things: Array = []
	for ch in glass.get_parent().get_children():
		if ch is Control and ch.is_visible_in_tree() and ch.size.y <= 48.0 and (ch is Button or ch is Label or ch == glass or ch == g.hud.get("stars")):      # and the Gazette's stars
			if ch is Label and ch.text == "":
				continue
			things.append(ch)
	var clash := ""
	for i in things.size():
		for j in range(i + 1, things.size()):
			if ink(things[i]).intersects(ink(things[j])):
				clash += "%s %s on %s %s; " % [things[i].get_class(), str(ink(things[i])), things[j].get_class(), str(ink(things[j]))]
	check(clash == "", "%s: nothing in the top bar overlaps anything else (%d things)%s" % [when, things.size(), "" if clash == "" else ": " + clash])
	var status_end: float = ink(g.lbl_status).end.x
	check(status_end + 4.0 <= glass.global_position.x, "%s: the top bar's line (\"%s\") stops short of the glass (ends at %d, glass at %d)" % [when, g.lbl_status.text, int(status_end), int(glass.global_position.x)])
	if g.hud.has("stars") and g.hud["stars"].is_visible_in_tree():
		check(status_end + 4.0 <= g.hud["stars"].global_position.x and g.hud["stars"].global_position.x + g.hud["stars"].size.x <= glass.global_position.x, "%s: the Gazette's stars sit between the line and the glass (%d to %d)" % [when, int(g.hud["stars"].global_position.x), int(g.hud["stars"].global_position.x + g.hud["stars"].size.x)])
	check(glass.global_position.x + glass.size.x <= g.hud["tannoy"].global_position.x, "%s: the glass ends before the Tannoy button begins (%d, %d)" % [when, int(glass.global_position.x + glass.size.x), int(g.hud["tannoy"].global_position.x)])


func tooltip_on_screen() -> Dictionary:
	# The engine's own tooltip, if one is up: its words and where it is.
	var found := {}
	var todo: Array = [get_tree().root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		for ch in n.get_children(true):
			if ch is Window and ch != get_tree().root:
				if ch.visible:
					var words: Array = ch.find_children("*", "Label", true, false)
					if not words.is_empty() and str(words[0].text) != "":
						found = {"text": str(words[0].text), "rect": Rect2(Vector2(ch.position), Vector2(ch.size))}
			else:
				todo.append(ch)
	return found


func said_since(mark: String) -> Array:
	# What the tannoy has said since the announcement `mark` was its newest (the log keeps the newest first, and forgets the oldest).
	var out: Array = []
	for line in g.tannoy.history:
		if str(line) == mark:
			break
		out.append(str(line))
	return out


func newest() -> String:
	return str(g.tannoy.history[0]) if not g.tannoy.history.is_empty() else ""


var heard := {}      # every announcement of the session -> the rows the banner needs for it


func listen() -> void:
	# Called every frame: the tannoy's log forgets, so what it says is measured as it is said.
	if not is_instance_valid(g) or g.tannoy == null or g.tannoy.history.is_empty():
		return
	for line in g.tannoy.history:
		if heard.has(str(line)):
			break
		heard[str(line)] = g.tannoy.rows_of(str(line), g.tannoy.AREA.size.x - 130.0, 15, 99)


func _process(delta: float) -> void:
	super._process(delta)
	listen()


func every_banner_fits() -> void:
	var worst := 0
	var longest := ""
	for line in heard:
		if int(heard[line]) > worst:
			worst = int(heard[line])
			longest = line
	check(heard.size() > 0 and worst <= g.tannoy.ROWS, "all %d announcements of the session fit the banner's %d rows (the longest takes %d: \"%s\")" % [heard.size(), g.tannoy.ROWS, worst, longest])


func stock_hold() -> void:
	# The hold first, as the tour taught: otherwise the first press of Board is about the shopping.
	await click_ctrl(g.menu.btn["cruise"], "Cruise on the bottom bar")
	await sleep(0.3)
	await click_ctrl(g.menu.cruise["provisions"], "Provisions on the shelf")
	await sleep(0.4)
	check(g.prov_panel.visible, "the provisions panel opens")
	await click_ctrl(g.prov_panel.btn_auto, "Auto-fill")
	await sleep(0.3)
	await click_ctrl(g.prov_panel.btn_done, "Done")
	await sleep(0.3)
	if g.menu.open != "":
		await click_ctrl(g.menu.btn["cruise"], "Cruise again, to put the shelf away")
		await sleep(0.3)


func report_fits(what: String) -> String:
	await sleep(1.0)
	var rep: String = g.last_report
	check(g.report_panel.visible and SCREEN.encloses(Rect2(g.report_panel.global_position, g.report_panel.size)), "%s: the report is on screen" % what)
	check(g.report_panel.global_position.y + g.report_panel.size.y <= g.menu.BAR_Y, "%s: the report ends above the bottom bar" % what)
	var body: RichTextLabel = g.report_panel.body
	check(g.report_panel.fits() and body.get_content_height() <= int(body.size.y), "%s: the report fits its sheet without scrolling (%d of %d px, %d lines)" % [what, body.get_content_height(), int(body.size.y), body.get_line_count()])
	check(not Rect2(body.global_position, body.size).intersects(Rect2(g.btn_next.global_position, g.btn_next.size)), "%s: the text stops above the Back to port button" % what)
	for line in rep.split("\n"):
		if line.begins_with("Weather") or line.begins_with("Profit") or line.begins_with("Passengers") or line.begins_with("Running costs"):
			say("   report: %s" % line)
	return rep


func to_report(secs: float) -> void:
	await close_details()
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_REPORT, secs, "the cruise report")
	check(g.phase == g.PH_REPORT, "the cruise ends in a report")


# ================================================================ the session
func run() -> void:
	Input.warp_mouse(Vector2(640.0, 400.0))      # the real pointer starts in the middle of the deck
	await sleep(1.5)
	var w = g.weather
	step = 1
	if not check(w.on and g.phase == g.PH_PORT and g.count_rooms("pool") > 0, "started in port on the test ship, with the weather on and a Pool aboard"):
		finish()
		return
	w.force = Weather.STORM
	faked("every forecast is a storm (weather.force = STORM): the harbour office's dice are not waited for, and the maiden voyage is not spared")
	await frames(4)
	say("Ship: %d rooms, %d beds, %d crew, $%d. Top bar: %s" % [g.rooms.size(), g.total_beds(), g.crew.size(), int(g.money), g.lbl_status.text])
	await step_glass()
	await step_forecast()
	await step_round()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_home()
	await step_storm()
	if g.phase != g.PH_REPORT:
		finish()
		return
	await step_storm_report()
	finish()


func step_glass() -> void:
	begin(1)
	var w = g.weather
	var glass: Control = g.hud["glass"]
	await shot("start")
	top_bar_clear("in port")
	check(glass.shown == Weather.STORM, "the glass shows a storm (state %d)" % glass.shown)
	if not await reachable(glass, "the weather glass"):
		return
	# The engine shows its tooltip where the real pointer rests, so for this one the pointer is put there.
	await point_at(centre_of(glass))
	await sleep(1.4)
	var tip: Dictionary = tooltip_on_screen()
	check(glass.tooltip_text == w.glass_tip(g) and glass.tooltip_text.begins_with("Forecast for the next cruise: storm") and glass.tooltip_text.ends_with("Click for the forecast."), "the glass's tooltip is set to \"%s\"" % glass.tooltip_text)
	if check(not tip.is_empty(), "a tooltip comes up when the pointer rests on the glass"):
		check(str(tip["text"]) == glass.tooltip_text, "it reads \"%s\"" % str(tip["text"]))
		check(SCREEN.encloses(tip["rect"]), "all of it is on screen (%s)" % str(tip["rect"]))
		var lap: Rect2 = Rect2(tip["rect"]).intersection(Rect2(glass.global_position, glass.size))
		check(lap.get_area() <= 0.15 * glass.size.x * glass.size.y, "and it leaves the glass it describes in view (it laps %d by %d px of the glass's corner: the engine puts a tooltip this long to the left of the pointer)" % [int(lap.size.x), int(lap.size.y)])
	await shot("glass_tip")
	check(not g.menu.show_forecast, "the forecast is shut to begin with")
	await click_ctrl(glass, "the weather glass")
	await sleep(0.5)
	check(g.menu.show_forecast and g.details.visible and g.details.mode == "forecast", "a click on the glass opens the forecast")
	details_fit("forecast, opened from the glass")
	await shot("forecast_from_glass")
	await click_ctrl(glass, "the weather glass again")
	await sleep(0.4)
	check(not g.menu.show_forecast and not (g.details.visible and g.details.mode == "forecast"), "and a second click shuts it")
	Input.warp_mouse(Vector2(640.0, 400.0))      # the real pointer goes back to the middle of the deck, where it bothers nothing (and no later playtest)
	await sleep(0.3)      # and its own motion event is let through before the next made-up one: arriving after, it took the hover off the forecast button


func step_forecast() -> void:
	begin(2)
	var w = g.weather
	bill = w.round_cost(g)
	var fb = g.menu.btn["forecast"]
	var through: Dictionary = await forecast_rows("a storm ahead, sailing straight through")
	var net_through: int = g.forecast_net()
	var fc: Dictionary = g.forecast()
	var out_through: int = roundi(float(fc["costs"]))
	var toll_through: int = roundi(float(fc["rough"]))
	var after_through: int = roundi(float(fc["after"]))
	var saves: int = roundi(float(fc["saved"]))
	check(str(through.get("Weather", "")).begins_with("Storm: the Pool shut, "), "the Weather row reads \"%s\"" % through.get("Weather", "(missing)"))
	check(after_through > 0 and str(through.get("Rough seas", "")).replace(",", "") == Weather.toll_text("$%d" % toll_through, "$%d" % after_through, toll_through > 0), "the Rough seas row reads \"%s\" (the storm: $%d on the day, $%d after)" % [through.get("Rough seas", "(missing)"), toll_through, after_through])
	var offer: String = str(through.get("Detour", ""))
	check(offer == Weather.offer_text(g.details.money(int(bill)), g.details.money(saves)) and saves > 0, "the Detour row sets the price beside the saving: \"%s\"" % (offer if offer != "" else "(missing)"))
	check(not through.has("Going round"), "there is no Going round row until it is chosen")
	var act = g.details.btn_act
	check(g.details.act == "course" and act.is_visible_in_tree() and act.title == "Go round it: $%d of fuel" % int(bill), "the panel's button reads \"%s\"" % act.title)
	check(fb.figure.replace(",", "").ends_with("$%d" % absi(net_through)), "the forecast button on the bar agrees with the panel (\"%s %s\")" % [fb.title, fb.figure])
	await move(centre_of(act))
	await sleep(0.7)
	check(g.menu.hovered == act and g.menu.tip_key != "" and act.tip.contains("one step calmer"), "its tooltip reads \"%s\"" % act.tip)
	await shot("forecast_storm")
	var money: float = g.money
	await click_ctrl(act, "Go round it")
	await sleep(0.5)
	var round: Dictionary = rows()
	say("   forecast going round: %s" % str(round))
	fc = g.forecast()
	check(w.go_round, "the long way round is chosen")
	check(g.money == money, "nothing is paid yet: the fuel is bought at the gangway ($%d still)" % int(g.money))
	check(str(round.get("Weather", "")).begins_with("Going round the storm: a chop instead, "), "the Weather row now reads \"%s\"" % round.get("Weather", "(missing)"))
	check(str(round.get("Going round", "")) == Weather.offer_text(g.details.money(int(bill)), g.details.money(saves)), "the Going round row reads \"%s\"" % round.get("Going round", "(missing)"))
	check(not round.has("Detour"), "and the offer has gone")
	check(roundi(float(fc["costs"])) == out_through + int(bill), "Money out is up by the fuel ($%d to $%d)" % [out_through, roundi(float(fc["costs"]))])
	var toll_round: int = roundi(float(fc["rough"]))
	var after_round: int = roundi(float(fc["after"]))
	check(absi((toll_through + after_through) - (toll_round + after_round) - saves) <= 2 and after_round > 0 and after_round < after_through, "the Rough seas sums are down by the saving, to a chop's ($%d + $%d to $%d + $%d)" % [toll_through, after_through, toll_round, after_round])
	check(str(round.get("Rough seas", "")).replace(",", "") == Weather.toll_text("$%d" % toll_round, "$%d" % after_round, toll_round > 0), "and the row follows: \"%s\"" % round.get("Rough seas", "(missing)"))
	check(absi(g.forecast_net() - (net_through - int(bill) + toll_through - toll_round)) <= 2, "the bottom line moves by the fuel, less what is no longer set aside for the day ($%d to $%d)" % [net_through, g.forecast_net()])
	await sleep(0.4)
	check(fb.figure.replace(",", "").ends_with("$%d" % absi(g.forecast_net())), "the forecast button on the bar follows (\"%s %s\")" % [fb.title, fb.figure])
	check(act.title == "Sail straight through after all", "the button now reads \"%s\"" % act.title)
	check(g.hud["glass"].shown == Weather.CHOPPY and g.hud["glass"].tooltip_text.contains("going round the storm"), "the glass swings round to a chop: \"%s\"" % g.hud["glass"].tooltip_text)
	details_fit("forecast, going round")
	top_bar_clear("going round")
	await shot("forecast_round")
	await click_ctrl(act, "Sail straight through after all")
	await sleep(0.5)
	check(not w.go_round and g.forecast_net() == net_through and rows().has("Detour") and g.hud["glass"].shown == Weather.STORM, "a change of mind puts everything back ($%d)" % g.forecast_net())
	await click_ctrl(g.details.btn_act, "Go round it, and this time mean it")
	await sleep(0.4)
	check(w.go_round, "going round again")
	await close_details()


func step_round() -> void:
	begin(3)
	var w = g.weather
	await stock_hold()
	var money: float = g.money
	var mark: String = newest()
	await click_ctrl(g.menu.btn["board"], "BOARD")
	await sleep(0.5)
	var presses := 1
	while g.phase == g.PH_PORT and presses < 4:
		note("press %d of Board did not sail. The tannoy said: \"%s\"" % [presses, g.tannoy.text])
		check(not g.tannoy.text.contains("storm"), "Board has nothing to say about the storm when the long way round is chosen")
		if g.prov_panel.visible:
			await click_ctrl(g.prov_panel.btn_done, "Done, on the provisions panel Board opened")
		money = g.money
		await click_ctrl(g.menu.btn["board"], "BOARD, press %d" % (presses + 1))
		await sleep(0.5)
		presses += 1
	if not check(g.phase != g.PH_PORT, "the cruise starts"):
		return
	check(is_equal_approx(w.v_cost, bill) and w.sailing == Weather.CHOPPY and w.outlook_was == Weather.STORM, "the course is the long way round: $%d of fuel, a chop ahead" % int(w.v_cost))
	check(absf(g.money + g.v_wages - (money + g.v_tickets - bill)) < 0.01, "the money moved: $%d before Board, $%d of tickets in and $%d of fuel out, $%d now (and $%d of wages since)" % [int(money), int(g.v_tickets), int(bill), int(g.money), int(g.v_wages)])
	check(is_equal_approx(g.v_upkeep, bill), "and the fuel is on the running costs ($%d so far)" % int(g.v_upkeep))
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_SEA and g.day_t > 4.0, 90.0, "the ship to leave the quay")
	if not check(g.phase == g.PH_SEA, "at sea: %s" % g.lbl_status.text):
		return
	await set_speed(1)
	var glass: Control = g.hud["glass"]
	check(w.today == Weather.CHOPPY and glass.shown == Weather.CHOPPY and g.lbl_status.text.contains("at sea, choppy"), "day one is choppy, and the top bar says so: \"%s\"" % g.lbl_status.text)
	check(glass.tooltip_text == "Choppy today. The Pool is half the fun.", "the glass's tooltip reads \"%s\"" % glass.tooltip_text)
	var morning := ""
	for line in said_since(mark):
		if line.contains("This is the long way round."):
			morning = line
	check(morning != "", "the tannoy's morning line owns up to the detour: \"%s\"" % morning)
	top_bar_clear("at sea in a chop")
	var pool = null
	for r in g.rooms:
		if r.type == "pool":
			pool = r
	check(float(g.closed_until.get("pool", 0.0)) == 0.0 and w.joy("pool") == 0.5, "the Pool is open in a chop, and half the fun")
	await click_room(pool, "the Pool")
	var pr: Dictionary = rows()
	check(str(pr.get("Weather", "")) == "Choppy: half the fun today", "its details have a Weather row: \"%s\"" % pr.get("Weather", "(missing)"))
	details_fit("the Pool in a chop")
	await shot("chop_at_sea")
	await forecast_rows("at sea, the long way round")
	check(str(rows().get("Weather", "")) == "Choppy today, the long way round", "at sea the forecast's Weather row reads \"%s\"" % rows().get("Weather", "(missing)"))
	check(not g.details.btn_act.is_visible_in_tree() or g.details.act != "course", "and there is no changing course now")
	await shot("forecast_at_sea")
	begin(4)
	await to_report(420.0)


func step_home() -> void:
	begin(4)
	var w = g.weather
	var rep: String = await report_fits("the long way round")
	var line := "Weather: went round a storm for $%d of fuel and met a chop instead. %d rough days, %d queasy." % [int(bill), w.v_rough, w.v_queasy]
	check(rep.contains("\n" + line + "\n") and w.v_rough >= 1, "the report says: \"%s\"" % line)
	check(g.report_panel.drawn_text().contains("Weather: went round a storm"), "and the line is in the text the report draws")
	check(g.v_upkeep >= bill, "Running costs include the fuel ($%d)" % int(g.v_upkeep))
	await shot("report_round")
	var mark: String = newest()
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(0.8)
	check(g.phase == g.PH_PORT and not g.report_panel.visible, "back in port")
	check(not w.go_round and w.outlook(g) == Weather.STORM and g.hud["glass"].shown == Weather.STORM, "the long way round was for one cruise: the next forecast is a storm again, undecided")
	check(float(g.closed_until.get("pool", 0.0)) == 0.0, "nothing is left shut at the quay")
	var news: String = " | ".join(PackedStringArray(said_since(mark)))
	say("   homecoming: %s" % news)
	if news.contains("The shipyard has mended"):
		note("the shipyard had a bill to read out, which takes the forecast's place on the tannoy")
	else:
		check(news.contains(Weather.POSTED[Weather.STORM]), "the tannoy posts the new forecast (\"%s\")" % Weather.POSTED[Weather.STORM])
	banner_whole("the homecoming announcement")
	top_bar_clear("home again")
	await shot("home_again")


func step_storm() -> void:
	begin(5)
	var w = g.weather
	await stock_hold()
	var mark: String = newest()
	var money: float = g.money
	await click_ctrl(g.menu.btn["board"], "BOARD, with the storm undecided")
	await sleep(0.5)
	var warned := ""
	var other := ""
	var presses := 1
	while g.phase == g.PH_PORT and presses < 5:
		var text: String = g.tannoy.text
		say("   press %d did not sail. The tannoy: \"%s\"" % [presses, text])
		if text.contains("A storm is forecast"):
			warned = text
			banner_whole("Board's warning about the storm")
			await shot("board_storm_warning")
		elif not g.prov_panel.visible:
			other = text
		if g.prov_panel.visible:
			await click_ctrl(g.prov_panel.btn_done, "Done, on the provisions panel Board opened")
		money = g.money
		await click_ctrl(g.menu.btn["board"], "BOARD, press %d" % (presses + 1))
		await sleep(0.5)
		presses += 1
	if warned.begins_with(Weather.BOARD_ALSO):
		# Board had another warning to give as well, so the storm went ahead of it in a few words.
		check(warned.length() > Weather.BOARD_ALSO.length() + 20, "Board had something else to say, and put the storm ahead of it: \"%s\"" % warned)
	else:
		check(warned.contains("you are set to sail straight through it") and warned.contains("the long way round for $%d." % int(w.round_cost(g))) and warned.ends_with("Press Board again to sail anyway."), "Board warned once about the storm, with the price of going round: \"%s\"" % warned)
	if not check(g.phase != g.PH_PORT, "the cruise starts (after %d presses)" % presses):
		return
	check(w.v_cost == 0.0 and w.sailing == Weather.STORM and absf(g.money + g.v_wages - (money + g.v_tickets)) < 0.01, "straight through: no fuel bought, a storm ahead ($%d + $%d of tickets = $%d, and $%d of wages since)" % [int(money), int(g.v_tickets), int(g.money), int(g.v_wages)])
	var thunder: int = int(g.audio.played.get("thunder", 0)) if g.audio != null else -1
	await set_speed(4)
	await wait_for(func(): return g.phase == g.PH_SEA and g.day_t > 4.0, 90.0, "the ship to leave the quay")
	if not check(g.phase == g.PH_SEA, "at sea: %s" % g.lbl_status.text):
		return
	await set_speed(1)
	var glass: Control = g.hud["glass"]
	check(w.today == Weather.STORM and glass.shown == Weather.STORM and g.lbl_status.text.contains("at sea, storm"), "day one is a storm, and the top bar says so: \"%s\"" % g.lbl_status.text)
	check(glass.tooltip_text == "Storm today. The Pool is shut.", "the glass's tooltip reads \"%s\"" % glass.tooltip_text)
	if g.audio != null:
		check(int(g.audio.played.get("thunder", 0)) == thunder + 1, "the thunder was asked for once (%d)" % int(g.audio.played.get("thunder", 0)))
	var morning := ""
	for line in said_since(mark):
		for m in Weather.MORNING[Weather.STORM]:
			if line.begins_with(m):
				morning = line
	check(morning != "", "the tannoy's morning line: \"%s\"" % morning)
	top_bar_clear("at sea in a storm")
	var green: Array = g.pax.filter(func(p): return p.queasy)
	check(green.size() == w.v_queasy and green.size() > 0, "%d of %d passengers woke up queasy" % [green.size(), g.pax.size()])
	var pool = null
	for r in g.rooms:
		if r.type == "pool":
			pool = r
	check(not g.room_open(pool) and pool.queue.is_empty(), "the Pool is shut and nobody is queueing for it")
	await set_speed(0)
	await click_room(pool, "the Pool")
	var pr: Dictionary = rows()
	check(g.details.sub == Weather.SHUT, "its details say \"%s\"" % g.details.sub)
	check(str(pr.get("Weather", "")) == "Storm: shut until it passes", "and have a Weather row: \"%s\"" % pr.get("Weather", "(missing)"))
	details_fit("the Pool in a storm")
	await shot("storm_pool_shut")
	await close_details()
	await set_speed(1)
	var st := {"who": null}
	await wait_for(func():
		for p in walkers():
			if p.queasy:
				st["who"] = p
				return true
		return false, 40.0, "a queasy passenger out on deck")
	await set_speed(0)
	if check(st["who"] != null, "a queasy passenger is out on deck to point at"):
		await click_pax(st["who"], "the queasy passenger")
		var r: Dictionary = rows()
		check(str(r.get("Sea legs", "")) == "Queasy. Wants the Toilets, not the Buffet.", "Sea legs reads \"%s\"" % r.get("Sea legs", "(missing)"))
		details_fit("queasy passenger")
		await shot("queasy_passenger")
	await close_details()
	begin(6)
	await to_report(420.0)


func step_storm_report() -> void:
	begin(6)
	var w = g.weather
	var rep: String = await report_fits("the storm")
	var line := "Weather: sailed through a storm. %d rough days, %d queasy." % [w.v_rough, w.v_queasy]
	check(rep.contains("\n" + line + "\n") and w.v_rough >= 1 and w.v_queasy > 0, "the report says: \"%s\"" % line)
	await shot("report_storm")
	await click_ctrl(g.btn_next, "Back to port")
	await sleep(0.8)
	check(g.phase == g.PH_PORT and float(g.closed_until.get("pool", 0.0)) == 0.0, "back in port, with nothing left shut")
	banner_whole("the second homecoming")
	every_banner_fits()
	top_bar_clear("home from the storm")
