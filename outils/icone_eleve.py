"""Fabrique l'icône de l'application Espace Élève.

    python outils/icone_eleve.py

POURQUOI UNE ICÔNE À PART. Les deux applications s'installent sur le même
téléphone. Avec la même icône, un cadre qui a les deux — et il y en aura, ne
serait-ce que pour vérifier ce que voient ses élèves — ne saurait pas laquelle
il ouvre. Deux noms différents ne suffisent pas : dans le tiroir, on reconnaît
d'abord une image.

CE QUI CHANGE, ET CE QUI NE CHANGE PAS. L'écusson de l'ENSOA reste : c'est la
même école, et l'application de l'élève n'a pas à s'inventer une identité.
C'est le FOND qui change — blanc pour les cadres, bleu marine pour les élèves.
Reconnaissable d'un coup d'œil, à la taille réelle d'une icône, sans lire.

CE QUE CE SCRIPT ÉCRIT, et pourquoi deux jeux de fichiers :

  android/app/src/eleve/res/values/colors.xml
      Le fond de l'icône adaptative. C'est CE fichier qui agit sur tous les
      téléphones d'aujourd'hui (Android 8 et au-delà) : la fusion des
      ressources fait primer la déclinaison sur `main`, et l'écusson en
      avant-plan est repris de `main` sans être recopié.

  android/app/src/eleve/res/mipmap-*/ic_launcher.png
      L'icône d'autrefois, pour Android 7 et antérieurs, qui ignorent l'icône
      adaptative. Sans eux, un vieux téléphone afficherait l'icône des cadres.

N'exécuter ce script qu'après avoir changé `assets/images/icone_ensoa.png` ou
la couleur ci-dessous. Les fichiers produits sont versionnés : ils n'ont pas à
être refabriqués à chaque compilation, et `flutter_launcher_icons` ne les
touche pas — il ne connaît que `main`.
"""

from __future__ import annotations

import pathlib
import sys

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    sys.exit(
        "Pillow est requis : python -m pip install Pillow\n"
        "Rien n'a été écrit."
    )

# Le bleu marine de l'école, celui du thème de l'application.
MARINE = (16, 31, 60, 255)

# Les densités, et la taille de l'icône pour chacune. Ce sont celles que
# `main` porte déjà : s'en écarter donnerait une icône floue.
DENSITES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

# L'écusson ne touche pas les bords : Android rogne l'icône selon la forme
# choisie par le constructeur — cercle, carré arrondi, goutte. Sans cette
# marge, les angles de l'écusson seraient coupés. 16 %, comme l'`inset` de
# l'icône adaptative de `main`, pour que les deux se ressemblent.
MARGE = 0.16

COULEURS = """<?xml version="1.0" encoding="utf-8"?>
<!--
  Le fond de l'icône de l'application Espace Élève.

  Il ne porte pas le même nom qu'un autre fichier par hasard : `main` déclare
  `ic_launcher_background` en blanc, et la fusion des ressources Android fait
  primer la déclinaison. C'est tout le mécanisme — rien à recopier d'autre,
  l'écusson en avant-plan reste celui de `main`.

  Fabriqué par outils/icone_eleve.py. Ne pas modifier à la main : changez la
  couleur dans le script, et relancez-le.
-->
<resources>
    <color name="ic_launcher_background">#101F3C</color>
</resources>
"""


def main() -> int:
    racine = pathlib.Path(__file__).resolve().parent.parent
    source = racine / "assets" / "images" / "icone_ensoa.png"
    if not source.is_file():
        sys.exit(f"Écusson introuvable : {source}\nRien n'a été écrit.")

    base = racine / "android" / "app" / "src" / "eleve" / "res"

    ecusson = Image.open(source).convert("RGBA")

    valeurs = base / "values"
    valeurs.mkdir(parents=True, exist_ok=True)
    (valeurs / "colors.xml").write_text(COULEURS, encoding="utf-8")
    print(f"  ecrit  {(valeurs / 'colors.xml').relative_to(racine)}")

    for densite, taille in DENSITES.items():
        fond = Image.new("RGBA", (taille, taille), MARINE)
        dedans = max(1, round(taille * (1 - 2 * MARGE)))
        # LANCZOS : l'écusson descend de 1024 px à 48 ; un rééchantillonnage
        # grossier mangerait les filets de l'emblème.
        petit = ecusson.resize((dedans, dedans), Image.LANCZOS)
        marge = (taille - dedans) // 2
        fond.alpha_composite(petit, (marge, marge))

        dossier = base / f"mipmap-{densite}"
        dossier.mkdir(parents=True, exist_ok=True)
        cible = dossier / "ic_launcher.png"
        fond.save(cible, "PNG", optimize=True)
        print(f"  ecrit  {cible.relative_to(racine)}  ({taille}x{taille})")

    print("\nIcone de l'Espace Eleve refabriquee.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
