"""Measures the HUD combiner in the cockpit model for Cockpit/Scripts/HUD/glass.lua.

Prints the HUD_GLASS centre, tilt and outline (the pilot-side face of the HUD_GLASS mesh) and the
ICP display connector the HUD frame borrows, in the units and layout glass.lua uses.

Usage: uv run hud_glass.py Cockpit/Shape/Cockpit_F-22A.EDM
"""
import math
import sys

import edm

GLASS_NODE = 'HUD_GLASS'
FRAME_CONNECTOR = 'ICP_DISPLAY_CENTER'
OUTLINE_TOLERANCE = 0.001  # metres; the outline is a stencil mask, a millimetre is invisible


def _components(vertices, indices):
    """Groups vertex indices into the separate pieces the triangles connect."""
    parent = list(range(len(vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for t in range(0, len(indices), 3):
        a, b, c = indices[t:t + 3]
        parent[find(a)] = find(b)
        parent[find(b)] = find(c)
    groups = {}
    for i in range(len(vertices)):
        groups.setdefault(find(i), []).append(i)
    return list(groups.values())


def _convex_hull(points):
    """Counter-clockwise hull (Andrew's monotone chain)."""
    points = sorted(set(points))

    def half(seq):
        hull = []
        for p in seq:
            while len(hull) >= 2 and ((hull[-1][0] - hull[-2][0]) * (p[1] - hull[-2][1])
                                      - (hull[-1][1] - hull[-2][1]) * (p[0] - hull[-2][0])) <= 0:
                hull.pop()
            hull.append(p)
        return hull

    lower, upper = half(points), half(points[::-1])
    return lower[:-1] + upper[:-1]


def _simplify(points, tolerance):
    """Douglas-Peucker on an open polyline, keeping both ends."""
    if len(points) < 3:
        return points
    (x1, y1), (x2, y2) = points[0], points[-1]
    length = math.hypot(x2 - x1, y2 - y1) or 1e-12
    distances = [abs((y2 - y1) * x - (x2 - x1) * y + x2 * y1 - y2 * x1) / length for x, y in points[1:-1]]
    i = max(range(len(distances)), key=distances.__getitem__) + 1
    if distances[i - 1] <= tolerance:
        return [points[0], points[-1]]
    return _simplify(points[:i + 1], tolerance)[:-1] + _simplify(points[i:], tolerance)


def measure(model):
    """Returns {'center', 'tilt', 'outline', 'frame_center'} as glass.lua holds them."""
    glass = next(n for n in model['objects']['RENDER_NODES'] if n['name'] == GLASS_NODE)
    assert glass['parents'][0][0] == 0, 'HUD_GLASS must hang off the root to be in cockpit coordinates'
    positions = [v[:3] for v in glass['verts']]
    pieces = _components(positions, glass['idx'])
    largest = max(map(len, pieces))
    faces = [p for p in pieces if len(p) == largest]  # the two faces of the pane; the rest are its edges
    pilot_face = [positions[i] for i in min(faces, key=lambda f: sum(positions[i][0] for i in f))]

    n = len(pilot_face)
    cx, cy, cz = (sum(p[k] for p in pilot_face) / n for k in range(3))
    # The pane is flat and not yawed: x = cx + slope * (y - cy)
    slope = (sum((p[1] - cy) * (p[0] - cx) for p in pilot_face)
             / sum((p[1] - cy) ** 2 for p in pilot_face))
    tilt = math.atan(slope)  # negative: the top leans toward the pilot

    in_plane = [(round(p[2] - cz, 4), round((p[1] - cy) / math.cos(tilt), 4)) for p in pilot_face]
    hull = _convex_hull(in_plane)
    # Split at the lateral extremes so simplification keeps them
    left = min(range(len(hull)), key=lambda i: hull[i][0])
    hull = hull[left:] + hull[:left]
    right = max(range(len(hull)), key=lambda i: hull[i][0])
    outline = (_simplify(hull[:right + 1], OUTLINE_TOLERANCE)[:-1]
               + _simplify(hull[right:] + [hull[0]], OUTLINE_TOLERANCE)[:-1])

    frame = next(c for c in model['objects']['CONNECTORS'] if c['name'] == FRAME_CONNECTOR)
    return {
        'center': (round(cx, 4), round(cy, 4), round(cz, 4)),
        'tilt': round(math.degrees(tilt), 2),
        'outline': outline,
        'frame_center': tuple(round(v, 4) for v in edm.connector_position(model, frame)),
    }


def main(path):
    m = measure(edm.read(path))
    print('HUD_GLASS.center = {%s}' % ', '.join('%.4f' % v for v in m['center']))
    print('HUD_GLASS.tilt   = %.2f' % m['tilt'])
    print('HUD_GLASS.outline = {')
    for u, v in m['outline']:
        print('\t{%7.4f, %7.4f},' % (u, v))
    print('}')
    print('HUD_FRAME.center = {%s} -- %s' % (', '.join('%.4f' % v for v in m['frame_center']), FRAME_CONNECTOR))


if __name__ == '__main__':
    main(sys.argv[1])
