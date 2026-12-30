extends Node3D
# Way two: simple 3D models under a fixed camera. Everything that never moves is poured into one mesh.

const Kit = preload("kit3d.gd")
const Folk = preload("people3d.gd")
const Layout = preload("layout.gd")
const WALL := 1.12
const LOW := 0.3
const LILAC := "a893c4"
const CREAM := "f3e4cb"
const WHITE := "fbf9f6"
const GOLD := "e0a64e"
const HULL := "eef0f7"

var d: Layout
var iso
var k := Kit.new()
var toy := ShaderMaterial.new()
var crowd := {}      # kind -> MultiMesh
var low := false


func setup(layout: Layout, view, simple: bool) -> void:
	d = layout
	iso = view
	low = simple
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_4X
	toy.shader = load("res://prototypes/look/toy.gdshader")
	if not low:
		var ink := ShaderMaterial.new()
		ink.shader = load("res://prototypes/look/ink.gdshader")
		ink.set_shader_parameter("wide", 1.15 / iso.zoom)
		toy.next_pass = ink
	hull()
	deck()
	cabin_block()
	buffet()
	pool()
	trimmings()
	var body := MeshInstance3D.new()
	body.mesh = k.mesh()
	body.material_override = toy
	add_child(body)
	people()
	light()
	var cam := Camera3D.new()
	add_child(cam)
	iso.aim(cam, Vector2(1280, 764))
	cam.current = true


func light() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("1668a8")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("d3d3f0")
	e.ambient_light_energy = 0.36
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -72, 0)
	sun.light_color = Color("fff1d6")
	sun.light_energy = 0.33
	sun.shadow_enabled = not low
	sun.shadow_opacity = 0.8
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 110.0
	add_child(sun)


func sheet(rect: Rect2, y: float, kind: int, a: String, b: String) -> void:
	var m := PlaneMesh.new()
	m.size = rect.size
	var s := ShaderMaterial.new()
	s.shader = load("res://prototypes/look/floor.gdshader")
	s.set_shader_parameter("kind", kind)
	s.set_shader_parameter("a", Color(a))
	s.set_shader_parameter("b", Color(b))
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = s
	i.position = Vector3(rect.get_center().x, y, rect.get_center().y)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(i)


# ---------------------------------------------------------------- the ship
func side(grow: float) -> PackedVector2Array:
	# The outline you can see, from the far corner of the stern, round it, and up her near side to where the piece ends.
	var L: float = Layout.LENGTH
	var B: float = Layout.BEAM
	var r := 2.2
	var p := PackedVector2Array([Vector2(L, -grow)])
	for i in 13:
		var a: float = -PI / 2 - PI / 2 * i / 12.0
		p.append(Vector2(r + cos(a) * (r + grow), r + sin(a) * (r + grow)))
	for i in 13:
		var a2: float = PI - PI / 2 * i / 12.0
		p.append(Vector2(r + cos(a2) * (r + grow), B - r + sin(a2) * (r + grow)))
	p.append(Vector2(L, B + grow))
	return p


func hull() -> void:
	var L: float = Layout.LENGTH
	var B: float = Layout.BEAM
	var rim: PackedVector2Array = side(0.34)
	sheet(Rect2(-60, -60, 150, 150), -3.45, 3, "0d4f8c", "17679f")
	k.band(rim, 0.0, -0.42, WHITE)
	k.band(rim, -0.42, -2.75, HULL, 0.12)
	k.band(side(0.22), -2.75, -3.0, "2f6fd0")
	k.band(side(0.21), -3.0, -3.6, "24477f", 0.1)
	for i in rim.size() - 1:      # a rubbing strake to sit the windows under
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[i + 1]
		k.tube(Vector3(a.x, -0.44, a.y), Vector3(b.x, -0.44, b.y), 0.05, "ccd0e2")
	# the deck itself, and the end where this piece was cut from the rest of her
	var top := PackedVector2Array(rim)
	k.flat(top, -0.005, WHITE)
	var teak := MeshInstance3D.new()
	var tk := Kit.new()
	tk.flat(side(0.1), 0.004, "ffffff")
	teak.mesh = tk.mesh()
	var wood := ShaderMaterial.new()
	wood.shader = load("res://prototypes/look/floor.gdshader")
	wood.set_shader_parameter("kind", 0)
	wood.set_shader_parameter("a", Color("ecc592"))
	wood.set_shader_parameter("b", Color("dba972"))
	teak.material_override = wood
	add_child(teak)
	# windows: two rows down the side and round the stern
	for row in 2:
		var y: float = -1.36 - row * 0.92
		var x := 2.9
		while x < L - 0.5:
			k.box(Vector3(x, y, B + 0.30), Vector3(1.02, 0.56, 0.12), "ffffff", 0.12)
			k.box(Vector3(x, y + 0.06, B + 0.345), Vector3(0.88, 0.44, 0.1), "2c6ea6", 0.1)
			k.box(Vector3(x - 0.2, y + 0.3, B + 0.365), Vector3(0.36, 0.12, 0.08), "7fc4e6", 0.05)
			x += 1.42
		for z in [3.0, 4.35, 5.7, 7.05]:
			k.box(Vector3(-0.30, y, z), Vector3(0.12, 0.56, 0.98), "ffffff", 0.12)
			k.box(Vector3(-0.345, y + 0.06, z), Vector3(0.1, 0.44, 0.84), "2c6ea6", 0.1)
	# lifeboats, slung outside from their davits
	for x in [4.6, 9.2, 13.8]:
		lifeboat(x, B + 1.0)
	rail()


func lifeboat(x: float, z: float) -> void:
	k.ball(Vector3(x, -1.62, z), Vector3(1.35, 0.4, 0.46), "ff7a24")
	k.ball(Vector3(x, -1.42, z), Vector3(1.24, 0.42, 0.42), "ff9440")
	k.box(Vector3(x, -1.2, z), Vector3(1.5, 0.26, 0.56), "fff4e6", 0.12)
	for i in 4:
		k.box(Vector3(x - 0.54 + i * 0.36, -1.13, z + 0.27), Vector3(0.22, 0.13, 0.05), "2c6ea6", 0.03)
	k.tube(Vector3(x - 1.26, -1.52, z + 0.16), Vector3(x + 1.26, -1.52, z + 0.16), 0.03, "ffffff")
	for s in [-0.95, 0.95]:
		k.tube(Vector3(x + s, -0.1, Layout.BEAM + 0.36), Vector3(x + s, 0.12, z), 0.055, "ffffff")
		k.tube(Vector3(x + s, 0.12, z), Vector3(x + s, -1.3, z), 0.016, "4a4f66")


func rail() -> void:
	var r: PackedVector2Array = side(0.18)
	# even posts along the whole run
	var run := 0.0
	var next := 0.4
	for i in r.size() - 1:
		var a := Vector3(r[i].x, 0, r[i].y)
		var b := Vector3(r[i + 1].x, 0, r[i + 1].y)
		var up := Vector3.UP
		if i < 14 and r[i].x > Layout.INSIDE and r[i + 1].x > Layout.INSIDE:
			continue
		k.tube(a + up * 0.52, b + up * 0.52, 0.042, GOLD)
		k.tube(a + up * 0.34, b + up * 0.34, 0.017, "ffffff")
		k.tube(a + up * 0.18, b + up * 0.18, 0.017, "ffffff")
		var ln: float = a.distance_to(b)
		while next < run + ln:
			k.tube(a.lerp(b, (next - run) / ln), a.lerp(b, (next - run) / ln) + up * 0.5, 0.026, "ffffff")
			next += 0.72
		run += ln
	for x in [3.4, 7.0, 11.6]:
		ring_buoy(Vector3(x, 0.27, Layout.BEAM + 0.27), Vector3(90, 0, 0))
	ring_buoy(Vector3(-0.27, 0.27, 5.0), Vector3(0, 0, 90))


func ring_buoy(at: Vector3, rot: Vector3) -> void:
	k.ring(at, 0.17, 0.062, "ffffff", rot)
	for i in 4:
		var a: float = PI / 4 + i * PI / 2
		var o := Vector3(cos(a) * 0.17, 0, sin(a) * 0.17)
		k.ball(at + Kit.turn(rot) * o, Vector3.ONE * 0.074, "f0542d")


# ---------------------------------------------------------------- walls and floors
func wall(x0: float, z0: float, x1: float, z1: float, h: float, inner: String, trim: String = "") -> void:
	var t := 0.14
	var mid := Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	var size := Vector3(absf(x1 - x0) + t, h, absf(z1 - z0) + t)
	k.box(mid, size, inner, 0.02)
	k.box(mid + Vector3(0, h - 0.02, 0), Vector3(size.x + 0.1, 0.09, size.z + 0.1), WHITE, 0.03)
	if trim != "" and h > 0.6:
		k.box(mid, Vector3(size.x + 0.03, 0.34, size.z + 0.03), trim, 0.015)


func porthole(at: Vector3, along: bool) -> void:
	var rot := Vector3(90, 0, 0) if along else Vector3(0, 0, 90)
	k.ring(at, 0.17, 0.035, "f2c25c", rot)
	k.ball(at, Vector3(0.16, 0.16, 0.03) if along else Vector3(0.03, 0.16, 0.16), "8ed3f0")


func plant(x: float, z: float, s: float = 1.0) -> void:
	var was: Transform3D = k.base
	k.base = was * Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(x, 0, z))
	k.box(Vector3(0, 0, 0), Vector3(0.34, 0.32, 0.34), WHITE, 0.05)
	k.box(Vector3(0, 0.27, 0), Vector3(0.28, 0.07, 0.28), "6b4a34", 0.02)
	var greens := ["3f9a46", "5cb74f", "2f8040"]
	for i in 14:
		var a: float = i * TAU / 14 + x
		var lean: float = [0.3, 0.62, 0.95][i % 3]
		var h: float = [0.44, 0.38, 0.3][i % 3]
		var dir := Vector3(sin(a), 0, cos(a))
		var tip := Vector3(0, 0.34, 0) + dir * 0.13 * (1.0 + lean) + Vector3(0, h * 0.62, 0)
		k.put(Kit.turned("ball"), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, lean) * Basis.from_scale(Vector3(0.082, h * 0.62, 0.026)), tip), greens[i % 3])
	k.base = was


func deck() -> void:
	var L: float = Layout.LENGTH
	var B: float = Layout.BEAM
	var I: float = Layout.INSIDE
	# inside: a warm floor, the red carpet, and walls all round it
	sheet(Rect2(I, 0, L - I, B), 0.012, 1, "e9d3b4", "dcc09a")
	sheet(Rect2(I, 4, L - I, 2), 0.02, 2, "b8323f", "eebf57")
	for z in [4.03, 5.97]:
		k.box(Vector3((I + L) / 2, 0.012, z), Vector3(L - I, 0.018, 0.06), GOLD, 0.005)
	wall(I, 0, L, 0, WALL, CREAM, "a9774f")
	wall(L, 0, L, B, WALL, CREAM, "a9774f")
	wall(I, B, L, B, LOW, LILAC)
	for x in [8.6, 12.7, 14.65, 16.5]:
		porthole(Vector3(x, 0.72, 0.09), true)
	for z in [2.0, 5.0]:
		porthole(Vector3(L - 0.09, 0.72, z), false)
	# the bulkhead between inside and out: cut low, so you see over it, with a proper doorway
	wall(I, 0, I, Layout.DOORWAY[0], LOW, LILAC)
	wall(I, Layout.DOORWAY[1], I, B, LOW, LILAC)
	for z in [Layout.DOORWAY[0], Layout.DOORWAY[1]]:
		k.box(Vector3(I, 0, z), Vector3(0.24, 1.3, 0.2), WHITE, 0.04)
	k.box(Vector3(I, 1.24, 5), Vector3(0.26, 0.16, 2.3), WHITE, 0.05)
	k.box(Vector3(I - 0.02, 1.26, 5), Vector3(0.26, 0.09, 1.7), "2f6fd0", 0.03)
	k.box(Vector3(I - 0.42, 0.0, 5), Vector3(0.5, 0.03, 1.5), "2f6fd0", 0.01)
	# somewhere to sit while waiting, and something to look at
	bench(12.9, 3.55, 0.0)
	bench(14.6, 3.55, 0.0)
	bench(9.4, 6.5, 180.0)
	for x in [13.75, 15.6]:
		k.box(Vector3(x - 0.05, 0.56, 0.08), Vector3(0.72, 0.42, 0.05), GOLD, 0.02)
		k.box(Vector3(x - 0.05, 0.6, 0.1), Vector3(0.62, 0.34, 0.05), "7cc3e2", 0.01)
		k.box(Vector3(x - 0.05, 0.6, 0.11), Vector3(0.62, 0.12, 0.05), "2a6fa8", 0.01)
		k.box(Vector3(x - 0.05, 0.7, 0.115), Vector3(0.3, 0.07, 0.05), "ffffff", 0.02)
	for x in [9.0, 13.75]:      # lamps down the corridor wall
		lamp(Vector3(x, 0, 3.72) if x > 10 else Vector3(x, 0, 6.3))


func bench(x: float, z: float, rot: float) -> void:
	var was: Transform3D = k.base
	k.base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(rot)), Vector3(x, 0.02, z))
	k.box(Vector3(0, 0.05, 0), Vector3(1.2, 0.2, 0.42), "2f5fa8", 0.06)
	k.box(Vector3(0, 0.2, 0.03), Vector3(1.0, 0.11, 0.38), "4f86d8", 0.05)
	k.box(Vector3(0, 0.12, -0.2), Vector3(1.2, 0.42, 0.13), "2f5fa8", 0.05)
	for s in [-0.56, 0.56]:
		k.box(Vector3(s, 0.05, 0.02), Vector3(0.14, 0.34, 0.44), "2f5fa8", 0.05)
	k.base = was


func glow(x: float, z: float, r: float) -> void:
	# Lamplight is a soft warm patch laid on the floor: no real lamp, so any number of them costs next to nothing.
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.72, 0.3, 0.42))
	g.set_color(1, Color(1.0, 0.72, 0.3, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = t
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * r * 2.4
	var i := MeshInstance3D.new()
	i.mesh = p
	i.material_override = m
	i.position = Vector3(x, 0.05, z)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(i)


func sign_board(x: float, z: float, col: String, icon: String) -> void:
	# On the far wall of a room, facing you.
	k.box(Vector3(x, 0.62, z), Vector3(0.56, 0.44, 0.06), WHITE, 0.03)
	k.box(Vector3(x, 0.66, z + 0.025), Vector3(0.48, 0.36, 0.05), col, 0.02)
	var f := z + 0.06
	if icon == "bed":
		k.box(Vector3(x, 0.76, f), Vector3(0.34, 0.07, 0.03), "ffffff", 0.01)
		k.box(Vector3(x - 0.16, 0.72, f), Vector3(0.04, 0.22, 0.03), "ffffff", 0.01)
		k.box(Vector3(x + 0.16, 0.72, f), Vector3(0.04, 0.1, 0.03), "ffffff", 0.01)
		k.box(Vector3(x - 0.08, 0.83, f), Vector3(0.1, 0.05, 0.03), "ffffff", 0.01)
	else:
		for s in [-0.1, 0.1]:
			k.box(Vector3(x + s, 0.7, f), Vector3(0.045, 0.28, 0.03), "ffffff", 0.01)
		k.box(Vector3(x - 0.1, 0.86, f), Vector3(0.13, 0.05, 0.03), "ffffff", 0.01)
		k.box(Vector3(x + 0.12, 0.84, f), Vector3(0.08, 0.14, 0.03), "ffffff", 0.01)


func lamp(at: Vector3) -> void:
	k.post(at, 0.03, 0.13, 0.06, GOLD)
	k.tube(at + Vector3(0, 0.05, 0), at + Vector3(0, 0.72, 0), 0.022, GOLD)
	k.post(at + Vector3(0, 0.66, 0), 0.1, 0.19, 0.24, "ffe9a8", 0.02)


func room(r: Rect2i, inner: String, trim: String, door: int, slot: int) -> void:
	# The two far walls stand; the two near ones are cut low. `door`: 0 bottom, 2 top; `slot` is the square it is in.
	var a := Vector2(r.position)
	var b := Vector2(r.end)
	if door == 2:
		wall(a.x, a.y, a.x + slot, a.y, WALL, inner, trim)
		wall(a.x + slot + 1, a.y, b.x, a.y, WALL, inner, trim)
		for s in [0, 1]:
			k.box(Vector3(a.x + slot + s, 0, a.y), Vector3(0.16, WALL + 0.12, 0.22), GOLD, 0.03)
		k.box(Vector3(a.x + slot + 0.5, WALL + 0.02, a.y), Vector3(1.16, 0.13, 0.22), GOLD, 0.03)
	else:
		wall(a.x, a.y, b.x, a.y, WALL, inner, trim)
	wall(b.x, a.y, b.x, b.y, WALL, inner, trim)
	wall(a.x, a.y, a.x, b.y, LOW, LILAC)
	if door == 0:
		wall(a.x, b.y, a.x + slot, b.y, LOW, LILAC)
		wall(a.x + slot + 1, b.y, b.x, b.y, LOW, LILAC)
		for s in [0, 1]:
			k.post(Vector3(a.x + slot + s, 0, b.y), 0.075, 0.085, 0.44, GOLD)
			k.ball(Vector3(a.x + slot + s, 0.5, b.y), Vector3.ONE * 0.09, GOLD)
	else:
		wall(a.x, b.y, b.x, b.y, LOW, LILAC)


func cabin_block() -> void:
	var r: Rect2i = Layout.CABINS
	var o := Vector2(r.position)
	sheet(Rect2(o, r.size), 0.03, 2, "7a5aa6", "b79be0")
	room(r, "e9c79a", "9a6238", 0, 1)
	var quilts := ["3f78d8", "e2617a", "3f78d8", "f0ad3a"]
	for i in 4:
		var x: float = o.x + [0.46, 1.12, 1.88, 2.54][i]
		var z: float = o.y + 0.68
		k.box(Vector3(x, 0.03, o.y + 0.17), Vector3(0.56, 0.66, 0.1), "8a5228", 0.05)
		k.box(Vector3(x, 0.03, z), Vector3(0.54, 0.2, 1.06), "a8683a", 0.04)
		k.box(Vector3(x, 0.2, z), Vector3(0.5, 0.14, 1.02), "ffffff", 0.06)
		k.box(Vector3(x, 0.24, z + 0.2), Vector3(0.55, 0.14, 0.66), quilts[i], 0.06)
		k.box(Vector3(x, 0.255, z - 0.14), Vector3(0.55, 0.14, 0.12), "ffffff", 0.05)
		k.box(Vector3(x, 0.32, z - 0.34), Vector3(0.38, 0.12, 0.24), "ffffff", 0.055)
	# a locker with a lamp on it, and somebody already asleep
	k.box(Vector3(o.x + 1.5, 0.03, o.y + 0.24), Vector3(0.17, 0.36, 0.22), "9a6238", 0.02)
	k.post(Vector3(o.x + 1.5, 0.39, o.y + 0.24), 0.02, 0.05, 0.12, GOLD)
	k.post(Vector3(o.x + 1.5, 0.48, o.y + 0.24), 0.06, 0.11, 0.15, "ffeeb0", 0.02)
	porthole(Vector3(o.x + 0.62, 0.84, o.y + 0.09), true)
	porthole(Vector3(o.x + 2.38, 0.84, o.y + 0.09), true)
	sign_board(o.x + 1.5, o.y + 0.1, "2f6fd0", "bed")
	k.ball(Vector3(o.x + 1.88, 0.5, o.y + 0.36), Vector3(0.17, 0.15, 0.17), "f7cfa8")
	k.ball(Vector3(o.x + 1.88, 0.53, o.y + 0.29), Vector3(0.18, 0.14, 0.14), "6b4226")
	k.ball(Vector3(o.x + 1.88, 0.4, o.y + 0.88), Vector3(0.2, 0.14, 0.36), quilts[2])


func buffet() -> void:
	var r: Rect2i = Layout.BUFFET
	var o := Vector2(r.position)
	sheet(Rect2(o, r.size), 0.03, 1, "fbeed6", "eeb06a")
	room(r, "fbdcae", "c2452f", 2, 2)
	sign_board(o.x + 1.0, o.y + 0.1, "e0632f", "food")
	# the hot counter along the far end, under its lamps
	var x: float = o.x + 3.42
	k.box(Vector3(x, 0.03, o.y + 1.62), Vector3(0.62, 0.42, 2.3), "a8623a", 0.04)
	k.box(Vector3(x, 0.44, o.y + 1.62), Vector3(0.74, 0.07, 2.42), "eef1f6", 0.03)
	var food := [["e8412f", "f4a03c"], ["f7d154", "f7d154"], ["5cb74f", "e8412f"], ["b5622b", "d98a45"]]
	for i in 4:
		var z: float = o.y + 0.75 + i * 0.58
		k.box(Vector3(x, 0.49, z), Vector3(0.52, 0.05, 0.46), "9aa3b8", 0.02)
		for j in 6:
			k.ball(Vector3(x - 0.16 + (j % 3) * 0.16, 0.555, z - 0.1 + int(j / 3.0) * 0.2), Vector3(0.085, 0.06, 0.09), food[i][j % 2])
	k.tube(Vector3(x, 0.5, o.y + 0.5), Vector3(x, 1.06, o.y + 0.5), 0.02, "c9ccd8")
	k.tube(Vector3(x, 0.5, o.y + 2.76), Vector3(x, 1.06, o.y + 2.76), 0.02, "c9ccd8")
	k.tube(Vector3(x, 1.06, o.y + 0.5), Vector3(x, 1.06, o.y + 2.76), 0.02, "c9ccd8")
	for i in 3:
		k.post(Vector3(x, 0.9, o.y + 0.95 + i * 0.68), 0.04, 0.12, 0.13, "ffdf8a", 0.02)
	for t in [[0.95, 1.0], [0.95, 2.15], [2.2, 1.95]]:
		var c := Vector3(o.x + t[0], 0.03, o.y + t[1])
		k.post(c, 0.05, 0.16, 0.4, "8a5228")
		k.post(c + Vector3(0, 0.28, 0), 0.36, 0.38, 0.14, "ffffff", 0.03)
		k.post(c + Vector3(0.1, 0.42, 0.06), 0.11, 0.09, 0.025, "dfe9f5", 0.01)
		k.ball(c + Vector3(0.1, 0.47, 0.06), Vector3(0.07, 0.045, 0.07), "f4a03c")
		k.post(c + Vector3(-0.13, 0.42, -0.08), 0.05, 0.04, 0.11, "8ed3f0", 0.01)
		for s in [-1.0, 1.0]:
			chair(c + Vector3(s * 0.56, -0.01, 0), -90.0 * s)
	diner("pensioner", o.x + 0.42, o.y + 1.0, 90, "sit")
	diner("party", o.x + 1.48, o.y + 1.0, -90, "sit")
	diner("regular", o.x + 0.42, o.y + 2.15, 90, "sit")
	diner("culture", o.x + 2.73, o.y + 1.95, -90, "sit")
	diner("chef", o.x + 3.42 - 0.62, o.y + 1.02, 90, "serve")


func chair(at: Vector3, rot: float) -> void:
	var was: Transform3D = k.base
	k.base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(rot)), at)
	k.box(Vector3(0, 0.2, 0), Vector3(0.36, 0.08, 0.34), "c2452f", 0.03)
	k.box(Vector3(0, 0.22, -0.17), Vector3(0.36, 0.42, 0.07), "a8623a", 0.03)
	for s in [-0.14, 0.14]:
		for z in [-0.13, 0.13]:
			k.tube(Vector3(s, 0, z), Vector3(s, 0.22, z), 0.02, "8a5228")
	k.base = was


func diner(kind: String, x: float, z: float, rot: float, pose: String, y: float = 0.03) -> void:
	var was: Transform3D = k.base
	k.base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(rot)), Vector3(x, y, z))
	Folk.person(k, kind, pose)
	k.base = was


# ---------------------------------------------------------------- out in the open
func pool() -> void:
	var r := Rect2(Layout.POOL)
	var a: Vector2 = r.position
	var mid := Vector3(r.get_center().x, 0, r.get_center().y)
	# a white surround standing proud of the deck, tiles inside it, and the water a little way down
	for s in [[mid + Vector3(0, 0, -1.87), Vector3(4, 0.24, 0.26)], [mid + Vector3(0, 0, 1.87), Vector3(4, 0.24, 0.26)], [mid + Vector3(-1.87, 0, 0), Vector3(0.26, 0.24, 4)], [mid + Vector3(1.87, 0, 0), Vector3(0.26, 0.24, 4)]]:
		k.box(s[0], s[1], "ffffff", 0.06)
	for i in 10:
		var o: float = -1.62 + i * 0.36
		for s in [Vector3(o, 0.215, -1.87), Vector3(o, 0.215, 1.87)]:
			k.box(mid + s, Vector3(0.2, 0.035, 0.27), "4a9be0", 0.01)
		for s in [Vector3(-1.87, 0.215, o), Vector3(1.87, 0.215, o)]:
			k.box(mid + s, Vector3(0.27, 0.035, 0.2), "4a9be0", 0.01)
	sheet(Rect2(a + Vector2(0.2, 0.2), Vector2(3.6, 3.6)), 0.13, 4, "35b6ec", "a5e8ff")
	# steps, a ball and three people who are not getting out
	for z in [-0.17, 0.17]:
		k.tube(mid + Vector3(1.55, 0.1, z), mid + Vector3(1.7, 0.56, z), 0.024, "dfe3ee")
		k.tube(mid + Vector3(1.7, 0.56, z), mid + Vector3(2.02, 0.5, z), 0.024, "dfe3ee")
		k.tube(mid + Vector3(2.02, 0.5, z), mid + Vector3(2.06, 0.0, z), 0.024, "dfe3ee")
	k.ball(mid + Vector3(0.35, 0.3, 0.5), Vector3.ONE * 0.19, "ffffff")
	k.ball(mid + Vector3(0.35, 0.3, 0.5), Vector3(0.195, 0.195, 0.09), "e8412f", Vector3(0, 45, 0))
	for s in [["swimmer", -0.95, -0.6, 210.0, "ffd83d"], ["party", 0.5, -0.85, 250.0, "ff5fa8"], ["pensioner", -0.5, 0.95, 300.0, "f0542d"]]:
		diner(s[0], mid.x + float(s[1]), mid.z + float(s[2]), s[3], "swim", 0.12)
		k.ring(Vector3(mid.x + float(s[1]), 0.2, mid.z + float(s[2])), 0.26, 0.085, s[4])


func lounger(x: float, z: float, facing: float) -> void:
	var was: Transform3D = k.base
	k.base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(facing)), Vector3(x, 0, z))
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
	k.base = was


func parasol(x: float, z: float, col: String) -> void:
	k.post(Vector3(x, 0, z), 0.16, 0.18, 0.07, "ffffff")
	k.tube(Vector3(x, 0, z), Vector3(x, 1.5, z), 0.028, "fbf9f6")
	for i in 10:
		var p := PackedVector3Array()
		var q := PackedVector3Array()
		var t := PackedInt32Array()
		var steps := 5
		for j in steps + 1:
			var f: float = float(j) / steps
			var ring: float = sin(f * PI * 0.42) / sin(PI * 0.42) * 0.86
			var y: float = 1.24 + 0.36 * cos(f * PI * 0.5)
			for e in 2:
				var a: float = (i + e) * TAU / 10
				p.append(Vector3(x + cos(a) * ring, y, z + sin(a) * ring))
				q.append(Vector3(cos(a) * f * 0.8, 1.0, sin(a) * f * 0.8).normalized())
			if j > 0:
				var b: int = j * 2
				t.append_array([b - 2, b - 1, b, b, b - 1, b + 1])
		k.put([p, q, Kit.facing(p, q, t)], Transform3D.IDENTITY, col if i % 2 else "ffffff")
	k.ball(Vector3(x, 1.63, z), Vector3.ONE * 0.05, GOLD)


func trimmings() -> void:
	for l in Layout.LOUNGERS:
		lounger(l[0], l[1], 0.0 if float(l[1]) < 5.0 else 180.0)
	for p in Layout.PARASOLS:
		parasol(p[0], p[1], p[2])
	for p in Layout.PLANTS:
		plant(p[0], p[1], 1.25)
	for g in Layout.GLOWS:
		glow(g[0], g[1], g[2])
	# two sunbathers
	for s in [[2.75, 1.15, 0.0, "regular"], [5.2, 8.75, 180.0, "culture"]]:
		var was: Transform3D = k.base
		k.base = was * Transform3D(Basis(Vector3.UP, deg_to_rad(s[2])), Vector3(s[0], -0.02, s[1]))
		Folk.person(k, s[3], "lie")
		k.base = was


# ---------------------------------------------------------------- the crowd
func people() -> void:
	for kind in Layout.KINDS:
		var n := 0
		for p in d.people:
			if p["kind"] == kind:
				n += 1
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true      # the Compatibility renderer multiplies by it, set or not
		mm.use_custom_data = true
		mm.mesh = Folk.make(kind, "walk").mesh()
		mm.instance_count = n
		for j in n:
			mm.set_instance_color(j, Color.WHITE)
		mm.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(Layout.LENGTH + 4, 4, Layout.BEAM + 4))
		var i := MultiMeshInstance3D.new()
		i.multimesh = mm
		i.material_override = toy
		add_child(i)
		crowd[kind] = mm


func show_people() -> void:
	var at := {}
	for p in d.people:
		var kind: String = p["kind"]
		var i: int = at.get(kind, 0)
		at[kind] = i + 1
		var u: Vector2 = p["pos"] / 30.0
		var mm: MultiMesh = crowd[kind]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI / 2 - float(p["face"])), Vector3(u.x, 0.02, u.y)))
		mm.set_instance_custom_data(i, Color(p["phase"], 1.0, 0, 0))
