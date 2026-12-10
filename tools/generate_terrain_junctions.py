"""Build the four terrain pieces missing from the authored five-theme atlas."""
from pathlib import Path
from PIL import Image
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
TILE_W, TILE_H = 320, 248


def tile(atlas, column, row):
    return atlas.crop((column * TILE_W, row * TILE_H,
                       (column + 1) * TILE_W, (row + 1) * TILE_H))


def main():
    atlas = Image.open(ROOT / 'resources/tileset/terrain_atlas.png').convert('RGBA')
    extended = Image.open(ROOT / 'resources/tileset/terrain_extended.png').convert('RGBA')
    output = Image.new('RGBA', (TILE_W * 4, TILE_H * 5))
    for row in range(5):
        corner = tile(atlas, 5, row)
        surface = tile(atlas, 2, row)
        wall = tile(extended, 0, row)
        corner.alpha_composite(wall.crop((0, 0, 110, 48)), (0, 0))
        corner.alpha_composite(surface.crop((170, 0, 267, 60)), (0, 0))
        ceiling_slope = tile(atlas, 6, row).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        # Continue the wall trim into the first pixels of the diagonal edge.
        # The source slope has several transparent rows at its end, so extend
        # its opaque edge upward before blending the two strips.
        slope_pixels = np.array(ceiling_slope)
        slope_pixels[:6] = slope_pixels[6]
        wall_pixels = np.array(wall)
        for y in range(55):
            shift = y
            start, end = 45 + shift, min(110 + shift, TILE_W)
            wall_strip = wall_pixels[145 + y, start - shift:end - shift].astype(float)
            original = slope_pixels[y, start:end].astype(float)
            weight = (1.0 - y / 55.0) * wall_strip[:, 3:4] / 255.0
            slope_pixels[y, start:end] = (original * (1.0 - weight) + wall_strip * weight).astype('uint8')
        ceiling_slope = Image.fromarray(slope_pixels)
        pieces = (corner, corner.transpose(Image.Transpose.FLIP_LEFT_RIGHT),
                  ceiling_slope, ceiling_slope.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        for column, piece in enumerate(pieces):
            output.paste(piece, (column * TILE_W, row * TILE_H))
    output.save(ROOT / 'resources/tileset/terrain_connections.png')


if __name__ == '__main__':
    main()
