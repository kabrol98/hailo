extends SceneTree
## Tiles images into one labelled contact sheet and prints per-image stats.
##
##   godot --headless --path <repo> --script tools/contact_sheet.gd -- \
##       [--cols=N] [--tile=W] [--title=TEXT] out.png in1.png in2.jpg <dir> ...
##
## Inputs are PNG / JPG / WebP files, or folders of them (sorted by name).
## Relative paths resolve against the shell's working directory ($PWD), not
## the project folder Godot switches to. Always pass --path: without a project
## Godot opens the project manager and the run hangs.
## The output is PNG, or JPEG when it ends in .jpg.
##
## For each image it prints mean luminance (Rec. 709 luma of the sRGB values,
## 0-1), mean saturation (HSV saturation weighted by brightness, so near-black
## pixels don't count, 0-1) and contrast (standard deviation of the luma). Over-fogged stills read as low contrast; over-saturated haze as high
## saturation. See README "Visual QA tools" for typical values.
## Labels use a built-in 5x7 bitmap font (headless Godot can't draw text).

const EXTS := ["png", "jpg", "jpeg", "webp"]
const BG := Color(0.09, 0.09, 0.1)
const FG := Color(0.92, 0.92, 0.88)
const DIM := Color(0.6, 0.62, 0.6)
const PAD := 6
const SCALE := 2           # font pixel size
const LABEL_H := 2 * (7 * SCALE + 4) + 4   # two text lines
const STATS_SIZE := 192    # images are measured at this width


func _init() -> void:
	quit(_main(Array(OS.get_cmdline_user_args())))


func _main(args: Array) -> int:
	var cols := 0
	var tile := 480
	var title := ""
	var paths: Array = []
	for a in args:
		if a == "--help" or a == "-h":
			print(_usage())
			return 0
		elif a.begins_with("--cols="):
			cols = int(a.get_slice("=", 1))
		elif a.begins_with("--tile="):
			tile = maxi(int(a.get_slice("=", 1)), 64)
		elif a.begins_with("--title="):
			title = a.split("=", true, 1)[1]
		elif a.begins_with("--"):
			printerr("contact_sheet: unknown option %s\n%s" % [a, _usage()])
			return 2
		else:
			paths.append(_abs(a))
	if paths.size() < 2:
		printerr(_usage())
		return 2
	var out: String = paths.pop_front()
	var files := _expand(paths, out)
	if files.is_empty():
		printerr("contact_sheet: no PNG / JPG / WebP images in the inputs")
		return 1

	var imgs: Array = []
	for f in files:
		var img := Image.load_from_file(f)
		if img == null or img.is_empty():
			printerr("contact_sheet: can't read %s" % f)
			continue
		img.convert(Image.FORMAT_RGB8)
		imgs.append({"path": f, "img": img, "stats": _stats(img)})
	if imgs.is_empty():
		return 1

	# table
	print("%-34s %6s %6s %8s %10s" % ["image", "lum", "sat", "contrast", "size"])
	for e in imgs:
		var s: Dictionary = e.stats
		print("%-34s %6.3f %6.3f %8.3f %10s  %s" % [_name(e.path), s.lum, s.sat, s.contrast,
			"%dx%d" % [e.img.get_width(), e.img.get_height()], e.path])

	# sheet
	var n := imgs.size()
	if cols <= 0:
		cols = mini(n, maxi(1, ceili(sqrt(float(n)))))
	var rows := ceili(float(n) / cols)
	var first: Image = imgs[0].img
	var th := int(round(tile * float(first.get_height()) / first.get_width()))
	var title_h := (7 * SCALE + 2 * PAD + 2) if title != "" else 0
	var w := PAD + cols * (tile + PAD)
	var h := title_h + PAD + rows * (th + LABEL_H + PAD)
	var sheet := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	sheet.fill(BG)
	if title != "":
		_text(sheet, PAD, PAD + 1, title, FG, w - 2 * PAD)
	for i in n:
		var e: Dictionary = imgs[i]
		var x := PAD + (i % cols) * (tile + PAD)
		var y := title_h + PAD + (i / cols) * (th + LABEL_H + PAD)
		var img: Image = e.img
		# fit inside the tile, keeping the aspect ratio
		var k := minf(float(tile) / img.get_width(), float(th) / img.get_height())
		var sw := maxi(int(img.get_width() * k), 1)
		var shh := maxi(int(img.get_height() * k), 1)
		var small := img.duplicate() as Image
		small.resize(sw, shh, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(small, Rect2i(0, 0, sw, shh), Vector2i(x + (tile - sw) / 2, y + (th - shh) / 2))
		var s: Dictionary = e.stats
		_text(sheet, x, y + th + 4, _name(e.path), FG, tile)
		_text(sheet, x, y + th + 4 + 7 * SCALE + 4, "L %.2f  S %.2f  C %.2f" % [s.lum, s.sat, s.contrast], DIM, tile)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err := sheet.save_jpg(out, 0.9) if out.get_extension().to_lower() in ["jpg", "jpeg"] else sheet.save_png(out)
	if err != OK:
		printerr("contact_sheet: couldn't write %s (%s)" % [out, error_string(err)])
		return 1
	print("contact sheet: %s (%d images, %dx%d)" % [out, n, w, h])
	return 0


func _usage() -> String:
	return "usage: godot --headless --path <repo> --script tools/contact_sheet.gd -- [--cols=N] [--tile=W] [--title=TEXT] out.png <image or dir>..."


func _abs(p: String) -> String:
	if p.is_absolute_path():
		return p
	var cwd := OS.get_environment("PWD")
	return cwd.path_join(p).simplify_path() if cwd != "" else ProjectSettings.globalize_path("res://" + p)


## Files and folders -> sorted image files (folders are not recursed).
func _expand(paths: Array, out: String) -> Array:
	var files: Array = []
	for p in paths:
		if DirAccess.dir_exists_absolute(p):
			var names := Array(DirAccess.get_files_at(p))
			names.sort()
			for f in names:
				var full: String = p.path_join(f)
				if f.get_extension().to_lower() in EXTS and full != out:
					files.append(full)
		elif FileAccess.file_exists(p):
			files.append(p)
		else:
			printerr("contact_sheet: no such file %s" % p)
	return files


func _name(path: String) -> String:
	return path.get_file().get_basename()


## Mean luma, brightness-weighted mean saturation (sum(max - min) / sum(max)
## over the pixels) and luma standard deviation, on a small copy.
func _stats(img: Image) -> Dictionary:
	var small := img.duplicate() as Image
	var sh := maxi(int(STATS_SIZE * float(img.get_height()) / img.get_width()), 1)
	small.resize(STATS_SIZE, sh, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	var sum2 := 0.0
	var chroma := 0.0
	var value := 0.0
	for y in sh:
		for x in STATS_SIZE:
			var c := small.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			sum += l
			sum2 += l * l
			var mx := maxf(c.r, maxf(c.g, c.b))
			chroma += mx - minf(c.r, minf(c.g, c.b))
			value += mx
	var n := float(STATS_SIZE * sh)
	var mean := sum / n
	return {"lum": mean, "sat": chroma / maxf(value, 0.0001), "contrast": sqrt(maxf(sum2 / n - mean * mean, 0.0))}


# ------------------------------------------------------------- bitmap font

## 5x7 glyphs, one 5-bit row per entry (bit 4 = left column).
const GLYPHS := {
	"A": [14, 17, 17, 31, 17, 17, 17], "B": [30, 17, 17, 30, 17, 17, 30], "C": [14, 17, 16, 16, 16, 17, 14],
	"D": [30, 17, 17, 17, 17, 17, 30], "E": [31, 16, 16, 30, 16, 16, 31], "F": [31, 16, 16, 30, 16, 16, 16],
	"G": [14, 17, 16, 23, 17, 17, 15], "H": [17, 17, 17, 31, 17, 17, 17], "I": [14, 4, 4, 4, 4, 4, 14],
	"J": [7, 2, 2, 2, 2, 18, 12], "K": [17, 18, 20, 24, 20, 18, 17], "L": [16, 16, 16, 16, 16, 16, 31],
	"M": [17, 27, 21, 21, 17, 17, 17], "N": [17, 17, 25, 21, 19, 17, 17], "O": [14, 17, 17, 17, 17, 17, 14],
	"P": [30, 17, 17, 30, 16, 16, 16], "Q": [14, 17, 17, 17, 21, 18, 13], "R": [30, 17, 17, 30, 20, 18, 17],
	"S": [15, 16, 16, 14, 1, 1, 30], "T": [31, 4, 4, 4, 4, 4, 4], "U": [17, 17, 17, 17, 17, 17, 14],
	"V": [17, 17, 17, 17, 17, 10, 4], "W": [17, 17, 17, 21, 21, 21, 10], "X": [17, 17, 10, 4, 10, 17, 17],
	"Y": [17, 17, 17, 10, 4, 4, 4], "Z": [31, 1, 2, 4, 8, 16, 31],
	"0": [14, 17, 19, 21, 25, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14], "2": [14, 17, 1, 2, 4, 8, 31],
	"3": [31, 2, 4, 2, 1, 17, 14], "4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14],
	"6": [6, 8, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8], "8": [14, 17, 17, 14, 17, 17, 14],
	"9": [14, 17, 17, 15, 1, 2, 12],
	" ": [0, 0, 0, 0, 0, 0, 0], "_": [0, 0, 0, 0, 0, 0, 31], "-": [0, 0, 0, 31, 0, 0, 0],
	".": [0, 0, 0, 0, 0, 12, 12], ",": [0, 0, 0, 0, 12, 4, 8], ":": [0, 12, 12, 0, 12, 12, 0],
	"/": [0, 1, 2, 4, 8, 16, 0], "%": [24, 25, 2, 4, 8, 19, 3], "(": [2, 4, 8, 8, 8, 4, 2],
	")": [8, 4, 2, 2, 2, 4, 8], "=": [0, 0, 31, 0, 31, 0, 0], "+": [0, 4, 4, 31, 4, 4, 0],
	"x": [0, 17, 10, 4, 10, 17, 0], "[": [14, 8, 8, 8, 8, 8, 14], "]": [14, 2, 2, 2, 2, 2, 14],
	"?": [14, 17, 1, 2, 4, 0, 4],
}


## Draws `s` (upper-cased) at (x, y), cut off at max_w pixels.
func _text(img: Image, x: int, y: int, s: String, col: Color, max_w: int) -> void:
	var adv := 6 * SCALE
	var limit := x + max_w
	for ch in s:
		if x + 5 * SCALE > limit:
			return
		var key := ch if GLYPHS.has(ch) else ch.to_upper()
		var rows: Array = GLYPHS.get(key, GLYPHS["?"])
		for r in 7:
			for c in 5:
				if int(rows[r]) & (16 >> c):
					img.fill_rect(Rect2i(x + c * SCALE, y + r * SCALE, SCALE, SCALE), col)
		x += adv
