extends RefCounted
## What the tin is made of: the pictures in art/, the fonts, and where on the picture everything lies (art/tin.json).
## Other pictures under the same names replace these, whatever their size: only the shares of the frame in tin.json count.

const PICTURES := ["body", "cap", "knob", "key_back", "key_pause", "key_forward", "tag"]
const BIGGEST := 4096                # pixels on a side

var spots := {}                      # tin.json
var pictures := {}
var where := {}                      # the part of the frame each picture covers
var fonts := {}
var noise: ImageTexture
var solid: BitMap                    # where the body is, one bit for each unit of the frame
var is_plain := false
var _hand: Font
var problems := []


## Reads files, so not in the middle of a picture. Nothing in here touches a window.
func load_from(folder: String) -> void:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(folder.path_join("tin.json"))) == OK and json.data is Dictionary:
		spots = json.data
	else:
		problems.append("tin.json")
		return
	for name_ in PICTURES:
		var image := Image.new()
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(name_ + ".png"))
		if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK or maxi(image.get_width(), image.get_height()) > BIGGEST:
			problems.append(name_ + ".png")
			continue
		if name_ == "body":
			solid = _solid(image)
		# Only the part with something on it, and where in the frame that is.
		var used := image.get_used_rect()
		var all := rect("tag_frame") if name_ == "tag" else Rect2(0, 0, spots.frame[0], spots.frame[1])
		var share := all.size / Vector2(image.get_size())
		var part := image.get_region(used)
		part.generate_mipmaps()
		pictures[name_] = ImageTexture.create_from_image(part)
		where[name_] = Rect2(all.position + Vector2(used.position) * share, Vector2(used.size) * share)
	for name_ in spots.fonts:
		var files: Array = spots.fonts[name_]
		var font: FontFile
		var more: Array[Font] = []
		for file in files:
			var one := FontFile.new()
			one.data = FileAccess.get_file_as_bytes(folder.path_join("fonts").path_join(file))
			if one.data.is_empty():
				problems.append(file)
			elif font == null:
				font = one
			else:
				more.append(one)
		if font != null:
			font.fallbacks = more
		fonts[name_] = font if font != null else ThemeDB.fallback_font
	noise = _noise()


## For whoever can't read handwriting.
func use_plain(yes: bool) -> void:
	if not fonts.has("hand"):
		return
	if _hand == null:
		_hand = fonts.hand
	is_plain = yes
	fonts.hand = fonts.bold if yes else _hand


## Printed letters are wider than written ones of the same size.
func size_of(font: String) -> float:
	return 0.76 if is_plain and font == "hand" else 1.0


func _solid(image: Image) -> BitMap:
	var small: Image = image.duplicate()
	small.resize(int(spots.frame[0]), int(spots.frame[1]), Image.INTERPOLATE_BILINEAR)
	var out := BitMap.new()
	out.create_from_image_alpha(small, 0.5)
	return out


static func _noise() -> ImageTexture:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var image := Image.create_empty(128, 64, false, Image.FORMAT_LA8)
	for y in 64:
		for x in 128:
			image.set_pixel(x, y, Color(1, 1, 1, dice.randf() * dice.randf()))
	return ImageTexture.create_from_image(image)


## Whether a point of the frame lies on the body.
func is_body(p: Vector2) -> bool:
	return solid != null and Rect2(Vector2.ZERO, solid.get_size()).has_point(p) and solid.get_bitv(Vector2i(p))


func rect(name_: String) -> Rect2:
	var r: Array = spots[name_]
	return Rect2(r[0], r[1], r[2], r[3])


func point(name_: String) -> Vector2:
	return Vector2(spots[name_][0], spots[name_][1])


## A text cut to a width, with three dots.
static func cut(font: Font, text: String, size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
		return text
	var few := 0
	var many := text.length()
	while few < many:
		var middle := (few + many + 1) / 2
		if font.get_string_size(text.left(middle).strip_edges() + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			few = middle
		else:
			many = middle - 1
	return text.left(few).strip_edges() + "…"
