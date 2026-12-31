extends Control
# Cruise Shipulator - the details panel, top right, over the sea.
#
# It shows one thing at a time: the room in hand on the Build shelf, a room on
# the deck, a passenger, a crew member, or the forecast for the next cruise.
# The game (game.gd) owns the rules: this reads its state and lays out the words.

const ShelfButton = preload("res://scripts/shelf_button.gd")
const RoomArt = preload("res://scripts/room_art.gd")
const RoomPhoto = preload("res://scripts/room_photo.gd")
const PaxTypes = preload("res://scripts/passenger_types.gd")
const Ports = preload("res://scripts/ports.gd")
const Roster = preload("res://scripts/roster.gd")
const Engineering = preload("res://scripts/engineering.gd")
const Sickbay = preload("res://scripts/sickbay.gd")
const Order = preload("res://scripts/order.gd")
const Suites = preload("res://scripts/suites.gd")
const Seats = preload("res://scripts/seats.gd")
const Forecast = preload("res://scripts/forecast.gd")
const Luxury = preload("res://scripts/luxury.gd")

const AT := Vector2(944, 56)
const W := 320.0
const LEFT_X := 16.0
const REACH := 150.0       # how near the pointer may come before the panel hops aside
const PAD := 16.0
const GAP := 12.0
const VALUE_X := 112.0
const BAR_H := 68.0         # the bottom bar, which the panel must not cover
const SHELF_Y := 600.0     # the Build shelf opens above the bar, and a build card must end above that
const PIC_H := 124.0       # the picture on a build card, which gives way first when the card is too tall
const PANEL := Color("122134")
const GOLD := Color("dab25c")
const CREAM := Color("f4ecd5")
const MINT := Color("80d0bf")
const CORAL := Color("d86954")
const LOSS := Color("ffb3a3")
const SOFT := Color("a9b8c6")
const RULE := Color("2a4968")

var g
var mode := ""
var title := ""
var sub := ""
var sub_col := CREAM
var sub_cross := false
var items: Array = []        # rows, pictures and paragraphs, top to bottom
var key := 0
var btn_close: ShelfButton
var btn_act: ShelfButton
var act := ""
var btn_kit: ShelfButton      # "Rearrange the furniture", over the Bulldoze button
var arrange := false
var font: Font
var dodge := false          # sitting on the left, out of the way of what is being placed


func setup(game) -> void:
	g = game
	font = ThemeDB.fallback_font
	position = AT
	size = Vector2(W, 100)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	btn_close = ShelfButton.new()
	btn_close.kind = "close"
	btn_close.position = Vector2(W - PAD - 32.0, PAD)
	btn_close.size = Vector2(32, 32)
	btn_close.chosen.connect(close)
	add_child(btn_close)
	btn_act = ShelfButton.new()
	btn_act.kind = "plain"
	btn_act.size = Vector2(W - PAD * 2.0, 36)
	btn_act.chosen.connect(do_act)
	add_child(btn_act)
	btn_kit = ShelfButton.new()
	btn_kit.kind = "plain"
	btn_kit.title = "Rearrange the furniture"
	btn_kit.size = btn_act.size
	btn_kit.chosen.connect(func(): g.draft.open_room(g.selected))
	add_child(btn_kit)


func close() -> void:
	match mode:
		"build":
			g.tool = ""
		"pax":
			g.sel_pax = null
		"crew":
			g.sel_crew = null
		"room":
			g.selected = null
		"forecast":
			g.menu.show_forecast = false


func do_act() -> void:
	if act == "bulldoze" and g.selected != null:
		g.demolish(g.selected)
	elif act == "callout" and g.selected != null:
		g.call_out(g.selected)
	elif act == "course":
		g.weather.toggle(g)
	elif act == "charter":
		g.charter_panel.show_offer()


func money(v: float) -> String:
	return ("−$" if v < 0.0 else "$") + ShelfButton.commas(roundi(absf(v)))


func row(label: String, value: String, colr: Color = CREAM, bar: float = -1.0, cross: bool = false) -> void:
	items.append({"k": "row", "l": label, "v": value, "c": colr, "bar": bar, "x": cross})


func refresh() -> void:
	var was := mode
	var laid: Array = items      # the rows as last measured
	items = []
	title = ""
	sub = ""
	sub_col = CREAM
	sub_cross = false
	act = ""
	arrange = false
	mode = ""
	if g.draft.stage == "door" or g.draft.stage == "kit":      # the furniture catalogue has the place (scripts/draft_panel.gd)
		mode = ""
	elif g.tool != "":
		mode = "build"
		fill_build(g.tool)
	elif g.sel_pax != null:
		mode = "pax"
		fill_pax(g.sel_pax)
	elif g.sel_crew != null:
		mode = "crew"
		fill_crew(g.sel_crew)
	elif g.selected != null:
		mode = "room"
		fill_room(g.selected)
	elif g.menu.show_forecast:
		mode = "forecast"
		fill_forecast()
	if not g.shot_mode:
		dodge_for(get_viewport().get_mouse_position())
	if mode == "":
		if visible:
			visible = false
			key = 0
		return
	var k: int = [mode, title, sub, sub_cross, items, act, arrange].hash()
	if k != key or mode != was or not visible:
		key = k
		visible = true
		layout()
	else:
		items = laid      # nothing changed: keep the rows that know where they go


func dodge_for(m: Vector2) -> void:
	# While something is being placed, the panel hops to whichever side the pointer is not on.
	var away := dodge
	if mode != "build":
		away = false
	elif m.y > AT.y - 40.0 and m.y < AT.y + size.y + 130.0:
		if not dodge and m.x > AT.x - REACH:
			away = true
		elif dodge and m.x < LEFT_X + W + REACH:
			away = false
	dodge = away
	var x: float = LEFT_X if dodge else AT.x
	if position.x != x:
		position.x = x
		if visible:
			layout()      # moving redraws, and the rows drawn must be the ones measured


# ---------------------------------------------------------------- what to say
func fill_build(t: String) -> void:
	if not g.DEFS.has(t):
		var names := {"wall": "Wall", "carpet": "Corridor", "stairs": "Stairs", "lift": "Lift", "bulldoze": "Bulldoze"}
		var costs := {"wall": g.WALL_COST, "carpet": g.CARPET_COST, "stairs": g.STAIR_COST, "lift": g.LIFT_COST, "bulldoze": 0.0}
		title = names.get(t, t)
		match t:
			"wall":
				sub = "Drag across the deck to paint."
				items.append({"k": "text", "v": "Nobody can walk through a wall, and queues stop at it."})
			"carpet":
				sub = "Drag across the deck to paint."
				items.append({"k": "text", "v": "Passengers walk 35% faster on corridor and go out of their way to use it."})
			"stairs":
				sub = "Click a square that is clear on both decks."
				items.append({"k": "text", "v": "Single file each way, and every flight tires passengers out. Cheap, so build several."})
			"lift":
				sub = "Click a square that is clear on both decks."
				items.append({"k": "text", "v": "One car carrying %d at a time. People queue at the doors, so leave them room. Nobody gets tired." % g.LIFT_CAP})
			"bulldoze":
				sub = "Click a room, or drag over walls and corridor."
				items.append({"k": "text", "v": "You get half the price back. Cabins and Suites that are sold stay until the cruise ends."})
		if float(costs.get(t, 0.0)) > 0.0:
			row("Price", "%s a square" % money(costs[t]) if t == "wall" or t == "carpet" else money(costs[t]))
		return
	var d: Dictionary = g.DEFS[t]
	var cost: float = float(d["cost"])
	var short: float = cost - g.money
	title = d["name"]
	sub = "Click for a standard one, or drag out a shape of your own." if short <= 0.0 else "You cannot afford this yet"
	if not g.lux.may_build(g, t):
		sub = "Not yet: head office wants more rank first"
		sub_col = LOSS
	items.append({"k": "pic", "room": t})
	row("Price", money(cost))
	if short > 0.0:
		row("Short by", money(ceilf(short)), LOSS, -1.0, true)
	else:
		row("Leaves you", money(g.money - cost), MINT)
	row("Standard", "%d by %d squares" % [d["size"].x, d["size"].y])
	if t == "sickbay":
		row("Staff", "Needs a steward to be the nurse")
	else:
		row("Staff", "Needs a steward to open" if g.STAFFED.has(t) else "No steward needed")
	if Engineering.wears(t):
		row("Upkeep", "Wears out with use")
	var boats: Dictionary = Seats.card(g, t) if g.BERTHS.has(t) else {}      # the seats these beds would need, and whether there are any
	if t == "cabins":
		row("Holds", "Four beds")
		row(str(boats["label"]), str(boats["value"]), LOSS if boats["over"] else CREAM)
	elif t == "suite":
		row("Holds", "Two beds")
		row(str(boats["label"]), str(boats["value"]), LOSS if boats["over"] else CREAM)
		row("Guests pay", "%s x the fare: %s today" % [Suites.mult_text(), money(Suites.fare(g.quote_ticket()))])
	elif t == "mess":
		row("Holds", "%d crew on a break" % int(d["cap"]))
	elif t != "checkin" and t != "desk":
		row("Holds", "%d at a time" % int(d["cap"]))
	if Luxury.TYPES.has(t):
		g.lux.card_rows(self, g, t)
		items.append({"k": "text", "v": Luxury.card_text(t)})
	elif t == "sickbay":
		row("Patients pay", "%s a cure" % money(Sickbay.FEE))
		items.append({"k": "text", "v": "Filthy rooms spread the lurgy. Without a Sick Bay the ill take to their cabins for a day and a half, and want a quarter of the fare back if they go home green."})
	elif float(d["price"]) > 0.0:
		row("Guests pay", "%s a visit" % money(d["price"]))
	row("Running cost", "%s a day" % money(d["upkeep"]))
	if str(boats.get("note", "")) != "":
		items.append({"k": "text", "v": str(boats["note"]), "c": LOSS})
		return      # a bed too many: that is the thing to know about this one
	if t == "suite":
		items.append({"k": "text", "v": "Its guests spend double and book by reputation: none at %d%%, all from %d%%. Queues, dirt and singing upset them, and their word makes or breaks the ship's name." % [int(Suites.SELLS_FROM), int(Suites.SELLS_OUT)]})
	if Order.serves(t) and g.rowdy_on:
		items.append({"k": "text", "v": Order.tip()})
	if g.weather.on and g.weather.OUTDOOR.has(t):
		items.append({"k": "text", "v": g.weather.tip()})


func fill_room(r) -> void:
	var d: Dictionary = g.DEFS[r.type]
	title = d["name"]
	var staffed: bool = g.STAFFED.has(r.type)
	var shut_by_event: bool = float(g.closed_until.get(r.type, 0.0)) > 0.0
	var in_port: bool = g.phase == g.PH_PORT
	# In port nobody is at a post yet. What matters is whether there will be a steward for it when the ship sails.
	var posts := 0
	for other in g.rooms:
		if g.STAFFED.has(other.type):
			posts += 1
	var short: int = posts - g.count_crew("steward")
	if shut_by_event:
		sub = g.weather.SHUT if (g.weather.today == g.weather.STORM and g.weather.OUTDOOR.has(r.type)) else ("Padlocked for the charter" if g.charters.shuts(r.type) else "Closed for now. The tannoy said why.")
		sub_col = LOSS
		sub_cross = true
	elif Engineering.broken(r):
		sub = "Out of order: no engineer aboard"
		if r.engineer != null:
			sub = "Out of order: %s is %s" % [r.engineer.name, "mending it" if r.engineer.state == g.ST_INSIDE else "on the way"]
			if r.engineer.state == g.ST_INSIDE and r.engineer.goal == "mend":
				sub += ", about %d seconds more" % (ceili(r.engineer.timer / 5.0) * 5)
		elif g.count_crew("engineer") > 0:
			sub = "Out of order: waiting for an engineer"
		elif g.phase == g.PH_REPORT:
			sub = "Out of order: the shipyard will mend it"
		sub_col = LOSS
		sub_cross = true
	elif staffed and in_port and short <= 0:
		sub = "In port. A steward opens it when you sail."
	elif staffed and in_port:
		sub = "In port. %s short, so %s will stay closed." % ["One steward" if short == 1 else "%d stewards" % short, "a room" if short == 1 else "rooms"]
		sub_col = LOSS
	elif staffed and r.worker == null:
		sub = "Closed: no steward free to be the nurse" if r.type == "sickbay" else "Closed: no steward free"
		sub_col = LOSS
		sub_cross = true
	elif staffed:
		sub = "Open"
		sub_col = MINT
	items.append({"k": "pic", "room": r.type, "photo": null if r.kit.is_empty() else photograph(r)})      # a standard room looks like its build card
	if not staffed:
		row("Staff", "No steward needed")
	elif in_port:
		var have: int = g.count_crew("steward")
		row("Staff", "Nobody yet. %s for %d %s that need one." % ["No stewards" if have == 0 else ("One steward" if have == 1 else "%d stewards" % have), posts, "room" if posts == 1 else "rooms"], LOSS if short > 0 else CREAM)
	elif r.worker != null:
		row("Staff", ("%s is the nurse today" if r.type == "sickbay" else "%s is on duty") % r.worker.name + (", and asking for relief" if r.needs_relief else ""))
	else:
		var resting := 0
		var slumped := 0
		for c in g.crew:
			if c.role == "steward" and c.goal == "rest":
				resting += 1
			elif c.role == "steward" and c.goal == "skulk":
				slumped += 1
		if g.count_crew("steward") == 0:
			row("Staff", "Nobody. You have no stewards.")
		elif slumped > 0:
			row("Staff", "Nobody. %s slumped against a wall: no Crew Mess." % ("One steward is" if slumped == 1 else "%d stewards are" % slumped))
		elif resting > 0:
			row("Staff", "Nobody. %s on a break." % ("One steward is" if resting == 1 else "%d stewards are" % resting))
		else:
			row("Staff", "Nobody. Every steward is busy elsewhere.")
	if g.DIRT.has(r.type):
		var word := "Spotless"
		if r.dirt >= g.FILTHY:
			word = "Filthy"
		elif r.dirt >= 40.0:
			word = "Grubby"
		elif r.dirt >= 15.0:
			word = "Clean enough"
		row("Cleanliness", word, LOSS if r.dirt >= g.FILTHY else CREAM)
	if Engineering.wears(r.type):
		row("Condition", Engineering.word(r), LOSS if Engineering.broken(r) else CREAM, float(int(Engineering.condition(r) / 5.0) * 5))
	if g.BERTHS.has(r.type):
		row("Inside now", "Nobody. We are in port." if in_port else "%d of %d residents" % [r.inside.size(), r.residents.size()])
		if r.type == "suite":
			if in_port:
				row("Bookings", "All the Suites: %s" % Suites.booking_text(g.suite_beds(), g.reputation, g.suite_bookings()).to_lower() if g.count_rooms("suite") > 1 else Suites.booking_text(g.suite_beds(), g.reputation, g.suite_bookings()), LOSS if g.suite_bookings() == 0 else CREAM)
				row("Fare", "%s each, %s times the ticket" % [money(Suites.fare(g.quote_ticket())), Suites.mult_text()])
			else:
				row("Guests", "Nobody booked it" if r.residents.is_empty() else "%d, at %s each" % [r.residents.size(), money(Suites.fare(g.ticket_price))], MINT if not r.residents.is_empty() else LOSS)
				var glad := 0
				var cross := 0
				for q in r.residents:
					glad += 1 if Suites.verdict(q.happy) > 0 else 0
					cross += 1 if Suites.verdict(q.happy) < 0 else 0
				if not r.residents.is_empty():
					row("Their verdict", verdict_words(glad, cross, r.residents.size()), LOSS if cross > 0 else (MINT if glad == r.residents.size() else CREAM))
	elif r.type == "mess":
		row("Inside now", "%d crew on a break" % r.inside.size() if r.inside.size() > 0 else "Nobody")
	else:
		if in_port:
			row("Inside now", "Nobody. We are in port.")
		else:
			row("Inside now", "%d of %d, and %d queueing" % [r.inside.size(), r.cap, r.queue.size()])
		if r.served > 0 or r.income > 0.0:
			row("This cruise", "Served %d, earned %s" % [r.served, money(r.income)], MINT if r.income > 0.0 else CREAM)
		if r.max_queue > 0 or r.giveups > 0:
			row("Longest queue", "%d, and %d gave up" % [r.max_queue, r.giveups], LOSS if r.giveups > 0 else CREAM)
	if r.type == "sickbay" and not in_port:
		var ill: int = g.ill_aboard()
		row("The lurgy", "Nobody aboard has it" if ill == 0 else ("One passenger has it" if ill == 1 else "%d passengers have it" % ill), LOSS if ill > 0 else CREAM)
		if g.v_treated > 0:
			row("Cured", "%d this cruise, at %s each" % [g.v_treated, money(Sickbay.FEE)], MINT)
	if Order.serves(r.type) and g.rowdy_on and not in_port:
		var loud: int = g.rowdy_aboard()
		if loud > 0 or g.v_rowdy > 0:
			row("Rowdy", "%s now, %d so far this cruise" % ["Nobody" if loud == 0 else str(loud), g.v_rowdy], LOSS if loud > 0 else CREAM)
	if Luxury.TYPES.has(r.type):
		g.lux.room_rows(self, g, r)
	if g.weather.OUTDOOR.has(r.type) and not in_port and g.weather.today > 0:
		row("Weather", "%s: %s" % [g.weather.title(g), "shut until it passes" if g.weather.joy(r.type) <= 0.0 else "half the fun today"], LOSS)
	row("Running cost", "%s a day" % money(r.upkeep))
	if g.can_call_out(r):
		act = "callout"
		btn_act.title = "Call out the shipyard: %s" % money(g.follies.callout_fee())
		btn_act.tip = "Mended on the spot, at sea prices. An engineer of your own does it for wages."
		btn_act.dear = g.money < g.follies.callout_fee()      # drawn as out of reach, like a room on the shelf you cannot afford
		if btn_act.dear:
			btn_act.tip = "You cannot afford the shipyard just now. They do not do credit at sea."
		return
	arrange = true
	btn_kit.tip = g.draft.refuse_edit(r)
	btn_kit.locked = btn_kit.tip != ""
	act = "bulldoze"
	btn_act.dear = false
	btn_act.title = "Bulldoze this room"
	btn_act.tip = "You get %s back, half its price." % money(r.worth * 0.5)


func fill_pax(p) -> void:
	var ty: Dictionary = PaxTypes.get_type(p.type)
	title = "Passenger"
	var doing := "Wandering about"
	if p.state == g.ST_ASHORE:
		doing = "Ashore"
	elif not p.checked_in:
		doing = "Waiting to check in"
	elif p.room != null and not p.room.dead:
		var rn: String = g.DEFS[p.room.type]["name"]
		if p.state == g.ST_WALK:
			doing = "Walking to the %s" % rn
			if g.deck_of(p.room.entry) != g.deck_of(g.tile_of(p.pos)):
				doing += ", on the other deck"
		elif p.state == g.ST_QUEUE:
			doing = "Queueing for the %s, %d seconds so far" % [rn, int(p.wait / 5.0) * 5]
		elif p.state == g.ST_INSIDE:
			doing = "In the %s" % rn
	elif p.state == g.ST_WALK and p.goal == "leave":
		doing = "Going home"
	elif p.state == g.ST_WALK and p.goal == "ashore":
		doing = "Heading ashore"
	if p.ill and p.need == "sickbed" and p.room != null and not p.room.dead:
		doing = "In bed with the lurgy" if p.state == g.ST_INSIDE else "Off to bed with the lurgy"
	if p.rowdy:
		doing = "Singing in the corridor"
		if g.in_hand(p):
			doing = "Being walked to bed"
		elif g.asleep_it_off(p):
			doing = "Sleeping it off"
	sub = doing
	row("One of the", str(ty.get("short", "Regulars")))
	if Suites.is_guest(p.type):
		row("Staying in", "A Suite, at %s times the fare" % Suites.mult_text())
		var word: int = Suites.verdict(p.happy)
		row("Will tell", "Everybody, and none of it good" if word < 0 else ("Their friends to book" if word > 0 else "Nobody in particular"), LOSS if word < 0 else (MINT if word > 0 else CREAM))
	var drink: String = drink_word(p)
	if drink != "":
		row("Drink", drink, LOSS if p.rowdy else CREAM)
	if p.ill:
		var cure: String = Sickbay.WHERE[g.sick_state()]
		row("Health", "Has the lurgy. %s" % cure, LOSS)
	elif p.frail_t > 0.0:
		row("Health", "Getting over the lurgy. Off the bar and the shops for now.")
	elif p.immune:
		row("Health", "Over the lurgy")
	if p.queasy and not p.ill:
		row("Sea legs", "Queasy. Wants the Toilets, not the Buffet.", LOSS)
	row("Mood", "%d%%" % (int(p.happy / 5.0) * 5), CREAM, float(int(p.happy / 5.0) * 5))
	for n in [["food", "Food"], ["loo", "Toilet"], ["fun", "Fun"], ["rest", "Rest"], ["shop", "Shopping"]]:
		var v: float = float(p.needs[n[0]])
		row(n[1], "%d%%" % (int(v / 5.0) * 5), CREAM, float(int(v / 5.0) * 5))
	if p.thought != "":
		items.append({"k": "text", "v": "Last grumble: \"%s\"" % p.thought})


func verdict_words(glad: int, cross: int, of: int) -> String:
	# What a Suite's guests would say of the ship if they went home this minute.
	if cross > 0:
		return "Cross" if cross == of else "%d cross" % cross
	if glad == of:
		return "Happy"
	return "Not yet won over" if glad == 0 else "%d happy" % glad


func drink_word(p) -> String:
	# What the Bar has done to them, or "" if nothing worth a line.
	if not g.rowdy_on:
		return ""
	if p.rowdy:
		if g.asleep_it_off(p):
			return Order.STATE["bed"]
		if g.in_hand(p):
			return Order.STATE["held"] % p.escort.name
		if p.escort != null:
			return Order.STATE["wanted"] % p.escort.name
		return Order.STATE["rowdy"]
	if g.hungover(p):
		return Order.STATE["headache"]
	return Order.STATE["merry"] if p.tipsy >= Order.MERRY else ""


func crew_doing(c) -> String:
	if c.goal == "skulk":
		return "Slumped against a wall. No Crew Mess."
	if c.goal == "rest":
		return "On a break" if c.state == g.ST_INSIDE else "Off to the Crew Mess"
	if c.goal == "collar":
		return "Off to have a word with a rowdy passenger"
	if c.goal == "escort":
		return "Seeing a rowdy passenger to bed"
	if c.room != null and not c.room.dead:
		var rn: String = g.DEFS[c.room.type]["name"]
		if c.goal == "work":
			return "Working: %s" % rn if c.state == g.ST_INSIDE else "On the way to the %s" % rn
		if c.goal == "clean":
			return "Cleaning the %s" % rn if c.state == g.ST_INSIDE else "Off to clean the %s" % rn
		if c.goal == "mend":
			var task: String = "mend" if Engineering.broken(c.room) else "service"
			return "%s the %s" % ["Mending" if task == "mend" else "Servicing", rn] if c.state == g.ST_INSIDE else "Off to %s the %s" % [task, rn]
	if c.role == "officer":
		return "On patrol. All quiet."
	return "Waiting for something to do"


func fill_crew(c) -> void:
	title = c.name if c.name != "" else Roster.job_name(c.role)
	sub = crew_doing(c)
	if c.goal == "skulk":
		sub_col = LOSS
	row("Energy", "%d%%" % (int(c.energy / 5.0) * 5), CREAM, float(int(c.energy / 5.0) * 5))
	row("Job", Roster.job_name(c.role))
	row("Wage", "%s a day" % money(c.wage))
	var stripes: int = Roster.stripes_for(c.trips)
	row("Service", "%s, %s" % ["1 cruise" if c.trips == 1 else "%d cruises" % c.trips, "1 stripe" if stripes == 1 else "%d stripes" % stripes])
	row("Walking pace", "%s (%d of 5)" % [Roster.PACE_WORDS[clampi(c.pace, 1, 5) - 1], c.pace])
	if c.trait_id != "":
		row("Noted", Roster.trait_name(c.trait_id))
		items.append({"k": "text", "v": Roster.trait_note(c.trait_id)})
	if c.ask > 0.0:
		items.append({"k": "text", "v": "Would like %s a day, and is sulking until it comes. Pay rises are settled in the Purser's Office." % money(c.wage + c.ask)})
	elif stripes > 0:
		items.append({"k": "text", "v": "Each stripe means tiring a tenth slower."})
	if c.quip != "":
		items.append({"k": "text", "v": c.quip})
	if g.count_rooms("mess") == 0:
		items.append({"k": "text", "v": "No Crew Mess aboard. Below %d%% energy, crew slump where they stand and recover slowly." % int(g.TIRED)})
	else:
		items.append({"k": "text", "v": "Takes a break in the Crew Mess below %d%% energy." % int(g.TIRED)})


func fill_forecast() -> void:
	title = "Next cruise"
	if g.total_beds() == 0:
		sub = "Nothing to forecast yet."
		items.append({"k": "text", "v": "Build a Check-in and some Cabin Blocks, and hire a steward. Dry Dock has more lifeboats, and View another deck."})
		return
	var fc: Dictionary = g.forecast()
	var net: int = g.forecast_net()
	var days: int = Ports.plan_days(g.stops).size()
	sub = "A rough guess for a %d-day cruise." % days
	for cr in g.charters.rows(g):      # a commission on the desk or under way, and how its conditions stand
		row(str(cr[0]), str(cr[1]), LOSS if cr[2] else CREAM)
	for sr in g.season.rows(g):      # and the Season, in port and at sea
		row(str(sr[0]), str(sr[1]), LOSS if sr[2] else CREAM)
		items[-1]["spare"] = str(sr[0]) != "Season" and not sr[2] and g.phase == g.PH_PORT
	if g.boats_short() > 0 and int(fc["pax"]) >= g.pax_limit():
		row("Passengers", "%d, lifeboats full" % int(fc["pax"]), LOSS)
	else:
		row("Passengers", "%d, for %d beds" % [int(fc["pax"]), g.total_beds()])
	if g.suite_beds() > 0:
		var sold: int = int(fc.get("suite_pax", 0))
		row("Suites", "%d of %d beds sold, at %s each" % [sold, g.suite_beds(), money(Suites.fare(g.quote_ticket()))] if sold > 0 else Suites.booking_text(g.suite_beds(), g.reputation, g.suite_bookings()), LOSS if sold == 0 else CREAM)
	var wants: Dictionary = Forecast.wants(g, int(fc["pax"]))      # the rooms people queue for, against the headcount about to sail
	row("The ship wants", str(wants["text"]), CREAM if wants["ok"] else LOSS)
	row("Money in", money(roundi(float(fc["income"]))), MINT)
	if roundi(float(fc.get("luxury", 0.0))) > 0:
		var parts: Array = []
		if roundi(float(fc["spa"])) > 0:
			parts.append("Spa %s" % money(roundi(float(fc["spa"]))))
		if roundi(float(fc["table"])) > 0:
			parts.append("Captain's Table %s" % money(roundi(float(fc["table"]))))
		row("Of which", ", ".join(PackedStringArray(parts)), MINT)
	row("Money out", money(roundi(float(fc["costs"]))), LOSS)
	for fr in g.follies.rows(g):      # the fireworks, when they are lit
		row(str(fr[0]), str(fr[1]), LOSS)
	var furious: int = roundi(float(fc["furious"]))
	if roundi(float(fc["refunds"])) > 0:
		row("Refunds", "%s, about %d furious" % [money(roundi(float(fc["refunds"]))), maxi(1, furious)], LOSS)
	if roundi(float(fc["events"])) > 0:
		row("Surprises", "%s set aside" % money(roundi(float(fc["events"]))), LOSS)
	if roundi(float(fc["yard"])) > 0:
		var shaky: int = Engineering.count_shaky(g.rooms)
		row("Shipyard", "%s to mend %s" % [money(roundi(float(fc["yard"]))), "one room" if shaky == 1 else "%d rooms" % shaky], LOSS)
	if roundi(float(fc["lurgy"])) > 0:
		row("The lurgy", "%s in refunds: no cleaners" % money(roundi(float(fc["lurgy"]))), LOSS)
	if roundi(float(fc["tender"])) > 0:
		# Ports the ship is too big to berth in: the fee is doubled, and it is in Money out already.
		var off: Array = Ports.tender_stops(g.stops, g.ship_size(), Seats.reach(g)).keys().map(func(id): return str(Ports.get_port(id)["name"]))
		row("By tender", "%s: %s more in berth fees" % [", ".join(PackedStringArray(off)), money(roundi(float(fc["tender"])))], LOSS)
	if g.weather.posted(g) and g.phase == g.PH_PORT:
		# The harbour office's forecast, and the one thing to be done about it from here.
		row("Weather", g.weather.forecast_text(g), CREAM if g.weather.ahead(g) == 0 else LOSS)
		if roundi(float(fc["rough"])) + roundi(float(fc["after"])) > 0:
			# Two sums: refunds on this cruise, which are in the bottom line, and the bookings after it, which are not.
			row("Rough seas", g.weather.toll_text(money(roundi(float(fc["rough"]))), money(roundi(float(fc["after"]))), roundi(float(fc["rough"])) > 0), LOSS)
		# The price of the long way round beside what the forecast thinks it saves, chosen or not, so the choice can be read off.
		if roundi(float(fc["weather"])) > 0:
			row("Going round", g.weather.offer_text(money(g.weather.round_cost(g)), money(roundi(float(fc["saved"])))), LOSS)
		elif g.weather.button_text(g) != "":
			row("Detour", g.weather.offer_text(money(g.weather.round_cost(g)), money(roundi(float(fc["saved"])))))
		if g.weather.button_text(g) != "":
			act = "course"
			btn_act.dear = false
			btn_act.title = g.weather.button_text(g)
			btn_act.tip = g.weather.button_tip(g)
	elif g.weather.on and g.phase != g.PH_PORT and g.weather.outlook_was > 0:
		row("Weather", "%s today%s" % [g.weather.title(g), "" if g.weather.v_cost <= 0.0 else ", the long way round"], CREAM if g.weather.today == 0 else LOSS)
	row("Profit" if net >= 0 else "Loss", ("+" if net >= 0 else "") + money(net), MINT if net >= 0 else LOSS)
	if str(fc["why"]) != "":
		items.append({"k": "text", "v": "%s, and furious passengers get half their fare back." % str(fc["why"])})
	if net < 0 and float(fc["plain_net"]) >= 0.0:
		items.append({"k": "text", "v": "The cruise pays its way until refunds, repairs and surprises are counted."})
	elif net < 0:
		if int(fc["beds_needed"]) > g.pax_limit():
			items.append({"k": "text", "v": "More beds will not fix it. Check wages, fares and the route."})
		else:
			items.append({"k": "text", "v": "Needs about %d beds to break even." % int(fc["beds_needed"])})
	if g.charters.act(g) != "" and act == "":
		act = "charter"
		btn_act.dear = false
		btn_act.title = g.charters.act(g)
		btn_act.tip = "The letter, its conditions, the fee and the forfeit."
	if g.total_beds() > g.pax_limit():
		items.append({"k": "text", "v": g.boats_tip()})
	if g.weather.on and g.weather.advice(g) != "":
		items.append({"k": "text", "v": g.weather.advice(g)})
	var worn: String = Engineering.hint(g.rooms, g.count_crew("engineer"))
	if worn != "" and roundi(float(fc["yard"])) == 0:
		items.append({"k": "text", "v": worn})
	var loud_last: String = Order.hint(g.last_rowdy, g.count_crew("officer")) if g.rowdy_on else ""
	if loud_last != "":
		items.append({"k": "text", "v": loud_last})
	var w: Dictionary = PaxTypes.mix_weights(g.mix_ctx())
	var ids: Array = w.keys()
	ids.sort_custom(func(a, b): return float(w[a]) > float(w[b]))
	var who := ""
	for i in mini(3, ids.size()):
		who += "%s%s %d%%" % ["" if i == 0 else ", ", PaxTypes.get_type(ids[i])["short"], int(round(float(w[ids[i]]) * 100.0))]
	row("Booking", who)
	var why: Array = PaxTypes.mix_reasons(g.mix_ctx())
	if not why.is_empty():
		items.append({"k": "text", "v": str(why[0])})
	if g.phase != g.PH_PORT and not g.mix_all.is_empty():
		row("Aboard now", PaxTypes.summary(g.mix_all))
		row("In the hold", g.prov.summary().replace("   ", ", "))


# ---------------------------------------------------------------- laying it out
func lines_h(text: String, width: float, fs: int) -> float:
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, fs).y


var pic_h := PIC_H


func photograph(r) -> Texture2D:
	return RoomPhoto.take(g.view.ship, self, r, Vector2i(Vector2(W - PAD * 2.0, PIC_H) * 2.0))


func layout() -> void:
	# A forecast with every warning on it at once is taller than the deck. The rows are in
	# order of importance, so the last ones go until it fits above the bottom bar.
	pic_h = PIC_H
	var y: float = measure()
	var room: float = get_viewport_rect().size.y - position.y - BAR_H
	while mode == "forecast" and y + PAD - 4.0 > room and items.size() > 4:
		# In port the Season's small print goes first (it is all on its own panel), the least urgent of it foremost.
		var spare: int = items.rfind_custom(func(it): return it.get("spare", false))
		items.remove_at(spare if spare >= 0 else items.size() - 1)
		y = measure()
	if mode == "build":
		# A card with a lot to say (a Suite) would hang over the shelf: the picture gives up the difference.
		var over: float = position.y + y + PAD - 4.0 - SHELF_Y
		if over > 0.0:
			pic_h = maxf(44.0, PIC_H - over)
			y = measure()
	size = Vector2(W, y + PAD - 4.0)
	queue_redraw()


func measure() -> float:
	# Places every row and the button. Returns where the panel's contents end.
	var y := PAD + 26.0
	if sub != "":
		y += lines_h(sub, W - PAD * 2.0 - 44.0 - (18.0 if sub_cross else 0.0), 14) + 2.0
	y = maxf(y, PAD + 32.0) + GAP
	for it in items:
		match str(it["k"]):
			"pic":
				it["y"] = y
				it["h"] = pic_h
				y += pic_h + GAP
			"row":
				var vw: float = W - PAD - VALUE_X - (70.0 if float(it["bar"]) >= 0.0 else 0.0) - (18.0 if it["x"] else 0.0)
				it["y"] = y
				it["h"] = maxf(20.0, lines_h(str(it["v"]), vw, 14)) + 13.0
				y += float(it["h"])
			"text":
				it["y"] = y + 4.0
				it["h"] = lines_h(str(it["v"]), W - PAD * 2.0, 14) + 10.0
				y += float(it["h"])
	btn_kit.visible = arrange
	if arrange:
		btn_kit.position = Vector2(PAD, y + 4.0)
		y += 40.0
	if act != "":
		btn_act.visible = true
		btn_act.position = Vector2(PAD, y + 4.0)
		y += 40.0 + 4.0
	else:
		btn_act.visible = false
	return y


func _draw() -> void:
	draw_style_box(ShelfButton.box(PANEL, GOLD, 2, 10), Rect2(Vector2.ZERO, size))
	draw_string(ShelfButton.heavy(), Vector2(PAD, PAD + 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0 - 44.0, 20, CREAM)
	if sub != "":
		var sx := PAD
		if sub_cross:
			ShelfButton.cross(self, Vector2(PAD + 5.0, PAD + 37.0), 4.0, sub_col)
			sx += 18.0
		draw_multiline_string(font, Vector2(sx, PAD + 26.0 + font.get_ascent(14)), sub, HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0 - 44.0 - (sx - PAD), 14, -1, sub_col)
	for it in items:
		var y: float = float(it["y"])
		match str(it["k"]):
			"pic":
				var box := Rect2(PAD, y, W - PAD * 2.0, float(it["h"]))
				draw_style_box(ShelfButton.box(Color("c9a56e"), Color("c9a56e"), 0, 4), box)
				var d: Dictionary = g.DEFS[str(it["room"])]
				if it.get("photo") != null:
					draw_texture_rect(it["photo"], box, false)
				else:
					RoomArt.icon(self, str(it["room"]), box.grow(-12), d["color"], d["size"])
			"row":
				draw_rect(Rect2(PAD, y, W - PAD * 2.0, 1), RULE)
				var lfs := 14      # a label a shade too long for its column is set a shade smaller, not cut short
				while lfs > 11 and font.get_string_size(str(it["l"]), HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x > VALUE_X - PAD - 6.0:
					lfs -= 1
				draw_string(font, Vector2(PAD, y + 8.0 + font.get_ascent(14)), str(it["l"]), HORIZONTAL_ALIGNMENT_LEFT, VALUE_X - PAD - 6.0, lfs, SOFT)
				var vx := VALUE_X
				var bar: float = float(it["bar"])
				if bar >= 0.0:
					var br := Rect2(vx, y + 11.0, 62.0, 12.0)
					draw_rect(br, CREAM)
					var colr: Color = Color("2f8f7a")
					if bar < 25.0:
						colr = Color("c0452f")
					elif bar < 50.0:
						colr = Color("c98a2b")
					draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(bar, 0.0, 100.0) / 100.0, br.size.y)), colr)
					draw_rect(br, PANEL.lightened(0.1), false, 2.0)
					vx += 70.0
				if it["x"]:
					ShelfButton.cross(self, Vector2(vx + 5.0, y + 17.0), 4.0, it["c"])
					vx += 18.0
				draw_multiline_string(font, Vector2(vx, y + 8.0 + font.get_ascent(14)), str(it["v"]), HORIZONTAL_ALIGNMENT_LEFT, W - PAD - vx, 14, -1, it["c"])
			"text":
				draw_multiline_string(font, Vector2(PAD, y + font.get_ascent(14)), str(it["v"]), HORIZONTAL_ALIGNMENT_LEFT, W - PAD * 2.0, 14, -1, it.get("c", CREAM.darkened(0.06)))
