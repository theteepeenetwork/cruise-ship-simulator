extends RefCounted
# A box of toy bricks: rounded boxes, turned shapes and tubes, all poured into one mesh with coloured corners, so that
# a whole deck of furniture is a single thing for the graphics card to draw.

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var limb := PackedVector2Array()       # people only: which way this corner swings when they walk, and the height it swings from
var idx := PackedInt32Array()
var base := Transform3D.IDENTITY       # where the next pieces go
var swing := Vector2.ZERO
var skin := false                      # what is put down next is somebody's skin: the shader flushes it with their mood

static var cache := {}


func put(src: Array, xf: Transform3D, col: String, shade: float = 1.0) -> void:
	var t: Transform3D = base * xf
	var first: int = v.size()
	v.append_array(t * (src[0] as PackedVector3Array))
	n.append_array(Transform3D(t.basis.inverse().transposed(), Vector3.ZERO) * (src[1] as PackedVector3Array))
	var k := PackedColorArray()
	k.resize((src[0] as PackedVector3Array).size())
	var paint := Color(col) * shade
	paint.a = 0.5 if skin else 1.0
	k.fill(paint)
	c.append_array(k)
	var l := PackedVector2Array()
	l.resize(k.size())
	l.fill(swing)
	limb.append_array(l)
	var flip: bool = t.basis.determinant() < 0.0
	var s: PackedInt32Array = src[2]
	for i in range(0, s.size(), 3):
		idx.append(first + s[i])
		idx.append(first + s[i + (2 if flip else 1)])
		idx.append(first + s[i + (1 if flip else 2)])


func mesh() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = limb
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static func turn(deg: Vector3) -> Basis:
	return Basis.from_euler(deg * PI / 180.0)


# ---------------------------------------------------------------- pieces. `at` is the middle of the bottom.
func box(at: Vector3, size: Vector3, col: String, r: float = 0.04, rot: Vector3 = Vector3.ZERO) -> void:
	put(rounded(size, r), Transform3D(turn(rot), at + Vector3(0, size.y * 0.5, 0)), col)


func ball(at: Vector3, size: Vector3, col: String, rot: Vector3 = Vector3.ZERO) -> void:
	put(turned(size[size.max_axis_index()]), Transform3D(turn(rot) * Basis.from_scale(size), at), col)


func post(at: Vector3, top: float, bottom: float, h: float, col: String, r: float = 0.02, rot: Vector3 = Vector3.ZERO) -> void:
	put(lathe(top, bottom, h, minf(r, minf(h, maxf(top, bottom)) * 0.45)), Transform3D(turn(rot), at), col)


func tube(a: Vector3, b: Vector3, r: float, col: String) -> void:
	var d: Vector3 = b - a
	if d.length() < 0.0001:
		return
	put(lathe(r, r, d.length() + r * 1.4, r * 0.7, 6), Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), a - d.normalized() * r * 0.7), col)


func ring(at: Vector3, big: float, thick: float, col: String, rot: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> void:
	put(torus(big, thick), Transform3D(turn(rot) * Basis.from_scale(sc), at), col)


func flat(pts: PackedVector2Array, y: float, col: String) -> void:
	# A level sheet cut to a shape.
	var p := PackedVector3Array()
	var q := PackedVector3Array()
	for a in pts:
		p.append(Vector3(a.x, y, a.y))
		q.append(Vector3.UP)
	put([p, q, up_facing(p, Geometry2D.triangulate_polygon(pts))], Transform3D.IDENTITY, col)


func band(pts: PackedVector2Array, top: float, bottom: float, col: String, tuck: float = 0.0) -> void:
	# The side of the ship: a strip hung from an outline, leaning in by `tuck` at the bottom. Corners are smoothed.
	var p := PackedVector3Array()
	var q := PackedVector3Array()
	var t := PackedInt32Array()
	for i in pts.size():
		var a: Vector2 = pts[i]
		var d: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var out := Vector2(-d.y, d.x)
		p.append(Vector3(a.x, top, a.y))
		p.append(Vector3(a.x - out.x * tuck, bottom, a.y - out.y * tuck))
		q.append(Vector3(out.x, 0, out.y))
		q.append(Vector3(out.x, 0, out.y))
		if i > 0:
			var k: int = i * 2
			t.append_array([k - 2, k - 1, k, k, k - 1, k + 1])
	put([p, q, facing(p, q, t)], Transform3D.IDENTITY, col)


# ---------------------------------------------------------------- shapes
static func facing(p: PackedVector3Array, q: PackedVector3Array, t: PackedInt32Array) -> PackedInt32Array:
	# Godot's front faces run clockwise: turn round any triangle that disagrees with its normals.
	var out := PackedInt32Array()
	for i in range(0, t.size(), 3):
		var a: Vector3 = p[t[i]]
		var cross: Vector3 = (p[t[i + 1]] - a).cross(p[t[i + 2]] - a)
		if cross.dot(q[t[i]] + q[t[i + 1]] + q[t[i + 2]]) > 0.0:
			out.append_array([t[i], t[i + 2], t[i + 1]])
		else:
			out.append_array([t[i], t[i + 1], t[i + 2]])
	return out


static func up_facing(p: PackedVector3Array, t: PackedInt32Array) -> PackedInt32Array:
	var q := PackedVector3Array()
	q.resize(p.size())
	q.fill(Vector3.UP)
	return facing(p, q, t)


static func rounded(size: Vector3, r: float) -> Array:
	r = minf(r, minf(size.x, minf(size.y, size.z)) * 0.499)
	var key := "b%.3f,%.3f,%.3f,%.3f" % [size.x, size.y, size.z, r]
	if cache.has(key):
		return cache[key]
	var hs: Vector3 = size * 0.5
	var p := PackedVector3Array()
	var q := PackedVector3Array()
	var t := PackedInt32Array()
	var axes := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD], [Vector3.BACK, Vector3.UP, Vector3.LEFT],
		[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT], [Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.RIGHT, Vector3.BACK, Vector3.DOWN]]
	for a in axes:
		var hu: float = absf((a[0] as Vector3).dot(hs))
		var hv: float = absf((a[1] as Vector3).dot(hs))
		var hn: float = absf((a[2] as Vector3).dot(hs))
		var us: Array[float] = []
		var vs: Array[float] = []
		for i in 2:
			us.append(-hu + r * i)
			vs.append(-hv + r * i)
		for i in 2:
			us.append(-us[1 - i])
			vs.append(-vs[1 - i])
		var first: int = p.size()
		for j in 4:
			for i in 4:
				var at: Vector3 = (a[0] as Vector3) * us[i] + (a[1] as Vector3) * vs[j] + (a[2] as Vector3) * hn
				var core: Vector3 = at.clamp(-hs + Vector3.ONE * r, hs - Vector3.ONE * r)
				var out: Vector3 = (at - core).normalized()
				p.append(core + out * r)
				q.append(out)
		for j in 3:
			for i in 3:
				var b: int = first + j * 4 + i
				t.append_array([b, b + 4, b + 1, b + 1, b + 4, b + 5])
	cache[key] = [p, q, facing(p, q, t)]
	return cache[key]


static func spin(key: String, profile: Array, sides: int) -> Array:
	# profile: [radius, height, normal out, normal up] from bottom to top
	var p := PackedVector3Array()
	var q := PackedVector3Array()
	var t := PackedInt32Array()
	for s in sides + 1:
		var a: float = TAU * s / sides
		for e in profile:
			p.append(Vector3(cos(a) * float(e[0]), e[1], sin(a) * float(e[0])))
			q.append(Vector3(cos(a) * float(e[2]), e[3], sin(a) * float(e[2])))
	var m: int = profile.size()
	for s in sides:
		for i in m - 1:
			var b: int = s * m + i
			t.append_array([b, b + 1, b + m, b + m, b + 1, b + m + 1])
	cache[key] = [p, q, facing(p, q, t)]
	return cache[key]


static func turned(size: float) -> Array:
	# A ball, with no more sides than its size deserves.
	var sides: int = 14 if size > 0.3 else (10 if size > 0.1 else 6)
	var rings: int = 8 if size > 0.3 else (6 if size > 0.1 else 4)
	var key := "ball%d" % sides
	if cache.has(key):
		return cache[key]
	var prof := []
	for i in rings + 1:
		var a: float = -PI / 2 + PI * i / rings
		prof.append([cos(a), sin(a), cos(a), sin(a)])
	return spin(key, prof, sides)


static func lathe(top: float, bottom: float, h: float, r: float, sides: int = 0) -> Array:
	if sides == 0:
		sides = 16 if maxf(top, bottom) > 0.2 else 10
	var key := "l%.3f,%.3f,%.3f,%.3f,%d" % [top, bottom, h, r, sides]
	if cache.has(key):
		return cache[key]
	var prof := [[0.0, 0.0, 0.0, -1.0]]
	for i in 2:
		var a: float = -PI / 2 + PI / 2 * i
		prof.append([maxf(bottom - r, 0.0) + cos(a) * minf(r, bottom), r + sin(a) * r, cos(a), sin(a)])
	for i in 2:
		var a2: float = PI / 2 * i
		prof.append([maxf(top - r, 0.0) + cos(a2) * minf(r, top), h - r + sin(a2) * r, cos(a2), sin(a2)])
	prof.append([0.0, h, 0.0, 1.0])
	return spin(key, prof, sides)


static func torus(big: float, thick: float) -> Array:
	var key := "t%.3f,%.3f" % [big, thick]
	if cache.has(key):
		return cache[key]
	var prof := []
	for i in 7:
		var a: float = TAU * i / 6.0
		prof.append([big + cos(a) * thick, sin(a) * thick, cos(a), sin(a)])
	return spin(key, prof, 16)
