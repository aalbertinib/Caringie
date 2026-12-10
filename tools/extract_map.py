"""Build the Caringie map from three images in tools/.

  map_source.png   the board map: which province is which (names, houses, capitals)
  map_regions.png  the drawn layer with the province outlines (same provinces, redrawn)
  map_terrain.png  the detailed terrain, same frame as map_regions.png

The provinces of map_source.png are moved onto map_regions.png by a fitted stretch
(SRC_FROM_NEW), then snapped to its outlines.

Outputs:
  assets/map/carte.png      the terrain (map_terrain.png)
  assets/map/provinces.png  R = province index + 1 (0 = out of play, 255 = mountain inside the board)
                            G = in a province: index + 1 of the nearest other province (0 = sea,
                                outside, mountain); out of play: index + 1 of the nearest province
                            B = distance to the province edge (out of play: to the nearest province),
                                in 1/8 map pixels (255 = 31.9 px or more)
  assets/map/relief.png     255 = mountain range drawn on the terrain inside a province (marches go round)
  scripts/data/map_data.gd  names, label and token positions, adjacencies (shared borders of the drawn map)

Run from the project root:
  uv run --no-project --with scipy --with pillow --with numpy python tools/extract_map.py
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "map_source.png"
REGIONS = ROOT / "tools" / "map_regions.png"
TERRAIN = ROOT / "tools" / "map_terrain.png"
# map_regions pixel (x, y) -> map_source pixel (x * SX + OX, y * SY + OY); fitted on the
# outlines (mean gap about 3 px), the two islands of the south give the horizontal scale.
SRC_FROM_NEW = (0.93435, -14.015, 0.8505, 110.039)

# Colour of each region on the source map -> house (data.gd).
REGION_COLS = {
    "danebois": (193, 247, 48), "pertuisane": (57, 247, 238), "hautecime": (247, 218, 48),
    "lanceau": (152, 57, 89), "ceste": (150, 147, 132), "carmes": (57, 247, 73),
    "framee": (57, 167, 238), "curie": (247, 57, 48), "bravecoeur": (247, 136, 48),
    "lucerne": (152, 136, 48), "contus": (247, 116, 163), "seurin": (57, 152, 100),
}
MOUNTAIN = (119, 86, 63)
MARKER = (53, 21, 0)

# Name -> (house, approximate point of the name on the source map). Capitals first.
NAMES = {
    "danebois": [("Bruc", 193, 312), ("Langon", 333, 300), ("Beliet", 446, 348), ("Capèle", 425, 421)],
    "pertuisane": [("Barante", 571, 437), ("Clive", 528, 284), ("Caunelat", 666, 276), ("Mansle", 585, 356)],
    "hautecime": [("Kaldwyn", 410, 509), ("Monrollet", 267, 507), ("Braud", 394, 615), ("Veauce", 516, 737)],
    "lanceau": [("Calande", 684, 542), ("Haguerue", 761, 388), ("Rambures", 583, 634)],
    "ceste": [("Attres-bois", 1292, 425), ("Bassane", 1085, 334), ("Touvre", 1493, 469), ("Bandiat", 1210, 520)],
    "carmes": [("Vertcastel", 966, 433), ("Hilaire", 856, 494), ("Aume", 979, 554), ("Pombarat", 1142, 611)],
    "framee": [("Morogues", 883, 765), ("Montguy", 768, 635), ("Marennes", 740, 741), ("Hauterive", 831, 831)],
    "curie": [("Demetras", 667, 836), ("Montbrun", 565, 873), ("Aulps", 502, 988), ("Carcans", 756, 996), ("Loyère", 676, 1036)],
    "bravecoeur": [("Queren", 967, 1146), ("Puy-las", 524, 1123), ("Argis", 646, 1198), ("Layre", 828, 1179)],
    "lucerne": [("Tugurio", 1498, 830), ("Montalivet", 1363, 626), ("Bricogne", 1531, 603)],
    "contus": [("Coutras", 1658, 1004), ("Donssant", 1625, 720), ("Castelblanc", 1595, 866), ("Landebois", 1539, 1079)],
    "seurin": [("Rochecastel", 1362, 1056), ("Adour", 1465, 954), ("Genteau", 1460, 1135)],
}

# Mountain ranges drawn on map_terrain.png: rock blobs of at least this many pixels (relief.png).
ROCK_MIN = 1500

EIGHT = np.ones((3, 3), bool)


def main() -> None:
    img = np.array(Image.open(SRC).convert("RGB"))
    a = img.astype(int)
    h, w, _ = a.shape
    out = img.copy()

    # 1. Provinces: connected components of each region colour.
    provs = []
    for fac, col in REGION_COLS.items():
        m = np.all(a == col, axis=2)
        lab, n = ndi.label(m)
        sizes = ndi.sum(m, lab, range(1, n + 1))
        comps = [lab == i + 1 for i, s in enumerate(sizes) if s >= 1500]
        if len(comps) != len(NAMES[fac]):
            raise SystemExit(f"{fac}: {len(comps)} composantes pour {len(NAMES[fac])} noms")
        for i, (name, px, py) in enumerate(NAMES[fac]):
            best = min(comps, key=lambda c: _dist_to(c, px, py))
            comps = [c for c in comps if c is not best]
            provs.append({"name": name, "fac": fac, "col": col, "capital": i == 0, "mask": best,
                          "px": px, "py": py})

    # 2. Capital markers (diamonds): clusters of the MARKER colour.
    mk = np.all(np.abs(a - MARKER) <= 12, axis=2)
    lab, n = ndi.label(mk, EIGHT)
    markers = []
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab == i)
        if 15 <= len(xs) and xs.max() - xs.min() < 30 and ys.max() - ys.min() < 30:
            markers.append(((xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2))
    yy, xx = np.mgrid[0:h, 0:w]
    keep = np.zeros((h, w), bool)
    for mx, my in markers:
        keep |= (np.abs(xx - mx) + np.abs(yy - my)) <= 11
    print(f"{len(markers)} repères de capitale")

    # 3. Erase the names: holes of each province, apart from mountains and markers.
    for p in provs:
        filled = ndi.binary_fill_holes(p["mask"])
        holes = filled & ~p["mask"]
        lab, n = ndi.label(holes, EIGHT)
        text = np.zeros((h, w), bool)
        for i in range(1, n + 1):
            c = lab == i
            if np.all(a[c] == MOUNTAIN, axis=1).sum() > 20:
                continue
            ys, xs = np.nonzero(c)
            # a letter lies around the name point; any other hole is left as it is
            if abs(xs.mean() - p["px"]) > 90 or abs(ys.mean() - p["py"]) > 14:
                continue
            text |= c & ~keep
        # the rest of a hole mixed with a marker (letter stuck to it) stays in the marker
        ys, xs = np.nonzero(text)
        if len(xs) == 0:
            raise SystemExit(f"{p['name']}: aucun texte trouvé")
        out[text] = p["col"]
        p["filled"] = filled
        p["text_box"] = (xs.min(), ys.min(), xs.max(), ys.max())

    # 4. Index map (borders assigned to the nearest province, within 4 px).
    idx = np.zeros((h, w), np.uint8)
    for i, p in enumerate(provs):
        idx[p["filled"]] = i + 1
    dist, (iy, ix) = ndi.distance_transform_edt(idx == 0, return_indices=True)
    near = (idx == 0) & (dist <= 4)
    idx[near] = idx[iy[near], ix[near]]

    # 5. Adjacencies: provinces separated by a simple border (<= 8 px).
    #    A contact through a single point (corner) counts too.
    adj = set()
    for i, p in enumerate(provs):
        grown = ndi.binary_dilation(p["filled"], EIGHT, iterations=4)
        for j in np.unique(idx[grown & (idx != i + 1) & (idx != 0)]):
            other = provs[j - 1]
            if not (ndi.binary_dilation(other["filled"], EIGHT, iterations=4) & p["filled"]).any():
                continue
            adj.add(tuple(sorted((i, int(j) - 1))))

    # 6. Onto the new layers: province index, border fields, labels, tokens.
    P, mount = _retarget(idx)
    rock = _rock(P.shape)
    nh, nw = P.shape
    D = np.full(P.shape, 0.0)
    G = np.zeros(P.shape, np.uint8)
    for i in range(1, len(provs) + 1):
        ys, xs = np.nonzero(P == i)
        if len(xs) == 0:
            raise SystemExit(f"{provs[i - 1]['name']}: absente de map_regions.png")
        y0, y1, x0, x1 = max(ys.min() - 40, 0), min(ys.max() + 40, nh), max(xs.min() - 40, 0), min(xs.max() + 40, nw)
        sub = P[y0:y1, x0:x1]
        m = sub == i
        d, (jy, jx) = ndi.distance_transform_edt(m, return_indices=True)
        D[y0:y1, x0:x1][m] = d[m]
        G[y0:y1, x0:x1][m] = sub[jy, jx][m]
    # out of play: distance to and index of the nearest province (halo of its house)
    out = (P == 0) & ~mount
    d0, (jy, jx) = ndi.distance_transform_edt(P == 0, return_indices=True)
    D[out] = d0[out]
    G[out] = P[jy, jx][out]
    sx, ox, sy, oy = SRC_FROM_NEW
    new_adj = set()
    for i in range(1, len(provs) + 1):
        for j in np.unique(G[(P == i) & (D <= 2)]):   # province pixels only (P == i)
            if j:
                new_adj.add(tuple(sorted((i - 1, int(j) - 1))))
    if new_adj != adj:
        print("adjacences de map_source.png absentes de la carte dessinée (map_data suit la carte dessinée) :",
              [(provs[i]["name"], provs[j]["name"]) for i, j in sorted(adj - new_adj)],
              "ajoutées :", [(provs[i]["name"], provs[j]["name"]) for i, j in sorted(new_adj - adj)])
    adj = new_adj
    for i, p in enumerate(provs):
        x0, y0, x1, y1 = p["text_box"]
        p["label"] = (((x0 + x1) / 2 - ox) / sx, ((y0 + y1) / 2 - oy) / sy)
        p["label_h"] = round((y1 - y0 + 1) / sy)
        # token: the innermost point of the province, away from the name
        free = P == i + 1
        lx, ly = p["label"]
        hw = (x1 - x0) / sx / 2 + 10
        free[max(0, int(ly - p["label_h"])):int(ly + p["label_h"]) + 1, max(0, int(lx - hw)):int(lx + hw) + 1] = False
        p["token"] = _token(free, rock, P, [j + 1 for a, b in adj for j in ((b,) if a == i else (a,) if b == i else ())])

    Image.open(TERRAIN).convert("RGB").save(ROOT / "assets" / "map" / "carte.png", optimize=True)
    rgb = np.zeros((nh, nw, 3), np.uint8)
    rgb[..., 0] = np.where(mount & (P == 0), 255, P)
    rgb[..., 1] = G
    rgb[..., 2] = np.clip(np.round(D * 8), 0, 255)
    Image.fromarray(rgb).save(ROOT / "assets" / "map" / "provinces.png", optimize=True)
    Image.fromarray(np.where(rock & (P > 0), 255, 0).astype(np.uint8)).save(ROOT / "assets" / "map" / "relief.png", optimize=True)
    _write_gd(provs, adj, nw, nh)
    print(f"{len(provs)} provinces, {len(adj)} adjacences")


## Token of a province (free: its pixels minus the name): on the open land that reaches the most
## neighbours (then the largest), well inside it (at least 0.85 of its deepest point) and nearest to
## its centre of mass, so a bent or pocketed province gets a central spot, not a remote bulb.
## On the rock when the open land is too thin (under 10 px deep).
def _token(free: np.ndarray, rock: np.ndarray, P: np.ndarray, nbrs: list) -> tuple:
    best, key = None, None
    lab, n = ndi.label(free & ~rock)
    near = ndi.binary_dilation(~rock & np.isin(P, nbrs), iterations=3)
    for k in range(1, n + 1):
        part = lab == k
        kk = (int((part & near).any()) * len(set(np.unique(P[ndi.binary_dilation(part, iterations=3) & ~rock])) & set(nbrs)), int(part.sum()))
        if key is None or kk > key:
            best, key = part, kk
    if best is None or ndi.distance_transform_edt(best).max() < 10:
        best = free
    d = ndi.distance_transform_edt(best)
    ys, xs = np.nonzero(d >= 0.85 * d.max())
    cy, cx = ndi.center_of_mass(best)
    j = np.argmin((ys - cy) ** 2 + (xs - cx) ** 2)
    return (int(xs[j]), int(ys[j]))


## Mountain ranges drawn on map_terrain.png (rock blobs of ROCK_MIN px or more). The provinces keep
## the outlines of map_regions.png; marches are drawn around this relief (assets/map/relief.png).
def _rock(shape) -> np.ndarray:
    t = np.array(Image.open(TERRAIN).convert("RGB")).astype(int)
    r, g, b = t[..., 0], t[..., 1], t[..., 2]
    rock = (g < r + 8) & ~((b > r + 10) & (b > g - 10))   # not green, not water
    rock = ndi.binary_closing(rock, np.ones((5, 5)), iterations=2)
    rock = ndi.binary_opening(rock, np.ones((3, 3)), iterations=2)
    lab, k = ndi.label(rock)
    rock = np.isin(lab, np.nonzero(ndi.sum(rock, lab, range(1, k + 1)) >= ROCK_MIN)[0] + 1)
    assert rock.shape == shape
    return rock


## Province index of map_source.png moved onto map_regions.png and snapped to its outlines.
## Returns the index map and the in-board mountain mask, at the size of map_regions.png.
def _retarget(idx: np.ndarray):
    layer = Image.open(REGIONS).convert("RGBA")
    flat = Image.new("RGBA", layer.size, "white")
    flat.alpha_composite(layer)   # the layer is half transparent: read it as drawn on paper
    raw = np.array(flat.convert("RGB")).astype(int)
    r, g, b = raw[..., 0], raw[..., 1], raw[..., 2]
    white = (r > 200) & (g > 200) & (b > 200)
    mount = (r < 200) & (r > 60) & (r - b > 25)   # brown: impassable mountains
    h, w = white.shape
    sx, ox, sy, oy = SRC_FROM_NEW
    yy, xx = np.mgrid[0:h, 0:w]
    warp = idx[np.clip(np.round(yy * sy + oy).astype(int), 0, idx.shape[0] - 1),
               np.clip(np.round(xx * sx + ox).astype(int), 0, idx.shape[1] - 1)].astype(int)
    lab, n = ndi.label(white)
    P = np.zeros((h, w), np.uint8)
    for i, sl in enumerate(ndi.find_objects(lab), 1):
        m = lab[sl] == i
        if m.sum() < 200:
            continue
        v = warp[sl][m]
        v = v[v > 0]
        if len(v) < 0.3 * m.sum():
            continue   # sea or land outside the provinces
        cnt = np.bincount(v)
        top = cnt.argmax()
        if cnt[top] >= 0.85 * len(v):
            P[sl][m] = top
        else:
            # an outline is missing between two provinces: split along the old border
            wv = warp[sl]
            j = ndi.distance_transform_edt(wv == 0, return_distances=False, return_indices=True)
            P[sl][m] = wv[j[0], j[1]][m]
    # the ink lines (and their anti-aliased grey) take the nearest province
    dist, (iy, ix) = ndi.distance_transform_edt(P == 0, return_indices=True)
    fill = (P == 0) & ~mount & (dist < 6)
    P[fill] = P[iy[fill], ix[fill]]
    return P, mount


def _dist_to(mask: np.ndarray, x: int, y: int) -> float:
    ys, xs = np.nonzero(mask)
    return float(np.min((xs - x) ** 2 + (ys - y) ** 2))


def _write_gd(provs: list, adj: set, w: int, h: int) -> None:
    L = [
        "class_name MapData",
        "extends RefCounted",
        "## Caringie map geometry. GENERATED by tools/extract_map.py from tools/map_source.png,",
        "## map_regions.png and map_terrain.png: do not edit by hand, rerun the script.",
        "## \"idx\" = value of the R channel in assets/map/provinces.png (index + 1).",
        "",
        f"const SIZE := Vector2({w}, {h})",
        "",
        "const PROV := {",
    ]
    for i, p in enumerate(provs):
        cx, cy = p["label"]
        col = "#%02x%02x%02x" % p["col"]
        L.append(
            f'\t"{p["name"]}": {{"idx": {i + 1}, "fac": "{p["fac"]}", "capital": {str(p["capital"]).lower()}, '
            f'"label": Vector2({cx:.0f}, {cy:.0f}), "label_h": {p["label_h"]}, '
            f'"token": Vector2({p["token"][0]}, {p["token"][1]}), "base": Color("{col}")}},'
        )
    L += ["}", "", "const ADJ := ["]
    for i, j in sorted(adj):
        L.append(f'\t["{provs[i]["name"]}", "{provs[j]["name"]}"],')
    L += ["]", ""]
    (ROOT / "scripts" / "data" / "map_data.gd").write_text("\n".join(L), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
