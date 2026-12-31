extends RefCounted
# Cruise Shipulator - what the command line asks for.
#
# Everything after the -- that is not a player playing: --autotest and its printed reports, --shot=<kind> and the
# staging of each picture, --perf and its timings, the scripted players of --playtest, --savetest and --oldsaves,
# and the switches that turn parts of the game on or off for them. With nothing on the command line begin() starts
# the sound and the tour and the rest never runs. The game (game.gd) owns the state; like scripts/test_ship.gd and
# scripts/selftests.gd this drives the real game through `g`.

const Engineering = preload("res://scripts/engineering.gd")
const GameAudio = preload("res://scripts/audio.gd")
const Order = preload("res://scripts/order.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const Ports = preload("res://scripts/ports.gd")
const Roster = preload("res://scripts/roster.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const SelfTests = preload("res://scripts/selftests.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")

var g
var no_tour := false
var perf_mode := false       # --perf: time 900 frames at 4x and print the average
var perf_n := 0
var perf_t := 0.0
var perf_worst := 0.0
var perf_frames := 900       # --perf=long: 6000 frames, which is two and a half sea days with the dinner gong in each
var perf_all: Array = []
var shot_t := 0.0
var staged := false
var shot_sel := ""           # --select=forecast, pax, crew or room:<type>, for screenshots of the details panel
var closeup := PackedFloat64Array()
var shot_deck := -1            # --deck=N: which deck a picture is of
var shot_hover := Vector2i(-1, -1)


func begin(game) -> void:
	# From the game's _ready(), once the ship and the windows are there.
	g = game
	# Test hooks: --autotest runs three fast cruises and prints reports;
	# --shot=play|port|report|planner saves a screenshot to shot_<kind>.png.
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--seed="):
			# Same seed, same cruise: lets a change to the presentation be checked against the rules.
			g.seeded = true
			PaxTypes.seeded = true
			seed(int(a.get_slice("=", 1)))
	if args.has("--career"):      # the test captain's career (scripts/career_captain.gd): an --autotest with everything a player meets switched on
		args.append_array(PackedStringArray(["--autotest", "--wear", "--sick", "--rowdy", "--weather", "--stars", "--follies"]))
	g.autotest = args.has("--autotest")
	g.test_callout = args.has("--callout")
	g.test_latehire = args.has("--latehire")
	g.wear_on = not g.autotest or args.has("--wear")
	g.sick_on = not g.autotest or args.has("--sick")
	g.rowdy_on = not g.autotest or args.has("--rowdy")
	g.weather.setup(args, g.autotest)
	g.charters.setup(args, g.autotest)
	g.lux.setup(args, g.autotest)
	g.gazette.setup(args, g.autotest)
	g.follies.setup(args, g.autotest)
	g.advice.setup(args, g.autotest)
	g.season.setup(args, g.autotest)
	for a in args:
		if a.begins_with("--shot="):
			g.shot_kind = a.get_slice("=", 1)
	g.shot_mode = g.shot_kind != ""
	perf_mode = args.has("--perf") or args.has("--perf=long")
	if args.has("--perf=long"):
		perf_frames = 6000
	g.detail.setup(args, g.autotest or perf_mode or g.shot_mode or DisplayServer.get_name() == "headless")
	g.ledger_on = args.has("--ledger")
	g.test_boarding = args.has("--boarding")
	for a in args:      # for screenshots: --shelf=build opens a shelf, --tool=casino picks from it
		if a.begins_with("--shelf="):
			g.menu.set_open.call_deferred(a.substr(8))
		elif a.begins_with("--tool="):
			g.set_deferred("tool", a.substr(7))
		elif a.begins_with("--closeup="):      # --closeup=zoom,x,y: the camera on one square
			closeup = a.substr(10).split_floats(",")
		elif a.begins_with("--hover="):      # --hover=x,y: the pointer on one square, for a picture of the build ghost
			shot_hover = Vector2i(int(a.get_slice("=", 1).get_slice(",", 0)), int(a.get_slice(",", 1)))
		elif a.begins_with("--deck="):
			shot_deck = int(a.substr(7))
		elif a == "--jam":
			g.set_deferred("show_heat", true)
		elif a.begins_with("--saves="):      # where --shot=loaded looks: the start of the path, without the slot number
			SaveGame.stem = a.substr(8)
		elif a.begins_with("--select="):
			shot_sel = a.substr(9)
		elif a.begins_with("--cash="):
			g.set_deferred("money", float(a.substr(7)))
		elif a.begins_with("--cruises="):
			g.test_cruises = maxi(1, int(a.substr(10)))
	no_tour = args.has("--notour") or args.has("--playtest=voyage") or args.has("--playtest=weather") or args.has("--playtest=lategame") or args.has("--playtest=advice") or args.has("--playtest=season") or args.has("--playtest=ships") or args.has("--playtest=rooms") or g.autotest or perf_mode or (g.shot_mode and g.shot_kind != "tour")
	if not (g.autotest or perf_mode or args.has("--mute") or DisplayServer.get_name() == "headless") and (not g.shot_mode or args.has("--silent")):
		g.audio = GameAudio.new()
		g.add_child(g.audio)
		if args.has("--silent"):      # everything runs, nothing is heard, nothing is remembered
			g.audio.settings_path = "user://settings_silent.cfg"
		g.audio.setup()
		if args.has("--silent"):
			AudioServer.set_bus_mute(0, true)
		g.view.coin.connect(func(_amount): g.sfx("money", 0.7))
		g.menu_panel.add_child(g.audio.make_controls())
		g.menu_panel.get_child(g.menu_panel.get_child_count() - 1).position = Vector2(590, 78)
	if not no_tour and (not g.tour_done() or args.has("--playtest")):
		g.guide.start()
		g.tannoy.age = 999.0      # the tour does the welcoming
	if args.has("--playtest"):      # a scripted first-time player with a real mouse: tests/playtester.gd
		var bot = load("res://tests/playtester.gd").new()
		bot.g = g
		g.add_child(bot)
	if args.has("--playtest=voyage") or args.has("--playtest=weather") or args.has("--playtest=lategame") or args.has("--playtest=advice") or args.has("--playtest=season") or args.has("--playtest=ships") or args.has("--playtest=rooms"):      # a scripted second voyage with a real mouse: tests/playtester_voyage.gd, two rough ones, the late game, or a captain who does as the Purser says
		# The pilot lives on the root, so it is still there after it clicks New game. Its saves go in a folder of their own.
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://playtest"))
		SaveGame.stem = "user://playtest/save_"
		var pilot = g.get_tree().root.get_node_or_null("VoyagePilot")
		if pilot == null:
			g.build_demo_ship()
			pilot = load("res://tests/playtester_%s.gd" % args[Array(args).find_custom(func(a): return a.begins_with("--playtest="))].get_slice("=", 1)).new()
			pilot.name = "VoyagePilot"
			g.get_tree().root.add_child.call_deferred(pilot)
		pilot.g = g
		return
	if g.shot_kind == "loaded" or g.shot_kind == "atsea":
		# A picture of a saved game: --shot=loaded --slot=N
		var slot := 0
		for a in args:
			if a.begins_with("--slot="):
				slot = int(a.get_slice("=", 1))
		var ok: bool = g.load_game(slot)
		print("LOADED slot %d: %s. Cruise %d, $%d, %d rooms, %d beds, %d crew, %d ports open, decks %s, tour showing %s" % [slot, "ok" if ok else "FAILED", g.voyage + 1, int(g.money), g.rooms.size(), g.total_beds(), g.crew.size(), g.unlocked.size(), g.decks, g.guide.is_active()])
		if g.shot_kind == "atsea" and ok:      # the same ship out on her next cruise: --shot=atsea --slot=N, with --storm for a rough one
			g.autotest = true      # nothing it does is to be saved
			for i in 3:
				g.start_voyage()
			g.autotest = false
			g.set_speed(4)
		return
	if g.shot_kind == "fresh":
		return      # a picture of a brand new game
	if g.autotest or g.shot_mode:
		g.build_demo_ship()
		if g.shot_mode:
			g.charters.stage(g)      # --charter=<id> puts that letter on the desk for the picture
		if g.shot_kind == "planner":
			g.open_planner()
			return
		if g.shot_kind == "tours":
			g.open_tours()
			return
		if g.shot_kind == "prices":
			g.open_prices()
			return
		if g.shot_kind == "dock" or g.shot_kind == "follies":      # the Dry Dock, or its second page
			g.open_refit()
			g.refit_panel.show_page(1 if g.shot_kind == "follies" else 0)
			return
		if g.shot_kind == "charter":      # a commission on the desk: --charter=<id> picks which
			g.charters.shot(g)
			return
		if g.shot_kind == "inport" and g.season.auto != "":      # --season=<card>: two cruises into it
			g.season.shot(g)
		if g.shot_kind == "launch":      # the medium ship, a second after she is named
			g.view.launch()
			g.view.launched = 1.2
		if g.shot_kind == "season":      # two cards on the desk, or --season=<card> under way
			g.season.shot(g)
			g.season_panel.show_season()
			return
		if g.shot_kind == "swap":      # a Theatre where something else stands
			g.swap_panel.show_swap(load("res://scripts/swap.gd").find(g, "suite" if shot_sel == "suite" else "theatre"))
			return
		if g.shot_kind == "goals":
			g.open_career()
			g.career_panel.show_page(1 if shot_sel == "later" else 0)      # --select=later: the Admiral's page
			return
		if g.shot_kind == "menu":
			g.open_menu()
			return
		for a in args:
			if a.begins_with("--oldsaves="):      # load every save in these folders (separated by ";") and say whether each came back whole: nothing is written
				var old = SelfTests.new()
				old.setup(g)
				old.old_saves(a.get_slice("=", 1).split(";", false))
				g.get_tree().quit()
				return
		if args.has("--savetest"):
			var tests = SelfTests.new()
			tests.setup(g)
			tests.save_self_test()
			g.get_tree().quit()
			return
		if g.shot_kind == "inport":
			return
		if g.shot_kind == "shows":
			g.ent.set_day_kinds(Ports.plan_days(g.stops))
			g.ent.auto_book(Ports.plan_days(g.stops).size(), g.money * 0.5, g.reputation, g.signed_acts, g.taste_mix())
			g.open_shows()
			return
		if shot_sel.begins_with("own:"):      # aboard before she sails, so that there is somebody in them
			own_rooms()
		g.start_voyage()
		if g.phase == g.PH_PORT:
			print("AUTOTEST FAIL: the voyage would not start")
			g.get_tree().quit(1)
			return
		if g.shot_mode:
			g.set_speed(4)
	elif perf_mode:
		g.build_demo_ship()
		g.no_events = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		g.start_voyage()
		g.start_voyage()      # a second press sails past any warning
		if g.phase == g.PH_PORT:
			g.start_voyage()      # and a third past a second one (--outlook=storm)
		g.set_speed(4)


func hurry() -> void:
	# In place of the ordinary step: a test flies through its cruises, and a picture is fast-forwarded to the moment we want it of.
	for i in (40 if g.autotest else 20):
		g.sim_step(0.05)


func frame(delta: float) -> void:
	# After the step: a picture is staged and taken, a timing is kept.
	if g.shot_mode and shot_ready():
		if shot_sel.begins_with("build:"):
			g.tool = shot_sel.substr(6)
			g.details.refresh()
			g.details.dodge_for(Vector2(1100, 300))
		elif shot_sel.begins_with("draft:") and not g.draft.on():      # draft:bar:5x4, or draft:bar:5x4:door, or :empty, or :hand
			draft_shot(shot_sel.split(":"))
		elif shot_sel.begins_with("own:") and not staged:      # own:bar:5x4,buffet:6x4: rooms of those shapes, furnished as "Furnish it for me" does
			own_rooms()
		elif shot_sel.begins_with("forecast"):      # forecast, or forecast:loud for the morning after a noisy cruise
			g.menu.show_forecast = true
			if shot_sel.ends_with(":loud"):
				g.last_rowdy = 3
		elif shot_sel == "tip:crew":      # the Crew button's tooltip with everything it can say: a rise wanted, a noisy cruise, and (with --worn=90) worn rooms
			g.last_rowdy = 3
			if not g.crew.is_empty() and g.crew[0].ask <= 0.0:
				g.crew[0].ask = Roster.raise_for(float(g.WAGE[g.crew[0].role]))
			g.menu.hovered = g.menu.btn["crew"]
		elif (shot_sel == "pax" or shot_sel == "pax:ill" or shot_sel == "pax:queasy") and g.sel_pax == null:      # pax:queasy with --outlook=storm
			for p in g.pax:
				if (p.state == g.ST_QUEUE or p.state == g.ST_WALK) and (p.queasy or shot_sel != "pax:queasy"):
					g.sel_pax = p
					if shot_sel == "pax:ill":      # with --sick: this one has the lurgy, and so have a few others
						var green := 0
						for q in g.pax:
							if green < 6 and q.checked_in and (q == p or q.state == g.ST_WALK or q.state == g.ST_IDLE) and g.fall_ill(q):
								green += 1
					break
		elif shot_sel == "pax:swell" and g.sel_pax == null:      # with --suites=N: follow a Suite guest who is out and about
			for p in g.pax:
				if Suites.is_guest(p.type) and p.checked_in and p.state == g.ST_WALK and g.seen(g.tile_of(p.pos)) and g.tile_of(p.pos).x > 8 and g.tile_of(p.pos).x < 28:
					g.sel_pax = p
					shot_t = minf(shot_t, 1.3)      # a moment for their details to be drawn
					break
		elif shot_sel.begins_with("pax:rowdy") and g.sel_pax == null:      # pax:rowdy, or pax:rowdy:escort with --officers=1
			var loud: Array = []
			for p in g.pax:
				if p.checked_in and (p.state == g.ST_WALK or p.state == g.ST_IDLE) and g.seen(g.tile_of(p.pos)) and g.tile_of(p.pos).x > 8 and loud.size() < 3:
					p.tipsy = Order.ROWDY_AT
					g.turn_rowdy(p)
					loud.append(p)
			if not loud.is_empty():
				g.sel_pax = loud[0]
				if shot_sel.ends_with(":escort"):
					for c in g.crew:
						if c.role == "officer":
							g.crew_release(c)
							c.pos = g.sel_pax.pos + Vector2(-14, 0)
							c.charge = g.sel_pax
							g.sel_pax.escort = c
							g.take_in_hand(c, g.sel_pax)
							break
		elif shot_sel == "crew" and g.sel_crew == null:
			for c in g.crew:
				if c.state != g.ST_INSIDE:
					g.sel_crew = c
					break
		elif shot_sel.begins_with("office") and not g.office.visible:
			var bits: PackedStringArray = shot_sel.split(":")      # office:hire:cleaner:5, office:crew, office:dismiss:3, office:empty
			g.office.toggle()
			if bits.size() > 1 and bits[1] == "empty":
				g.applicants = g.applicants.filter(func(a): return a["job"] != "steward")
			elif bits.size() > 1 and bits[1] == "hire":
				g.office.job = bits[2] if bits.size() > 2 else "steward"
				g.office.at[g.office.job] = int(bits[3]) if bits.size() > 3 else 0
			elif bits.size() > 1 and bits[1] == "fresh":      # office:fresh: somebody has just been hired, and the crew list is opened to see them
				g.office.hire()
				g.office.tab = "crew"
			elif bits.size() > 1:
				g.office.tab = "crew"
				if bits[1] == "dismiss":
					g.office.asking = g.crew[int(bits[2])]
				elif bits[1] == "rises":      # a ship with some service behind it
					for i in g.crew.size():
						g.crew[i].trips = (i * 5) % 11
						g.crew[i].trait_id = Roster.trait_of(g.crew[i].name, g.crew[i].role)
						g.crew[i].wage += Roster.raise_for(float(g.WAGE[g.crew[i].role])) * Roster.stripes_for(g.crew[i].trips)
						if i % 3 == 1 and Roster.stripes_for(g.crew[i].trips) > 0:
							g.crew[i].wage -= Roster.raise_for(float(g.WAGE[g.crew[i].role]))
							g.crew[i].ask = Roster.raise_for(float(g.WAGE[g.crew[i].role]))
							g.crew[i].waited = i % 2
							g.crew[i].put_off = i % 4 == 1      # and one of them has been told "not now"
						g.crew_tune(g.crew[i])
			g.office.t_next = 0.0
		elif shot_sel.begins_with("room:") and g.selected == null:
			var want: PackedStringArray = shot_sel.split(":")      # room:bar, room:bar:worn, room:bar:broken, room:bar:mending
			for r in g.rooms:
				if r.type == want[1]:
					g.selected = r
					if want.size() > 2 and Engineering.wears(r.type):
						r.wear = 62.0 if want[2] == "worn" else Engineering.BROKEN
						if want[2] == "mending":      # with --engineers=1: one is already at it
							for c in g.crew:
								if c.role == "engineer":
									g.crew_release(c)
									c.room = r
									c.goal = "mend"
									c.state = g.ST_INSIDE
									c.timer = 99.0
									r.engineer = c
									break
					break
		shot_t += delta
		if shot_hover.x >= 0:
			g.hover = shot_hover
		if closeup.size() == 3:
			g.view.whole = false
			g.view.iso.zoom = closeup[0]
			g.view.iso.origin = Vector2.ZERO
			g.view.iso.origin = Vector2(640, 380) - g.view.iso.see(Vector3(closeup[1], g.view_deck * g.view.iso.STOREY, closeup[2]))
		if shot_t > 1.5 and not (shot_sel == "pax:swell" and g.sel_pax == null):
			var img: Image = g.get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("res://shot_%s.png" % g.shot_kind))
			g.get_tree().quit()
	if perf_mode and g.phase == g.PH_SEA and g.day_t > 12.0:
		perf_n += 1
		perf_t += delta
		if perf_n > 30:
			perf_worst = maxf(perf_worst, delta)
		perf_all.append(delta)
		if perf_n >= perf_frames:
			perf_all.sort()
			print("PERF: %d aboard, %.2f ms a frame, %.0f fps, worst frame %.1f ms" % [g.pax.size(), perf_t / perf_n * 1000.0, perf_n / perf_t, perf_worst * 1000.0])
			if perf_frames > 900:
				print("PERF LONG: %d frames to day %d, 99 in 100 frames under %.1f ms, 999 in 1000 under %.1f ms, %d frames over 16 ms, %d over 33 ms" % [perf_n, g.day, float(perf_all[int(perf_n * 0.99)]) * 1000.0, float(perf_all[int(perf_n * 0.999)]) * 1000.0, perf_all.filter(func(x): return x > 0.016).size(), perf_all.filter(func(x): return x > 0.033).size()])
			g.get_tree().quit()


func shot_ready() -> bool:
	if g.shot_kind == "shows":
		return g.ent_panel.visible
	if g.shot_kind == "event":
		return g.event_popup.visible
	if g.shot_kind == "report":
		return g.phase == g.PH_REPORT
	if g.shot_kind == "port":
		return not g.port_today.is_empty() and g.day_t > 9.0
	if g.shot_kind == "atsea":
		if shot_deck >= 0:
			g.view_deck = shot_deck
		if g.event_popup.visible:
			g.event_popup.hide()
		if OS.get_cmdline_user_args().has("--storm") and g.phase == g.PH_SEA:
			g.weather.today = 2
		return g.phase == g.PH_SEA and g.day_t > 30.0
	if g.shot_kind == "play" or g.shot_kind == "upper":
		g.view_deck = shot_deck if shot_deck >= 0 else (1 if g.shot_kind == "upper" else 0)
		if OS.get_cmdline_user_args().has("--storm") and g.phase == g.PH_SEA:
			g.weather.today = 2
		return g.phase == g.PH_SEA and g.day_t > 30.0
	if g.shot_kind == "fireworks":      # with --follies=barge --fireworks: the last evening
		if g.follies.showing() and g.follies.show_t < 3.0:      # at an ordinary speed, and a few shells in
			g.speed = 1
			shot_t = 0.0
		return g.follies.showing()
	return true


func report(t: String, goals_done: Array) -> void:
	# The end of an --autotest cruise: everything there is to print, and off again.
	print(t)
	print("   Aboard: ", PaxTypes.summary(g.mix_all))
	for r in g.rooms:
		if not g.BERTHS.has(r.type):
			print("   %-14s served %3d  income $%4d  maxq %2d  gaveup %2d" % [
				g.DEFS[r.type]["name"], r.served, int(r.income), r.max_queue, r.giveups])
	if g.wear_on:
		var most_worn := 0.0
		for r in g.rooms:
			most_worn = maxf(most_worn, r.wear)
		var all_wear := 0.0
		for r in g.rooms:
			all_wear += r.wear if Engineering.wears(r.type) else 0.0
		print("   WEAR: %d breakdowns, %d visits from an engineer, %d rooms still out of order, most worn %d%%, mean %d%%" % [g.v_breaks, g.v_mends, Engineering.count_broken(g.rooms), int(most_worn), int(all_wear / maxf(1.0, Engineering.count_wearing(g.rooms)))])
	if g.sick_on:
		var takings := 0.0
		for r in g.rooms:
			if r.type == "sickbay":
				takings += r.income
		print("   " + Sickbay.summary(g.v_ill, g.v_treated, g.v_alone, g.v_sick_left, g.v_sick_refunds, takings))
	if g.rowdy_on:
		print("   " + Order.summary(g.v_rowdy, g.v_escorted, g.v_sobered, g.v_rowdy_gripes, g.v_rowdy_mood, g.count_crew("officer")))
	if g.count_rooms("suite") > 0:
		print("   " + Suites.summary(g.count_rooms("suite"), g.v_suite_n, g.v_suite_happy, g.v_suite_cross, g.v_suite_mood / maxf(1.0, g.v_suite_left), g.v_suite_fares, g.v_suite_spend, g.v_suite_rep))
	if g.weather.on:
		print("   " + g.weather.summary())
	if g.lux.aboard(g):
		print("   " + g.lux.summary())
	if g.gazette.on:
		print("   " + g.gazette.summary(g))
	if g.follies.count() > 0:
		print("   " + g.follies.summary())
	if OS.get_cmdline_user_args().has("--goals"):
		print(g.career.test_line(goals_done))
	if g.ledger_on:
		var lk: Array = g.ledger.keys()
		lk.sort_custom(func(a, b): return float(g.ledger[a]) < float(g.ledger[b]))
		for k in lk:
			print("   LEDGER %8.2f a head  %s" % [float(g.ledger[k]) / maxf(1.0, g.v_n), k])
		g.ledger.clear()
	if g.advice.listing:
		print(g.advice.list(g))
	print("   money now $%d\n" % int(g.money))
	if g.voyage >= g.test_cruises or g.game_over:
		g.get_tree().quit()
	else:
		g.next_cruise()
		g.test_captain()
		g.start_voyage()


func own_rooms() -> void:
	staged = true
	for one in shot_sel.substr(4).split(","):
		var r = own_room(one.get_slice(":", 0), one.get_slice(":", 1))
		if r != null and r.cap > 0 and g.phase == g.PH_PORT and g.STAFFED.has(r.type):
			g.hire("steward")
		if r != null and one.ends_with(":card"):      # own:bar:5x4:card, with its details open
			g.selected = r


func own_room(type: String, shape: String):
	# A room of the player's own shape in the first place it fits, furnished.
	var size := Vector2i(int(shape.get_slice("x", 0)), int(shape.get_slice("x", 1)))
	var F = load("res://scripts/furniture.gd")
	for y in g.GH:
		for x in g.hull_w:
			for d in [0, 2]:
				var gap: int = int(size.x / 2.0)
				if g.can_place(type, Vector2i(x, y + g.view_deck * g.DECK_OFF), d, size, gap) and not g.reserved(Vector2i(x - 1, y)):
					var kit: Array = F.fill(type, size, d, gap, [], INF, F.most_useful(int(g.DEFS[type]["cap"]), g.STAFFED.has(type)))
					var r = g.place_room(type, Vector2i(x, y + g.view_deck * g.DECK_OFF), d, true, {"size": size, "gap": gap, "kit": kit})
					print("OWN: %s %s serves %d, worth $%d" % [type, size, r.cap, int(r.worth)])
					return r
	return null


func draft_shot(bits: PackedStringArray) -> void:
	# The catalogue open beside a half-finished room.
	var size := Vector2i(int(bits[2].get_slice("x", 0)), int(bits[2].get_slice("x", 1)))
	for x in range(8, g.hull_w):
		var at := Vector2i(x, 8)
		if g.can_place(bits[1], at, 0, size, 0):
			g.tool = bits[1]
			g.draft.grab(at)
			g.draft.stretch(at + size - Vector2i.ONE)
			g.draft.let_go()
			break
	if bits.size() > 3 and bits[3] == "door":
		return
	g.draft.set_door()
	if bits.size() > 3 and bits[3] == "empty":
		return
	g.draft.fill()
	if bits.size() > 3 and bits[3] == "hand":
		g.draft.kit = g.draft.kit.slice(0, 3)
		g.draft.take(g.draft.Furniture.PLANS[bits[1]][3][0] if bits[1] == "cabins" else g.draft.Furniture.PLANS[bits[1]][3][1])
		g.draft.aim(Vector2(size) * 0.6)
