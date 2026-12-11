// Les schémas imposés aux réponses du modèle tiennent-ils ?
//
//   deno test supabase/functions/_shared/schemas_test.ts
//
// Les sorties structurées n'acceptent pas tout le JSON Schema. Un mot-clé de
// trop — `minItems`, `maximum`, `minLength` — et l'API répond 400 : non pas
// à l'écriture, non pas au déploiement, mais le jour où un instructeur
// importe son premier document. Ces épreuves rattrapent cela ici.
//
// On vérifie aussi que les deux schémas disent la même chose que le code qui
// relit leurs réponses : un champ `correcte` absent du schéma rendrait
// `questionsRetenues` muet, et le QCM reviendrait vide sans explication.

import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  questionsRetenues,
  SCHEMA_QCM,
} from "../qcm-depuis-document/questions.ts";
import { SCHEMA_REPONSE } from "../assistant-ia/schema.ts";

/// Les mots-clés que les sorties structurées rejettent.
const INTERDITS = [
  "minimum",
  "maximum",
  "exclusiveMinimum",
  "exclusiveMaximum",
  "multipleOf",
  "minLength",
  "maxLength",
  "pattern",
  "minItems",
  "maxItems",
  "uniqueItems",
  "minProperties",
  "maxProperties",
];

type Noeud = Record<string, unknown>;

/// Parcourt un schéma et rend chaque nœud avec son chemin, pour que
/// l'échec nomme l'endroit fautif plutôt que « quelque part ».
function noeuds(schema: Noeud, chemin = "racine"): [string, Noeud][] {
  const trouves: [string, Noeud][] = [[chemin, schema]];
  const proprietes = schema.properties as Record<string, Noeud> | undefined;
  if (proprietes) {
    for (const [nom, sous] of Object.entries(proprietes)) {
      trouves.push(...noeuds(sous, `${chemin}.${nom}`));
    }
  }
  const items = schema.items as Noeud | undefined;
  if (items) trouves.push(...noeuds(items, `${chemin}[]`));
  return trouves;
}

for (const [nom, schema] of [
  ["le QCM proposé", SCHEMA_QCM],
  ["la réponse de l'assistant", SCHEMA_REPONSE],
] as const) {
  Deno.test(`${nom} : chaque objet ferme ses propriétés`, () => {
    for (const [chemin, noeud] of noeuds(schema as Noeud)) {
      if (noeud.type !== "object") continue;
      assertEquals(
        noeud.additionalProperties,
        false,
        `« ${chemin} » doit porter additionalProperties: false`,
      );
    }
  });

  // Une propriété déclarée mais non requise peut manquer de la réponse. Le
  // code qui la relit ne le prévoit nulle part : on exige tout.
  Deno.test(`${nom} : chaque objet exige toutes ses propriétés`, () => {
    for (const [chemin, noeud] of noeuds(schema as Noeud)) {
      if (noeud.type !== "object") continue;
      const declarees = Object.keys(
        (noeud.properties ?? {}) as Record<string, unknown>,
      ).sort();
      const requises = [...((noeud.required ?? []) as string[])].sort();
      assertEquals(requises, declarees, `« ${chemin} » : required incomplet`);
    }
  });

  Deno.test(`${nom} : aucun mot-clé que l'API refuse`, () => {
    for (const [chemin, noeud] of noeuds(schema as Noeud)) {
      for (const mot of INTERDITS) {
        assert(
          !(mot in noeud),
          `« ${chemin} » porte « ${mot} », que les sorties structurées rejettent`,
        );
      }
    }
  });

  Deno.test(`${nom} : tout nœud porte un type`, () => {
    for (const [chemin, noeud] of noeuds(schema as Noeud)) {
      assert(
        typeof noeud.type === "string",
        `« ${chemin} » n'annonce aucun type`,
      );
    }
  });
}

// Le lien entre les deux moitiés : ce que le schéma autorise doit être ce
// que le code sait relire. Une réponse conforme au schéma traverse
// `questionsRetenues` sans se perdre.
Deno.test("une réponse conforme au schéma du QCM se relit entièrement", () => {
  const conforme = {
    questions: [
      {
        enonce: "À combien de mètres se lit l'équidistance des courbes ?",
        propositions: [
          { texte: "10 mètres", correcte: false },
          { texte: "20 mètres", correcte: true },
        ],
      },
    ],
  };
  const retenues = questionsRetenues(conforme);
  assertEquals(retenues.length, 1);
  assertEquals(retenues[0].propositions.length, 2);
});

// Les noms des champs doivent se correspondre des deux côtés : un schéma qui
// dirait « question » là où le code lit « enonce » rendrait toujours zéro
// question, sans erreur nulle part.
Deno.test("les champs du schéma sont ceux que le code relit", () => {
  const racine = SCHEMA_QCM.properties.questions.items;
  assertEquals(Object.keys(racine.properties).sort(), [
    "enonce",
    "propositions",
  ]);
  assertEquals(
    Object.keys(racine.properties.propositions.items.properties).sort(),
    ["correcte", "texte"],
  );
});

Deno.test("le graphique de l'assistant n'admet que ses trois formes", () => {
  const type = SCHEMA_REPONSE.properties.graphique.properties.type;
  assertEquals(type.enum, ["barres", "camembert", "aucun"]);
});
