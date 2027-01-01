class_name GroundStyle
extends RefCounted
## What all the pixel art of the field shares, in one place: the size of a
## pixel, where its pictures are, the order of its layers and the way its
## pixels are set square to the camera. The pictures themselves are in
## assets/ground, one file each (tools/make_ground_textures.py draws them); any
## of them can be changed without touching another. The rules for changing them
## are in CLAUDE.md, and tools/check_textures.py shows what a change did.

## One pixel of the ground, in map units. A soldier's is 0.41.
const PIXEL := 0.55
const FOLDER := "res://assets/ground/"

## The materials the ground is laid with, by its shape (TrenchTerrain).
const MATERIALS := ["dirt", "mud", "bank", "floor", "wall", "wall_side", "spoil", "chalk"]

## What lies on what, lowest first. All of it is under the men.
const LAYER_YARD := -9
const LAYER_MARKS := -8
const LAYER_WAYS := -7
const LAYER_BOARDS := -6
## The howitzers, their shells and the tents: under the wire and grass, over
## the boards that lead to them.
const LAYER_CAMP := -5
## Wire, grass, bags and litter: first their look, then how near they are, so
## that a man behind them is behind them.
const LAYER_STANDING := -4
const LAYER_STANDING_DEPTH := -3
## Trees stand over all of it (LandscapeView).
const LAYER_TREES := -1
## How far each layer is brought toward the camera so the ground does not cut
## into it, in world units. The view is orthographic: nothing moves on screen.
const NEARER_MARKS := 0.015
const NEARER_BOARDS := 0.03
const NEARER_CAMP := 0.15
## How near they count as being, to the men and what else stands round them:
## little nearer than the ground they stand on, so a man at a door is before it.
const NEARER_CAMP_DEPTH := 0.05
## The tents' canvas and the dark behind it: men pass between the two.
const NEARER_DOOR := 0.06
const NEARER_STANDING := 0.15
## The ruined houses, wide enough for the ground to rise under them.
const NEARER_HOUSE := 0.45
## A cave's mouth, clear of the scarp that rises beside it.
const NEARER_CAVE := 2.5

static var _textures := {}


## The camera's own axes on the field: right across the screen, up it, out of it.
static func facing() -> Basis:
	return Basis(Vector3.UP, CameraRig.YAW) * Basis(Vector3.RIGHT, -CameraRig.ELEVATION)


## A picture as an image, ready to be cut up or drawn with.
static func image(name: String) -> Image:
	var out: Image = (load(FOLDER + name + ".png") as Texture2D).get_image()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	return out


## A picture of the ground, with smaller copies for when it is seen from afar.
static func texture(name: String) -> Texture2D:
	if not _textures.has(name):
		var picture := image(name)
		picture.generate_mipmaps()
		_textures[name] = ImageTexture.create_from_image(picture)
	return _textures[name]


static func set_camera(material: ShaderMaterial) -> void:
	var view := facing()
	material.set_shader_parameter("cam_right", view.x)
	material.set_shader_parameter("cam_up", view.y)
	material.set_shader_parameter("cam_out", view.z)
	material.set_shader_parameter("cell", PIXEL * TrenchTerrain.S)


## Shader code every ground picture shares. The screen is divided into square
## cells, fixed to the field and as large as a pixel, and everything asked of
## the ground is asked at the middle of the cell: so its pixels are square and
## upright like the men's, however the ground slopes. Seen from so far that a
## cell is smaller than a screen pixel, `sharp` falls to 0 and it blends.
const SNAP := "
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform vec3 cam_out;
uniform float cell = 0.0275;
varying vec2 cam;
float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}
float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// The cells this screen pixel lies on, four at most: how far to the middle of
// each in screen pixels, and how much of the pixel it covers. Mixed by their
// share, no edge jumps from one screen pixel to the next as the view moves.
void cells(out vec2 off[4], out float share[4], out float lod) {
	vec2 dx = dFdx(cam);
	vec2 dy = dFdy(cam);
	float size = cell / max(length(dx), 1e-7);
	float sharp = clamp((size - 0.9) / 0.5, 0.0, 1.0);
	lod = max(0.0, -log2(size));
	float det = dx.x * dy.y - dy.x * dx.y;
	det = abs(det) < 1e-14 ? 1e-14 : det;
	vec2 p = cam / cell;
	float reach = min(0.5 / size, 0.5);
	vec2 lo = floor(p - reach);
	vec2 hi = floor(p + reach);
	vec2 far = clamp((p + reach - hi) / (2.0 * reach), 0.0, 1.0) * (hi - lo);
	for (int i = 0; i < 4; i++) {
		vec2 n = vec2(float(i % 2), float(i / 2));
		vec2 to = (lo + n + 0.5) * cell - cam;
		vec2 middle = vec2(to.x * dy.y - to.y * dy.x, to.y * dx.x - to.x * dx.y) / det;
		vec2 part = mix(1.0 - far, far, n);
		off[i] = mix((n - 0.5) * 0.5, middle, sharp);
		share[i] = mix(0.25, part.x * part.y, sharp);
	}
}
"

## Shader code for a picture that stands to the camera, its own pixels already
## in line with the screen: the colour of the pixels a screen pixel lies on,
## each by the share it covers, multiplied by how solid it is (as in SNAP).
const UPRIGHT := "
vec4 upright(sampler2D sheet, vec2 uv) {
	vec2 whole = vec2(textureSize(sheet, 0));
	vec2 p = uv * whole;
	float wide = max(max(fwidth(p.x), fwidth(p.y)), 1e-5);
	float sharp = clamp((1.0 / wide - 0.9) / 0.5, 0.0, 1.0);
	float lod = max(0.0, log2(wide));
	float reach = min(0.5 * wide, 0.5);
	vec2 lo = floor(p - reach);
	vec2 hi = floor(p + reach);
	vec2 far = clamp((p + reach - hi) / (2.0 * reach), 0.0, 1.0) * (hi - lo);
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 n = vec2(float(i % 2), float(i / 2));
		vec2 part = mix(1.0 - far, far, n);
		vec2 at = mix(p + (n - 0.5) * 0.5 * wide, lo + n + 0.5, sharp);
		vec4 c = textureLod(sheet, at / whole, lod);
		sum += mix(0.25, part.x * part.y, sharp) * vec4(c.rgb * c.a, c.a);
	}
	return sum;
}
"
