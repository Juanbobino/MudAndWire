class_name GroundStyle
extends RefCounted
## What all the pixel art ground shares, in one place: the size of a pixel,
## where its pictures are, the order of its layers and the way its pixels are
## set square to the camera. The pictures themselves are in assets/ground, one
## file each (tools/make_ground_textures.py draws them); any of them can be
## changed without touching another.
##
## For now it covers one stretch of the front line (AREA), and only when it is
## switched on: everything else is the painted ground of MapArt.

## One pixel of the ground, in map units. A soldier's is 0.41.
const PIXEL := 0.55
## The stretch being tried, in map units.
const AREA := Rect2(252, 14, 224, 276)
const FOLDER := "res://assets/ground/"

## The materials the ground is laid with, by its shape (TrenchTerrain).
const MATERIALS := ["dirt", "mud", "bank", "floor", "wall", "wall_side"]

## What lies on what, lowest first. All of it is under the men.
const LAYER_MARKS := -6
const LAYER_BOARDS := -5
## How far each layer is brought toward the camera so the ground does not cut
## into it, in world units. The view is orthographic: nothing moves on screen.
const NEARER_MARKS := 0.015
const NEARER_BOARDS := 0.03
const NEARER_STANDING := 0.15

static var on := false
static var _textures := {}


## Whether the pixel art ground is laid at map point p.
static func covers(p: Vector2) -> bool:
	return on and AREA.has_point(p)


## The camera's own axes on the field: right across the screen, up it, out of it.
static func facing() -> Basis:
	return Basis(Vector3.UP, CameraRig.YAW) * Basis(Vector3.RIGHT, -CameraRig.ELEVATION)


## A picture of the ground, with smaller copies for when it is seen from afar.
static func texture(name: String) -> Texture2D:
	if not _textures.has(name):
		var image: Image = (load(FOLDER + name + ".png") as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		_textures[name] = ImageTexture.create_from_image(image)
	return _textures[name]


static func set_camera(material: ShaderMaterial) -> void:
	var view := facing()
	material.set_shader_parameter("cam_right", view.x)
	material.set_shader_parameter("cam_up", view.y)
	material.set_shader_parameter("cell", PIXEL * TrenchTerrain.S)


## Shader code every ground picture shares. The screen is divided into square
## cells, fixed to the field and as large as a pixel, and everything asked of
## the ground is asked at the middle of the cell: so its pixels are square and
## upright like the men's, however the ground slopes. Seen from so far that a
## cell is smaller than a screen pixel, `sharp` falls to 0 and it blends.
const SNAP := "
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform float cell = 0.0275;
varying vec2 cam;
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
