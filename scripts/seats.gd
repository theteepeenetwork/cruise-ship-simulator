extends RefCounted
# Cruise Shipulator - lifeboat seats against beds, said plainly.
#
# The law wants a lifeboat seat for everybody aboard, so the ship sells no more tickets
# than it has seats however many beds are built: bookings are the beds that demand
# fills, up to the seats. A bed past the seats is not quite wasted. While demand is
# short it gives the bookings more to fill, and Suite guests are found a seat before
# anybody in a cabin. A port measures the ship by the people she can carry, which is
# the smaller of the two, and never by beds nobody may sell.
# The game (game.gd) owns the rooms, the route and the Dry Dock; the sums and every
# word about seats live here. One of these rides along with the game to remember what
# the tannoy has already said in this stay in port.

const Ports = preload("res://scripts/ports.gd")
const Suites = preload("res://scripts/suites.gd")

const ROW := "Lifeboat seats"

var said := false          # the tannoy has mentioned beds past the seats, this stay in port
var route_said := false    # and a port the ship has outgrown


# ---------------------------------------------------------------- the sums
static func carried(beds: int, seats: int) -> int:
	# The people the ship can carry: what a port measures her by.
	return mini(beds, seats)


static func spare(beds: int, seats: int) -> int:
	# Beds with no lifeboat seat to go with them.
	return maxi(0, beds - seats)


static func beds_of(g, type: String) -> int:
	# The beds one more room of this kind would add.
	if type == "suite":
		return Suites.BEDS
	return int(g.DEFS[type]["cap"]) if type == "cabins" else 0


static func reach(g) -> int:
	# How much too big for a port the ship may be and still call there, at anchor (Tenders, Dry Dock).
	return int(g.refit.value("tender_beds"))


# ---------------------------------------------------------------- the build card
static func card(g, type: String) -> Dictionary:
	# For the card of a Cabin Block or a Suite: the row, whether this one would be a bed too many, and the line that says what that means.
	var beds: int = g.total_beds()
	var seats: int = g.pax_limit()
	var over: bool = beds + beds_of(g, type) > seats
	var out := {"label": ROW, "value": "%d, beds %d" % [seats, beds], "over": over, "note": ""}
	if not over:
		return out
	var sold: int = g.bookings()
	var note := ""
	if type == "suite" and sold >= seats and Suites.fill(g.reputation) > 0.0:
		note = "No spare seat for these beds. Suite guests are seated first, so each one sails in place of a cabin passenger."
	elif sold >= seats:
		note = "No seat for these beds, and every seat is sold already: they would sail empty."
	else:
		note = "No seat for these beds: they sell only when demand is short, as it is now (%d of %d seats booked)." % [sold, seats]
	out["note"] = note + " " + more(g)
	return out


static func more(g) -> String:
	# Where more seats come from, or that they do not.
	if g.refit.is_maxed("lifeboats"):
		return "This hull takes no more lifeboats." if g.refit.capped("lifeboats") else "The yard sells no bigger lifeboats."
	return "Dry Dock has more seats for $%d." % int(g.refit.next_cost("lifeboats"))


# ---------------------------------------------------------------- the tannoy
static func line(beds: int, seats: int, maxed: bool, cost: float) -> String:
	if maxed:
		return "That makes %d beds for %d lifeboat seats, and the yard sells no bigger boats. The law is unmoved by extra pillows." % [beds, seats]
	return "That makes %d beds for %d lifeboat seats. The spare ones sell only when demand is short: Dry Dock has more seats for $%d." % [beds, seats, int(cost)]


func placed(g, type: String, busy: bool) -> void:
	# A room has just been built by hand. Said once in a stay in port, not once a click: beds have passed the
	# seats, or the ship has outgrown a port on the route. `busy` is the tannoy already reading out a goal.
	if busy or g.phase != g.PH_PORT or not g.BERTHS.has(type):
		return
	if not said and g.total_beds() > g.pax_limit():
		said = true
		g.announce_text(line(g.total_beds(), g.pax_limit(), g.refit.is_maxed("lifeboats"), g.refit.next_cost("lifeboats")))
	elif not route_said and route_note(g) != "":
		route_said = true
		g.announce_text(route_note(g))


func home() -> void:
	# Back in port, or a save loaded: a new stay, and the tannoy may say its piece again.
	said = false
	route_said = false


# ---------------------------------------------------------------- notes for the bottom bar
static func quiet_note(g) -> String:
	# For the Cruise button when the Lifeboats are at their largest and there are beds to spare: nothing to buy, so
	# nothing to shout about, but not nothing.
	if spare(g.total_beds(), g.pax_limit()) == 0 or not g.refit.is_maxed("lifeboats"):
		return ""
	return "%d beds and %d lifeboat seats, the most %s. The spare beds sell only when demand is short." % [g.total_beds(), g.pax_limit(), "this hull takes" if g.refit.capped("lifeboats") else "the yard sells"]


static func route_note(g) -> String:
	# A port on the planned route that the ship is now too big for, said before Board has to.
	var id: String = Ports.misfit(g.stops, g.ship_size(), reach(g))
	if id == "":
		return ""
	var p: Dictionary = Ports.get_port(id)
	var most: int = p["max_beds"]
	var t := "%s takes ships carrying up to %d, and yours now carries %d. The route wants another look before you sail." % [p["name"], most, g.ship_size()]
	if g.ship_size() - most <= int(g.refit.value_at("tenders", g.refit.max_level("tenders"))) and not g.refit.is_maxed("tenders"):
		t += " Tenders from Dry Dock would get you in."
	return t


static func forecast_tail(g) -> String:
	# The end of the forecast's one-line summary when beds outrun the seats.
	if g.total_beds() <= g.pax_limit():
		return ""
	if g.refit.is_maxed("lifeboats"):
		return " Lifeboats seat only %d, and %s." % [g.pax_limit(), "this hull takes no more" if g.refit.capped("lifeboats") else "the yard sells none bigger"]
	return " Lifeboats seat only %d: more in Dry Dock." % g.pax_limit()


static func ship_text(beds: int, seats: int) -> String:
	# For the voyage planner's header: what the ship carries, and why if it is not simply her beds.
	if beds <= seats:
		return "Ship carries %d" % beds
	return "Ship carries %d (%d beds, %d lifeboat seats)" % [seats, beds, seats]
