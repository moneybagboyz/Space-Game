import math

hull_shapes = [
    {
        "id": "light_fighter", "name": "Fighter", "l_b_ratio": 12.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.017, "dist": 0.992},
            {"angle": 0.070, "dist": 0.900}, {"angle": 0.175, "dist": 0.500},
            {"angle": 0.524, "dist": 0.180}, {"angle": 2.618, "dist": 0.180},
            {"angle": 3.000, "dist": 0.560}, {"angle": 3.072, "dist": 0.860},
            {"angle": 3.107, "dist": 0.940}, {"angle": 3.142, "dist": 0.910}
        ]
    },
    {
        "id": "light_corvette", "name": "Corvette", "l_b_ratio": 10.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.035, "dist": 0.980},
            {"angle": 0.105, "dist": 0.820}, {"angle": 0.210, "dist": 0.520},
            {"angle": 0.524, "dist": 0.260}, {"angle": 2.618, "dist": 0.260},
            {"angle": 2.932, "dist": 0.520}, {"angle": 3.037, "dist": 0.820},
            {"angle": 3.107, "dist": 0.960}, {"angle": 3.142, "dist": 0.940}
        ]
    },
    {
        "id": "light_torpedo", "name": "Torpedo Boat", "l_b_ratio": 13.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.012, "dist": 0.995},
            {"angle": 0.052, "dist": 0.950}, {"angle": 0.140, "dist": 0.620},
            {"angle": 0.436, "dist": 0.160}, {"angle": 2.705, "dist": 0.160},
            {"angle": 3.002, "dist": 0.500}, {"angle": 3.072, "dist": 0.820},
            {"angle": 3.107, "dist": 0.930}, {"angle": 3.142, "dist": 0.900}
        ]
    },
    {
        "id": "standard_frigate", "name": "Frigate", "l_b_ratio": 9.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.030, "dist": 0.975},
            {"angle": 0.063, "dist": 0.820}, {"angle": 0.122, "dist": 0.590},
            {"angle": 0.209, "dist": 0.420}, {"angle": 0.490, "dist": 0.270},
            {"angle": 2.653, "dist": 0.290}, {"angle": 2.827, "dist": 0.560},
            {"angle": 2.932, "dist": 0.760}, {"angle": 3.037, "dist": 0.930},
            {"angle": 3.107, "dist": 0.955}, {"angle": 3.142, "dist": 0.910}
        ]
    },
    {
        "id": "standard_destroyer", "name": "Destroyer", "l_b_ratio": 9.5,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.030, "dist": 0.972},
            {"angle": 0.057, "dist": 0.800}, {"angle": 0.109, "dist": 0.590},
            {"angle": 0.186, "dist": 0.462}, {"angle": 0.476, "dist": 0.251},
            {"angle": 2.728, "dist": 0.360}, {"angle": 2.901, "dist": 0.655},
            {"angle": 2.940, "dist": 0.755}, {"angle": 2.999, "dist": 0.927},
            {"angle": 3.031, "dist": 0.952}, {"angle": 3.142, "dist": 0.900}
        ]
    },
    {
        "id": "standard_cruiser", "name": "Cruiser", "l_b_ratio": 8.5,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.030, "dist": 0.972},
            {"angle": 0.057, "dist": 0.755}, {"angle": 0.109, "dist": 0.589},
            {"angle": 0.186, "dist": 0.462}, {"angle": 0.476, "dist": 0.300},
            {"angle": 2.618, "dist": 0.340}, {"angle": 2.749, "dist": 0.480},
            {"angle": 2.880, "dist": 0.700}, {"angle": 2.967, "dist": 0.880},
            {"angle": 3.072, "dist": 0.960}, {"angle": 3.142, "dist": 0.940}
        ]
    },
    {
        "id": "standard_battlecruiser", "name": "Battlecruiser", "l_b_ratio": 8.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.025, "dist": 0.985},
            {"angle": 0.063, "dist": 0.830}, {"angle": 0.122, "dist": 0.640},
            {"angle": 0.227, "dist": 0.470}, {"angle": 0.490, "dist": 0.330},
            {"angle": 2.618, "dist": 0.370}, {"angle": 2.793, "dist": 0.550},
            {"angle": 2.914, "dist": 0.760}, {"angle": 2.999, "dist": 0.920},
            {"angle": 3.072, "dist": 0.970}, {"angle": 3.142, "dist": 0.950}
        ]
    },
    {
        "id": "capital_battleship", "name": "Battleship", "l_b_ratio": 7.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.025, "dist": 0.990},
            {"angle": 0.070, "dist": 0.920}, {"angle": 0.140, "dist": 0.760},
            {"angle": 0.262, "dist": 0.560}, {"angle": 0.524, "dist": 0.380},
            {"angle": 2.618, "dist": 0.400}, {"angle": 2.880, "dist": 0.580},
            {"angle": 3.002, "dist": 0.800}, {"angle": 3.072, "dist": 0.960},
            {"angle": 3.107, "dist": 0.990}, {"angle": 3.142, "dist": 0.980}
        ]
    },
    {
        "id": "capital_dreadnought", "name": "Dreadnought", "l_b_ratio": 6.5,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.020, "dist": 0.995},
            {"angle": 0.052, "dist": 0.960}, {"angle": 0.105, "dist": 0.820},
            {"angle": 0.209, "dist": 0.640}, {"angle": 0.436, "dist": 0.440},
            {"angle": 2.618, "dist": 0.460}, {"angle": 2.880, "dist": 0.640},
            {"angle": 3.002, "dist": 0.860}, {"angle": 3.072, "dist": 0.980},
            {"angle": 3.107, "dist": 1.000}, {"angle": 3.142, "dist": 0.990}
        ]
    },
    {
        "id": "capital_carrier", "name": "Carrier", "l_b_ratio": 9.0,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.035, "dist": 0.985},
            {"angle": 0.087, "dist": 0.860}, {"angle": 0.175, "dist": 0.630},
            {"angle": 0.349, "dist": 0.430}, {"angle": 0.698, "dist": 0.360},
            {"angle": 2.443, "dist": 0.360}, {"angle": 2.793, "dist": 0.420},
            {"angle": 2.967, "dist": 0.650}, {"angle": 3.072, "dist": 0.900},
            {"angle": 3.142, "dist": 0.970}
        ]
    },
    {
        "id": "capital_monitor", "name": "Monitor", "l_b_ratio": 5.5,
        "hull_points": [
            {"angle": 0.000, "dist": 1.000}, {"angle": 0.035, "dist": 0.998},
            {"angle": 0.105, "dist": 0.980}, {"angle": 0.262, "dist": 0.920},
            {"angle": 0.524, "dist": 0.680}, {"angle": 0.785, "dist": 0.500},
            {"angle": 2.356, "dist": 0.500}, {"angle": 2.618, "dist": 0.680},
            {"angle": 2.880, "dist": 0.900}, {"angle": 3.037, "dist": 0.990},
            {"angle": 3.107, "dist": 1.000}, {"angle": 3.142, "dist": 0.995}
        ]
    },
]


def polar_to_xy(angle, dist, half_len, half_beam):
    # angle=0 is bow (top of canvas), angle=pi is stern (bottom)
    x = math.sin(angle) * dist * half_beam
    y = -math.cos(angle) * dist * half_len
    return x, y


def draw_hull(hull, width=60, height=22):
    lbr = hull["l_b_ratio"]
    half_len = 1.0
    half_beam = 1.0 / lbr

    pts_starboard = []
    for p in hull["hull_points"]:
        x, y = polar_to_xy(p["angle"], p["dist"], half_len, half_beam)
        pts_starboard.append((x, y))

    # Mirror for port side (negative x), reversed so polygon winds correctly
    pts_port = [(-x, y) for x, y in pts_starboard]
    pts_port.reverse()

    full_poly = pts_port + pts_starboard

    xs = [p[0] for p in full_poly]
    ys = [p[1] for p in full_poly]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)

    pad_x = (max_x - min_x) * 0.06 + 1e-9
    pad_y = (max_y - min_y) * 0.06 + 1e-9

    span_x = max_x - min_x + 2 * pad_x
    span_y = max_y - min_y + 2 * pad_y

    def to_grid(x, y):
        gx = int((x - min_x + pad_x) / span_x * (width - 1))
        gy = int((y - min_y + pad_y) / span_y * (height - 1))
        return gx, gy

    grid = [[' '] * width for _ in range(height)]

    n = len(full_poly)

    # Scanline fill
    for row in range(height):
        intersections = []
        for i in range(n):
            x1, y1 = full_poly[i]
            x2, y2 = full_poly[(i + 1) % n]
            gx1, gy1 = to_grid(x1, y1)
            gx2, gy2 = to_grid(x2, y2)
            if gy1 == gy2:
                continue
            if not (min(gy1, gy2) <= row <= max(gy1, gy2)):
                continue
            t = (row - gy1) / (gy2 - gy1)
            xi = gx1 + t * (gx2 - gx1)
            intersections.append(xi)
        intersections.sort()
        for k in range(0, len(intersections) - 1, 2):
            x_start = int(math.ceil(intersections[k]))
            x_end = int(math.floor(intersections[k + 1]))
            for col in range(x_start, x_end + 1):
                if 0 <= col < width and 0 <= row < height:
                    grid[row][col] = chr(0xB7)  # middle dot for interior

    # Draw outline
    for i in range(n):
        x1, y1 = full_poly[i]
        x2, y2 = full_poly[(i + 1) % n]
        gx1, gy1 = to_grid(x1, y1)
        gx2, gy2 = to_grid(x2, y2)
        steps = max(abs(gx2 - gx1), abs(gy2 - gy1), 1) * 4
        for s in range(steps + 1):
            t = s / steps
            gx = int(round(gx1 + t * (gx2 - gx1)))
            gy = int(round(gy1 + t * (gy2 - gy1)))
            if 0 <= gx < width and 0 <= gy < height:
                grid[gy][gx] = '#'

    # Bow marker
    bow_gx, bow_gy = to_grid(0, min_y + 1e-9)
    if 0 <= bow_gx < width and 0 <= bow_gy < height:
        grid[bow_gy][bow_gx] = 'A'

    return [''.join(row) for row in grid]


frameworks = [
    ("LIGHT FRAMEWORK",    ["light_fighter", "light_corvette", "light_torpedo"]),
    ("STANDARD FRAMEWORK", ["standard_frigate", "standard_destroyer",
                             "standard_cruiser", "standard_battlecruiser"]),
    ("CAPITAL FRAMEWORK",  ["capital_battleship", "capital_dreadnought",
                             "capital_carrier", "capital_monitor"]),
]

hull_by_id = {h["id"]: h for h in hull_shapes}

sep = "=" * 72
print(sep)
print("  VOID DOCTRINE  //  HULL SILHOUETTE CATALOGUE")
print("  top = bow  |  bottom = stern  |  A = bow tip  |  # = hull edge")
print(sep)

for fw_name, ids in frameworks:
    print()
    print(f"  ─── {fw_name} ───")
    for hid in ids:
        h = hull_by_id[hid]
        lbr = h["l_b_ratio"]
        print()
        label = f"  {h['name'].upper()}   L/B {lbr:.1f}:1"
        print(label)
        print("  " + "-" * 58)
        lines = draw_hull(h, width=58, height=20)
        for line in lines:
            print("  |" + line + "|")
        print("  " + "-" * 58)

print()
print(sep)
