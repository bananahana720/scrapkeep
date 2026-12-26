"""The shape of a saguaro: its trunk and arms as paths with radii. The planted model
(models.py) and the post a hook bites (../park/anchors.py) both build on these, so a
saguaro stands in the same place whichever of the two is drawn. y up, metres, ground 0."""
import math

from mathutils import Vector

# lean: how far the top stands off the foot (x, z). arms: (height it leaves the trunk,
# compass angle, how far out it stands, height of its tip, radius). bare: up to here it has no spines.
FORMS = {
    "a": {"top": 9.0, "bare": 1.37, "girth": 0.40, "lean": (0.05, 0.0),
          "arms": [(3.4, 0.35, 1.25, 7.5, 0.27), (4.5, 3.5, 1.1, 8.1, 0.25), (5.7, 2.0, 0.95, 7.4, 0.22)]},
    "b": {"top": 9.0, "girth": 0.37, "lean": (0.3, 0.14),
          "arms": [(4.0, 5.2, 1.35, 8.2, 0.28), (5.3, 2.1, 1.0, 7.0, 0.23)]},
    # Half dead: the skin stops at skin_to and the wooden ribs stand bare above it,
    # and one arm has died and fallen forward.
    "c": {"top": 9.0, "girth": 0.41, "lean": (-0.14, 0.06), "skin_to": 6.3,
          "arms": [(3.1, 1.1, 1.2, 6.8, 0.26)], "dead": [(4.8, 4.3, 1.1, 3.4, 0.2)]},
    "young": {"top": 2.8, "girth": 0.24, "lean": (0.02, 0.03), "arms": []},
}


def spline(points, radii, spacing):
    """A smooth path through the points, resampled about every `spacing` metres."""
    fine, wide = [], []
    for i in range(len(points) - 1):
        p0, p1, p2, p3 = (points[max(0, i - 1)], points[i], points[i + 1], points[min(len(points) - 1, i + 2)])
        for k in range(8):
            t = k / 8
            fine.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                               + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t))
            wide.append(radii[i] + (radii[i + 1] - radii[i]) * t)
    fine.append(points[-1])
    wide.append(radii[-1])
    runs = [0.0]
    for a, b in zip(fine, fine[1:]):
        runs.append(runs[-1] + (b - a).length)
    count = max(2, math.ceil(runs[-1] / spacing))
    pts, rad, j = [], [], 0
    for n in range(count + 1):
        want = runs[-1] * n / count
        while j < len(runs) - 2 and runs[j + 1] < want:
            j += 1
        f = (want - runs[j]) / max(1e-6, runs[j + 1] - runs[j])
        pts.append(fine[j].lerp(fine[j + 1], f))
        rad.append(wide[j] + (wide[j + 1] - wide[j]) * f)
    return pts, rad


def domed(pts, rad, steps=(0.45, 0.78, 1.0)):
    """Round the end of a path off; the dome stands 1.1 radii past its last point."""
    end, r = pts[-1], rad[-1]
    ahead = (pts[-1] - pts[-2]).normalized()
    for f in steps:
        pts.append(end + ahead * (r * 1.1 * f))
        rad.append(r * max(0.08, math.sqrt(max(0.0, 1.0 - f * f * 0.99))))
    return pts, rad


def axis(form, y):
    """The middle of the trunk at height y."""
    t = max(0.0, y) / form["top"]
    lx, lz = form["lean"]
    return Vector((lx * t * t + math.sin(y * 0.9) * 0.025, y, lz * t * t + math.cos(y * 0.7) * 0.025 - 0.025))


def trunk(form, spacing, bottom=-0.3):
    g = form["girth"]
    top = form["top"] - g * 0.82 * 1.1  # the dome brings it to the top
    at = [bottom, 0.3, top * 0.12, top * 0.25, top * 0.45, top * 0.65, top * 0.85, top]
    wide = [g * 0.86, g * 0.8, g * 0.9, g * 1.02, g * 0.97, g * 0.99, g * 0.93, g * 0.82]
    return spline([axis(form, y) for y in at], wide, spacing)


def arm(form, spec, spacing):
    """A live arm: out from the trunk, round the elbow and up to its tip."""
    h, angle, reach, tip, r = spec
    out = Vector((math.cos(angle), 0.0, math.sin(angle)))
    root = axis(form, h)
    end = tip - r * 0.95 * 1.1

    def at(k, up):
        return root + out * (reach * k) + Vector((0.0, up, 0.0))

    rise = min(1.2, (end - h) * 0.7)
    points = [root, at(0.55, 0.08), at(0.93, rise * 0.45), at(1.07, rise), at(1.1, end - h)]
    wide = [r * 0.62, r * 0.78, r * 0.98, r * 1.02, r * 0.95]
    return spline(points, wide, spacing)


def dead_arm(form, spec, spacing):
    """A dead one: it sags from the elbow and hangs, ending near height `tip`."""
    h, angle, reach, tip, r = spec
    out = Vector((math.cos(angle), 0.0, math.sin(angle)))
    root = axis(form, h)
    points = [root, root + out * (reach * 0.6) + Vector((0, 0.02, 0)), root + out * reach + Vector((0, -0.35, 0)),
              root + out * (reach * 1.04) + Vector((0, (tip - h) * 0.65, 0)), root + out * (reach * 0.92) + Vector((0, tip - h, 0))]
    return spline(points, [r * 0.6, r * 0.8, r * 0.95, r * 0.8, r * 0.55], spacing)
