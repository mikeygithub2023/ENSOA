// Tirer le texte d'un document — Word, PowerPoint, PDF.
//
// Ce fichier ne sait rien de l'école ni du modèle de langage : il reçoit des
// octets et un nom de fichier, il rend du texte. C'est voulu — c'est la
// partie qui se trompe, et elle doit pouvoir s'éprouver seule, sans clé
// d'API ni base de données.
//
// Ce qu'il faut savoir avant d'y toucher :
//
//  - **.docx et .pptx sont des archives ZIP** contenant du XML. On ne les
//    « lit » pas : on les décompresse et on recolle le texte. Un titre, un
//    tableau, une puce — tout finit en lignes.
//  - **.doc et .ppt ne sont pas cela.** Ce sont les anciens formats binaires
//    d'Office, et aucune bibliothèque raisonnable ne les ouvre côté serveur.
//    On les refuse en le disant, plutôt que de rendre du charabia dont le
//    modèle tirerait un QCM absurde.
//  - **Le PDF** passe par `unpdf`, qui embarque pdf.js. Un PDF scanné — une
//    photocopie — ne contient aucun texte : l'extraction rend le vide, et il
//    faut le dire à l'instructeur plutôt que d'interroger le modèle sur
//    rien.

import { unzipSync } from "npm:fflate@0.8.2";

/// Au-delà, on n'envoie plus au modèle : la fenêtre de contexte coûte, et un
/// support de cours qui dépasse cent mille signes est un classeur entier,
/// pas une leçon. Le texte est coupé et l'appelant en est averti.
export const MAX_SIGNES = 40000;

export class DocumentIllisible extends Error {}

export interface TexteExtrait {
  texte: string;
  /** Vrai si le document dépassait [MAX_SIGNES] et a été coupé. */
  tronque: boolean;
  /** Nombre de signes avant la coupe — ce que le document contenait. */
  signes: number;
}

/** L'extension, en minuscules, sans le point. */
export function extensionDe(nom: string): string {
  const point = nom.lastIndexOf(".");
  return point < 0 ? "" : nom.slice(point + 1).toLowerCase();
}

/// Les entités XML que Word et PowerPoint écrivent couramment.
function decoderEntites(texte: string): string {
  return texte
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&#x([0-9a-fA-F]+);/g, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    // L'esperluette en dernier : sans quoi « &amp;lt; » deviendrait « < ».
    .replace(/&amp;/g, "&");
}

/// Des lignes propres : pas de blancs en bout, pas de trous de trois lignes.
function nettoyer(texte: string): string {
  return texte
    .split("\n")
    .map((ligne) => ligne.replace(/[ \t ]+/g, " ").trim())
    .join("\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

/// Le texte d'un XML Office : les balises tombent, la ponctuation reste.
function texteDuXml(xml: string, coupures: RegExp): string {
  return decoderEntites(
    xml
      // Une coupure de paragraphe ou de diapositive devient un saut de ligne
      // AVANT que les balises ne tombent, sinon tout le document se
      // retrouverait sur une seule ligne.
      .replace(coupures, "\n")
      .replace(/<[^>]*>/g, ""),
  );
}

function fichiersDeLArchive(octets: Uint8Array): Record<string, Uint8Array> {
  try {
    return unzipSync(octets);
  } catch (_) {
    throw new DocumentIllisible(
      "Ce fichier n'est pas une archive Office lisible. S'il a été " +
        "renommé en .docx ou .pptx sans être converti, rouvrez-le dans Word " +
        "ou PowerPoint et enregistrez-le au bon format.",
    );
  }
}

const decodeur = new TextDecoder("utf-8");

export function texteDuDocx(octets: Uint8Array): string {
  const fichiers = fichiersDeLArchive(octets);
  const document = fichiers["word/document.xml"];
  if (!document) {
    throw new DocumentIllisible(
      "Ce .docx ne contient pas de corps de document (word/document.xml).",
    );
  }
  // `<w:p>` ferme un paragraphe, `<w:br/>` un saut de ligne, `<w:tab/>` une
  // tabulation — le reste des balises est de la mise en forme.
  return nettoyer(
    texteDuXml(
      decodeur.decode(document),
      /<\/w:p>|<w:br\s*\/?>|<w:tab\s*\/?>/g,
    ),
  );
}

export function texteDuPptx(octets: Uint8Array): string {
  const fichiers = fichiersDeLArchive(octets);

  // « slide10.xml » doit venir après « slide9.xml » : un tri alphabétique
  // mettrait le dixième en deuxième, et le cours sortirait dans le désordre.
  const numero = (chemin: string) => Number(chemin.match(/(\d+)\.xml$/)?.[1] ?? 0);
  const diapositives = Object.keys(fichiers)
    .filter((c) => /^ppt\/slides\/slide\d+\.xml$/.test(c))
    .sort((a, b) => numero(a) - numero(b));

  if (diapositives.length === 0) {
    throw new DocumentIllisible("Ce .pptx ne contient aucune diapositive.");
  }

  const morceaux: string[] = [];
  for (const chemin of diapositives) {
    const n = numero(chemin);
    // `<a:t>` porte le texte ; `</a:p>` ferme un paragraphe.
    const corps = texteDuXml(decodeur.decode(fichiers[chemin]), /<\/a:p>/g);

    // Les notes du présentateur portent souvent le fond de la leçon, là où
    // la diapositive n'en porte que le titre. On les prend, en le disant,
    // pour que le modèle ne les confonde pas avec ce qui est projeté.
    const notes = fichiers[`ppt/notesSlides/notesSlide${n}.xml`];
    const texteNotes = notes
      ? nettoyer(texteDuXml(decodeur.decode(notes), /<\/a:p>/g))
      : "";

    // Le numéro de la diapositive apparaît dans ses propres notes : il ne
    // vaut pas qu'on les garde pour lui seul.
    const notesUtiles = texteNotes.replace(/^\s*\d+\s*$/, "").trim();

    morceaux.push(
      `— Diapositive ${n} —\n${nettoyer(corps)}` +
        (notesUtiles ? `\nNotes du présentateur : ${notesUtiles}` : ""),
    );
  }
  return nettoyer(morceaux.join("\n\n"));
}

export async function texteDuPdf(octets: Uint8Array): Promise<string> {
  const { extractText, getDocumentProxy } = await import("npm:unpdf@0.12.1");
  try {
    const document = await getDocumentProxy(octets);
    const { text } = await extractText(document, { mergePages: true });
    // `mergePages` promet une chaîne ; on se garde quand même du tableau,
    // au cas où une version d'unpdf changerait d'avis.
    const brut = text as unknown;
    return nettoyer(Array.isArray(brut) ? brut.join("\n") : String(brut));
  } catch (erreur) {
    throw new DocumentIllisible(
      "Ce PDF n'a pas pu être lu : " + String(erreur),
    );
  }
}

/// Le texte d'un document, quel que soit son format — ou un refus qui dit
/// pourquoi.
export async function extraireTexte(
  nom: string,
  octets: Uint8Array,
): Promise<TexteExtrait> {
  const extension = extensionDe(nom);
  let texte: string;

  switch (extension) {
    case "docx":
      texte = texteDuDocx(octets);
      break;
    case "pptx":
      texte = texteDuPptx(octets);
      break;
    case "pdf":
      texte = await texteDuPdf(octets);
      break;
    case "txt":
    case "md":
      texte = nettoyer(decodeur.decode(octets));
      break;
    case "doc":
    case "ppt":
    case "xls":
      throw new DocumentIllisible(
        `Le format .${extension} est l'ancien format binaire d'Office, que ` +
          "le serveur ne sait pas ouvrir. Ouvrez le fichier dans Word ou " +
          "PowerPoint et enregistrez-le en .docx ou .pptx, ou exportez-le " +
          "en PDF.",
      );
    default:
      throw new DocumentIllisible(
        `Format non pris en charge : « .${extension || "sans extension"} ». ` +
          "Importez un .docx, un .pptx ou un .pdf.",
      );
  }

  if (texte.trim().length < 200) {
    throw new DocumentIllisible(
      "Ce document ne contient presque aucun texte" +
        (extension === "pdf"
          ? " : s'il s'agit d'une photocopie scannée, ses pages sont des " +
            "images et aucun mot n'en est lisible. Il faut un PDF produit " +
            "depuis Word ou PowerPoint."
          : ".") +
        " Rien ne peut en être tiré.",
    );
  }

  const signes = texte.length;
  return {
    texte: signes > MAX_SIGNES ? texte.slice(0, MAX_SIGNES) : texte,
    tronque: signes > MAX_SIGNES,
    signes,
  };
}
