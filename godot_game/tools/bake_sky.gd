extends SceneTree
## Caps the lamps in the night capture, which otherwise burn white spots into shiny paint, and takes
## out most of its green, which glass would show:
## godot --headless --script res://tools/bake_sky.gd

const LIMIT := 5.0


func _initialize() -> void:
	var image := Image.load_from_file("res://assets/sky/night.hdr")
	image.convert(Image.FORMAT_RGBF)
	var brightest := 0.0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			var top := maxf(c.r, maxf(c.g, c.b))
			brightest = maxf(brightest, top)
			if top > LIMIT:
				c *= LIMIT / top
			var l := c.get_luminance()
			image.set_pixel(x, y, c.lerp(Color(l * 1.02, l * 0.95, l * 1.12), 0.75))
	print("brightest was ", brightest)
	image.convert(Image.FORMAT_RGBH)
	print(error_string(image.save_exr("res://assets/sky/night_capped.exr")))
	quit()
