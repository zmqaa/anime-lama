"""Find outlined light lettering inside a user-selected rectangle."""

import numpy as np
from PIL import Image, ImageChops, ImageFilter


def grow(bits, radius):
    return np.asarray(Image.fromarray(bits.astype("uint8")).filter(
        ImageFilter.MaxFilter(2 * radius + 1))) != 0


def repeated_edges(bits):
    # Avoid mistaking a single light/dark boundary for a line of text.
    starts = bits[:, 1:] & ~bits[:, :-1]
    return (starts.sum(axis=1) >= 4).sum() >= 3 and bits.sum() >= 24


def light_pixels(crop):
    rgb = np.asarray(crop.convert("RGB"), dtype=np.int16)
    low, high = rgb.min(axis=2), rgb.max(axis=2)
    light = (low >= 177) & (high >= 211) & (high - low < 64)
    return low, high, light


def lettering(crop):
    low, high, light = light_pixels(crop)
    radius = max(2, min(9, round(crop.height * 0.065)))
    near_light = grow(light, radius)

    # Find a recurring saturated outline without assuming a specific hue.
    hue = np.asarray(crop.convert("RGB").convert("HSV"))[:, :, 0].astype(np.int16)
    saturated = (high - low > 68) & (high >= 140)
    border = grow(light, 2)
    samples = hue[saturated & border]
    if samples.size >= max(24, ((high < 105) & border).sum()):
        counts = np.bincount(samples, minlength=256)
        peak = sum(np.roll(counts, i) for i in range(-5, 6)).argmax().item()
        distance = abs((hue - peak + 128) % 256 - 128)
        outline = (distance <= 14) & (high - low >= 38) & (high >= 110)
        edge = outline & near_light
        if repeated_edges(edge) and edge.sum() >= outline.sum() * 0.35:
            # Include the interiors of strokes, small punctuation and antialiasing.
            ink = outline & grow(edge, radius)
            # Close narrow holes between opposite sides of the outline.
            gap = max(2, radius // 2 + 1)
            filled = Image.fromarray(grow(ink, gap).astype("uint8"))
            core = np.asarray(filled.filter(ImageFilter.MinFilter(2 * gap + 1))) != 0
            # Thick strokes can contain white islands wider than the closing kernel.
            interior = (low >= 210) & (high >= 238) & grow(ink, radius + 1)
            return grow(ink | core | interior, max(2, radius // 2))

    dark = high <= 125
    edge = dark & near_light
    if not repeated_edges(edge):
        return None
    core = light & grow(dark, radius)
    return grow(core | edge, max(2, radius // 2))


def subtitle_mask(image, rectangles):
    mask = Image.new("L", image.size)
    refined = 0
    for rect in rectangles:
        crop = image.crop(rect)
        bits = lettering(crop)
        if bits is None or bits.mean() >= 0.92:
            mask.paste(255, rect)
        else:
            ink = Image.fromarray(bits.astype("uint8") * 255)
            mask.paste(ImageChops.lighter(mask.crop(rect), ink), rect)
            refined += 1
    return mask, refined


def spans(active, gap):
    indices = np.flatnonzero(active)
    if indices.size:
        for group in np.split(indices, np.flatnonzero(np.diff(indices) > gap + 1) + 1):
            yield int(group[0]), int(group[-1]) + 1


def stroke_centers(crop, scale):
    """Locate narrow light strokes bounded on both sides by an outline."""
    low, high, light = light_pixels(crop)
    border = (high <= 145) | ((high - low > 68) & (high >= 140))
    transitions = np.diff(light, axis=1, prepend=False, append=False)
    rows, edges = np.nonzero(transitions)
    y = rows[::2]
    left, right = edges[::2], edges[1::2]
    # Allow antialiased pixels between the white core and the outline.
    reach = max(2, round(scale * 0.08))
    before = np.zeros_like(y, dtype=bool)
    after = before.copy()
    for offset in range(reach):
        before |= border[y, np.maximum(0, left - 1 - offset)]
        after |= border[y, np.minimum(crop.width - 1, right + offset)]
    valid = before & after & (right - left <= max(6, scale * 0.55))
    centers = np.zeros_like(light)
    centers[y[valid], ((left + right) // 2)[valid]] = True
    return centers


def subtitle_lines(crop, scale):
    centers = stroke_centers(crop, scale)
    for top, bottom in spans(centers.sum(axis=1) >= 4, max(2, round(scale * 0.14))):
        height = bottom - top
        if not max(5, scale * 0.22) <= height <= scale * 2.6:
            continue
        band = centers[top:bottom]
        unit = max(height, scale)
        counts = band.sum(axis=0)
        window = min(crop.width, max(3, round(unit * 0.35)))
        density = np.convolve(counts, np.ones(window), mode="same")
        active = (counts > 0) & (density >= max(3, unit * 0.15))
        for left, right in spans(active, round(unit * 1.2)):
            group = band[:, left:right]
            # Reject isolated highlights, regular bars and sparse background edges.
            if (right - left < height * 1.15 or
                    (group.sum(axis=1) >= 4).sum() < max(3, height * 0.35) or
                    np.any(group[1:] != group[:-1], axis=1).sum() < height * 0.2 or
                    group.any(axis=0).sum() < (right - left) * 0.18 or
                    group.sum() < (right - left) * 0.55):
                continue
            # Leave room for punctuation and descenders outside the dense rows.
            pad_x = max(17, round(unit * 0.55))
            pad_y = round(max(height * 0.4, scale * 0.45))
            yield (max(0, left - pad_x), max(0, top - pad_y),
                   min(crop.width, right + pad_x), min(crop.height, bottom + pad_y))


def batch_subtitle_mask(image, rectangles):
    """Refine likely text lines only. An empty mask means skip the image."""
    mask = Image.new("L", image.size)
    scale = max(10, image.height / 22)
    for rect in rectangles:
        crop = image.crop(rect)
        for line in subtitle_lines(crop, scale):
            bits = lettering(crop.crop(line))
            if bits is None or not 0 < bits.mean() < 0.8:
                continue
            x, y = rect[:2]
            target = (x + line[0], y + line[1], x + line[2], y + line[3])
            ink = Image.fromarray(bits.astype("uint8") * 255)
            # Cover a final antialiasing fringe without crossing the search box.
            ink = ink.filter(ImageFilter.MaxFilter(3))
            mask.paste(ImageChops.lighter(mask.crop(target), ink), target)
    return mask
