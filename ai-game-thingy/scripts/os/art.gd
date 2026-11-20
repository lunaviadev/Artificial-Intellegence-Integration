class_name Art
## Art loader. Your art goes in res://art/ophia/<expression>.png (160x160) and
## res://art/cg/<ending_id>.png (640x360). Missing files fall back to generated placeholders.

const EXPRESSIONS := ["neutral", "happy", "love", "sad", "crying", "angry", "tired", "working", "paranoid", "sleeping"]

static var _cache := {}


const BASE := "res://art/ophia/ophia.png"   # one sprite used for every mood (tinted in room.cam)


## Per-expression file if you draw one, else the shared base sprite, else a placeholder.
static func ophia(expr: String) -> Texture2D:
	if not EXPRESSIONS.has(expr):
		expr = "neutral"
	var path := "res://art/ophia/%s.png" % expr
	if ResourceLoader.exists(path):
		return load(path)
	if ResourceLoader.exists(BASE):
		return load(BASE)
	if not _cache.has(expr):
		_cache[expr] = ImageTexture.create_from_image(_placeholder(expr))
	return _cache[expr]


## True when this mood has its own drawn sprite (so no tint effects are needed).
static func has_own_sprite(expr: String) -> bool:
	return ResourceLoader.exists("res://art/ophia/%s.png" % expr)


static func is_placeholder(expr: String) -> bool:
	return not has_own_sprite(expr) and not ResourceLoader.exists(BASE)


static func cg(id: String) -> Texture2D:
	var path := "res://art/cg/%s.png" % id
	if ResourceLoader.exists(path):
		return load(path)
	return null


# ------------------------------------------------------------------ placeholder silhouette

static func _placeholder(expr: String) -> Image:
	var img := Image.create_empty(160, 160, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hair := Color("#3b1530")
	var hair_hi := Color("#6a2550")
	var skin := Color("#f1dfe8")
	var hoodie := Color("#26202f")
	var line := Color("#0b0a0f")
	var pink := Color("#ff2e88")
	# back hair
	_ellipse(img, Vector2(80, 70), Vector2(46, 52), hair)
	_rect(img, Rect2i(36, 70, 88, 70), hair)
	# body / hoodie
	_ellipse(img, Vector2(80, 160), Vector2(58, 44), hoodie)
	_rect(img, Rect2i(62, 112, 36, 14), skin)
	# heart on hoodie
	for p in [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(1, 3)]:
		_rect(img, Rect2i(98 + p.x * 2, 138 + p.y * 2, 2, 2), pink)
	# face
	_ellipse(img, Vector2(80, 72), Vector2(32, 36), skin)
	# bangs
	for i in 7:
		var x := 48 + i * 10
		_tri(img, Vector2i(x, 36), Vector2i(x + 12, 36), Vector2i(x + 6, 56 + (i % 2) * 6), hair)
	_rect(img, Rect2i(46, 30, 68, 10), hair)
	_rect(img, Rect2i(52, 32, 20, 2), hair_hi)
	# side locks
	_rect(img, Rect2i(44, 50, 8, 60), hair)
	_rect(img, Rect2i(108, 50, 8, 60), hair)
	# ears of the bunny clip
	_rect(img, Rect2i(102, 22, 5, 14), pink)
	_rect(img, Rect2i(109, 24, 5, 12), pink)
	_face(img, expr, line, pink)
	# dither shading on the left half of the hoodie
	for y in range(118, 160):
		for x in range(22, 80):
			if (x + y) % 2 == 0 and img.get_pixel(x, y).a > 0.5 and img.get_pixel(x, y) == hoodie:
				img.set_pixel(x, y, hoodie.darkened(0.35))
	return img


static func _face(img: Image, expr: String, line: Color, pink: Color) -> void:
	var ey := 74
	var lx := 66
	var rx := 90
	var blush := Color("#ff9cc4")
	match expr:
		"happy":
			_arc(img, lx, ey, line)
			_arc(img, rx, ey, line)
			_rect(img, Rect2i(74, 92, 12, 2), line)
			_rect(img, Rect2i(76, 94, 8, 2), line)
		"love":
			_heart(img, lx - 1, ey - 2, pink)
			_heart(img, rx - 1, ey - 2, pink)
			_rect(img, Rect2i(74, 92, 12, 2), line)
			_rect(img, Rect2i(58, 84, 8, 3), blush)
			_rect(img, Rect2i(94, 84, 8, 3), blush)
		"sad":
			_rect(img, Rect2i(lx, ey, 5, 5), line)
			_rect(img, Rect2i(rx, ey, 5, 5), line)
			_rect(img, Rect2i(lx - 2, ey - 6, 7, 2), line)
			_rect(img, Rect2i(rx, ey - 6, 7, 2), line)
			_rect(img, Rect2i(76, 96, 8, 2), line)
		"crying":
			_rect(img, Rect2i(lx, ey + 2, 6, 2), line)
			_rect(img, Rect2i(rx, ey + 2, 6, 2), line)
			_rect(img, Rect2i(lx + 1, ey + 5, 3, 16), Color("#7fd6ff"))
			_rect(img, Rect2i(rx + 2, ey + 5, 3, 16), Color("#7fd6ff"))
			_rect(img, Rect2i(74, 94, 12, 4), line)
		"angry":
			_rect(img, Rect2i(lx, ey, 6, 4), line)
			_rect(img, Rect2i(rx, ey, 6, 4), line)
			_tri(img, Vector2i(lx - 3, ey - 8), Vector2i(lx + 8, ey - 3), Vector2i(lx - 3, ey - 5), line)
			_tri(img, Vector2i(rx + 9, ey - 8), Vector2i(rx - 2, ey - 3), Vector2i(rx + 9, ey - 5), line)
			_rect(img, Rect2i(74, 94, 12, 2), line)
		"tired":
			_rect(img, Rect2i(lx, ey + 2, 7, 2), line)
			_rect(img, Rect2i(rx, ey + 2, 7, 2), line)
			_rect(img, Rect2i(lx, ey + 6, 7, 1), Color("#b49ab0"))
			_rect(img, Rect2i(rx, ey + 6, 7, 1), Color("#b49ab0"))
			_rect(img, Rect2i(77, 94, 6, 2), line)
		"working":
			_rect(img, Rect2i(lx - 4, ey - 3, 14, 10), line)
			_rect(img, Rect2i(rx - 2, ey - 3, 14, 10), line)
			_rect(img, Rect2i(lx - 2, ey - 1, 10, 6), Color("#c6ff3d"))
			_rect(img, Rect2i(rx, ey - 1, 10, 6), Color("#c6ff3d"))
			_rect(img, Rect2i(76, 94, 8, 2), line)
		"paranoid":
			_rect(img, Rect2i(lx - 2, ey - 3, 10, 10), Color.WHITE)
			_rect(img, Rect2i(rx - 2, ey - 3, 10, 10), Color.WHITE)
			_rect(img, Rect2i(lx + 2, ey + 1, 2, 2), Color("#ff3b30"))
			_rect(img, Rect2i(rx + 2, ey + 1, 2, 2), Color("#ff3b30"))
			_rect(img, Rect2i(lx - 2, ey + 9, 10, 2), Color("#8a5a7a"))
			_rect(img, Rect2i(rx - 2, ey + 9, 10, 2), Color("#8a5a7a"))
			_rect(img, Rect2i(72, 94, 16, 2), line)
		"sleeping":
			_rect(img, Rect2i(lx, ey + 2, 7, 2), line)
			_rect(img, Rect2i(rx, ey + 2, 7, 2), line)
			_rect(img, Rect2i(78, 94, 4, 3), line)
			for z in [[118, 40], [126, 30], [132, 20]]:
				_rect(img, Rect2i(z[0], z[1], 6, 1), pink)
				_rect(img, Rect2i(z[0], z[1] + 5, 6, 1), pink)
				_tri(img, Vector2i(z[0] + 5, z[1]), Vector2i(z[0] + 6, z[1] + 1), Vector2i(z[0], z[1] + 5), pink)
		_:
			_rect(img, Rect2i(lx, ey, 5, 6), line)
			_rect(img, Rect2i(rx, ey, 5, 6), line)
			_rect(img, Rect2i(lx + 1, ey + 1, 2, 2), Color.WHITE)
			_rect(img, Rect2i(rx + 1, ey + 1, 2, 2), Color.WHITE)
			_rect(img, Rect2i(76, 94, 8, 2), line)


static func _rect(img: Image, r: Rect2i, c: Color) -> void:
	img.fill_rect(r.intersection(Rect2i(0, 0, img.get_width(), img.get_height())), c)


static func _ellipse(img: Image, c: Vector2, r: Vector2, col: Color) -> void:
	for y in range(int(c.y - r.y), int(c.y + r.y) + 1):
		for x in range(int(c.x - r.x), int(c.x + r.x) + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2((x - c.x) / r.x, (y - c.y) / r.y)
			if d.length_squared() <= 1.0:
				img.set_pixel(x, y, col)


static func _tri(img: Image, a: Vector2i, b: Vector2i, c: Vector2i, col: Color) -> void:
	var minx := mini(a.x, mini(b.x, c.x))
	var maxx := maxi(a.x, maxi(b.x, c.x))
	var miny := mini(a.y, mini(b.y, c.y))
	var maxy := maxi(a.y, maxi(b.y, c.y))
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var p := Vector2(x, y)
			if Geometry2D.point_is_inside_triangle(p, Vector2(a), Vector2(b), Vector2(c)):
				img.set_pixel(x, y, col)


static func _arc(img: Image, x: int, y: int, col: Color) -> void:
	_rect(img, Rect2i(x, y + 2, 2, 2), col)
	_rect(img, Rect2i(x + 2, y, 3, 2), col)
	_rect(img, Rect2i(x + 5, y + 2, 2, 2), col)


static func _heart(img: Image, x: int, y: int, col: Color) -> void:
	var rows := [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]
	for ry in rows.size():
		for rx in rows[ry].length():
			if rows[ry][rx] == "#":
				img.set_pixel(x + rx, y + ry, col)
