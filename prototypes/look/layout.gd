extends RefCounted
# What both looks draw: a piece of the ship, in squares, and people walking about on the game's flat pixels.

const LENGTH := 17
const BEAM := 10
const INSIDE := 8                       # first column of the inside part; aft of it is open sky
const DOORWAY := [4, 6]                 # rows of the doorway in the bulkhead, from and to
const POOL := Rect2i(2, 3, 4, 4)
const CABINS := Rect2i(9, 1, 3, 2)      # door at the bottom, middle column
const BUFFET := Rect2i(11, 6, 4, 3)     # door at the top, third column
const LOUNGERS := [[1.6, 1.15], [2.75, 1.15], [4.6, 1.15], [5.75, 1.15], [2.2, 8.75], [3.35, 8.75], [5.2, 8.75], [6.35, 8.75]]
const PARASOLS := [[2.18, 1.0, "2f6fd0"], [5.18, 1.0, "2f6fd0"], [2.78, 8.6, "2f6fd0"], [5.78, 8.6, "2f6fd0"]]
const PLANTS := [[7.45, 0.6], [7.45, 3.3], [7.45, 6.7], [7.45, 9.4], [0.95, 2.7], [0.95, 7.3], [8.55, 3.4], [8.55, 6.6], [12.6, 3.4], [16.4, 3.5], [16.4, 9.3], [10.4, 6.6]]
const GLOWS := [[10.5, 1.3, 1.1], [13.75, 3.6, 1.2], [9.0, 6.4, 1.1], [14.3, 7.6, 1.5]]      # pools of lamplight: x, y, across
const KINDS := ["regular", "pensioner", "family", "party", "roller", "culture"]
# Two walks: round the pool and in through the doorway; and up and down the carpet.
const WALKS := [
	[[1.5, 5.0], [1.5, 7.6], [6.8, 7.6], [6.8, 5.4], [8.5, 5.4], [15.6, 5.4], [15.6, 4.6], [8.5, 4.6], [6.8, 4.6], [6.8, 2.5], [1.5, 2.5]],
	[[8.9, 4.5], [16.2, 4.5], [16.2, 5.5], [13.5, 5.5], [8.9, 5.5]],
]

var people: Array = []      # {pos, face (radians on the flat deck), kind, phase, walk, leg, speed}


func fill(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in n:
		var w: int = 0 if i % 3 != 2 else 1
		var p := {"kind": KINDS[i % KINDS.size()], "phase": rng.randf() * TAU, "walk": w, "leg": 0, "speed": 48.0 + rng.randf() * 18.0, "face": 0.0, "pos": Vector2.ZERO,
			"off": Vector2(rng.randf_range(-9, 9), rng.randf_range(-9, 9)) if n > 6 else Vector2.ZERO}
		var pts: Array = WALKS[w]
		var spots := [[0, 0.4], [3, 0.35], [0, 0.35], [6, 0.32], [9, 0.2], [4, 0.5]]      # six people, spread for the picture
		p["leg"] = (int(spots[i][0]) if n <= 6 else rng.randi() % pts.size()) % pts.size()
		var a: Vector2 = point(w, p["leg"])
		var b: Vector2 = point(w, int(p["leg"]) + 1)
		p["pos"] = a.lerp(b, float(spots[i][1]) if n <= 6 else rng.randf()) + p["off"]
		p["face"] = (b - a).angle()
		people.append(p)


func point(w: int, i: int) -> Vector2:
	var pts: Array = WALKS[w]
	var q: Array = pts[i % pts.size()]
	return Vector2(q[0], q[1]) * 30.0


func step(dt: float) -> void:
	for p in people:
		var goal: Vector2 = point(p["walk"], int(p["leg"]) + 1) + p["off"]
		var to: Vector2 = goal - p["pos"]
		var go: float = float(p["speed"]) * dt
		p["phase"] = float(p["phase"]) + dt * 9.0
		if to.length() <= go:
			p["pos"] = goal
			p["leg"] = int(p["leg"]) + 1
		else:
			p["pos"] = p["pos"] + to.normalized() * go
			p["face"] = lerp_angle(float(p["face"]), to.angle(), minf(1.0, dt * 9.0))
