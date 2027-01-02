"""What the game allows a picture to look like."""
import numpy as np


def _parts(picture):
    c = picture.astype(float) / 255
    high, low = c.max(2), c.min(2)
    gap = np.maximum(high - low, 1e-6)
    red, green, blue = c[..., 0], c[..., 1], c[..., 2]
    hue = np.where(high == red, ((green - blue) / gap) % 6, np.where(high == green, (blue - red) / gap + 2, (red - green) / gap + 4)) * 60
    return hue, (high - low) / np.maximum(high, 1e-6), high


def _whole(hue, strong, high):
    def one(n):
        k = (n + hue / 60) % 6
        return high - high * strong * np.clip(np.minimum(k, 4 - k), 0, 1)
    return (np.stack([one(5), one(3), one(1)], 2) * 255 + 0.5).astype(np.uint8)


def harmless(picture):
    """Everything that does no harm wears earth hues of middling strength, grey and slate (src/core/ambient_kinds.gd)."""
    hue, strong, high = _parts(picture)
    warm = (hue < 110) | (hue > 300)
    hue = np.where(warm, np.clip(np.where(hue > 300, hue - 360, hue), 27, 72), np.clip(hue, 199, 221))
    strong = np.where(warm, np.where(strong > 0.40, 0.40 + (strong - 0.40) * 0.45, strong), np.minimum(strong, 0.22))
    return _whole(hue, np.minimum(strong, np.where(high < 0.25, 0.34, 0.46)), high)


LAWS = {"as bought": lambda picture: picture, "harmless": harmless}
