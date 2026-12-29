extends Node2D
# Cruise Shipulator - flow prototype.
# One deck, placeable rooms, passengers with needs, queues and congestion.

const RoomScript = preload("res://scripts/room.gd")
const PaxScript = preload("res://scripts/passenger.gd")
const CrewScript = preload("res://scripts/crew.gd")
const Ports = preload("res://scripts/ports.gd")
const VoyageMap = preload("res://scripts/voyage_map.gd")
const Provisions = preload("res://scripts/provisions.gd")
const ProvPanel = preload("res://scripts/provisions_panel.gd")
const Events = preload("res://scripts/events.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const Entertainment = preload("res://scripts/entertainment.gd")
const EntPanel = preload("res://scripts/entertainment_panel.gd")
const TASTE_OF := {"pensioner": "nostalgia", "family": "family", "party": "party", "roller": "glamour", "culture": "culture", "pincher": "bargain"}
const EventPopup = preload("res://scripts/event_popup.gd")
const Excursions = preload("res://scripts/excursions.gd")
const ExcPanel = preload("res://scripts/excursions_panel.gd")
const Prices = preload("res://scripts/prices.gd")
const PricesPanel = preload("res://scripts/prices_panel.gd")
const Refit = preload("res://scripts/refit.gd")
const RefitPanel = preload("res://scripts/refit_panel.gd")
const Career = preload("res://scripts/career.gd")
const CareerPanel = preload("res://scripts/career_panel.gd")
const ShipView = preload("res://scripts/ship_view.gd")
const UITheme = preload("res://scripts/ui_theme.gd")
const Tannoy = preload("res://scripts/tannoy.gd")
const BuildButton = preload("res://scripts/build_button.gd")
const ReportView = preload("res://scripts/report_view.gd")
const GameAudio = preload("res://scripts/audio.gd")
const Guide = preload("res://scripts/guide.gd")
const ShelfMenu = preload("res://scripts/menu_bar.gd")
const DetailsPanel = preload("res://scripts/details_panel.gd")
const Roster = preload("res://scripts/roster.gd")
const PurserOffice = preload("res://scripts/purser_office.gd")
const SaveGame = preload("res://scripts/savegame.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Order = preload("res://scripts/order.gd")

# ---------------------------------------------------------------- layout
const TILE := 30
const GW := 42
const GH := 20
const ORIGIN := Vector2(10, 44)
const GANGWAY := Vector2i(0, 10)
const DECK_OFF := 22          # the upper deck lives this many rows further down the same grid
const GT := DECK_OFF + GH     # rows in the whole grid, both decks
const STAIR_COST := 300.0
const STAIR_TIME := 2.0       # seconds to climb a flight with nobody in the way
const STAIR_GAP := 1.2        # stairs are single file: one person may set off each way this often
const STAIR_TIRE := 8.0       # rest a passenger loses on every flight
const LIFT_COST := 1000.0
const LIFT_CAP := 8           # people in the car
const LIFT_TIME := 1.2        # seconds between decks
const LIFT_DWELL := 0.6       # seconds the doors stay open
const STAIR_WALK := 8.0       # a flight counts as this many tiles when people choose where to go
const UPPER_COST := 6000.0

# ---------------------------------------------------------------- states
const ST_IDLE := 0
const ST_WALK := 1
const ST_QUEUE := 2
const ST_INSIDE := 3
const ST_GONE := 4
const ST_ASHORE := 5         # off the ship on a port day

const PH_PORT := 0
const PH_BOARDING := 1
const PH_SEA := 2
const PH_DISEMBARK := 3
const PH_REPORT := 4

# ---------------------------------------------------------------- balance
const START_MONEY := 20000.0
const TICKET_BASE := 60.0     # ticket price is this plus TICKET_PER_REP x reputation
const TICKET_PER_REP := 2.2
const START_HAPPY := 60.0
const REFUND_BELOW := 30.0   # leave unhappier than this and you get half your fare back
# How much a visit cheers a passenger up. Nice venues are how you reach five stars.
const JOY := {"buffet": 1.5, "bar": 2.0, "theatre": 5.0, "shop": 3.0, "pool": 4.0, "toilet": 0.0, "boutique": 4.0, "casino": 1.5}
const PREF_AS := {"boutique": "shop", "casino": "bar"}   # whose tastes the new rooms borrow
const CASINO_STAKE := 60.0   # what a punter puts on the table per visit
const CASINO_WIN := 0.3     # chance they walk away up
const BOARD_GAP := 1.2       # seconds between passengers arriving at the gangway
const DAY_LEN := 80.0        # seconds of sim time per sea day
const SEA_DAYS := 3
const GONG_AT := 0.55        # share of the day gone when the dinner gong sounds
const GONG_BELOW := 65.0     # anyone less full than this answers it
const SEEK := 45.0           # go and fix a need when it drops below this
const CRITICAL := 15.0       # need this low makes people miserable
const PATIENCE := 22.0       # seconds in a queue before storming off
const CROWD_LIMIT := 6       # people on one tile before it feels like a crush
const WALL_COST := 25.0
const CARPET_COST := 10.0
const DECK_WEIGHT := 1.5      # plain deck costs more to cross than corridor carpet
const CARPET_SPEED := 1.35
const DECAY := {"food": 0.6, "loo": 0.9, "fun": 0.8, "rest": 0.45, "shop": 0.3}

const DEFS := {
	"checkin": {"name": "Check-in", "size": Vector2i(2, 2), "cost": 800, "cap": 1,
		"time": 2.5, "need": "checkin", "gain": 0.0, "price": 0.0, "upkeep": 20, "color": Color(0.35, 0.55, 0.85)},
	"cabins": {"name": "Cabin Block", "size": Vector2i(3, 2), "cost": 1500, "cap": 4,
		"time": 6.0, "need": "rest", "gain": 100.0, "price": 0.0, "upkeep": 30, "color": Color(0.62, 0.5, 0.72)},
	"buffet": {"name": "Buffet", "size": Vector2i(4, 3), "cost": 2500, "cap": 4,
		"time": 8.0, "need": "food", "gain": 100.0, "price": 14.0, "upkeep": 80, "color": Color(0.9, 0.62, 0.25)},
	"toilet": {"name": "Toilets", "size": Vector2i(2, 2), "cost": 600, "cap": 2,
		"time": 4.0, "need": "loo", "gain": 100.0, "price": 0.0, "upkeep": 15, "color": Color(0.55, 0.8, 0.85)},
	"bar": {"name": "Bar", "size": Vector2i(3, 2), "cost": 1800, "cap": 3,
		"time": 5.0, "need": "fun", "gain": 35.0, "price": 9.0, "upkeep": 50, "color": Color(0.8, 0.35, 0.4)},
	"theatre": {"name": "Theatre", "size": Vector2i(5, 4), "cost": 5000, "cap": 14,
		"time": 9.0, "need": "fun", "gain": 85.0, "price": 18.0, "upkeep": 90, "color": Color(0.6, 0.25, 0.55)},
	"shop": {"name": "Gift Shop", "size": Vector2i(3, 2), "cost": 2000, "cap": 2,
		"time": 5.0, "need": "shop", "gain": 100.0, "price": 22.0, "upkeep": 40, "color": Color(0.9, 0.8, 0.3)},
	"pool": {"name": "Pool", "size": Vector2i(4, 4), "cost": 3000, "cap": 6,
		"time": 10.0, "need": "fun", "gain": 55.0, "price": 5.0, "upkeep": 45, "color": Color(0.3, 0.7, 0.95)},
	"mess": {"name": "Crew Mess", "size": Vector2i(3, 2), "cost": 1200, "cap": 8,
		"time": 0.0, "need": "crew", "gain": 0.0, "price": 0.0, "upkeep": 25, "color": Color(0.55, 0.62, 0.5)},
	"desk": {"name": "Tour Desk", "size": Vector2i(2, 2), "cost": 1200, "cap": 2,
		"time": 2.5, "need": "tour", "gain": 0.0, "price": 0.0, "upkeep": 15, "color": Color(0.35, 0.75, 0.6)},
	"boutique": {"name": "Duty Free", "size": Vector2i(4, 2), "cost": 3000, "cap": 3,
		"time": 6.0, "need": "shop", "gain": 60.0, "price": 95.0, "upkeep": 35, "color": Color(0.95, 0.7, 0.85)},
	"casino": {"name": "Casino", "size": Vector2i(4, 3), "cost": 6000, "cap": 8,
		"time": 9.0, "need": "fun", "gain": 40.0, "price": 0.0, "upkeep": 60, "color": Color(0.25, 0.6, 0.35)},
	"sickbay": {"name": "Sick Bay", "size": Vector2i(3, 2), "cost": 2200, "cap": 2,
		"time": 6.0, "need": "sick", "gain": 0.0, "price": Sickbay.FEE, "upkeep": 40, "color": Color(0.45, 0.85, 0.72)},
}
const STAFFED := ["checkin", "buffet", "bar", "theatre", "shop", "boutique", "casino", "sickbay"]   # closed without a steward (the Sick Bay's is the nurse)
const DIRT := {"toilet": 3.0, "buffet": 2.0, "bar": 1.2, "pool": 1.0, "theatre": 0.8, "shop": 0.6, "cabins": 2.5, "boutique": 0.4, "casino": 0.8}
const FILTHY := 60.0
# Wear, the other thing visits do to a room, has its table in scripts/engineering.gd: Engineering.WEAR.
const WAGE := {"steward": 60.0, "cleaner": 45.0, "engineer": 70.0, "officer": 65.0}      # officer: the Master-at-Arms (scripts/order.gd)
const TIRED := 25.0          # crew head for a break below this energy
const BUILD_ORDER := ["checkin", "cabins", "buffet", "toilet", "bar", "theatre", "shop", "pool", "mess", "desk", "boutique", "casino", "sickbay"]
const NEED_WORD := {"food": "food", "loo": "toilets", "fun": "fun", "rest": "a lie down", "shop": "shops", "checkin": "check-in desk", "tour": "tour desk", "sick": "the lurgy"}

const TANNOY := {
	"board": [
		"Welcome aboard! Please form an orderly scrum at check-in.",
		"Boarding has begun. Elbows are permitted but frowned upon.",
		"Passengers are reminded that the gangway is not a photo opportunity.",
	],
	"sail": [
		"We have set sail. It is now too late to change your mind.",
		"All aboard! The buffet is open. The buffet is always open.",
		"The ship has left port, along with anyone still in the queue.",
	],
	"day": [
		"Good morning! Today's weather: sea.",
		"A new day at sea. The sun loungers were claimed at 4am.",
		"Today's activity: walking slowly in front of other people.",
	],
	"idle": [
		"Would the owner of a small child please come and collect it from the bar.",
		"Passengers are reminded not to feed the entertainment staff.",
		"The captain would like it known that he does, in fact, know where we are.",
		"Bingo has been cancelled due to an outbreak of enthusiasm.",
		"If you have lost a husband, please check the buffet.",
		"The queue for the queue is now open.",
		"Please do not ask the crew which way the sea is.",
	],
	"home": [
		"We have arrived. Please take all your belongings and at least some of your children.",
		"Thank you for sailing with us. Refunds are not a thing.",
	],
	"giveup": [
		"A passenger has stopped queueing and started complaining.",
		"Would passengers please stop sighing loudly in queues.",
	],
}

# ---------------------------------------------------------------- state
var rooms: Array = []
var grid_room := {}          # Vector2i -> room
var walls := {}              # Vector2i -> true
var carpets := {}            # Vector2i -> true
var last_paint := Vector2i(-99, -99)
var pax: Array = []
var crew: Array = []
var v_wages := 0.0
var v_refunds := 0.0
var unchecked_n := 0         # passengers aboard who have not checked in yet
var entries := {}            # Vector2i -> true for every room's door tile
var game_over := false
var planner = null           # the voyage planner overlay
var unlocked: Array = []     # port ids the player may visit
var stops: Array = ["sangria_sands"]   # ports to call at, home excluded
var schedule: Array = []     # day-by-day plan for the cruise in progress
var port_today := {}         # the port we are in today, or empty at sea
var exc_sold := {}           # "day:excursion name" -> seats sold
var exc_late := {}           # "day:excursion name" -> did the coach break down
var exc = Excursions.new()   # what is on offer ashore, at what price, on what coach
var exc_panel = null
var prices = Prices.new()    # price levels for the fare and every kind of outlet
var prices_panel = null
var refit = Refit.new()      # permanent ship upgrades
var refit_panel = null
var career = Career.new()    # goals, anchors and ranks
var career_panel = null
var menu_panel: Panel
var menu_rows: Array = []
var v_profit := 0.0
var fc_sailed := {}          # the forecast as it stood when the ship sailed, to mark it against the result
var loading := false
var menu_bg: ColorRect
var v_gone := {"walkouts": 0, "casino": 0.0, "shop": 0.0}   # figures from rooms bulldozed mid-cruise
var upper_deck := false      # bought once, in port
var view_deck := 0           # which deck is on screen: 0 main, 1 upper
var stairs := {}             # Vector2i -> the tile at the other end of the flight (both ends are keys)
var lifts := {}              # main-deck tile -> {deck, t, moving, riders, carried}; the shaft is in stairs too
var stair_wait := {}         # tile -> who is queueing at the foot of the stairs there this tick
var v_lift_trips := 0
var lift_wait := {}          # tile -> who stood waiting for the lift there this tick
var stair_next := {}         # tile -> the clock time the next person may set off from it
var clock := 0.0
var gong_on := true
var v_gong := 0
var v_climbs := 0            # flights of stairs passengers took this cruise
var v_stair_wait := 0.0      # longest anyone queued at the foot of the stairs
var v_lift_wait := 0.0       # longest anyone stood waiting for a lift
var deck_ask := false
var stairs_warned := false
var hull_w := GW             # columns of deck the hull has (Dry Dock extends it)
var v_fees := 0.0
var v_exc := 0.0
var loss_warned := false
var crew_warned := false
var wear_warned := false
var wear_on := true          # rooms wear out and break down. Off for --autotest unless --wear is given, so old runs still match
var v_breaks := 0            # breakdowns this cruise
var v_mends := 0             # rooms an engineer serviced or mended this cruise
var test_cruises := 3        # --autotest plays this many cruises: --cruises=N for a longer look
var sick_on := true          # passengers can catch the lurgy (scripts/sickbay.gd). Off for --autotest unless --sick is given
var sick_force := -1.0       # tests: 0 to 1 stands in for the dice when somebody leaves a filthy room
var sick_said := 0           # 0 nothing announced this cruise, 1 the first case, 2 the outbreak
var v_ill := 0               # passengers taken ill this cruise
var v_treated := 0           # of those, cured in the Sick Bay
var v_alone := 0             # and those who got over it in bed
var v_sick_left := 0         # still ill at the gangway
var v_sick_refunds := 0.0    # what those ones claimed back (also counted in v_refunds)
var quiet_under: int = Order.QUIET_UNDER      # the self-test sets this to 0 to try the rules on two passengers
var rowdy_on := true         # the Bar makes passengers tipsy and then rowdy (scripts/order.gd). Off for --autotest unless --rowdy is given
var rowdy_said := false      # the first rowdy passenger of the cruise has been announced
var v_rowdy := 0             # passengers who turned rowdy this cruise
var v_escorted := 0          # of those, walked to bed by a Master-at-Arms
var v_sobered := 0           # and those who sobered up by themselves, with a headache
var v_rowdy_gripes := 0      # complaints about them
var v_rowdy_mood := 0.0      # mood they knocked off everybody else
var last_rowdy := 0          # how many turned rowdy on the cruise before this one, for the hint
var v_mood := 0.0            # arrival mood from the fare and stabilisers, fixed when tickets are sold
var v_rep := 0.0             # reputation gained or lost to events this cruise
var ent = Entertainment.new()   # the theatre booking sheet
var ent_panel = null
var signed_acts: Array = []
var v_ent := 0.0
var has_theatre := false
var no_shows := false
var pax_mix: Array = []      # type ids still to board this cruise
var mix_all: Array = []      # everyone booked this cruise, for the HUD
var plain_pax := false       # --plainpax: everyone is a Perfectly Ordinary Passenger
var blocked_warned := false
var tannoy_t := 0.0
var event_popup = null
var events_fired: Array = []   # event ids already seen this cruise
var event_checks := 0        # event rolls made so far today
var event_ctx := {}
var day_extra := 0.0         # seconds today has been lengthened by delays
var closed_until := {}       # room type -> seconds it stays shut by an event
var v_events := 0.0
var no_events := false
var prov = Provisions.new(Provisions.DEFAULT_CAPACITY)   # the hold: food, drink and gifts
var prov_panel = null
var prov_warned := false
var prov_speed := 1          # sim speed to restore when the provisions panel closes
var v_prov := 0.0
var learned_rate := {}       # stock line -> demand seen last cruise, relative to the stock rates
var btn_next: Button
const FUEL_PER_BED := 5.0     # daily fuel: $100 plus this per bed
const BANKRUPT_AT := -5000.0   # the bank takes the ship if you end a cruise owing more than this
var v_furious := 0
var astar := AStarGrid2D.new()
var occ := {}                # Vector2i -> people standing there right now
var heat := {}               # Vector2i -> accumulated crowding this voyage
var weighted: Array = []
var weight_t := 0.0

var money := START_MONEY
var phase := PH_PORT
var day := 0
var day_t := 0.0
var voyage := 0
var demand := 0.8
var reputation := 60.0      # smoothed rating: one good cruise does not undo a bad one
var ticket_price := 192.0
var rating := -1.0
var to_spawn := 0
var spawn_t := 0.0
var board_t := 0.0
var idle_tannoy_t := 20.0

var v_n := 0
var v_tickets := 0.0
var v_spend := 0.0
var v_upkeep := 0.0
var v_happy_sum := 0.0
var v_left := 0
var complaints := {}

var speed := 1
var tool := ""
var door := 0
var hover := Vector2i(-1, -1)
var show_heat := false
var selected = null
var sel_pax = null           # the passenger being followed, if any
var sel_crew = null          # the crew member being followed, if any
var details                  # details_panel.gd: the panel over the sea, top right
var office                   # purser_office.gd: hiring, the crew list and dismissing
var applicants: Array = Roster.candidates()   # who is waiting on the quay: {name, job, quip, pace, face}
var name_serial := 0         # next name for crew taken on without papers (tests, old saves)
var newcomer_serial := 0     # how many fresh applicants have ever turned up
var click_px := Vector2()
var font: Font

var lbl_status: Label
var lbl_tannoy: Label
var lbl_info: Label
var btn_board: BaseButton
var menu                     # menu_bar.gd: the bottom bar and its shelves
var view_shift := 0.0        # the ship slides up this far while the Build shelf is open
var report_panel: Panel
var lbl_report: Label
var speed_buttons: Array = []

var view                     # ship_view.gd: draws the sea, the ship and everyone on it
var layout_rev := 0
var tannoy                   # tannoy.gd: the announcement banner and its log
var audio = null             # audio.gd, or null when running silent (tests, screenshots, --mute)
var guide = null             # guide.gd: the first-voyage tour
var hud := {}                # other HUD controls the tour points at, by name
var lbl_money: Label
var scene_now := ""
var tour_spot := Rect2i()    # where the tour suggests putting the room in hand
var no_tour := false
var autotest := false
var seeded := false
var perf_mode := false       # --perf: time 900 frames at 4x and print the average
var perf_n := 0
var perf_t := 0.0
var perf_worst := 0.0
var shot_mode := false
var shot_kind := ""
var shot_t := 0.0
var shot_sel := ""           # --select=forecast, pax, crew or room:<type>, for screenshots of the details panel
var last_report := ""


func _ready() -> void:
	font = ThemeDB.fallback_font
	RenderingServer.set_default_clear_color(Color(0.13, 0.38, 0.55))
	astar.region = Rect2i(0, 0, GW, GT)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	rebuild_nav()
	view = ShipView.new()
	add_child(view)
	view.setup(self)
	build_hud()
	unlocked = Ports.free_ports()
	apply_refit()
	announce_text("Welcome, Captain. Build a check-in desk, three cabin blocks, a buffet and toilets, hire three stewards, then press BOARD.")
	# Test hooks: --autotest runs three fast cruises and prints reports;
	# --shot=play|port|report|planner saves a screenshot to shot_<kind>.png.
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--seed="):
			# Same seed, same cruise: lets a change to the presentation be checked against the rules.
			seeded = true
			PaxTypes.seeded = true
			seed(int(a.get_slice("=", 1)))
	autotest = args.has("--autotest")
	wear_on = not autotest or args.has("--wear")
	sick_on = not autotest or args.has("--sick")
	rowdy_on = not autotest or args.has("--rowdy")
	for a in args:
		if a.begins_with("--shot="):
			shot_kind = a.get_slice("=", 1)
	shot_mode = shot_kind != ""
	perf_mode = args.has("--perf")
	for a in args:      # for screenshots: --shelf=build opens a shelf, --tool=casino picks from it
		if a.begins_with("--shelf="):
			menu.set_open.call_deferred(a.substr(8))
		elif a.begins_with("--tool="):
			set_deferred("tool", a.substr(7))
		elif a.begins_with("--select="):
			shot_sel = a.substr(9)
		elif a.begins_with("--cash="):
			set_deferred("money", float(a.substr(7)))
		elif a.begins_with("--cruises="):
			test_cruises = maxi(1, int(a.substr(10)))
	no_tour = args.has("--notour") or autotest or perf_mode or (shot_mode and shot_kind != "tour")
	if not (autotest or perf_mode or args.has("--mute") or DisplayServer.get_name() == "headless") and (not shot_mode or args.has("--silent")):
		audio = GameAudio.new()
		add_child(audio)
		if args.has("--silent"):      # everything runs, nothing is heard, nothing is remembered
			audio.settings_path = "user://settings_silent.cfg"
		audio.setup()
		if args.has("--silent"):
			AudioServer.set_bus_mute(0, true)
		view.coin.connect(func(_amount): sfx("money", 0.7))
		menu_panel.add_child(audio.make_controls())
		menu_panel.get_child(menu_panel.get_child_count() - 1).position = Vector2(590, 78)
	if not no_tour and (not tour_done() or args.has("--playtest")):
		guide.start()
		tannoy.age = 999.0      # the tour does the welcoming
	if args.has("--playtest"):      # a scripted first-time player with a real mouse: tests/playtester.gd
		var bot = load("res://tests/playtester.gd").new()
		bot.g = self
		add_child(bot)
	if shot_kind == "loaded":
		# A picture of a saved game: --shot=loaded --slot=N
		var slot := 0
		for a in args:
			if a.begins_with("--slot="):
				slot = int(a.get_slice("=", 1))
		var ok: bool = load_game(slot)
		print("LOADED slot %d: %s. Cruise %d, $%d, %d rooms, %d beds, %d crew, %d ports open, upper deck %s, tour showing %s" % [slot, "ok" if ok else "FAILED", voyage + 1, int(money), rooms.size(), total_beds(), crew.size(), unlocked.size(), upper_deck, guide.is_active()])
		return
	if shot_kind == "fresh":
		return      # a picture of a brand new game
	if autotest or shot_mode:
		build_demo_ship()
		if shot_kind == "planner":
			open_planner()
			return
		if shot_kind == "tours":
			open_tours()
			return
		if shot_kind == "prices":
			open_prices()
			return
		if shot_kind == "dock":
			open_refit()
			return
		if shot_kind == "goals":
			open_career()
			return
		if shot_kind == "menu":
			open_menu()
			return
		if args.has("--savetest"):
			save_self_test()
			get_tree().quit()
			return
		if shot_kind == "inport":
			return
		if shot_kind == "shows":
			ent.set_day_kinds(Ports.plan_days(stops))
			ent.auto_book(Ports.plan_days(stops).size(), money * 0.5, reputation, signed_acts, taste_mix())
			open_shows()
			return
		start_voyage()
		if phase == PH_PORT:
			print("AUTOTEST FAIL: the voyage would not start")
			get_tree().quit(1)
			return
		if shot_mode:
			set_speed(4)
	elif perf_mode:
		build_demo_ship()
		no_events = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		start_voyage()
		start_voyage()      # a second press sails past any warning
		set_speed(4)


func _process(delta: float) -> void:
	var slide_to := 0.0
	if menu.open == "build":
		# Slide the ship up so the last rows of deck are not under the shelf.
		var my: float = get_viewport().get_mouse_position().y
		slide_to = view_shift
		if my > 480.0:
			slide_to = -50.0
		elif my < 150.0:
			slide_to = 0.0
	if view_shift != slide_to:
		view_shift = move_toward(view_shift, slide_to, delta * 360.0)
		view.position.y = view_shift
	hover = mouse_tile(get_global_mouse_position())
	if autotest:
		for i in 40:
			sim_step(0.05)
	elif shot_mode and not shot_ready():
		for i in 20:
			sim_step(0.05)      # fast-forward to the moment we want a picture of
	else:
		var dt: float = minf(delta, 0.05)
		if not event_popup.visible and not prices_panel.visible and not menu_bg.visible:      # the world holds its breath while you decide
			for i in speed:
				sim_step(dt)
	if shot_mode and shot_ready():
		if shot_sel.begins_with("build:"):
			tool = shot_sel.substr(6)
			details.refresh()
			details.dodge_for(Vector2(1100, 300))
		elif shot_sel == "forecast":
			menu.show_forecast = true
		elif (shot_sel == "pax" or shot_sel == "pax:ill") and sel_pax == null:
			for p in pax:
				if p.state == ST_QUEUE or p.state == ST_WALK:
					sel_pax = p
					if shot_sel == "pax:ill":      # with --sick: this one has the lurgy, and so have a few others
						var green := 0
						for q in pax:
							if green < 6 and q.checked_in and (q == p or q.state == ST_WALK or q.state == ST_IDLE) and fall_ill(q):
								green += 1
					break
		elif shot_sel.begins_with("pax:rowdy") and sel_pax == null:      # pax:rowdy, or pax:rowdy:escort with --officers=1
			var loud: Array = []
			for p in pax:
				if p.checked_in and (p.state == ST_WALK or p.state == ST_IDLE) and seen(tile_of(p.pos)) and tile_of(p.pos).x > 8 and loud.size() < 3:
					p.tipsy = Order.ROWDY_AT
					turn_rowdy(p)
					loud.append(p)
			if not loud.is_empty():
				sel_pax = loud[0]
				if shot_sel.ends_with(":escort"):
					for c in crew:
						if c.role == "officer":
							crew_release(c)
							c.pos = sel_pax.pos + Vector2(-14, 0)
							c.charge = sel_pax
							sel_pax.escort = c
							take_in_hand(c, sel_pax)
							break
		elif shot_sel == "crew" and sel_crew == null:
			for c in crew:
				if c.state != ST_INSIDE:
					sel_crew = c
					break
		elif shot_sel.begins_with("office") and not office.visible:
			var bits: PackedStringArray = shot_sel.split(":")      # office:hire:cleaner:5, office:crew, office:dismiss:3, office:empty
			office.toggle()
			if bits.size() > 1 and bits[1] == "empty":
				applicants = applicants.filter(func(a): return a["job"] != "steward")
			elif bits.size() > 1 and bits[1] == "hire":
				office.job = bits[2] if bits.size() > 2 else "steward"
				office.at[office.job] = int(bits[3]) if bits.size() > 3 else 0
			elif bits.size() > 1:
				office.tab = "crew"
				if bits[1] == "dismiss":
					office.asking = crew[int(bits[2])]
				elif bits[1] == "rises":      # a ship with some service behind it
					for i in crew.size():
						crew[i].trips = (i * 5) % 11
						crew[i].trait_id = Roster.trait_of(crew[i].name, crew[i].role)
						crew[i].wage += Roster.raise_for(float(WAGE[crew[i].role])) * Roster.stripes_for(crew[i].trips)
						if i % 3 == 1 and Roster.stripes_for(crew[i].trips) > 0:
							crew[i].wage -= Roster.raise_for(float(WAGE[crew[i].role]))
							crew[i].ask = Roster.raise_for(float(WAGE[crew[i].role]))
							crew[i].waited = i % 2
						crew_tune(crew[i])
			office.t_next = 0.0
		elif shot_sel.begins_with("room:") and selected == null:
			var want: PackedStringArray = shot_sel.split(":")      # room:bar, room:bar:worn, room:bar:broken, room:bar:mending
			for r in rooms:
				if r.type == want[1]:
					selected = r
					if want.size() > 2 and Engineering.wears(r.type):
						r.wear = 62.0 if want[2] == "worn" else Engineering.BROKEN
						if want[2] == "mending":      # with --engineers=1: one is already at it
							for c in crew:
								if c.role == "engineer":
									crew_release(c)
									c.room = r
									c.goal = "mend"
									c.state = ST_INSIDE
									c.timer = 99.0
									r.engineer = c
									break
					break
		shot_t += delta
		if shot_t > 1.5:
			var img := get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("res://shot_%s.png" % shot_kind))
			get_tree().quit()
	if perf_mode and phase == PH_SEA and day_t > 12.0:
		perf_n += 1
		perf_t += delta
		if perf_n > 30:
			perf_worst = maxf(perf_worst, delta)
		if perf_n >= 900:
			print("PERF: %d aboard, %.2f ms a frame, %.0f fps, worst frame %.1f ms" % [pax.size(), perf_t / perf_n * 1000.0, perf_n / perf_t, perf_worst * 1000.0])
			get_tree().quit()
	update_hud()
	present(delta)


func shot_ready() -> bool:
	if shot_kind == "shows":
		return ent_panel.visible
	if shot_kind == "event":
		return event_popup.visible
	if shot_kind == "report":
		return phase == PH_REPORT
	if shot_kind == "port":
		return not port_today.is_empty() and day_t > 9.0
	if shot_kind == "play" or shot_kind == "upper":
		view_deck = 1 if shot_kind == "upper" else 0
		return phase == PH_SEA and day_t > 30.0
	return true


# ================================================================ grid
func deck_of(c: Vector2i) -> int:
	return 1 if c.y >= DECK_OFF else 0


func is_deck(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= GW or c.y >= GT:
		return false
	var dk: int = deck_of(c)
	if dk == 1 and not upper_deck:
		return false
	var y: int = c.y - dk * DECK_OFF      # row within its own deck
	if y >= GH:
		return false
	if c.x >= hull_w:
		return false
	var bow: int = c.x - (hull_w - 8)
	if bow > 0:
		var inset: int = int(bow * 1.1)
		if y < inset or y >= GH - inset:
			return false
	if c.x == 0 and (y < 2 or y >= GH - 2):
		return false
	return true


func mouse_tile(p: Vector2) -> Vector2i:
	# The tile under a screen position on the deck being looked at.
	var c: Vector2i = tile_of(p - Vector2(0, view_shift))
	if c.y < 0 or c.y >= GH:
		return Vector2i(c.x, -5)
	return c + Vector2i(0, view_deck * DECK_OFF)


func walk_dist(a: Vector2i, b: Vector2i) -> float:
	# Rough walking distance. Another deck means going by the handiest stairs.
	if deck_of(a) == deck_of(b):
		return absf(a.x - b.x) + absf(a.y - b.y)
	var best := INF
	for s in stairs:
		if deck_of(s) == deck_of(a):
			var o: Vector2i = stairs[s]
			best = minf(best, absf(a.x - s.x) + absf(a.y - s.y) + absf(o.x - b.x) + absf(o.y - b.y) + STAIR_WALK)
	return best


func tile_of(p: Vector2) -> Vector2i:
	var v: Vector2 = ((p - ORIGIN) / TILE).floor()
	return Vector2i(int(v.x), int(v.y))


func centre(c: Vector2i) -> Vector2:
	return ORIGIN + (Vector2(c) + Vector2(0.5, 0.5)) * TILE


func walkable(c: Vector2i) -> bool:
	return is_deck(c) and not grid_room.has(c) and not walls.has(c)


func base_weight(c: Vector2i) -> float:
	if stairs.has(c):
		return 2.5
	return 1.0 if carpets.has(c) else DECK_WEIGHT


func nearest_walkable(c: Vector2i) -> Vector2i:
	for radius in range(1, 8):
		for y in range(c.y - radius, c.y + radius + 1):
			for x in range(c.x - radius, c.x + radius + 1):
				if walkable(Vector2i(x, y)) and deck_of(Vector2i(x, y)) == deck_of(c):
					return Vector2i(x, y)
	return GANGWAY


func rebuild_nav() -> void:
	layout_rev += 1      # tells the view the deck needs repainting
	for y in GT:
		for x in GW:
			var c := Vector2i(x, y)
			astar.set_point_solid(c, not walkable(c))
			astar.set_point_weight_scale(c, base_weight(c))
	weighted.clear()
	entries.clear()
	for r in rooms:
		entries[r.entry] = true


func find_path(from: Vector2i, to: Vector2i) -> Array:
	if not walkable(from) or not walkable(to):
		return []
	if deck_of(from) == deck_of(to):
		return astar.get_id_path(from, to)
	# Another deck: walk to a flight of stairs, climb, carry on. Try the handiest flight first,
	# and count a crowd on the steps against it.
	var cands: Array = []
	for s in stairs:
		if deck_of(s) == deck_of(from):
			var o: Vector2i = stairs[s]
			var cost: float = absf(from.x - s.x) + absf(from.y - s.y) + absf(o.x - to.x) + absf(o.y - to.y)
			cost += 2.5 * float(int(occ.get(s, 0)) + int(occ.get(o, 0)))
			if is_lift(s):
				var L: Dictionary = lifts[lift_foot(s)]
				if L["moving"] or int(L["deck"]) != deck_of(s):
					cost += 3.0
			else:
				cost += 2.0      # nobody takes the stairs for fun
			cands.append([cost, s])
	cands.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	for cnd in cands:
		var st: Vector2i = cnd[1]
		var a: Array = astar.get_id_path(from, st)
		if a.is_empty():
			continue
		var b: Array = astar.get_id_path(stairs[st], to)
		if b.is_empty():
			continue
		var out: Array = []
		out.append_array(a)
		out.append_array(b)
		return out
	return []


func lift_foot(c: Vector2i) -> Vector2i:
	return Vector2i(c.x, c.y - deck_of(c) * DECK_OFF)


func is_lift(c: Vector2i) -> bool:
	return lifts.has(lift_foot(c))


func new_lift() -> Dictionary:
	return {"deck": 0, "t": 0.0, "moving": false, "riders": [], "carried": 0}


func reset_lifts() -> void:
	for lo in lifts:
		for p in lifts[lo]["riders"]:
			p.riding = false
		lifts[lo] = new_lift()
	for c in crew:
		c.riding = false
		c.lift_t = 0.0
		c.climb = 0.0
	v_lift_trips = 0
	stair_wait.clear()
	lift_wait.clear()
	stair_next.clear()
	v_climbs = 0
	v_stair_wait = 0.0
	v_lift_wait = 0.0


func update_lifts(dt: float) -> void:
	# Stairs first: whoever has waited longest at each foot sets off, one every STAIR_GAP.
	for foot in stair_wait:
		if clock < float(stair_next.get(foot, 0.0)):
			continue
		var first = null
		for p in stair_wait[foot]:
			if p.state == ST_WALK and (first == null or p.lift_t > first.lift_t):
				first = p
		if first != null:
			first.climb = 0.001
			first.lift_t = 0.0
			stair_next[foot] = clock + STAIR_GAP
	stair_wait.clear()
	# Each lift is one car: doors open, up to LIFT_CAP step in, it travels, they step out.
	for lo in lifts:
		var L: Dictionary = lifts[lo]
		var riders: Array = L["riders"]
		var here: Vector2i = lo + Vector2i(0, int(L["deck"]) * DECK_OFF)
		var there: Vector2i = lo + Vector2i(0, (1 - int(L["deck"])) * DECK_OFF)
		if L["moving"]:
			L["t"] = float(L["t"]) - dt
			if float(L["t"]) <= 0.0:
				L["moving"] = false
				L["deck"] = 1 - int(L["deck"])
				L["t"] = LIFT_DWELL
				for p in riders:
					p.riding = false
					p.climb = 0.0
					p.lift_t = 0.0
					if "needs" in p:
						v_lift_trips += 1
					p.pos = centre(there) + p.offset
					if p.state == ST_WALK and p.path_i < p.path.size() and p.path[p.path_i] == there:
						p.path_i += 1
					elif p.state == ST_WALK:
						p.repath_t = 0.0
				L["carried"] = int(L["carried"]) + riders.size()
				if not riders.is_empty():
					sfx("lift", 0.6)
				riders.clear()
			continue
		var was_empty: bool = riders.is_empty()
		var waiting: Array = lift_wait.get(here, [])
		waiting.sort_custom(func(a, b): return a.lift_t > b.lift_t)      # longest wait boards first
		for p in waiting:
			if riders.size() >= LIFT_CAP:
				break
			if not p.riding and p.state == ST_WALK:
				p.riding = true
				p.pos = centre(here)
				riders.append(p)
		L["t"] = float(L["t"]) - dt
		if was_empty and not riders.is_empty() and float(L["t"]) <= 0.0:
			L["t"] = 0.5      # hold the doors a moment for whoever is right behind
		var called: bool = not (lift_wait.get(there, []) as Array).is_empty()
		if riders.size() >= LIFT_CAP or (float(L["t"]) <= 0.0 and (not riders.is_empty() or called)):
			L["moving"] = true
			L["t"] = LIFT_TIME
	lift_wait.clear()


func rebuild_occ() -> void:
	occ.clear()
	for p in pax:
		if p.state == ST_INSIDE or p.state == ST_GONE or p.state == ST_ASHORE or p.riding:
			continue
		var t: Vector2i = tile_of(p.pos)
		occ[t] = int(occ.get(t, 0)) + 1
	for c in crew:
		if c.state != ST_INSIDE and not c.riding:
			var ct: Vector2i = tile_of(c.pos)
			occ[ct] = int(occ.get(ct, 0)) + 1


func refresh_weights() -> void:
	# Busy tiles cost more to walk through, so people route around jams.
	for c in weighted:
		astar.set_point_weight_scale(c, base_weight(c))
	weighted.clear()
	for c in occ:
		var n: int = occ[c]
		if n > 1 and walkable(c):
			astar.set_point_weight_scale(c, base_weight(c) + 0.6 * (n - 1))
			weighted.append(c)
		if n > 2:
			heat[c] = float(heat.get(c, 0.0)) + (n - 2)


# ================================================================ rooms
func entry_for(rect: Rect2i, d: int) -> Array:
	var mx: int = rect.position.x + int(rect.size.x / 2.0)
	var my: int = rect.position.y + int(rect.size.y / 2.0)
	if d == 0:
		return [Vector2i(mx, rect.end.y), Vector2i(0, 1)]
	if d == 1:
		return [Vector2i(rect.position.x - 1, my), Vector2i(-1, 0)]
	if d == 2:
		return [Vector2i(mx, rect.position.y - 1), Vector2i(0, -1)]
	return [Vector2i(rect.end.x, my), Vector2i(1, 0)]


func reserved(c: Vector2i) -> bool:
	if c == GANGWAY or c == GANGWAY + Vector2i(1, 0) or stairs.has(c):
		return true
	for r in rooms:
		if r.entry == c:
			return true
	return false


func can_place(type: String, cell: Vector2i, d: int) -> bool:
	var size: Vector2i = DEFS[type]["size"]
	var rect := Rect2i(cell, size)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not walkable(c) or reserved(c):
				return false
	var e: Vector2i = entry_for(rect, d)[0]
	return walkable(e) and not rect.has_point(e) and not stairs.has(e)


func place_room(type: String, cell: Vector2i, d: int, free: bool = false):
	if not can_place(type, cell, d):
		return null
	var cost: float = DEFS[type]["cost"]
	if not free:
		if money < cost:
			announce_text("The accountant says no. (Not enough money.)")
			return null
		money -= cost
	var r = RoomScript.new()
	r.type = type
	r.rect = Rect2i(cell, DEFS[type]["size"])
	r.door = d
	var e: Array = entry_for(r.rect, d)
	r.entry = e[0]
	r.out_dir = e[1]
	rooms.append(r)
	for y in range(r.rect.position.y, r.rect.end.y):
		for x in range(r.rect.position.x, r.rect.end.x):
			grid_room[Vector2i(x, y)] = r
			carpets.erase(Vector2i(x, y))
	rebuild_nav()
	for other in rooms:
		compute_spots(other)
	# Anyone standing where the room just appeared gets shoved out of the door.
	for p in pax:
		if p.state != ST_INSIDE and p.state != ST_GONE and r.rect.has_point(tile_of(p.pos)):
			p.pos = centre(r.entry)
			if p.state == ST_WALK:
				p.state = ST_IDLE
	if not free:
		sfx("build")
		career_check()
	return r


func compute_spots(r) -> void:
	r.spots.clear()
	var c: Vector2i = r.entry
	for i in 7:
		if not walkable(c):
			break
		var mid: Vector2 = centre(c)
		r.spots.append(mid - Vector2(r.out_dir) * 7.0)
		r.spots.append(mid + Vector2(r.out_dir) * 7.0)
		c += r.out_dir
	if r.spots.is_empty():
		r.spots.append(centre(r.entry))


func demolish(r) -> void:
	if phase == PH_DISEMBARK:
		announce_text("No demolition while passengers are filing off. It looks bad.")
		return
	if r.type == "cabins" and phase != PH_PORT and phase != PH_REPORT:
		announce_text("Those cabins are sold. Wait until we're back in port.")
		return
	r.dead = true
	v_gone["walkouts"] = int(v_gone["walkouts"]) + int(r.giveups)
	if r.type == "casino":
		v_gone["casino"] = float(v_gone["casino"]) + float(r.income)
	elif r.type == "shop" or r.type == "boutique":
		v_gone["shop"] = float(v_gone["shop"]) + float(r.income)
	for p in r.inside:
		p.pos = centre(r.entry)
		p.state = ST_IDLE
	for p in r.queue:
		p.state = ST_IDLE
	r.inside.clear()
	r.queue.clear()
	for c in grid_room.keys():
		if grid_room[c] == r:
			grid_room.erase(c)
	rooms.erase(r)
	sfx("bulldoze")
	money += float(DEFS[r.type]["cost"]) * 0.5
	if selected == r:
		selected = null
	rebuild_nav()
	for other in rooms:
		compute_spots(other)


func paint(c: Vector2i) -> void:
	# Walls block movement. Carpet is a corridor: quicker, and people prefer it.
	if tool == "stairs" or tool == "lift":
		var link_cost: float = LIFT_COST if tool == "lift" else STAIR_COST
		if not upper_deck:
			announce_text("%s to where? Build the upper deck first (the Deck button)." % ("A lift" if tool == "lift" else "Stairs"))
			return
		var lo := Vector2i(c.x, c.y - deck_of(c) * DECK_OFF)
		var hi: Vector2i = lo + Vector2i(0, DECK_OFF)
		if not walkable(lo) or not walkable(hi) or reserved(lo) or reserved(hi):
			announce_text("Stairs and lifts need a clear tile in the same spot on both decks.")
			return
		if money < link_cost:
			announce_text("The accountant says no. (Not enough money.)")
			return
		money -= link_cost
		carpets.erase(lo)
		carpets.erase(hi)
		stairs[lo] = hi
		stairs[hi] = lo
		if tool == "lift":
			lifts[lo] = new_lift()
	elif tool == "bulldoze":
		if stairs.has(c):
			if stairs.size() <= 2 and upper_in_use():
				announce_text("That is the only way up, and the upper deck is in use. Build another first.")
				return
			var other: Vector2i = stairs[c]
			stairs.erase(c)
			stairs.erase(other)
			if is_lift(c):
				for p in lifts[lift_foot(c)]["riders"]:
					p.lift_t = 0.0
					p.riding = false      # everybody out
					p.repath_t = 0.0
				lifts.erase(lift_foot(c))
				money += LIFT_COST * 0.5
			else:
				money += STAIR_COST * 0.5
		elif walls.has(c):
			walls.erase(c)
			money += WALL_COST * 0.5
		elif carpets.has(c):
			carpets.erase(c)
			money += CARPET_COST * 0.5
		else:
			return
	elif tool == "wall":
		if not walkable(c) or reserved(c) or money < WALL_COST:
			return
		carpets.erase(c)
		walls[c] = true
		money -= WALL_COST
	elif tool == "carpet":
		if not walkable(c) or carpets.has(c) or stairs.has(c) or money < CARPET_COST:
			return
		carpets[c] = true
		money -= CARPET_COST
	else:
		return
	sfx("bulldoze" if tool == "bulldoze" else ("paint" if tool == "wall" or tool == "carpet" else "build"))
	rebuild_nav()
	for r in rooms:
		compute_spots(r)


func upper_in_use() -> bool:
	for r in rooms:
		if deck_of(r.rect.position) == 1:
			return true
	for p in pax:
		if p.state != ST_GONE and p.state != ST_ASHORE and deck_of(tile_of(p.pos)) == 1:
			return true
	for c in crew:
		if deck_of(tile_of(c.pos)) == 1:
			return true
	return false


func deck_button() -> void:
	if upper_deck:
		view_deck = 1 - view_deck
		tool = tool if (tool == "stairs" or tool == "lift") else ""
		selected = null
		return
	if phase != PH_PORT:
		announce_text("A whole new deck is a job for the shipyard. Ask again in port.")
		return
	if money < UPPER_COST:
		announce_text("An upper deck costs %s. The accountant is shaking his head." % cash(UPPER_COST))
		return
	if not deck_ask:
		deck_ask = true
		announce_text("An upper deck costs %s and doubles your floor space. Press Deck again to build it." % cash(UPPER_COST))
		return
	money -= UPPER_COST
	upper_deck = true
	view_deck = 1
	rebuild_nav()
	announce_text("The upper deck is open. It needs a way up: build Stairs (cheap, single file, tiring) or a Lift (dear, carries eight).")
	career_check()


func count_rooms(type: String) -> int:
	var n := 0
	for r in rooms:
		if r.type == type:
			n += 1
	return n


func total_beds() -> int:
	return count_rooms("cabins") * int(DEFS["cabins"]["cap"])


# ================================================================ voyage
func start_voyage() -> void:
	if phase != PH_PORT:
		return
	if count_rooms("checkin") == 0 or count_rooms("cabins") == 0:
		announce_text("You need at least one check-in desk and one cabin block first.")
		return
	if count_crew("steward") == 0:
		announce_text("There is nobody to run the check-in desk. Hire a steward.")
		return
	var kinds := 0
	for st in STAFFED:
		if count_rooms(st) > 0:
			kinds += 1
	if not (autotest or shot_mode) and not crew_warned and count_crew("steward") < kinds:
		crew_warned = true
		announce_text("You have %d kinds of room that need a steward and only %d stewards: some will stay closed. Press Board again to sail anyway." % [kinds, count_crew("steward")])
		return
	if not (autotest or shot_mode) and not stairs_warned and stairs.is_empty():
		for r in rooms:
			if deck_of(r.rect.position) == 1:
				stairs_warned = true
				announce_text("There are rooms on the upper deck and no stairs to reach them. Press Board again to sail anyway.")
				return
	if not (autotest or shot_mode) and not wear_warned and wear_on and count_crew("engineer") == 0:
		# First press of Board with something about to give and nobody to mend it.
		var shaky: Array = rooms.filter(func(r): return Engineering.wears(r.type) and r.wear >= Engineering.SHAKY)
		if not shaky.is_empty():
			wear_warned = true
			announce_text("%s on its last legs and there is no engineer aboard. Hire one in the Purser's Office, or press Board again and hope." % ("The %s is" % DEFS[shaky[0].type]["name"] if shaky.size() == 1 else "%d rooms are" % shaky.size()))
			return
	if not (autotest or shot_mode) and not loss_warned and float(forecast()["net"]) < 0.0:
		# First press of Board on a ship that cannot pay its way: say so before sailing.
		loss_warned = true
		if float(forecast()["plain_net"]) < 0.0:
			announce_text("This cruise is forecast to lose money: too few beds for the running costs. Press Board again to sail anyway.")
		else:
			announce_text("This cruise is forecast to lose money once refunds and surprises are counted. Press Board again to sail anyway.")
		return
	tune_recommendation(false)
	if autotest or shot_mode:
		auto_provision()
	elif not prov_warned:
		# First press of Board with a thin hold: show the shopping list instead of sailing hungry.
		var need: Dictionary = prov.shortfall(expected_pax(), Ports.plan_days(stops).size())
		if int(need["total"]) > 20:
			prov_warned = true
			announce_text("The hold is looking thin. Stock up, or press Board again to sail hungry.")
			open_provisions()
			return
	var problem: String = Ports.validate(stops, unlocked, total_beds())
	if problem != "":
		announce_text("Itinerary problem: " + problem)
		return
	for c in crew:
		c.state = ST_IDLE
		c.room = null
		c.goal = ""
		c.timer = 0.0
		c.energy = randf_range(55.0, 100.0)       # a night in port does wonders, for most
		c.charge = null
		c.pos = centre(GANGWAY + Vector2i(1, 0)) + c.offset
	v_wages = 0.0
	v_refunds = 0.0
	v_gone = {"walkouts": 0, "casino": 0.0, "shop": 0.0}
	v_furious = 0
	v_breaks = 0
	v_mends = 0
	v_ill = 0
	v_treated = 0
	v_alone = 0
	v_sick_left = 0
	v_sick_refunds = 0.0
	sick_said = 0
	rowdy_said = false
	v_rowdy = 0
	v_escorted = 0
	v_sobered = 0
	v_rowdy_gripes = 0
	v_rowdy_mood = 0.0
	voyage += 1
	pax.clear()
	reset_lifts()
	heat.clear()
	complaints.clear()
	for r in rooms:
		r.queue.clear()
		r.inside.clear()
		r.residents.clear()
		r.served = 0
		r.income = 0.0
		r.max_queue = 0
		r.giveups = 0
		r.worker = null
		r.claimed = null
		r.cleaner = null
		r.engineer = null
		r.dirt = 0.0
		r.wanted = 0.0
	v_n = bookings()
	schedule = Ports.plan_days(stops)
	ticket_price = quote_ticket()
	v_fees = 0.0
	v_mood = prices.arrival_mood() + refit.value("arrival_mood") + (3.0 if refit.level("gangway") > 0 else 0.0)
	v_events = 0.0
	v_rep = 0.0
	v_ent = 0.0
	ent.set_day_kinds(schedule)
	ent.drop_unavailable(reputation, signed_acts)
	ent.reset_stats()
	if (autotest or shot_mode) and count_rooms("theatre") > 0 and not no_shows:
		ent.auto_book(schedule.size(), money * 0.5, reputation, signed_acts, taste_mix())
	events_fired.clear()
	closed_until.clear()
	event_checks = 0
	day_extra = 0.0
	v_exc = 0.0
	port_today = {}
	exc_sold.clear()
	exc_late.clear()
	exc.reset_stats()
	prices.reset_stats()
	pax_mix = forecast_mix(v_n)
	mix_all = pax_mix.duplicate()
	if autotest:
		print("   ", forecast_line())
	fc_sailed = forecast()
	v_tickets = 0.0
	for tid in pax_mix:
		v_tickets += ticket_price * float(PaxTypes.get_type(tid)["fare"])
	v_spend = 0.0
	v_upkeep = 0.0
	v_happy_sum = 0.0
	v_left = 0
	money += v_tickets
	to_spawn = v_n
	spawn_t = 5.0      # give the crew a moment to get to their posts
	board_t = 0.0
	day = 0
	day_t = 0.0
	phase = PH_BOARDING
	announce("board")


func spawn_passenger() -> void:
	var p = PaxScript.new()
	p.pos = centre(GANGWAY)
	p.offset = Vector2(randf_range(-7, 7), randf_range(-7, 7))
	p.type = pax_mix.pop_back() if not pax_mix.is_empty() else PaxTypes.default_type()
	p.T = PaxTypes.get_type(p.type)
	p.speed = randf_range(52.0, 72.0) * float(p.T["speed"])
	p.happy = clampf(START_HAPPY + v_mood, 0.0, 100.0)
	for k in p.needs:
		p.needs[k] = clampf(float(p.needs[k]) + randf_range(-15, 15), 30.0, 100.0)
	for r in rooms:
		if r.type == "cabins" and r.residents.size() < int(DEFS["cabins"]["cap"]):
			p.cabin = r
			r.residents.append(p)
			break
	pax.append(p)


func sim_step(dt: float) -> void:
	if phase == PH_PORT or phase == PH_REPORT:
		return
	rebuild_occ()
	clock += dt
	update_lifts(dt)
	unchecked_n = 0
	for p in pax:
		if p.state != ST_GONE and not p.checked_in:
			unchecked_n += 1
	for r in rooms:
		if r.blocked > 0.0:
			r.blocked -= dt
	if phase == PH_SEA or phase == PH_BOARDING or phase == PH_DISEMBARK:
		# Wages tick continuously, so firing people at midnight saves nothing.
		for c in crew:
			var pay: float = c.wage / DAY_LEN * dt
			money -= pay
			v_wages += pay
	weight_t -= dt
	if weight_t <= 0.0:
		weight_t = 0.5
		refresh_weights()

	if phase == PH_BOARDING:
		board_t += dt
		spawn_t -= dt
		if to_spawn > 0 and spawn_t <= 0.0:
			spawn_t = BOARD_GAP
			board_t = 0.0
			to_spawn -= 1
			spawn_passenger()
		var waiting := 0
		for p in pax:
			if not p.checked_in:
				waiting += 1
		if to_spawn == 0 and (waiting == 0 or board_t > 45.0):
			phase = PH_SEA
			day = 1
			day_t = 0.0
			start_day(true)
	elif phase == PH_SEA:
		var before_t: float = day_t
		day_t += dt
		if gong_on and before_t < GONG_AT * DAY_LEN and day_t >= GONG_AT * DAY_LEN:
			dinner_gong()
		if theatre_open():      # no stage, no steward, no show, no fee
			var show: Dictionary = ent.tick(day, day_t / DAY_LEN, randf())
			if not show.is_empty():
				money -= float(show["fee"])
				v_ent += float(show["fee"])
				if str(show["line"]) != "":
					announce_text(str(show["line"]))
		idle_tannoy_t -= dt
		if idle_tannoy_t <= 0.0:
			idle_tannoy_t = randf_range(18.0, 30.0)
			announce("idle")
		for k in closed_until.keys():
			closed_until[k] = maxf(0.0, float(closed_until[k]) - dt)
		if event_checks == 0 and day_t >= DAY_LEN * 0.25:
			event_checks = 1
			check_event()
		elif event_checks == 1 and day_t >= DAY_LEN * 0.6:
			event_checks = 2
			check_event()
		if day_t >= DAY_LEN + day_extra:
			day_t = 0.0
			day_extra = 0.0
			event_checks = 0
			var up := 0.0
			for r in rooms:
				up += float(DEFS[r.type]["upkeep"])
			up += 100.0 + fuel_per_bed() * total_beds()      # the engines do not run on goodwill
			money -= up
			v_upkeep += up
			for p in pax:
				if p.state == ST_ASHORE:
					come_back(p)      # nobody gets left behind (yet)
				elif p.goal == "ashore":
					refund_trip(p)
					p.shore_plan = {}      # missed the boat. Well, missed missing the boat.
					p.goal = ""
					if p.state == ST_WALK:
						p.state = ST_IDLE
			for r in rooms:
				r.blocked = 0.0
			var eod: Dictionary = prov.end_of_day()
			if str(eod["text"]) != "":
				announce_text(str(eod["text"]))
			day += 1
			if day > schedule.size():
				port_today = {}
				begin_disembark()
			else:
				start_day()
	elif phase == PH_DISEMBARK:
		var left := 0
		for p in pax:
			if p.state != ST_GONE:
				left += 1
		if left == 0:
			finish_voyage()

	for p in pax:
		step_pax(p, dt)
	for c in crew:
		step_crew(c, dt)


func begin_disembark() -> void:
	phase = PH_DISEMBARK
	announce("home")
	for c in crew:
		if c.charge != null:
			crew_release(c)      # no more arrests: everybody is going home anyway
	for r in rooms:
		for p in r.inside:
			p.pos = centre(r.entry)
		r.inside.clear()
		r.queue.clear()
	for p in pax:
		if p.state != ST_GONE:
			p.state = ST_IDLE
			p.path = []
			p.timer = randf_range(0.0, 3.0)


func finish_voyage() -> void:
	rating = v_happy_sum / maxf(1.0, v_left)
	reputation = rating if voyage <= 1 else 0.6 * rating + 0.4 * reputation
	reputation = clampf(reputation + v_rep, 0.0, 100.0)      # what the events did to your name
	demand = clampf(0.2 + reputation / 100.0, 0.2, 1.0)
	ticket_price = quote_ticket()
	phase = PH_REPORT
	var stars: int = clampi(int(round(rating / 20.0)), 1, 5)
	var t := "CRUISE %d REPORT\n\n" % voyage
	t += "Passengers: %d      Rating: %s (%d%%)\n" % [v_n, "*".repeat(stars), int(rating)]
	t += "Ticket sales:   $%d\nOnboard spend:  $%d\nExcursions:     %s\nEvents:         %s\nProvisions:    -$%d\nShow fees:     -$%d\nPort fees:     -$%d\nRunning costs: -$%d\nCrew wages:    -$%d\nRefunds:       -$%d  (%d furious)\nProfit:         %s\n" % [
		int(v_tickets), int(v_spend), cash(v_exc), cash(v_events), int(v_prov), int(v_ent), int(v_fees), int(v_upkeep), int(v_wages), int(v_refunds), v_furious,
		cash(v_tickets + v_spend + v_exc + v_events - v_prov - v_ent - v_fees - v_upkeep - v_wages - v_refunds)]
	v_profit = v_tickets + v_spend + v_exc + v_events - v_prov - v_ent - v_fees - v_upkeep - v_wages - v_refunds
	if OS.get_cmdline_user_args().has("--fcdata"):
		var st := 0
		var dr := 0
		for r in rooms:
			st += 1 if STAFFED.has(r.type) else 0
			dr += 1 if DIRT.has(r.type) else 0
		print("FCDATA v=%d n=%d days=%d fc=%d profit=%d refunds=%d furious=%d events=%d nev=%d exc=%d prov=%d ent=%d rating=%d stew=%d staffed=%d clean=%d dirty=%d beds=%d rooms=%d mood=%d fare=%d rep=%d tick=%d spend=%d run=%d finc=%d fcost=%d fref=%d fev=%d lfood=%d lloo=%d lfun=%d manned=%d fyard=%d yard=%d flurgy=%d sickref=%d" % [voyage, v_n, schedule.size(), int(fc_sailed.get("net", 0)), int(v_profit), int(v_refunds), v_furious, int(v_events), events_fired.size(), int(v_exc), int(v_prov), int(v_ent), int(rating), count_crew("steward"), st, count_crew("cleaner"), dr, total_beds(), rooms.size(), int(v_mood), int(ticket_price), int(reputation), int(v_tickets), int(v_spend), int(v_fees + v_upkeep + v_wages), int(fc_sailed.get("income", 0)), int(fc_sailed.get("costs", 0)), int(fc_sailed.get("refunds", 0)), int(fc_sailed.get("events", 0)), int(100.0 * float(service_load(v_n)["food"])), int(100.0 * float(service_load(v_n)["loo"])), int(100.0 * float(service_load(v_n)["fun"])), int(100.0 * float(service_load(v_n)["manned"])), int(fc_sailed.get("yard", 0)), int(Engineering.count_broken(rooms) * Engineering.YARD_FEE) if wear_on else 0, int(fc_sailed.get("lurgy", 0)), int(v_sick_refunds)])
	var goals_done: Array = career.record_cruise(career_stats(true))
	pay_goals(goals_done)
	tune_recommendation(true)
	var missed: int = prov.total_missed()
	if missed > 0 or int(prov.stats["spoiled"]) > 0:
		t += "Shelves: %d customers found them empty, %d units of food went off\n" % [missed, int(prov.stats["spoiled"])]
	if v_breaks > 0:
		var still: int = Engineering.count_broken(rooms)
		t += "Breakdowns: %d. %s\n" % [v_breaks, "All mended at sea." if still == 0 else "%d still out of order: the shipyard will charge %s to mend %s." % [still, cash(still * Engineering.YARD_FEE), "it" if still == 1 else "them"]]
	if v_ill > 0:
		t += Sickbay.report_line(v_ill, v_treated, v_alone, v_sick_left, v_sick_refunds) + "\n"
	if v_rowdy > 0:
		t += Order.report_line(v_rowdy, v_escorted) + "\n"
	last_rowdy = v_rowdy
	t += ent.report_text()
	for extra_line in [exc.report_text(), prices.report_text()]:
		if str(extra_line) != "":
			t += str(extra_line).strip_edges() + "\n"
	if upper_deck and not stairs.is_empty():
		var by_lift: int = v_lift_trips
		t += "Between decks: %d trips by lift, %d by stairs." % [by_lift, v_climbs]
		if v_climbs > 0:
			t += " Longest queue for the stairs: %ds." % int(v_stair_wait)
		if not lifts.is_empty():
			t += " Longest wait for a lift: %ds." % int(v_lift_wait)
		t += "\n"
	t += "\n"
	var keys: Array = complaints.keys()
	keys.sort_custom(func(a, b): return complaints[a] > complaints[b])
	if keys.is_empty():
		t += "Complaints: none. Suspicious.\n"
	else:
		t += "Top complaints:\n"
		for i in mini(4, keys.size()):
			t += "  %dx  %s\n" % [complaints[keys[i]], keys[i]]
	var worst = null
	for r in rooms:
		if r.type != "cabins" and (worst == null or r.max_queue > worst.max_queue):
			worst = r
	if worst != null and worst.max_queue > 0:
		t += "\nLongest queue: %s (%d people, %d gave up)\n" % [DEFS[worst.type]["name"], worst.max_queue, worst.giveups]
	if not goals_done.is_empty():
		var names: Array = []
		var bonus := 0.0
		for g in goals_done:
			names.append(str(g["title"]))
			bonus += float(g["reward"])
		t += "\nGoals met: %s. Bonus %s.\n" % [", ".join(names), cash(bonus)]
		if career.took_rank_up():
			t += "PROMOTED to %s.\n" % career.rank_name()
	t += "\nReputation %d%%. Next cruise: %d%% full at $%d a ticket" % [int(reputation), int(100.0 * bookings() / maxf(1.0, total_beds())), int(ticket_price)]
	if money < BANKRUPT_AT:
		game_over = true
		t = "GAME OVER. You owe the bank $%d. They have taken the\nship, the lifeboats and the good cutlery.\n\n" % int(-money) + t
		btn_next.text = "Start again"
	last_report = t
	lbl_report.text = t
	report_panel.show_report(t, v_profit)
	if not autotest:
		sfx("fanfare" if v_profit >= 0.0 and not game_over else "sad")
	lbl_report.add_theme_font_size_override("font_size", 13 if t.count("\n") < 27 else (12 if t.count("\n") < 31 else 11))
	report_panel.visible = not autotest
	if autotest:
		print(t)
		print("   Aboard: ", PaxTypes.summary(mix_all))
		for r in rooms:
			if r.type != "cabins":
				print("   %-14s served %3d  income $%4d  maxq %2d  gaveup %2d" % [
					DEFS[r.type]["name"], r.served, int(r.income), r.max_queue, r.giveups])
		if wear_on:
			var most_worn := 0.0
			for r in rooms:
				most_worn = maxf(most_worn, r.wear)
			var all_wear := 0.0
			for r in rooms:
				all_wear += r.wear if Engineering.wears(r.type) else 0.0
			print("   WEAR: %d breakdowns, %d visits from an engineer, %d rooms still out of order, most worn %d%%, mean %d%%" % [v_breaks, v_mends, Engineering.count_broken(rooms), int(most_worn), int(all_wear / maxf(1.0, Engineering.count_wearing(rooms)))])
		if sick_on:
			var takings := 0.0
			for r in rooms:
				if r.type == "sickbay":
					takings += r.income
			print("   " + Sickbay.summary(v_ill, v_treated, v_alone, v_sick_left, v_sick_refunds, takings))
		if rowdy_on:
			print("   " + Order.summary(v_rowdy, v_escorted, v_sobered, v_rowdy_gripes, v_rowdy_mood, count_crew("officer")))
		print("   money now $%d\n" % int(money))
		if voyage >= test_cruises or game_over:
			get_tree().quit()
		else:
			next_cruise()
			start_voyage()


func next_cruise() -> void:
	report_panel.visible = false
	pax.clear()
	reset_lifts()
	for r in rooms:
		r.residents.clear()
		r.queue.clear()
		r.inside.clear()
	if game_over:
		get_tree().reload_current_scene()
		return
	v_prov = 0.0
	prov.reset_stats()
	prov_warned = false
	crew_warned = false
	wear_warned = false
	loss_warned = false
	phase = PH_PORT
	crew_homecoming(yard_repairs())
	quay_refill()
	if not (autotest or shot_mode):
		SaveGame.write(0, save_data())


# ================================================================ crew
func count_crew(role: String) -> int:
	var n := 0
	for c in crew:
		if c.role == role:
			n += 1
	return n


func hire(role: String) -> void:
	var c = CrewScript.new()
	c.role = role
	c.pos = centre(GANGWAY + Vector2i(1, 0))
	c.offset = Vector2(randf_range(-6, 6), randf_range(-6, 6))
	c.speed = randf_range(66.0, 78.0)
	c.name = Roster.spare_name(name_serial)
	name_serial += 1
	c.pace = Roster.pace_from_speed(c.speed)
	c.wage = float(WAGE[role])
	crew.append(c)
	sfx("spend")
	career_check()


func hire_applicant(a: Dictionary) -> void:
	# Take someone on from the quay. Their pace is real: it is how fast they walk.
	if not applicants.has(a):
		return
	applicants.erase(a)
	hire(str(a["job"]))
	var c = crew[-1]
	c.name = str(a["name"])
	c.quip = str(a["quip"])
	c.face = str(a["face"])
	c.pace = int(a["pace"])
	c.speed = Roster.PACE_SPEED[c.pace - 1]
	c.trait_id = str(a.get("trait", ""))
	crew_tune(c)


func crew_tune(c) -> void:
	# What a trait, stripes and a grudge do to how someone works.
	var stripes: int = Roster.stripes_for(c.trips)
	c.drain = Roster.trait_num(c.trait_id, "drain", 1.0) * pow(Roster.STRIPE_DRAIN, stripes) * (Roster.SULK_DRAIN if c.ask > 0.0 else 1.0)
	c.rest_mult = Roster.trait_num(c.trait_id, "rest", 1.0)
	c.clean_mult = Roster.trait_num(c.trait_id, "clean", 1.0)
	c.fix_mult = Roster.trait_num(c.trait_id, "fix", 1.0)
	c.march_mult = Roster.trait_num(c.trait_id, "march", 1.0)
	c.notice_mult = Roster.trait_num(c.trait_id, "notice", 1.0)
	c.charm = Roster.trait_num(c.trait_id, "charm", 0.0)


func rises_asked() -> int:
	var n := 0
	for c in crew:
		if c.ask > 0.0:
			n += 1
	return n


func pay_rise(c) -> void:
	if crew.has(c) and c.ask > 0.0:
		c.wage += c.ask
		c.ask = 0.0
		c.waited = 0
		crew_tune(c)
		sfx("spend")


var stagger_rises := true      # pay-rise requests arrive a few at a time (off for old test sums)


func crew_homecoming(first: String = "") -> void:
	# Everyone aboard has served another cruise. A stripe comes with service, and a
	# request comes with the stripe. Ask twice without an answer and they are gone.
	# `first` is other news from the quay, read out ahead of the crew's.
	var asked: Array = []
	var gone: Array = []
	var last: Array = []
	var ask_cap: int = maxi(1, ceili(crew.size() / 4.0))
	for c in crew.duplicate():
		if c.ask > 0.0:
			c.waited += 1
			if c.waited >= Roster.PATIENCE:
				gone.append(c.name)
				dismiss(c)
				continue
			if c.waited == Roster.PATIENCE - 1:
				last.append(c.name)
		var before: int = Roster.stripes_for(c.trips)
		c.trips += 1
		var base: float = float(WAGE[c.role])
		var step: float = Roster.raise_for(base)
		# Owed: a stripe they have not yet been paid for or asked about. Only a few come
		# to the desk each cruise, longest-serving first; the rest ask next time.
		var owed: bool = base + Roster.stripes_for(c.trips) * step - c.wage - c.ask > 0.5
		var due: bool = Roster.stripes_for(c.trips) > before if (not stagger_rises or autotest) else (owed and asked.size() < ask_cap)
		if due:
			c.ask += step
			asked.append(c.name)
			if autotest:
				pay_rise(c)      # nobody is at the desk to say no
		crew_tune(c)
	var t := "" if first == "" else first + " "
	if gone.size() == 1:
		t += "%s has left for a ship that pays. " % gone[0]
	elif gone.size() > 1:
		t += "%d of the crew have left for a ship that pays. " % gone.size()
	if asked.size() == 1:
		t += "%s has earned a stripe and would like a pay rise. See the Purser's Office." % asked[0]
	elif asked.size() > 1:
		t += "%d of the crew have earned a stripe and would like a pay rise. See the Purser's Office." % asked.size()
	if last.size() == 1:
		t += " %s is still waiting for a pay rise, and will leave after this cruise without one." % last[0]
	elif last.size() > 1:
		t += " %d of the crew are still waiting for a pay rise, and will leave after this cruise without one." % last.size()
	if t != "" and not autotest:
		announce_text(t.strip_edges())


func dismiss(c) -> void:
	# Let one person go. They do not come back to the quay.
	if not crew.has(c):
		return
	crew_release(c)
	crew.erase(c)
	if sel_crew == c:
		sel_crew = null


func wage_bill() -> float:
	var w := 0.0
	for c in crew:
		w += c.wage
	return w


func quay_refill() -> void:
	# A few hopefuls turn up each time the ship comes home, if there is room on the quay.
	for i in Roster.NEWCOMERS:
		if applicants.size() >= Roster.QUAY_ROOM:
			return
		applicants.append(Roster.newcomer(newcomer_serial, Roster.newcomer_job(newcomer_serial)))
		newcomer_serial += 1


func fire(role: String) -> void:
	for i in range(crew.size() - 1, -1, -1):
		var c = crew[i]
		if c.role == role:
			crew_release(c)
			crew.remove_at(i)
			return


func crew_release(c) -> void:
	# Drop whatever job this crew member holds and put them back on deck.
	if c.charge != null:
		# An officer lets go of whoever they were after, or had by the elbow.
		var p = c.charge
		c.charge = null
		if p.escort == c:
			p.escort = null
			if p.state == ST_IDLE:
				p.timer = minf(p.timer, 0.5)
	var r = c.room
	if r != null:
		if r.worker == c:
			r.worker = null
			r.needs_relief = false
		if r.claimed == c:
			r.claimed = null
		if r.cleaner == c:
			r.cleaner = null
		if r.engineer == c:
			r.engineer = null
		if c.state == ST_INSIDE and not r.dead:
			c.pos = centre(r.entry) + c.offset
	c.room = null
	c.goal = ""
	c.state = ST_IDLE
	c.timer = 0.2


func room_open(r) -> bool:
	if float(closed_until.get(r.type, 0.0)) > 0.0:
		return false      # shut by an event (storm, diva, gulls...)
	if r.wear >= Engineering.BROKEN:
		return false      # out of order until an engineer, or the shipyard, mends it
	return not STAFFED.has(r.type) or r.worker != null


func breakdown(r) -> void:
	# Worn right through. Whoever was queueing is sent away, and the tannoy owns up, once.
	v_breaks += 1
	var room_name: String = DEFS[r.type]["name"]
	for p in r.queue.duplicate():
		p.state = ST_IDLE
		p.timer = 0.5
		p.cooldown[p.need] = Engineering.SULK
		complain(p, Engineering.grumble(room_name), Engineering.HIT)
	r.queue.clear()
	r.wanted = 0.0
	announce_text(Engineering.line(randi(), room_name, count_crew("engineer")))
	if autotest:
		print("   BREAKDOWN: %s, cruise %d day %d" % [room_name, voyage, day])


func mend_nearly_done(r) -> bool:
	# An engineer is inside a broken room and will have it open within a short wait.
	return r.engineer != null and r.engineer.state == ST_INSIDE and r.engineer.goal == "mend" and r.engineer.timer <= Engineering.NEARLY


func can_call_out(r) -> bool:
	return r != null and not r.dead and Engineering.broken(r) and phase != PH_PORT and phase != PH_REPORT


func call_out(r) -> bool:
	# The shipyard's launch comes alongside and mends one room on the spot, at sea prices.
	if not can_call_out(r):
		return false
	if money < Engineering.CALLOUT_FEE:
		announce_text(Engineering.no_credit())
		return false
	if r.engineer != null:
		crew_release(r.engineer)
	r.wear = 0.0
	money -= Engineering.CALLOUT_FEE
	v_upkeep += Engineering.CALLOUT_FEE
	sfx("spend")
	announce_text("The shipyard's launch has been alongside. The %s is open again, and the invoice is being carried up by two men." % DEFS[r.type]["name"])
	return true


func yard_repairs() -> String:
	# Home again: the shipyard mends whatever is still out of order, and charges for each.
	# Returns what the tannoy should say about it, or "".
	var done: Array = Engineering.yard(rooms)
	if done.is_empty():
		return ""
	var bill: float = done.size() * Engineering.YARD_FEE
	money -= bill
	if autotest:
		print("   SHIPYARD: mended %d for $%d" % [done.size(), int(bill)])
	return Engineering.yard_line(done.map(func(r): return str(DEFS[r.type]["name"])))


func nearest_mess(c):
	var best = null
	var best_d := INF
	var here: Vector2i = tile_of(c.pos)
	for r in rooms:
		if r.type == "mess":
			var d: float = walk_dist(here, r.entry)
			if d < best_d:
				best_d = d
				best = r
	return best


func crew_decide(c) -> void:
	if phase == PH_DISEMBARK and c.role == "steward":
		c.timer = 2.0
		return
	if c.energy < TIRED:
		var m = nearest_mess(c)
		if m != null and start_walk(c, m.entry, "rest", m):
			return
		# No mess (or can't reach it): slump against a wall instead. Slow.
		c.goal = "skulk"
		c.state = ST_QUEUE
		return
	if c.role == "officer":
		officer_decide(c)
		return
	var here: Vector2i = tile_of(c.pos)
	var best = null
	var best_s := -INF
	for r in rooms:
		if r.blocked > 0.0:
			continue      # could not get there a moment ago
		var s := -INF
		var dist: float = walk_dist(here, r.entry)
		if dist == INF:
			continue      # no stairs lead there
		if c.role == "steward":
			if not STAFFED.has(r.type) or r.claimed != null:
				continue
			if r.wear >= Engineering.BROKEN and not mend_nearly_done(r):
				continue      # nothing to run until it is all but mended
			# A staffed room only needs someone if its steward is asking for relief.
			if r.worker != null and not r.needs_relief:
				continue
			if r.type == "checkin" and unchecked_n == 0 and to_spawn == 0:
				continue
			if r.type == "desk" and (tour_target().is_empty() or tour_wanted() == 0):
				continue      # nothing to sell until a port is in sight
			s = r.wanted * 2.0 + r.queue.size() * 3.0 - dist * 0.1
			if r.type == "checkin":
				s += 50.0
			if r.needs_relief:
				s += 20.0
		elif c.role == "engineer":
			if r.engineer != null:
				continue
			s = Engineering.urgency(r, dist)      # broken first, then the most worn
		else:
			if r.cleaner != null or r.dirt < 20.0 or r.type == "mess":
				continue
			s = r.dirt - dist * 0.5
		if s > best_s:
			best_s = s
			best = r
	if best == null:
		c.timer = 1.5
		return
	if c.role == "steward":
		if start_walk(c, best.entry, "work", best):
			best.claimed = c
			return
	elif c.role == "engineer":
		if start_walk(c, best.entry, "mend", best):
			best.engineer = c
			return
	elif start_walk(c, best.entry, "clean", best):
		best.cleaner = c
		return
	best.blocked = 20.0      # no way in: walled off or boxed in. Try elsewhere for a bit.
	best.wanted = 0.0
	if not blocked_warned:
		blocked_warned = true
		announce_text("Crew cannot reach the %s. Check its door is not walled in." % DEFS[best.type]["name"])
	c.timer = 0.5


func step_crew(c, dt: float) -> void:
	if c.room != null and c.room.dead:
		crew_release(c)
	if c.riding:
		return
	if c.state == ST_IDLE:
		c.timer -= dt
		if c.timer <= 0.0:
			crew_decide(c)
	elif c.state == ST_WALK and (c.goal == "collar" or c.goal == "escort"):
		step_officer(c, dt)
	elif c.state == ST_WALK:
		c.energy = maxf(0.0, c.energy - 0.4 * c.drain * refit.value("crew_drain_mult") * dt)
		c.repath_t -= dt
		if c.repath_t <= 0.0 and c.path_i < c.path.size() and not c.riding and not (c.climb > 0.0 and not is_lift(tile_of(c.pos))):
			c.repath_t = randf_range(2.0, 3.5)
			var np: Array = find_path(tile_of(c.pos), c.path[c.path.size() - 1])
			if np.is_empty():
				crew_release(c)
				return
			c.path = np
			c.path_i = 1 if np.size() > 1 else 0
			if not (np.size() > 1 and stairs.get(np[0]) == np[1]):
				c.lift_t = 0.0
		if not move_along(c, dt):
			return
		c.state = ST_INSIDE
		if c.goal == "work":
			var post = c.room
			var old = post.worker
			if old != null and old != c:
				crew_release(old)      # handover: the tired steward goes on break
			post.claimed = null
			post.worker = c
			post.needs_relief = false
			post.wanted = 0.0
			c.timer = 0.0
		elif c.goal == "clean":
			c.timer = (1.0 + c.room.dirt / 14.0) * c.clean_mult
		elif c.goal == "mend":
			c.timer = Engineering.fix_time(c.room, c.fix_mult)
	elif c.state == ST_QUEUE:
		# skulking: resting on the spot because there's no mess to go to
		c.energy += 1.5 * dt
		if c.energy >= 60.0:
			c.state = ST_IDLE
			c.timer = 0.0
	elif c.state == ST_INSIDE:
		if c.goal == "work":
			var r = c.room
			var quiet: bool = r.queue.is_empty() and r.inside.is_empty()
			# Serving is tiring; standing behind an empty counter much less so.
			c.energy = maxf(0.0, c.energy - (0.4 if quiet else 1.0) * c.drain * refit.value("crew_drain_mult") * dt)
			var idle_desk: bool = (r.type == "checkin" and quiet and unchecked_n == 0 and to_spawn == 0) or (r.type == "desk" and quiet and c.timer > 4.0 and tour_wanted() == 0)
			# Tired stewards ask for relief and hang on until it arrives (or they drop).
			if c.energy < TIRED - 5.0:
				r.needs_relief = true
			# A steward in a dead-quiet room goes where passengers are being turned away.
			c.timer = c.timer + dt if quiet else 0.0
			var poached := false
			if quiet and c.timer > 6.0 and r.type != "checkin":
				for other in rooms:
					if other != r and STAFFED.has(other.type) and other.worker == null and other.claimed == null and other.wanted > 0.0 and other.blocked <= 0.0:
						poached = true
			if c.energy < 3.0 or idle_desk or poached or phase == PH_DISEMBARK:
				crew_release(c)
				if phase == PH_DISEMBARK:
					c.timer = 9999.0
		elif c.goal == "clean":
			c.energy = maxf(0.0, c.energy - 0.8 * c.drain * refit.value("crew_drain_mult") * dt)
			c.timer -= dt
			if c.timer <= 0.0:
				c.room.dirt = 0.0
				crew_release(c)
		elif c.goal == "mend":
			c.energy = maxf(0.0, c.energy - 0.8 * c.drain * refit.value("crew_drain_mult") * dt)
			c.timer -= dt
			if c.timer <= 0.0:
				c.room.wear = 0.0      # good as new, or near enough
				v_mends += 1
				crew_release(c)
		elif c.goal == "rest":
			c.energy += 5.0 * c.rest_mult * dt
			if c.energy >= 100.0:
				c.energy = 100.0
				crew_release(c)


# ================================================================ the lurgy
func ill_aboard() -> int:
	var n := 0
	for p in pax:
		if p.ill and p.state != ST_GONE:
			n += 1
	return n


func sick_state() -> String:
	# none: no Sick Bay. shut: there is one, with nobody to be the nurse. bust: it is out of order. open: the nurse is in.
	var bays := 0
	var open_bays := 0
	var bust := 0
	for r in rooms:
		if r.type == "sickbay":
			bays += 1
			if room_open(r):
				open_bays += 1
			elif Engineering.broken(r):
				bust += 1
	return Sickbay.state(bays, open_bays, bust)


func fall_ill(p, hit: float = 0.0) -> bool:
	# One passenger goes green. Nobody catches it twice in a cruise. hit is what it does to
	# their mood on the spot: the ship's own dirt is held against the ship, a bad prawn ashore is not.
	if not sick_on or p.ill or p.immune or p.state == ST_GONE:
		return false
	p.ill = true
	p.ill_t = 0.0
	p.ill_griped = false
	v_ill += 1
	p.frail_t = 0.0
	p.happy = clampf(p.happy - hit, 0.0, 100.0)
	p.thought = Sickbay.THOUGHT
	p.thought_t = 4.0
	if p.room != null and p.room.type != "cabins" and Sickbay.avoids(str(DEFS[p.room.type]["need"])):
		# On the way to the bar, or in the queue for it: not any more.
		if p.state == ST_QUEUE:
			p.room.queue.erase(p)
		if p.state == ST_QUEUE or (p.state == ST_WALK and p.goal == "room"):
			p.state = ST_IDLE
			p.timer = 0.5
			p.need = ""
	if seen(tile_of(p.pos)):
		sfx("complaint", 0.4)
	var ill_now: int = ill_aboard()
	if sick_said == 0:
		sick_said = 1
		announce_text(Sickbay.line(randi(), sick_state()))
	elif sick_said == 1 and ill_now >= Sickbay.OUTBREAK:
		sick_said = 2
		announce_text(Sickbay.outbreak_line(ill_now, sick_state()))
	return true


func off_colour(p) -> bool:
	# Ill, or cured and still getting over it: either way no use to the bar.
	return sick_on and (p.ill or p.frail_t > 0.0)


func get_well(p, bay = null) -> void:
	# Cured by the nurse (bay is the Sick Bay, and there is a fee) or by a day and a half of bed rest.
	if not p.ill:
		return
	p.ill = false
	p.immune = true
	p.ill_t = 0.0
	p.frail_t = Sickbay.frail_time(DAY_LEN)      # cured, but not yet up to a cocktail
	if bay == null:
		v_alone += 1
		p.thought = Sickbay.BETTER
		p.thought_t = 3.0
		return
	v_treated += 1
	p.happy = clampf(p.happy + Sickbay.CURE_JOY, 0.0, 100.0)
	money += Sickbay.FEE
	v_spend += Sickbay.FEE
	bay.income += Sickbay.FEE


func sick_decide(p) -> void:
	# What an ill passenger does next: the Sick Bay if the nurse is in, otherwise bed,
	# getting up only for what will not wait.
	if bool(p.tour.get("want", false)):
		p.tour["want"] = false
	if not p.shore_plan.is_empty():
		refund_trip(p)      # in no state to go ashore today
		p.shore_plan = {}
	if float(p.cooldown.get("sick", 0.0)) <= 0.0:
		var bay = pick_room(p, "sick")
		if bay != null and start_walk(p, bay.entry, "room", bay):
			p.need = "sick"
			return
		p.cooldown["sick"] = Sickbay.RETRY
		if bay == null:
			for other in rooms:
				if other.type == "sickbay":
					other.wanted = minf(other.wanted + 1.0, 12.0)      # tells stewards a nurse is wanted
	if not p.ill_griped:
		p.ill_griped = true
		complain(p, Sickbay.COMPLAINT, Sickbay.GRIPE_HIT)
	var worst := ""
	var worst_v := SEEK
	for k in Sickbay.BODILY:
		if float(p.needs[k]) < worst_v and float(p.cooldown.get(k, 0.0)) <= 0.0:
			worst_v = p.needs[k]
			worst = k
	if worst != "":
		seek(p, worst)
		if p.state == ST_IDLE:
			p.timer = 1.0
		return
	if p.cabin != null and not p.cabin.dead and start_walk(p, p.cabin.entry, "cabin", p.cabin):
		p.need = "sickbed"
		return
	p.timer = 2.0


# ================================================================ rowdy passengers and the Master-at-Arms
func rowdy_aboard() -> int:
	var n := 0
	for p in pax:
		if p.rowdy and p.state != ST_GONE:
			n += 1
	return n


func hungover(p) -> bool:
	# Sobered up by themselves today: in no mood for the bar, the shops or the Tour Desk.
	return rowdy_on and p.hung_day == day and p.hung_day >= 0


func in_hand(p) -> bool:
	# A Master-at-Arms has them by the elbow (rather than merely being on the way).
	return p.escort != null and p.escort.goal == "escort"


func asleep_it_off(p) -> bool:
	return p.rowdy and p.need == "sleepoff" and p.state == ST_INSIDE


func order_state() -> String:
	# none: no Master-at-Arms aboard. break: every one of them is resting. coming: somebody will deal with it.
	var resting := 0
	for c in crew:
		if c.role == "officer" and (c.goal == "rest" or c.goal == "skulk"):
			resting += 1
	return Order.how(count_crew("officer"), resting)


func have_one(p, type: String) -> void:
	# Somebody has just walked out of a room: the Bar and the Casino top them up, the Buffet soaks some of it up.
	var more: float = Order.drink(type, p.type)
	if more > 0.0:
		p.tipsy = Order.add(p.tipsy, more)
		if not p.rowdy and Order.rowdy(p.tipsy):
			if pax.size() < quiet_under or v_rowdy >= Order.most(pax.size()):
				p.tipsy = Order.ROWDY_AT - 1.0      # enough singers for one cruise: this one stops at merry
			else:
				turn_rowdy(p)
	elif p.tipsy > 0.0 and not p.rowdy:
		p.tipsy = Order.add(p.tipsy, -Order.soak(type))


func turn_rowdy(p) -> bool:
	# One over the eight. The tannoy mentions the first of the cruise, and what is being done.
	if not rowdy_on or p.rowdy or p.state == ST_GONE or p.state == ST_ASHORE:
		return false
	p.rowdy = true
	p.rowdy_t = 0.0
	p.rowdy_pulse = Order.PULSE
	p.thought = Order.SONG
	p.thought_t = 4.0
	v_rowdy += 1
	if p.state == ST_QUEUE and p.room != null:
		p.room.queue.erase(p)
		p.state = ST_IDLE
		p.timer = 0.5
	if seen(tile_of(p.pos)):
		sfx("happy", 0.5)
	if not rowdy_said:
		rowdy_said = true
		announce_text(Order.line(randi(), order_state()))
	return true


func sober_up(p, in_bed: bool) -> void:
	# In bed: slept it off after being walked there, and only a little sheepish.
	# Otherwise: a sea day of singing has caught up with them, and so has the headache.
	if not p.rowdy:
		return
	if p.escort != null:
		crew_release(p.escort)      # nothing left to arrest
	p.rowdy = false
	p.rowdy_t = 0.0
	p.tipsy = 0.0
	if in_bed:
		p.happy = clampf(p.happy - Order.BED_HIT, 0.0, 100.0)
		p.thought = Order.SENT_TO_BED
		p.thought_t = 3.0
		return
	v_sobered += 1
	p.happy = clampf(p.happy - Order.HANGOVER, 0.0, 100.0)
	p.hung_day = day
	p.thought = Order.HEADACHE
	p.thought_t = 4.0


func rowdy_tick(p, dt: float) -> void:
	# Called for anybody tipsy or rowdy. Tipsiness fades; rowdiness has to run its course.
	if not p.rowdy:
		p.tipsy = Order.fade(p.tipsy, dt)
		return
	if asleep_it_off(p):
		return      # the cabin's own clock wakes them
	p.rowdy_t += dt
	if p.rowdy_t >= Order.alone_time(DAY_LEN):
		sober_up(p, false)
		return
	if in_hand(p) or p.state == ST_INSIDE or p.riding:
		return
	p.rowdy_pulse -= dt
	if p.rowdy_pulse <= 0.0:
		p.rowdy_pulse = Order.PULSE
		rowdy_verse(p)


func rowdy_verse(p) -> void:
	# Another verse. Everybody within earshot is a little crosser, and says so once;
	# the nearest room gets something spilt in it.
	var id: int = p.get_instance_id()
	var where: Vector2i = tile_of(p.pos)
	var reach: float = Order.REACH * TILE
	p.thought = Order.SONG
	p.thought_t = 1.5
	for q in pax:
		if q == p or q.rowdy or not q.checked_in or q.riding:
			continue
		if q.state != ST_IDLE and q.state != ST_WALK and q.state != ST_QUEUE:
			continue
		if q.pos.distance_to(p.pos) > reach or deck_of(tile_of(q.pos)) != deck_of(where) or not Order.minds(q.type):
			continue
		var before: float = q.happy
		if q.rowdy_by.has(id):
			q.happy = clampf(q.happy - Order.HIT * float(q.T.get("fuss", 1.0)), 0.0, 100.0)
		else:
			q.rowdy_by[id] = true
			v_rowdy_gripes += 1
			complain(q, Order.COMPLAINT, Order.HIT)
		v_rowdy_mood += before - q.happy
	var best = null
	var best_d := INF
	for r in rooms:
		if not DIRT.has(r.type) or not r.rect.grow(Order.MESS_REACH).has_point(where) or deck_of(r.rect.position) != deck_of(where):
			continue
		var d: float = Vector2(where).distance_to(Vector2(r.rect.get_center()))
		if d < best_d:
			best_d = d
			best = r
	if best != null:
		best.dirt = minf(100.0, best.dirt + Order.MESS * refit.value("dirt_mult"))


func rowdy_decide(p) -> void:
	# What a rowdy passenger does next: lurch off down the corridor. No rooms, no trips ashore.
	p.need = ""
	p.room = null
	if bool(p.tour.get("want", false)):
		p.tour["want"] = false
	if not p.shore_plan.is_empty():
		refund_trip(p)      # in no state to go ashore today
		p.shore_plan = {}
	var here: Vector2i = tile_of(p.pos)
	if randf() < Order.CROWD_PULL:
		# Singing wants an audience: make for a door with a queue outside it.
		var door = null
		var door_s := 0.0
		for r in rooms:
			if r.type == "cabins" or deck_of(r.entry) != deck_of(here) or r.entry == here:
				continue
			var s: float = (1.0 + r.queue.size()) * randf()
			if s > door_s:
				door_s = s
				door = r
		if door != null and start_walk(p, door.entry, "wander"):
			return
	for i in 4:
		var c: Vector2i = here + Vector2i(randi_range(-Order.ROAM, Order.ROAM), randi_range(-Order.ROAM, Order.ROAM))
		if c != here and walkable(c) and deck_of(c) == deck_of(here) and not grid_room.has(c) and start_walk(p, c, "wander"):
			return
	p.timer = randf_range(1.0, 2.0)


func officer_decide(c) -> void:
	# The nearest rowdy passenger nobody else is after, once the singing has gone on long enough to notice.
	if not rowdy_on or phase == PH_DISEMBARK:
		c.timer = 2.0
		return
	var here: Vector2i = tile_of(c.pos)
	var best = null
	var best_d := INF
	for p in pax:
		if not p.rowdy or p.escort != null or p.state == ST_GONE or p.state == ST_ASHORE or p.state == ST_INSIDE:
			continue
		if p.cabin == null or p.cabin.dead or p.rowdy_t < Order.notice_time(c.notice_mult):
			continue
		var d: float = walk_dist(here, tile_of(p.pos))
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		c.timer = 1.0
		return
	if start_walk(c, tile_of(best.pos), "collar"):
		c.charge = best
		best.escort = c
	else:
		c.timer = 1.0


func take_in_hand(c, p) -> void:
	# Caught up with them. From here the passenger goes where the officer goes: their cabin.
	p.state = ST_IDLE
	p.timer = 0.5
	p.path = []
	p.goal = ""
	p.room = null
	p.need = ""
	p.climb = 0.0
	p.lift_t = 0.0
	if not start_walk(c, p.cabin.entry, "escort", p.cabin):
		crew_release(c)      # no way to the cabin: let them go and think again
		c.timer = 3.0
		return
	c.charge = p      # start_walk kept it; said again for the reader
	p.escort = c


func put_to_bed(c, p) -> void:
	var cabin = p.cabin
	c.charge = null
	p.escort = null
	crew_release(c)
	p.pos = centre(cabin.entry) + p.offset
	p.room = cabin
	p.goal = "cabin"
	p.need = "sleepoff"
	p.state = ST_INSIDE
	p.timer = Order.SLEEP
	cabin.inside.append(p)
	v_escorted += 1


func step_officer(c, dt: float) -> void:
	# A Master-at-Arms on the move: after somebody (collar) or walking them to their cabin (escort).
	var p = c.charge
	if p == null or not p.rowdy or p.escort != c or p.state == ST_GONE or p.state == ST_ASHORE or phase == PH_DISEMBARK \
			or p.cabin == null or p.cabin.dead or asleep_it_off(p):
		crew_release(c)
		return
	var on_stairs: bool = c.riding or (c.climb > 0.0 and not is_lift(tile_of(c.pos)))
	if c.goal == "collar":
		c.energy = maxf(0.0, c.energy - 0.4 * c.drain * refit.value("crew_drain_mult") * dt)
		var near: bool = c.pos.distance_to(p.pos) <= Order.CATCH * TILE and deck_of(tile_of(c.pos)) == deck_of(tile_of(p.pos))
		if near and not on_stairs and not p.riding and p.climb <= 0.0 and p.state != ST_INSIDE:
			take_in_hand(c, p)
			return
		c.repath_t -= dt
		if (c.repath_t <= 0.0 or c.path_i >= c.path.size()) and not on_stairs:
			# They will not stand still: aim again for wherever they have got to.
			c.repath_t = randf_range(1.0, 1.6)
			var np: Array = find_path(tile_of(c.pos), tile_of(p.pos))
			if np.is_empty():
				crew_release(c)
				c.timer = 2.0
				return
			c.path = np
			c.path_i = 1 if np.size() > 1 else 0
			if not (np.size() > 1 and stairs.get(np[0]) == np[1]):
				c.lift_t = 0.0
		move_along(c, dt)
		return
	c.energy = maxf(0.0, c.energy - 0.8 * c.drain * refit.value("crew_drain_mult") * dt)
	c.repath_t -= dt
	if c.repath_t <= 0.0 and c.path_i < c.path.size() and not on_stairs:
		c.repath_t = randf_range(2.0, 3.5)
		var np2: Array = find_path(tile_of(c.pos), c.path[c.path.size() - 1])
		if np2.is_empty():
			crew_release(c)
			return
		c.path = np2
		c.path_i = 1 if np2.size() > 1 else 0
		if not (np2.size() > 1 and stairs.get(np2[0]) == np2[1]):
			c.lift_t = 0.0
	var own_pace: float = c.speed
	c.speed = own_pace * Order.MARCH * c.march_mult
	var there: bool = move_along(c, dt)
	c.speed = own_pace
	p.pos = c.pos + Vector2(9, 2)
	if there:
		put_to_bed(c, p)


# ================================================================ passengers
func complain(p, text: String, hit: float = 0.0) -> void:
	p.thought = text
	p.thought_t = 3.0
	p.happy = clampf(p.happy - hit * float(p.T.get("fuss", 1.0)), 0.0, 100.0)
	complaints[text] = int(complaints.get(text, 0)) + 1
	if seen(tile_of(p.pos)):
		sfx("complaint", 0.55)


func start_walk(p, cell: Vector2i, goal: String, room = null) -> bool:
	var from: Vector2i = tile_of(p.pos)
	if not walkable(from):
		# Something got built on top of them. Shuffle out of the way.
		from = nearest_walkable(from)
		p.pos = centre(from)
	var path: Array = find_path(from, cell)
	if path.is_empty():
		return false
	p.path = path
	p.path_i = 1 if path.size() > 1 else 0
	p.goal = goal
	p.room = room
	p.state = ST_WALK
	p.climb = 0.0
	p.lift_t = 0.0
	p.repath_t = randf_range(2.0, 3.5)
	return true


func move_along(p, dt: float) -> bool:
	var here: Vector2i = tile_of(p.pos)
	var n: int = occ.get(here, 0)
	var budget: float = p.speed * dt / (1.0 + 0.45 * maxf(0.0, n - 2.0))
	if carpets.has(here):
		budget *= CARPET_SPEED
	while p.path_i < p.path.size():
		if p.path_i > 0 and deck_of(p.path[p.path_i]) != deck_of(p.path[p.path_i - 1]):
			if stairs.get(p.path[p.path_i - 1]) != p.path[p.path_i]:
				p.repath_t = 0.0      # the flight has gone: think again
				p.climb = 0.0
				return false
			if p.riding:
				return false
			var foot: Vector2i = p.path[p.path_i - 1]
			if is_lift(foot):
				# Stand and wait: the lift picks people up from this list.
				if not lift_wait.has(foot):
					lift_wait[foot] = []
				lift_wait[foot].append(p)
				p.lift_t += dt
				if "needs" in p:
					v_lift_wait = maxf(v_lift_wait, p.lift_t)
					if p.lift_t > 12.0 and p.gripe_t <= 0.0:
						p.gripe_t = 8.0
						complain(p, "Is this lift ever coming?", 2.0)
				return false
			if p.climb <= 0.0:
				# Stairs are single file: join the queue at the foot and wait to be waved on.
				if not stair_wait.has(foot):
					stair_wait[foot] = []
				stair_wait[foot].append(p)
				p.lift_t += dt
				if "needs" in p:
					v_stair_wait = maxf(v_stair_wait, p.lift_t)
					if p.lift_t > 7.0 and p.gripe_t <= 0.0:
						p.gripe_t = 8.0
						complain(p, "Stuck in a queue for the stairs", 2.0)
				return false
			p.climb += dt
			if p.climb < STAIR_TIME:
				return false
			p.climb = 0.0
			if "needs" in p:
				v_climbs += 1
				p.needs["rest"] = maxf(0.0, float(p.needs["rest"]) - STAIR_TIRE * float(p.T["decay"]["rest"]))
			else:
				p.energy = maxf(0.0, p.energy - 1.0)
			p.pos = centre(p.path[p.path_i]) + p.offset
			p.path_i += 1
			budget = 0.0
			continue
		var wp: Vector2 = centre(p.path[p.path_i]) + p.offset
		var d: float = p.pos.distance_to(wp)
		if d <= budget:
			p.pos = wp
			budget -= d
			p.path_i += 1
		else:
			p.pos = p.pos.move_toward(wp, budget)
			return false
	return true


func pick_room(p, need: String):
	var best = null
	var best_s := INF
	var here: Vector2i = tile_of(p.pos)
	for r in rooms:
		if r.type == "cabins" or DEFS[r.type]["need"] != need:
			continue
		if need != "checkin" and not room_open(r):
			continue
		var d: float = walk_dist(here, r.entry)
		if d == INF:
			continue      # no stairs lead there
		var load: float = float(r.queue.size() + r.inside.size()) / float(DEFS[r.type]["cap"])
		# Nearer and quieter is better; a better venue is worth a longer walk.
		var s: float = d + load * float(DEFS[r.type]["time"]) * 2.5 - float(DEFS[r.type]["gain"]) * 0.15 + randf() * 3.0
		if r.type == "theatre" and need == "fun":
			s -= float(show_visit(p)["attraction"])
		s -= PaxTypes.room_bias(p.type, str(PREF_AS.get(r.type, r.type)))      # each crowd has its favourites
		s -= prices.attract(prices.cat_for_room(r.type))      # and everyone can read a price list
		if r.type == "boutique":
			s -= (float(p.T["spend"]) - 1.0) * 20.0      # big spenders make for the posh shop
		if need == "checkin" and not room_open(r):
			s += 60.0      # a shut desk is a last resort
		if s < best_s:
			best_s = s
			best = r
	return best


func seek(p, need: String) -> void:
	# Head for something that fixes this need, or grumble if there's nothing.
	if need == "rest":
		if p.cabin != null and not p.cabin.dead and start_walk(p, p.cabin.entry, "cabin", p.cabin):
			p.need = need
			return
		p.cooldown[need] = 12.0
		complain(p, "Can't get to my cabin!", 4.0)
		return
	var r = pick_room(p, need)
	if r == null:
		var shut = null
		var bust = null
		for other in rooms:
			if other.type != "cabins" and DEFS[other.type]["need"] == need:
				if other.wear >= Engineering.BROKEN:
					bust = other      # no steward can open this one
					continue
				other.wanted = minf(other.wanted + 1.0, 12.0)     # tells stewards where they are needed
				shut = other
		if shut != null:
			# There is one, but nobody is running it.
			p.cooldown[need] = 6.0
			if need == "tour" and port_today.is_empty():
				return      # there is always tomorrow morning
			complain(p, "The %s is closed!" % DEFS[shut.type]["name"], 3.0)
			return
		if bust != null:
			p.cooldown[need] = Engineering.SULK
			complain(p, Engineering.grumble(DEFS[bust.type]["name"]), Engineering.HIT)
			return
		p.cooldown[need] = 15.0
		if need != "shop":      # shopping is a want, not a need: no shop, no grumble
			complain(p, "No %s on this ship?!" % NEED_WORD[need], 5.0)
		return
	if start_walk(p, r.entry, "room", r):
		p.need = need
	else:
		p.cooldown[need] = 8.0
		complain(p, "Can't get to the %s!" % DEFS[r.type]["name"], 3.0)


func decide(p) -> void:
	if phase == PH_DISEMBARK:
		if not start_walk(p, GANGWAY, "leave"):
			leave_ship(p)
		return
	if not p.checked_in:
		seek(p, "checkin")
		if p.state == ST_IDLE:
			p.timer = 2.0
		return
	if p.rowdy and rowdy_on:
		rowdy_decide(p)
		return
	if p.ill and sick_on:
		sick_decide(p)
		return
	if not p.shore_plan.is_empty() and not port_today.is_empty() and day_t >= p.shore_go_t:
		if day_t > DAY_LEN * 0.55:
			refund_trip(p)
			p.shore_plan = {}
			complain(p, "Missed the trip ashore", 3.0)
		elif start_walk(p, GANGWAY, "ashore"):
			return
		else:
			p.shore_plan = {}
	var frail: bool = off_colour(p) or hungover(p)      # cured, or sobered up, and still off the bar, the shops and the Tour Desk
	if not frail and bool(p.tour.get("want", false)) and float(p.cooldown.get("tour", 0.0)) <= 0.0 and count_rooms("desk") > 0:
		# Wants an excursion: off to the Tour Desk, unless something is really pressing.
		var target: Dictionary = tour_target()
		if target.is_empty() or int(target["day"]) != int(p.tour["day"]) or (not port_today.is_empty() and day_t > DAY_LEN * 0.45):
			p.tour["want"] = false
		else:
			var pressing := false
			for k in p.needs:
				if k != "shop" and float(p.needs[k]) < 30.0:
					pressing = true
			if not pressing:
				seek(p, "tour")
				if p.state == ST_IDLE:
					p.timer = 1.0
				return
	var worst := ""
	var worst_v := SEEK
	if not frail and float(p.needs["fun"]) >= SEEK and float(p.cooldown.get("fun", 0.0)) <= 0.0 and theatre_open():
		# A show they fancy pulls them in before they are properly bored.
		var pull: float = float(show_visit(p)["draw"])
		if pull > 0.0 and float(p.needs["fun"]) < 58.0 + pull:
			worst = "fun"
			worst_v = float(p.needs["fun"]) - pull
	for k in p.needs:
		if frail and Sickbay.avoids(k):
			continue
		if float(p.needs[k]) < worst_v and float(p.cooldown.get(k, 0.0)) <= 0.0:
			worst_v = p.needs[k]
			worst = k
	if worst != "":
		seek(p, worst)
		if p.state == ST_IDLE:
			p.timer = 1.0
		return
	# Nothing urgent: amble about getting in everyone's way.
	var here: Vector2i = tile_of(p.pos)
	var c := here + Vector2i(randi_range(-6, 6), randi_range(-6, 6))
	if not (walkable(c) and deck_of(c) == deck_of(here) and start_walk(p, c, "wander")):
		p.timer = randf_range(1.0, 3.0)


func dinner_gong() -> void:
	# Everybody who is even slightly peckish heads for food at once. Corridors and stairs, brace.
	var n := 0
	for p in pax:
		if p.state == ST_GONE or p.state == ST_ASHORE or not p.checked_in:
			continue
		if float(p.needs["food"]) < GONG_BELOW and float(p.needs["food"]) >= SEEK:
			p.needs["food"] = SEEK - randf_range(1.0, 10.0)
			n += 1
	v_gong += n
	if n > 0:
		sfx("gong")
		announce_text("Dinner is served. %d passengers have dropped everything." % n)


func leave_ship(p) -> void:
	p.state = ST_GONE
	v_happy_sum += p.happy
	v_left += 1
	if p.happy < REFUND_BELOW:
		# Furious passengers march to the complaints desk and get their fare back.
		var back: float = ticket_price * float(p.T["fare"]) * 0.5
		money -= back
		v_refunds += back
		v_furious += 1
	if p.ill and sick_on:
		# Still green at the gangway: a quarter of the fare back, through the same till.
		var owed: float = Sickbay.refund(ticket_price * float(p.T["fare"]))
		money -= owed
		v_refunds += owed
		v_sick_refunds += owed
		v_sick_left += 1


func step_pax(p, dt: float) -> void:
	if p.state == ST_GONE:
		return
	if p.state == ST_ASHORE:
		if day_t >= p.ashore_until:
			come_back(p)
		return
	p.thought_t -= dt
	p.gripe_t -= dt
	for k in p.cooldown:
		p.cooldown[k] = float(p.cooldown[k]) - dt

	if p.checked_in and phase != PH_DISEMBARK:
		var miserable := false
		var merry: bool = rowdy_on and p.rowdy      # too far gone to notice being hungry
		var sore: bool = hungover(p)
		for k in DECAY:
			if merry or ((sore or off_colour(p)) and Sickbay.avoids(k)):
				continue      # too ill to be bored: fun and shopping wait until they are better
			p.needs[k] = maxf(0.0, float(p.needs[k]) - float(DECAY[k]) * float(p.T["decay"][k]) * dt)
			if k != "shop" and float(p.needs[k]) < CRITICAL:
				miserable = true
				p.happy -= 1.2 * dt
				if p.gripe_t <= 0.0:
					p.gripe_t = 10.0
					complain(p, "Desperate for %s" % NEED_WORD[k])
		if not miserable:
			p.happy += 0.02 * dt
		if p.frail_t > 0.0:
			p.frail_t -= dt
		if p.ill and sick_on:
			p.happy -= Sickbay.DRAIN * dt
			p.ill_t += dt
			if p.ill_t >= Sickbay.alone_time(DAY_LEN):
				get_well(p)
		if rowdy_on and (p.rowdy or p.tipsy > 0.0):
			rowdy_tick(p, dt)
	# Queues and the gangway scrum are judged separately, so they do not count as a crush.
	if p.state == ST_WALK and tile_of(p.pos).x > 2 and not entries.has(tile_of(p.pos)) and not stairs.has(tile_of(p.pos)) and int(occ.get(tile_of(p.pos), 0)) >= CROWD_LIMIT:
		p.happy -= 0.8 * dt
		if p.gripe_t <= 0.0:
			p.gripe_t = 10.0
			complain(p, "It's a crush out here")
	p.happy = clampf(p.happy, 0.0, 100.0)

	if p.riding:
		return      # in the lift: nothing to do but study the ceiling
	if in_hand(p):
		return      # being walked to bed: the Master-at-Arms does the steering
	if p.state == ST_IDLE:
		p.timer -= dt
		if p.timer <= 0.0:
			decide(p)
	elif p.state == ST_WALK:
		step_walk(p, dt)
	elif p.state == ST_QUEUE:
		step_queue(p, dt)
	elif p.state == ST_INSIDE:
		p.timer -= dt
		if p.timer <= 0.0:
			leave_room(p)


func step_walk(p, dt: float) -> void:
	if p.room != null and p.room.dead:
		p.state = ST_IDLE
		return
	p.repath_t -= dt
	if p.repath_t <= 0.0 and p.path_i < p.path.size() and not p.riding and not (p.climb > 0.0 and not is_lift(tile_of(p.pos))):
		p.repath_t = randf_range(2.0, 3.5)
		var np: Array = find_path(tile_of(p.pos), p.path[p.path.size() - 1])
		if np.is_empty():
			# Route got walled off: stop and think again.
			p.state = ST_IDLE
			p.timer = 0.3
			return
		else:
			p.path = np
			p.path_i = 1 if np.size() > 1 else 0
			if not (np.size() > 1 and stairs.get(np[0]) == np[1]):
				p.lift_t = 0.0      # gave up on that queue
	if not move_along(p, dt):
		return
	if p.goal == "room":
		var pcat: String = prices.cat_for_room(p.room.type)
		if pcat != "" and prices.balks(pcat, float(p.T["spend"]), randf()):
			# One look at the price list by the door and they are off.
			prices.record_balk(pcat)
			complain(p, "Daylight robbery at the %s" % DEFS[p.room.type]["name"], 1.0)
			p.cooldown[p.need] = 5.0
			p.need = ""
			p.state = ST_IDLE
			p.timer = 0.5
			return
		p.room.queue.append(p)
		p.room.max_queue = maxi(p.room.max_queue, p.room.queue.size() - 1)
		p.state = ST_QUEUE
		p.wait = 0.0
	elif p.goal == "cabin":
		p.room.inside.append(p)
		p.state = ST_INSIDE
		p.timer = float(DEFS["cabins"]["time"]) if p.need == "rest" else (Sickbay.LIE_DOWN if p.need == "sickbed" else 2.0)
	elif p.goal == "ashore":
		go_ashore(p)
	elif p.goal == "leave":
		leave_ship(p)
	else:
		p.state = ST_IDLE
		p.timer = randf_range(1.5, 4.0)


func step_queue(p, dt: float) -> void:
	var r = p.room
	if r == null or r.dead:
		p.state = ST_IDLE
		return
	var idx: int = r.queue.find(p)
	if idx < 0:
		p.state = ST_IDLE
		return
	var spot: Vector2 = r.spots[mini(idx, r.spots.size() - 1)]
	p.pos = p.pos.move_toward(spot, p.speed * dt)
	p.wait += dt
	var cap: int = DEFS[r.type]["cap"]
	if idx == 0 and r.inside.size() < cap and room_open(r):
		r.queue.pop_front()
		r.inside.append(p)
		p.state = ST_INSIDE
		p.timer = float(DEFS[r.type]["time"]) * randf_range(0.85, 1.15)
		if r.type == "checkin":
			p.timer *= refit.value("board_gap_mult")      # the second gangway has its own desk clerk
		if r.type == "theatre":
			p.show = show_visit(p)      # priced by what is on as they sit down
			p.show_slot = Entertainment.slot_at(day_t / DAY_LEN) if show_begun() else -1
		if r.worker != null and r.worker.energy < 5.0:
			p.timer *= 1.6      # an exhausted steward is a slow steward
		return
	if r.type == "checkin":
		# Nobody can skip check-in, so they just stew. But if this desk is shut and
		# another is open, they do have the sense to move.
		if p.wait > 6.0 and not room_open(r):
			for other in rooms:
				if other.type == "checkin" and other != r and room_open(other):
					r.queue.erase(p)
					p.state = ST_IDLE
					p.timer = 0.1
					return
		if p.wait > 15.0:
			p.happy -= 0.6 * dt
			if p.gripe_t <= 0.0:
				p.gripe_t = 12.0
				complain(p, "Check-in is a shambles")
	elif r.wear >= Engineering.BROKEN and p.wait > 2.0 and not mend_nearly_done(r):
		# Walked all this way to read a sign.
		r.queue.erase(p)
		p.cooldown[p.need] = Engineering.SULK
		complain(p, Engineering.grumble(DEFS[r.type]["name"]), Engineering.HIT)
		p.state = ST_IDLE
		p.timer = 0.5
	elif p.wait > PATIENCE * float(p.T["patience"]):
		r.queue.erase(p)
		r.giveups += 1
		p.cooldown[p.need] = 8.0
		complain(p, "Queue for the %s!" % DEFS[r.type]["name"], 8.0)
		p.state = ST_IDLE
		p.timer = 0.5
		if randf() < 0.15:
			announce("giveup")


func leave_room(p) -> void:
	var r = p.room
	p.state = ST_IDLE
	p.timer = 0.4
	if r == null or r.dead:
		return
	r.inside.erase(p)
	p.pos = centre(r.entry) + p.offset
	if DIRT.has(r.type):
		if r.dirt > FILTHY * float(p.T["dirt_tolerance"]):
			complain(p, "Disgusting state of the %s" % DEFS[r.type]["name"], 3.0)
		var was_dirt: float = r.dirt
		r.dirt = minf(100.0, r.dirt + float(DIRT[r.type]) * float(p.T["mess"]) * refit.value("dirt_mult"))
		if sick_on:
			if p.ill:
				r.dirt = minf(100.0, was_dirt + float(DIRT[r.type]) * float(p.T["mess"]) * refit.value("dirt_mult") * Sickbay.mess(r.type))
			elif not p.immune and was_dirt >= FILTHY:
				# The dice only come out in a filthy room, so a clean ship never rolls them.
				if Sickbay.catches(r.type, was_dirt, FILTHY, DIRT, sick_force if sick_force >= 0.0 else randf()):
					fall_ill(p, Sickbay.CATCH_HIT)
	if wear_on and Engineering.use(r):
		breakdown(r)
	if r.worker != null and r.worker.charm != 0.0:
		p.happy = clampf(p.happy + r.worker.charm, 0.0, 100.0)      # a charmer behind the counter, or a grump
	if r.type == "checkin":
		p.checked_in = true
		r.served += 1
		p.need = ""
		if p.cabin != null and start_walk(p, p.cabin.entry, "cabin", p.cabin):
			return
		return
	if r.type == "cabins":
		if rowdy_on:
			if p.need == "sleepoff":
				sober_up(p, true)
			elif p.need == "rest" and not p.rowdy:
				p.tipsy = Order.add(p.tipsy, -Order.soak("cabins"))
		if p.need == "rest" or p.need == "sickbed":
			p.needs["rest"] = 100.0
		p.need = ""
		return
	if r.type == "sickbay":
		r.served += 1
		p.need = ""
		get_well(p, r)
		return
	if r.type == "desk":
		r.served += 1
		p.need = ""
		if bool(p.tour.get("want", false)):
			if book_excursion(p):
				r.income += float(p.tour["booked"]["price"]) - float(p.tour["booked"]["cost"])
			elif not bool(p.tour.get("dear", false)):
				complain(p, "Excursions sold out", 2.0)
		return
	var d: Dictionary = DEFS[r.type]
	var price: float = d["price"]
	var gain: float = d["gain"]
	var joy: float = float(JOY.get(r.type, 0.0)) * PaxTypes.pref(p.type, str(PREF_AS.get(r.type, r.type)))
	var cat: String = prices.cat_for_room(r.type)
	var spend: float = float(p.T["spend"])
	if r.type == "boutique" and randf() > spend * 0.7:
		# Just browsing, thank you.
		p.needs[p.need] = minf(100.0, float(p.needs[p.need]) + gain * 0.6)
		p.happy = clampf(p.happy + 0.5, 0.0, 100.0)
		r.served += 1
		p.need = ""
		return
	if cat != "":
		price *= prices.mult(cat)
		joy += prices.joy(cat, spend)
	if r.type == "casino":
		# The house always wins. On average.
		var stake: float = CASINO_STAKE * prices.mult("casino")
		if randf() < CASINO_WIN:
			price = -stake * 0.6
			joy += 6.0
		else:
			price = stake
			joy += 0.0 if spend >= 0.9 else -1.5
	var dry := false      # the shelves were bare: nothing was drunk
	var show_slot := -2
	if r.type == "theatre":
		# What is on stage decides what a seat is worth, and to whom.
		var v: Dictionary = p.show if not p.show.is_empty() else show_visit(p)
		joy = float(v["joy"]) + prices.joy("theatre", spend)
		gain *= float(v["gain_mult"])
		price = float(v["price"]) * prices.mult("theatre")
		show_slot = p.show_slot
		p.show = {}
	# Buffet, bar and shop sell from the hold. Empty shelves mean no sale and a grumble.
	var line: String = Provisions.line_for_room(r.type)
	if line != "":
		var res: Dictionary = prov.consume(line)
		if res["ok"]:
			joy += float(res["happy"])
			price *= float(res["price_mult"])
		else:
			joy = 0.0
			price = 0.0
			gain *= 0.5
			dry = true
			complain(p, str(res["complaint"]), -float(res["happy"]))
	p.needs[p.need] = minf(100.0, float(p.needs[p.need]) + gain)
	p.happy = clampf(p.happy + joy, 0.0, 100.0)
	r.served += 1
	price *= spend
	if price != 0.0:
		money += price
		v_spend += price
		r.income += price
		if cat != "":
			prices.record_sale(cat, price)
		if show_slot != -2:
			ent.record_sale(day, show_slot, price)
	p.need = ""
	if rowdy_on and not dry:
		have_one(p, r.type)


# ================================================================ HUD
func build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var th: Theme = UITheme.build()

	var top := Panel.new()
	top.theme = th
	top.add_theme_stylebox_override("panel", UITheme.bar())
	top.position = Vector2(0, 0)
	top.size = Vector2(1280, 40)
	layer.add_child(top)
	lbl_money = Label.new()
	lbl_money.position = Vector2(12, 6)
	lbl_money.add_theme_font_size_override("font_size", 18)
	top.add_child(lbl_money)
	lbl_status = Label.new()
	lbl_status.position = Vector2(116, 10)
	lbl_status.add_theme_font_size_override("font_size", 13)
	top.add_child(lbl_status)
	lbl_tannoy = Label.new()      # keeps the last announcement as text; the banner (tannoy.gd) shows it
	lbl_tannoy.visible = false
	top.add_child(lbl_tannoy)
	tannoy = Tannoy.new()
	tannoy.theme = th
	layer.add_child(tannoy)
	for tb in [["Tannoy", 870.0, func(): tannoy.toggle_log()], ["Goals", 944.0, open_career], ["Menu", 1018.0, open_menu]]:
		var gb := Button.new()
		gb.clip_text = true
		gb.text = tb[0]
		gb.position = Vector2(tb[1], 4)
		gb.size = Vector2(70, 32)
		gb.focus_mode = Control.FOCUS_NONE
		gb.add_theme_font_size_override("font_size", 12)
		gb.pressed.connect(tb[2])
		top.add_child(gb)
		hud[str(tb[0]).to_lower()] = gb
	var sx := 1096.0
	for s in [0, 1, 2, 4]:
		var b := Button.new()
		b.clip_text = true
		b.text = "II" if s == 0 else "%dx" % s
		b.position = Vector2(sx, 4)
		b.size = Vector2(42, 32)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(set_speed.bind(s))
		b.tooltip_text = "Pause (Space)" if s == 0 else "Run the ship at %dx speed" % s
		top.add_child(b)
		speed_buttons.append([s, b])
		sx += 45.0

	menu = ShelfMenu.new()
	menu.theme = th
	layer.add_child(menu)
	menu.setup(self)
	btn_board = menu.btn["board"]
	details = DetailsPanel.new()
	details.theme = th
	layer.add_child(details)
	details.setup(self)
	menu.watch(details.btn_act)
	office = PurserOffice.new()
	office.theme = th
	layer.add_child(office)
	office.setup(self)
	lbl_info = Label.new()      # the long line of detail, kept as text; the menu shows it in a strip when it matters
	lbl_info.visible = false
	layer.add_child(lbl_info)

	report_panel = ReportView.new()
	report_panel.theme = th
	report_panel.position = Vector2(340, 44)
	report_panel.visible = false
	layer.add_child(report_panel)
	lbl_report = Label.new()      # the plain text of the report, kept for tests; report_view.gd lays it out
	lbl_report.visible = false
	lbl_report.position = Vector2(24, 14)
	lbl_report.add_theme_font_size_override("font_size", 13)
	lbl_report.size = Vector2(556, 650)
	lbl_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_report.clip_text = true
	report_panel.add_child(lbl_report)
	var nb := Button.new()
	nb.text = "Back to port"
	nb.position = Vector2(210, 672)
	nb.size = Vector2(180, 36)
	nb.pressed.connect(next_cruise)
	UITheme.primary(nb)
	report_panel.add_child(nb)
	btn_next = nb
	prov_panel = ProvPanel.new()
	layer.add_child(prov_panel)
	prov_panel.purchase_requested.connect(_on_purchase)
	prov_panel.closed.connect(close_provisions)
	ent_panel = EntPanel.new()
	layer.add_child(ent_panel)
	ent_panel.sign_requested.connect(_on_sign)
	ent_panel.closed.connect(ent_panel.close)
	exc_panel = ExcPanel.new()
	layer.add_child(exc_panel)
	exc_panel.closed.connect(exc_panel.close)
	prices_panel = PricesPanel.new()
	layer.add_child(prices_panel)
	prices_panel.closed.connect(prices_panel.close)
	refit_panel = RefitPanel.new()
	layer.add_child(refit_panel)
	refit_panel.buy_requested.connect(_on_refit_buy)
	refit_panel.closed.connect(refit_panel.close)
	career_panel = CareerPanel.new()
	layer.add_child(career_panel)
	career_panel.closed.connect(func(): career_panel.visible = false)
	build_menu(layer)
	planner = VoyageMap.new()
	layer.add_child(planner)      # last, so it draws over the rest of the HUD
	planner.itinerary_confirmed.connect(_on_itinerary)
	planner.unlock_requested.connect(_on_unlock)
	planner.cancelled.connect(planner.close)
	event_popup = EventPopup.new()
	layer.add_child(event_popup)      # on top of everything
	event_popup.choice_made.connect(_on_event_choice)
	event_popup.dismissed.connect(_on_event_dismissed)
	guide = Guide.new()
	guide.theme = th
	layer.add_child(guide)      # above every panel, so its prompts are never covered
	guide.finished.connect(_on_tour_finished)
	click_sounds(layer)
	set_speed(1)


func pax_line(p) -> String:
	var doing := "wandering about"
	if p.state == ST_ASHORE:
		doing = "ashore"
	elif not p.checked_in:
		doing = "waiting to check in"
	elif p.room != null and not p.room.dead:
		var rn: String = DEFS[p.room.type]["name"]
		if p.state == ST_WALK:
			doing = "walking to the %s" % rn
			if deck_of(p.room.entry) != deck_of(tile_of(p.pos)):
				doing += " (other deck)"
		elif p.state == ST_QUEUE:
			doing = "queueing for the %s, %ds so far" % [rn, int(p.wait)]
		elif p.state == ST_INSIDE:
			doing = "in the %s" % rn
	elif p.state == ST_WALK and p.goal == "leave":
		doing = "going home"
	elif p.state == ST_WALK and p.goal == "ashore":
		doing = "heading ashore"
	var said: String = "" if p.thought == "" else "  Last grumble: \"%s\"." % p.thought
	if p.ill:
		said = "  Has the lurgy." + said
	if p.rowdy:
		said = "  %s." % Order.STATE["rowdy"] + said
	return "%s: mood %d%%, %s.  Food %d  Toilet %d  Fun %d  Rest %d  Shopping %d.%s" % [
		str(PaxTypes.get_type(p.type).get("short", "Passenger")), int(p.happy), doing,
		int(p.needs["food"]), int(p.needs["loo"]), int(p.needs["fun"]), int(p.needs["rest"]), int(p.needs["shop"]), said]


func set_speed(s: int) -> void:
	speed = s
	for pair in speed_buttons:
		pair[1].button_pressed = pair[0] == s


func select_tool(t: String) -> void:
	deck_ask = false
	tool = "" if tool == t else t
	selected = null
	sel_pax = null
	sel_crew = null


func announce(kind: String) -> void:
	var lines: Array = TANNOY[kind]
	announce_text(lines[randi() % lines.size()])


func announce_text(t: String) -> void:
	if lbl_tannoy != null:
		lbl_tannoy.text = "BING BONG: " + t
		tannoy.say(t)
		sfx("chime")


func update_hud() -> void:
	var ph := "In port"
	if phase == PH_BOARDING:
		ph = "Boarding"
	elif phase == PH_SEA:
		var where: String = "at sea" if port_today.is_empty() else str(port_today["name"])
		ph = "Day %d of %d: %s" % [day, schedule.size(), where]
	elif phase == PH_DISEMBARK:
		ph = "Disembarking"
	elif phase == PH_REPORT:
		ph = "Cruise over"
	var aboard := 0
	var hs := 0.0
	for p in pax:
		if p.state != ST_GONE and p.state != ST_ASHORE:
			aboard += 1
			hs += p.happy
	var mood := "-" if aboard == 0 else "%d%%" % int(hs / aboard)
	var ashore := 0
	for p in pax:
		if p.state == ST_ASHORE:
			ashore += 1
	var shore_txt: String = "" if ashore == 0 else "  (%d ashore)" % ashore
	var cash_now: String = cash(money)
	if cash_now != lbl_money.text:      # only touch the label when the figure changes
		lbl_money.text = cash_now
		lbl_money.add_theme_color_override("font_color", UITheme.TEAL_LT if money >= 0.0 else UITheme.CORAL_LT)
		lbl_status.position.x = lbl_money.position.x + lbl_money.get_minimum_size().x + 18.0
	var room_txt: String = "%d beds" % total_beds() if boats_short() == 0 else "%d lifeboat seats" % pax_limit()
	lbl_status.text = "%s   ·   Aboard %d / %s%s   ·   Mood %s" % [ph, aboard, room_txt, shore_txt, mood]
	menu.refresh(get_process_delta_time())
	if sel_pax != null and (sel_pax.state == ST_GONE or not pax.has(sel_pax)):
		sel_pax = null
	if sel_pax != null:
		lbl_info.text = pax_line(sel_pax)
	elif selected != null:
		var d: Dictionary = DEFS[selected.type]
		if selected.type == "cabins":
			lbl_info.text = "%s: %d residents, %d in right now. Costs $%d a day." % [d["name"], selected.residents.size(), selected.inside.size(), d["upkeep"]]
		else:
			var staff := ""
			if STAFFED.has(selected.type):
				staff = "  STAFFED." if selected.worker != null else "  CLOSED - no steward."
			lbl_info.text = "%s: %d inside (max %d), %d queueing, served %d, earned $%d, longest queue %d, %d gave up, dirt %d%%. Costs $%d a day.%s" % [
				d["name"], selected.inside.size(), d["cap"], selected.queue.size(), selected.served, int(selected.income), selected.max_queue, selected.giveups, int(selected.dirt), d["upkeep"], staff]
	elif tool == "bulldoze":
		lbl_info.text = "Bulldoze: click a room, or drag over walls and corridor, for a 50% refund. Right-click to cancel."
	elif tool == "wall":
		lbl_info.text = "Wall: drag to paint. Nobody can walk through it, and queues stop at it. Right-click to cancel."
	elif tool == "stairs":
		lbl_info.text = "Stairs: click a tile that is clear on both decks. Single file each way, and every flight tires passengers out. Cheap, so build several. Tab swaps decks."
	elif tool == "lift":
		lbl_info.text = "Lift: click a tile that is clear on both decks. One car carrying %d at a time; people queue at the doors, so leave them room. Nobody gets tired. Tab swaps decks." % LIFT_CAP
	elif tool == "" and is_lift(hover):
		var HL: Dictionary = lifts[lift_foot(hover)]
		lbl_info.text = "Lift: car is %s, %d aboard, carried %d this cruise. Holds %d." % ["between decks" if HL["moving"] else ("on the upper deck" if int(HL["deck"]) == 1 else "on the main deck"), (HL["riders"] as Array).size(), int(HL["carried"]), LIFT_CAP]
	elif tool == "carpet":
		lbl_info.text = "Corridor: drag to paint. Passengers walk 35% faster on it and go out of their way to use it. Right-click to cancel."
	elif tool != "":
		var d2: Dictionary = DEFS[tool]
		lbl_info.text = "%s: holds %d, takes %.1fs each, charges $%d, costs $%d a day.  R rotates the door.  Right-click cancels." % [
			d2["name"], d2["cap"], d2["time"], int(d2["price"]), d2["upkeep"]]
	else:
		if phase == PH_PORT:
			lbl_info.text = forecast_line() + "   " + bookings_line()
		elif not mix_all.is_empty():
			lbl_info.text = "Aboard: " + PaxTypes.summary(mix_all) + "     " + prov.summary()
		else:
			lbl_info.text = "Click a room or a passenger for the details.  Space pauses.  Queues grow outwards from each door arrow."
	if sel_crew != null and not crew.has(sel_crew):
		sel_crew = null
	details.refresh()
	if office.visible:
		office.refresh()
	tannoy.centre_x = 640.0 if not details.visible else (798.0 if details.dodge else 482.0)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and office.visible:
		office.visible = false
		get_viewport().set_input_as_handled()
		return
	# Tab swaps decks, as it always has, unless the keyboard is walking the menu.
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_TAB and not e.shift_pressed and upper_deck and get_viewport().gui_get_focus_owner() == null and not modal_open() and open_panel_name() == "":
		show_deck(1 - view_deck)
		get_viewport().set_input_as_handled()


func show_deck(n: int) -> void:
	if upper_deck and view_deck != n:
		view_deck = n
		tool = tool if (tool == "stairs" or tool == "lift") else ""
		selected = null


func _unhandled_input(e: InputEvent) -> void:
	if (planner != null and planner.visible) or (prov_panel != null and prov_panel.visible) or (event_popup != null and event_popup.visible) or (ent_panel != null and ent_panel.visible) or (exc_panel != null and exc_panel.visible) or (prices_panel != null and prices_panel.visible) or (refit_panel != null and refit_panel.visible) or (career_panel != null and career_panel.visible) or (menu_panel != null and menu_bg.visible) or office.visible:
		return      # the planner has the screen
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			tool = ""
			selected = null
			sel_pax = null
			sel_crew = null
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if tannoy.log_open:
				tannoy.toggle_log()
				return
			if guide.is_active() and guide.is_showing() and guide.bubble_rect().has_point(e.position):
				return      # reading the prompt, not building under it
			click_px = e.position + Vector2(0, view_deck * DECK_OFF * TILE - view_shift)
			last_paint = mouse_tile(e.position)
			click(build_cell(last_paint))
	elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		# Drag to paint walls and carpet, or to bulldoze them.
		var c: Vector2i = mouse_tile(e.position)
		if c.y < 0 or last_paint.y < 0:
			last_paint = c      # off the deck: nothing to paint, and no line to draw back from
		elif c != last_paint and (tool == "wall" or tool == "carpet" or tool == "bulldoze"):
			# Fill in every tile between the last one and this, so fast drags leave no gaps.
			var steps: int = maxi(absi(c.x - last_paint.x), absi(c.y - last_paint.y))
			if steps > 40:
				steps = 1
				last_paint = c
			for i in range(1, steps + 1):
				var f: Vector2 = Vector2(last_paint).lerp(Vector2(c), float(i) / steps)
				if deck_of(Vector2i(roundi(f.x), roundi(f.y))) == view_deck:
					paint(Vector2i(roundi(f.x), roundi(f.y)))
			last_paint = c
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_R:
			door = (door + 1) % 4
		elif e.keycode == KEY_SPACE:
			set_speed(1 if speed == 0 else 0)
		elif e.keycode == KEY_H:
			show_heat = not show_heat
		elif e.keycode == KEY_ESCAPE:
			if tool == "":
				menu.set_open("")
			tool = ""


func click(c: Vector2i) -> void:
	if tool == "bulldoze":
		if grid_room.has(c):
			demolish(grid_room[c])
		else:
			paint(c)
	elif tool == "wall" or tool == "carpet" or tool == "stairs" or tool == "lift":
		paint(c)
	elif tool != "":
		if place_room(tool, c, door) == null:
			sfx("error")
	else:
		# A passenger under the pointer wins over the room behind them.
		sel_pax = null
		sel_crew = null
		menu.show_forecast = false
		var best_d := 11.0
		for p in pax:
			if p.state == ST_GONE or p.state == ST_ASHORE or p.state == ST_INSIDE:
				continue
			var pd: float = p.pos.distance_to(click_px)
			if pd < best_d:
				best_d = pd
				sel_pax = p
		for cm in crew:
			if cm.state == ST_INSIDE or cm.riding or not seen(tile_of(cm.pos)):
				continue
			var cd: float = cm.pos.distance_to(click_px)
			if cd < best_d:
				best_d = cd
				sel_crew = cm
				sel_pax = null
		selected = null if (sel_pax != null or sel_crew != null) else grid_room.get(c, null)


# ================================================================ drawing
func tile_rect(c: Vector2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(c) * TILE, Vector2(TILE, TILE))


func room_px(r: Rect2i) -> Rect2:
	return Rect2(ORIGIN + Vector2(r.position) * TILE, Vector2(r.size) * TILE)


func seen(c: Vector2i) -> bool:
	return deck_of(c) == view_deck


func settle_insiders() -> void:
	# People being served stand in a tidy grid inside their room. The view draws them at
	# the furniture, but the positions the rules see are set here, as they always were.
	for r in rooms:
		var px: Rect2 = room_px(r.rect)
		if not seen(r.rect.position):
			for i in r.inside.size():
				r.inside[i].pos = px.position + Vector2(9, 22)
			continue
		var cols: int = maxi(1, int((px.size.x - 10) / 11.0))
		for i in r.inside.size():
			r.inside[i].pos = px.position + Vector2(9 + (i % cols) * 11, 22 + int(i / float(cols)) * 11)


func sfx(sound: String, volume: float = 1.0) -> void:
	if audio != null:
		audio.play(sound, volume)


func click_sounds(n: Node) -> void:
	for ch in n.get_children():
		if ch is BaseButton and not ch.pressed.is_connected(_click):
			ch.pressed.connect(_click)
		click_sounds(ch)


func _click() -> void:
	sfx("click")


func room_tip(t: String) -> String:
	var d: Dictionary = DEFS[t]
	var s := "%s  $%d\n" % [d["name"], int(d["cost"])]
	if t == "cabins":
		s += "Four beds. Passengers come back here to rest."
	elif t == "checkin":
		s += "Nobody boards without it."
	elif t == "mess":
		s += "Where tired crew take a break."
	elif t == "desk":
		s += "Sells trips ashore."
	elif t == "sickbay":
		s += "%s Holds %d at a time." % [Sickbay.tip(), int(d["cap"])]
	else:
		s += "For %s. Holds %d at a time." % [NEED_WORD.get(d["need"], d["need"]), int(d["cap"])]
	if t == "sickbay":
		s += "\nNeeds a steward to be the nurse, or it stays CLOSED."
	elif STAFFED.has(t):
		s += "\nNeeds a steward, or it stays CLOSED."
	if Engineering.wears(t):
		s += "\nWears out with use. An engineer keeps it going."
	if Order.serves(t):
		s += "\n" + Order.tip()
	s += "\nCosts $%d a day to run." % int(d["upkeep"])
	return s


func tour_done() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") != OK:
		return false
	return bool(cfg.get_value("guide", "done", false))


func _on_tour_finished(_skipped: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("guide", "done", true)
	cfg.save("user://settings.cfg")


func open_panel_name() -> String:
	if prov_panel.visible:
		return "provisions"
	if planner.visible:
		return "planner"
	if prices_panel.visible:
		return "prices"
	if ent_panel.visible:
		return "shows"
	if exc_panel.visible:
		return "tours"
	if refit_panel.visible:
		return "dock"
	if career_panel.visible:
		return "goals"
	if menu_bg.visible:
		return "menu"
	if office.visible:
		return "crew"
	if event_popup.visible:
		return "event"
	if report_panel.visible:
		return "report"
	return ""


func rect_of(c: Control) -> Rect2:
	return Rect2(c.global_position, c.size)


func present(delta: float) -> void:
	# Everything that is only for show: which background sound, and the tour.
	var scene := "sea"
	if phase == PH_PORT or phase == PH_BOARDING or phase == PH_DISEMBARK or phase == PH_REPORT or not port_today.is_empty():
		scene = "port"
	if scene != scene_now:
		if audio != null:
			audio.set_scene(scene)
			if scene_now != "":
				sfx("horn")      # one blast on leaving, one on arriving
		scene_now = scene
	if guide == null or not guide.is_active():
		return
	var counts := {}
	for r in rooms:
		counts[r.type] = int(counts.get(r.type, 0)) + 1
	var needed := 0
	for r in rooms:
		if STAFFED.has(r.type):
			needed += 1
	var short: Dictionary = prov.shortfall(expected_pax(), Ports.plan_days(stops).size())
	var s := {"phase": phase, "rooms": counts, "beds": total_beds(), "stewards": count_crew("steward"), "stewards_needed": needed,
		"cleaners": count_crew("cleaner"), "money": money, "tool": tool, "forecast_net": float(forecast_net()) if total_beds() > 0 and phase == PH_PORT else -1.0,
		"stocked": int(short["total"]) <= 20, "panel": open_panel_name(), "voyage": voyage, "speed": speed, "day": day}
	tour_spot = Rect2i()
	var targets := {"deck": suggest_spot(tool) if DEFS.has(tool) and view_deck == 0 else Rect2(ORIGIN + Vector2(2, 6) * TILE, Vector2(6, 8) * TILE), "gangway": tile_rect(GANGWAY),
		"tannoy": Rect2(Tannoy.AREA.position, Vector2(Tannoy.AREA.size.x, 34)), "report": rect_of(report_panel), "report_next": rect_of(btn_next),
		"speed": Rect2(rect_of(speed_buttons[0][1]).position, Vector2(177, 32))}
	for k in ["deck", "gangway"]:
		targets[k] = Rect2(targets[k].position + Vector2(0, view_shift), targets[k].size)
	for k in hud:
		targets[k] = rect_of(hud[k])
	targets.merge(menu.targets())
	if details.visible:
		targets["info"] = rect_of(details)
	if office.visible:
		targets.merge(office.targets(), true)
	if tannoy.showing():
		targets["tannoy"] = tannoy.banner_rect()
	targets["provisions_auto"] = rect_of(prov_panel.btn_auto)
	targets["provisions_done"] = rect_of(prov_panel.btn_done)
	guide.tick(delta, s, targets)


func build_cell(c: Vector2i) -> Vector2i:
	# A room goes down with its top-left corner under the pointer. While the tour is
	# pointing at a spot, a click anywhere inside that spot snaps to it.
	if guide != null and guide.is_active() and guide.is_showing() and DEFS.has(tool) and tour_spot.has_point(c):
		return tour_spot.position
	return c


func suggest_spot(type: String) -> Rect2:
	# A sensible, valid place for the room in hand, for the tour to point at.
	var anchors := {"checkin": Vector2i(3, 8), "cabins": Vector2i(2 + 4 * count_rooms("cabins"), 1), "buffet": Vector2i(10, 7), "toilet": Vector2i(16, 7), "bar": Vector2i(21, 7)}
	var a: Vector2i = anchors.get(type, Vector2i(8, 8))
	var sz: Vector2i = DEFS[type]["size"]
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for y in GH:
		for x in hull_w:
			var c := Vector2i(x, y)
			var dist: float = Vector2(c - a).length()
			if dist >= best_d or not can_place(type, c, door):
				continue
			var roomy := Rect2i(c, sz).grow(1)
			var clear := not roomy.has_point(GANGWAY + Vector2i(1, 0))
			for r in rooms:
				if roomy.intersects(r.rect):
					clear = false
					break
			if clear:
				best = c
				best_d = dist
	if best.x < 0:
		tour_spot = Rect2i()
		return Rect2(ORIGIN + Vector2(2, 6) * TILE, Vector2(6, 8) * TILE)
	tour_spot = Rect2i(best, sz)
	return room_px(tour_spot)


func modal_open() -> bool:
	return event_popup.visible or prices_panel.visible or menu_bg.visible


func mood_colour(h: float) -> Color:
	if h >= 50.0:
		return Color(0.95, 0.85, 0.2).lerp(Color(0.25, 0.85, 0.3), (h - 50.0) / 50.0)
	return Color(0.9, 0.15, 0.15).lerp(Color(0.95, 0.85, 0.2), h / 50.0)


# ================================================================ test ship
func build_demo_ship() -> void:
	# Test ships. Default: a comfortable 40-bed ship. --blocks=N changes the
	# cabin blocks per side (11 = an overcrowded 88 beds). --starter builds
	# what a new player can afford and pays for it properly.
	var args := OS.get_cmdline_user_args()
	var starter: bool = args.has("--starter")
	var blocks := 5
	var stewards := 3 if starter else 6
	var cleaners := 1 if starter else 2
	var engineers := 0
	var officers := 0
	var extras: PackedStringArray = PackedStringArray()      # --extras=desk,casino,boutique
	var nodesk: bool = args.has("--nodesk")
	for a in args:
		if a.begins_with("--stewards="):
			stewards = int(a.get_slice("=", 1))
		elif a.begins_with("--cleaners="):
			cleaners = int(a.get_slice("=", 1))
		elif a.begins_with("--engineers="):
			engineers = int(a.get_slice("=", 1))
		elif a.begins_with("--officers="):
			officers = int(a.get_slice("=", 1))
		elif a.begins_with("--blocks="):
			blocks = int(a.get_slice("=", 1))
		elif a == "--refit=max":
			refit.max_all()
		elif a.begins_with("--price="):
			for cat in Prices.CATS:
				if cat != "fare":
					prices.set_level(cat, int(a.get_slice("=", 1)))
		elif a.begins_with("--fare="):
			prices.set_level("fare", int(a.get_slice("=", 1)))
		elif a.begins_with("--extras="):
			extras = a.get_slice("=", 1).split(",")
		elif a == "--noshows":
			no_shows = true
		elif a == "--plainpax":
			plain_pax = true
		elif a == "--nogong":
			gong_on = false
		elif a == "--noevents":
			no_events = true
		elif a == "--stops=none":
			stops = []
		elif a.begins_with("--stops="):
			stops = []
			for s in a.get_slice("=", 1).split(","):
				if Ports.get_port(s).is_empty():
					print("Unknown port in --stops: ", s)
					continue
				stops.append(s)
				if not unlocked.has(s):
					unlocked.append(s)
	var plan: Array = []
	if starter:
		plan = [
			["checkin", Vector2i(3, 7), 1], ["buffet", Vector2i(10, 8), 0], ["toilet", Vector2i(17, 5), 0],
			["bar", Vector2i(22, 8), 1], ["mess", Vector2i(22, 3), 0],
		]
		var sc := 4
		for a in args:
			if a.begins_with("--cabins="):
				sc = int(a.get_slice("=", 1))
		for i in sc:
			plan.append(["cabins", Vector2i(2 + i * 3, 0), 0])
	else:
		plan = [
			["checkin", Vector2i(3, 7), 1], ["checkin", Vector2i(3, 11), 1],
			["buffet", Vector2i(10, 8), 0], ["toilet", Vector2i(17, 5), 0], ["toilet", Vector2i(17, 13), 2],
			["bar", Vector2i(22, 8), 1], ["theatre", Vector2i(27, 3), 0],
			["shop", Vector2i(22, 13), 2], ["pool", Vector2i(27, 12), 2],
		]
		if not args.has("--nomess"):
			plan.append(["mess", Vector2i(22, 3), 0])
		for i in blocks:
			plan.append(["cabins", Vector2i(2 + i * 3, 0), 0])
			plan.append(["cabins", Vector2i(2 + i * 3, 18), 2])
	# Test ships get the full hull and enough lifeboats, so layouts and old balance runs still hold.
	refit.set_level("hull", refit.max_level("hull"))
	while total_beds_planned(plan) > int(refit.value("pax_limit")) and not refit.is_maxed("lifeboats"):
		refit.set_level("lifeboats", refit.level("lifeboats") + 1)
	if args.has("--fewboats"):
		refit.set_level("lifeboats", 0)     # the ship a new player has: beds outrun the seats
	apply_refit()
	if (not starter and not nodesk) or extras.has("desk"):
		plan.append(["desk", Vector2i(13, 4), 0])
	if extras.has("casino"):
		plan.append(["casino", Vector2i(6, 13), 2])
	if extras.has("boutique"):
		plan.append(["boutique", Vector2i(32, 8), 1])
	if args.has("--sickbay"):      # a Sick Bay by the cabins, and one more steward to be the nurse
		plan.append(["sickbay", Vector2i(6, 4), 0])
		stewards += 1
	if args.has("--upper"):
		upper_deck = true
		rebuild_nav()
		var nstairs := 2
		for a in args:
			if a.begins_with("--stairs="):
				nstairs = int(a.get_slice("=", 1))
		var spots := [Vector2i(8, 6), Vector2i(20, 12), Vector2i(14, 12), Vector2i(26, 6)]
		var nlifts := 0
		for a in args:
			if a.begins_with("--lifts="):
				nlifts = int(a.get_slice("=", 1))
		for i in mini(nstairs + nlifts, spots.size()):
			stairs[spots[i]] = spots[i] + Vector2i(0, DECK_OFF)
			stairs[spots[i] + Vector2i(0, DECK_OFF)] = spots[i]
			if i >= nstairs:
				lifts[spots[i]] = new_lift()
		# The bottom row of cabins moves upstairs, with a bar and toilets for company.
		for item in plan:
			if item[0] == "cabins" and item[1].y == 18:
				item[1] = Vector2i(item[1].x, DECK_OFF)
				item[2] = 0
		plan.append(["bar", Vector2i(10, DECK_OFF + 12), 2])
		plan.append(["toilet", Vector2i(16, DECK_OFF + 12), 2])
		if args.has("--upperextra"):
			# A second helping of cabins upstairs, to see what the stairs can take.
			for i in blocks:
				plan.append(["cabins", Vector2i(2 + i * 3, DECK_OFF + 18), 2])
			while total_beds_planned(plan) > int(refit.value("pax_limit")) and not refit.is_maxed("lifeboats"):
				refit.set_level("lifeboats", refit.level("lifeboats") + 1)
		rebuild_nav()
	for item in plan:
		if place_room(item[0], item[1], item[2], not starter) == null:
			print("DEMO: could not place ", item)
	if not starter:
		# A corridor spine down the middle, and walls fencing in the check-in queues.
		money += 5000.0
		tool = "carpet"
		for x in range(2, 34):
			paint(Vector2i(x, 9))
			paint(Vector2i(x, 10))
		tool = "wall"
		for x in range(1, 3):
			paint(Vector2i(x, 6))
			paint(Vector2i(x, 13))
		tool = ""
	for i in stewards:
		hire("steward")
	for i in cleaners:
		hire("cleaner")
	for i in engineers:
		hire("engineer")
	for i in officers:
		hire("officer")
	for a in args:
		if a.begins_with("--worn="):      # every room that wears starts this worn: --worn=95 for breakdowns on day one
			for r in rooms:
				if Engineering.wears(r.type):
					r.wear = clampf(float(a.get_slice("=", 1)), 0.0, Engineering.BROKEN - 1.0)
	if autotest:
		print("SHIP: %d beds, %d stewards, %d cleaners, money $%d" % [total_beds(), stewards, cleaners, int(money)])
		if wear_on or engineers > 0:
			print("SHIP: wear %s, %d engineers" % ["on" if wear_on else "off", engineers])
		if sick_on or count_rooms("sickbay") > 0:
			print("SHIP: lurgy %s, %d Sick Bay" % ["on" if sick_on else "off", count_rooms("sickbay")])
		if rowdy_on or officers > 0:
			print("SHIP: rowdiness %s, %d %s" % ["on" if rowdy_on else "off", officers, "Master-at-Arms" if officers == 1 else "Masters-at-Arms"])
		if not starter:
			input_self_test()


func fake_click(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	_unhandled_input(ev)


func fake_drag(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = pos
	_unhandled_input(ev)


func input_self_test() -> void:
	# Drives the same handlers the mouse does, to check building by hand works.
	var ok := true
	var before: int = rooms.size()
	var walls_before: int = walls.size()
	tool = "toilet"
	fake_click(centre(Vector2i(12, 14)))
	ok = ok and rooms.size() == before + 1 and grid_room.has(Vector2i(13, 15))
	fake_click(centre(Vector2i(12, 14)))           # same spot again must be refused
	ok = ok and rooms.size() == before + 1
	tool = "wall"
	fake_click(centre(Vector2i(20, 15)))
	fake_drag(centre(Vector2i(21, 15)))
	fake_drag(centre(Vector2i(22, 15)))
	ok = ok and walls.has(Vector2i(20, 15)) and walls.has(Vector2i(22, 15)) and not walkable(Vector2i(21, 15))
	ok = ok and find_path(Vector2i(21, 14), Vector2i(21, 16)).size() > 3   # must walk round
	tool = "bulldoze"
	fake_click(centre(Vector2i(20, 15)))
	fake_drag(centre(Vector2i(21, 15)))
	fake_drag(centre(Vector2i(22, 15)))
	ok = ok and walls.size() == walls_before
	fake_click(centre(Vector2i(12, 14)))
	ok = ok and rooms.size() == before
	tool = ""
	selected = null
	# Planner round trip: open, buy a port, set a route, close.
	var keep_stops: Array = stops.duplicate()
	var keep_unlocked: Array = unlocked.duplicate()
	unlocked = Ports.free_ports()
	var keep_money: float = money
	open_planner()
	ok = ok and planner.visible
	money = 3000.0
	_on_unlock("lilo_lagoon", 2500.0)
	ok = ok and unlocked.has("lilo_lagoon") and is_equal_approx(money, 500.0)
	_on_unlock("columnopolis", 9000.0)
	ok = ok and not unlocked.has("columnopolis")
	_on_itinerary(["flipflop_cay"])
	ok = ok and not planner.visible and stops == ["flipflop_cay"] and Ports.plan_days(stops).size() == 3
	stops = keep_stops
	unlocked = keep_unlocked
	money = keep_money
	print("INPUT SELF-TEST: ", "PASS" if ok else "FAIL")


# ================================================================ voyages and ports
func quote_ticket() -> float:
	# Fare for the planned itinerary: reputation sets the daily rate, the
	# itinerary's appeal scales it, and longer cruises cost more.
	var days: int = Ports.plan_days(stops).size()
	# Longer cruises cost more, but not in proportion: nobody pays triple for week three.
	return (TICKET_BASE + TICKET_PER_REP * reputation) * Ports.suggested_ticket_multiplier(stops) * pow(days / 3.0, 0.5) * prices.fare_mult() * (1.0 + refit.value("demand_bonus"))


func open_planner() -> void:
	if phase != PH_PORT:
		announce_text("The route is set. Plan the next one when we are back in port.")
		return
	tool = ""
	planner.fee_mult = float(refit.value("port_fee_mult"))
	planner.open(money, unlocked, total_beds(), reputation, stops)


func _on_itinerary(new_stops: Array) -> void:
	stops = new_stops.duplicate()
	planner.close()
	var days: int = Ports.plan_days(stops).size()
	announce_text("Itinerary set: %d days, tickets about $%d." % [days, int(quote_ticket())])


func _on_unlock(port_id: String, cost: float) -> void:
	if money >= cost and not unlocked.has(port_id):
		money -= cost
		unlocked.append(port_id)
		career_check()
	planner.set_unlocked(unlocked, money)


func start_day(first: bool = false) -> void:
	port_today = {}
	var d: Dictionary = schedule[day - 1]
	if d["type"] != "port":
		announce("sail" if first else "day")
		# Port tomorrow: people start thinking about excursions today.
		var tomorrow: Dictionary = tour_target()
		if not tomorrow.is_empty():
			for p in pax:
				if p.state != ST_GONE:
					roll_tour(p, tomorrow)
			if count_rooms("desk") > 0:
				announce_text("%s tomorrow. Excursions are on sale at the Tour Desk." % str(Ports.get_port(str(tomorrow["port"]))["name"]))
		return
	port_today = Ports.get_port(d["port"])
	var fee: float = float(port_today["fee"]) * refit.value("port_fee_mult")
	money -= fee
	v_fees += fee
	announce_text("Arrived in %s. Berth fee $%d. Gangway open." % [port_today["name"], int(fee)])
	if autotest:
		auto_provision()      # the test purser restocks at every port
	for p in pax:
		if p.state != ST_GONE and p.checked_in:
			plan_shore_leave(p)


func plan_shore_leave(p) -> void:
	# A fifth stay aboard, a quarter wander ashore for free, the rest want an excursion.
	# Excursions are sold at the Tour Desk. With no desk aboard, a rep on the quay
	# catches a few of the keen ones; the rest just wander.
	p.shore_plan = {}
	roll_tour(p, {"day": day, "port": str(port_today["id"])})
	if not bool(p.tour["ashore"]):
		return
	var has_desk: bool = count_rooms("desk") > 0
	if bool(p.tour["want"]) and not has_desk:
		if randf() < Excursions.QUAY_UPTAKE:
			book_excursion(p)
		p.tour["want"] = false
	make_shore_plan(p)
	# Anyone still hoping to book gets the morning to reach the desk.
	p.shore_go_t = randf_range(12.0, 22.0) if bool(p.tour["want"]) else randf_range(2.0, 14.0)


func go_ashore(p) -> void:
	if port_today.is_empty() or p.shore_plan.is_empty():
		p.state = ST_IDLE      # the gangway is up; no swimming
		return
	var plan: Dictionary = p.shore_plan
	p.state = ST_ASHORE
	var length: float = plan["length"]
	if plan["late"]:
		length += DAY_LEN * 0.15
	p.ashore_until = minf(day_t + length, DAY_LEN * 0.97)
	p.tour["booked"] = {}      # ticket used
	if bool(p.tour.get("want", false)):
		# Wanted a trip, never got to the front of the desk.
		p.tour["want"] = false
		exc.record_turned_away(str(port_today["id"]))
		complain(p, "Couldn't book an excursion", 3.0)


func come_back(p) -> void:
	var plan: Dictionary = p.shore_plan
	p.pos = centre(GANGWAY) + p.offset
	p.state = ST_IDLE
	p.timer = randf_range(0.0, 1.0)
	p.path = []
	if not plan.is_empty():
		if plan["late"]:
			exc.record_late(str(port_today.get("id", "")), str(plan["name"]))
			complain(p, "The coach broke down", 6.0)
		else:
			p.happy = minf(100.0, p.happy + float(plan["joy"]))
	# Back from a day out: peckish and looking for the loo.
	p.needs["food"] = minf(float(p.needs["food"]), 55.0)
	p.needs["loo"] = minf(float(p.needs["loo"]), 50.0)
	p.shore_plan = {}


# ================================================================ provisions
func expected_pax() -> int:
	if phase == PH_PORT:
		return bookings()
	return v_n


func provision_port() -> String:
	return str(port_today["id"]) if not port_today.is_empty() else Ports.HOME


func open_provisions() -> void:
	if not (phase == PH_PORT or (phase == PH_SEA and not port_today.is_empty())):
		announce_text("You can only load stores in port. The sea is famously short of shops.")
		return
	tool = ""
	var days_left: int = Ports.plan_days(stops).size() if phase == PH_PORT else schedule.size() - day + 1
	tune_recommendation(false)
	prov_speed = speed
	if phase != PH_PORT:
		set_speed(0)      # the ship waits while you haggle
	prov_panel.open(prov, money, provision_port(), expected_pax(), days_left)


func close_provisions() -> void:
	prov_panel.close()
	if phase != PH_PORT:
		set_speed(prov_speed)      # exactly as you left it, paused included


func _on_purchase(line: String, tier: String, units: int) -> void:
	var cost: float = prov.quote(line, tier, units, provision_port())
	if cost > 0.0 and cost <= money:
		money -= prov.buy(line, tier, units, provision_port())
		v_prov += cost
	prov_panel.refresh(prov, money)


func auto_provision() -> void:
	# Test ships buy the recommended load so the shelves are not bare.
	var at_home: bool = phase == PH_PORT
	var days: int = Ports.plan_days(stops).size() if at_home else schedule.size() - day + 1
	var where: String = provision_port()
	var plan: Dictionary = prov.autofill_plan(expected_pax(), days, "decent", where, money)
	for line in ["food", "drink", "gifts"]:
		var n: int = plan[line]
		if n > 0:
			var cost: float = prov.buy(line, "decent" if line == "food" else "", n, where)
			money -= cost
			v_prov += cost


func tune_recommendation(learn: bool) -> void:
	# Keeps the shopping list honest. Before the first cruise it guesses from the
	# rooms aboard; afterwards it uses what passengers actually tried to buy.
	if learn and v_n > 0 and not schedule.is_empty():
		for line in Provisions.LINES:
			var tried: float = float(prov.stats["served"][line]) + float(prov.stats["missed"][line])
			if tried <= 0.0:
				continue      # no such room this cruise: nothing learned
			var base: float = float(Provisions.LINE_INFO[line]["rate"]) * v_n * schedule.size()
			learned_rate[line] = clampf(tried / maxf(1.0, base), 0.4, 4.0)
	var other_fun: bool = count_rooms("theatre") + count_rooms("pool") > 0
	var room_of := {"food": "buffet", "drink": "bar", "gifts": "shop"}
	for line in Provisions.LINES:
		var guess: float = 1.0
		if line == "drink":
			guess = 1.2 if other_fun else 2.2
		var rate: float = float(learned_rate.get(line, guess))
		if count_rooms(room_of[line]) == 0:
			rate = 0.0      # no point stocking a room you have not built
		Provisions.rate_scale[line] = rate


# ================================================================ events
func event_region() -> String:
	# Today's port if we are in one, else the next port on the route, else home waters.
	for i in range(day - 1, schedule.size()):
		var d: Dictionary = schedule[i]
		if d["type"] == "port":
			return str(Ports.get_port(d["port"])["region"])
	return str(Ports.get_port(Ports.HOME)["region"])


func build_event_ctx() -> Dictionary:
	var dirt := 0.0
	var types := {}
	for r in rooms:
		dirt += r.dirt
		types[r.type] = true
	var aboard := 0
	var hs := 0.0
	for p in pax:
		if p.state != ST_GONE:
			aboard += 1
			hs += p.happy
	return {
		"day_type": "sea" if port_today.is_empty() else "port", "region": event_region(),
		"day": day, "total_days": schedule.size(),
		"avg_dirt": dirt / maxf(1.0, rooms.size()), "avg_happy": hs / maxf(1.0, aboard),
		"pax": aboard, "reputation": reputation, "money": money,
		"fired": events_fired.duplicate(), "rooms": types.keys(),
	}


func check_event() -> void:
	if no_events:
		return
	event_ctx = build_event_ctx()
	var ev: Dictionary = Events.pick_event(event_ctx, randf(), randf())
	if ev.is_empty():
		return
	var id: String = ev["id"]
	events_fired.append(id)
	announce_text(str(ev["tannoy"]))
	if autotest or shot_mode and shot_kind != "event":
		# Nobody is at the wheel: take the first choice we can afford.
		var choice := 0
		for i in ev["choices"].size():
			if Events.can_afford(id, i, money, event_ctx):
				choice = i
				break
		var res: Dictionary = Events.resolve(id, choice, event_ctx, randf())
		for e in res["effects"]:
			apply_effect(e)
		if autotest:
			print("   EVENT day %d: %s -> choice %d" % [day, ev["name"], choice])
		return
	event_popup.show_event(ev, event_ctx)


func _on_event_choice(event_id: String, choice_index: int) -> void:
	var res: Dictionary = Events.resolve(event_id, choice_index, event_ctx, randf())
	for e in res["effects"]:
		apply_effect(e)
	event_popup.show_result(str(res["result_text"]))


func _on_event_dismissed() -> void:
	pass      # the sim resumes by itself once the popup is hidden


func apply_effect(e: Dictionary) -> void:
	# The closed vocabulary of effects documented at the top of events.gd.
	var kind: String = e["type"]
	if kind == "money":
		var amount: float = e["amount"]
		money += amount
		v_events += amount
	elif kind == "happy":
		for p in pax:
			if p.state != ST_GONE:
				p.happy = clampf(p.happy + float(e["amount"]), 0.0, 100.0)
	elif kind == "need_cap":
		for p in pax:
			if p.state != ST_GONE:
				p.needs[e["need"]] = minf(float(p.needs[e["need"]]), float(e["value"]))
	elif kind == "need_add":
		for p in pax:
			if p.state != ST_GONE:
				p.needs[e["need"]] = clampf(float(p.needs[e["need"]]) + float(e["amount"]), 0.0, 100.0)
	elif kind == "close_room":
		closed_until[e["room"]] = maxf(float(closed_until.get(e["room"], 0.0)), float(e["seconds"]))
	elif kind == "dirt":
		for r in rooms:
			r.dirt = clampf(r.dirt + float(e["amount"]), 0.0, 100.0)
	elif kind == "reputation":
		reputation = clampf(reputation + float(e["amount"]), 0.0, 100.0)
		v_rep += float(e["amount"])
	elif kind == "crew_energy":
		for c in crew:
			c.energy = clampf(c.energy + float(e["amount"]), 0.0, 100.0)
	elif kind == "delay":
		day_extra += float(e["seconds"])
	elif kind == "ill":
		var aboard: Array = []
		for p in pax:
			if p.state != ST_GONE and p.state != ST_ASHORE:
				aboard.append(p)
		aboard.shuffle()
		var n: int = int(ceil(float(e["fraction"]) * aboard.size()))
		for i in mini(n, aboard.size()):
			var sick = aboard[i]
			sick.happy = maxf(0.0, sick.happy - Events.ILL_HAPPY)
			sick.needs["loo"] = minf(float(sick.needs["loo"]), Events.ILL_LOO)
			sick.needs["rest"] = minf(float(sick.needs["rest"]), Events.ILL_REST)
			sick.needs["food"] = 100.0
			sick.thought = "Feeling green"
			sick.thought_t = 4.0
			if sick_on:
				fall_ill(sick)      # and it lasts
	elif kind == "tannoy":
		announce_text(str(e["text"]))


# ================================================================ passenger types
func mix_ctx() -> Dictionary:
	var counts := {}
	for r in rooms:
		counts[r.type] = int(counts.get(r.type, 0)) + 1
	return PaxTypes.make_ctx(stops, prices.fare_mult(), reputation, counts)


func forecast_mix(n: int) -> Array:
	if plain_pax:
		var plain: Array = []
		plain.resize(n)
		plain.fill(PaxTypes.default_type())
		return plain
	var rng := RandomNumberGenerator.new()
	if seeded:
		rng.seed = randi()      # --seed: the mix follows the seeded global stream
	else:
		rng.randomize()
	return PaxTypes.roll_mix(PaxTypes.mix_weights(mix_ctx()), n, rng)


# ================================================================ entertainment
func taste_of(p) -> String:
	return str(TASTE_OF.get(p.type, ""))


func taste_mix() -> Dictionary:
	# Who is expected aboard, as shares of each entertainment taste.
	var w: Dictionary = PaxTypes.mix_weights(mix_ctx())
	var out := {}
	for tid in w:
		if TASTE_OF.has(tid):
			out[TASTE_OF[tid]] = float(w[tid])
	return out


func open_shows() -> void:
	if phase != PH_PORT:
		announce_text("The programme is printed. Book the acts while in port.")
		return
	if count_rooms("theatre") == 0:
		announce_text("Acts need a stage. Build a Theatre first.")
		return
	tool = ""
	ent_panel.open(ent, money, reputation, signed_acts, Ports.plan_days(stops), taste_mix())


func _on_sign(act_id: String, cost: float) -> void:
	if cost <= money and not signed_acts.has(act_id):
		money -= cost
		signed_acts.append(act_id)
	ent_panel.refresh(ent, money, signed_acts)


func theatre_open() -> bool:
	for r in rooms:
		if r.type == "theatre" and not r.dead and room_open(r):
			return true
	return false


func show_begun() -> bool:
	var slot: int = Entertainment.slot_at(day_t / DAY_LEN)
	return slot >= 0 and ent.shows.has(day * 10 + slot)


func show_visit(p) -> Dictionary:
	# The act only counts once it has actually gone on; otherwise it is the house band.
	return ent.visit(day, day_t / DAY_LEN if show_begun() else -1.0, taste_of(p))


func bookings_line() -> String:
	# Who is booking, biggest crowd first, and the main reason why.
	var w: Dictionary = PaxTypes.mix_weights(mix_ctx())
	var ids: Array = w.keys()
	ids.sort_custom(func(a, b): return float(w[a]) > float(w[b]))
	var t := "Bookings: "
	for i in mini(2, ids.size()):
		t += "%s %d%%  " % [PaxTypes.get_type(ids[i])["short"], int(round(float(w[ids[i]]) * 100.0))]
	var why: Array = PaxTypes.mix_reasons(mix_ctx())
	if not why.is_empty():
		t += "|  " + str(why[0])
	return t


func service_load(n: int, short_staffed: bool = true) -> Dictionary:
	# How stretched each service would be with n passengers aboard: what they use up each
	# second against what the rooms can hand back. 1.0 means the rooms only just keep up.
	var staffed := 0
	for r in rooms:
		if STAFFED.has(r.type):
			staffed += 1
	var manned: float = 1.0 if staffed == 0 else clampf(float(count_crew("steward")) / staffed, 0.0, 1.0)
	var out := {"manned": manned}
	var menders: int = count_crew("engineer")
	for need in ["food", "loo", "fun"]:
		var supply := 0.0
		for r in rooms:
			var d: Dictionary = DEFS[r.type]
			if str(d["need"]) == need and float(d["time"]) > 0.0:
				supply += float(d["cap"]) * float(d["gain"]) / float(d["time"]) * (manned if short_staffed and STAFFED.has(r.type) else 1.0) * (Engineering.lasting(r, menders) if wear_on else 1.0)
		out[need] = 9.0 if supply <= 0.0 else minf(9.0, n * float(DECAY[need]) / supply)
	return out


func fury_guess(n: int) -> Dictionary:
	# What share of n passengers will go home furious and claim half their fare back.
	# Fitted to some 250 test cruises: it climbs with how hard the busiest service is worked
	# (fun counts for less: bored people sulk, hungry people riot), and again for every
	# room that has no steward to open it.
	if n <= 0:
		return {"share": 0.0, "why": ""}
	var load: Dictionary = service_load(n, false)
	var worst := "food"
	var top := 0.0
	for need in ["food", "loo", "fun"]:
		var v: float = float(load[need]) * (0.6 if need == "fun" else 1.0)
		if v > top:
			top = v
			worst = need
	var crowd: float = clampf(top - 0.30, 0.03, 0.85)
	var closed: float = 0.8 * pow(1.0 - float(load["manned"]), 1.5)
	var why := ""
	if closed > 0.04 and closed >= crowd - 0.03:
		why = "Rooms without a steward stay shut"
	elif crowd > 0.08:
		why = {"food": "The buffets will be stretched", "loo": "The toilets will be stretched", "fun": "There is too little to do"}[worst]
		if wear_on and count_crew("engineer") == 0 and Engineering.count_shaky(rooms) > 0:
			why = "Rooms on their last legs will not see out the cruise"
	return {"share": clampf(crowd + closed, 0.0, 0.9), "why": why}


func event_allowance(n: int) -> float:
	# Money to set aside for whatever the sea throws at us: how many events a cruise this
	# long usually has, times the price of buying our way out of one.
	if no_events or n <= 0:
		return 0.0
	var plan: Array = Ports.plan_days(stops)
	var types := {}
	for r in rooms:
		types[r.type] = true
	var region := str(Ports.get_port(Ports.HOME)["region"])
	var port_days := 0
	for d in plan:
		if d["type"] == "port":
			if port_days == 0:
				region = str(Ports.get_port(d["port"])["region"])
			port_days += 1
	var ctx := {"day_type": "sea", "region": region, "day": 1, "total_days": plan.size(), "avg_dirt": 20.0, "avg_happy": 60.0,
		"pax": n, "reputation": reputation, "money": money, "fired": [], "rooms": types.keys()}
	var at_sea: float = Events.typical_cost(ctx)
	ctx["day_type"] = "port"
	var in_port: float = Events.typical_cost(ctx)
	var port_share: float = float(port_days) / maxf(1.0, plan.size())
	return Events.expected_count(plan.size()) * (at_sea * (1.0 - port_share) + in_port * port_share)


func forecast() -> Dictionary:
	# A rough guess at the coming cruise, so nobody sails into a loss by surprise.
	var days: int = Ports.plan_days(stops).size()
	var n: int = expected_pax()
	var wages: float = wage_bill()
	var upkeep: float = 100.0 + fuel_per_bed() * total_beds()
	for r in rooms:
		upkeep += float(DEFS[r.type]["upkeep"])
	var income: float = n * quote_ticket() + n * days * 28.0      # fares plus typical onboard spend
	var fury: Dictionary = fury_guess(n)
	var refunds: float = float(fury["share"]) * n * quote_ticket() * 0.5
	var surprises: float = event_allowance(n)
	# The two newer ways to lose money, and only the cases simple enough to call: rooms about to
	# give with no engineer aboard (the shipyard's bill), and a ship with no cleaner at all (the lurgy's refunds).
	var yard: float = Engineering.yard_guess(rooms, count_crew("engineer")) if wear_on else 0.0
	var lurgy: float = Sickbay.refund_guess(n, quote_ticket(), days, count_crew("cleaner"), count_rooms("sickbay") > 0) if sick_on else 0.0
	# Wages run through boarding and going ashore as well (about 0.9 of a day); running costs are billed once a day.
	var costs: float = wages * (days + 0.9) + upkeep * days + Ports.itinerary_fees(stops) * refit.value("port_fee_mult") + n * days * 9.0
	# Beds needed to cover the costs that do not depend on passengers.
	var per_bed: float = fill() * (quote_ticket() + days * 19.0) - fuel_per_bed() * days
	var fixed: float = costs - n * days * 9.0 - fuel_per_bed() * total_beds() * days
	# income and costs are the running figures; refunds and events are the two things that used
	# to turn a forecast profit into a loss, so the net now sets money aside for both.
	return {"pax": n, "income": income, "costs": costs, "plain_net": income - costs,
		"refunds": refunds, "events": surprises, "furious": float(fury["share"]) * n, "why": str(fury["why"]),
		"yard": yard, "lurgy": lurgy,
		"net": income - costs - refunds - surprises - yard - lurgy,
		"beds_needed": int(ceil(fixed / maxf(1.0, per_bed)))}


func forecast_net() -> int:
	# Money in and money out are rounded first, then subtracted, so the figures shown add up.
	var fc: Dictionary = forecast()
	return roundi(float(fc["income"])) - roundi(float(fc["costs"])) - roundi(float(fc["refunds"])) - roundi(float(fc["events"])) - roundi(float(fc["yard"])) - roundi(float(fc["lurgy"]))


func forecast_line(rounded: bool = true) -> String:
	# The test log keeps the old whole-dollar figures (rounded = false) so runs can be compared with earlier ones.
	if total_beds() == 0:
		return "Build a Check-in, some Cabin Blocks and hire a steward. Dry Dock has a longer hull and more lifeboats."
	var fc: Dictionary = forecast()
	var t := "Forecast: %d passengers, about $%d in, $%d out" % [int(fc["pax"]), roundi(float(fc["income"])) if rounded else int(fc["income"]), roundi(float(fc["costs"])) if rounded else int(fc["costs"])]
	var extra: int = roundi(float(fc["refunds"])) + roundi(float(fc["events"])) + roundi(float(fc["yard"])) + roundi(float(fc["lurgy"]))
	if rounded and extra > 0:
		t += ", $%d set aside" % extra
	if float(fc["plain_net"]) < 0.0:
		if int(fc["beds_needed"]) > pax_limit():
			t += " = LOSS. More beds will not fix it: check wages, fares and route."
		else:
			t += " = LOSS. Needs ~%d beds to break even." % int(fc["beds_needed"])
	elif rounded and forecast_net() < 0:
		t += " = LOSS once refunds and surprises are counted."
	else:
		t += " = +$%d." % (forecast_net() if rounded else int(fc["plain_net"]))
	if total_beds() > pax_limit():
		t += " Lifeboats seat only %d: more in Dry Dock." % pax_limit()
	return t


# ================================================================ ship development
func fuel_per_bed() -> float:
	return FUEL_PER_BED * refit.value("fuel_mult")


func fill() -> float:
	# Share of beds that sell: reputation, nudged by the fare level and the paint job.
	return clampf(demand * prices.demand_mult() * (1.0 + refit.value("demand_bonus")), 0.1, 1.0)


func pax_limit() -> int:
	return int(refit.value("pax_limit"))


func boats_short() -> int:
	# Beds that can never sell because nobody has a lifeboat seat to go with them.
	return maxi(0, total_beds() - pax_limit())


func boats_tip() -> String:
	if boats_short() == 0:
		return ""
	if refit.is_maxed("lifeboats"):
		return "%d beds, but lifeboat seats for only %d, and there are no bigger lifeboats to buy." % [total_beds(), pax_limit()]
	return "%d beds, but lifeboat seats for only %d. Buy Lifeboats in Dry Dock ($%d) to carry more." % [total_beds(), pax_limit(), int(refit.next_cost("lifeboats"))]


func bookings() -> int:
	# The law wants a lifeboat seat for everyone, however many beds you have built.
	return maxi(1, mini(int(round(total_beds() * fill())), pax_limit()))


func apply_refit() -> void:
	hull_w = clampi(int(refit.value("hull_cols")), 20, GW)
	prov.capacity = Provisions.DEFAULT_CAPACITY + int(refit.value("hold_bonus"))
	rebuild_nav()
	for r in rooms:
		compute_spots(r)


func open_refit() -> void:
	if phase != PH_PORT:
		announce_text("The dry dock is, by definition, not at sea. Wait until we are back in port.")
		return
	tool = ""
	refit_panel.open(refit, money)


func _on_refit_buy(id: String) -> void:
	if phase != PH_PORT or not refit.can_buy(id, money):
		return
	money -= refit.buy(id)
	apply_refit()
	refit_panel.refresh(money)
	career_check()
	announce_text("Refit complete: %s. The shipyard sends its regards and its invoice." % str(refit.get_upgrade(id)["name"]))


func open_prices() -> void:
	tool = ""
	var info := {}
	for cat in Prices.CATS:
		info[cat] = {"base": 0.0, "have": cat == "fare", "last_sales": prices.sales(cat), "last_balks": prices.balks_count(cat)}
	info["fare"]["base"] = roundf(quote_ticket() / maxf(0.01, prices.fare_mult()))
	info["fare"]["last_sales"] = v_tickets
	for t in ["buffet", "bar", "shop", "pool", "theatre", "casino", "boutique"]:
		var cat: String = prices.cat_for_room(t)
		if cat == "":
			continue
		if count_rooms(t) > 0:
			info[cat]["have"] = true
		if float(info[cat]["base"]) <= 0.0:
			info[cat]["base"] = CASINO_STAKE if t == "casino" else float(DEFS[t]["price"])
	prices_panel.open(prices, info)


func open_tours() -> void:
	if phase != PH_PORT:
		announce_text("The excursion brochure is printed. Change it when we are back in port.")
		return
	tool = ""
	var share := 0.0
	var mix: Array = forecast_mix(expected_pax())
	for ty in mix:
		var ch: Dictionary = PaxTypes.shore_chances(str(ty))
		share += float(ch["ashore"]) * float(ch["paid"]) * 0.85
	exc_panel.taker_share = share / maxf(1.0, mix.size())
	exc_panel.open(exc, stops, expected_pax(), count_rooms("desk") > 0)


# ================================================================ excursions
func tour_target() -> Dictionary:
	# The port the Tour Desk is selling right now: today's, or else tomorrow's.
	if phase != PH_SEA or schedule.is_empty():
		return {}
	for d in [day, day + 1]:
		if d >= 1 and d <= schedule.size() and schedule[d - 1]["type"] == "port":
			return {"day": d, "port": str(schedule[d - 1]["port"])}
	return {}


func roll_tour(p, target: Dictionary) -> void:
	# Decide once per port whether this passenger goes ashore, and whether they want a paid trip.
	if int(p.tour.get("day", -1)) == int(target["day"]):
		return
	var ch: Dictionary = PaxTypes.shore_chances(p.type)
	var ashore: bool = randf() < float(ch["ashore"])
	p.tour = {"day": int(target["day"]), "ashore": ashore, "want": ashore and randf() < float(ch["paid"]), "booked": {}}
	if int(target["day"]) > day:
		p.cooldown["tour"] = randf_range(0.0, DAY_LEN * 0.6)      # they do not all think of it at once


func book_excursion(p) -> bool:
	# Pick the best trip with a seat left, take the money, and write it on their ticket.
	var target: Dictionary = tour_target()
	if target.is_empty() or int(p.tour.get("day", -1)) != int(target["day"]):
		return false
	var best = null
	var best_s := -1.0
	for ex in exc.offer(str(target["port"])):
		var key: String = "%d:%s" % [int(target["day"]), str(ex["name"])]
		if int(exc_sold.get(key, 0)) >= int(ex["capacity"]):
			continue
		var s: float = PaxTypes.excursion_score(p.type, ex, randf()) * float(ex["uptake"])
		if s > best_s:
			best_s = s
			best = ex
	p.tour["want"] = false
	if best == null:
		exc.record_turned_away(str(target["port"]))
		return false
	if randf() > 0.85 * float(best["uptake"]):
		p.tour["dear"] = true      # read the price, put the leaflet back
		return false
	var k: String = "%d:%s" % [int(target["day"]), str(best["name"])]
	exc_sold[k] = int(exc_sold.get(k, 0)) + 1
	if not exc_late.has(k):
		exc_late[k] = randf() < float(best["risk"])      # one roll per coach
	p.tour["booked"] = best
	var margin: float = float(best["price"]) - float(best["cost"])
	money += margin
	v_exc += margin
	exc.record_sale(str(target["port"]), str(best["name"]), float(best["price"]), float(best["cost"]))
	if not port_today.is_empty():
		make_shore_plan(p)
	return true


func make_shore_plan(p) -> void:
	# Turn what is on their ticket into today's plan: a paid trip, or a free wander.
	var plan := {"name": "", "late": false,
		"length": DAY_LEN * randf_range(0.25, 0.45), "joy": float(port_today["appeal"]) * 0.6}
	var b: Dictionary = p.tour.get("booked", {})
	if not b.is_empty():
		var k: String = "%d:%s" % [day, str(b["name"])]
		plan["name"] = str(b["name"])
		plan["late"] = bool(exc_late.get(k, false))
		plan["length"] = DAY_LEN * float(b["duration"]) * 0.75
		plan["joy"] = float(b["appeal"]) * 2.0 + float(b["joy_adj"])
	p.shore_plan = plan


func total_beds_planned(plan: Array) -> int:
	var n := 0
	for item in plan:
		if item[0] == "cabins":
			n += int(DEFS["cabins"]["cap"])
	return n


func cash(v: float) -> String:
	return ("-$%d" % int(-v)) if v < 0.0 else ("$%d" % int(v))


func tour_wanted() -> int:
	# Passengers who still mean to visit the Tour Desk.
	var n := 0
	for p in pax:
		if p.state != ST_GONE and bool(p.tour.get("want", false)):
			n += 1
	return n


func refund_trip(p) -> void:
	# Paid for a trip and never made the coach: hand the money back.
	var b: Dictionary = p.tour.get("booked", {})
	if b.is_empty():
		return
	var margin: float = float(b["price"]) - float(b["cost"])
	money -= margin
	v_exc -= margin
	p.tour["booked"] = {}


# ================================================================ career
func career_stats(at_end: bool) -> Dictionary:
	var counts := {}
	for t in BUILD_ORDER:
		if t != "sickbay":      # the goals were written for the twelve rooms that came first
			counts[t] = count_rooms(t)
	var walkouts: int = int(v_gone["walkouts"])
	var casino: float = float(v_gone["casino"])
	var shop: float = float(v_gone["shop"])
	for r in rooms:
		walkouts += int(r.giveups)
		if r.type == "casino":
			casino += float(r.income)
		elif r.type == "shop" or r.type == "boutique":
			shop += float(r.income)
	var tours := 0
	for k in exc_sold.keys():
		tours += int(exc_sold[k])
	var ports_seen: Array = []
	for d in schedule:
		if str(d["type"]) == "port" and not ports_seen.has(str(d["port"])):
			ports_seen.append(str(d["port"]))
	var levels := 0
	var maxed := 0
	for id in ["lifeboats", "hull", "engines", "hold", "livery", "quarters", "sanitation", "gangway", "stabilisers", "pilot"]:
		if refit.get_upgrade(id).is_empty():
			continue
		levels += int(refit.level(id))
		if refit.is_maxed(id):
			maxed += 1
	return {"voyage": voyage, "money": money, "profit": v_profit if at_end else 0.0, "rating": rating if at_end else -1.0,
		"reputation": reputation, "pax": v_n if at_end else 0, "furious": v_furious if at_end else 0,
		"queue_walkouts": walkouts if at_end else 0, "days": schedule.size() if at_end else 0,
		"ports_this_cruise": ports_seen if at_end else [], "unlocked_ports": unlocked.size(), "beds": total_beds(),
		"rooms": counts, "stewards": count_crew("steward"), "cleaners": count_crew("cleaner"), "engineers": count_crew("engineer"), "officers": count_crew("officer"),
		"refit_levels": levels, "refit_maxed": maxed, "tours_sold": tours if at_end else 0,
		"casino_income": casino if at_end else 0.0, "shop_income": shop if at_end else 0.0}


func pay_goals(done: Array) -> void:
	for g in done:
		money += float(g["reward"])


func career_check() -> void:
	# Building, hiring and refitting can tick off a goal on the spot.
	if career == null or lbl_tannoy == null or loading:
		return
	var done: Array = career.check(career_stats(false))
	if done.is_empty():
		return
	pay_goals(done)
	var g: Dictionary = done[0]
	var t := "Goal complete: %s. Head office sends %s." % [str(g["title"]), cash(float(g["reward"]))]
	if done.size() > 1:
		var sum := 0.0
		for dg in done:
			sum += float(dg["reward"])
		t = "%d goals complete, starting with %s. Head office sends %s." % [done.size(), str(g["title"]), cash(sum)]
	if career.took_rank_up():
		t += " You are now %s." % career.rank_name()
	announce_text(t)


func open_career() -> void:
	tool = ""
	career_panel.open(career, career_stats(phase == PH_REPORT))


# ================================================================ save and load
func save_data() -> Dictionary:
	var who: Array = []      # everyone aboard by name; the two counts beside it are for older versions of the game
	for c in crew:
		who.append({"name": c.name, "job": c.role, "quip": c.quip, "face": c.face, "pace": c.pace, "speed": c.speed,
			"trait": c.trait_id, "trips": c.trips, "wage": c.wage, "ask": c.ask, "waited": c.waited})
	var rs: Array = []
	for r in rooms:
		rs.append({"type": r.type, "cell": SaveGame.cell_to(r.rect.position), "door": r.door, "wear": r.wear})
	return {"money": money, "voyage": voyage, "demand": demand, "reputation": reputation,
		"ticket_price": ticket_price, "rating": rating, "unlocked": unlocked, "stops": stops, "rooms": rs,
		"walls": SaveGame.cells_to(walls.keys()), "carpets": SaveGame.cells_to(carpets.keys()),
		"stewards": count_crew("steward"), "cleaners": count_crew("cleaner"), "engineers": count_crew("engineer"), "officers": count_crew("officer"), "last_rowdy": last_rowdy,
		"crew": who, "applicants": applicants, "newcomer_serial": newcomer_serial,
		"upper_deck": upper_deck, "stairs": SaveGame.cells_to(stair_feet()), "lifts": SaveGame.cells_to(lifts.keys()),
		"signed_acts": signed_acts, "learned_rate": learned_rate, "v_prov": v_prov,
		"exc": exc.save_state(), "prices": prices.save_state(), "refit": refit.save_state(),
		"prov": prov.save_state(), "ent": ent.save_state(), "career": career.save_state()}


func stair_feet() -> Array:
	var out: Array = []
	for s in stairs:
		if deck_of(s) == 0 and not lifts.has(s):
			out.append(s)
	return out


func save_game(slot: int) -> bool:
	if phase != PH_PORT:
		announce_text("The purser only does the books in port. Save when the cruise is over.")
		return false
	var ok: bool = SaveGame.write(slot, save_data())
	if slot != 0:
		announce_text("Game saved in slot %d." % slot if ok else "The save failed. The purser blames the ink.")
	refresh_menu()
	return ok


func load_game(slot: int) -> bool:
	if phase != PH_PORT and not game_over:
		announce_text("Finish this cruise before loading another life.")
		return false
	var d: Dictionary = SaveGame.read(slot)
	if d.is_empty() or not (d.get("rooms") is Array):
		announce_text("There is nothing saved in that slot.")
		return false
	loading = true
	for panel in [planner, prov_panel, ent_panel, exc_panel, prices_panel, refit_panel, career_panel]:
		if panel != null:
			panel.visible = false
	var refund := 0.0
	rooms.clear()
	grid_room.clear()
	walls.clear()
	carpets.clear()
	stairs.clear()
	lifts.clear()
	lift_wait.clear()
	stair_next.clear()
	upper_deck = bool(d.get("upper_deck", false)) if d.get("upper_deck", false) is bool else false
	view_deck = 0
	deck_ask = false
	stairs_warned = false
	crew.clear()
	pax.clear()
	reset_lifts()
	schedule = []
	port_today = {}
	mix_all = []
	pax_mix = []
	complaints.clear()
	heat.clear()
	selected = null
	tool = ""
	exc = Excursions.new()
	prices = Prices.new()
	refit = Refit.new()
	prov = Provisions.new(Provisions.DEFAULT_CAPACITY)
	ent = Entertainment.new()
	career = Career.new()
	exc.load_state(save_dict(d, "exc"))
	prices.load_state(save_dict(d, "prices"))
	refit.load_state(save_dict(d, "refit"))
	apply_refit()      # sets the hold size, so before the hold is filled
	prov.load_state(save_dict(d, "prov"))
	ent.load_state(save_dict(d, "ent"))
	career.load_state(save_dict(d, "career"))
	unlocked = []
	for u in Ports.free_ports():
		unlocked.append(str(u))
	for u in save_arr(d, "unlocked"):
		if not Ports.get_port(str(u)).is_empty() and not unlocked.has(str(u)):
			unlocked.append(str(u))
	stops = []
	for s in save_arr(d, "stops"):
		if unlocked.has(str(s)):
			stops.append(str(s))
	signed_acts = []
	for a in save_arr(d, "signed_acts"):
		signed_acts.append(a)
	learned_rate = {}
	var lr: Dictionary = save_dict(d, "learned_rate")
	for k in lr.keys():
		learned_rate[str(k)] = float(lr[k])
	for item in save_arr(d, "rooms"):
		if not (item is Dictionary):
			continue
		var it: Dictionary = item
		var ty: String = str(it.get("type", ""))
		if not DEFS.has(ty):
			continue
		var placed = place_room(ty, SaveGame.cell_from(it.get("cell", [0, 0])), int(it.get("door", 0)), true)
		if placed == null:
			refund += float(DEFS[ty]["cost"])      # a room that no longer fits is refunded, not lost
		elif Engineering.wears(ty):
			placed.wear = clampf(save_num(it, "wear", 0.0), 0.0, Engineering.BROKEN)      # a save from before wear: good as new
	if upper_deck:
		for c in SaveGame.cells_from(save_arr(d, "stairs")):
			var top: Vector2i = c + Vector2i(0, DECK_OFF)
			if deck_of(c) == 0 and walkable(c) and walkable(top) and not reserved(c) and not reserved(top):
				stairs[c] = top
				stairs[top] = c
			elif is_deck(c) and not stairs.has(c):
				refund += STAIR_COST
		for c in SaveGame.cells_from(save_arr(d, "lifts")):
			var ltop: Vector2i = c + Vector2i(0, DECK_OFF)
			if deck_of(c) == 0 and walkable(c) and walkable(ltop) and not reserved(c) and not reserved(ltop):
				stairs[c] = ltop
				stairs[ltop] = c
				lifts[c] = new_lift()
			elif is_deck(c) and not stairs.has(c):
				refund += LIFT_COST
	for c in SaveGame.cells_from(save_arr(d, "walls")):
		if walkable(c) and not reserved(c):
			walls[c] = true
	for c in SaveGame.cells_from(save_arr(d, "carpets")):
		if walkable(c):
			carpets[c] = true
	rebuild_nav()
	for r in rooms:
		compute_spots(r)
	applicants = Roster.candidates()
	name_serial = 0
	newcomer_serial = int(save_num(d, "newcomer_serial", 0.0))
	var saved_crew: Array = save_arr(d, "crew")
	if not saved_crew.is_empty():
		for it in saved_crew:
			var cl: Dictionary = Roster.clean(it, WAGE)
			if cl.is_empty() or crew.size() >= 120:
				continue
			hire(str(cl["job"]))
			var c = crew[-1]
			c.name = cl["name"]
			c.quip = cl["quip"]
			c.face = cl["face"]
			c.pace = cl["pace"]
			c.trips = cl["trips"]
			c.wage = cl["wage"]
			c.ask = cl["ask"]
			c.waited = cl["waited"]
			# Crew saved before anyone had a trait keep a clean sheet unless they came from the quay.
			c.trait_id = cl["trait"] if (it.has("trait") or c.face != "") else ""
			crew_tune(c)
			var sp = it.get("speed")
			c.speed = clampf(float(sp), 50.0, 95.0) if (sp is float or sp is int) else float(Roster.PACE_SPEED[int(c.pace) - 1])
	else:
		# A save from before crew had names: it holds two counts. Everyone gets a name now.
		for i in clampi(int(save_num(d, "stewards", 0.0)), 0, 60):
			hire("steward")
		for i in clampi(int(save_num(d, "cleaners", 0.0)), 0, 60):
			hire("cleaner")
	if d.get("applicants") is Array:
		applicants = []
		for it in d["applicants"]:
			var ap: Dictionary = Roster.clean(it, WAGE)
			if not ap.is_empty() and applicants.size() < 80:
				applicants.append(ap)
	else:
		var aboard := {}
		for c in crew:
			aboard[c.name] = true
		applicants = applicants.filter(func(a): return not aboard.has(a["name"]))
	if not d.has("engineers"):
		# A save from before the ship carried engineers: they are on the quay now, like everyone else was.
		var known := {}
		for c in crew:
			known[c.name] = true
		for a in applicants:
			known[a["name"]] = true
		for e in Roster.engineers():
			if not known.has(e["name"]):
				applicants.append(e)
	if not d.has("officers"):
		# And one from before there was a Master-at-Arms: the same goes for them.
		var met := {}
		for c in crew:
			met[c.name] = true
		for a in applicants:
			met[a["name"]] = true
		for e in Roster.officers():
			if not met.has(e["name"]):
				applicants.append(e)
	last_rowdy = clampi(int(save_num(d, "last_rowdy", 0.0)), 0, 999)
	office.visible = false
	money = save_num(d, "money", START_MONEY) + refund
	voyage = int(save_num(d, "voyage", 0.0))
	demand = clampf(save_num(d, "demand", 0.8), 0.2, 1.0)
	reputation = clampf(save_num(d, "reputation", 60.0), 0.0, 100.0)
	ticket_price = save_num(d, "ticket_price", 192.0)
	rating = save_num(d, "rating", -1.0)
	v_prov = save_num(d, "v_prov", 0.0)
	v_tickets = 0.0
	crew_warned = false
	wear_warned = false
	loading = false
	phase = PH_PORT
	game_over = false
	tune_recommendation(false)
	loss_warned = false
	prov_warned = false
	report_panel.visible = false
	btn_next.text = "Back to port"
	menu_bg.visible = false
	guide.stop()      # a loaded ship has a captain who knows the ropes
	announce_text("Welcome back, Captain. Cruise %d awaits." % (voyage + 1))
	return true


func build_menu(layer: CanvasLayer) -> void:
	menu_bg = ColorRect.new()
	menu_bg.color = Color(0.0, 0.0, 0.0, 0.55)
	menu_bg.size = Vector2(1280, 764)
	menu_bg.visible = false
	layer.add_child(menu_bg)
	menu_panel = Panel.new()
	menu_panel.theme = UITheme.build()
	menu_panel.position = Vector2(180, 180)
	menu_panel.size = Vector2(920, 330)
	menu_bg.add_child(menu_panel)
	var st := Label.new()
	st.text = "SOUND"
	st.position = Vector2(590, 12)
	UITheme.heading(st, 18)
	menu_panel.add_child(st)
	var sn := Label.new()
	sn.text = "Remembered between sessions."
	sn.position = Vector2(590, 44)
	sn.add_theme_font_size_override("font_size", 12)
	sn.add_theme_color_override("font_color", UITheme.MUTED)
	menu_panel.add_child(sn)
	var tb := Button.new()
	tb.text = "Replay the tour"
	tb.position = Vector2(190, 284)
	tb.size = Vector2(150, 34)
	tb.focus_mode = Control.FOCUS_NONE
	tb.pressed.connect(func():
		menu_bg.visible = false
		guide.start())
	menu_panel.add_child(tb)
	var title := Label.new()
	title.text = "SHIP'S LOG"
	title.position = Vector2(20, 12)
	UITheme.heading(title, 18)
	menu_panel.add_child(title)
	var y := 54.0
	for slot in [0, 1, 2, 3]:
		var l := Label.new()
		l.position = Vector2(20, y + 6)
		l.size = Vector2(380, 22)
		l.clip_text = true
		l.add_theme_font_size_override("font_size", 13)
		menu_panel.add_child(l)
		var sv = null
		if slot != 0:
			sv = Button.new()
			sv.text = "Save"
			sv.position = Vector2(410, y)
			sv.size = Vector2(70, 32)
			sv.focus_mode = Control.FOCUS_NONE
			sv.pressed.connect(save_game.bind(slot))
			menu_panel.add_child(sv)
		var ld := Button.new()
		ld.text = "Load"
		ld.position = Vector2(490, y)
		ld.size = Vector2(70, 32)
		ld.focus_mode = Control.FOCUS_NONE
		ld.pressed.connect(load_game.bind(slot))
		menu_panel.add_child(ld)
		menu_rows.append([slot, l, sv, ld])
		y += 46.0
	var hint := Label.new()
	hint.text = "Saving and loading happen in port, between cruises.\nThe autosave is written each time you return to port."
	hint.position = Vector2(20, y + 2)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UITheme.MUTED)
	menu_panel.add_child(hint)
	var ng := Button.new()
	ng.text = "New game"
	ng.position = Vector2(20, 284)
	ng.size = Vector2(150, 34)
	ng.focus_mode = Control.FOCUS_NONE
	ng.pressed.connect(func():
		if ng.text == "New game":
			ng.text = "Sure? Click again"
		else:
			get_tree().reload_current_scene())
	menu_panel.add_child(ng)
	var cl := Button.new()
	cl.text = "Close"
	cl.position = Vector2(450, 284)
	cl.size = Vector2(110, 34)
	cl.focus_mode = Control.FOCUS_NONE
	cl.pressed.connect(func(): menu_bg.visible = false)
	UITheme.primary(cl)
	menu_panel.add_child(cl)


func refresh_menu() -> void:
	for row in menu_rows:
		var slot: int = row[0]
		var name := "Autosave" if slot == 0 else "Slot %d" % slot
		row[1].text = "%s: %s" % [name, SaveGame.summary(slot)]
		if row[2] != null:
			row[2].disabled = phase != PH_PORT
		row[3].disabled = SaveGame.read(slot).is_empty() or (phase != PH_PORT and not game_over)


func open_menu() -> void:
	tool = ""
	refresh_menu()
	menu_bg.visible = not menu_bg.visible


func save_self_test() -> void:
	# Save the demo ship, wreck it, load it back and compare.
	prices.set_level("bar", 3)
	refit.set_level("engines", 2)
	apply_refit()
	money = 12345.0
	voyage = 4
	var before := [rooms.size(), total_beds(), crew.size(), walls.size(), carpets.size(), int(money), voyage, prices.level("bar"), refit.level("engines"), hull_w, unlocked.size(), stops.size()]
	# Named crew: take one on from the quay, let one go, and expect the same people back.
	var hired: String = str(applicants[0]["name"])
	hire_applicant(applicants[0])
	dismiss(crew[0])
	# Service: three cruises earn a stripe and a request. One is paid, one is left waiting.
	hire_applicant(applicants[0])
	dismiss(crew[0])
	var was_auto: bool = autotest
	autotest = false
	stagger_rises = false
	var paid = crew[-2]
	var waiting = crew[-1]
	for i in 3:
		crew_homecoming()
	var sulking: float = paid.drain
	var asked_ok: bool = paid.ask == 6.0 and waiting.ask == 6.0 and rises_asked() == crew.size()
	pay_rise(paid)
	asked_ok = asked_ok and paid.wage == 66.0 and paid.ask == 0.0 and paid.drain < sulking and is_equal_approx(wage_bill(), (crew.size() - 2) * 60.0 + 126.0 - 15.0 * count_crew("cleaner"))
	crew_homecoming()
	var names: Array = crew.map(func(c): return "%s/%s/%d/%s/%d/%d/%d/%d" % [c.name, c.role, c.pace, c.trait_id, c.trips, int(c.wage), int(c.ask), c.waited])
	var quay: int = applicants.size()
	var ok: bool = SaveGame.write(96, save_data())
	money = 1.0
	voyage = 0
	prices.set_level("bar", 0)
	while not rooms.is_empty():
		demolish(rooms[0])
	walls.clear()
	ok = ok and load_game(96)
	var after := [rooms.size(), total_beds(), crew.size(), walls.size(), carpets.size(), int(money), voyage, prices.level("bar"), refit.level("engines"), hull_w, unlocked.size(), stops.size()]
	SaveGame.remove(96)
	var names2: Array = crew.map(func(c): return "%s/%s/%d/%s/%d/%d/%d/%d" % [c.name, c.role, c.pace, c.trait_id, c.trips, int(c.wage), int(c.ask), c.waited])
	var stayed: int = crew.size()
	var sulker: String = crew[-1].name
	var who_asks: int = rises_asked()
	crew_homecoming()
	autotest = was_auto
	stagger_rises = true
	var left_ok: bool = who_asks == stayed - 1 and crew.size() == 1 and not crew.any(func(c): return c.name == sulker) and crew[-1].wage == 66.0
	print("PAY RISE TEST: ", "PASS" if asked_ok and left_ok else "FAIL", "  asked ", asked_ok, ", left ", left_ok, ", wage bill ", int(wage_bill()))
	var crew_ok: bool = names == names2 and names2.any(func(n): return n.begins_with("%s/steward/%d/" % [hired, Roster.pace_of(hired)])) and applicants.size() == quay and quay == 38 + Roster.ENGINEERS.size() + Roster.OFFICERS.size() and crew[-1].face != ""
	print("CREW SAVE TEST: ", "PASS" if crew_ok else "FAIL", "  ", names2.size(), " aboard, ", applicants.size(), " on the quay, last hired ", crew[-1].name)
	print("SAVE SELF-TEST: ", "PASS" if ok and before == after else "FAIL", "  ", before, " -> ", after)
	breakdown_self_test()
	callout_self_test()
	sick_self_test()
	order_self_test()


func callout_self_test() -> void:
	# The shipyard call-out mends one broken room for its fee, and pay-rise requests
	# come a few at a time rather than all at once.
	var was_auto: bool = autotest
	var was_phase: int = phase
	autotest = false
	phase = PH_SEA
	var bar = first_room("bar")
	bar.wear = Engineering.BROKEN
	var had: float = money
	var out_ok: bool = not room_open(bar) and can_call_out(bar) and call_out(bar) and bar.wear == 0.0 and is_equal_approx(had - money, Engineering.CALLOUT_FEE) and not call_out(bar)
	# No money, no launch: the room stays broken and nothing is charged.
	bar.wear = Engineering.BROKEN
	var purse: float = money
	money = Engineering.CALLOUT_FEE - 1.0
	var skint_ok: bool = can_call_out(bar) and not call_out(bar) and Engineering.broken(bar) and money == Engineering.CALLOUT_FEE - 1.0 and lbl_tannoy.text.contains("cash")
	money = purse
	out_ok = out_ok and skint_ok
	phase = PH_PORT
	bar.wear = Engineering.BROKEN
	out_ok = out_ok and not can_call_out(bar)
	bar.wear = 0.0
	while crew.size() < 9:
		hire("steward")
	for c in crew:
		c.trips = Roster.STRIPE_EVERY - 1
		c.wage = float(WAGE[c.role])
		c.ask = 0.0
		c.waited = 0
	var cap: int = ceili(crew.size() / 4.0)
	crew_homecoming()
	var first_n: int = rises_asked()
	for c in crew:
		if c.ask > 0.0:
			pay_rise(c)
	crew_homecoming()
	var second_n: int = rises_asked()
	var paid_n: int = crew.filter(func(c): return c.wage > float(WAGE[c.role])).size()
	var rise_ok: bool = first_n == cap and second_n == cap and paid_n == cap
	phase = was_phase
	autotest = was_auto
	print("CALL-OUT TEST: ", "PASS" if out_ok and rise_ok else "FAIL", "  call-out ", out_ok, ", rises ", first_n, " then ", second_n, " of ", crew.size())


func first_room(type: String):
	for r in rooms:
		if r.type == type:
			return r
	return null


func breakdown_self_test() -> void:
	# Wear a room right out through the door passengers leave by, see it shut, have an
	# engineer walk over and mend it, then take wear and the engineer through a save.
	var was_on: bool = wear_on
	wear_on = true
	for r in rooms:
		r.wear = 0.0
	v_breaks = 0
	complaints.clear()
	var pool = first_room("pool")
	var bar = first_room("bar")
	var need_visits: int = Engineering.visits_to_break("pool")
	var open_until := true
	for i in need_visits:
		open_until = open_until and room_open(pool) and v_breaks == 0
		if i == need_visits - 1:
			var waiting = PaxScript.new()      # somebody in the queue when it goes
			waiting.T = PaxTypes.get_type(PaxTypes.default_type())
			waiting.room = pool
			waiting.need = "fun"
			waiting.state = ST_QUEUE
			pool.queue.append(waiting)
		var p = PaxScript.new()
		p.type = PaxTypes.default_type()
		p.T = PaxTypes.get_type(p.type)
		p.room = pool
		p.need = "fun"
		p.state = ST_INSIDE
		pool.inside.append(p)
		leave_room(p)
	var shut_ok: bool = open_until and not room_open(pool) and Engineering.broken(pool) and v_breaks == 1 and pool.queue.is_empty() \
		and int(complaints.get(Engineering.grumble("Pool"), 0)) == 1 and lbl_tannoy.text.contains("The Pool ") and lbl_tannoy.text.contains("no engineer aboard")
	# Nobody aboard can mend it: it stays shut however long the crew are left to it.
	for i in 400:
		for c in crew:
			step_crew(c, 0.05)
	shut_ok = shut_ok and not room_open(pool)
	# An engineer goes to the broken room first, then to the worn one, and the job takes as long as the wear and the room are big:
	# a Bar (six tiles) at 55 is 55 points at the going rate; a broken Pool (sixteen tiles) is 100 points at eleven sixths of it, and ten seconds of staring.
	bar.wear = 55.0
	hire("engineer")
	var e = crew[-1]
	var first_job := ""
	var t_mend := 0.0
	var t_service := 0.0
	for i in 8000:
		step_crew(e, 0.05)
		if first_job == "" and e.room != null:
			first_job = "%s/%s" % [e.room.type, e.goal]
		if e.state == ST_INSIDE and e.goal == "mend":
			if e.room == pool:
				t_mend += 0.05
			else:
				t_service += 0.05
		if pool.wear == 0.0 and bar.wear == 0.0 and e.room == null:
			break
	var mend_ok: bool = first_job == "pool/mend" and room_open(pool) and pool.wear == 0.0 and bar.wear == 0.0 and pool.engineer == null and bar.engineer == null \
		and absf(t_mend - (100.0 * Engineering.SECS_PER_POINT * 11.0 / 6.0 + Engineering.MEND_EXTRA) * e.fix_mult) < 0.2 and absf(t_service - 55.0 * Engineering.SECS_PER_POINT * e.fix_mult) < 0.2 \
		and is_equal_approx(Engineering.size_mult(bar), 1.0) and Engineering.size_mult(first_room("toilet")) < 1.0 and t_mend > 3.0 * t_service and v_mends >= 2 and e.wage == 70.0
	# A room in fine fettle is left alone.
	bar.wear = Engineering.WORN - 1.0
	e.energy = 100.0      # rested: a long mend leaves them wanting the mess, which is not the point here
	e.state = ST_IDLE
	crew_decide(e)
	mend_ok = mend_ok and e.room == null
	# Through a save: one room worn, one broken, one engineer.
	bar.wear = 62.0
	pool.wear = Engineering.BROKEN
	var who: String = e.name
	var ok: bool = SaveGame.write(96, save_data())
	var old_save: Dictionary = save_data()      # and the same ship as a save from before any of this
	old_save.erase("engineers")
	for it in old_save["rooms"]:
		it.erase("wear")
	old_save["crew"] = (old_save["crew"] as Array).filter(func(c): return c["job"] != "engineer")
	old_save["applicants"] = (old_save["applicants"] as Array).filter(func(a): return a["job"] != "engineer")
	bar.wear = 0.0
	pool.wear = 0.0
	dismiss(e)
	ok = ok and load_game(96)
	bar = first_room("bar")
	pool = first_room("pool")
	var save_ok: bool = ok and bar.wear == 62.0 and pool.wear == Engineering.BROKEN and not room_open(pool) and count_crew("engineer") == 1 \
		and crew.any(func(c): return c.role == "engineer" and c.name == who and c.wage == 70.0)
	# Home port: the yard mends the broken one, bills for it, and leaves the worn one alone.
	var purse: float = money
	var yard_said: String = yard_repairs()
	var yard_ok: bool = money == purse - Engineering.YARD_FEE and pool.wear == 0.0 and bar.wear == 62.0 and yard_said.contains("$200") and yard_repairs() == "" and money == purse - Engineering.YARD_FEE
	ok = SaveGame.write(96, old_save) and load_game(96)
	SaveGame.remove(96)
	var worn_after := 0.0
	for r in rooms:
		worn_after += r.wear
	var old_ok: bool = ok and worn_after == 0.0 and count_crew("engineer") == 0 and applicants.filter(func(a): return a["job"] == "engineer").size() == Roster.ENGINEERS.size()
	# Dismissed half way through a mend: the room is still broken and nobody is mending it.
	# And nobody waits outside a broken room unless the engineer is nearly done.
	pool = first_room("pool")
	bar = first_room("bar")
	pool.wear = Engineering.BROKEN
	var fc_none: Dictionary = forecast()      # no engineer aboard and one room gone: the yard's fee is set aside
	bar.wear = Engineering.SHAKY
	var fc_two: Dictionary = forecast()
	hire("engineer")
	var e2 = crew[-1]
	var fc_eng: Dictionary = forecast()
	e2.room = pool
	e2.goal = "mend"
	e2.state = ST_INSIDE
	e2.timer = Engineering.NEARLY + 20.0
	pool.engineer = e2
	var far_off: bool = not mend_nearly_done(pool)
	var reader = test_pax()
	reader.room = pool
	reader.need = "fun"
	reader.state = ST_QUEUE
	pool.queue.append(reader)
	for i in 60:
		step_queue(reader, 0.05)
	var sign_ok: bool = far_off and reader.state == ST_IDLE and pool.queue.is_empty() and reader.thought == Engineering.grumble("Pool")
	e2.timer = Engineering.NEARLY - 1.0
	reader.state = ST_QUEUE
	reader.wait = 0.0
	pool.queue.append(reader)
	for i in 60:
		step_queue(reader, 0.05)
	sign_ok = sign_ok and mend_nearly_done(pool) and reader.state == ST_QUEUE and pool.queue.size() == 1
	pool.queue.clear()
	dismiss(e2)
	var sacked_ok: bool = pool.engineer == null and Engineering.broken(pool) and not mend_nearly_done(pool) and count_crew("engineer") == 0 and not room_open(pool)
	var fc_ok: bool = is_equal_approx(float(fc_none["yard"]), Engineering.YARD_FEE) and is_equal_approx(float(fc_two["yard"]), 2.0 * Engineering.YARD_FEE) and float(fc_eng["yard"]) == 0.0 \
		and is_equal_approx(float(fc_none["net"]) + float(fc_none["refunds"]), float(fc_eng["net"]) + float(fc_eng["refunds"]) + float(fc_eng["costs"]) - float(fc_none["costs"]) - Engineering.YARD_FEE) and Engineering.wears("sickbay") and Engineering.visits_to_break("sickbay") == 50
	pool.wear = 0.0
	bar.wear = 0.0
	wear_on = was_on
	print("BREAKDOWN TEST: ", "PASS" if shut_ok and mend_ok and save_ok and yard_ok and old_ok and sign_ok and sacked_ok and fc_ok else "FAIL", "  shut ", shut_ok, " after ", need_visits, " visits, mended ", mend_ok,
		" (", first_job, ", mend ", snappedf(t_mend, 0.1), "s, service ", snappedf(t_service, 0.1), "s), saved ", save_ok, ", yard ", yard_ok, ", old save ", old_ok, ", sign ", sign_ok, ", sacked ", sacked_ok, ", forecast ", fc_ok)


func test_pax(at: Vector2i = GANGWAY + Vector2i(1, 0)):
	# A checked-in Perfectly Ordinary Passenger with nothing on their mind, for the self-tests.
	var p = PaxScript.new()
	p.type = PaxTypes.default_type()
	p.T = PaxTypes.get_type(p.type)
	p.checked_in = true
	p.happy = 70.0
	p.pos = centre(at)
	for k in p.needs:
		p.needs[k] = 100.0
	p.cabin = first_room("cabins")
	return p


func test_visit(p, r, need: String) -> void:
	# Put somebody in a room and walk them out of it through the real door.
	p.room = r
	p.need = need
	p.state = ST_INSIDE
	r.inside.append(p)
	leave_room(p)


func sick_self_test() -> void:
	# The lurgy from end to end: caught in a filthy room, kept away from the fun, cured
	# and charged by the nurse, slept off without one, refunded at the gangway, and
	# nothing at all when the switch is off.
	var was_on: bool = sick_on
	var was_phase: int = phase
	var was_auto: bool = autotest
	autotest = false
	phase = PH_SEA
	pax.clear()
	complaints.clear()
	for r in rooms:
		r.dirt = 0.0
		r.wear = 0.0
		r.queue.clear()
		r.inside.clear()
	v_ill = 0
	v_treated = 0
	v_alone = 0
	v_sick_left = 0
	v_sick_refunds = 0.0
	sick_said = 0
	var loo = first_room("toilet")
	var mess_one: float = float(DIRT["toilet"]) * float(PaxTypes.get_type(PaxTypes.default_type())["mess"]) * refit.value("dirt_mult")

	# ---- the off-switch first: a filthy room, loaded dice, the event, the gangway. Nothing.
	sick_on = false
	sick_force = 0.0
	loo.dirt = FILTHY
	var o1 = test_pax()
	pax.append(o1)
	seed(4242)
	var want_next: float = randf()
	seed(4242)
	test_visit(o1, loo, "loo")
	var dice_untouched: bool = randf() == want_next      # the visit drew nothing from the dice
	var off_ok: bool = not o1.ill and is_equal_approx(loo.dirt, FILTHY + mess_one) and dice_untouched
	apply_effect({"type": "ill", "fraction": 1.0})
	off_ok = off_ok and not o1.ill and o1.thought == "Feeling green" and v_ill == 0
	o1.ill = true      # even somebody marked ill by hand is ignored
	o1.happy = 80.0
	var purse: float = money
	var refunds0: float = v_refunds
	step_pax(o1, 1.0)
	leave_ship(o1)
	off_ok = off_ok and money == purse and v_refunds == refunds0 and v_sick_left == 0 and o1.ill_t == 0.0 and Sickbay.report_line(v_ill, 0, 0, 0, 0.0) == ""
	pax.clear()

	# ---- catching it
	sick_on = true
	loo.dirt = FILTHY - 1.0
	var c0 = test_pax()
	test_visit(c0, loo, "loo")      # grubby is not filthy: safe, however the dice fall
	loo.dirt = FILTHY
	sick_force = 0.99
	var c1 = test_pax()
	test_visit(c1, loo, "loo")      # filthy, and lucky
	sick_force = 0.0
	loo.dirt = FILTHY
	var a = test_pax()
	pax.append(a)
	test_visit(a, loo, "loo")      # filthy, and not
	var hit_ok: bool = is_equal_approx(c1.happy - a.happy, Sickbay.CATCH_HIT) and a.frail_t == 0.0      # the same visit, ten points glummer
	var said: String = lbl_tannoy.text
	var catch_ok: bool = not c0.ill and not c1.ill and a.ill and v_ill == 1 and sick_said == 1 and said.contains("Build one") \
		and Sickbay.chance("toilet", FILTHY, FILTHY, DIRT) == 0.10 and Sickbay.chance("pool", FILTHY, FILTHY, DIRT) == 0.04 and Sickbay.chance("desk", 100.0, FILTHY, DIRT) == 0.0
	catch_ok = catch_ok and hit_ok
	test_visit(a, loo, "loo")      # already ill: not counted twice
	catch_ok = catch_ok and v_ill == 1
	loo.dirt = 10.0
	test_visit(a, loo, "loo")      # and an ill passenger is three times as hard on the Toilets
	var mess_ok: bool = is_equal_approx(loo.dirt, 10.0 + mess_one * Sickbay.TOILET_MESS)
	loo.dirt = 0.0
	sick_force = -1.0

	# ---- no fun while ill: a bored, well passenger makes for the fun; a bored, ill one for bed
	var well = test_pax()
	well.needs["fun"] = 5.0
	well.needs["shop"] = 5.0
	decide(well)
	a.needs["fun"] = 5.0
	a.needs["shop"] = 5.0
	a.state = ST_IDLE
	a.room = null
	a.tour = {"day": 1, "ashore": true, "want": true, "booked": {}}
	decide(a)
	var gripes: int = int(complaints.get(Sickbay.COMPLAINT, 0))
	var avoid_ok: bool = well.state == ST_WALK and well.need == "fun" and str(DEFS[well.room.type]["need"]) == "fun" \
		and a.state == ST_WALK and a.need == "sickbed" and a.room == a.cabin and not bool(a.tour["want"]) and gripes == 1 and sick_state() == "none"
	# In the queue for the bar when it strikes: out of the queue.
	var bar = first_room("bar")
	var b = test_pax()
	pax.append(b)
	b.room = bar
	b.need = "fun"
	b.state = ST_QUEUE
	bar.queue.append(b)
	fall_ill(b)
	avoid_ok = avoid_ok and b.ill and b.state == ST_IDLE and bar.queue.is_empty()
	pax.erase(b)

	# ---- getting over it alone: about a day and a half, glummer for it, one complaint
	var mood0: float = a.happy
	var t_alone := 0.0
	for i in 4000:
		if not a.ill:
			break
		step_pax(a, 0.05)
		t_alone += 0.05
	var alone_ok: bool = not a.ill and a.immune and v_alone == 1 and absf(t_alone - Sickbay.alone_time(DAY_LEN)) < 0.2 and a.happy < mood0 - 3.0 \
		and int(complaints.get(Sickbay.COMPLAINT, 0)) == 1 and v_treated == 0
	alone_ok = alone_ok and is_equal_approx(a.frail_t, Sickbay.frail_time(DAY_LEN))      # over it, but not yet up to a cocktail
	loo.dirt = FILTHY
	sick_force = 0.0
	a.state = ST_IDLE
	test_visit(a, loo, "loo")      # nobody catches it twice
	sick_force = -1.0
	loo.dirt = 0.0
	alone_ok = alone_ok and not a.ill and v_ill == 2      # a, and b from the bar queue

	# ---- the Sick Bay: shut without a nurse, then cures and charges
	var bay = place_room("sickbay", Vector2i(6, 4), 0, true)
	var z = test_pax()
	pax.append(z)
	fall_ill(z)
	z.happy = 60.0
	var shut_said: bool = sick_state() == "shut"
	decide(z)
	var shut_ok: bool = bay != null and shut_said and z.need == "sickbed" and bay.wanted > 0.0 and int(complaints.get(Sickbay.COMPLAINT, 0)) == 2
	hire("steward")
	var nurse = crew[-1]
	nurse.room = bay
	nurse.goal = "work"
	nurse.state = ST_INSIDE
	bay.worker = nurse
	z.state = ST_IDLE
	z.room = null
	z.need = ""
	z.pos = centre(GANGWAY + Vector2i(1, 0))
	z.cooldown["sick"] = 0.0
	purse = money
	var spend0: float = v_spend
	decide(z)
	var heading: bool = z.state == ST_WALK and z.room == bay and z.need == "sick" and sick_state() == "open"
	var mood_in := -1.0
	var t_bay := 0.0
	for i in 4000:
		if not z.ill:
			break
		if z.state == ST_INSIDE and z.room == bay:
			mood_in = z.happy
			t_bay += 0.05
		step_pax(z, 0.05)
	var cure_ok: bool = heading and not z.ill and z.immune and v_treated == 1 and is_equal_approx(money - purse, Sickbay.FEE) and is_equal_approx(v_spend - spend0, Sickbay.FEE) \
		and bay.income == Sickbay.FEE and bay.served == 1 and absf(z.happy - mood_in - Sickbay.CURE_JOY) < 0.05 and t_bay > 4.5 and t_bay < 7.5 \
		and int(complaints.get(Sickbay.COMPLAINT, 0)) == 2
	# Cured, and off the bar for half a day: bored stiff, they still do not go, and boredom waits for them.
	var frail_start: float = z.frail_t
	z.needs["fun"] = 5.0
	z.needs["shop"] = 5.0
	z.tour = {"day": 1, "ashore": true, "want": true, "booked": {}}
	z.state = ST_IDLE
	z.room = null
	decide(z)
	var frail_ok: bool = absf(frail_start - Sickbay.frail_time(DAY_LEN)) < 0.1 and off_colour(z) and z.need != "fun" and z.need != "shop" and z.need != "tour" and bar.queue.is_empty()
	z.state = ST_INSIDE      # parked somewhere harmless while the time passes
	z.room = z.cabin
	z.timer = 9999.0
	for i in int(Sickbay.frail_time(DAY_LEN) / 0.05) + 2:
		step_pax(z, 0.05)
	frail_ok = frail_ok and z.frail_t <= 0.0 and not off_colour(z) and float(z.needs["fun"]) > 4.9      # frozen until the last tick
	z.state = ST_IDLE
	z.room = null
	z.tour = {}
	z.needs["food"] = 100.0
	z.needs["loo"] = 100.0
	z.needs["rest"] = 100.0
	decide(z)
	frail_ok = frail_ok and z.state == ST_WALK and z.need == "fun"
	z.state = ST_IDLE
	# A broken Sick Bay cures nobody, and says so.
	bay.wear = Engineering.BROKEN
	var y = test_pax()
	pax.append(y)
	fall_ill(y)
	var bust_said: String = sick_state()
	decide(y)
	var bust_ok: bool = bust_said == "bust" and y.need == "sickbed" and Sickbay.line(0, "bust").contains("out of order") and Sickbay.WHERE.has("bust") and Sickbay.SPREAD.has("bust")
	bay.wear = 0.0
	# The nurse is dismissed with a patient on the couch: that one is seen out cured, the door shuts behind them.
	y.state = ST_INSIDE
	y.room = bay
	y.need = "sick"
	y.timer = 1.0
	bay.inside.append(y)
	dismiss(nurse)
	var shut_again: bool = bay.worker == null and sick_state() == "shut" and not crew.has(nurse)
	for i in 30:
		step_pax(y, 0.05)
	bust_ok = bust_ok and shut_again and not y.ill and v_treated == 2 and bay.inside.is_empty()
	# Bulldozed with one patient inside and one in the queue: both are put out on deck, still ill, and go to bed.
	var q1 = test_pax()
	var q2 = test_pax()
	for q in [q1, q2]:
		pax.append(q)
		fall_ill(q)
		q.room = bay
		q.need = "sick"
	q1.state = ST_INSIDE
	q1.timer = 3.0
	bay.inside.append(q1)
	q2.state = ST_QUEUE
	bay.queue.append(q2)
	# The room goes through a save like any other.
	var save_ok: bool = SaveGame.write(96, save_data())
	var no_bay: Dictionary = save_data()      # and a save from before there were Sick Bays has none to load
	no_bay["rooms"] = (no_bay["rooms"] as Array).filter(func(it): return it["type"] != "sickbay")
	demolish(bay)
	var treated_then: int = v_treated
	for i in 80:
		step_pax(q1, 0.05)
		step_pax(q2, 0.05)
	var dozed_ok: bool = bay.dead and q1.ill and q2.ill and v_treated == treated_then and sick_state() == "none" and q1.need == "sickbed" and q2.need == "sickbed" \
		and q1.room == q1.cabin and q2.state == ST_WALK
	pax.erase(q1)
	pax.erase(q2)
	phase = PH_PORT
	save_ok = save_ok and count_rooms("sickbay") == 0 and load_game(96) and count_rooms("sickbay") == 1 and first_room("sickbay").rect.position == Vector2i(6, 4)
	var n_rooms: int = rooms.size()
	save_ok = save_ok and SaveGame.write(96, no_bay) and load_game(96) and count_rooms("sickbay") == 0 and rooms.size() == n_rooms - 1
	SaveGame.remove(96)
	phase = PH_SEA

	# ---- the event makes it last, and the gangway pays out a quarter of the fare
	pax.clear()
	v_ill = 0
	sick_said = 0
	var e1 = test_pax()
	var e2 = test_pax()
	pax.append(e1)
	pax.append(e2)
	apply_effect({"type": "ill", "fraction": 1.0})
	var event_ok: bool = e1.ill and e2.ill and v_ill == 2 and e1.thought == Sickbay.THOUGHT and is_equal_approx(e1.happy, 70.0 - Events.ILL_HAPPY)
	e1.happy = 80.0      # ill, but not furious
	e2.happy = 80.0
	e2.ill = false
	purse = money
	refunds0 = v_refunds
	var furious0: int = v_furious
	leave_ship(e2)
	var refund_ok: bool = money == purse and v_refunds == refunds0
	leave_ship(e1)
	var owed: float = ticket_price * float(e1.T["fare"]) * Sickbay.REFUND_SHARE
	refund_ok = refund_ok and owed > 0.0 and is_equal_approx(purse - money, owed) and is_equal_approx(v_refunds - refunds0, owed) and is_equal_approx(v_sick_refunds, owed) \
		and v_sick_left == 1 and v_furious == furious0
	var words: String = Sickbay.report_line(6, 4, 1, 1, 48.0)
	var words_ok: bool = words == "Taken ill: 6. Treated in the Sick Bay: 4. Got over it in bed: 1. Still green at the gangway: 1, refunded $48." \
		and Sickbay.report_line(6, 4, 0, 0, 0.0) == "Taken ill: 6. Treated in the Sick Bay: 4." and Sickbay.line(1, "open").contains("nurse is in") and Sickbay.line(2, "shut").contains("no steward free")
	# The forecast sets refunds aside for the lurgy only on a ship with nobody to clean it.
	phase = PH_PORT
	hire("cleaner")      # one mop aboard is enough to say nothing
	var fc_mop: Dictionary = forecast()
	while count_crew("cleaner") > 0:
		fire("cleaner")
	var fc_filth: Dictionary = forecast()
	var guess_ok: bool = float(fc_mop["lurgy"]) == 0.0 and float(fc_filth["lurgy"]) > 0.0 \
		and is_equal_approx(float(fc_filth["lurgy"]), Sickbay.refund_guess(int(fc_filth["pax"]), quote_ticket(), Ports.plan_days(stops).size(), 0, false))
	sick_on = false
	guess_ok = guess_ok and float(forecast()["lurgy"]) == 0.0
	phase = PH_SEA
	pax.clear()
	complaints.clear()
	sick_on = was_on
	phase = was_phase
	autotest = was_auto
	print("SICK TEST: ", "PASS" if off_ok and catch_ok and mess_ok and avoid_ok and alone_ok and shut_ok and cure_ok and save_ok and event_ok and refund_ok and words_ok and frail_ok and bust_ok and dozed_ok and guess_ok else "FAIL",
		"  off-switch ", off_ok, ", caught ", catch_ok, ", toilet mess ", mess_ok, ", avoids fun ", avoid_ok, ", alone ", alone_ok, " (", snappedf(t_alone, 0.1), "s, mood ", snappedf(mood0, 0.1), " to ", snappedf(a.happy, 0.1),
		"), bay shut ", shut_ok, ", cured ", cure_ok, " (", snappedf(t_bay, 0.1), "s), saved ", save_ok, ", event ", event_ok, ", refund ", refund_ok, " ($", int(owed), "), words ", words_ok, ", frail ", frail_ok, ", bust ", bust_ok, ", bulldozed ", dozed_ok, ", forecast ", guess_ok)


func order_self_test() -> void:
	# Rowdy passengers from end to end: nothing at all with the switch off; tipsy at the Bar and
	# sober again with time, food and sleep; over the line and singing; the neighbours cross
	# about it once each; the headache; the Master-at-Arms and the walk to bed; and nobody
	# left stuck when the officer is dismissed or the cabin goes from under them.
	var was_on: bool = rowdy_on
	var was_sick: bool = sick_on
	quiet_under = 0
	var was_wear: bool = wear_on
	var was_phase: int = phase
	var was_auto: bool = autotest
	var was_day: int = day
	autotest = false
	sick_on = false
	wear_on = false
	phase = PH_SEA
	day = 1
	pax.clear()
	complaints.clear()
	for c in crew.duplicate():
		if c.role == "officer":
			dismiss(c)
	for r in rooms:
		r.dirt = 0.0
		r.wear = 0.0
		r.queue.clear()
		r.inside.clear()
	for c in crew:
		crew_release(c)
	rebuild_occ()
	v_rowdy = 0
	v_escorted = 0
	v_sobered = 0
	v_rowdy_gripes = 0
	v_rowdy_mood = 0.0
	rowdy_said = false
	prov.buy("drink", "", 60, Ports.HOME)      # something behind the bar
	prov.buy("food", "decent", 20, Ports.HOME)
	var bar = first_room("bar")
	var buffet = first_room("buffet")
	var one: float = Order.drink("bar", PaxTypes.default_type())
	var step := 0.05

	# ---- the off-switch first: drinks, a passenger marked rowdy by hand, an officer with nothing to do. Nothing.
	rowdy_on = false
	var o1 = test_pax(bar.entry)
	pax.append(o1)
	seed(4242)
	var want_next: float = randf()
	seed(4242)
	for i in 6:
		test_visit(o1, bar, "fun")
	var dice_untouched: bool = randf() == want_next      # six drinks drew nothing from the dice
	var off_ok: bool = dice_untouched and o1.tipsy == 0.0 and not o1.rowdy and v_rowdy == 0 and bar.served == 6
	var o2 = test_pax(bar.entry + Vector2i(1, 0))
	pax.append(o2)
	o1.rowdy = true      # even somebody marked rowdy by hand is ignored
	o1.hung_day = day
	o1.state = ST_IDLE
	o1.timer = 999.0
	var food0: float = float(o1.needs["food"])
	var dirt0: float = bar.dirt
	for i in 200:
		step_pax(o1, step)
	off_ok = off_ok and o1.rowdy_t == 0.0 and float(o1.needs["food"]) < food0 and o2.happy == 70.0 and complaints.is_empty() and bar.dirt == dirt0 and not hungover(o1) and v_sobered == 0
	hire("officer")
	var idle_officer = crew[-1]
	seed(4242)
	for i in 100:
		step_crew(idle_officer, step)
	off_ok = off_ok and randf() == want_next and idle_officer.charge == null and idle_officer.state == ST_IDLE and o1.escort == null \
		and Order.report_line(v_rowdy, v_escorted) == ""
	dismiss(idle_officer)
	pax.clear()

	# ---- tipsy builds at the Bar, less at the Casino, and fades: with time, with a plate of food, with a lie down
	rowdy_on = true
	var a = test_pax(bar.entry)
	pax.append(a)
	test_visit(a, bar, "fun")
	var build_ok: bool = a.tipsy == one and one == float(Order.DRINK["bar"]) and Order.drink("casino", a.type) < one and Order.drink("casino", a.type) > 0.0 \
		and Order.drink("bar", "party") > one and Order.drink("bar", "pensioner") < one and Order.drink("pool", a.type) == 0.0
	a.state = ST_IDLE
	a.timer = 999.0
	for i in 200:
		step_pax(a, step)
	var fade_ok: bool = absf(a.tipsy - (one - Order.FADE * 10.0)) < 0.05
	a.tipsy = 80.0
	test_visit(a, buffet, "food")
	fade_ok = fade_ok and is_equal_approx(a.tipsy, 80.0 - Order.BUFFET_SOAK)
	a.tipsy = 80.0
	test_visit(a, a.cabin, "rest")
	fade_ok = fade_ok and is_equal_approx(a.tipsy, 80.0 - Order.REST_SOAK)
	var dry_stock: Dictionary = prov.save_state()      # empty shelves: no drink, no tipsiness
	a.tipsy = 0.0
	while prov.units("drink") > 0:
		prov.consume("drink")
	test_visit(a, bar, "fun")
	build_ok = build_ok and a.tipsy == 0.0
	prov.load_state(dry_stock)
	complaints.clear()

	# ---- the threshold: three are merry, the fourth is one over the eight, and the tannoy says who is not coming
	a.tipsy = 0.0
	var before_line := true
	var visits := 0
	while not a.rowdy and visits < 20:
		before_line = before_line and v_rowdy == 0 and not rowdy_said
		test_visit(a, bar, "fun")
		visits += 1
	var turn_ok: bool = before_line and a.rowdy and visits == ceili(Order.ROWDY_AT / one) and v_rowdy == 1 and rowdy_said and a.thought == Order.SONG \
		and lbl_tannoy.text.contains("no Master-at-Arms") and order_state() == "none" and rowdy_aboard() == 1
	turn_rowdy(a)
	turn_ok = turn_ok and v_rowdy == 1      # not counted twice
	# One singer is the most a ship this empty gets in a cruise: the next drinker stops at merry.
	var merry = test_pax(bar.entry)
	pax.append(merry)
	for i in 8:
		test_visit(merry, bar, "fun")
	turn_ok = turn_ok and not merry.rowdy and v_rowdy == 1 and merry.tipsy == Order.ROWDY_AT - 1.0 and Order.most(2) == 1 and Order.most(13) == 1 and Order.most(32) == 4 and Order.most(0) == 1
	pax.erase(merry)
	# A rowdy passenger uses no rooms, however bored, and loses the trip ashore.
	a.needs["fun"] = 5.0
	a.tour = {"day": 1, "ashore": true, "want": true, "booked": {}}
	a.state = ST_IDLE
	decide(a)
	turn_ok = turn_ok and a.room == null and a.need == "" and (a.state == ST_IDLE or (a.state == ST_WALK and a.goal == "wander")) and not bool(a.tour["want"])
	a.needs["fun"] = 100.0

	# ---- the neighbours: near ones lose mood every verse and complain once; far ones, party people and anyone indoors do not
	a.state = ST_IDLE
	a.timer = 999.0
	a.pos = centre(bar.entry)
	a.rowdy_pulse = Order.PULSE
	a.rowdy_t = 0.0
	var near = test_pax(bar.entry)
	near.pos = a.pos + Vector2(TILE * 1.5, 0)
	var far = test_pax(bar.entry)
	far.pos = a.pos + Vector2(TILE * (Order.REACH + 1.5), 0)
	var reveller = test_pax(bar.entry)
	reveller.type = "party"
	reveller.T = PaxTypes.get_type("party")
	reveller.pos = a.pos + Vector2(0, TILE)
	var indoors = test_pax(bar.entry)
	indoors.pos = a.pos
	indoors.state = ST_INSIDE
	for q in [near, far, reveller, indoors]:
		pax.append(q)
	var all_dirt := 0.0
	for r in rooms:
		all_dirt += r.dirt
	var food_then: float = float(a.needs["food"])
	for i in int((Order.PULSE * 3.0 + 1.0) / step):
		step_pax(a, step)
	var dirt_now := 0.0
	for r in rooms:
		dirt_now += r.dirt
	var verse_ok: bool = absf(near.happy - (70.0 - 3.0 * Order.HIT)) < 0.01 and far.happy == 70.0 and reveller.happy == 70.0 and indoors.happy == 70.0 \
		and int(complaints.get(Order.COMPLAINT, 0)) == 1 and v_rowdy_gripes == 1 and absf(v_rowdy_mood - 3.0 * Order.HIT) < 0.01 and near.thought == Order.COMPLAINT \
		and absf(dirt_now - all_dirt - 3.0 * Order.MESS * refit.value("dirt_mult")) < 0.01 and float(a.needs["food"]) == food_then
	# A second singer is a second complaint from the same neighbour, and only one.
	var b = test_pax(bar.entry)
	b.pos = a.pos + Vector2(TILE, TILE)
	pax.append(b)
	b.tipsy = Order.ROWDY_AT
	turn_rowdy(b)
	b.state = ST_IDLE
	b.timer = 999.0
	a.rowdy_pulse = 999.0
	for i in int((Order.PULSE * 2.0 + 1.0) / step):
		step_pax(b, step)
	verse_ok = verse_ok and int(complaints.get(Order.COMPLAINT, 0)) == 2 and v_rowdy_gripes == 2 and absf(near.happy - (70.0 - 5.0 * Order.HIT)) < 0.01 and v_rowdy == 2
	pax.erase(b)
	for q in [near, far, reveller, indoors]:
		pax.erase(q)

	# ---- left alone: sober after a sea day, with a headache, and nothing spent until tomorrow
	a.rowdy_t = 0.0
	a.happy = 70.0
	var t_alone := 0.0
	for i in 4000:
		if not a.rowdy:
			break
		step_pax(a, step)
		t_alone += step
	var crash: float = 70.0 - a.happy
	var alone_ok: bool = not a.rowdy and absf(t_alone - Order.alone_time(DAY_LEN)) < 0.2 and crash > Order.HANGOVER - 2.5 and crash <= Order.HANGOVER and a.tipsy == 0.0 \
		and v_sobered == 1 and a.thought == Order.HEADACHE and hungover(a) and v_escorted == 0
	a.needs["fun"] = 5.0
	a.needs["shop"] = 5.0
	a.state = ST_IDLE
	a.room = null
	decide(a)
	var skint: bool = not (a.room != null and str(DEFS[a.room.type]["need"]) in ["fun", "shop"])
	day = 2      # tomorrow is another day
	a.state = ST_IDLE
	a.room = null
	a.need = ""
	decide(a)
	alone_ok = alone_ok and skint and not hungover(a) and a.state == ST_WALK and a.room != null and str(DEFS[a.room.type]["need"]) in ["fun", "shop"]
	day = 1
	pax.erase(a)

	# ---- the Master-at-Arms: notices, walks over, takes them to their cabin, and it is over in a fraction of the time
	hire("officer")
	var e = crew[-1]
	e.energy = 100.0
	e.pos = centre(GANGWAY + Vector2i(1, 0))
	rowdy_said = false
	var z = test_pax(bar.entry)
	pax.append(z)
	z.tipsy = Order.ROWDY_AT
	turn_rowdy(z)
	var said_coming: bool = lbl_tannoy.text.contains("on the way") and order_state() == "coming"
	z.happy = 70.0
	z.state = ST_IDLE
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
		rebuild_occ()
		step_pax(z, step)
		step_crew(e, step)
		t_escort += step
		if t_noticed < 0.0 and e.charge == z:
			t_noticed = t_escort
		saw_collar = saw_collar or (e.goal == "collar" and z.escort == e and not in_hand(z))
		saw_hand = saw_hand or (in_hand(z) and e.goal == "escort" and e.room == z.cabin)
		saw_bed = saw_bed or (asleep_it_off(z) and z.cabin.inside.has(z) and e.charge == null and z.escort == null)
	var escort_ok: bool = said_coming and not z.rowdy and saw_collar and saw_hand and saw_bed and t_noticed >= Order.NOTICE - 0.1 and t_escort < Order.alone_time(DAY_LEN) * 0.75 \
		and v_escorted == 1 and v_sobered == 1 and absf(70.0 - z.happy - Order.BED_HIT) < 2.0 and not hungover(z) and z.tipsy == 0.0 and e.charge == null and z.escort == null \
		and e.energy < tired0 and e.wage == float(WAGE["officer"]) and not z.cabin.inside.has(z)
	# They tire and take breaks like anyone else: a tired one makes for the Crew Mess and leaves the singer to it.
	var z0 = test_pax(bar.entry)
	pax.append(z0)
	z0.tipsy = Order.ROWDY_AT
	turn_rowdy(z0)
	z0.rowdy_t = Order.NOTICE * 4.0
	z0.state = ST_IDLE
	z0.timer = 999.0
	crew_release(e)
	e.energy = TIRED - 1.0
	crew_decide(e)
	var break_ok: bool = e.charge == null and z0.escort == null and (e.goal == "rest" or e.goal == "skulk") and order_state() == "break"
	crew_release(e)
	e.energy = 100.0
	pax.erase(z0)
	pax.erase(z)

	# ---- dismissed on the way over, and dismissed with a passenger by the elbow: nobody is left stuck
	var z2 = test_pax(bar.entry)
	pax.append(z2)
	z2.tipsy = Order.ROWDY_AT
	turn_rowdy(z2)
	z2.rowdy_t = Order.NOTICE * 4.0
	z2.state = ST_IDLE
	z2.timer = 999.0
	e.pos = centre(GANGWAY + Vector2i(1, 0))
	for i in 200:
		step_crew(e, step)
		if e.goal == "collar":
			break
	var on_way: bool = e.goal == "collar" and z2.escort == e and e.charge == z2
	dismiss(e)
	var stuck_ok: bool = on_way and z2.escort == null and e.charge == null and not crew.has(e) and z2.rowdy
	hire("officer")
	e = crew[-1]
	e.energy = 100.0
	for i in 2000:
		rebuild_occ()
		step_pax(z2, step)
		step_crew(e, step)
		if in_hand(z2):
			break
	var held: bool = in_hand(z2) and e.goal == "escort"
	dismiss(e)
	stuck_ok = stuck_ok and held and z2.escort == null and not in_hand(z2) and e.charge == null and z2.rowdy and z2.state == ST_IDLE and z2.timer <= 0.5
	for i in 40:
		step_pax(z2, step)
	stuck_ok = stuck_ok and (z2.state == ST_WALK or z2.timer < 5.0) and z2.rowdy      # off again, singing

	# ---- the cabin they were being walked to is bulldozed: the officer lets go, and the passenger sobers up the slow way
	var doomed = null
	for r in rooms:
		if r.type == "cabins" and r != first_room("cabins"):
			doomed = r
	z2.cabin = doomed
	z2.rowdy_t = Order.NOTICE * 4.0
	hire("officer")
	e = crew[-1]
	e.energy = 100.0
	for i in 2000:
		rebuild_occ()
		step_pax(z2, step)
		step_crew(e, step)
		if in_hand(z2):
			break
	var held2: bool = in_hand(z2) and e.room == doomed
	phase = PH_PORT      # the only time cabins can go
	demolish(doomed)
	phase = PH_SEA
	for i in 200:
		rebuild_occ()
		step_pax(z2, step)
		step_crew(e, step)
	var doomed_ok: bool = doomed != null and held2 and doomed.dead and e.charge == null and e.room == null and z2.escort == null and z2.rowdy and not in_hand(z2) \
		and (z2.state == ST_WALK or z2.state == ST_IDLE) and e.goal != "escort" and e.goal != "collar"
	z2.rowdy_t = Order.alone_time(DAY_LEN) - 1.0
	for i in 60:
		step_pax(z2, step)
		step_crew(e, step)
	doomed_ok = doomed_ok and not z2.rowdy and v_sobered == 2 and hungover(z2) and e.charge == null
	dismiss(e)
	pax.clear()

	# ---- through a save: one Master-at-Arms from the quay, with service behind them. Then the same ship as a save from before the job existed.
	var on_quay: Array = applicants.filter(func(ap): return ap["job"] == "officer")
	var save_ok: bool = on_quay.size() == Roster.OFFICERS.size()
	hire_applicant(on_quay[0])
	var o = crew[-1]
	o.trips = 4
	o.wage = float(WAGE["officer"]) + Roster.raise_for(float(WAGE["officer"]))
	crew_tune(o)
	var who: String = o.name
	var kept: String = "%s/%s/%d/%s/%d/%d" % [o.name, o.role, o.pace, o.trait_id, o.trips, int(o.wage)]
	last_rowdy = 3
	phase = PH_PORT
	var crew_n: int = crew.size()
	save_ok = save_ok and SaveGame.write(96, save_data())
	var old_save: Dictionary = save_data()
	old_save.erase("officers")
	old_save.erase("last_rowdy")
	old_save["crew"] = (old_save["crew"] as Array).filter(func(c): return c["job"] != "officer")
	old_save["applicants"] = (old_save["applicants"] as Array).filter(func(ap): return ap["job"] != "officer")
	dismiss(o)
	last_rowdy = 0
	save_ok = save_ok and load_game(96) and crew.size() == crew_n and count_crew("officer") == 1 and last_rowdy == 3 \
		and crew.any(func(c): return "%s/%s/%d/%s/%d/%d" % [c.name, c.role, c.pace, c.trait_id, c.trips, int(c.wage)] == kept) \
		and applicants.filter(func(ap): return ap["job"] == "officer").size() == Roster.OFFICERS.size() - 1 and not applicants.any(func(ap): return ap["name"] == who)
	var old_ok: bool = SaveGame.write(96, old_save) and load_game(96) and crew.size() == crew_n - 1 and count_crew("officer") == 0 and last_rowdy == 0 \
		and applicants.filter(func(ap): return ap["job"] == "officer").size() == Roster.OFFICERS.size() and applicants.any(func(ap): return ap["name"] == who)
	SaveGame.remove(96)

	# ---- the words
	var lines := {}
	for i in Order.LINES.size():
		lines[Order.line(i, "none")] = true
	var words_ok: bool = Order.report_line(5, 3) == "Rowdy passengers: 5. Escorted to bed: 3." and Order.report_line(0, 0) == "" and lines.size() >= 4 \
		and Order.line(1, "coming").contains("on the way") and Order.line(2, "break").contains("tea break") and Order.how(0, 0) == "none" and Order.how(2, 1) == "coming" and Order.how(2, 2) == "break" \
		and Order.hint(4, 0).begins_with("4 passengers turned rowdy last cruise") and Order.hint(4, 1) == "" and Order.hint(0, 0) == "" \
		and Roster.job_name("officer") == "Master-at-Arms" and Roster.job_name("steward") == "Steward"
	pax.clear()
	complaints.clear()
	rowdy_on = was_on
	quiet_under = Order.QUIET_UNDER
	sick_on = was_sick
	wear_on = was_wear
	phase = was_phase
	autotest = was_auto
	day = was_day
	print("ORDER TEST: ", "PASS" if off_ok and build_ok and fade_ok and turn_ok and verse_ok and alone_ok and escort_ok and break_ok and stuck_ok and doomed_ok and save_ok and old_ok and words_ok else "FAIL",
		"  off-switch ", off_ok, ", builds ", build_ok, ", fades ", fade_ok, ", turns rowdy ", turn_ok, " (", visits, " drinks), neighbours ", verse_ok, ", sobers alone ", alone_ok, " (", snappedf(t_alone, 0.1), "s, mood -", snappedf(crash, 0.1),
		"), escorted ", escort_ok, " (noticed ", snappedf(t_noticed, 0.1), "s, over in ", snappedf(t_escort, 0.1), "s), break ", break_ok, ", dismissed ", stuck_ok, ", cabin bulldozed ", doomed_ok, ", saved ", save_ok, ", old save ", old_ok, ", words ", words_ok)


func save_arr(d: Dictionary, key: String) -> Array:
	var v = d.get(key)
	if v is Array:
		return v
	return []


func save_dict(d: Dictionary, key: String) -> Dictionary:
	var v = d.get(key)
	if v is Dictionary:
		return v
	return {}


func save_num(d: Dictionary, key: String, fallback: float) -> float:
	var v = d.get(key)
	if v is float or v is int:
		return float(v)
	return fallback
