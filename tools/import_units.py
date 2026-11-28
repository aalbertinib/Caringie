"""Copie les sprites d'unités (archive « GdG units » décompressée) dans assets/units/.

  uv run --no-project --with pillow --with numpy python tools/import_units.py "<dossier GdG units>"

Sortie : assets/units/<couleur>/<clé>.png (RGBA 55×55) et assets/units/pnj/<clé>.png.
La couleur « olive » (Lucerne) n'existe pas dans l'archive : elle est dérivée de
« yellow » en recolorant les pixels qui diffèrent entre les jeux jaune et rouge.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "units"

SETS = ["BLUE", "DGREEN", "GRAY", "GREEN", "LBLUE", "LGREEN", "ORANGE", "PINK", "RED", "VIOLET", "YELLOW"]
KEYS = {
    "levee": "Levee", "dhuir": "HommesDarmes", "arch": "ArcherLibre", "garde": "GardesSaigdhuir02",
    "varh": "Varrhliges", "curie": "DhuirsCurie",
    "dip_m": "DiplomateM", "dip_f": "DiplomateF", "str_m": "StrategeM02", "str_f": "StrategeF",
    "cha_m": "ChampionM", "cha_f": "ChampionF",
}
PNJ = {"rout": "Routiers 00", "freohild": "Freohild Hautecime", "reynalt": "Reynalt Carmes", "veinhild": "Veinhild Lucerne"}
OLIVE_FACTOR = np.array([152 / 247, 136 / 218, 1.0])  # jaune de la carte -> olive de la carte


def find(folder: Path, base: str) -> Path:
    for f in folder.glob("*.png"):
        if f.stem.split(" ")[0].lower() == base.lower():
            return f
    raise SystemExit(f"introuvable : {folder.name}/{base}")


def load(p: Path) -> np.ndarray:
    return np.array(Image.open(p).convert("RGBA"))


def main() -> None:
    src = Path(sys.argv[1])
    for s in SETS:
        d = OUT / s.lower()
        d.mkdir(parents=True, exist_ok=True)
        for k, base in KEYS.items():
            Image.fromarray(load(find(src / s, base))).save(d / f"{k}.png")
    d = OUT / "olive"
    d.mkdir(parents=True, exist_ok=True)
    for k, base in KEYS.items():
        y = load(find(src / "YELLOW", base))
        r = load(find(src / "RED", base))
        team = (np.abs(y[..., :3].astype(int) - r[..., :3].astype(int)).sum(axis=2) > 30) & (y[..., 3] > 0)
        o = y.copy()
        o[..., :3][team] = np.clip(y[..., :3][team] * OLIVE_FACTOR, 0, 255).astype(np.uint8)
        Image.fromarray(o).save(d / f"{k}.png")
    d = OUT / "pnj"
    d.mkdir(parents=True, exist_ok=True)
    for k, name in PNJ.items():
        Image.fromarray(load(src / "PNJ" / f"{name}.png")).save(d / f"{k}.png")
    print("ok :", OUT)


if __name__ == "__main__":
    main()
