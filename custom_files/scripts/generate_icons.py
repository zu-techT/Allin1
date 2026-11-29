#!/usr/bin/env python3
"""Generate circular Android launcher & adaptive icons from RIDOVEXA logo."""

import os
from PIL import Image, ImageDraw


def find_circle_bounds(img: Image.Image) -> tuple[float, float, float]:
    w, h = img.size
    px = img.load()
    mid_y = h // 2
    mid_x = w // 2

    def is_orange(r: int, g: int, b: int) -> bool:
        return r > 165 and g > 65 and b < 105

    def is_non_black(r: int, g: int, b: int) -> bool:
        return max(r, g, b) > 22

    # Locate the bright orange ring along horizontal & vertical center lines
    orange_left = next((x for x in range(0, w // 3) if is_orange(*px[x, mid_y][:3])), int(w * 0.03))
    orange_right = next((x for x in range(w - 1, 2 * w // 3, -1) if is_orange(*px[x, mid_y][:3])), int(w * 0.97))
    orange_top = next((y for y in range(0, h // 3) if is_orange(*px[mid_x, y][:3])), int(h * 0.03))
    orange_bottom = next((y for y in range(h - 1, 2 * h // 3, -1) if is_orange(*px[mid_x, y][:3])), int(h * 0.97))

    cx = (orange_left + orange_right) / 2.0
    cy = (orange_top + orange_bottom) / 2.0

    # Walk outward from the orange ring to find where the outer navy rim meets black
    outer_left = orange_left
    while outer_left > 0 and is_non_black(*px[outer_left - 1, int(round(cy))][:3]):
        outer_left -= 1

    outer_right = orange_right
    while outer_right < w - 1 and is_non_black(*px[outer_right + 1, int(round(cy))][:3]):
        outer_right += 1

    outer_top = orange_top
    while outer_top > 0 and is_non_black(*px[int(round(cx)), outer_top - 1][:3]):
        outer_top -= 1

    outer_bottom = orange_bottom
    while outer_bottom < h - 1 and is_non_black(*px[int(round(cx)), outer_bottom + 1][:3]):
        outer_bottom += 1

    radius = min(cx - outer_left, outer_right - cx, cy - outer_top, outer_bottom - cy) - 2.0
    radius = max(radius, min(w, h) * 0.42)
    return cx, cy, radius


def make_circular_badge(src_path: str) -> Image.Image:
    img = Image.open(src_path).convert("RGBA")
    cx, cy, radius = find_circle_bounds(img)
    print(f"Detected circle center=({cx:.1f}, {cy:.1f}), radius={radius:.1f} from {img.size}")

    box = (
        int(round(cx - radius)),
        int(round(cy - radius)),
        int(round(cx + radius)),
        int(round(cy + radius)),
    )
    cropped = img.crop(box)
    size = cropped.size[0]

    # 4x supersampled circular mask for smooth anti-aliased edges
    ss = size * 4
    mask_large = Image.new("L", (ss, ss), 0)
    draw = ImageDraw.Draw(mask_large)
    draw.ellipse((0, 0, ss - 1, ss - 1), fill=255)
    mask = mask_large.resize((size, size), Image.Resampling.LANCZOS)

    result = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    result.paste(cropped, (0, 0), mask)
    return result


def main() -> None:
    src_logo = "custom_files/assets/ridovexa_logo.jpg"
    res_dir = "android/app/src/main/res"

    badge = make_circular_badge(src_logo)

    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }

    for folder, px_size in densities.items():
        out_dir = os.path.join(res_dir, folder)
        os.makedirs(out_dir, exist_ok=True)
        resized = badge.resize((px_size, px_size), Image.Resampling.LANCZOS)
        resized.save(os.path.join(out_dir, "ic_launcher.png"), "PNG")
        resized.save(os.path.join(out_dir, "ic_launcher_round.png"), "PNG")

    # Adaptive icon foreground (432x432 with circular emblem centered inside safe zone)
    drawable_dir = os.path.join(res_dir, "drawable-nodpi")
    os.makedirs(drawable_dir, exist_ok=True)
    fg_canvas = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    inner_size = 304
    fg_badge = badge.resize((inner_size, inner_size), Image.Resampling.LANCZOS)
    offset = (432 - inner_size) // 2
    fg_canvas.paste(fg_badge, (offset, offset), fg_badge)
    fg_canvas.save(os.path.join(drawable_dir, "ic_launcher_foreground.png"), "PNG")

    # Adaptive icon background color (#0F233C Deep Navy)
    values_dir = os.path.join(res_dir, "values")
    os.makedirs(values_dir, exist_ok=True)
    with open(os.path.join(values_dir, "colors.xml"), "w", encoding="utf-8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            "<resources>\n"
            '    <color name="ic_launcher_background">#0F233C</color>\n'
            "</resources>\n"
        )

    anydpi_dir = os.path.join(res_dir, "mipmap-anydpi-v26")
    os.makedirs(anydpi_dir, exist_ok=True)
    adaptive_xml = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@drawable/ic_launcher_foreground" />\n'
        "</adaptive-icon>\n"
    )
    for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
        with open(os.path.join(anydpi_dir, name), "w", encoding="utf-8") as f:
            f.write(adaptive_xml)

    print("Generated all RIDOVEXA launcher icons successfully.")


if __name__ == "__main__":
    main()
