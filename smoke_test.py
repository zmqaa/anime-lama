"""Generate a known-clean scene and verify the locally saved CUDA repair."""

import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from inpaint import repair


def block_network(event, args):
    if event in {"socket.connect", "socket.getaddrinfo", "socket.sendto"}:
        raise RuntimeError(f"Smoke test forbids network access ({event}).")


def main():
    sys.addaudithook(block_network)
    directory = Path(__file__).resolve().parent / "demo"
    directory.mkdir(exist_ok=True)
    size = (773, 437)
    clean = Image.new("RGB", size, "#9bc7de")
    draw = ImageDraw.Draw(clean)
    draw.polygon([(0, 292), (153, 183), (307, 300), (520, 202), (773, 292), (773, 437), (0, 437)], fill="#6d909a")
    draw.rectangle((0, 330, 772, 436), fill="#627d70")
    draw.ellipse((276, 45, 503, 274), fill="#354758", outline="#24303e", width=5)
    draw.ellipse((302, 96, 480, 280), fill="#f4c2aa", outline="#24303e", width=5)
    draw.polygon([(283, 149), (310, 73), (423, 62), (483, 114), (439, 143), (422, 111), (356, 156), (362, 122)], fill="#354758")
    draw.ellipse((337, 159, 361, 190), fill="#24303e")
    draw.ellipse((424, 159, 448, 190), fill="#24303e")
    draw.arc((370, 191, 410, 235), 15, 165, fill="#823e40", width=4)
    draw.polygon([(220, 422), (242, 321), (330, 273), (451, 273), (535, 317), (561, 437), (220, 437)], fill="#a05d69", outline="#24303e", width=5)
    draw.line([(330, 274), (385, 340), (450, 274)], fill="#f0d8b2", width=7)
    draw.line([(294, 345), (279, 436)], fill="#24303e", width=5)
    draw.line([(479, 345), (488, 436)], fill="#24303e", width=5)
    clean.save(directory / "clean.png")

    caption = ImageFont.load_default(size=36)
    image = clean.copy()
    position = (size[0] // 2, 388)
    subtitle = "See you tomorrow!"
    ImageDraw.Draw(image).text(position, subtitle, font=caption, anchor="mm", fill="white", stroke_width=3, stroke_fill="black")
    mask = Image.new("L", size)
    ImageDraw.Draw(mask).text(position, subtitle, font=caption, anchor="mm", fill=255, stroke_width=7, stroke_fill=255)
    image_path = directory / "input.png"
    mask_path = directory / "mask.png"
    output_path = directory / "repaired.png"
    image.save(image_path)
    mask.save(mask_path)

    report = repair(image_path, mask_path, output_path)
    outside = np.array(mask) == 0
    before = np.array(image)
    with Image.open(output_path) as saved:
        after = np.array(saved)
        if saved.size != size or saved.mode != "RGB":
            raise RuntimeError("The PNG dimensions or pixel format changed.")
    if not np.array_equal(before[outside], after[outside]):
        raise RuntimeError("The PNG changed protected pixels.")
    changed = int(np.any(before[~outside] != after[~outside], axis=1).sum())
    if not changed:
        raise RuntimeError("The model did not change any masked pixels.")
    target = np.array(clean, dtype=np.int16)[~outside]
    report.update(
        python_network_access="blocked",
        outside_mask_changed_pixels=0,
        inside_mask_changed_pixels=changed,
        masked_rgb_mae_before=round(float(np.abs(before[~outside] - target).mean()), 3),
        masked_rgb_mae_after=round(float(np.abs(after[~outside] - target).mean()), 3),
    )
    log = json.dumps(report, indent=2)
    (directory / "metrics.json").write_text(log + "\n", encoding="utf-8")
    print(log)


if __name__ == "__main__":
    main()
