extends RefCounted
# The furniture, one separate piece at a time, and the recipes that say which pieces stand where in each room.
#
# A piece is a small mesh that faces +z, its middle on the floor at (0, 0). It carries its own seats: where somebody
# using it is drawn, which way they face, and how (stand, sit, bed, swim or hide). A room is a list of pieces, so a room
# is only as full as its furniture. Units are squares; a recipe counts from the room's top left corner.

const Kit = preload("res://scripts/kit3d.gd")
const WHITE := "fbf9f6"
const GOLD := "e0a64e"
const WOOD := "a8683a"
const DARK := "7c4a26"
const STEEL := "c9ccd8"
const QUILT := ["3f78d8", "e2617a", "4fae7c", "f0ad3a"]

# piece -> [[x, height, z, facing in degrees, pose], ...]
const SEATS := {
	"checkin": [[0.0, 0.0, 0.62, 180, "stand"]],
	"bed0": [[0.0, 0.3, 0.02, 0, "bed"]], "bed1": [[0.0, 0.3, 0.02, 0, "bed"]], "bed2": [[0.0, 0.3, 0.02, 0, "bed"]], "bed3": [[0.0, 0.3, 0.02, 0, "bed"]],
	"diner": [[-0.52, 0.0, 0.0, 90, "sit"], [0.52, 0.0, 0.0, -90, "sit"]],
	"cubicle": [[0.0, 0.0, 0.0, 0, "hide"]],
	"stool": [[0.0, 0.17, 0.0, 180, "sit"]],
	"stall": [[0.0, 0.02, 0.0, 180, "sit"]],
	"shelves": [[-0.4, 0.0, 0.62, 180, "stand"], [0.35, 0.0, 0.62, 180, "stand"]],
	"pool": [[-0.75, -0.02, -0.5, 60, "swim"], [0.1, -0.02, -0.75, 200, "swim"], [0.95, -0.02, -0.4, 300, "swim"], [-0.65, -0.02, 0.5, 30, "swim"], [0.2, -0.02, 0.6, 330, "swim"], [1.0, -0.02, 0.45, 250, "swim"]],
	"plunge": [[-0.3, -0.02, -0.25, 60, "swim"], [0.3, -0.02, 0.25, 240, "swim"]],
	"messtable": [[-0.66, 0.0, -0.44, 0, "sit"], [-0.22, 0.0, -0.44, 0, "sit"], [0.22, 0.0, -0.44, 0, "sit"], [0.66, 0.0, -0.44, 0, "sit"],
		[-0.66, 0.0, 0.44, 180, "sit"], [-0.22, 0.0, 0.44, 180, "sit"], [0.22, 0.0, 0.44, 180, "sit"], [0.66, 0.0, 0.44, 180, "sit"]],
	"tourdesk": [[-0.3, 0.0, 0.55, 180, "stand"], [0.32, 0.0, 0.55, 180, "stand"]],
	"cabinet": [[0.0, 0.0, 0.56, 180, "stand"]],
	"roulette": [[-0.5, 0.0, 0.72, 180, "stand"], [0.0, 0.0, 0.76, 180, "stand"], [0.5, 0.0, 0.72, 180, "stand"]],
	"cards": [[-0.6, 0.0, 0.1, 90, "sit"], [-0.24, 0.0, 0.6, 160, "sit"], [0.3, 0.0, 0.58, 200, "sit"], [0.62, 0.0, 0.08, 270, "sit"]],
	"slot": [[0.0, 0.0, 0.42, 180, "stand"]],
	"sickbed": [[0.0, 0.34, 0.02, 0, "bed"]],
	"double": [[-0.25, 0.32, 0.02, 0, "bed"], [0.27, 0.32, 0.02, 0, "bed"]],
	"couch": [[0.0, 0.36, 0.02, 0, "bed"]],
	"captains": [[-1.0, 0.0, -0.62, 0, "sit"], [-0.33, 0.0, -0.62, 0, "sit"], [0.33, 0.0, -0.62, 0, "sit"], [1.0, 0.0, -0.62, 0, "sit"],
		[-1.0, 0.0, 0.62, 180, "sit"], [-0.33, 0.0, 0.62, 180, "sit"], [0.33, 0.0, 0.62, 180, "sit"], [1.0, 0.0, 0.62, 180, "sit"]],
}
# piece -> where whoever works it stands: [x, z, facing]
const POSTS := {"checkin": [0.0, -0.42, 0], "hotplate": [0.0, -0.42, 0], "barback": [0.75, 0.42, 0], "till": [0.0, -0.4, 0], "spadesk": [0.0, -0.4, 0],
	"cards": [0.0, -0.62, 0], "nursedesk": [0.0, -0.36, 0], "wings": [0.0, 0.0, -30], "sideboard": [-0.2, 0.42, 0]}

# room -> [[piece, x, z, turned by], ...], in the order the seats fill
const ROOMS := {
	"checkin": [["checkin", 1.0, 0.92, 0], ["cases", 0.36, 1.6, 20], ["sign_key", 1.0, 0.1, 0]],
	"cabins": [["bed0", 0.42, 0.82, 0], ["bed1", 1.12, 0.82, 0], ["bed2", 1.88, 0.82, 0], ["bed3", 2.58, 0.82, 0], ["locker", 1.5, 0.3, 0], ["sign_bed", 1.5, 0.1, 0]],
	"buffet": [["diner", 1.05, 2.1, 0], ["diner", 2.85, 2.1, 0], ["hotplate", 1.7, 0.98, 0], ["plant", 3.66, 0.4, 0], ["sign_food", 0.5, 0.1, 0]],
	"toilet": [["cubicle", 0.52, 0.55, 0], ["cubicle", 1.46, 0.55, 0], ["basin", 0.24, 1.6, 90], ["sign_loo", 1.0, 0.1, 0]],
	"bar": [["stool", 0.62, 1.5, 0], ["stool", 1.35, 1.5, 0], ["stool", 2.08, 1.5, 0], ["barback", 1.35, 0.3, 0], ["bartop", 1.35, 1.1, 0], ["sign_glass", 2.7, 0.1, 0]],
	"theatre": [["stage", 2.5, 1.05, 0], ["stall", 0.55, 2.5, 0], ["stall", 1.2, 2.5, 0], ["stall", 1.85, 2.5, 0], ["stall", 2.5, 2.5, 0], ["stall", 3.15, 2.5, 0], ["stall", 3.8, 2.5, 0], ["stall", 4.45, 2.5, 0],
		["stall", 0.55, 3.3, 0], ["stall", 1.2, 3.3, 0], ["stall", 1.85, 3.3, 0], ["stall", 2.5, 3.3, 0], ["stall", 3.15, 3.3, 0], ["stall", 3.8, 3.3, 0], ["stall", 4.45, 3.3, 0], ["wings", 4.7, 1.95, 0]],
	"shop": [["shelves", 1.0, 0.42, 0], ["till", 2.45, 0.98, 0], ["teddies", 0.45, 1.55, 0], ["postcards", 2.7, 1.6, 0], ["sign_bag", 2.2, 0.1, 0]],
	"pool": [["pool", 2.0, 1.62, 0], ["lounger", 0.6, 3.5, 90], ["lounger", 1.85, 3.5, 90], ["parasol", 2.75, 3.52, 0], ["plant", 3.62, 3.6, 0]],
	"mess": [["messtable", 1.35, 1.0, 0], ["urn", 2.62, 0.5, 0], ["sign_mug", 1.4, 0.1, 0]],
	"desk": [["tourdesk", 1.0, 0.95, 0], ["globe", 1.68, 0.34, 0], ["sign_palm", 0.8, 0.1, 0]],
	"boutique": [["cabinet", 0.7, 0.62, 0], ["cabinet", 1.65, 0.62, 0], ["cabinet", 2.6, 0.62, 0], ["till", 3.5, 0.98, 0], ["scent", 0.4, 1.6, 0], ["sign_gem", 3.45, 0.1, 0]],
	"casino": [["roulette", 1.0, 0.95, 0], ["cards", 3.05, 0.95, 0], ["slot", 1.8, 2.3, 0], ["slot", 2.3, 2.3, 0], ["slot", 2.8, 2.3, 0], ["sign_dice", 2.0, 0.1, 0]],
	"sickbay": [["sickbed", 0.42, 0.86, 0], ["sickbed", 1.2, 0.86, 0], ["screen", 0.81, 0.8, 0], ["nursedesk", 2.35, 0.86, 0], ["trolley", 1.78, 1.5, 0], ["sign_cross", 2.3, 0.1, 0]],
	"suite": [["double", 0.82, 0.86, 0], ["ice", 1.95, 1.4, 0], ["armchair", 2.5, 1.4, -45], ["plant", 2.66, 0.36, 0], ["lamp", 1.7, 0.32, 0], ["sign_crown", 2.05, 0.1, 0]],
	"spa": [["couch", 0.5, 0.88, 0], ["couch", 1.3, 0.88, 0], ["couch", 2.1, 0.88, 0], ["hottub", 3.25, 0.98, 0], ["spadesk", 3.2, 2.5, 0], ["towels", 1.2, 2.55, 0], ["plant", 0.36, 2.55, 0], ["candles", 2.05, 2.5, 0], ["sign_lotus", 2.0, 0.1, 0]],
	"table": [["captains", 2.45, 1.5, 0], ["captain", 0.52, 1.5, 90], ["sideboard", 4.5, 0.5, 0], ["plant", 0.4, 0.4, 0], ["lamp", 4.7, 2.6, 0], ["sign_wheel", 2.5, 0.1, 0]],
}
# room -> [walls inside, the panelling along the bottom of them, kind of floor, its colour]. Floors: scripts/deck.gdshader.
const LOOK := {
	"checkin": ["cfe0f7", "3f6fb5", 1, "dfe9f7"], "cabins": ["e9c79a", "9a6238", 2, "6d4a9c"], "buffet": ["fbdcae", "d0602f", 1, "fbe6c4"],
	"toilet": ["c4ecf0", "4aa9bd", 1, "eef9fb"], "bar": ["8e3346", "4a1c26", 0, "a8683a"], "theatre": ["8a2a68", "4d1440", 2, "7a1230"],
	"shop": ["fff0b8", "e0a02f", 0, "e8c088"], "pool": ["ffffff", "4a9be0", 1, "f4f6f4"], "mess": ["cdd9bd", "6f8556", 1, "dfe4d2"],
	"desk": ["bfeadd", "2f9d86", 0, "e6c792"], "boutique": ["ffdcec", "c8659a", 3, "f2c4da"], "casino": ["1f6a44", "123f2a", 2, "a01c2c"],
	"sickbay": ["f2fbf8", "5fc9ae", 1, "e4f7f0"], "suite": ["f1dfb4", "8a5a2e", 2, "46307e"], "spa": ["dcd2f2", "7f6cb8", 1, "f0ebfb"], "table": ["2f4a86", "1c2c56", 2, "8c1c34"],
}


static var meshes := {}      # piece -> its mesh, made once


static func mesh(piece: String) -> ArrayMesh:
	if not meshes.has(piece):
		var k := Kit.new()
		draw(k, piece)
		meshes[piece] = k.mesh()
	return meshes[piece]


static func turned(at: Vector2, by: float, local: Vector2) -> Vector2:
	return at + local.rotated(-deg_to_rad(by))


static func seats(kit: Array) -> Array:
	# Every seat among some furniture: [x, height, z, facing, pose], counted from the room's corner.
	var out: Array = []
	for it in kit:
		for s in SEATS.get(it[0], []):
			var p: Vector2 = turned(Vector2(it[1], it[2]), it[3], Vector2(s[0], s[2]))
			out.append([p.x, s[1], p.y, float(s[3]) + float(it[3]), s[4]])
	return out


static func post(kit: Array) -> Array:
	# Where whoever runs the room stands: [x, z, facing], or nothing.
	for it in kit:
		if POSTS.has(it[0]):
			var s: Array = POSTS[it[0]]
			var p: Vector2 = turned(Vector2(it[1], it[2]), it[3], Vector2(s[0], s[1]))
			return [p.x, p.y, float(s[2]) + float(it[3])]
	return []


static func with_sign(type: String, kit: Array, size: Vector2i, door: int, gap: int) -> Array:
	# Furniture laid out by hand, and the room's sign on the back wall: in the middle, or beside the door if that is there.
	for it in ROOMS[type]:
		if it[0].begins_with("sign_"):
			var x: float = size.x * 0.5
			if door == 2 and absf(x - gap - 0.5) < 0.85:
				x = gap + 1.4 if gap + 2 <= size.x else gap - 0.4
			return kit + [[it[0], x, 0.1, 0]]
	return kit


static func draw(k: Kit, piece: String) -> void:
	if piece.begins_with("sign_"):
		sign_board(k, piece.trim_prefix("sign_"))
		return
	if piece.begins_with("bed"):
		bed(k, QUILT[int(piece.right(1))])
		return
	match piece:
		"checkin":
			k.box(Vector3(0, 0, 0), Vector3(1.5, 0.5, 0.36), "2f5fa8", 0.05)
			k.box(Vector3(0, 0.12, 0.17), Vector3(1.3, 0.12, 0.05), GOLD, 0.01)
			k.box(Vector3(0, 0.49, 0), Vector3(1.6, 0.07, 0.46), WHITE, 0.03)
			k.box(Vector3(-0.42, 0.55, 0), Vector3(0.3, 0.24, 0.05), "2b2b38", 0.02, Vector3(-12, 0, 0))
			k.post(Vector3(0.45, 0.55, 0.05), 0.02, 0.085, 0.07, GOLD)
		"cases":
			for c in [[-0.05, 0.0, 0.0, "c8423a", 0.36], [0.02, 0.28, 0.0, "3f78d8", 0.3], [0.0, 0.5, 0.0, "f0ad3a", 0.24]]:
				k.box(Vector3(c[0], c[1], c[2]), Vector3(c[4], 0.26 - c[1] * 0.12, 0.22), c[3], 0.04)
		"locker":
			k.box(Vector3(0, 0, 0), Vector3(0.2, 0.38, 0.24), DARK, 0.02)
			k.post(Vector3(0, 0.38, 0), 0.02, 0.05, 0.12, GOLD)
			k.post(Vector3(0, 0.47, 0), 0.06, 0.12, 0.15, "ffeeb0", 0.02)
		"diner":
			k.post(Vector3.ZERO, 0.05, 0.16, 0.4, DARK)
			k.post(Vector3(0, 0.28, 0), 0.34, 0.36, 0.14, "ffffff", 0.03)
			for s in [-1.0, 1.0]:
				k.post(Vector3(s * 0.16, 0.42, 0.04), 0.1, 0.08, 0.025, "dfe9f5", 0.01)
				k.ball(Vector3(s * 0.16, 0.46, 0.04), Vector3(0.065, 0.045, 0.065), "f4a03c" if s < 0 else "e8412f")
				chair(k, Vector3(s * 0.55, 0, 0), -90.0 * s, "c2452f")
			k.post(Vector3(0, 0.42, -0.12), 0.045, 0.035, 0.12, "8ed3f0", 0.01)
		"hotplate":
			k.box(Vector3(0, 0, 0), Vector3(2.9, 0.42, 0.5), WOOD, 0.04)
			k.box(Vector3(0, 0.41, 0), Vector3(3.0, 0.07, 0.62), "eef1f6", 0.03)
			var food := [["e8412f", "f4a03c"], ["f7d154", "fff3c0"], ["5cb74f", "e8412f"], ["b5622b", "d98a45"], ["f29ab0", "fff0f4"]]
			for i in 5:
				var x: float = -1.12 + i * 0.56
				k.box(Vector3(x, 0.46, 0), Vector3(0.46, 0.05, 0.44), "9aa3b8", 0.02)
				for j in 6:
					k.ball(Vector3(x - 0.13 + (j % 3) * 0.13, 0.53, -0.08 + int(j / 3.0) * 0.17), Vector3(0.075, 0.06, 0.08), food[i][j % 2])
			for s in [-1.42, 1.42]:
				k.tube(Vector3(s, 0.48, -0.2), Vector3(s, 1.02, -0.2), 0.02, STEEL)
			k.tube(Vector3(-1.42, 1.02, -0.2), Vector3(1.42, 1.02, -0.2), 0.02, STEEL)
			for i in 4:
				k.post(Vector3(-0.96 + i * 0.64, 0.86, -0.18), 0.04, 0.12, 0.13, "ffdf8a", 0.02)
		"cubicle":
			for s in [-0.42, 0.42]:
				k.box(Vector3(s, 0, 0.02), Vector3(0.06, 0.86, 0.94), "f7fbfc", 0.02)
			k.box(Vector3(0, 0.06, 0.46), Vector3(0.76, 0.74, 0.05), "3fb0c4", 0.02)
			k.ball(Vector3(0.25, 0.42, 0.5), Vector3.ONE * 0.04, GOLD)
			k.box(Vector3(0, 0.1, -0.34), Vector3(0.32, 0.4, 0.14), "ffffff", 0.03)
			k.post(Vector3(0, 0, -0.1), 0.17, 0.11, 0.26, "ffffff", 0.03)
			k.post(Vector3(0, 0.25, -0.1), 0.175, 0.175, 0.035, "ffffff", 0.01)
		"basin":
			k.post(Vector3.ZERO, 0.06, 0.09, 0.34, "ffffff")
			k.box(Vector3(0, 0.33, 0), Vector3(0.4, 0.12, 0.3), "ffffff", 0.05)
			k.ball(Vector3(0, 0.44, 0.01), Vector3(0.14, 0.02, 0.1), "7cc8ea")
			k.tube(Vector3(0, 0.44, -0.12), Vector3(0, 0.55, -0.06), 0.02, STEEL)
		"stool":
			k.post(Vector3.ZERO, 0.04, 0.13, 0.05, STEEL)
			k.post(Vector3.ZERO, 0.03, 0.03, 0.4, STEEL)
			k.post(Vector3(0, 0.38, 0), 0.17, 0.16, 0.09, "e8413b", 0.03)
		"barback":
			k.box(Vector3(0, 0, -0.06), Vector3(2.4, 1.0, 0.2), DARK, 0.03)
			for row in 2:
				k.box(Vector3(0, 0.42 + row * 0.3, 0.09), Vector3(2.3, 0.035, 0.16), GOLD, 0.01)
				for i in 9:
					var col: String = ["3fae5a", "f0b93a", "d64545", "4f8fe8", "f07a2a", "e8edf5", "a04fb0"][(i * 3 + row) % 7]
					k.post(Vector3(-1.0 + i * 0.25, 0.45 + row * 0.3, 0.09), 0.045, 0.055, 0.14, col, 0.02)
					k.post(Vector3(-1.0 + i * 0.25, 0.58 + row * 0.3, 0.09), 0.02, 0.025, 0.08, col, 0.005)
		"bartop":
			k.box(Vector3(0, 0, 0), Vector3(2.3, 0.52, 0.32), "7a2434", 0.05)
			for i in 7:
				k.box(Vector3(-0.96 + i * 0.32, 0.06, 0.16), Vector3(0.2, 0.36, 0.03), "96303f", 0.01)
			k.box(Vector3(0, 0.51, 0), Vector3(2.44, 0.07, 0.44), "d99a56", 0.03)
			k.tube(Vector3(-1.1, 0.12, 0.26), Vector3(1.1, 0.12, 0.26), 0.022, GOLD)
			for x in [-0.6, 0.28]:
				k.post(Vector3(x, 0.58, 0.02), 0.09, 0.015, 0.1, "ff8fb0", 0.005)
				k.ball(Vector3(x + 0.05, 0.69, 0.02), Vector3.ONE * 0.03, "e8412f")
		"stage":
			k.box(Vector3(0, 0, 0), Vector3(4.6, 0.26, 1.5), "c98a4b", 0.03)
			k.box(Vector3(0, 0.06, 0.74), Vector3(4.6, 0.14, 0.05), "7a1230", 0.01)
			for i in 11:
				k.ball(Vector3(-2.1 + i * 0.42, 0.29, 0.68), Vector3(0.06, 0.05, 0.05), "ffe28a")
			for s in [-1.0, 1.0]:
				for i in 5:
					k.post(Vector3(s * (2.24 - i * 0.16), 0.22, -0.52 - i * 0.03), 0.1, 0.12, 0.98 + i * 0.02, "c8203c" if i % 2 else "a81530", 0.03)
				k.post(Vector3(s * 1.95, 0.7, -0.5), 0.17, 0.17, 0.06, GOLD, 0.02)
			k.box(Vector3(0, 0.22, -0.66), Vector3(3.2, 0.9, 0.06), "3a2060", 0.02)
			for p in [[-1.0, 0.8], [-0.5, 0.95], [0.1, 0.78], [0.7, 0.98], [1.15, 0.7]]:
				k.ball(Vector3(p[0], p[1], -0.62), Vector3(0.05, 0.05, 0.02), "ffe28a")
			for i in 9:
				k.ball(Vector3(-2.0 + i * 0.5, 1.16, -0.52), Vector3(0.3, 0.16, 0.1), "c8203c")
		"stall":
			k.box(Vector3(0, 0.0, 0.02), Vector3(0.42, 0.22, 0.38), "5a0f24", 0.05)
			k.box(Vector3(0, 0.2, 0.0), Vector3(0.4, 0.09, 0.38), "d0304a", 0.04)
			k.box(Vector3(0, 0.12, 0.22), Vector3(0.44, 0.4, 0.1), "b0203a", 0.05)
			for s in [-0.24, 0.24]:
				k.box(Vector3(s, 0.1, 0.02), Vector3(0.06, 0.26, 0.38), GOLD, 0.02)
		"wings":
			k.box(Vector3(0.12, 0, -0.32), Vector3(0.3, 0.34, 0.26), "2b2b38", 0.03)
		"shelves":
			k.box(Vector3(0, 0, -0.14), Vector3(1.6, 0.9, 0.12), WOOD, 0.02)
			for row in 3:
				k.box(Vector3(0, 0.12 + row * 0.27, 0.0), Vector3(1.56, 0.035, 0.26), "e8c088", 0.01)
				for i in 7:
					var c: String = ["e8413b", "3f8fe8", "ff9ac0", "4fb86a", "ffd83d", "9a62d0", "ff8a1f"][(i * 2 + row * 3) % 7]
					if (i + row) % 2:
						k.box(Vector3(-0.66 + i * 0.22, 0.155 + row * 0.27, 0.0), Vector3(0.14, 0.15, 0.14), c, 0.02)
					else:
						k.ball(Vector3(-0.66 + i * 0.22, 0.225 + row * 0.27, 0.0), Vector3(0.075, 0.085, 0.075), c)
		"till":
			k.box(Vector3(0, 0, 0), Vector3(0.8, 0.46, 0.34), WOOD, 0.04)
			k.box(Vector3(0, 0.45, 0), Vector3(0.88, 0.06, 0.42), WHITE, 0.02)
			k.box(Vector3(-0.1, 0.51, 0.0), Vector3(0.28, 0.14, 0.24), "3b3f52", 0.03)
			k.box(Vector3(-0.1, 0.62, -0.05), Vector3(0.24, 0.13, 0.05), "7be0a0", 0.01, Vector3(-15, 0, 0))
		"teddies":
			for t in [[0.0, 0.0, 1.0, "b57a3c"], [0.26, 0.1, 0.7, "e8a0b8"]]:
				var z: float = t[2]
				var o := Vector3(t[0], 0, t[1])
				k.ball(o + Vector3(0, 0.15, 0) * z, Vector3(0.14, 0.15, 0.12) * z, t[3])
				k.ball(o + Vector3(0, 0.37, 0) * z, Vector3(0.12, 0.11, 0.11) * z, t[3])
				for s in [-1.0, 1.0]:
					k.ball(o + Vector3(s * 0.09, 0.47, 0) * z, Vector3.ONE * 0.045 * z, t[3])
					k.ball(o + Vector3(s * 0.11, 0.05, 0.12) * z, Vector3.ONE * 0.06 * z, t[3])
		"postcards":
			k.post(Vector3.ZERO, 0.03, 0.14, 0.04, STEEL)
			k.tube(Vector3.ZERO, Vector3(0, 0.85, 0), 0.02, STEEL)
			for i in 9:
				var a: float = i * TAU / 3 + 0.5
				k.box(Vector3(sin(a) * 0.1, 0.24 + int(i / 3.0) * 0.21, cos(a) * 0.1), Vector3(0.18, 0.15, 0.025), ["7cc8ea", "ffd83d", "ff9ac0", "4fb86a"][i % 4], 0.01, Vector3(0, rad_to_deg(a), 0))
		"pool":
			for s in [[Vector3(0, 0, -1.27), Vector3(3.5, 0.2, 0.24)], [Vector3(0, 0, 1.27), Vector3(3.5, 0.2, 0.24)], [Vector3(-1.63, 0, 0), Vector3(0.24, 0.2, 2.7)], [Vector3(1.63, 0, 0), Vector3(0.24, 0.2, 2.7)]]:
				k.box(s[0], s[1], "ffffff", 0.06)
			for i in 9:
				for z in [-1.27, 1.27]:
					k.box(Vector3(-1.44 + i * 0.36, 0.18, z), Vector3(0.2, 0.03, 0.25), "4a9be0", 0.01)
			for i in 6:
				for x in [-1.63, 1.63]:
					k.box(Vector3(x, 0.18, -0.9 + i * 0.36), Vector3(0.25, 0.03, 0.2), "4a9be0", 0.01)
			for z in [-0.17, 0.17]:
				k.tube(Vector3(1.4, 0.08, z), Vector3(1.5, 0.5, z), 0.024, "dfe3ee")
				k.tube(Vector3(1.5, 0.5, z), Vector3(1.76, 0.44, z), 0.024, "dfe3ee")
				k.tube(Vector3(1.76, 0.44, z), Vector3(1.8, 0.0, z), 0.024, "dfe3ee")
			k.ball(Vector3(-0.2, 0.27, 0.05), Vector3.ONE * 0.17, "ffffff")
			k.ball(Vector3(-0.2, 0.27, 0.05), Vector3(0.175, 0.175, 0.08), "e8412f", Vector3(0, 45, 0))
		"plunge":
			for s in [[Vector3(0, 0, -0.74), Vector3(1.7, 0.2, 0.22)], [Vector3(0, 0, 0.74), Vector3(1.7, 0.2, 0.22)], [Vector3(-0.74, 0, 0), Vector3(0.22, 0.2, 1.7)], [Vector3(0.74, 0, 0), Vector3(0.22, 0.2, 1.7)]]:
				k.box(s[0], s[1], "ffffff", 0.06)
			for i in 4:
				for e in [-0.74, 0.74]:
					k.box(Vector3(-0.54 + i * 0.36, 0.18, e), Vector3(0.2, 0.03, 0.23), "4a9be0", 0.01)
					k.box(Vector3(e, 0.18, -0.54 + i * 0.36), Vector3(0.23, 0.03, 0.2), "4a9be0", 0.01)
		"lounger":
			lounger(k)
		"parasol", "parasol_b":
			parasol(k, "e8413b" if piece == "parasol" else "2f6fd0")
		"plant":
			plant(k)
		"messtable":
			k.box(Vector3(0, 0.32, 0), Vector3(1.8, 0.07, 0.42), "e8c088", 0.03)
			for s in [-0.7, 0.7]:
				k.box(Vector3(s, 0, 0), Vector3(0.1, 0.34, 0.34), WOOD, 0.03)
			for z in [-0.44, 0.44]:
				k.box(Vector3(0, 0.17, z), Vector3(1.8, 0.07, 0.22), WOOD, 0.03)
				for s in [-0.7, 0.7]:
					k.box(Vector3(s, 0, z), Vector3(0.08, 0.18, 0.18), DARK, 0.02)
			for i in 4:
				k.post(Vector3(-0.66 + i * 0.44, 0.39, 0.06 if i % 2 else -0.08), 0.05, 0.045, 0.09, ["ffffff", "f0ad3a", "3f8fe8", "ffffff"][i], 0.01)
		"urn":
			k.box(Vector3(0, 0, 0), Vector3(0.5, 0.42, 0.4), "6f8556", 0.03)
			k.post(Vector3(0, 0.42, 0), 0.14, 0.15, 0.34, STEEL, 0.03)
			k.ball(Vector3(0, 0.78, 0), Vector3(0.05, 0.04, 0.05), "2b2b38")
			k.tube(Vector3(0, 0.5, 0.14), Vector3(0, 0.5, 0.22), 0.025, "d64545")
		"tourdesk":
			k.box(Vector3(0, 0, 0), Vector3(1.4, 0.46, 0.34), "2f9d86", 0.05)
			k.box(Vector3(0, 0.45, 0), Vector3(1.5, 0.06, 0.42), "e8fff6", 0.02)
			for i in 3:
				k.box(Vector3(-0.44 + i * 0.4, 0.51, 0.02), Vector3(0.22, 0.16, 0.05), ["ffd83d", "7cc8ea", "ff9ac0"][i], 0.01, Vector3(-18, 0, 0))
		"globe":
			k.post(Vector3.ZERO, 0.03, 0.14, 0.05, DARK)
			k.tube(Vector3.ZERO, Vector3(0, 0.4, 0), 0.025, GOLD)
			k.ball(Vector3(0, 0.6, 0), Vector3.ONE * 0.2, "3f8fe8")
			for g in [[0.06, 0.66, 0.15], [-0.1, 0.55, 0.13], [0.1, 0.5, 0.12]]:
				k.ball(Vector3(g[0], g[1], g[2]), Vector3(0.09, 0.07, 0.05), "5cb74f")
			k.ring(Vector3(0, 0.6, 0), 0.23, 0.014, GOLD, Vector3(80, 0, 25))
		"cabinet":
			k.box(Vector3(0, 0, 0), Vector3(0.76, 0.34, 0.36), "f7c6dc", 0.03)
			k.box(Vector3(0, 0.33, 0), Vector3(0.8, 0.04, 0.4), GOLD, 0.01)
			for s in [-0.37, 0.37]:
				for z in [-0.17, 0.17]:
					k.tube(Vector3(s, 0.36, z), Vector3(s, 0.74, z), 0.014, GOLD)
			k.box(Vector3(0, 0.74, 0), Vector3(0.8, 0.035, 0.4), GOLD, 0.01)
			k.post(Vector3(-0.2, 0.37, 0), 0.05, 0.07, 0.17, "9a5ad0", 0.02)
			k.ball(Vector3(-0.2, 0.58, 0), Vector3.ONE * 0.045, GOLD)
			k.box(Vector3(0.04, 0.37, 0), Vector3(0.16, 0.2, 0.1), "d9284a", 0.03)
			k.ring(Vector3(0.25, 0.44, 0), 0.06, 0.02, "f0b93a", Vector3(70, 0, 0))
		"scent":
			k.post(Vector3.ZERO, 0.2, 0.22, 0.36, "ffffff", 0.03)
			for i in 5:
				var a2: float = i * TAU / 5
				k.post(Vector3(cos(a2) * 0.11, 0.36, sin(a2) * 0.11), 0.03, 0.045, 0.12, ["ff9ac0", "9a5ad0", "f0b93a", "7cc8ea", "ff7a5a"][i], 0.01)
		"roulette":
			k.box(Vector3(0, 0, 0), Vector3(1.3, 0.34, 0.6), DARK, 0.06)
			k.box(Vector3(0, 0.33, 0), Vector3(1.6, 0.09, 0.8), "8a5228", 0.04)
			k.box(Vector3(0, 0.4, 0), Vector3(1.48, 0.03, 0.68), "1f8a4f", 0.01)
			k.post(Vector3(-0.44, 0.41, 0), 0.27, 0.24, 0.07, "8a5228", 0.02)
			for i in 12:
				var a3: float = i * TAU / 12
				k.box(Vector3(-0.44 + cos(a3) * 0.18, 0.475, sin(a3) * 0.18), Vector3(0.08, 0.012, 0.08), "d9284a" if i % 2 else "241d2b", 0.004, Vector3(0, -rad_to_deg(a3), 0))
			k.post(Vector3(-0.44, 0.47, 0), 0.02, 0.05, 0.09, GOLD)
			for i in 8:
				k.box(Vector3(0.06 + (i % 4) * 0.16, 0.425, -0.12 + int(i / 4.0) * 0.24), Vector3(0.11, 0.012, 0.16), "d9284a" if (i + int(i / 4.0)) % 2 else "241d2b", 0.004)
			for i in 3:
				k.post(Vector3(0.1 + i * 0.2, 0.44, 0.02), 0.045, 0.045, 0.05 + i * 0.03, ["ffd83d", "3f8fe8", "ffffff"][i], 0.005)
		"cards":
			k.post(Vector3.ZERO, 0.08, 0.24, 0.36, DARK)
			k.post(Vector3(0, 0.33, 0), 0.52, 0.5, 0.09, "8a5228", 0.03)
			k.post(Vector3(0, 0.405, 0), 0.45, 0.45, 0.025, "1f8a4f", 0.005)
			for i in 4:
				k.box(Vector3(-0.24 + i * 0.16, 0.43, 0.16 - absf(i - 1.5) * 0.06), Vector3(0.1, 0.01, 0.14), "ffffff", 0.003, Vector3(0, (1.5 - i) * 14, 0))
			for i in 3:
				k.post(Vector3(-0.1 + i * 0.1, 0.43, -0.12), 0.04, 0.04, 0.04 + i * 0.03, ["d9284a", "ffd83d", "3f8fe8"][i], 0.005)
			for s in [[-0.6, 0.1], [-0.24, 0.6], [0.3, 0.58], [0.62, 0.08]]:
				k.post(Vector3(s[0], 0, s[1]), 0.16, 0.13, 0.27, "d9284a", 0.03)
		"slot":
			k.box(Vector3(0, 0, 0), Vector3(0.42, 0.44, 0.34), "a01c2c", 0.04)
			k.box(Vector3(0, 0.42, -0.04), Vector3(0.42, 0.46, 0.26), "e8413b", 0.06)
			k.box(Vector3(0, 0.54, 0.085), Vector3(0.32, 0.16, 0.03), "ffffff", 0.01)
			for i in 3:
				k.ball(Vector3(-0.1 + i * 0.1, 0.62, 0.1), Vector3(0.038, 0.045, 0.02), ["f0b93a", "e8413b", "5cb74f"][i])
			k.ball(Vector3(0, 0.92, -0.04), Vector3(0.14, 0.09, 0.1), "ffd83d")
			k.tube(Vector3(0.23, 0.5, 0), Vector3(0.27, 0.74, 0.02), 0.018, STEEL)
			k.ball(Vector3(0.27, 0.78, 0.02), Vector3.ONE * 0.045, "241d2b")
		"sickbed":
			k.box(Vector3(0, 0.12, 0), Vector3(0.56, 0.1, 1.14), "ffffff", 0.03)
			k.box(Vector3(0, 0.2, 0), Vector3(0.52, 0.14, 1.1), "ffffff", 0.05)
			k.box(Vector3(0, 0.225, 0.2), Vector3(0.57, 0.14, 0.7), "62cdb2", 0.05)
			k.box(Vector3(0, 0.32, -0.38), Vector3(0.38, 0.1, 0.24), "ffffff", 0.05)
			for z in [-0.56, 0.56]:
				k.tube(Vector3(-0.27, 0.1, z), Vector3(-0.27, 0.56, z), 0.022, STEEL)
				k.tube(Vector3(0.27, 0.1, z), Vector3(0.27, 0.56, z), 0.022, STEEL)
				k.tube(Vector3(-0.27, 0.56, z), Vector3(0.27, 0.56, z), 0.022, STEEL)
		"screen":
			for i in 3:
				k.box(Vector3(0.03 if i % 2 else -0.03, 0.08, -0.36 + i * 0.34), Vector3(0.03, 0.72, 0.33), "bdf0e2", 0.01, Vector3(0, 12 if i % 2 else -12, 0))
		"nursedesk":
			k.box(Vector3(0, 0, 0), Vector3(0.8, 0.42, 0.34), "ffffff", 0.04)
			k.box(Vector3(0, 0.41, 0), Vector3(0.88, 0.05, 0.42), "5fc9ae", 0.02)
			k.box(Vector3(-0.2, 0.46, 0), Vector3(0.24, 0.03, 0.2), "ffffff", 0.005)
			k.box(Vector3(0.2, 0.14, 0.17), Vector3(0.05, 0.18, 0.02), "e02838", 0.005)
			k.box(Vector3(0.2, 0.205, 0.17), Vector3(0.18, 0.05, 0.02), "e02838", 0.005)
		"trolley":
			for y in [0.12, 0.38]:
				k.box(Vector3(0, y, 0), Vector3(0.4, 0.035, 0.28), STEEL, 0.01)
			for s in [-0.18, 0.18]:
				for z in [-0.12, 0.12]:
					k.tube(Vector3(s, 0.02, z), Vector3(s, 0.42, z), 0.014, STEEL)
			for i in 3:
				k.post(Vector3(-0.11 + i * 0.11, 0.415, 0), 0.03, 0.04, 0.12 + (i % 2) * 0.04, ["f07a2a", "4f8fe8", "ff9ac0"][i], 0.01)
		"double":
			k.box(Vector3(0, 0, -0.6), Vector3(1.22, 0.76, 0.12), DARK, 0.05)
			k.box(Vector3(0, 0.12, -0.53), Vector3(1.06, 0.5, 0.05), "b06fd8", 0.04)
			k.box(Vector3(0, 0, 0), Vector3(1.16, 0.2, 1.16), DARK, 0.04)
			k.box(Vector3(0, 0.17, 0), Vector3(1.1, 0.16, 1.1), "ffffff", 0.06)
			k.box(Vector3(0, 0.21, 0.22), Vector3(1.18, 0.15, 0.72), "7638a0", 0.06)
			k.box(Vector3(0, 0.225, 0.44), Vector3(1.19, 0.145, 0.1), "f0b93a", 0.04)
			for s in [-0.27, 0.27]:
				k.box(Vector3(s, 0.31, -0.37), Vector3(0.42, 0.12, 0.26), "ffffff", 0.055)
		"ice":
			k.post(Vector3.ZERO, 0.04, 0.15, 0.36, GOLD)
			k.post(Vector3(0, 0.35, 0), 0.24, 0.23, 0.04, "ffffff", 0.01)
			k.post(Vector3(-0.05, 0.39, 0), 0.1, 0.075, 0.15, STEEL, 0.02)
			k.tube(Vector3(-0.05, 0.45, 0), Vector3(0.0, 0.7, 0.0), 0.035, "2f7a48")
			k.post(Vector3(0.13, 0.39, 0.08), 0.03, 0.02, 0.12, "ffe9a8", 0.005)
		"armchair":
			k.box(Vector3(0, 0.02, 0), Vector3(0.5, 0.24, 0.46), "7638a0", 0.07)
			k.box(Vector3(0, 0.1, -0.2), Vector3(0.52, 0.5, 0.14), "8a48b8", 0.06)
			for s in [-0.24, 0.24]:
				k.box(Vector3(s, 0.08, 0.02), Vector3(0.12, 0.32, 0.44), "8a48b8", 0.05)
		"lamp":
			k.post(Vector3.ZERO, 0.03, 0.13, 0.06, GOLD)
			k.tube(Vector3(0, 0.05, 0), Vector3(0, 0.72, 0), 0.022, GOLD)
			k.post(Vector3(0, 0.66, 0), 0.1, 0.19, 0.24, "ffe9a8", 0.02)
		"couch":
			k.box(Vector3(0, 0.1, 0), Vector3(0.52, 0.14, 1.14), "d8a468", 0.04)
			for z in [-0.4, 0.4]:
				k.box(Vector3(0, 0, z), Vector3(0.4, 0.12, 0.12), WOOD, 0.03)
			k.box(Vector3(0, 0.23, 0), Vector3(0.54, 0.12, 1.14), "ffffff", 0.05)
			k.box(Vector3(0, 0.25, 0.24), Vector3(0.57, 0.12, 0.6), "8fd8cc", 0.05)
			k.box(Vector3(0, 0.34, -0.42), Vector3(0.34, 0.09, 0.2), "ffffff", 0.045)
		"hottub":
			k.post(Vector3.ZERO, 0.62, 0.6, 0.38, "b5733c", 0.03)
			for y in [0.08, 0.27]:
				k.post(Vector3(0, y, 0), 0.63, 0.63, 0.04, GOLD, 0.01)
			k.post(Vector3(0, 0.36, 0), 0.53, 0.53, 0.035, "4cc3e0", 0.005)
			for i in 11:
				var a4: float = i * 2.4
				k.ball(Vector3(cos(a4) * 0.04 * (i + 2), 0.41, sin(a4) * 0.04 * (i + 2)), Vector3.ONE * (0.045 + 0.02 * (i % 3)), "f2fdff")
		"spadesk":
			k.box(Vector3(0, 0, 0), Vector3(1.0, 0.44, 0.32), "9a83cf", 0.05)
			k.box(Vector3(0, 0.43, 0), Vector3(1.08, 0.05, 0.4), "f6f1ff", 0.02)
			k.post(Vector3(0.3, 0.48, 0), 0.02, 0.075, 0.06, GOLD)
			k.post(Vector3(-0.25, 0.48, 0), 0.11, 0.09, 0.03, "ffffff", 0.01)
			k.ball(Vector3(-0.25, 0.52, 0), Vector3(0.07, 0.03, 0.07), "7fc45a")
		"towels":
			for t2 in [[-0.17, 0.09], [0.0, 0.09], [0.17, 0.09], [-0.085, 0.235], [0.085, 0.235], [0.0, 0.38]]:
				k.tube(Vector3(t2[0], t2[1], -0.14), Vector3(t2[0], t2[1], 0.14), 0.085, "8fd8cc" if t2[1] > 0.2 else "ffffff")
		"candles":
			k.post(Vector3.ZERO, 0.2, 0.22, 0.2, "ffffff", 0.03)
			for c2 in [[-0.08, 0.0, 0.16], [0.07, 0.05, 0.11], [0.03, -0.09, 0.2]]:
				k.post(Vector3(c2[0], 0.2, c2[1]), 0.035, 0.035, c2[2], "fff4dc", 0.01)
				k.ball(Vector3(c2[0], 0.23 + c2[2], c2[1]), Vector3(0.02, 0.045, 0.02), "ffb02a")
		"captains":
			k.box(Vector3(0, 0.03, 0), Vector3(2.7, 0.3, 0.62), "f4eee2", 0.08)
			k.box(Vector3(0, 0.31, 0), Vector3(2.8, 0.08, 0.74), "ffffff", 0.04)
			for i in 4:
				for z in [-0.24, 0.24]:
					k.post(Vector3(-1.0 + i * 0.667, 0.385, z), 0.1, 0.08, 0.02, "f0b93a", 0.005)
					k.ball(Vector3(-1.0 + i * 0.667, 0.42, z), Vector3(0.055, 0.035, 0.055), ["d9704a", "7fc45a", "f4c04a", "c86a9a"][i])
				chair(k, Vector3(-1.0 + i * 0.667, 0, -0.62), 0.0, "9a1f38")
				chair(k, Vector3(-1.0 + i * 0.667, 0, 0.62), 180.0, "9a1f38")
			k.ball(Vector3(0, 0.42, 0), Vector3(0.16, 0.13, 0.13), STEEL)
			k.ball(Vector3(0, 0.56, 0), Vector3.ONE * 0.03, GOLD)
			for s in [-0.66, 0.66]:
				k.tube(Vector3(s, 0.38, 0), Vector3(s, 0.6, 0), 0.02, GOLD)
				for e in [-0.1, 0.1]:
					k.tube(Vector3(s + e, 0.55, 0), Vector3(s + e, 0.68, 0), 0.018, "fff4dc")
					k.ball(Vector3(s + e, 0.73, 0), Vector3(0.022, 0.045, 0.022), "ffb02a")
				k.tube(Vector3(s - 0.1, 0.55, 0), Vector3(s + 0.1, 0.55, 0), 0.015, GOLD)
		"captain":
			chair(k, Vector3(0, 0, -0.04), 0.0, "f0b93a")
			var was: Transform3D = k.base
			k.base = was * Transform3D(Basis.from_scale(Vector3.ONE * 1.14), Vector3.ZERO)
			load("res://scripts/people3d.gd").person(k, "officer", "sit")
			k.base = was
		"sideboard":
			k.box(Vector3(0, 0, 0), Vector3(0.7, 0.44, 0.34), DARK, 0.03)
			k.box(Vector3(0, 0.43, 0), Vector3(0.78, 0.05, 0.4), GOLD, 0.01)
			k.post(Vector3(-0.16, 0.48, 0), 0.03, 0.09, 0.2, "a8283c", 0.02)
			k.post(Vector3(0.12, 0.48, 0), 0.05, 0.02, 0.13, "dff2fb", 0.01)
		"bench":
			k.box(Vector3(0, 0.17, 0), Vector3(1.1, 0.07, 0.34), WOOD, 0.03)
			k.box(Vector3(0, 0.26, -0.17), Vector3(1.1, 0.2, 0.06), WOOD, 0.03)
			for s in [-0.42, 0.42]:
				k.box(Vector3(s, 0, 0), Vector3(0.08, 0.18, 0.3), WHITE, 0.02)


static func bed(k: Kit, quilt: String) -> void:
	k.box(Vector3(0, 0, -0.62), Vector3(0.6, 0.62, 0.1), "8a5228", 0.05)
	k.box(Vector3(0, 0, 0), Vector3(0.56, 0.2, 1.16), WOOD, 0.04)
	k.box(Vector3(0, 0.17, 0), Vector3(0.52, 0.14, 1.12), "ffffff", 0.06)
	k.box(Vector3(0, 0.21, 0.22), Vector3(0.57, 0.14, 0.72), quilt, 0.06)
	k.box(Vector3(0, 0.225, -0.14), Vector3(0.57, 0.14, 0.12), "ffffff", 0.05)
	k.box(Vector3(0, 0.29, -0.38), Vector3(0.4, 0.12, 0.26), "ffffff", 0.055)


static func chair(k: Kit, at: Vector3, rot: float, col: String) -> void:
	var was: Transform3D = k.base
	k.base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(rot)), at)
	k.box(Vector3(0, 0.2, 0), Vector3(0.36, 0.08, 0.34), col, 0.03)
	k.box(Vector3(0, 0.22, -0.18), Vector3(0.36, 0.42, 0.07), WOOD, 0.03)
	for s in [-0.14, 0.14]:
		for z in [-0.13, 0.13]:
			k.tube(Vector3(s, 0, z), Vector3(s, 0.22, z), 0.02, DARK)
	k.base = was


static func lounger(k: Kit) -> void:
	k.box(Vector3(0, 0.17, 0.16), Vector3(0.52, 0.06, 0.92), "9a6238", 0.02)
	k.box(Vector3(0, 0.215, 0.16), Vector3(0.46, 0.07, 0.9), "ffffff", 0.03)
	var tilt := Vector3(48, 0, 0)
	k.box(Vector3(0, 0.32, -0.45), Vector3(0.52, 0.06, 0.58), "9a6238", 0.02, tilt)
	k.box(Vector3(0, 0.355, -0.42), Vector3(0.46, 0.07, 0.56), "ffffff", 0.03, tilt)
	for s in [-0.15, 0.0, 0.15]:
		k.box(Vector3(s, 0.222, 0.16), Vector3(0.07, 0.07, 0.905), "3f78d8", 0.01)
		k.box(Vector3(s, 0.363, -0.414), Vector3(0.07, 0.07, 0.565), "3f78d8", 0.01, tilt)
	for s in [-0.2, 0.2]:
		for q in [-0.22, 0.52]:
			k.tube(Vector3(s, 0, q), Vector3(s, 0.18, q), 0.026, "9a6238")


static func parasol(k: Kit, col: String) -> void:
	k.post(Vector3.ZERO, 0.16, 0.18, 0.07, "ffffff")
	k.tube(Vector3.ZERO, Vector3(0, 1.45, 0), 0.028, WHITE)
	for i in 10:
		var p := PackedVector3Array()
		var q := PackedVector3Array()
		var t := PackedInt32Array()
		for j in 5:
			var f: float = j / 4.0
			var ring: float = sin(f * PI * 0.42) / sin(PI * 0.42) * 0.72
			var y: float = 1.2 + 0.34 * cos(f * PI * 0.5)
			for e in 2:
				var a: float = (i + e) * TAU / 10
				p.append(Vector3(cos(a) * ring, y, sin(a) * ring))
				q.append(Vector3(cos(a) * f * 0.8, 1.0, sin(a) * f * 0.8).normalized())
			if j > 0:
				var b: int = j * 2
				t.append_array([b - 2, b - 1, b, b, b - 1, b + 1])
		k.put([p, q, Kit.facing(p, q, t)], Transform3D.IDENTITY, col if i % 2 else "ffffff")
	k.ball(Vector3(0, 1.57, 0), Vector3.ONE * 0.05, GOLD)


static func plant(k: Kit) -> void:
	k.box(Vector3.ZERO, Vector3(0.34, 0.32, 0.34), WHITE, 0.05)
	k.box(Vector3(0, 0.27, 0), Vector3(0.28, 0.07, 0.28), "6b4a34", 0.02)
	var greens := ["3f9a46", "5cb74f", "2f8040"]
	for i in 12:
		var a: float = i * TAU / 12
		var lean: float = [0.3, 0.62, 0.95][i % 3]
		var h: float = [0.5, 0.42, 0.32][i % 3]
		var dir := Vector3(sin(a), 0, cos(a))
		var tip := Vector3(0, 0.34, 0) + dir * 0.13 * (1.0 + lean) + Vector3(0, h * 0.62, 0)
		k.put(Kit.turned(0.2), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, lean) * Basis.from_scale(Vector3(0.085, h * 0.62, 0.028)), tip), greens[i % 3])


# ---------------------------------------------------------------- the sign on the back wall: what the room is, in one picture
static func sign_board(k: Kit, icon: String) -> void:
	var col: String = {"key": "2f6fd0", "bed": "6d4a9c", "food": "e0632f", "loo": "2b9ab0", "glass": "d9284a", "bag": "f0a01f", "mug": "6f8556", "palm": "2f9d86",
		"gem": "e0609a", "dice": "a01c2c", "cross": "ffffff", "crown": "4a2f86", "lotus": "8a6cd0", "wheel": "1f3468"}.get(icon, "2f6fd0")
	var y := 0.95
	for s in [-0.2, 0.2]:
		k.tube(Vector3(s, 0.4, 0), Vector3(s, y - 0.22, 0), 0.025, GOLD)
	k.box(Vector3(0, y - 0.3, 0), Vector3(0.66, 0.6, 0.07), GOLD, 0.06)
	k.box(Vector3(0, y - 0.25, 0.02), Vector3(0.56, 0.5, 0.06), col, 0.04)
	var f := 0.06
	var W := "ffffff"
	match icon:
		"key":
			k.ring(Vector3(-0.1, y, f), 0.08, 0.026, W, Vector3(90, 0, 0))
			k.box(Vector3(0.08, y - 0.025, f), Vector3(0.24, 0.05, 0.03), W, 0.01)
			k.box(Vector3(0.16, y - 0.09, f), Vector3(0.045, 0.08, 0.03), W, 0.01)
		"bed":
			k.box(Vector3(0, y - 0.06, f), Vector3(0.38, 0.08, 0.03), W, 0.01)
			k.box(Vector3(-0.18, y - 0.13, f), Vector3(0.05, 0.27, 0.03), W, 0.01)
			k.box(Vector3(0.18, y - 0.13, f), Vector3(0.05, 0.12, 0.03), W, 0.01)
			k.box(Vector3(-0.09, y + 0.03, f), Vector3(0.12, 0.06, 0.03), W, 0.01)
		"food":
			for s in [-0.1, 0.1]:
				k.box(Vector3(s, y - 0.17, f), Vector3(0.05, 0.32, 0.03), W, 0.01)
			k.box(Vector3(-0.1, y + 0.04, f), Vector3(0.15, 0.05, 0.03), W, 0.01)
			for s in [-0.16, -0.04]:
				k.box(Vector3(s, y + 0.06, f), Vector3(0.03, 0.11, 0.03), W, 0.01)
			k.box(Vector3(0.125, y, f), Vector3(0.09, 0.16, 0.03), W, 0.02)
		"loo":
			for s in [-0.11, 0.11]:
				k.ball(Vector3(s, y + 0.13, f), Vector3(0.05, 0.05, 0.02), W)
			k.box(Vector3(-0.11, y - 0.17, f), Vector3(0.11, 0.23, 0.03), W, 0.02)
			k.post(Vector3(0.11, y - 0.17, f), 0.03, 0.09, 0.23, W, 0.01)
		"glass":
			k.post(Vector3(0, y - 0.01, f), 0.15, 0.02, 0.16, W, 0.005)
			k.box(Vector3(0, y - 0.17, f), Vector3(0.03, 0.18, 0.03), W, 0.01)
			k.box(Vector3(0, y - 0.19, f), Vector3(0.18, 0.04, 0.03), W, 0.01)
		"bag":
			k.box(Vector3(0, y - 0.17, f), Vector3(0.28, 0.24, 0.04), W, 0.02)
			k.ring(Vector3(0, y + 0.07, f), 0.075, 0.022, W, Vector3(90, 0, 0))
		"mug":
			k.box(Vector3(-0.03, y - 0.13, f), Vector3(0.2, 0.22, 0.04), W, 0.03)
			k.ring(Vector3(0.1, y - 0.01, f), 0.06, 0.022, W, Vector3(90, 0, 0))
		"palm":
			k.box(Vector3(0, y - 0.18, f), Vector3(0.04, 0.26, 0.03), "ffe28a", 0.01, Vector3(0, 0, -8))
			for a in [-70, -25, 25, 70]:
				k.ball(Vector3(sin(deg_to_rad(a)) * 0.09, y + 0.07 + cos(deg_to_rad(a)) * 0.05, f), Vector3(0.035, 0.11, 0.02), W, Vector3(0, 0, -a))
		"gem":
			k.post(Vector3(0, y - 0.15, f), 0.16, 0.01, 0.2, W, 0.004)
			k.post(Vector3(0, y + 0.05, f), 0.09, 0.16, 0.07, "ffe0ee", 0.004)
		"dice":
			k.box(Vector3(0, y - 0.14, f), Vector3(0.28, 0.28, 0.04), W, 0.04)
			for d in [[-0.07, -0.07], [0.07, 0.07], [0, 0], [-0.07, 0.07], [0.07, -0.07]]:
				k.ball(Vector3(d[0], y + d[1], f + 0.02), Vector3(0.028, 0.028, 0.012), "a01c2c")
		"cross":
			k.box(Vector3(0, y - 0.19, f), Vector3(0.12, 0.38, 0.03), "e02838", 0.01)
			k.box(Vector3(0, y - 0.06, f), Vector3(0.38, 0.12, 0.03), "e02838", 0.01)
		"crown":
			k.box(Vector3(0, y - 0.13, f), Vector3(0.3, 0.12, 0.03), "f0b93a", 0.01)
			for s in [-0.12, 0.0, 0.12]:
				k.box(Vector3(s, y - 0.05, f), Vector3(0.07, 0.15 if s == 0.0 else 0.11, 0.03), "f0b93a", 0.02)
				k.ball(Vector3(s, y + (0.13 if s == 0.0 else 0.09), f), Vector3.ONE * 0.03, W)
		"lotus":
			for a in [-60, -30, 0, 30, 60]:
				k.ball(Vector3(sin(deg_to_rad(a)) * 0.1, y - 0.06 + cos(deg_to_rad(a)) * 0.07, f), Vector3(0.045, 0.12, 0.02), W, Vector3(0, 0, -a))
		"wheel":
			k.ring(Vector3(0, y, f), 0.12, 0.024, GOLD, Vector3(90, 0, 0))
			for i in 4:
				k.box(Vector3(0, y - 0.02, f), Vector3(0.4, 0.035, 0.025), GOLD, 0.01, Vector3(0, 0, i * 45))
