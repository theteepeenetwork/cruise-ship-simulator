extends SceneTree
# Headless test for the forecast helpers in scripts/events.gd: how many events to expect
# and what to set aside for them. Run:  godot --headless --path . -s tests/test_forecast.gd
# To mark the whole forecast against real cruises, run tests/forecast_check.sh.

const Events = preload("res://scripts/events.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Suites = preload("res://scripts/suites.gd")
const Room = preload("res://scripts/room.gd")
const Weather = preload("res://scripts/weather.gd")
const Ports = preload("res://scripts/ports.gd")
const Forecast = preload("res://scripts/forecast.gd")


class Dock:
	var lv := 0
	func level(_id: String) -> int:
		return lv


class Ship:
	# As much of the game as the weather's sums ask about.
	const PH_PORT := 0
	var hull := ""
	var phase := 0
	var voyage := 5
	var stops: Array = ["sangria_sands"]
	var bays := 0
	var refit := Dock.new()
	func count_rooms(_type: String) -> int:
		return bays

class Quiet:
	func amuse(_type: String) -> float:
		return 1.0
	func loo_load(_g) -> float:
		return 1.0


class Till:
	# As much of the game as the small ship's spending asks about: her rooms, her stewards and her route.
	const PH_PORT := 0
	const STAFFED := ["buffet", "bar", "theatre", "shop", "boutique"]
	const DECAY := {"food": 1.0, "loo": 1.0, "fun": 1.0}
	const DEFS := {"buffet": {"need": "food", "time": 8.0, "cap": 4, "gain": 100.0}, "bar": {"need": "fun", "time": 5.0, "cap": 3, "gain": 35.0},
		"theatre": {"need": "fun", "time": 9.0, "cap": 14, "gain": 85.0}, "shop": {"need": "shop", "time": 5.0, "cap": 2, "gain": 100.0},
		"boutique": {"need": "shop", "time": 6.0, "cap": 3, "gain": 60.0}, "desk": {"need": "tour", "time": 2.5, "cap": 2, "gain": 0.0}}
	var phase := 0
	var stops: Array = ["sangria_sands"]
	var rooms: Array = []
	var stewards := 0
	var wear_on := false
	var follies := Quiet.new()
	var weather := Quiet.new()
	func fit(types: Array, crew: int):
		rooms.clear()
		for ty in types:
			var r = Room.new()
			r.type = ty
			rooms.append(r)
		stewards = crew
		return self
	func count_rooms(type: String) -> int:
		var c := 0
		for r in rooms:
			c += 1 if r.type == type else 0
		return c
	func count_crew(job: String) -> int:
		return stewards if job == "steward" else 0

var failed := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("%s  %s" % ["PASS" if ok else "FAIL", what])


func ctx(n: int, day_type: String) -> Dictionary:
	return {"day_type": day_type, "region": "tropics", "day": 1, "total_days": 3, "avg_dirt": 20.0, "avg_happy": 60.0,
		"pax": n, "reputation": 60.0, "money": 99999.0, "fired": [], "rooms": ["buffet", "theatre", "bar", "pool"]}


func room(type: String, wear: float):
	var r = Room.new()
	r.type = type
	r.wear = wear
	return r


func small_ship_sums() -> void:
	# What a small ship takes at the till (README, "The forecast on a small ship"): more for each kind of thing to spend it on,
	# less for rooms nobody opens, and none of it from 80 aboard, where the big ship's sums are left exactly as they were.
	check(Forecast.small_share(16) == 1.0 and Forecast.small_share(40) == 1.0 and is_equal_approx(Forecast.small_share(60), 0.5) and Forecast.small_share(80) == 0.0 and Forecast.small_share(200) == 0.0, "a small ship is one of 40 or fewer, and by 80 she is not one at all")
	var till := Till.new()
	check(Forecast.spend_lift(till.fit(["buffet", "bar"], 2), 16) == 1.0, "a Buffet and a Bar: $%d a head a day, as it always was" % int(Forecast.SPEND))
	var full: float = Forecast.spend_lift(till.fit(["buffet", "bar", "theatre", "shop", "desk"], 4), 36)
	check(is_equal_approx(full, 1.0 + Forecast.SHOP_MORE + Forecast.THEATRE_MORE + Forecast.DESK_MORE) and full > 1.2 and full < 1.35, "a Gift Shop, a Theatre and a Tour Desk as well: $%.2f" % (Forecast.SPEND * full))
	check(is_equal_approx(Forecast.spend_lift(till.fit(["buffet", "bar", "shop", "shop", "boutique"], 5), 36), 1.0 + Forecast.SHOP_MORE), "a second shop adds nothing more a head")
	till.stops = []
	check(is_equal_approx(Forecast.spend_lift(till.fit(["buffet", "bar", "desk"], 2), 36), 1.0), "a Tour Desk on a route that calls nowhere sells nothing")
	till.stops = ["sangria_sands"]
	var shut: float = Forecast.spend_lift(till.fit(["buffet", "bar", "theatre", "shop", "desk"], 2), 36)
	check(shut < full and is_equal_approx(shut, full * (1.0 - Forecast.SHUT_LESS * 0.5)), "with stewards for half her rooms the same ship takes $%.2f" % (Forecast.SPEND * shut))
	check(is_equal_approx(Forecast.spend_lift(till.fit(["buffet", "bar", "theatre", "shop", "desk"], 4), 60), 1.0 + 0.5 * (full - 1.0)), "at 60 aboard, half of it")
	check(Forecast.spend_lift(till.fit(["buffet", "bar", "theatre", "shop", "desk"], 2), 80) == 1.0 and Forecast.spend_lift(till, 200) == 1.0, "from 80 aboard nothing changes, to the dollar")
	check(Forecast.ALLOWANCE < 1.0 and Forecast.ALLOWANCE >= 0.6, "a small ship sets aside %d%% of the dearest answer to every event" % int(Forecast.ALLOWANCE * 100.0))


func weather_sums() -> void:
	# What the forecast says a chop or a storm costs, and what going round saves. The sizes were fitted to paired
	# test cruises (README, "What the weather costs"); these are the sums themselves.
	var w = Weather.new()
	var ship := Ship.new()
	var fares := 8000.0
	var glad := 400.0       # a contented ship: refunds forecast at 5% of the fares
	var cross := 1400.0     # a careless one: 17.5%
	var calm: Dictionary = w.toll(ship, Weather.CALM, fares, cross)
	var chop: Dictionary = w.toll(ship, Weather.CHOPPY, fares, glad)
	var storm: Dictionary = w.toll(ship, Weather.STORM, fares, glad)
	check(float(calm["now"]) == 0.0 and float(calm["after"]) == 0.0, "calm water costs nothing")
	check(float(chop["now"]) == 0.0 and float(storm["now"]) == 0.0, "a contented ship sets nothing aside for the day itself")
	check(is_equal_approx(float(chop["after"]), 0.035 * fares) and is_equal_approx(float(storm["after"]), 0.10 * fares), "it is the bookings after: 3.5%% of the fares for a chop, 10%% for a storm ($%d, $%d)" % [int(chop["after"]), int(storm["after"])])
	var chop_x: Dictionary = w.toll(ship, Weather.CHOPPY, fares, cross)
	var storm_x: Dictionary = w.toll(ship, Weather.STORM, fares, cross)
	var over: float = Weather.TOLL_NOW * (cross - Weather.TOLL_FLOOR * fares)
	check(is_equal_approx(float(chop_x["now"]), over) and is_equal_approx(float(storm_x["now"]), over) and over > 200.0, "a careless ship pays on the day as well: $%d of refunds over the floor" % int(over))
	var most: float = Weather.TOLL_MOST * fares - Weather.TOLL_WORN * over
	check(float(chop_x["after"]) > float(chop["after"]) and is_equal_approx(float(chop_x["after"]), minf(most, float(chop["after"]) + Weather.TOLL_TALK * over)) and is_equal_approx(float(storm_x["after"]), most) and most < float(storm["after"]),
		"and more after for a chop, but a name already low has less far to fall: its storm costs less after than a contented ship's ($%d, $%d against $%d)" % [int(chop_x["after"]), int(storm_x["after"]), int(storm["after"])])
	check(float(w.toll(ship, Weather.STORM, fares, 20.0 * fares)["after"]) == 0.0, "and it never goes below nothing")
	check(float(w.toll(ship, Weather.STORM, 0.0, 0.0)["after"]) == 0.0, "no fares, no toll")
	w.on = false
	check(float(w.toll(ship, Weather.STORM, fares, cross)["after"]) == 0.0 and w.saving(ship, fares, glad) == 0.0, "weather switched off: nothing")
	w.on = true
	# What spares the queasy spares the name: Stabilisers and the Sick Bay's biscuits, but never all of it.
	ship.refit.lv = 1
	var steady: Dictionary = w.toll(ship, Weather.STORM, fares, glad)
	ship.bays = 1
	var both: Dictionary = w.toll(ship, Weather.STORM, fares, glad)
	check(float(steady["after"]) < float(storm["after"]) and float(both["after"]) < float(steady["after"]) and is_equal_approx(float(steady["after"]), float(Weather.STABILISED[1]) * float(storm["after"])) and is_equal_approx(float(both["after"]), float(Weather.STABILISED[1]) * Weather.BISCUITS * float(storm["after"])), "Stabilisers and a Sick Bay each take their share of the queasy off it ($%d, $%d, $%d)" % [int(storm["after"]), int(steady["after"]), int(both["after"])])
	ship.refit.lv = 0
	ship.bays = 0
	# A route with more of its days at sea meets more of the weather.
	check(Ports.plan_days(ship.stops).size() == 3 and Weather.sea_days(ship.stops) == 2, "the first route is two sea days in three, the mix the sums were measured on")
	ship.stops = []
	var nowhere: Dictionary = w.toll(ship, Weather.CHOPPY, fares, glad)
	check(Weather.sea_days([]) == Ports.plan_days([]).size() and is_equal_approx(float(nowhere["after"]), 1.5 * float(chop["after"])), "a cruise to nowhere is all sea, and its chop costs half as much again ($%d)" % int(nowhere["after"]))
	check(is_equal_approx(float(w.toll(ship, Weather.STORM, fares, glad)["after"]), Weather.TOLL_MOST * fares), "its storm stops at the most a name can fall")
	ship.stops = ["sangria_sands"]
	# Going round: the same sum one step calmer, set beside the fuel.
	w.force = Weather.STORM
	var saved: float = w.saving(ship, fares, glad)
	check(is_equal_approx(saved, float(storm["after"]) - float(chop["after"])) and saved > 0.0, "going round a storm saves a storm less a chop ($%d)" % int(saved))
	check(is_equal_approx(float(w.toll_ahead(ship, fares, glad)["after"]), float(storm["after"])), "sailing through: the forecast carries the storm's toll")
	w.go_round = true
	check(is_equal_approx(float(w.toll_ahead(ship, fares, glad)["after"]), float(chop["after"])) and is_equal_approx(w.saving(ship, fares, glad), saved), "going round: a chop's toll, and the saving still shown")
	w.go_round = false
	w.force = Weather.CHOPPY
	check(is_equal_approx(w.saving(ship, fares, glad), float(chop["after"])) and is_equal_approx(w.saving(ship, fares, cross), float(chop_x["after"]) + over) and w.saving(ship, fares, cross) > 0.0, "going round a chop saves all of a chop ($%d contented, $%d careless)" % [int(w.saving(ship, fares, glad)), int(w.saving(ship, fares, cross))])
	w.force = Weather.CALM
	check(w.saving(ship, fares, cross) == 0.0, "nothing to go round, nothing saved")
	check(Weather.toll_text("$0", "$800", false) == "about $800 off later bookings" and Weather.toll_text("$120", "$800", true) == "$120 set aside, about $800 off later bookings" and Weather.offer_text("$240", "$640") == "$240 of fuel, saves about $640", "the forecast's two rows read as they should")


func _init() -> void:
	var c3: float = Events.expected_count(3)
	var c7: float = Events.expected_count(7)
	check(c3 > 0.8 and c3 < 1.1, "a 3-day cruise expects about one event (%.2f)" % c3)
	check(c7 > c3 and c7 < Events.MAX_TARGET, "a 7-day cruise expects more, but under the cap (%.2f)" % c7)
	check(Events.expected_count(0) > 0.0, "a silly length does not break it")
	# A sure thing: storm, "Sail round it" costs its price and nothing else.
	var k: Dictionary = ctx(24, "sea")
	check(is_equal_approx(Events.expected_money("storm", 1, k), -Events.choice_cost("storm", 1, k)), "a plain paid choice costs exactly its price")
	check(is_equal_approx(Events.expected_money("storm", 0, k), 0.0), "a free choice with no money in it costs nothing")
	# A gamble sits between its two outcomes.
	var worst := 0.0
	var best := -1e9
	var seen_gamble := false
	for id in Events.ids():
		var e: Dictionary = Events.get_event(id)
		for i in e["choices"].size():
			if not Events.is_gamble(id, i):
				continue
			seen_gamble = true
			var lo: float = 1e9
			var hi: float = -1e9
			for roll in [0.0, 0.999]:
				var got := 0.0
				for fx in Events.resolve(id, i, k, roll)["effects"]:
					if fx["type"] == "money":
						got += float(fx["amount"])
				lo = minf(lo, got)
				hi = maxf(hi, got)
			var m: float = Events.expected_money(id, i, k)
			if m < lo - 0.01 or m > hi + 0.01:
				worst += 1.0
			best = maxf(best, m)
	check(seen_gamble and worst == 0.0, "every gamble's average lies between winning and losing")
	check(Events.expected_money("no_such_event", 0, k) == 0.0, "an unknown event costs nothing")
	var small: float = Events.typical_cost(ctx(13, "sea"))
	var big: float = Events.typical_cost(ctx(70, "sea"))
	check(small > 100.0 and big > small, "the allowance grows with the ship ($%.0f for 13, $%.0f for 70)" % [small, big])
	check(Events.typical_cost(ctx(0, "sea")) == 0.0, "no passengers, no events, no allowance")
	# The shipyard's bill: rooms already shaky or broken, and only when nobody aboard can mend them.
	var ship: Array = [room("bar", 74.0), room("pool", 75.0), room("toilet", 100.0), room("cabins", 100.0), room("buffet", 10.0)]
	check(Engineering.count_shaky(ship) == 2, "shaky or broken rooms are counted, and cabins never are")
	check(is_equal_approx(Engineering.yard_guess(ship, 0), 2.0 * Engineering.YARD_FEE), "no engineer: the forecast sets aside the yard's fee for each ($%d)" % int(Engineering.yard_guess(ship, 0)))
	check(Engineering.yard_guess(ship, 1) == 0.0, "an engineer aboard: nothing set aside for the yard")
	check(Engineering.yard_guess([room("bar", 74.0), room("pool", 40.0)], 0) == 0.0, "rooms that are only rattling are not guessed at")
	check(Engineering.yard_guess([], 0) == 0.0, "an empty ship owes the yard nothing")
	check(Engineering.lasting(room("pool", 80.0), 0) == 0.5 and Engineering.lasting(room("pool", 100.0), 0) == 0.0 and Engineering.lasting(room("pool", 74.0), 0) == 1.0, "no engineer: a shaky room is forecast to last half the cruise, a broken one none of it")
	check(Engineering.lasting(room("pool", 100.0), 1) == 1.0 and Engineering.lasting(room("cabins", 100.0), 0) == 1.0, "an engineer aboard, or a room that never wears: open all cruise")
	# The lurgy's refunds: only on a ship with no cleaner at all.
	var bare: float = Sickbay.refund_guess(40, 200.0, 3, 0, false)
	var with_bay: float = Sickbay.refund_guess(40, 200.0, 3, 0, true)
	check(is_equal_approx(bare, 40 * Sickbay.NO_MOP_SHARE * 0.75 * 200.0 * Sickbay.REFUND_SHARE), "no cleaners, no Sick Bay: three quarters of the ill go home green on a 3-day cruise ($%d)" % int(bare))
	check(with_bay > 0.0 and with_bay < bare * 0.1, "a Sick Bay leaves a small fraction of that ($%d)" % int(with_bay))
	check(Sickbay.refund_guess(40, 200.0, 3, 1, false) == 0.0 and Sickbay.refund_guess(0, 200.0, 3, 0, false) == 0.0, "one cleaner, or no passengers: nothing set aside")
	check(Sickbay.refund_guess(40, 200.0, 7, 0, false) < bare and Sickbay.refund_guess(40, 200.0, 1, 0, false) <= 40 * Sickbay.NO_MOP_SHARE * 200.0 * Sickbay.REFUND_SHARE + 0.01, "a longer cruise gives more of them time to get over it, and a day trip does not divide by zero")
	# Suites: what their guests add to the forecast over the same number of ordinary passengers.
	check(Suites.extra_income(0, 200.0, 3, 28.0) == 0.0, "no Suite guests: nothing added to the forecast")
	check(is_equal_approx(Suites.extra_income(4, 200.0, 3, 28.0), 4 * 200.0 * (Suites.fare_mult() - 1.0) + 4 * 3 * 28.0 * (Suites.spend_mult() - 1.0)), "four Suite guests add the premium on four fares and their extra spending ($%d)" % int(Suites.extra_income(4, 200.0, 3, 28.0)))
	check(is_equal_approx(Suites.fare(200.0), 200.0 * Suites.fare_mult()) and Suites.fare_mult() >= 2.0 and Suites.spend_mult() >= 2.0, "a Suite fare is %s times the ticket, and its guests spend double" % Suites.mult_text())
	check(Suites.booked(4, 20.0) == 0 and Suites.booked(4, Suites.SELLS_FROM) == 0 and Suites.booked(4, 80.0) == 4 and Suites.booked(4, 100.0) == 4 and Suites.booked(0, 100.0) == 0, "Suites sell nothing at one star and every bed at four")
	var climbing := true
	for rep in range(0, 100):
		if Suites.booked(8, float(rep + 1)) < Suites.booked(8, float(rep)):
			climbing = false
	check(climbing and Suites.booked(8, (Suites.SELLS_FROM + Suites.SELLS_OUT) * 0.5) == 4, "a better name never sells fewer Suite beds; half of them halfway up")
	weather_sums()
	small_ship_sums()
	print("FORECAST: %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit()
