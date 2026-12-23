extends RefCounted
## Original sign-painter's alphabet for the storefronts. A path is a
## sequence of (x,y) coordinates on a six by eight unit grid. Keeping the
## strokes here makes the bake independent of installed fonts.
const GLYPHS := {
	"A":"083068 1555", "B":"08005061625404 045465675808", "C":"6150100107185867",
	"D":"08004062664808", "E":"60000868 0454", "F":"080060 0454",
	"G":"61501001071858676535", "H":"0008 6068 0464", "I":"1050 3038 1858",
	"J":"6067581807", "K":"0008 600568", "L":"000868", "M":"0800346068",
	"N":"08006860", "O":"105061675818070110", "P":"08005061635404",
	"Q":"105061675818070110 4568", "R":"08005061635404 3468",
	"S":"615010010314546567581807", "T":"0060 3038", "U":"000718586760",
	"V":"003860", "W":"0018345860", "X":"0068 6008", "Y":"003460 3438",
	"Z":"00600868",
}
const SIGNS := ["ORIEL", "NORTH LINE", "FIVE BELLS", "VALE OPTICS", "BEXLEY",
	"MORSE RADIO", "TIDEMARK", "CIVIC PRINT", "POST", "PALISADE", "MERCER GOODS",
	"STILLWATER", "MAYFAIR", "TERRACE", "PARCELS", "PARK MOTEL"]
var mask := Image.create(1024,1024,false,Image.FORMAT_L8)


func _stroke(a: Vector2, b: Vector2, radius: float) -> void:
	var lo := Vector2i((a.min(b)-Vector2.ONE*(radius+1)).floor())
	var hi := Vector2i((a.max(b)+Vector2.ONE*(radius+1)).ceil())
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var p := Vector2(x+0.5,y+0.5)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
			var value := 1.0-smoothstep(radius-0.59,radius+0.59,d)
			if value > mask.get_pixel(x,y).r:
				mask.set_pixel(x,y,Color(value,value,value))


func _letter(c: String, at: Vector2, unit: Vector2, nib: float) -> void:
	if c == " ":
		return
	for stroke: String in GLYPHS[c].split(" "):
		var last := Vector2.ZERO
		for j in range(0,stroke.length(),2):
			var v := at + unit*Vector2(float(stroke[j]),float(stroke[j+1]))
			if j:
				_stroke(last,v,nib)
			last = v


func build() -> Image:
	for i in SIGNS.size():
		var word: String = SIGNS[i]
		var along := minf(5.1,49.0 / word.length())
		var pitch := along * (9.6 if i%3 == 0 else 8.49)
		var x := 512.0 - ((word.length() - 1) * pitch + 6*along) * 0.5
		var y := i*64.0+32
		var weight := 1.74 + 0.41 * (i%3)
		for j in word.length():
			_letter(word[j], Vector2(x + pitch*j,y-16), Vector2(along,4.0),weight)
		# Rule and paired finials on the wider fascias.
		for s: float in [-1,1]:
			var tip := Vector2(512+s*(512-x+24),y)
			var outer := tip + Vector2(49*s,0)
			_stroke(tip,outer,1.7)
			if i%2 == 0:
				_stroke(tip+Vector2(0,7),tip+Vector2(28*s,7),1.2)
				_stroke(tip-Vector2(0,7),tip+Vector2(28*s,-7),1.2)
	return mask
