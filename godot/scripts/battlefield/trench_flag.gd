class_name TrenchFlag
extends Node3D
## Ownership flag for one trench: a wooden pole and a cloth that ripples in the
## wind, in pixel art (flag and flag_pole in assets/ground). Clicking a friendly
## flag selects that line's riflemen.

const S := TrenchTerrain.S
const POLE_HEIGHT := 2.1
## The frames of the cloth: along the wave, and by the strength of the wind.
const FRAMES := 8
const WINDS := 3
## In pixels: the rows of the pole's picture under the ground point, how far
## the cloth's top left corner is from that point, and one frame's size.
const FOOT := 4
const HOIST := Vector2(1, 58)
const FRAME := Vector2(52, 36)

## The cloth's greys in its side's colour.
const CLOTH := "
uniform vec4 cloth;
uniform vec2 frame = vec2(0.0);
void fragment() {
	vec4 c = upright(picture, (UV + frame) / vec2(%d.0, %d.0));
	ALBEDO = c.rgb / max(c.a, 0.001) * cloth.rgb * tint;
	ALPHA = c.a;
}
" % [FRAMES, WINDS]
## The same, unseen: how near it is (GroundPieces.STANDING_DEPTH).
const CLOTH_DEPTH := "
uniform vec2 frame = vec2(0.0);
void fragment() {
	if (upright(picture, (UV + frame) / vec2(%d.0, %d.0)).a < 0.35) {
		discard;
	}
	ALBEDO = tint;
	ALPHA = 0.0;
}
" % [FRAMES, WINDS]

static var _shaders := {}

var trench := 0
var own := false
var _cloth: MeshInstance3D
var _materials: Array[ShaderMaterial] = []


func _init(t: int) -> void:
	trench = t
	var pole := GroundStyle.texture("flag_pole").get_size()
	_picture("flag_pole", GroundPieces.STANDING, GroundPieces.STANDING_DEPTH, GroundStyle.LAYER_STANDING,
		Rect2(-pole.x / 2.0, -FOOT, pole.x, pole.y), GroundStyle.NEARER_STANDING)
	_cloth = _picture("flag", CLOTH, CLOTH_DEPTH, GroundStyle.LAYER_STANDING + 1,
		Rect2(HOIST.x, HOIST.y - FRAME.y, FRAME.x, FRAME.y), GroundStyle.NEARER_STANDING + 0.01)


## A picture standing to the camera on `where`, in pixels from the pole's foot.
func _picture(kind: String, look: String, depth: String, layer: int, where: Rect2, nearer: float) -> MeshInstance3D:
	var first: ShaderMaterial = null
	for body in [look, depth]:
		if not _shaders.has(body):
			var shader := Shader.new()
			shader.code = GroundPieces.HEAD % [", depth_draw_never" if body == look else ", depth_draw_always", "filter_nearest_mipmap"] \
				+ GroundStyle.UPRIGHT + body
			_shaders[body] = shader
		var material := ShaderMaterial.new()
		material.shader = _shaders[body]
		material.render_priority = layer if body == look else maxi(layer, GroundStyle.LAYER_STANDING_DEPTH)
		material.set_shader_parameter("picture", GroundStyle.texture(kind))
		_materials.append(material)
		if first == null:
			first = material
		else:
			first.next_pass = material
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		tool.set_uv(Vector2(c.x, 1.0 - c.y))
		var row: float = where.position.y + where.size.y * c.y
		# Upright on its pole: nearer the higher up, clear of the banks beside it.
		tool.add_vertex(Vector3(where.position.x + where.size.x * c.x, row, absf(row) * tan(CameraRig.ELEVATION)) * GroundStyle.PIXEL * S)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = first
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.basis = GroundStyle.facing()
	node.position = GroundStyle.facing().z * nearer
	add_child(node)
	return node


## The nearest place to `at` in line with the ground's pixels.
static func on_grid(at: Vector3) -> Vector3:
	var view := GroundStyle.facing()
	var cell := GroundStyle.PIXEL * S
	return view.x * snappedf(at.dot(view.x), cell) + view.y * snappedf(at.dot(view.y), cell) + view.z * at.dot(view.z)


## Sets allegiance and wind: the cloth streams downwind along the map's x axis.
func configure(friendly: bool, wind: int) -> void:
	own = friendly
	_tell("cloth", UserSettings.ally_colour() if friendly else UserSettings.enemy_colour())
	_cloth.basis = GroundStyle.facing() * Basis.from_scale(Vector3(1.0 if wind >= 0 else -1.0, 1.0, 1.0))


## The wind on the cloth this frame (AtmosphereOverlay.gust and its clock).
func blow(gust: float, clock: float) -> void:
	var turn := fposmod(clock * 5.5 / TAU + trench * 0.27, 1.0)
	_tell("frame", Vector2(int(turn * FRAMES), clampi(roundi(gust * (WINDS - 1)), 0, WINDS - 1)))
	_tell("tint", Vector3(NightDim.tint.r, NightDim.tint.g, NightDim.tint.b))


func _tell(name: String, value: Variant) -> void:
	for m in _materials:
		m.set_shader_parameter(name, value)
