extends MultiMeshInstance3D

# One instanced draw. The shader clips drops below the platform canopies.
func setup() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.022,0.42)
	var material := ShaderMaterial.new()
	material.shader = preload("res://Shaders/Rain.gdshader")
	mesh.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = 10500
	multimesh.custom_aabb = AABB(Vector3(-99,0,-160),Vector3(198,24,320))
	var rng := RandomNumberGenerator.new()
	rng.seed = 381
	for i in multimesh.instance_count:
		var point := Vector3(rng.randf_range(-96,96),rng.randf_range(0,22),rng.randf_range(-160,160))
		multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,point))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func configure(enabled: bool, quality: int) -> void:
	visible = enabled
	if enabled:
		if not multimesh:
			setup()
		multimesh.visible_instance_count = [3400,6800,10500][quality]
