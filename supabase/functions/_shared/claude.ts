// L'appel au modèle de langage, en un seul endroit.
//
// L'école a d'abord tourné sur DeepSeek ; elle est passée à Claude. Ce
// fichier existe pour que le prochain changement de modèle ne se cherche pas
// dans deux fonctions serveur : le nom du modèle, l'effort, le repli en cas
// de refus et le message dit à l'utilisateur quand la clé manque sont ici, et
// nulle part ailleurs.
//
// Trois choses qu'il faut savoir avant d'y toucher :
//
//  - **La clé ne quitte jamais le serveur.** Elle est lue dans les secrets
//    Supabase (`ANTHROPIC_API_KEY`). Embarquée dans l'application, elle
//    serait lisible par quiconque décompresse l'APK, et facturable à l'école
//    par n'importe qui.
//  - **La réponse est contrainte par un schéma** (`output_config.format`),
//    pas seulement demandée en prose. Le modèle ne peut structurellement pas
//    rendre autre chose que la forme attendue — ce qui ne dispense pas
//    l'appelant de vérifier le **sens** de ce qu'il reçoit.
//  - **On passe par le flux** (`stream`) même si l'appelant attend une
//    réponse entière : un support de cours long, du raisonnement et une
//    réponse fournie dépassent vite le délai d'une requête HTTP ordinaire.

import Anthropic from "npm:@anthropic-ai/sdk@1.14.0";

/// Le modèle. Un seul endroit à changer.
export const MODELE = "claude-opus-5-5";

/// Les refus de politique de sécurité arrivent en 200 avec
/// `stop_reason: "refusal"`. Sans repli, la requête s'arrête là ; avec, le
/// serveur rejoue la même demande sur un autre modèle dans le même appel.
const BETA_REPLI = "server-side-fallback-2026-07-01";

/// Ce que l'appelant obtient quand la clé n'est pas posée côté serveur.
export class ClaudeNonConfigure extends Error {}

/// Ce que l'appelant obtient quand le modèle décline la demande.
export class ClaudeRefuse extends Error {}

/// Ce que l'appelant obtient quand la réponse n'est pas exploitable.
export class ClaudeIllisible extends Error {}

function clef(): string {
  const valeur = Deno.env.get("ANTHROPIC_API_KEY");
  if (!valeur) {
    throw new ClaudeNonConfigure(
      "L'assistance par l'intelligence artificielle n'est pas configurée : " +
        "la clé Claude manque côté serveur.",
    );
  }
  return valeur;
}

export interface DemandeJson {
  /// Ce que le modèle doit être et faire — le cadre, pas la question.
  consigne: string;
  /// La demande elle-même.
  question: string;
  /// Le schéma JSON auquel la réponse est contrainte.
  schema: Record<string, unknown>;
  /// `medium` suffit pour transcrire un document en questions ; `high` vaut
  /// mieux pour raisonner sur des chiffres. Le défaut du modèle est `medium`.
  effort?: "low" | "medium" | "high" | "xhigh" | "max";
  /// Assez large pour trente questions ou une analyse fournie, raisonnement
  /// compris — celui-ci compte dans le plafond.
  maxTokens?: number;
}

/// Pose une question au modèle et rend l'objet JSON qu'il a produit.
///
/// Rend l'objet déjà analysé : la contrainte de schéma garantit la **forme**,
/// jamais le **sens**. C'est à l'appelant de vérifier qu'une question a bien
/// une bonne réponse, qu'un chiffre est plausible, qu'un nom existe.
export async function repondreEnJson(
  demande: DemandeJson,
): Promise<Record<string, unknown>> {
  const client = new Anthropic({ apiKey: clef() });

  const flux = client.beta.messages.stream({
    model: MODELE,
    max_tokens: demande.maxTokens ?? 16000,
    betas: [BETA_REPLI],
    // Le repli « default » laisse le serveur choisir selon le motif du
    // refus : rien à tenir à jour de notre côté.
    fallbacks: "default",
    system: demande.consigne,
    output_config: {
      effort: demande.effort ?? "medium",
      format: { type: "json_schema", schema: demande.schema },
    },
    messages: [{ role: "user", content: demande.question }],
  });

  const reponse = await flux.finalMessage();

  // Un refus arrive en 200 : il faut le lire avant le contenu, sans quoi on
  // analyse une réponse qui n'existe pas.
  if (reponse.stop_reason === "refusal") {
    throw new ClaudeRefuse(
      "Le modèle a décliné cette demande. Reformulez-la, ou rédigez " +
        "vous-même ce que vous attendiez de lui.",
    );
  }
  // Un plafond atteint rend un JSON coupé : mieux vaut le dire que rendre
  // la moitié d'un QCM en la présentant comme entière.
  if (reponse.stop_reason === "max_tokens") {
    throw new ClaudeIllisible(
      "La réponse du modèle a été coupée avant la fin. Demandez-en moins, " +
        "ou importez un document plus court.",
    );
  }

  const texte = reponse.content
    .filter((bloc): bloc is Anthropic.TextBlock => bloc.type === "text")
    .map((bloc) => bloc.text)
    .join("");

  if (!texte.trim()) {
    throw new ClaudeIllisible("Le modèle n'a rien renvoyé.");
  }

  try {
    const analyse = JSON.parse(texte);
    if (!analyse || typeof analyse !== "object" || Array.isArray(analyse)) {
      throw new Error("ce n'est pas un objet");
    }
    return analyse as Record<string, unknown>;
  } catch (_) {
    throw new ClaudeIllisible(
      "Le modèle a renvoyé une réponse que le serveur n'a pas su lire.",
    );
  }
}

/// Le code HTTP qui convient à une panne du modèle.
///
/// On les sépare parce qu'ils ne se réparent pas pareil : une clé absente
/// est une affaire d'administrateur, un refus une affaire de formulation,
/// une réponse illisible une panne passagère.
export function statutPour(erreur: unknown): number {
  if (erreur instanceof ClaudeNonConfigure) return 503;
  if (erreur instanceof ClaudeRefuse) return 422;
  if (erreur instanceof ClaudeIllisible) return 502;
  return 500;
}
