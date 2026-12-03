"""Generate scripts/data/rules_data.gd from the game aid (docs/Caringie, aide de jeu.html).

- SECTIONS: first « Déroulé du tour » and « Actions d'Autorité », read from the
  JS data of the aid's checklist (PH, ACTS); then the <details> blocks of the
  « Référence » tab. Bodies are RichTextLabel BBCode (bold, lists, tables).
  Sentences that point to the web app's tools (Registre, Calculs, Table) are
  removed.
- TIPS: the aid's static tooltips (data-tip-t / data-tip) that talk about the
  rules, plus those of the phases and actions; those of the web app's tools and
  those built in JS (« ${…} ») are dropped.

Usage: python -I tools/extract_rules.py  (from the project root)
"""
import html
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "docs" / "Caringie, aide de jeu.html"
OUT = ROOT / "scripts" / "data" / "rules_data.gd"

# tooltips of the web app's tools, unrelated to the rules
APP_TIPS = {
    "Progression du tour", "Tour précédent", "Tour suivant", "Nouvelle partie",
    "Échanger les colonnes", "Tout décocher", "Copier la sauvegarde", "Imprimer la fiche",
    "Rendre 1 PV", "Annuler un bonus", "Encaisser le revenu", "Corriger", "Reçu par accord",
    "Payé", "Recruter", "Ajouter sans payer", "Devenir maître du jeu", "Retirer de l'ordre",
    "Tirer l'ordre", "Lancer la partie", "Joueur suivant", "Tour suivant pour tous",
    "Réinitialiser la table", "Sur la page maintenant", "Prestige", "Donner la main",
    "A gagne", "Statu quo", "B gagne", "Dépenser 1 palier", "Perdre 1 PV",
}
APP_WORDS = ("Registre", "Calculs", "Table ›", "appli", "fiche du héros", "Une fenêtre")


def text(s: str) -> str:
    return html.unescape(re.sub(r"\s+", " ", s)).strip()


def inline(s: str) -> str:
    """Inline HTML -> BBCode (bold, italic), the rest as text."""
    s = re.sub(r"<svg.*?</svg>", "", s, flags=re.S)
    s = re.sub(r"<(b|strong)\b[^>]*>(.*?)</\1>", r"[b]\2[/b]", s, flags=re.S)
    s = re.sub(r"<(i|em)\b[^>]*>(.*?)</\1>", r"[i]\2[/i]", s, flags=re.S)
    s = re.sub(r"<[^>]+>", " ", s)
    return text(s)


def no_app(t: str) -> str:
    """Remove the sentences (or parentheses) that point to the web app's tools."""
    t = re.sub(r"\s*\([^)]*(?:Registre|Calculs|fiche du héros)[^)]*\)", "", t)
    parts = re.split(r"(?<=[.!?])\s+", t)
    return " ".join(x for x in parts if not any(w in x for w in APP_WORDS)).strip()


def table(t: str) -> str:
    rows = []
    for r in re.findall(r"<tr\b[^>]*>(.*?)</tr>", t, re.S):
        cells = [inline(c) for c in re.findall(r"<t[hd]\b[^>]*>(.*?)</t[hd]>", r, re.S)]
        if not cells:
            continue
        if "<th" in r:
            rows.append("[b]" + " · ".join(cells) + "[/b]")
        elif len(cells) > 1:
            rows.append("[b]" + cells[0] + "[/b] : " + " · ".join(cells[1:]))
        else:
            rows.append(cells[0])
    return "\n".join(rows)


def body(b: str) -> str:
    """Body of a block, in order: bold subtitles, tables, lists,
    paragraphs; the app's calculators and interactive dice are removed."""
    b = re.sub(r'<div class="try"[^>]*>.*?</div>', "", b, flags=re.S)
    b = re.sub(r'<div class="dice".*?</div>\s*</div>', "", b, flags=re.S)
    b = re.sub(r"<svg.*?</svg>", "", b, flags=re.S)
    keep = []

    def stash(t: str) -> str:
        keep.append(t)
        return "\n@@%d@@\n" % (len(keep) - 1)

    def items(m) -> str:
        lis = re.findall(r"<li\b[^>]*>(.*?)</li>", m.group(0), re.S)
        return stash("\n".join("• " + no_app(inline(li)) for li in lis if no_app(inline(li))))

    b = re.sub(r"<table\b.*?</table>", lambda m: stash(table(m.group(0))), b, flags=re.S)
    b = re.sub(r"<(ul|ol)\b.*?</\1>", items, b, flags=re.S)
    b = re.sub(r"<h[34]\b[^>]*>(.*?)</h[34]>", lambda m: stash("[b]" + inline(m.group(1)) + "[/b]"), b, flags=re.S)
    b = re.sub(r'<span class="formula">(.*?)</span>', lambda m: stash("[b]" + inline(m.group(1)) + "[/b]"), b, flags=re.S)
    b = re.sub(r"</?(p|div|section|br)\b[^>]*>", "\n", b)
    out = []
    for line in b.split("\n"):
        m = re.fullmatch(r"\s*@@(\d+)@@\s*", line)
        if m:
            out.append(keep[int(m.group(1))])
        else:
            t = no_app(inline(line))
            if t:
                out.append(t)
    return "\n".join(out)


def js_data(src: str, start: str, end: str):
    """JS literal (PH, ACTS) -> Python data. The « has(profil) ? a : b » variants
    keep the general form b: only the app customises by the chosen heroes."""
    a = src.index(start) + len(start) - 1
    b = src.index(end, a)
    js = src[a:b + 2]
    js = re.sub(r'\.\.\.\(has\("\w+"\)\?\[.*?\]:\[(.*?)\]\)', r"\1", js, flags=re.S)
    js = re.sub(r"has\(\"\w+\"\)\?'[^']*':(\"[^\"]*\")", r"\1", js)
    js = re.sub(r'([{,]\s*)(\w+):', r'\1"\2":', js)
    js = re.sub(r",\s*([\]}])", r"\1", js)
    return json.loads(js)


def turn_sections(src: str):
    tips = {}
    lines = []
    for ph in js_data(src, "const PH=[", "\n];"):
        lines.append("[b]%s[/b] · %s" % (ph["t"], ph["who"]))
        if ph.get("tip"):
            lines.append(ph["tip"])
            tips[{"Héros": "Activation de héros"}.get(ph["t"], ph["t"])] = ph["tip"]
        for it in ph["items"]:
            d = it[1] if isinstance(it[1], list) else [it[1]]
            d = [x for x in (no_app(inline(x)) for x in d) if x]
            if len(d) == 1:
                lines.append("• [b]%s[/b] : %s" % (it[0], d[0]))
            elif d:
                lines.append("• [b]%s[/b]" % it[0])
                lines += ["    – " + x for x in d]
        lines.append("")
    turn = ("Déroulé du tour", "les phases, dans l'ordre", "\n".join(lines).strip())
    lines = []
    for a in js_data(src, "const ACTS=()=>[", "\n];"):
        lines.append("[b]%s[/b] · %s" % (a["n"], a["cost"]))
        lines.append(a["what"] + " " + a["costTip"])
        lines += ["• " + no_app(inline(r)) for r in a["rules"]]
        lines.append("")
        tips[a["n"]] = "%s Coût : %s. %s" % (a["what"], a["cost"], a["costTip"])
    acts = ("Actions d'Autorité", "recruter, déplacer, combattre, influencer, ravitailler", "\n".join(lines).strip())
    return [turn, acts], tips


def gd(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def main() -> None:
    src = SRC.read_text(encoding="utf-8")
    sections, turn_tips = turn_sections(src)
    a = src.index(">Référence</h2>")
    b = src.index("<h2", a + 10)
    for chunk in src[a:b].split("<details")[1:]:
        summ = re.search(r"<summary>(.*?)</summary>", chunk, re.S)
        title = inline(re.search(r"<h3>(.*?)</h3>", summ.group(1), re.S).group(1))
        sub = re.search(r"<span>(.*?)</span>", summ.group(1), re.S)
        rest = chunk[summ.end():chunk.rfind("</details>")]
        sections.append((title, inline(sub.group(1)) if sub else "", body(rest)))
    tips = {}
    for m in re.finditer(r'data-tip-t="([^"]*)"\s+data-tip="([^"]*)"', src):
        t, d = html.unescape(m.group(1)), html.unescape(m.group(2))
        if "${" in t or "${" in d or t in APP_TIPS:
            continue
        tips.setdefault(t, d)
    for t, d in turn_tips.items():
        tips.setdefault(t, d)
    lines = [
        "class_name RulesData",
        "extends RefCounted",
        "## GENERATED by tools/extract_rules.py from docs/Caringie, aide de jeu.html.",
        "## Do not edit by hand: fix the game aid or the extractor, then rerun.",
        "",
        "## Rules: {t: title, sub: subtitle, body: BBCode}.",
        "const SECTIONS := [",
    ]
    for t, s, bd in sections:
        lines.append("\t{\"t\": %s, \"sub\": %s, \"body\": %s}," % (gd(t), gd(s), gd(bd)))
    lines += ["]", "", "## Game aid tooltips on the rules: title -> description.", "const TIPS := {"]
    for t, d in tips.items():
        lines.append("\t%s: %s," % (gd(t), gd(d)))
    lines += ["}", ""]
    OUT.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    print("%d sections, %d infobulles -> %s" % (len(sections), len(tips), OUT))


if __name__ == "__main__":
    main()
