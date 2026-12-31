extends RefCounted

const SHADER := preload("res://Shaders/StationSurface.gdshader")
# Projection scale in metres, texture folder, colour tint, and wear intensity.
const SURFACES := {
	"paving": [3.2, "paving", Color("b5aba0"), 0.08],
	"slab": [2.2, "slab", Color("ece4d2"), 0.09],
	"track": [1.3, "track", Color("807671"), 0.22],
	"sleeper": [1.5, "sleeper", Color("9c8270"), 0.12],
	"steel": [1.1, "steel", Color("dde6ec"), 0.08],
	"wood": [1.6, "wood", Color("d8aa7c"), 0.08],
	"asphalt": [3.4, "asphalt", Color("8b929c"), 0.10],
	# Unbaked junction & tunnel extensions share the same real CC0 PBR textures.
	"jct_track": [1.3, "track", Color("807671"), 0.22],
	"jct_sleeper": [1.5, "sleeper", Color("9c8270"), 0.12],
	"jct_steel": [1.1, "steel", Color("e4ecf2"), 0.07],
	"jct_cream": [2.8, "slab", Color("e6c89a"), 0.07]
}

static func surface(key: String, fallback: StandardMaterial3D) -> Material:
	if key=="adi_tactile":
		var strip := ShaderMaterial.new()
		strip.shader = preload("res://Shaders/TactileStrip.gdshader")
		return strip
	if not SURFACES.has(key):
		return fallback
	var cfg: Array = SURFACES[key]
	var tex_dir: String = cfg[1]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tint", fallback.albedo_color)
	mat.set_shader_parameter("metal", fallback.metallic)
	mat.set_shader_parameter("roughness", fallback.roughness)
	mat.set_shader_parameter("tile_m", float(cfg[0]))
	mat.set_shader_parameter("wear", float(cfg[3]))
	mat.set_shader_parameter("is_slab", key == "slab")
	mat.set_shader_parameter("is_ballast", key == "track" or key == "jct_track")
	for file in ["base", "normal", "orm"]:
		var path := "res://Textures/%s/%s" % [tex_dir, file]
		var source := path + ".png" if ResourceLoader.exists(path + ".png") else path + ".jpg"
		if not ResourceLoader.exists(source):
			return mat
		mat.set_shader_parameter(file + "_map", load(source))
	mat.set_shader_parameter("tint", cfg[2])
	mat.set_shader_parameter("use_maps", true)
	return mat
