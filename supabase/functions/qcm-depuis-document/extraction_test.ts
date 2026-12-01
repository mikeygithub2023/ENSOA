// Épreuves de l'extraction de texte.
//
//   deno test --allow-read --allow-net --allow-env --allow-sys \
//     supabase/functions/qcm-depuis-document/extraction_test.ts
//
// Les documents sont fabriqués ici même, pas déposés dans le dépôt : un
// .docx est une archive ZIP de XML, un PDF s'écrit à la main. On éprouve
// ainsi le format réel — les chemins internes, l'ordre des diapositives, les
// entités XML — et non une imitation commode.

import { assert, assertEquals, assertRejects, assertStringIncludes } from
  "jsr:@std/assert@1";
import { zipSync, strToU8 } from "npm:fflate@0.8.2";
import {
  DocumentIllisible,
  extensionDe,
  extraireTexte,
  MAX_SIGNES,
  texteDuDocx,
  texteDuPptx,
} from "./extraction.ts";

// ---------------------------------------------------------------- fabriques

function docx(paragraphes: string[], extra = ""): Uint8Array {
  const corps = paragraphes
    .map((t) => `<w:p><w:r><w:t xml:space="preserve">${t}</w:t></w:r></w:p>`)
    .join("") + extra;
  return zipSync({
    "[Content_Types].xml": strToU8("<Types/>"),
    "word/document.xml": strToU8(
      `<?xml version="1.0"?><w:document xmlns:w="w"><w:body>${corps}` +
        `</w:body></w:document>`,
    ),
  });
}

function pptx(
  diapositives: Record<number, string[]>,
  notes: Record<number, string> = {},
): Uint8Array {
  const fichiers: Record<string, Uint8Array> = {
    "[Content_Types].xml": strToU8("<Types/>"),
  };
  for (const [n, lignes] of Object.entries(diapositives)) {
    const paras = lignes.map((t) => `<a:p><a:r><a:t>${t}</a:t></a:r></a:p>`)
      .join("");
    fichiers[`ppt/slides/slide${n}.xml`] = strToU8(
      `<?xml version="1.0"?><p:sld xmlns:p="p" xmlns:a="a"><p:cSld>` +
        `<p:spTree><p:sp><p:txBody>${paras}</p:txBody></p:sp></p:spTree>` +
        `</p:cSld></p:sld>`,
    );
  }
  for (const [n, texte] of Object.entries(notes)) {
    fichiers[`ppt/notesSlides/notesSlide${n}.xml`] = strToU8(
      `<?xml version="1.0"?><p:notes xmlns:p="p" xmlns:a="a"><p:cSld>` +
        `<p:spTree><p:sp><p:txBody><a:p><a:r><a:t>${texte}</a:t></a:r>` +
        `</a:p></p:txBody></p:sp></p:spTree></p:cSld></p:notes>`,
    );
  }
  return zipSync(fichiers);
}

/// Un PDF minimal mais conforme : flux de contenu non compressé, table des
/// renvois exacte. pdf.js refuse tout ce qui ne l'est pas.
function pdf(lignes: string[]): Uint8Array {
  const echappe = (t: string) =>
    t.replace(/\\/g, "\\\\").replace(/\(/g, "\\(").replace(/\)/g, "\\)");
  const flux = "BT /F1 11 Tf 50 780 Td 14 TL\n" +
    lignes.map((l) => `(${echappe(l)}) Tj T*\n`).join("") + "ET";

  const objets = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] " +
    "/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
    `<< /Length ${flux.length} >>\nstream\n${flux}\nendstream`,
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
  ];

  let sortie = "%PDF-1.4\n";
  const positions: number[] = [];
  objets.forEach((o, i) => {
    positions.push(sortie.length);
    sortie += `${i + 1} 0 obj\n${o}\nendobj\n`;
  });
  const xref = sortie.length;
  sortie += `xref\n0 ${objets.length + 1}\n0000000000 65535 f \n`;
  for (const p of positions) {
    sortie += `${String(p).padStart(10, "0")} 00000 n \n`;
  }
  sortie += `trailer\n<< /Size ${objets.length + 1} /Root 1 0 R >>\n` +
    `startxref\n${xref}\n%%EOF\n`;

  const octets = new Uint8Array(sortie.length);
  for (let i = 0; i < sortie.length; i++) octets[i] = sortie.charCodeAt(i);
  return octets;
}

/// Assez de texte pour passer le seuil des 200 signes.
const LECON = [
  "TOPOGRAPHIE - LECTURE DE CARTE",
  "La carte au 1/50 000 couvre vingt kilometres sur vingt par feuille.",
  "Les courbes de niveau sont espacees de vingt metres d'equidistance.",
  "L'azimut se mesure depuis le nord geographique, dans le sens des " +
  "aiguilles d'une montre, de zero a trois cent soixante degres.",
  "Le point cote indique une altitude relevee au sol.",
  "Un talus se lit a l'ecartement des courbes : serrees, la pente est raide.",
];

// ------------------------------------------------------------------ Word

Deno.test("Word : les paragraphes deviennent des lignes", () => {
  const texte = texteDuDocx(docx(LECON));
  assertEquals(texte.split("\n")[0], "TOPOGRAPHIE - LECTURE DE CARTE");
  assertStringIncludes(texte, "vingt metres d'equidistance");
  assertEquals(texte.split("\n").length, LECON.length);
});

// Sans coupure sur `</w:p>`, tout le document sortirait sur une seule ligne
// et le modèle lirait un bloc indistinct.
Deno.test("Word : deux paragraphes ne se collent pas", () => {
  const texte = texteDuDocx(docx(["Premiere ligne.", "Seconde ligne."]));
  assertEquals(texte, "Premiere ligne.\nSeconde ligne.");
});

Deno.test("Word : les entites XML se decodent", () => {
  const texte = texteDuDocx(
    docx(["Le bleu &amp; le vert", "Une inegalite 3 &lt; 5", "&#233;quidistance"]),
  );
  assertStringIncludes(texte, "Le bleu & le vert");
  assertStringIncludes(texte, "3 < 5");
  assertStringIncludes(texte, "équidistance");
});

// « &amp;lt; » veut dire « &lt; » écrit en toutes lettres, pas « < ».
Deno.test("Word : une esperluette echappee ne se decode pas deux fois", () => {
  assertEquals(texteDuDocx(docx(["&amp;lt;"])), "&lt;");
});

Deno.test("Word : le texte d'un tableau est pris", () => {
  const tableau = "<w:tbl><w:tr>" +
    "<w:tc><w:p><w:r><w:t>Echelle</w:t></w:r></w:p></w:tc>" +
    "<w:tc><w:p><w:r><w:t>1/25 000</w:t></w:r></w:p></w:tc>" +
    "</w:tr></w:tbl>";
  const texte = texteDuDocx(docx(["Les echelles"], tableau));
  assertStringIncludes(texte, "Echelle");
  assertStringIncludes(texte, "1/25 000");
});

Deno.test("Word : une archive sans corps de document est refusee", () => {
  const vide = zipSync({ "docProps/app.xml": strToU8("<x/>") });
  const erreur = assertThrowsDocument(() => texteDuDocx(vide));
  assertStringIncludes(erreur.message, "corps de document");
});

Deno.test("Word : un fichier renomme en .docx est refuse en le disant", () => {
  const erreur = assertThrowsDocument(() =>
    texteDuDocx(strToU8("Ceci n'est pas une archive ZIP."))
  );
  assertStringIncludes(erreur.message, "renommé");
});

// --------------------------------------------------------------- PowerPoint

// Le piège du tri : « slide10 » se range avant « slide9 » en alphabétique,
// et le cours sortirait dans le désordre.
Deno.test("PowerPoint : les diapositives sortent dans l'ordre des nombres", () => {
  const texte = texteDuPptx(
    pptx({ 1: ["Premiere"], 2: ["Deuxieme"], 9: ["Neuvieme"], 10: ["Dixieme"], 11: ["Onzieme"] }),
  );
  const ordre = ["Premiere", "Deuxieme", "Neuvieme", "Dixieme", "Onzieme"]
    .map((mot) => texte.indexOf(mot));
  assertEquals(ordre, [...ordre].sort((a, b) => a - b));
  assert(ordre.every((i) => i >= 0), "chaque diapositive doit paraitre");
});

Deno.test("PowerPoint : chaque diapositive est annoncee par son numero", () => {
  const texte = texteDuPptx(pptx({ 1: ["Titre"], 7: ["Autre"] }));
  assertStringIncludes(texte, "— Diapositive 1 —");
  assertStringIncludes(texte, "— Diapositive 7 —");
});

Deno.test("PowerPoint : les notes du presentateur suivent leur diapositive", () => {
  const texte = texteDuPptx(
    pptx({ 1: ["LE TIR"] }, { 1: "Insister sur la verification de l'arme." }),
  );
  assertStringIncludes(
    texte,
    "Notes du présentateur : Insister sur la verification de l'arme.",
  );
});

// PowerPoint écrit le numéro de la diapositive dans ses propres notes : ce
// n'est pas du contenu, et le modèle n'en tirerait qu'une question absurde.
Deno.test("PowerPoint : des notes qui ne portent qu'un numero sont ecartees", () => {
  const texte = texteDuPptx(pptx({ 9: ["LE CHARGEUR"] }, { 9: "9" }));
  assert(
    !texte.includes("Notes du présentateur"),
    "des notes vides de sens ne doivent pas paraitre",
  );
});

Deno.test("PowerPoint : une presentation sans diapositive est refusee", () => {
  const erreur = assertThrowsDocument(() =>
    texteDuPptx(zipSync({ "ppt/presentation.xml": strToU8("<p/>") }))
  );
  assertStringIncludes(erreur.message, "aucune diapositive");
});

// -------------------------------------------------------------------- PDF

Deno.test("PDF : le texte d'un PDF produit par un traitement de texte se lit", async () => {
  const { texte } = await extraireTexte("lecon.pdf", pdf(LECON));
  assertStringIncludes(texte, "TOPOGRAPHIE");
  assertStringIncludes(texte, "equidistance");
});

// Une photocopie scannée est une image : aucun mot n'en sort, et il faut le
// dire plutôt qu'interroger le modèle sur du vide.
Deno.test("PDF : un document scanne est refuse avec la bonne explication", async () => {
  const erreur = await assertRejects(
    () => extraireTexte("scan.pdf", pdf(["1"])),
    DocumentIllisible,
  );
  assertStringIncludes(erreur.message, "photocopie scann");
});

// ------------------------------------------------------------ l'orchestration

Deno.test("les formats non pris en charge sont nommes", async () => {
  for (const [nom, attendu] of [
    ["cours.doc", "ancien format binaire"],
    ["cours.ppt", "ancien format binaire"],
    ["cours.jpg", "Format non pris en charge"],
    ["cours", "sans extension"],
  ] as const) {
    const erreur = await assertRejects(
      () => extraireTexte(nom, strToU8("x".repeat(500))),
      DocumentIllisible,
    );
    assertStringIncludes(erreur.message, attendu);
  }
});

Deno.test("un document trop long est coupe, et le dit", async () => {
  const pave = "Une phrase de la lecon qui se repete. ".repeat(3000);
  const resultat = await extraireTexte("pave.txt", strToU8(pave));
  assertEquals(resultat.texte.length, MAX_SIGNES);
  assertEquals(resultat.tronque, true);
  assert(resultat.signes > MAX_SIGNES);
});

Deno.test("un document de taille normale n'est pas coupe", async () => {
  const resultat = await extraireTexte("lecon.txt", strToU8(LECON.join("\n")));
  assertEquals(resultat.tronque, false);
  assertEquals(resultat.signes, resultat.texte.length);
});

Deno.test("l'extension se lit en minuscules", () => {
  assertEquals(extensionDe("COURS.DOCX"), "docx");
  assertEquals(extensionDe("notes.de.cours.pptx"), "pptx");
  assertEquals(extensionDe("sans_extension"), "");
});

// ------------------------------------------------------------------ outils

function assertThrowsDocument(appel: () => unknown): DocumentIllisible {
  try {
    appel();
  } catch (erreur) {
    assert(
      erreur instanceof DocumentIllisible,
      `attendu DocumentIllisible, recu ${erreur}`,
    );
    return erreur;
  }
  throw new Error("aucune erreur levee");
}
