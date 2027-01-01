extends RefCounted
## Gives the bomber its finish: swaps the imported materials for the shaders in shaders/.
##   airframe  the outer skin       glass      every window
##   cabin     everything inside, and the guns (cabin_cut for sheets with holes in them,
##             cabin_decal for stencils)
##   propeller the disc a turning propeller smears into
## Engines and the tail wheel's strut and well keep the material they were imported with.

const CABIN = preload("res://shaders/cabin.gdshader")
const CABIN_CUT = preload("res://shaders/cabin_cut.gdshader")
const CABIN_DECAL = preload("res://shaders/cabin_decal.gdshader")
const AIRFRAME = preload("res://shaders/airframe.gdshader")
const GLASS = preload("res://shaders/glass.gdshader")
const PROPELLER = preload("res://shaders/propeller.gdshader")
const INSTRUMENTS = preload("res://shaders/instruments.gdshader")
const Markings = preload("res://scripts/markings.gd")
const TEX := "res://models/textures/"


## Changes the materials of every mesh under each root, in place. Meshes are shared
## resources, so a second call finds nothing left to do.
static func apply(roots: Array) -> void:
	var made = {}
	for root in roots:
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var m = mi.mesh.surface_get_material(s)
				if not (m is BaseMaterial3D):
					continue
				var key = [m.resource_name, m.albedo_texture]
				if not made.has(key):
					made[key] = _swap(m)
				mi.mesh.surface_set_material(s, made[key])


static func _swap(m: BaseMaterial3D) -> Material:
	var name = m.resource_name
	if name.contains("engine"):
		m.metallic = 0.5
		m.roughness = 0.5
		return m
	if name == "well" or name == "undercarriage":      # outside the hull, but not part of its skin
		return m
	var out = ShaderMaterial.new()
	out.resource_name = name       # b17_model.gd still sorts surfaces by material name
	if name == "instruments":
		out.shader = INSTRUMENTS
		out.set_shader_parameter("sheet", m.albedo_texture)
	elif name.contains("transparent") or name == "glass":
		out.shader = GLASS
		out.set_shader_parameter("marks", load(TEX + "glass.jpg"))
	elif name.contains("texture") or name == "hull":
		_skin(out, m.albedo_texture, true)
	else:
		var decal = name == "marks"
		var holes = not decal and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		out.shader = CABIN_DECAL if decal else CABIN_CUT if holes else CABIN
		if holes:
			out.set_shader_parameter("cut", m.alpha_scissor_threshold)
		out.set_shader_parameter("tint", m.albedo_color)
		if m.albedo_texture:
			out.set_shader_parameter("sheet", m.albedo_texture)
		if m.normal_enabled and m.normal_texture:
			out.set_shader_parameter("relief", m.normal_texture)
		if m.roughness_texture:    # glTF packs occlusion, roughness and metalness together
			out.set_shader_parameter("orm", m.roughness_texture)
		out.set_shader_parameter("metal", m.metallic)
		out.set_shader_parameter("rough", m.roughness)
		if name.begins_with("alu"):
			out.set_shader_parameter("sheets", 0.09)
			out.set_shader_parameter("joints", 1.0 if name == "alu" else 0.0)
		if m.albedo_texture and m.albedo_texture.resource_path.get_file() in ["paint.jpg", "crinkle.jpg"]:
			out.set_shader_parameter("painted", 1.0)
		if m.emission_enabled:
			out.set_shader_parameter("glow", m.emission)
	return out


static func _skin(out: ShaderMaterial, sheet: Texture2D, hull: bool) -> void:
	out.shader = AIRFRAME
	if sheet and sheet.resource_path.get_file() == "DefaultWhite_texture.png_baseColor.png":
		sheet = load(TEX + "exterior.png")     # the same sheet with its markings painted out
	if sheet:
		out.set_shader_parameter("sheet", sheet)
	out.set_shader_parameter("plain", 0.0 if sheet else 1.0)
	out.set_shader_parameter("hull", hull and sheet != null)
	out.set_shader_parameter("tone", load(TEX + "panel.jpg"))
	out.set_shader_parameter("relief", load(TEX + "panel_n.png"))
	out.set_shader_parameter("gloss", load(TEX + "panel_r.jpg"))
	Markings.apply(out)


## The skin for a part that isn't in the hull's own axes: turret housings, propeller blades,
## landing gear, control surfaces. kind: "metal" keeps the rivets and panels, "smooth" has
## none, and "cloth" is the silver-doped fabric that covered the control surfaces.
static func loose(m: Material, kind := "metal") -> Material:
	if not (m is ShaderMaterial) or m.shader != AIRFRAME:
		return m
	if not m.has_meta(kind):
		var out = ShaderMaterial.new()
		out.shader = AIRFRAME
		out.resource_name = m.resource_name
		for p in ["sheet", "tone", "relief", "gloss", "plain"]:
			out.set_shader_parameter(p, m.get_shader_parameter(p))
		out.set_shader_parameter("hull", false)
		out.set_shader_parameter("loose", true)
		out.set_shader_parameter("detail", 1.0 if kind == "metal" else 0.0)
		out.set_shader_parameter("cloth", 1.0 if kind == "cloth" else 0.0)
		Markings.apply(out)
		m.set_meta(kind, out)
	return m.get_meta(kind)


static func propeller() -> ShaderMaterial:
	var out = ShaderMaterial.new()
	out.shader = PROPELLER
	return out
