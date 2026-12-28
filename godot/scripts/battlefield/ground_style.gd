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
const MATERIALS := ["dirt", "mud", "bank", "floor", "wall", "wall_side", "spoil"]

## What lies on what, lowest first. All of it is under the men.
const LAYER_YARD := -9
const LAYER_MARKS := -8
const LAYER_WAYS := -7
const LAYER_BOARDS := -6
## The tents and the field guns, painted as they always were (MapArt.rear_art).
const LAYER_CAMP := -5
## Trees stand over all of it (LandscapeView).
const LAYER_TREES := -1
## How far each layer is brought toward the camera so the ground does not cut
## into it, in world units. The view is orthographic: nothing moves on screen.
const NEARER_MARKS := 0.015
const NEARER_BOARDS := 0.03
const NEARER_CAMP := 0.045
const NEARER_STANDING := 0.15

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
// How far to the middle of this cell, in screen pixels.
vec2 to_cell(out float sharp, out float lod) {
	vec2 dx = dFdx(cam);
	vec2 dy = dFdy(cam);
	float screen = max(length(dx), 1e-7);
	float size = cell / screen;
	sharp = clamp((size - 0.9) / 0.5, 0.0, 1.0);
	lod = max(0.0, -log2(size));
	vec2 off = (floor(cam / cell) + 0.5) * cell - cam;
	float det = dx.x * dy.y - dy.x * dx.y;
	if (abs(det) < 1e-14) {
		return vec2(0.0);
	}
	return vec2(off.x * dy.y - off.y * dy.x, off.y * dx.x - off.x * dx.y) / det * sharp;
}
"
