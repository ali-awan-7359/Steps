#!/usr/bin/env -S uv run --script
# /// script
# dependencies = ["numpy", "pillow", "scipy"]
# ///
"""Makes assets/journeys: the real ground under each virtual journey.

    tool/journey_maps.py [name ...]

Elevation:  Terrain Tiles on AWS (USGS 3DEP and SRTM, EU-DEM and others)
Pictures:   Sentinel-2 cloudless 2016 by EOX (CC BY 4.0)
Routes:     OpenStreetMap contributors (ODbL)
The Moon:   NASA's Scientific Visualization Studio, CGI Moon Kit
"""

import http.client, io, json, math, re, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/journeys"
CACHE = ROOT / "build/geo"
LONG = 1500  # pixels along the longer side
GRID = 150  # squares of the model along the longer side
Image.MAX_IMAGE_PIXELS = None

# West, south, east, north; and a trail's number in OpenStreetMap, or None to
# join up the stops on foot.
PLACES = {
    "snowdon": ((-4.165, 53.035, -4.005, 53.131), None),
    "tongariro": ((175.545, -39.185, 175.745, -39.055), None),
    "manhattan": ((-74.06, 40.685, -73.87, 40.89), None),
    "everest": ((86.60, 27.64, 87.02, 28.07), None),
    "k2": ((75.74, 35.55, 76.68, 35.98), None),
    "marathon": ((23.62, 37.86, 24.08, 38.22), None),
    "hadrian": ((-3.42, 54.68, -1.32, 55.28), 38791),
    "camino": ((-9.4, 41.75, -0.55, 43.9), 2163573),
    "britain": ((-7.6, 49.75, 1.95, 58.95), None),
    "pct": ((-124.9, 32.1, -114.9, 49.5), 1225378),
}


def get(url):
    file = CACHE / re.sub(r"[^\w.-]+", "_", url)[-180:]
    if not file.exists():
        ask = urllib.request.Request(url, headers={"User-Agent": "journey-maps/1.0"})
        for wait in (1, 3, 8, None):
            try:
                data = urllib.request.urlopen(ask, timeout=60).read()
                break
            except (OSError, http.client.HTTPException):
                if wait is None: raise
                time.sleep(wait)
        CACHE.mkdir(parents=True, exist_ok=True)
        file.write_bytes(data)
    return file.read_bytes()


def tiles(url, box, zoom):
    """All tiles over the box as one picture, and a way to look up places."""
    n = 2**zoom
    y_of = lambda lat: (1 - np.arcsinh(np.tan(np.radians(lat))) / np.pi) / 2 * n
    x_of = lambda lng: (lng + 180) / 360 * n
    x0, x1 = int(x_of(box[0])), int(x_of(box[2]))
    y0, y1 = int(y_of(box[3])), int(y_of(box[1]))
    spots = [(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)]
    with ThreadPoolExecutor(5) as pool:
        parts = pool.map(lambda s: get(url.format(z=zoom, x=s[0], y=s[1])), spots)
    whole = np.zeros(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256, 3), np.float32)
    for (x, y), data in zip(spots, parts):
        tile = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"))
        whole[(y - y0) * 256 :, (x - x0) * 256 :][:256, :256] = tile
    return whole, lambda lng, lat: ((y_of(lat) - y0) * 256 - .5, (x_of(lng) - x0) * 256 - .5)


def smooth(edge0, edge1, v):
    t = np.clip((v - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def ground(box):
    w, s, e, n = box
    squeeze = math.cos(math.radians((s + n) / 2))
    wide, high = (e - w) * squeeze, n - s
    k = LONG / max(wide, high)
    W, H = round(wide * k), round(high * k)
    zoom = min(14, math.ceil(math.log2(360 / (e - w) * W / 256)))
    lng = np.linspace(w, e, W)[None, :].repeat(H, 0)
    lat = np.linspace(n, s, H)[:, None].repeat(W, 1)

    def layer(url):
        whole, at = tiles(url, box, zoom)
        return [nd.map_coordinates(whole[..., i], at(lng, lat), order=1, mode="nearest") for i in range(3)]

    # The red byte jumps by whole steps, so heights are joined before scaling.
    whole, at = tiles("https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png", box, zoom)
    metres = whole[..., 0] * 256 + whole[..., 1] + whole[..., 2] / 256 - 32768
    metres = nd.map_coordinates(metres, at(lng, lat), order=1, mode="nearest")
    photo = np.stack(layer("https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless_3857/default/g/{z}/{y}/{x}.jpg"), -1) / 255
    return W, H, metres, photo, high * 111_320 / H


def paint(metres, photo, per_px):
    """The satellite picture, brightened and lit from the north-west."""
    wet = (photo.mean(-1) < .2) & (metres < 4)
    land = nd.binary_opening((metres > .5) & ~nd.binary_opening(wet, iterations=2), iterations=1)
    land = nd.gaussian_filter(land.astype(np.float32), .8)
    # Relief is stretched until the steeper slopes of any place look steep.
    rise = nd.gaussian_filter(metres, .8)
    dy, dx = np.gradient(rise)
    steep = np.hypot(dx, dy)
    stretch = .95 / max(.5, np.percentile(steep[land > .5], 88))
    dy, dx = dy * stretch, dx * stretch
    size = np.sqrt(dx * dx + dy * dy + 1)
    light = (dx * .55 + dy * .55 + .63) / size
    shade = .46 + .84 * np.clip(light, 0, 1.2)
    # Valleys lie a little darker than ridges.
    deep = nd.gaussian_filter(metres, 14) - metres
    shade *= 1 - .20 * np.clip(deep * stretch / 6, -.6, 1)

    grey = photo.mean(-1, keepdims=True)
    colour = np.clip(grey + (photo - grey) * 1.25, 0, 1) ** .72 * 1.12
    # Snow keeps its cold white and leaves room for light and shade.
    snow = smooth(.62, .9, colour.mean(-1))[..., None]
    colour = np.minimum(colour, .66 + (colour - .66) * .3)
    colour *= np.array([1.05, 1.0, .90]) * (1 - snow) + np.array([.97, 1.0, 1.05]) * snow
    # Wet green land comes out bluish from space; the eye expects it warmer.
    green = smooth(.0, .10, colour[..., 1] - colour[..., 0])[..., None] * (1 - snow)
    colour = colour * (1 - green) + colour * np.array([1.38, 1.10, .74]) * green
    colour = np.clip(colour * shade[..., None], 0, 1)
    # Still water in one colour, paler towards the shore.
    near = nd.gaussian_filter(land, 16)
    sea = np.array([.07, .20, .28]) + near[..., None] * np.array([.10, .30, .32])
    return colour * land[..., None] + sea * (1 - land[..., None])


def trail(relation, stops):
    if relation is None:
        points = ";".join(f"{lng},{lat}" for lng, lat in stops)
        r = json.loads(get(f"https://routing.openstreetmap.de/routed-foot/route/v1/foot/{points}?overview=full&geometries=geojson"))
        line = r["routes"][0]["geometry"]["coordinates"]
        # Beyond the last mapped path, straight on to the stop.
        line += [s for s, w in zip(stops, r["waypoints"]) if w["distance"] > 3000]
        return np.array(line)
    r = json.loads(get(f"https://hiking.waymarkedtrails.org/api/v1/details/relation/{relation}"))
    lines = []

    def walk(g):
        """Every line in the answer, however deep its pieces are nested."""
        if isinstance(g, dict):
            if g.get("type") == "LineString": lines.append(g["coordinates"])
            elif g.get("type") == "MultiLineString": lines.extend(g["coordinates"])
            else:
                for x in g.values(): walk(x)
        elif isinstance(g, list):
            for x in g: walk(x)

    walk(r["route"])
    lines = [np.array(l)[:, :2] for l in lines if len(l) > 1]
    if abs(lines[0][0][0]) > 180:  # web Mercator metres
        r = 6378137
        lines = [np.stack([np.degrees(l[:, 0] / r), np.degrees(np.arctan(np.sinh(l[:, 1] / r)))], 1) for l in lines]
    # Join the pieces from the start on, always taking the nearest loose end.
    here, whole = np.array(stops[0]), []
    while lines:
        d, i, back = min(
            (float(np.hypot(*(l[-b] - here))), i, b) for i, l in enumerate(lines) for b in (0, 1)
        )
        line = lines.pop(i)
        if whole and d > .5: continue
        line = line[::-1] if back else line
        whole.append(line)
        here = line[-1]
        if np.hypot(*(here - np.array(stops[-1]))) < .01: break
    return np.concatenate(whole)


def follow(line, stops, box):
    """The route as [x, y, km] from 0 to 1, with the distances of the stops."""
    squeeze = math.cos(math.radians(stops[0][1]))
    at, found = 0, []
    for i, (lng, lat, _) in enumerate(stops):
        d = np.hypot((line[at:, 0] - lng) * squeeze, line[at:, 1] - lat)
        if i == 0: at = int(np.argmin(d[: len(line) // 3]))
        elif i == len(stops) - 1: at += int(np.argmin(d))
        else: at += int(np.argmin(d))
        found.append(at)
    print("   stops at", found, "of", len(line))
    out = []
    w, s, e, n = box
    for (a, b), (from_, to) in zip(zip(found, found[1:]), zip(stops, stops[1:])):
        part = line[a : b + 1]
        if len(part) < 2: part = np.array([from_[:2], to[:2]], float)
        step = np.hypot(np.diff(part[:, 0]) * squeeze, np.diff(part[:, 1]))
        far = np.concatenate([[0], np.cumsum(step)])
        count = max(3, round(420 * (to[2] - from_[2]) / stops[-1][2]))
        for t in np.linspace(0, 1, count + 1)[:-1] if to is not stops[-1] else np.linspace(0, 1, count + 1):
            x = np.interp(t * far[-1], far, part[:, 0])
            y = np.interp(t * far[-1], far, part[:, 1])
            out.append([round((x - w) / (e - w), 4), round((n - y) / (n - s), 4), round(from_[2] + t * (to[2] - from_[2]), 2)])
    return out


def stops_of(name):
    text = (ROOT / "lib/logic/journeys.dart").read_text()
    part = text[text.index(f"'{name}',") :]
    part = part[: part.index("    ),\n    Journey(") if "    ),\n    Journey(" in part else None]
    found = re.findall(r"Stop\(\s*'[^']*',\s*([\d.]+),\s*([-\d.]+),\s*([-\d.]+),", part)
    return [(float(lng), float(lat), float(km)) for km, lat, lng in found]


def moon():
    base = "https://svs.gsfc.nasa.gov/vis/a000000/a004700/a004720/"
    photo = Image.open(io.BytesIO(get(base + "lroc_color_poles_2k.tif"))).convert("RGB")
    high = np.asarray(Image.open(io.BytesIO(get(base + "ldem_16_uint.tif"))), np.float32)
    if high.ndim > 2: high = high[..., 0]
    high = nd.zoom(nd.gaussian_filter(high, 1), (1024 / high.shape[0], 2048 / high.shape[1]), order=1)
    dy, dx = np.gradient(high * .5 / 15)
    lat = np.linspace(np.pi / 2, -np.pi / 2, 1024)[:, None]
    dx = dx / np.maximum(.25, np.cos(lat))
    light = (dx * .6 + dy * .35 + .72) / np.sqrt(dx * dx + dy * dy + 1)
    colour = np.asarray(photo.resize((2048, 1024)), np.float32) / 255
    colour = np.clip((colour - .12) * 1.35, 0, 1) ** .8
    colour = colour * (.35 + .95 * np.clip(light, 0, 1.2))[..., None]
    save(np.clip(colour * .86, 0, 1), "moon")


def save(colour, name):
    file = OUT / f"{name}.webp"
    Image.fromarray((colour * 255).astype(np.uint8)).save(file, quality=80, method=6)
    print("  ", file.name, file.stat().st_size // 1024, "KB")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or [*PLACES, "moon"]:
        print(name)
        if name == "moon":
            moon()
            continue
        box, relation = PLACES[name]
        stops = stops_of(name)
        W, H, metres, photo, per_px = ground(box)
        save(paint(metres, photo, per_px), name)
        cols, rows = (round(GRID * v / max(W, H)) for v in (W, H))
        y, x = np.mgrid[0 : H - 1 : (rows + 1) * 1j, 0 : W - 1 : (cols + 1) * 1j]
        soft = nd.gaussian_filter(np.maximum(metres, 0), LONG / GRID * .45)
        high = nd.map_coordinates(soft, (y, x), order=1).clip(0, 65535).astype(np.uint16)
        # Red holds the high byte of the height, green the low one.
        Image.fromarray(np.stack([high >> 8, high & 255, high * 0], -1).astype(np.uint8)).save(OUT / f"{name}.png", optimize=True)
        line = trail(relation, [s[:2] for s in stops])
        about = {
            "wide": W / max(W, H),
            "high": H / max(W, H),
            "low": int(high.min()),
            "top": int(high.max()),
            "metres": round(per_px * max(W, H)),
            "route": follow(line, stops, box),
        }
        print("   grid", cols, rows, "top", high.max(), "route points", len(about["route"]))
        (OUT / f"{name}.json").write_text(json.dumps(about, separators=(",", ":")))


main()
