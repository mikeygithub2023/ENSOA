// Ce que le modèle rend, et ce qu'on accepte d'en garder.
//
// Un modèle de langage répond toujours quelque chose. Il peut rendre une
// question sans énoncé, deux propositions identiques, aucune bonne réponse,
// ou quarante propositions sur une seule question. Rien de tout cela n'est
// une panne : c'est le fonctionnement normal d'un modèle, et c'est ici que
// cela s'arrête.
//
// Le parti pris : **on écarte, on ne répare pas.** Une question rafistolée
// par le serveur — une bonne réponse cochée au hasard pour qu'elle passe —
// serait pire qu'absente, parce que l'instructeur la verrait dans la liste
// sans savoir qu'elle a été inventée là.
//
// Ce fichier ne dépend de rien : il s'éprouve seul.

/// Bornes des propositions par question. Deux, c'est un vrai ou faux ; six,
/// c'est déjà beaucoup à lire sur un téléphone.
export const MIN_PROPOSITIONS = 2;
export const MAX_PROPOSITIONS = 6;

export interface Proposition {
  texte: string;
  correcte: boolean;
}

export interface Question {
  enonce: string;
  propositions: Proposition[];
}

/// Les questions exploitables d'une réponse de modèle, dans l'ordre.
///
/// Tout ce qui n'est pas sûr tombe : une liste vide est une réponse
/// parfaitement valable, et l'appelant doit la traiter comme telle.
export function questionsRetenues(brut: unknown): Question[] {
  if (!brut || typeof brut !== "object") return [];
  const liste = (brut as { questions?: unknown }).questions;
  if (!Array.isArray(liste)) return [];

  const retenues: Question[] = [];
  for (const candidate of liste) {
    const question = questionRetenue(candidate);
    if (question) retenues.push(question);
  }
  return retenues;
}

function questionRetenue(candidate: unknown): Question | null {
  if (!candidate || typeof candidate !== "object") return null;
  const q = candidate as Record<string, unknown>;

  const enonce = typeof q.enonce === "string" ? q.enonce.trim() : "";
  if (!enonce) return null;
  if (!Array.isArray(q.propositions)) return null;

  const propositions: Proposition[] = [];
  const vues = new Set<string>();
  for (const brute of q.propositions) {
    if (!brute || typeof brute !== "object") continue;
    const p = brute as Record<string, unknown>;
    const texte = typeof p.texte === "string" ? p.texte.trim() : "";
    if (!texte) continue;

    // Deux propositions identiques font une question insoluble : l'élève
    // coche l'une, elle est comptée fausse, et l'autre était la même.
    const cle = texte.toLowerCase();
    if (vues.has(cle)) continue;
    vues.add(cle);

    // Tout ce qui n'est pas explicitement vrai est faux : un « correcte »
    // absent, nul, ou rendu en chaîne ne doit pas valoir une bonne réponse.
    propositions.push({ texte, correcte: p.correcte === true });
    if (propositions.length === MAX_PROPOSITIONS) break;
  }

  if (propositions.length < MIN_PROPOSITIONS) return null;

  // Sans bonne réponse, la question ne peut pas être notée ; toutes bonnes,
  // elle ne demande rien — et avec le barème (+1 juste, −1 faux) elle
  // donnerait le maximum à qui coche tout sans lire.
  const justes = propositions.filter((p) => p.correcte).length;
  if (justes === 0 || justes === propositions.length) return null;

  return { enonce, propositions };
}

/// La forme imposée à la réponse du modèle.
///
/// Ce n'est pas la même chose que la consigne : la consigne demande, le
/// schéma contraint. Le modèle ne peut structurellement pas rendre autre
/// chose — plus de « voici le QCM que je vous propose : { ... } », plus de
/// champ oublié. Ce qu'il ne garantit pas, c'est qu'une question ait du
/// sens ; `questionsRetenues` s'en charge après.
export const SCHEMA_QCM = {
  type: "object",
  additionalProperties: false,
  required: ["questions"],
  properties: {
    questions: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["enonce", "propositions"],
        properties: {
          enonce: { type: "string" },
          propositions: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              required: ["texte", "correcte"],
              properties: {
                texte: { type: "string" },
                correcte: { type: "boolean" },
              },
            },
          },
        },
      },
    },
  },
};
