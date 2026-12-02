"""Extrait la carte de Caringie depuis tools/map_source.png.

Sorties :
  assets/map/carte.png      la carte sans ses noms (les noms deviennent des Label Godot)
  assets/map/provinces.png  carte d'index : canal R = indice de province + 1 (0 = hors province)
  scripts/data/map_data.gd       noms, positions des étiquettes et des pions, adjacences

Lancer depuis la racine du projet :
  uv run --no-project --with scipy --with pillow --with numpy python tools/extract_map.py
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "map_source.png"

# Couleur de chaque région sur la carte source -> maison (data.gd).
REGION_COLS = {
    "danebois": (193, 247, 48), "pertuisane": (57, 247, 238), "hautecime": (247, 218, 48),
    "lanceau": (152, 57, 89), "ceste": (150, 147, 132), "carmes": (57, 247, 73),
    "framee": (57, 167, 238), "curie": (247, 57, 48), "bravecoeur": (247, 136, 48),
    "lucerne": (152, 136, 48), "contus": (247, 116, 163), "seurin": (57, 152, 100),
}
MOUNTAIN = (119, 86, 63)
MARKER = (53, 21, 0)

# Nom -> (maison, point approximatif du nom sur la carte source). Capitales en premier.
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

EIGHT = np.ones((3, 3), bool)


def main() -> None:
    img = np.array(Image.open(SRC).convert("RGB"))
    a = img.astype(int)
    h, w, _ = a.shape
    out = img.copy()

    # 1. Provinces : composantes connexes de chaque couleur de région.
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

    # 2. Repères de capitale (losanges) : amas de la couleur MARKER.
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

    # 3. Effacer les noms : trous de chaque province, hors montagnes et repères.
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
            # une lettre se trouve autour du point du nom ; tout autre trou reste tel quel
            if abs(xs.mean() - p["px"]) > 90 or abs(ys.mean() - p["py"]) > 14:
                continue
            text |= c & ~keep
        # le reste d'un trou mêlé à un repère (lettre collée) reste dans le repère
        ys, xs = np.nonzero(text)
        if len(xs) == 0:
            raise SystemExit(f"{p['name']}: aucun texte trouvé")
        out[text] = p["col"]
        p["filled"] = filled
        p["text_box"] = (xs.min(), ys.min(), xs.max(), ys.max())

    # 4. Carte d'index (bordures attribuées à la province la plus proche, sur 4 px).
    idx = np.zeros((h, w), np.uint8)
    for i, p in enumerate(provs):
        idx[p["filled"]] = i + 1
    dist, (iy, ix) = ndi.distance_transform_edt(idx == 0, return_indices=True)
    near = (idx == 0) & (dist <= 4)
    idx[near] = idx[iy[near], ix[near]]

    # 5. Adjacences : provinces séparées par une simple bordure (<= 8 px).
    #    Un contact par un seul point (coin) compte aussi.
    adj = set()
    for i, p in enumerate(provs):
        grown = ndi.binary_dilation(p["filled"], EIGHT, iterations=4)
        for j in np.unique(idx[grown & (idx != i + 1) & (idx != 0)]):
            other = provs[j - 1]
            if not (ndi.binary_dilation(other["filled"], EIGHT, iterations=4) & p["filled"]).any():
                continue
            adj.add(tuple(sorted((i, int(j) - 1))))

    # 6. Pion : le point le plus intérieur de la province, hors nom.
    for p in provs:
        x0, y0, x1, y1 = p["text_box"]
        free = p["filled"].copy()
        free[max(0, y0 - 8):y1 + 9, max(0, x0 - 8):x1 + 9] = False
        d = ndi.distance_transform_edt(free)
        ty, tx = np.unravel_index(np.argmax(d), d.shape)
        p["token"] = (int(tx), int(ty))

    Image.fromarray(out).save(ROOT / "assets" / "map" / "carte.png", optimize=True)
    rgb = np.zeros((h, w, 3), np.uint8)
    rgb[..., 0] = idx
    Image.fromarray(rgb).save(ROOT / "assets" / "map" / "provinces.png", optimize=True)
    _write_gd(provs, adj, w, h)
    print(f"{len(provs)} provinces, {len(adj)} adjacences")


def _dist_to(mask: np.ndarray, x: int, y: int) -> float:
    ys, xs = np.nonzero(mask)
    return float(np.min((xs - x) ** 2 + (ys - y) ** 2))


def _write_gd(provs: list, adj: set, w: int, h: int) -> None:
    L = [
        "class_name MapData",
        "extends RefCounted",
        "## Géométrie de la carte de Caringie. GÉNÉRÉ par tools/extract_map.py depuis",
        "## tools/map_source.png : ne pas éditer à la main, relancer le script.",
        "## \"idx\" = valeur du canal R dans assets/map/provinces.png (indice + 1).",
        "",
        f"const SIZE := Vector2({w}, {h})",
        "",
        "const PROV := {",
    ]
    for i, p in enumerate(provs):
        x0, y0, x1, y1 = p["text_box"]
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        col = "#%02x%02x%02x" % p["col"]
        L.append(
            f'\t"{p["name"]}": {{"idx": {i + 1}, "fac": "{p["fac"]}", "capital": {str(p["capital"]).lower()}, '
            f'"label": Vector2({cx:.0f}, {cy:.0f}), "label_h": {y1 - y0 + 1}, '
            f'"token": Vector2({p["token"][0]}, {p["token"][1]}), "base": Color("{col}")}},'
        )
    L += ["}", "", "const ADJ := ["]
    for i, j in sorted(adj):
        L.append(f'\t["{provs[i]["name"]}", "{provs[j]["name"]}"],')
    L += ["]", ""]
    (ROOT / "scripts" / "data" / "map_data.gd").write_text("\n".join(L), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
