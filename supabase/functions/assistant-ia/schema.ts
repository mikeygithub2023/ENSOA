// La forme de la réponse de l'assistant.
//
// Dans un fichier à part parce qu'`index.ts` démarre un serveur dès qu'on
// l'importe : un schéma qu'on ne peut pas charger est un schéma qu'on ne
// peut pas éprouver, et celui-ci doit respecter les limites des sorties
// structurées — `additionalProperties: false` partout, pas de contrainte
// numérique ni de longueur.

/// La forme imposée à la réponse — contrainte par le modèle lui-même, et
/// non plus seulement demandée en prose. L'application lit ces champs sans
/// filet : un « voici ma réponse : { ... } » autour du JSON lui faisait
/// afficher une erreur.
export const SCHEMA_REPONSE = {
  type: "object",
  additionalProperties: false,
  required: ["reponse", "graphique", "points_cles"],
  properties: {
    reponse: { type: "string" },
    graphique: {
      type: "object",
      additionalProperties: false,
      required: ["type", "titre", "series"],
      properties: {
        type: { type: "string", enum: ["barres", "camembert", "aucun"] },
        titre: { type: "string" },
        series: {
          type: "array",
          items: {
            type: "object",
            additionalProperties: false,
            required: ["label", "valeur"],
            properties: {
              label: { type: "string" },
              valeur: { type: "number" },
            },
          },
        },
      },
    },
    points_cles: { type: "array", items: { type: "string" } },
  },
};
