extends RefCounted

const SHADER := preload("res://Shaders/StationSurface.gdshader")
const FINISH := {
	"bark":1, "wood":2, "sleeper":2, "jct_sleeper":2, "roof":3,
	"cream":4, "terracotta":4, "mint":4, "ochre":4, "jct_cream":4,
	"paving":4, "brick":5, "track":6, "jct_track":6, "asphalt":6,
	"park":7, "ridge":8, "cockpit":9, "steel":10, "jct_steel":10,
	"frame":10, "adi_ribs":10, "adi_trim":10
}

static func surface(key: String, fallback: StandardMaterial3D) -> Material:
	var mat := ShaderMaterial.new()
	if key=="adi_tactile":
		mat.shader = preload("res://Shaders/TactileStrip.gdshader")
		return mat
	if key=="glass":
		mat.shader = preload("res://Shaders/Canopy.gdshader")
		return mat
	mat.shader = SHADER
	mat.set_shader_parameter("finish", FINISH.get(key,0))
	mat.set_shader_parameter("tint", fallback.albedo_color)
	mat.set_shader_parameter("metal", fallback.metallic)
	mat.set_shader_parameter("roughness", fallback.roughness)
	if fallback.emission_enabled:
		mat.set_shader_parameter("glow",fallback.emission_energy_multiplier)
	return mat

# Keep authored skins, glazing and lit effects. Flat opaque paint shares one
# object-space shader per source material, even across pooled instances.
static var paints := {}

static func paint_import(root: Node3D, architecture := false) -> void:
	var nodes := root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D:
		nodes.append(root)
	for node in nodes:
		var instance := node as MeshInstance3D
		if not instance.mesh or instance.material_override:
			continue
		for i in instance.mesh.get_surface_count():
			var src := instance.get_active_material(i) as StandardMaterial3D
			if not src or src.albedo_texture or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or src.emission_enabled:
				continue
			if not paints.has(src):
				var finish := "cream" if architecture and src.metallic<0.25 else "frame"
				var paint := surface(finish,src) as ShaderMaterial
				paint.set_shader_parameter("local_space",true)
				paint.set_shader_parameter("vertex_paint",src.vertex_color_use_as_albedo)
				paints[src] = paint
			instance.set_surface_override_material(i,paints[src])

static func enamel(color: Color, energy := 0.0) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("tint",color)
	paint.set_shader_parameter("local_space",true)
	paint.set_shader_parameter("glow",energy)
	paint.set_shader_parameter("roughness",0.36)
	return paint
