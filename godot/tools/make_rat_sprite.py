"""Builds assets/sprites/rat.png: a trench rat in pixel art, facing right.

Three 18x10 frames side by side: two running strides and one sitting up.
Run: python3 tools/make_rat_sprite.py (from godot/).
"""
from PIL import Image

PALETTE = {
    "o": (23, 25, 20, 255),     # outline
    "b": (74, 62, 50, 255),     # body
    "d": (52, 43, 35, 255),     # shade
    "l": (104, 88, 68, 255),    # light back
    "p": (176, 122, 112, 255),  # pink ears, nose, feet
    "t": (122, 92, 84, 255),    # tail
    "e": (8, 8, 8, 255),        # eye
}

RUN_A = [
    "..................",
    "...........oo.....",
    "......ooooo.po....",
    "....oollllbbooo...",
    ".tt.obbbbbbbbebo..",
    "t..tobbbbbbbbbbpo.",
    "....oddddddddooo..",
    ".....op.o..op.....",
    "....op.....op.....",
    "..................",
]

RUN_B = [
    "..................",
    "...........oo.....",
    "......ooooo.po....",
    ".t..oollllbbooo...",
    "t.ttobbbbbbbbebo..",
    "....obbbbbbbbbbpo.",
    "....oddddddddooo..",
    "......op..op......",
    ".......op.op......",
    "..................",
]

SIT = [
    "..........oo......",
    ".........opo......",
    "........obbbo.....",
    "........obeboo....",
    "......oolbbbbpo...",
    ".....olbbbbooo....",
    "....olbbbbbo......",
    "...obbbbbbbo......",
    "tttoddddopo.......",
    "..oooooooo........",
]


def main() -> None:
    frames = [RUN_A, RUN_B, SIT]
    w, h = len(RUN_A[0]), len(RUN_A)
    sheet = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for k, rows in enumerate(frames):
        for y, row in enumerate(rows):
            assert len(row) == w, (k, y)
            for x, c in enumerate(row):
                if c != ".":
                    sheet.putpixel((k * w + x, y), PALETTE[c])
    sheet.save("assets/sprites/rat.png")


if __name__ == "__main__":
    main()
