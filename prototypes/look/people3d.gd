extends RefCounted
# Toy people, one mesh for each kind and pose. They face +z and stand a little over a square tall.

const Kit = preload("kit3d.gd")
const SKINS := ["f7cfa8", "e8b287", "c08a5e", "8a5a3b"]
const DRESS := {      # shirt, legs, hair, skin
	"regular": ["f4f6fb", "3f6fb5", "6b4226", 0], "pensioner": ["b9a1ec", "7c6f8f", "dfe6f5", 1], "family": ["ff9a3d", "3b5f94", "8a4b22", 0],
	"party": ["ff5fa8", "fdf0f6", "e9b44c", 0], "roller": ["33374a", "23263a", "2b2230", 1], "culture": ["2fae9f", "5b4a3e", "3a2a24", 2],
	"steward": ["fbfbfd", "1d2f52", "4a2f20", 1], "chef": ["fbfbfd", "3b3f52", "4a2f20", 2], "swimmer": ["2f6fd0", "2f6fd0", "3a2a24", 0],
}


static func make(kind: String, pose: String) -> Kit:
	var k := Kit.new()
	person(k, kind, pose)
	return k


static func person(k: Kit, kind: String, pose: String, skin_no: int = -1) -> void:
	var d: Array = DRESS[kind]
	var shirt: String = d[0]
	var legs: String = d[1]
	var hair: String = d[2]
	var skin: String = SKINS[int(d[3]) if skin_no < 0 else skin_no]
	var hip := 0.36
	if pose == "sit":
		hip = 0.34
	if pose == "swim":
		hip = -0.12
	for s in [-1.0, 1.0]:
		if pose == "swim":
			break
		if pose == "sit":
			k.tube(Vector3(s * 0.08, hip, 0.02), Vector3(s * 0.09, hip, 0.26), 0.07, legs)
			k.tube(Vector3(s * 0.09, hip - 0.04, 0.27), Vector3(s * 0.09, 0.1, 0.27), 0.055, legs)
			k.ball(Vector3(s * 0.09, 0.05, 0.31), Vector3(0.07, 0.055, 0.11), "3a2f3a")
		elif pose == "lie":
			k.tube(Vector3(s * 0.08, hip, 0.05), Vector3(s * 0.09, hip, 0.42), 0.062, skin)
		else:
			k.swing = Vector2(s * 0.62, hip)
			k.tube(Vector3(s * 0.08, hip, 0), Vector3(s * 0.085, 0.1, 0), 0.068, legs)
			k.ball(Vector3(s * 0.085, 0.05, 0.035), Vector3(0.075, 0.055, 0.115), "3a2f3a")
			k.swing = Vector2.ZERO
	# body
	k.ball(Vector3(0, hip + 0.09, 0), Vector3(0.165, 0.15, 0.14), shirt)
	k.ball(Vector3(0, hip + 0.22, 0), Vector3(0.15, 0.17, 0.125), shirt)
	if pose != "swim":
		k.post(Vector3(0, hip + 0.005, 0), 0.158, 0.15, 0.05, legs, 0.02)
	var arm := skin if pose == "swim" or kind == "regular" or kind == "party" else shirt
	for s in [-1.0, 1.0]:
		var sh := Vector3(s * 0.155, hip + 0.29, 0)
		var hand := Vector3(s * 0.215, hip + 0.05, 0.02)
		if pose == "sit" or pose == "serve":
			hand = Vector3(s * 0.12, hip + 0.16, 0.26)
		if pose == "swim":
			hand = Vector3(s * 0.36, 0.05, 0.12)
		k.swing = Vector2(-s * 0.5, hip + 0.29) if pose == "walk" else Vector2.ZERO
		k.tube(sh, hand, 0.047, arm)
		k.ball(hand, Vector3.ONE * 0.058, skin)
		k.swing = Vector2.ZERO
	# head: big, round and pleased to be here
	var hy: float = hip + 0.56
	k.ball(Vector3(0, hy, 0), Vector3(0.2, 0.195, 0.19), skin)
	k.ball(Vector3(0, hy + 0.045, -0.035), Vector3(0.212, 0.185, 0.185), hair)
	k.ball(Vector3(0, hy + 0.14, 0.075), Vector3(0.15, 0.07, 0.11), hair)
	for s in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.075, hy + 0.0, 0.178), Vector3(0.024, 0.036, 0.018), "241d2b")
		k.ball(Vector3(s * 0.198, hy - 0.015, 0.01), Vector3(0.03, 0.045, 0.04), skin)
		k.ball(Vector3(s * 0.12, hy - 0.06, 0.15), Vector3(0.032, 0.02, 0.02), "f0998a")
	k.ball(Vector3(0, hy - 0.035, 0.192), Vector3(0.024, 0.024, 0.024), skin)
	k.tube(Vector3(-0.03, hy - 0.085, 0.172), Vector3(0.03, hy - 0.085, 0.172), 0.008, "8c3b3b")
	match kind:
		"party":
			k.post(Vector3(0, hy + 0.15, 0), 0.006, 0.12, 0.3, "ffd83d", 0.004)
			k.ball(Vector3(0, hy + 0.46, 0), Vector3.ONE * 0.045, "4cc9f0")
			for s in [-1.0, 1.0]:
				k.ball(Vector3(s * 0.16, hy - 0.08, -0.08), Vector3(0.07, 0.15, 0.08), hair)
		"roller":
			k.post(Vector3(0, hy + 0.13, 0), 0.24, 0.24, 0.03, "23263a", 0.012)
			k.post(Vector3(0, hy + 0.15, 0), 0.155, 0.145, 0.25, "23263a", 0.02)
			k.post(Vector3(0, hy + 0.165, 0), 0.156, 0.15, 0.06, "e2b04a", 0.01)
			k.ball(Vector3(0, hip + 0.33, 0.12), Vector3(0.07, 0.035, 0.03), "d64545")
			k.ball(Vector3(0, hip + 0.22, 0.075), Vector3(0.06, 0.12, 0.06), "ffffff")
		"culture":
			k.ball(Vector3(0.04, hy + 0.17, -0.01), Vector3(0.23, 0.07, 0.21), "c8324a", Vector3(0, 0, -10))
			k.box(Vector3(0, hip + 0.13, 0.15), Vector3(0.13, 0.09, 0.06), "2b2b38", 0.02)
			k.ball(Vector3(0, hip + 0.175, 0.185), Vector3.ONE * 0.03, "8fd3e8")
		"pensioner":
			k.ball(Vector3(0, hy + 0.2, -0.05), Vector3(0.1, 0.07, 0.1), hair)
			for s in [-1.0, 1.0]:
				k.ring(Vector3(s * 0.075, hy + 0.0, 0.196), 0.045, 0.008, "5a5f78", Vector3(90, 0, 0))
			if pose == "walk":
				k.tube(Vector3(0.24, 0.02, 0.16), Vector3(0.235, 0.42, 0.06), 0.018, "8a5a34")
		"family":
			if pose == "walk":      # a small sticky one in tow
				var was: Transform3D = k.base
				k.base = was * Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3(0.36, 0, -0.06))
				person(k, "regular", "walk", 0)
				k.ball(Vector3(0, 1.08, 0), Vector3(0.2, 0.1, 0.2), "e8413b")
				k.base = was
		"regular":
			k.ball(Vector3(0, hy + 0.155, 0.0), Vector3(0.205, 0.075, 0.2), "f2d48a")
			k.post(Vector3(0, hy + 0.1, 0), 0.27, 0.27, 0.025, "f2d48a", 0.01)
			k.post(Vector3(0, hy + 0.12, 0), 0.2, 0.205, 0.035, "2f6fd0", 0.01)
		"steward":
			k.post(Vector3(0, hy + 0.13, 0), 0.2, 0.18, 0.09, "ffffff", 0.03)
			k.post(Vector3(0, hy + 0.105, 0.02), 0.19, 0.19, 0.035, "1d2f52", 0.01)
		"chef":
			k.post(Vector3(0, hy + 0.12, 0), 0.15, 0.15, 0.12, "ffffff", 0.02)
			for i in 5:
				k.ball(Vector3(cos(i * TAU / 5) * 0.08, hy + 0.28, sin(i * TAU / 5) * 0.08), Vector3(0.105, 0.09, 0.105), "ffffff")
			k.box(Vector3(0, hip - 0.12, 0.125), Vector3(0.22, 0.3, 0.03), "dfe5f2", 0.01)
