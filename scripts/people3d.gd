extends RefCounted
# Toy people, one mesh for each kind and pose: walk (and stand), sit, swim, bed. They face +z and stand a little over a
# square tall, with their heads tipped back a touch so that you can see who it is from up here.

const Kit = preload("kit3d.gd")
const SKINS := ["f7cfa8", "e8b287", "c08a5e", "8a5a3b"]
const DRESS := {      # shirt, legs, hair, skin
	"regular": ["f4f6fb", "3f6fb5", "6b4226", 0], "pensioner": ["b9a1ec", "7c6f8f", "dfe6f5", 1], "family": ["ff9a3d", "3b5f94", "8a4b22", 0],
	"party": ["ff5fa8", "fdf0f6", "e9b44c", 0], "roller": ["33374a", "23263a", "2b2230", 1], "culture": ["2fae9f", "5b4a3e", "3a2a24", 2],
	"kid": ["ffd83d", "3b5f94", "8a4b22", 0],
	"steward": ["fbfbfd", "1d2f52", "4a2f20", 1], "chef": ["fbfbfd", "3b3f52", "4a2f20", 2], "pincher": ["8da066", "5d5a44", "cfc8b8", 0],
	"swell": ["7638a0", "4d2470", "e9dcc0", 0], "cleaner": ["3f7ff2", "2a56b0", "4a2f20", 2], "engineer": ["59616f", "474e5b", "2b2230", 1],
	"officer": ["22366f", "1a2850", "6b4226", 0],
}


const SIZE := 1.12                 # a little larger than life


static func make(kind: String, pose: String) -> Kit:
	var k := Kit.new()
	k.base = Transform3D(Basis.from_scale(Vector3.ONE * SIZE), Vector3.ZERO)
	person(k, kind, pose)
	return k


static func person(k: Kit, kind: String, pose: String, skin_no: int = -1) -> void:
	var d: Array = DRESS[kind]
	var shirt: String = d[0]
	var legs: String = d[1]
	var hair: String = d[2]
	var skin: String = SKINS[int(d[3]) if skin_no < 0 else skin_no]
	if pose == "bed":
		sleeper(k, kind, skin, hair)
		return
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
		k.skin = true
		k.ball(hand, Vector3.ONE * 0.058, skin)
		k.skin = false
		k.swing = Vector2.ZERO
	if pose != "swim":
		worn(k, kind, pose, hip)
	# head: big, round and pleased to be here
	var hy: float = hip + 0.56
	var body: Transform3D = k.base
	k.base = body * Transform3D(Kit.turn(Vector3(-14, 0, 0)), Vector3(0, hy - 0.15, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0.15 - hy, 0))
	k.skin = true
	k.ball(Vector3(0, hy, 0), Vector3(0.21, 0.205, 0.2), skin)
	k.skin = false
	k.ball(Vector3(0, hy + 0.045, -0.035), Vector3(0.212, 0.185, 0.185), hair)
	k.ball(Vector3(0, hy + 0.14, 0.075), Vector3(0.15, 0.07, 0.11), hair)
	for s in [-1.0, 1.0]:
		k.ball(Vector3(s * 0.075, hy + 0.0, 0.186), Vector3(0.028, 0.042, 0.022), "241d2b")
		k.skin = true
		k.ball(Vector3(s * 0.198, hy - 0.015, 0.01), Vector3(0.03, 0.045, 0.04), skin)
	k.ball(Vector3(0, hy - 0.035, 0.2), Vector3(0.026, 0.026, 0.026), skin)
	k.skin = false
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
		"culture":
			k.ball(Vector3(0.04, hy + 0.17, -0.01), Vector3(0.23, 0.07, 0.21), "c8324a", Vector3(0, 0, -10))
		"pensioner":
			k.ball(Vector3(0, hy + 0.2, -0.05), Vector3(0.1, 0.07, 0.1), hair)
			for s in [-1.0, 1.0]:
				k.ring(Vector3(s * 0.075, hy + 0.0, 0.196), 0.045, 0.008, "5a5f78", Vector3(90, 0, 0))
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
		"pincher":      # a flat cap, and he is keeping it
			k.ball(Vector3(0, hy + 0.13, 0.01), Vector3(0.23, 0.085, 0.23), "5d6b3a")
			k.box(Vector3(0, hy + 0.09, 0.2), Vector3(0.24, 0.03, 0.14), "4b5730", 0.01)
		"swell":      # a coronet, worn as if by accident, and a monocle
			k.post(Vector3(0, hy + 0.13, 0), 0.17, 0.15, 0.09, "f0b93a", 0.01)
			for i in 6:
				k.ball(Vector3(cos(i * TAU / 6) * 0.155, hy + 0.25, sin(i * TAU / 6) * 0.155), Vector3(0.035, 0.06, 0.035), "f0b93a")
			k.ball(Vector3(0, hy + 0.2, 0), Vector3(0.11, 0.07, 0.11), "d9284a")
			k.ring(Vector3(0.075, hy, 0.205), 0.05, 0.012, "f0b93a", Vector3(90, 0, 0))
		"cleaner":      # a yellow headscarf
			k.ball(Vector3(0, hy + 0.07, -0.03), Vector3(0.222, 0.185, 0.2), "ffd83d")
			k.ball(Vector3(0, hy + 0.0, -0.22), Vector3(0.07, 0.06, 0.05), "ffd83d")
		"engineer":      # an orange hard hat, with a brim
			k.ball(Vector3(0, hy + 0.09, 0), Vector3(0.23, 0.17, 0.23), "ff8a1f")
			k.post(Vector3(0, hy + 0.07, 0.03), 0.27, 0.27, 0.03, "f47a10", 0.01)
			k.box(Vector3(0, hy + 0.2, 0), Vector3(0.05, 0.07, 0.3), "ffb060", 0.02)
		"officer":      # a white peaked cap
			k.post(Vector3(0, hy + 0.13, 0), 0.24, 0.18, 0.1, "ffffff", 0.03)
			k.post(Vector3(0, hy + 0.1, 0), 0.19, 0.19, 0.05, "16224a", 0.01)
			k.box(Vector3(0, hy + 0.09, 0.19), Vector3(0.22, 0.025, 0.12), "0d1530", 0.01)
			k.ball(Vector3(0, hy + 0.16, 0.2), Vector3.ONE * 0.03, "f0b93a")
	k.base = body
	if kind == "family" and pose == "walk":      # a small sticky one in tow
		k.base = body * Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3(0.36, 0, -0.06))
		person(k, "kid", "walk")
		k.base = body


static func worn(k: Kit, kind: String, pose: String, hip: float) -> void:
	# What they have on from the neck down, over the shirt and trousers.
	match kind:
		"roller":
			k.ball(Vector3(0, hip + 0.33, 0.12), Vector3(0.07, 0.035, 0.03), "d64545")
			k.ball(Vector3(0, hip + 0.22, 0.075), Vector3(0.06, 0.12, 0.06), "ffffff")
		"culture":
			k.box(Vector3(0, hip + 0.13, 0.15), Vector3(0.13, 0.09, 0.06), "2b2b38", 0.02)
			k.ball(Vector3(0, hip + 0.175, 0.185), Vector3.ONE * 0.03, "8fd3e8")
		"chef":
			k.box(Vector3(0, hip - 0.12, 0.125), Vector3(0.22, 0.3, 0.03), "dfe5f2", 0.01)
		"pensioner":
			if pose == "walk":
				k.tube(Vector3(0.24, 0.02, 0.16), Vector3(0.235, 0.42, 0.06), 0.018, "8a5a34")
		"steward":
			k.tube(Vector3(0, hip + 0.06, 0.142), Vector3(0, hip + 0.28, 0.125), 0.022, "1d2f52")
		"engineer":
			k.post(Vector3(0, hip + 0.1, 0), 0.172, 0.172, 0.055, "ffd83d", 0.01)
		"officer":
			k.post(Vector3(0, hip + 0.04, 0), 0.172, 0.17, 0.045, "ffffff", 0.01)
			for y in [0.14, 0.22]:
				k.ball(Vector3(0, hip + y, 0.13), Vector3.ONE * 0.02, "f0b93a")
		"swell":
			k.post(Vector3(0, hip - 0.24, 0), 0.15, 0.235, 0.28, "7638a0", 0.03)
			for i in 5:
				k.ball(Vector3((i - 2) * 0.05, hip + 0.3 - absf(i - 2) * -0.012, 0.125), Vector3.ONE * 0.026, "fdf8ec")


static func sleeper(k: Kit, kind: String, skin: String, hair: String) -> void:
	# Tucked up on the back, head towards -z. They lie at the height of the mattress, which the furniture says.
	k.skin = true
	k.ball(Vector3(0, 0.1, -0.36), Vector3(0.17, 0.15, 0.17), skin)
	k.skin = false
	k.ball(Vector3(0, 0.09, -0.43), Vector3(0.18, 0.15, 0.14), hair)
	k.ball(Vector3(0, 0.02, 0.12), Vector3(0.2, 0.13, 0.4), DRESS[kind][0])
