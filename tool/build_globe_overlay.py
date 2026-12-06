"""Builds assets/geo/globe_overlay.geojson: the lines and city names drawn
over the Location tab's globe.

Uses only the Python standard library. Inputs are three Natural Earth files
(public domain), from naturalearthdata.com or the `geojson` folder of
github.com/nvkelso/natural-earth-vector:

    ne_50m_admin_0_boundary_lines_land.geojson
    ne_10m_admin_1_states_provinces_lines.geojson
    ne_10m_populated_places_simple.geojson

Run from the repo root:

    python tool/build_globe_overlay.py <folder with the three files>

Output: one GeoJSON FeatureCollection.
  - kind "country_lines": every land border, one MultiLineString.
  - kind "province_lines": province and state lines, one MultiLineString per
    country in PROVINCE_COUNTRIES.
  - kind "city": a Point with `name`, `country`, `min_zoom` (the globe zoom
    from which its name shows) and `side` ("right" or "left" of its dot).
    Both are worked out here once, so a name never overlaps a bigger city's
    name on a phone.

To add a country's province lines and cities: add it to PROVINCE_COUNTRIES
and CITY_COUNT (and to EVERY_PROVINCE for each province's capital and
largest city), run this again, and commit the new asset.
"""

import json
import math
import sys
from pathlib import Path

PROVINCE_COUNTRIES = ["CAN", "USA", "JPN", "PHL"]

# The biggest cities per country, after folding a city into a bigger one
# within MERGE_KM (Yokohama into Tokyo, Quezon City into Manila).
CITY_COUNT = {"USA": 30, "JPN": 15, "CAN": 12, "PHL": 10}
MERGE_KM = 40

# Countries where every province or territory also gets its capital and its
# largest city (Regina and Saskatoon, Fredericton and Moncton), however small.
# They show from SPARSE_ZOOM, since there's room between them.
EVERY_PROVINCE = {"CAN"}
SPARSE_ZOOM = 2.0

# Natural Earth's figure for a few cities is the city alone, not its metro
# area like the others, which ranks them too low. Metro populations:
POPULATION_FIXES = {
    ("PHL", "Cebu"): 3_165_799,  # Metro Cebu, 2020 census (PSA)
}

# Lines are simplified to this many degrees (about 3 km). The globe package
# draws borders with about 25 km between points, so nothing visible is lost.
SIMPLIFY_DEG = 0.03

# Matches the app: names start showing from this zoom (kLabelsFromZoom), and
# a pinch stops at kGlobeMaxZoom. A city that can't fit by then is dropped.
FIRST_ZOOM = 1.5
MAX_ZOOM = 4.0
ZOOM_STEP = 0.25

# The globe's radius at zoom 0 on a phone about 380 logical pixels wide (the
# app uses 0.42 of the globe panel's shorter side; most phones are 390 to 430
# wide), and that panel's half size. The globe's radius doubles per zoom
# level. Smaller is more cautious.
BASE_RADIUS_DP = 160.0
PANEL_HALF_WIDTH_DP = 190.0
PANEL_HALF_HEIGHT_DP = 240.0

# The city label's box around its dot, in logical pixels: GlobeCityLabel,
# whose names are Roboto Regular at 10 px with no letter spacing. Widths per
# character, measured from Roboto's advance widths; anything else counts as
# UNKNOWN_CHAR_DP, and every name gets TEXT_SAFETY_DP extra.
ROBOTO_10PX = {
    ' ': 2.39, "'": 1.66, ',': 1.87, '-': 2.96, '.': 2.14, 'A': 5.97,
    'B': 6.03, 'C': 6.48, 'D': 6.54, 'E': 5.69, 'F': 5.72, 'G': 6.87,
    'H': 7.02, 'I': 2.61, 'J': 5.49, 'K': 6.35, 'L': 5.16, 'M': 8.57,
    'N': 7.08, 'O': 6.66, 'P': 6.01, 'Q': 6.66, 'R': 6.54, 'S': 5.91,
    'T': 5.98, 'U': 6.67, 'V': 5.97, 'W': 9.06, 'Y': 5.97, 'Z': 5.98,
    'a': 5.28, 'b': 5.47, 'c': 5.07, 'd': 5.47, 'e': 5.04, 'f': 3.15,
    'g': 5.48, 'h': 5.47, 'i': 2.06, 'j': 2.17, 'k': 4.73, 'l': 2.06,
    'm': 8.96, 'n': 5.47, 'o': 5.5, 'p': 5.47, 'q': 5.47, 'r': 3.34,
    's': 4.98, 't': 3.16, 'u': 5.47, 'v': 4.78, 'w': 7.57, 'x': 4.78,
    'y': 4.78, 'z': 4.78, 'Î': 2.61, 'è': 5.04, 'é': 5.04, 'ġ': 5.48,
    'Ō': 6.66, 'ō': 5.5, 'ū': 5.47,
}
UNKNOWN_CHAR_DP = 9.1
TEXT_SAFETY_DP = 2.0
LABEL_GAP_DP = 6.0
LABEL_HALF_HEIGHT_DP = 6.5
DOT_HALF_DP = 3.0

# Names are checked on the globe itself (an orthographic view, north up),
# with the view centred at this many points across and down the panel around
# each pair of cities. On a globe, lines of latitude curve: Vancouver and
# Calgary sit at the same height near the panel's edge, though Calgary is
# 180 km further north.
VIEW_SAMPLES = (-1.0, -0.5, 0.0, 0.5, 1.0)

EARTH_RADIUS_KM = 6371.0


def lines_of(geometry):
    if geometry["type"] == "LineString":
        return [geometry["coordinates"]]
    if geometry["type"] == "MultiLineString":
        return geometry["coordinates"]
    return []


def simplify(points, tolerance):
    """Douglas-Peucker in plain degrees. Good enough at this tolerance."""
    if len(points) < 3:
        return points
    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        first, last = stack.pop()
        ax, ay = points[first]
        bx, by = points[last]
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy)
        worst, worst_index = -1.0, -1
        for i in range(first + 1, last):
            px, py = points[i]
            if length == 0:
                distance = math.hypot(px - ax, py - ay)
            else:
                distance = abs(dy * px - dx * py + bx * ay - by * ax) / length
            if distance > worst:
                worst, worst_index = distance, i
        if worst > tolerance:
            keep[worst_index] = True
            stack.append((first, worst_index))
            stack.append((worst_index, last))
    return [p for p, k in zip(points, keep) if k]


def clean_line(points):
    rounded = []
    for lng, lat in simplify([(p[0], p[1]) for p in points], SIMPLIFY_DEG):
        point = [round(lng, 2), round(lat, 2)]
        if not rounded or rounded[-1] != point:
            rounded.append(point)
    return rounded if len(rounded) >= 2 else None


def clean_lines(features):
    out = []
    for feature in features:
        for line in lines_of(feature["geometry"]):
            cleaned = clean_line(line)
            if cleaned:
                out.append(cleaned)
    return out


def km_between(a, b):
    lat1, lat2 = math.radians(a["lat"]), math.radians(b["lat"])
    dlat = lat2 - lat1
    dlng = math.radians(b["lng"] - a["lng"])
    h = math.sin(dlat / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin(dlng / 2) ** 2
    return 2 * EARTH_RADIUS_KM * math.asin(math.sqrt(min(1.0, h)))


def on_screen(city, centre_lat, centre_lng, radius):
    """Where [city] appears, in logical pixels from the panel's centre (y
    down), on a north-up globe of [radius] centred on the given point. None
    when it's on the far side or outside the panel."""
    phi, lam = math.radians(city["lat"]), math.radians(city["lng"])
    phi0, lam0 = math.radians(centre_lat), math.radians(centre_lng)
    facing = math.sin(phi0) * math.sin(phi) + math.cos(phi0) * math.cos(phi) * math.cos(lam - lam0)
    if facing <= 0:
        return None
    x = radius * math.cos(phi) * math.sin(lam - lam0)
    y = -radius * (math.cos(phi0) * math.sin(phi) - math.sin(phi0) * math.cos(phi) * math.cos(lam - lam0))
    if abs(x) > PANEL_HALF_WIDTH_DP or abs(y) > PANEL_HALF_HEIGHT_DP:
        return None
    return x, y


def label_box(city, side, at):
    """The city's dot and name as a box in logical pixels around [at]."""
    x, y = at
    width = LABEL_GAP_DP + TEXT_SAFETY_DP + sum(
        ROBOTO_10PX.get(c, UNKNOWN_CHAR_DP) for c in city["name"]
    )
    if side == "right":
        return (x - DOT_HALF_DP, y - LABEL_HALF_HEIGHT_DP, x + width, y + LABEL_HALF_HEIGHT_DP)
    return (x - width, y - LABEL_HALF_HEIGHT_DP, x + DOT_HALF_DP, y + LABEL_HALF_HEIGHT_DP)


def overlap(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def collides(city, side, other, zoom):
    """Whether the two names overlap in any view of the globe at [zoom] that
    shows both cities."""
    radius = BASE_RADIUS_DP * 2 ** zoom
    mid_lat = (city["lat"] + other["lat"]) / 2
    mid_lng = (city["lng"] + other["lng"]) / 2
    across = math.degrees(PANEL_HALF_WIDTH_DP / radius) / max(0.2, math.cos(math.radians(mid_lat)))
    down = math.degrees(PANEL_HALF_HEIGHT_DP / radius)
    for i in VIEW_SAMPLES:
        for j in VIEW_SAMPLES:
            centre_lat = max(-89.0, min(89.0, mid_lat + j * down))
            centre_lng = mid_lng + i * across
            mine = on_screen(city, centre_lat, centre_lng, radius)
            theirs = on_screen(other, centre_lat, centre_lng, radius)
            if mine is None or theirs is None:
                continue
            if overlap(label_box(city, side, mine), label_box(other, other["side"], theirs)):
                return True
    return False


def base_zoom(city):
    if city["capital"] or city["pop"] >= 5_000_000:
        return FIRST_ZOOM
    if city["pop"] >= 1_000_000 or city["province_pick"]:
        return SPARSE_ZOOM
    return 2.5


def province_picks(places, country):
    """Each province's capital and largest city, for a country in
    EVERY_PROVINCE."""
    by_province = {}
    for place in places:
        if place["country"] == country:
            by_province.setdefault(place["province"], []).append(place)
    picks = []
    for members in by_province.values():
        largest = max(members, key=lambda p: p["pop"])
        capitals = [p for p in members if p["province_capital"]]
        for place in [largest, *capitals]:
            if place not in picks:
                picks.append(place)
    return picks


def pick_cities(places):
    picked = []
    for country, count in CITY_COUNT.items():
        candidates = sorted(
            (p for p in places if p["country"] == country),
            key=lambda p: (not p["capital"], -p["pop"]),
        )
        kept = []
        for city in candidates:
            if any(km_between(city, big) < MERGE_KM for big in kept):
                continue
            kept.append(city)
            if len(kept) == count:
                break
        if country in EVERY_PROVINCE:
            for city in province_picks(places, country):
                city["province_pick"] = True
                if city not in kept and not any(
                    km_between(city, big) < MERGE_KM for big in kept
                ):
                    kept.append(city)
        picked.extend(kept)

    # Biggest first; each city then takes the first zoom, and side, at which
    # its name clears every bigger city's name showing by then. Names only
    # get further apart as the globe zooms in. Capitals start at the first
    # zoom, but don't push bigger cities aside (Ottawa yields to Montréal).
    picked.sort(key=lambda p: -p["pop"])
    placed = []
    for city in picked:
        zoom = base_zoom(city)
        side = None
        while zoom <= MAX_ZOOM and side is None:
            for candidate in ("right", "left"):
                if not any(
                    collides(city, candidate, other, max(zoom, other["min_zoom"]))
                    for other in placed
                ):
                    side = candidate
                    break
            else:
                zoom += ZOOM_STEP
        if side is None:
            print(f"  dropped {city['name']} ({city['country']}): no room by zoom {MAX_ZOOM}")
            continue
        city["min_zoom"] = zoom
        city["side"] = side
        placed.append(city)
    return placed


def read_places(path):
    wanted = set(CITY_COUNT)
    places = []
    for feature in json.loads(path.read_text(encoding="utf-8"))["features"]:
        p = feature["properties"]
        if p["adm0_a3"] not in wanted:
            continue
        places.append({
            "name": " ".join(p["name"].split()),
            "country": p["adm0_a3"],
            "lat": round(p["latitude"], 3),
            "lng": round(p["longitude"], 3),
            "pop": POPULATION_FIXES.get((p["adm0_a3"], p["name"]), p["pop_max"]),
            "capital": p["featurecla"] == "Admin-0 capital",
            "province": p["adm1name"],
            "province_capital": p["featurecla"] in ("Admin-0 capital", "Admin-1 capital"),
            "province_pick": False,
        })
    return places


def main(folder):
    # City names aren't all ASCII (Ōsaka); a Windows console may not be UTF-8.
    sys.stdout.reconfigure(errors="replace")
    folder = Path(folder)
    country = json.loads(
        (folder / "ne_50m_admin_0_boundary_lines_land.geojson").read_text(encoding="utf-8")
    )["features"]
    provinces = json.loads(
        (folder / "ne_10m_admin_1_states_provinces_lines.geojson").read_text(encoding="utf-8")
    )["features"]

    features = [{
        "type": "Feature",
        "properties": {"kind": "country_lines"},
        "geometry": {"type": "MultiLineString", "coordinates": clean_lines(country)},
    }]
    for code in PROVINCE_COUNTRIES:
        mine = [
            f for f in provinces
            if f["properties"]["ADM0_A3"] == code
            # Indicators mark borders across water; the map leaves water clear.
            and f["properties"]["FEATURECLA"] != "Admin-1 boundary indicator"
        ]
        features.append({
            "type": "Feature",
            "properties": {"kind": "province_lines", "country": code},
            "geometry": {"type": "MultiLineString", "coordinates": clean_lines(mine)},
        })

    cities = pick_cities(read_places(folder / "ne_10m_populated_places_simple.geojson"))
    for city in cities:
        features.append({
            "type": "Feature",
            "properties": {
                "kind": "city",
                "name": city["name"],
                "country": city["country"],
                "min_zoom": city["min_zoom"],
                "side": city["side"],
            },
            "geometry": {"type": "Point", "coordinates": [city["lng"], city["lat"]]},
        })

    out = Path("assets/geo/globe_overlay.geojson")
    out.parent.mkdir(parents=True, exist_ok=True)
    collection = {
        "type": "FeatureCollection",
        "source": "Made with Natural Earth (naturalearthdata.com). Built by tool/build_globe_overlay.py.",
        "features": features,
    }
    out.write_text(json.dumps(collection, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    points = sum(
        len(line)
        for f in features if f["geometry"]["type"] == "MultiLineString"
        for line in f["geometry"]["coordinates"]
    )
    print(f"Wrote {out}: {out.stat().st_size // 1024} KB, {points} line points, {len(cities)} cities")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python tool/build_globe_overlay.py <folder with the Natural Earth files>")
    main(sys.argv[1])
