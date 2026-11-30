// Épreuves du tri des questions rendues par le modèle.
//
//   deno test supabase/functions/qcm-depuis-document/questions_test.ts
//
// Chaque cas ici est une réponse qu'un modèle de langage rend réellement un
// jour ou l'autre. Ce n'est pas de la paranoïa : c'est le comportement
// ordinaire d'un modèle, et l'école ne doit jamais voir passer une question
// qui ne se note pas.

import { assertEquals } from "jsr:@std/assert@1";
import { MAX_PROPOSITIONS, questionsRetenues } from "./questions.ts";

/// Une question bien formée — le témoin.
const BONNE = {
  enonce: "À combien de mètres se lit l'équidistance des courbes ?",
  propositions: [
    { texte: "10 mètres", correcte: false },
    { texte: "20 mètres", correcte: true },
    { texte: "50 mètres", correcte: false },
  ],
};

Deno.test("une question bien formée passe intacte", () => {
  const retenues = questionsRetenues({ questions: [BONNE] });
  assertEquals(retenues.length, 1);
  assertEquals(retenues[0].enonce, BONNE.enonce);
  assertEquals(retenues[0].propositions.length, 3);
  assertEquals(retenues[0].propositions[1].correcte, true);
});

Deno.test("les énoncés et propositions sont débarrassés de leurs blancs", () => {
  const [q] = questionsRetenues({
    questions: [{
      enonce: "  L'azimut se mesure depuis quel nord ?  ",
      propositions: [
        { texte: "  Le nord magnétique ", correcte: false },
        { texte: "Le nord géographique", correcte: true },
      ],
    }],
  });
  assertEquals(q.enonce, "L'azimut se mesure depuis quel nord ?");
  assertEquals(q.propositions[0].texte, "Le nord magnétique");
});

// ------------------------------------------------- ce qui doit être écarté

Deno.test("une question sans bonne réponse est écartée", () => {
  assertEquals(
    questionsRetenues({
      questions: [{
        enonce: "Quelle est la bonne réponse ?",
        propositions: [
          { texte: "A", correcte: false },
          { texte: "B", correcte: false },
        ],
      }],
    }).length,
    0,
  );
});

// Avec le barème (+1 juste, −1 faux), une question dont tout est juste
// donne le maximum à qui coche tout sans lire.
Deno.test("une question dont tout est juste est écartée", () => {
  assertEquals(
    questionsRetenues({
      questions: [{
        enonce: "Cochez tout.",
        propositions: [
          { texte: "A", correcte: true },
          { texte: "B", correcte: true },
        ],
      }],
    }).length,
    0,
  );
});

Deno.test("une question à une seule proposition est écartée", () => {
  assertEquals(
    questionsRetenues({
      questions: [{
        enonce: "Vrai ?",
        propositions: [{ texte: "Oui", correcte: true }],
      }],
    }).length,
    0,
  );
});

Deno.test("un énoncé vide écarte la question", () => {
  assertEquals(
    questionsRetenues({ questions: [{ ...BONNE, enonce: "   " }] }).length,
    0,
  );
});

// Une proposition en double rend la question insoluble : l'élève coche
// l'une, elle est comptée fausse, et l'autre était la même.
Deno.test("les propositions en double sont fondues en une", () => {
  const [q] = questionsRetenues({
    questions: [{
      enonce: "Quelle couleur pour l'eau ?",
      propositions: [
        { texte: "Le bleu", correcte: true },
        { texte: "le bleu", correcte: false },
        { texte: "Le vert", correcte: false },
      ],
    }],
  });
  assertEquals(q.propositions.length, 2);
  assertEquals(q.propositions[0].correcte, true);
});

Deno.test("les propositions en trop sont coupées", () => {
  const [q] = questionsRetenues({
    questions: [{
      enonce: "Beaucoup trop de choix",
      propositions: [
        { texte: "Juste", correcte: true },
        ...Array.from({ length: 11 }, (_, i) => ({
          texte: `Faux ${i}`,
          correcte: false,
        })),
      ],
    }],
  });
  assertEquals(q.propositions.length, MAX_PROPOSITIONS);
});

// Un « correcte » rendu en chaîne — « "true" » — ne doit pas valoir une
// bonne réponse : si rien n'est explicitement vrai, la question tombe.
Deno.test("un drapeau de bonne réponse qui n'est pas un booléen ne compte pas", () => {
  assertEquals(
    questionsRetenues({
      questions: [{
        enonce: "Le drapeau est une chaîne",
        propositions: [
          { texte: "A", correcte: "true" },
          { texte: "B", correcte: 1 },
        ],
      }],
    }).length,
    0,
  );
});

Deno.test("les propositions sans texte sont ignorées", () => {
  assertEquals(
    questionsRetenues({
      questions: [{
        enonce: "Deux propositions, dont une vide",
        propositions: [
          { texte: "Juste", correcte: true },
          { texte: "   ", correcte: false },
        ],
      }],
    }).length,
    0,
    "il ne reste qu'une proposition : la question ne tient plus",
  );
});

// ------------------------------------------- ce que le modèle rend parfois

Deno.test("les bonnes questions survivent aux mauvaises", () => {
  const retenues = questionsRetenues({
    questions: [
      { enonce: "", propositions: [] },
      BONNE,
      null,
      "une chaîne au lieu d'une question",
      { enonce: "Sans propositions", propositions: "trois" },
      {
        enonce: "Une seconde bonne question",
        propositions: [
          { texte: "Vrai", correcte: true },
          { texte: "Faux", correcte: false },
        ],
      },
    ],
  });
  assertEquals(retenues.length, 2);
  assertEquals(retenues[0].enonce, BONNE.enonce);
  assertEquals(retenues[1].enonce, "Une seconde bonne question");
});

Deno.test("une réponse qui n'a pas la forme attendue rend une liste vide", () => {
  for (
    const brut of [
      null,
      undefined,
      "du texte",
      42,
      {},
      { questions: null },
      { questions: "une question" },
      { reponses: [BONNE] },
      [BONNE],
    ]
  ) {
    assertEquals(
      questionsRetenues(brut).length,
      0,
      `« ${JSON.stringify(brut)} » doit rendre une liste vide`,
    );
  }
});
