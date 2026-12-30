extends RefCounted
# Cruise Shipulator - how each room looks from above: floor, walls, furniture.
# Everything is drawn with canvas primitives onto whatever CanvasItem is passed in,
# so the same picture serves the deck, the build ghost and the build buttons.
# Coordinates are pixels from the room's top-left corner; a tile is 30 px.

const INK := Color(0.07, 0.1, 0.16)
const WOOD := Color(0.55, 0.36, 0.2)
const WOOD_LIGHT := Color(0.74, 0.54, 0.33)
const STEEL := Color(0.78, 0.82, 0.86)
const WHITE := Color(0.97, 0.97, 0.95)
const GOLD := Color(0.89, 0.69, 0.29)

# Where the people being served are drawn, per room type (pixels from the room corner).
const SEATS := {
	"checkin": [Vector2(30, 46)],
	"cabins": [Vector2(15, 27), Vector2(36, 27), Vector2(57, 27), Vector2(78, 27)],
	"buffet": [Vector2(19, 62), Vector2(53, 62), Vector2(67, 62), Vector2(101, 62)],
	"toilet": [Vector2(17, 30), Vector2(43, 30)],
	"bar": [Vector2(22, 40), Vector2(45, 40), Vector2(68, 40)],
	"theatre": [Vector2(18, 70), Vector2(37, 70), Vector2(56, 70), Vector2(75, 70), Vector2(94, 70), Vector2(113, 70), Vector2(132, 70),
		Vector2(18, 96), Vector2(37, 96), Vector2(56, 96), Vector2(75, 96), Vector2(94, 96), Vector2(113, 96), Vector2(132, 96)],
	"shop": [Vector2(24, 48), Vector2(46, 48)],
	"pool": [Vector2(36, 46), Vector2(62, 40), Vector2(88, 48), Vector2(40, 76), Vector2(66, 80), Vector2(90, 72)],
	"mess": [Vector2(26, 19), Vector2(39, 19), Vector2(52, 19), Vector2(65, 19), Vector2(26, 49), Vector2(39, 49), Vector2(52, 49), Vector2(65, 49)],
	"desk": [Vector2(22, 47), Vector2(40, 47)],
	"boutique": [Vector2(21, 46), Vector2(53, 46), Vector2(85, 46)],
	"casino": [Vector2(20, 52), Vector2(34, 52), Vector2(48, 52), Vector2(64, 32), Vector2(78, 54), Vector2(92, 58), Vector2(106, 54), Vector2(100, 70)],
	"sickbay": [Vector2(16, 27), Vector2(39, 27)],
	"suite": [Vector2(20, 28), Vector2(38, 28)],
	"spa": [Vector2(17, 28), Vector2(40, 28), Vector2(63, 28)],
	"table": [Vector2(44, 30), Vector2(64, 30), Vector2(84, 30), Vector2(104, 30), Vector2(44, 68), Vector2(64, 68), Vector2(84, 68), Vector2(104, 68)],
}
# How the people in a room are posed: sit, bed, swim, hide (behind a cubicle door) or stand.
const POSE := {"cabins": "bed", "buffet": "sit", "toilet": "hide", "bar": "sit", "theatre": "sit",
	"pool": "swim", "mess": "sit", "casino": "sit", "sickbay": "bed", "suite": "bed", "spa": "bed", "table": "sit"}
# Where the steward running the room stands.
const POST := {"checkin": Vector2(30, 17), "buffet": Vector2(108, 30), "bar": Vector2(78, 17), "theatre": Vector2(140, 108),
	"shop": Vector2(81, 40), "boutique": Vector2(111, 38), "casino": Vector2(92, 20), "sickbay": Vector2(72, 44), "spa": Vector2(99, 64), "table": Vector2(136, 62)}

static var _sb := StyleBoxFlat.new()


static func floor_colour(col: Color) -> Color:
	return col.lerp(Color(1, 1, 1), 0.38)


static func wall_colour(col: Color) -> Color:
	return col.darkened(0.55)


static func box(ci: CanvasItem, r: Rect2, col: Color, radius: int = 3, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> void:
	# A rounded rectangle, with an optional outline.
	_sb.bg_color = col
	_sb.set_corner_radius_all(radius)
	_sb.set_border_width_all(bw)
	_sb.border_color = border
	_sb.anti_aliasing = true
	_sb.draw(ci.get_canvas_item(), r)


static func seats(type: String) -> Array:
	return SEATS.get(type, [])


static func seat(type: String, i: int, size: Vector2) -> Vector2:
	# Seat i of a room; anyone beyond the furniture squeezes in along the bottom wall.
	var list: Array = SEATS.get(type, [])
	if i < list.size():
		return list[i]
	var k: int = i - list.size()
	return Vector2(12 + (k % maxi(1, int((size.x - 16) / 11.0))) * 11, size.y - 9)


static func room(ci: CanvasItem, type: String, o: Vector2, size: Vector2, col: Color, door: int) -> void:
	# Floor, walls, a gap for the door, then the furniture.
	var wall: Color = wall_colour(col)
	box(ci, Rect2(o, size), wall, 5)
	box(ci, Rect2(o + Vector2(3, 3), size - Vector2(6, 6)), floor_colour(col), 3)
	var gap: Rect2
	if door == 0:
		gap = Rect2(Vector2(mid_x(o, size) - 9, o.y + size.y - 4), Vector2(18, 4))
	elif door == 1:
		gap = Rect2(Vector2(o.x, mid_y(o, size) - 9), Vector2(4, 18))
	elif door == 2:
		gap = Rect2(Vector2(mid_x(o, size) - 9, o.y), Vector2(18, 4))
	else:
		gap = Rect2(Vector2(o.x + size.x - 4, mid_y(o, size) - 9), Vector2(4, 18))
	ci.draw_rect(gap, floor_colour(col).darkened(0.12))
	furniture(ci, type, o, col)


static func mid_x(o: Vector2, size: Vector2) -> float:
	# The door sits on the tile the game's entry_for() picks: the middle one, rounded down.
	return o.x + (int(size.x / 30.0 / 2.0) + 0.5) * 30.0


static func mid_y(o: Vector2, size: Vector2) -> float:
	return o.y + (int(size.y / 30.0 / 2.0) + 0.5) * 30.0


static func furniture(ci: CanvasItem, type: String, o: Vector2, col: Color) -> void:
	match type:
		"checkin":
			box(ci, Rect2(o + Vector2(8, 24), Vector2(44, 11)), WOOD, 3, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(10, 25), Vector2(40, 3)), WOOD_LIGHT)
			ci.draw_circle(o + Vector2(45, 29), 3.0, GOLD)      # the bell
			ci.draw_circle(o + Vector2(45, 28), 1.0, WHITE)
			box(ci, Rect2(o + Vector2(7, 42), Vector2(10, 12)), Color(0.8, 0.25, 0.25), 2, INK, 1)      # suitcases
			box(ci, Rect2(o + Vector2(43, 44), Vector2(11, 10)), Color(0.25, 0.5, 0.8), 2, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(10, 41), Vector2(4, 2)), INK)
			ci.draw_rect(Rect2(o + Vector2(46, 43), Vector2(5, 2)), INK)
		"cabins":
			for i in 4:
				var b: Vector2 = o + Vector2(6 + i * 21, 18)
				box(ci, Rect2(b, Vector2(18, 35)), WHITE, 3, INK, 1)
				box(ci, Rect2(b + Vector2(1, 14), Vector2(16, 20)), [Color(0.4, 0.55, 0.85), Color(0.85, 0.45, 0.5), Color(0.45, 0.72, 0.55), Color(0.9, 0.7, 0.35)][i], 2)
				ci.draw_rect(Rect2(b + Vector2(1, 14), Vector2(16, 3)), WHITE)
				box(ci, Rect2(b + Vector2(3, 3), Vector2(12, 8)), Color(0.88, 0.9, 0.96), 3)
		"buffet":
			box(ci, Rect2(o + Vector2(8, 18), Vector2(92, 15)), STEEL, 3, INK, 1)
			var dishes := [Color(0.9, 0.3, 0.25), Color(0.95, 0.8, 0.3), Color(0.45, 0.75, 0.35), Color(0.95, 0.6, 0.3), Color(0.8, 0.5, 0.75), Color(0.95, 0.92, 0.8)]
			for i in 6:
				ci.draw_circle(o + Vector2(17 + i * 15, 25.5), 5.0, WHITE)
				ci.draw_circle(o + Vector2(17 + i * 15, 25.5), 3.5, dishes[i])
			for tx in [36.0, 84.0]:
				ci.draw_circle(o + Vector2(tx, 62), 11.0, INK)
				ci.draw_circle(o + Vector2(tx, 62), 10.0, WHITE)
				ci.draw_circle(o + Vector2(tx - 4, 62), 2.6, Color(0.9, 0.85, 0.7))
				ci.draw_circle(o + Vector2(tx + 4, 62), 2.6, Color(0.9, 0.85, 0.7))
		"toilet":
			for y in 4:
				for x in 4:
					if (x + y) % 2 == 0:
						ci.draw_rect(Rect2(o + Vector2(4 + x * 13, 16 + y * 10), Vector2(13, 10)), Color(1, 1, 1, 0.35))
			for i in 2:
				var c: Vector2 = o + Vector2(6 + i * 26, 16)
				ci.draw_rect(Rect2(c, Vector2(22, 2)), INK)
				ci.draw_rect(Rect2(c, Vector2(2, 30)), INK)
				ci.draw_rect(Rect2(c + Vector2(20, 0), Vector2(2, 30)), INK)
				box(ci, Rect2(c + Vector2(6, 3), Vector2(10, 5)), WHITE, 2, INK, 1)
				ci.draw_circle(c + Vector2(11, 14), 5.5, INK)
				ci.draw_circle(c + Vector2(11, 14), 4.5, WHITE)
				ci.draw_circle(c + Vector2(11, 14.5), 2.5, Color(0.7, 0.88, 0.95))
		"bar":
			ci.draw_rect(Rect2(o + Vector2(8, 15), Vector2(60, 5)), INK)
			var bottles := [Color(0.3, 0.7, 0.35), Color(0.9, 0.75, 0.3), Color(0.8, 0.3, 0.3), Color(0.4, 0.6, 0.9), Color(0.9, 0.5, 0.2), Color(0.85, 0.85, 0.9), Color(0.6, 0.3, 0.6), Color(0.3, 0.7, 0.35), Color(0.9, 0.75, 0.3)]
			for i in 9:
				ci.draw_rect(Rect2(o + Vector2(11 + i * 6.2, 12), Vector2(3, 6)), bottles[i])
			box(ci, Rect2(o + Vector2(8, 24), Vector2(74, 10)), WOOD, 4, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(11, 25), Vector2(68, 3)), WOOD_LIGHT)
			for sx in [22.0, 45.0, 68.0]:
				ci.draw_circle(o + Vector2(sx, 40), 6.0, INK)
				ci.draw_circle(o + Vector2(sx, 40), 5.0, Color(0.75, 0.2, 0.25))
			# a cocktail on the counter
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(54, 26), o + Vector2(62, 26), o + Vector2(58, 31)]), Color(0.95, 0.5, 0.6))
		"theatre":
			box(ci, Rect2(o + Vector2(10, 16), Vector2(130, 34)), WOOD_LIGHT, 4, INK, 1)
			for i in 9:
				ci.draw_line(o + Vector2(12 + i * 15.8, 18), o + Vector2(12 + i * 15.8, 48), WOOD, 1.0)
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(10, 16), o + Vector2(34, 16), o + Vector2(20, 28), o + Vector2(16, 50), o + Vector2(10, 50)]), Color(0.75, 0.12, 0.18))
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(140, 16), o + Vector2(116, 16), o + Vector2(130, 28), o + Vector2(134, 50), o + Vector2(140, 50)]), Color(0.75, 0.12, 0.18))
			ci.draw_rect(Rect2(o + Vector2(10, 14), Vector2(130, 4)), Color(0.55, 0.08, 0.14))
			for i in 7:
				ci.draw_circle(o + Vector2(24 + i * 17, 52), 2.0, GOLD)      # footlights
			for row in 2:
				for i in 7:
					box(ci, Rect2(o + Vector2(11 + i * 19, 62 + row * 26), Vector2(14, 16)), Color(0.5, 0.12, 0.2), 3, INK, 1)
					ci.draw_rect(Rect2(o + Vector2(13 + i * 19, 74 + row * 26), Vector2(10, 3)), Color(0.35, 0.07, 0.13))
		"shop":
			box(ci, Rect2(o + Vector2(8, 16), Vector2(52, 12)), WOOD_LIGHT, 2, INK, 1)
			var gifts := [Color(0.9, 0.3, 0.3), Color(0.3, 0.6, 0.9), Color(0.95, 0.6, 0.75), Color(0.4, 0.75, 0.45), Color(0.95, 0.85, 0.4), Color(0.6, 0.4, 0.8)]
			for i in 6:
				ci.draw_rect(Rect2(o + Vector2(11 + i * 8, 18), Vector2(6, 8)), gifts[i])
				ci.draw_rect(Rect2(o + Vector2(13.5 + i * 8, 18), Vector2(1, 8)), WHITE)
			box(ci, Rect2(o + Vector2(66, 28), Vector2(9, 24)), WOOD, 2, INK, 1)
			box(ci, Rect2(o + Vector2(67, 31), Vector2(7, 7)), Color(0.25, 0.28, 0.33), 1)      # the till
			# a rack of postcards and a teddy
			ci.draw_circle(o + Vector2(14, 40), 4.0, Color(0.7, 0.5, 0.3))
			ci.draw_circle(o + Vector2(11, 36), 1.8, Color(0.7, 0.5, 0.3))
			ci.draw_circle(o + Vector2(17, 36), 1.8, Color(0.7, 0.5, 0.3))
			ci.draw_circle(o + Vector2(14, 34.5), 2.8, Color(0.76, 0.56, 0.36))
		"pool":
			for y in 4:
				for x in 4:
					if (x + y) % 2 == 0:
						ci.draw_rect(Rect2(o + Vector2(4 + x * 28, 16 + y * 25), Vector2(28, 25)), Color(1, 1, 1, 0.3))
			box(ci, Rect2(o + Vector2(12, 20), Vector2(96, 78)), WHITE, 14, INK, 1)
			box(ci, Rect2(o + Vector2(16, 24), Vector2(88, 70)), Color(0.2, 0.68, 0.92), 11)
			box(ci, Rect2(o + Vector2(20, 28), Vector2(80, 30)), Color(0.36, 0.78, 0.96), 9)
			ci.draw_rect(Rect2(o + Vector2(100, 34), Vector2(8, 2)), STEEL)      # ladder
			ci.draw_rect(Rect2(o + Vector2(100, 40), Vector2(8, 2)), STEEL)
			for lx in [14.0, 42.0]:
				box(ci, Rect2(o + Vector2(lx, 102), Vector2(24, 11)), Color(0.98, 0.85, 0.35), 3, INK, 1)
				ci.draw_rect(Rect2(o + Vector2(lx + 17, 103), Vector2(1, 9)), INK)
			ci.draw_circle(o + Vector2(92, 106), 9.0, INK)      # parasol
			for k in 6:
				var a0: float = k * TAU / 6.0
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(92, 106), o + Vector2(92, 106) + Vector2(cos(a0), sin(a0)) * 8.0, o + Vector2(92, 106) + Vector2(cos(a0 + TAU / 6.0), sin(a0 + TAU / 6.0)) * 8.0]),
					Color(0.92, 0.3, 0.3) if k % 2 == 0 else WHITE)
		"mess":
			box(ci, Rect2(o + Vector2(20, 26), Vector2(52, 16)), WOOD_LIGHT, 3, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(20, 21), Vector2(52, 3)), WOOD)
			ci.draw_rect(Rect2(o + Vector2(20, 44), Vector2(52, 3)), WOOD)
			for i in 4:
				ci.draw_circle(o + Vector2(28 + i * 12, 34), 2.6, WHITE)
				ci.draw_circle(o + Vector2(28 + i * 12, 34), 1.6, Color(0.45, 0.28, 0.15))
			box(ci, Rect2(o + Vector2(76, 22), Vector2(9, 13)), STEEL, 2, INK, 1)      # tea urn
			ci.draw_circle(o + Vector2(80.5, 37), 1.5, Color(0.8, 0.2, 0.2))
		"desk":
			box(ci, Rect2(o + Vector2(8, 28), Vector2(44, 10)), Color(0.2, 0.55, 0.5), 3, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(10, 29), Vector2(40, 3)), Color(0.45, 0.82, 0.72))
			# a poster of somewhere sunnier
			box(ci, Rect2(o + Vector2(9, 15), Vector2(20, 11)), Color(0.55, 0.85, 0.95), 1, INK, 1)
			ci.draw_circle(o + Vector2(24, 19), 2.5, Color(1, 0.85, 0.3))
			ci.draw_rect(Rect2(o + Vector2(10, 23), Vector2(18, 2)), Color(0.95, 0.85, 0.55))
			ci.draw_line(o + Vector2(15, 24), o + Vector2(16, 18), WOOD, 1.2)
			ci.draw_circle(o + Vector2(16, 18), 2.2, Color(0.25, 0.65, 0.35))
			ci.draw_circle(o + Vector2(44, 21), 4.5, Color(0.3, 0.55, 0.9))      # globe
			ci.draw_arc(o + Vector2(44, 21), 2.5, 0.5, 3.0, 6, Color(0.35, 0.75, 0.4), 2.0)
		"boutique":
			for i in 3:
				var c2: Vector2 = o + Vector2(10 + i * 28, 18)
				box(ci, Rect2(c2, Vector2(22, 15)), Color(0.85, 0.95, 1.0, 0.9), 2, GOLD, 1)
				ci.draw_rect(Rect2(c2 + Vector2(4, 4), Vector2(3, 8)), [Color(0.5, 0.25, 0.1), Color(0.85, 0.3, 0.5), Color(0.3, 0.6, 0.35)][i])
				ci.draw_rect(Rect2(c2 + Vector2(10, 6), Vector2(4, 6)), [Color(0.9, 0.75, 0.3), Color(0.6, 0.4, 0.85), Color(0.9, 0.8, 0.5)][i])
				ci.draw_circle(c2 + Vector2(18, 10), 1.8, GOLD)
			box(ci, Rect2(o + Vector2(96, 24), Vector2(9, 26)), Color(0.35, 0.2, 0.3), 2, GOLD, 1)
			ci.draw_rect(Rect2(o + Vector2(8, 52), Vector2(84, 2)), GOLD)      # the velvet rope
		"casino":
			box(ci, Rect2(o + Vector2(8, 18), Vector2(48, 26)), Color(0.12, 0.45, 0.25), 6, WOOD, 2)
			ci.draw_circle(o + Vector2(22, 31), 9.0, WOOD)
			ci.draw_circle(o + Vector2(22, 31), 7.5, INK)
			for k in 8:
				var a1: float = k * TAU / 8.0
				ci.draw_line(o + Vector2(22, 31), o + Vector2(22, 31) + Vector2(cos(a1), sin(a1)) * 7.0, Color(0.8, 0.15, 0.15) if k % 2 == 0 else WHITE, 1.5)
			ci.draw_circle(o + Vector2(22, 31), 2.0, GOLD)
			for k in 3:
				ci.draw_rect(Rect2(o + Vector2(36 + k * 6, 24), Vector2(4, 4)), [Color(0.8, 0.15, 0.15), INK, Color(0.8, 0.15, 0.15)][k])
				ci.draw_rect(Rect2(o + Vector2(36 + k * 6, 32), Vector2(4, 4)), [INK, Color(0.8, 0.15, 0.15), INK][k])
			ci.draw_circle(o + Vector2(92, 36), 17.0, WOOD)      # card table
			ci.draw_circle(o + Vector2(92, 36), 15.0, Color(0.12, 0.45, 0.25))
			ci.draw_rect(Rect2(o + Vector2(70, 18), Vector2(44, 16)), floor_colour(col))
			ci.draw_rect(Rect2(o + Vector2(75, 33), Vector2(34, 2)), WOOD)
			for k in 3:
				ci.draw_rect(Rect2(o + Vector2(82 + k * 8, 40), Vector2(5, 7)), WHITE)
			for k in 3:
				box(ci, Rect2(o + Vector2(60 + k * 13, 70), Vector2(11, 15)), Color(0.75, 0.15, 0.2), 2, INK, 1)      # one-armed bandits
				ci.draw_rect(Rect2(o + Vector2(62 + k * 13, 73), Vector2(7, 4)), WHITE)
		"sickbay":
			# two beds with mint blankets, a red cross on the wall, the nurse's desk and a trolley of remedies
			for i in 2:
				var sb: Vector2 = o + Vector2(7 + i * 23, 18)
				box(ci, Rect2(sb, Vector2(18, 35)), WHITE, 3, INK, 1)
				box(ci, Rect2(sb + Vector2(1, 14), Vector2(16, 20)), Color(0.55, 0.86, 0.76), 2)
				ci.draw_rect(Rect2(sb + Vector2(1, 14), Vector2(16, 3)), WHITE)
				box(ci, Rect2(sb + Vector2(3, 3), Vector2(12, 8)), Color(0.88, 0.94, 0.96), 3)
				ci.draw_rect(Rect2(sb + Vector2(5, 26), Vector2(8, 2)), Color(0.4, 0.74, 0.64))      # a tucked-in fold
			box(ci, Rect2(o + Vector2(58, 15), Vector2(26, 19)), WHITE, 3, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(68.5, 18), Vector2(5, 13)), Color(0.86, 0.16, 0.18))
			ci.draw_rect(Rect2(o + Vector2(64.5, 22), Vector2(13, 5)), Color(0.86, 0.16, 0.18))
			box(ci, Rect2(o + Vector2(54, 37), Vector2(10, 16)), STEEL, 2, INK, 1)      # the trolley
			ci.draw_rect(Rect2(o + Vector2(56, 39), Vector2(2, 4)), Color(0.9, 0.5, 0.2))
			ci.draw_rect(Rect2(o + Vector2(59, 39), Vector2(2, 4)), Color(0.4, 0.6, 0.9))
			ci.draw_circle(o + Vector2(59, 48), 2.2, WHITE)
			ci.draw_circle(o + Vector2(59, 48), 1.2, Color(0.95, 0.6, 0.75))
			box(ci, Rect2(o + Vector2(79, 38), Vector2(6, 15)), WOOD_LIGHT, 2, INK, 1)      # clipboard rack
			ci.draw_rect(Rect2(o + Vector2(80.5, 41), Vector2(3, 1)), INK)
			ci.draw_rect(Rect2(o + Vector2(80.5, 44), Vector2(3, 1)), INK)
			ci.draw_rect(Rect2(o + Vector2(80.5, 47), Vector2(3, 1)), INK)
		"suite":
			# posher than a Cabin Block: gold trim round the walls, a rug, one big bed, a pot plant, and something on ice
			ci.draw_rect(Rect2(o + Vector2(5, 15), Vector2(80, 40)), GOLD, false, 1.0)
			box(ci, Rect2(o + Vector2(7, 40), Vector2(46, 14)), Color(0.62, 0.16, 0.24), 3, GOLD, 1)      # the rug the bed stands on
			box(ci, Rect2(o + Vector2(9, 17), Vector2(40, 34)), WHITE, 4, INK, 1)      # the bed: one, and wide
			box(ci, Rect2(o + Vector2(9, 17), Vector2(40, 5)), WOOD, 3, INK, 1)      # with a headboard
			ci.draw_rect(Rect2(o + Vector2(12, 18), Vector2(34, 1)), GOLD)
			box(ci, Rect2(o + Vector2(10, 33), Vector2(38, 17)), Color(0.48, 0.24, 0.62), 3)      # a plum counterpane
			ci.draw_rect(Rect2(o + Vector2(10, 33), Vector2(38, 3)), WHITE)
			ci.draw_rect(Rect2(o + Vector2(10, 44), Vector2(38, 2)), GOLD)
			box(ci, Rect2(o + Vector2(13, 23), Vector2(15, 8)), Color(0.9, 0.92, 0.98), 3)      # two plump pillows
			box(ci, Rect2(o + Vector2(30, 23), Vector2(15, 8)), Color(0.9, 0.92, 0.98), 3)
			# the pot plant
			box(ci, Rect2(o + Vector2(72, 25), Vector2(10, 8)), Color(0.78, 0.42, 0.26), 2, INK, 1)
			ci.draw_circle(o + Vector2(77, 21), 5.5, INK)
			ci.draw_circle(o + Vector2(77, 21), 4.6, Color(0.26, 0.62, 0.34))
			ci.draw_circle(o + Vector2(74.5, 19.5), 2.4, Color(0.4, 0.76, 0.44))
			ci.draw_circle(o + Vector2(79.5, 22.5), 2.0, Color(0.4, 0.76, 0.44))
			# a little table, with something on ice
			ci.draw_circle(o + Vector2(66, 44), 7.5, INK)
			ci.draw_circle(o + Vector2(66, 44), 6.5, GOLD)
			ci.draw_circle(o + Vector2(66, 44), 5.0, WHITE)
			box(ci, Rect2(o + Vector2(62.5, 41), Vector2(5, 6)), STEEL, 1, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(64, 37.5), Vector2(2, 4)), Color(0.2, 0.5, 0.3))
			ci.draw_circle(o + Vector2(70, 45.5), 1.3, Color(0.98, 0.9, 0.55))
			box(ci, Rect2(o + Vector2(76, 39), Vector2(8, 11)), Color(0.48, 0.24, 0.62), 3, GOLD, 1)      # and an armchair to drink it in
		"spa":
			# three couches with warm towels, a hot tub that bubbles, bamboo in a pot, candles, and a plate of cucumber
			for y in 3:
				for x in 4:
					if (x + y) % 2 == 0:
						ci.draw_rect(Rect2(o + Vector2(4 + x * 28, 15 + y * 24), Vector2(28, 24)), Color(1, 1, 1, 0.22))
			for i in 3:
				var cb: Vector2 = o + Vector2(8 + i * 23, 18)
				box(ci, Rect2(cb, Vector2(18, 36)), WOOD_LIGHT, 3, INK, 1)
				box(ci, Rect2(cb + Vector2(1.5, 1.5), Vector2(15, 33)), WHITE, 2)
				box(ci, Rect2(cb + Vector2(1.5, 16), Vector2(15, 18.5)), [Color(0.56, 0.84, 0.8), Color(0.96, 0.74, 0.8), Color(0.98, 0.86, 0.56)][i], 2)
				ci.draw_rect(Rect2(cb + Vector2(1.5, 16), Vector2(15, 2.5)), WHITE)
				box(ci, Rect2(cb + Vector2(4, 4), Vector2(10, 7)), Color(0.9, 0.9, 0.98), 3)
			ci.draw_circle(o + Vector2(97, 36), 17.0, INK)      # the hot tub
			ci.draw_circle(o + Vector2(97, 36), 16.0, WOOD)
			ci.draw_circle(o + Vector2(97, 36), 12.5, Color(0.3, 0.74, 0.86))
			ci.draw_circle(o + Vector2(94, 33), 7.0, Color(0.46, 0.84, 0.92))
			for bub in [Vector2(92, 31), Vector2(101, 34), Vector2(96, 41), Vector2(103, 41), Vector2(90, 39)]:
				ci.draw_circle(o + bub, 1.6, WHITE)
			for k in 4:      # the staves of the tub
				var a2: float = k * TAU / 4.0 + 0.4
				ci.draw_line(o + Vector2(97, 36) + Vector2(cos(a2), sin(a2)) * 13.0, o + Vector2(97, 36) + Vector2(cos(a2), sin(a2)) * 16.0, INK, 1.0)
			box(ci, Rect2(o + Vector2(84, 70), Vector2(28, 10)), WOOD, 3, INK, 1)      # the desk, where the bill is presented
			ci.draw_rect(Rect2(o + Vector2(86, 71), Vector2(24, 3)), WOOD_LIGHT)
			ci.draw_circle(o + Vector2(90, 75.5), 2.2, GOLD)
			box(ci, Rect2(o + Vector2(8, 70), Vector2(11, 9)), Color(0.78, 0.42, 0.26), 2, INK, 1)      # bamboo, in a pot
			for k in 3:
				ci.draw_line(o + Vector2(11 + k * 2.5, 70), o + Vector2(9.5 + k * 3.5, 59), Color(0.3, 0.62, 0.3), 1.6)
				ci.draw_circle(o + Vector2(9.5 + k * 3.5, 59), 2.2, Color(0.42, 0.76, 0.42))
			for k in 3:      # rolled towels, stacked
				ci.draw_circle(o + Vector2(27 + k * 7, 76), 3.4, INK)
				ci.draw_circle(o + Vector2(27 + k * 7, 76), 2.6, WHITE)
				ci.draw_circle(o + Vector2(27 + k * 7, 76), 0.9, Color(0.56, 0.84, 0.8))
			ci.draw_circle(o + Vector2(30.5, 70.5), 3.4, INK)
			ci.draw_circle(o + Vector2(30.5, 70.5), 2.6, WHITE)
			ci.draw_circle(o + Vector2(37.5, 70.5), 3.4, INK)
			ci.draw_circle(o + Vector2(37.5, 70.5), 2.6, WHITE)
			for k in 2:      # candles
				ci.draw_rect(Rect2(o + Vector2(52 + k * 6, 60), Vector2(3, 5)), WHITE)
				ci.draw_circle(o + Vector2(53.5 + k * 6, 58.5), 1.5, Color(1.0, 0.72, 0.25))
			ci.draw_circle(o + Vector2(56, 74), 5.5, INK)      # cucumber, sliced
			ci.draw_circle(o + Vector2(56, 74), 4.6, WHITE)
			for cu in [Vector2(54.4, 73), Vector2(57.8, 73.4), Vector2(56, 76)]:
				ci.draw_circle(o + cu, 1.7, Color(0.36, 0.66, 0.3))
				ci.draw_circle(o + cu, 0.9, Color(0.78, 0.92, 0.66))
		"table":
			# a long table under a white cloth, eight chairs, candles, a cloche, the Captain at the head of it and a ship's wheel on the wall
			ci.draw_rect(Rect2(o + Vector2(6, 16), Vector2(138, 68)), GOLD, false, 1.0)
			box(ci, Rect2(o + Vector2(26, 34), Vector2(98, 32)), Color(0.5, 0.12, 0.2), 6)      # the carpet it stands on
			for i in 4:
				for row in 2:
					box(ci, Rect2(o + Vector2(37 + i * 20, 22 + row * 42), Vector2(14, 12)), Color(0.62, 0.16, 0.24), 3, INK, 1)
					ci.draw_rect(Rect2(o + Vector2(39 + i * 20, (23 if row == 0 else 71) + 0.0), Vector2(10, 2)), GOLD)
			box(ci, Rect2(o + Vector2(30, 37), Vector2(90, 26)), INK, 9)
			box(ci, Rect2(o + Vector2(31, 38), Vector2(88, 24)), WHITE, 8)
			ci.draw_rect(Rect2(o + Vector2(38, 49.5), Vector2(74, 1)), Color(0.86, 0.84, 0.78))      # the crease in the cloth
			for i in 4:
				for row in 2:
					var pl: Vector2 = o + Vector2(44 + i * 20, 43 + row * 14)
					ci.draw_circle(pl, 3.6, Color(0.8, 0.8, 0.84))
					ci.draw_circle(pl, 2.8, WHITE)
					ci.draw_circle(pl, 1.4, [Color(0.86, 0.42, 0.3), Color(0.5, 0.72, 0.36), Color(0.94, 0.78, 0.36), Color(0.78, 0.5, 0.66)][(i + row) % 4])
			for cx in [54.0, 94.0]:      # candles
				ci.draw_rect(Rect2(o + Vector2(cx - 1, 47), Vector2(2, 6)), GOLD)
				ci.draw_circle(o + Vector2(cx, 46), 1.6, Color(1.0, 0.76, 0.28))
			ci.draw_circle(o + Vector2(74, 50), 5.0, INK)      # something under a cloche
			ci.draw_circle(o + Vector2(74, 50), 4.2, STEEL)
			ci.draw_circle(o + Vector2(72.8, 48.8), 1.4, WHITE)
			ci.draw_circle(o + Vector2(74, 50), 1.0, INK)
			# the Captain, at the head of the table, mid-anecdote
			box(ci, Rect2(o + Vector2(11, 42), Vector2(14, 16)), Color(0.12, 0.18, 0.36), 4, INK, 1)
			ci.draw_rect(Rect2(o + Vector2(12, 44), Vector2(3, 1.5)), GOLD)
			ci.draw_rect(Rect2(o + Vector2(21, 44), Vector2(3, 1.5)), GOLD)
			ci.draw_rect(Rect2(o + Vector2(12, 54), Vector2(3, 1.5)), GOLD)
			ci.draw_rect(Rect2(o + Vector2(21, 54), Vector2(3, 1.5)), GOLD)
			ci.draw_circle(o + Vector2(18, 50), 5.2, INK)
			ci.draw_circle(o + Vector2(18, 50), 4.4, WHITE)      # the cap, from above
			ci.draw_circle(o + Vector2(18, 50), 2.2, Color(0.12, 0.18, 0.36))
			ci.draw_circle(o + Vector2(20.6, 50), 1.2, GOLD)
			# a ship's wheel on the wall, in case anybody forgets where they are
			ci.draw_circle(o + Vector2(134, 28), 8.0, INK)
			ci.draw_circle(o + Vector2(134, 28), 7.0, WOOD)
			ci.draw_circle(o + Vector2(134, 28), 4.8, floor_colour(col))
			for k in 8:
				var a3: float = k * TAU / 8.0
				ci.draw_line(o + Vector2(134, 28), o + Vector2(134, 28) + Vector2(cos(a3), sin(a3)) * 9.5, WOOD, 1.4)
			ci.draw_circle(o + Vector2(134, 28), 2.0, GOLD)
			box(ci, Rect2(o + Vector2(128, 70), Vector2(14, 10)), WOOD_LIGHT, 2, INK, 1)      # the sideboard, with the decanter
			ci.draw_rect(Rect2(o + Vector2(131, 72), Vector2(3, 5)), Color(0.6, 0.16, 0.22))
			ci.draw_circle(o + Vector2(138, 75), 1.6, STEEL)
		_:
			pass


static func icon(ci: CanvasItem, type: String, r: Rect2, col: Color, size_tiles: Vector2i) -> void:
	# A miniature of the room, shrunk to fit a button.
	var full := Vector2(size_tiles) * 30.0
	var s: float = minf(r.size.x / full.x, r.size.y / full.y)
	var at: Vector2 = r.position + (r.size - full * s) / 2.0
	ci.draw_set_transform(at, 0.0, Vector2(s, s))
	room(ci, type, Vector2.ZERO, full, col, 0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
