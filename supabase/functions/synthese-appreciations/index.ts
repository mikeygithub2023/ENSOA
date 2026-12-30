// Edge Function : synthese-appreciations
//
// L'administrateur ouvre un élève dans Administration › Appréciations et
// demande une synthèse des observations que les cadres ont portées sur lui,
// semaine après semaine (demande de l'école, 29/12/2026).
//
// La fonction lit elle-même les appréciations de l'élève — avec la clé de
// service, après avoir vérifié que l'appelant est administrateur — plutôt
// que de les recevoir de l'application : on ne fait pas résumer au modèle un
// texte que le navigateur aurait pu retoucher.
//
// ⚠ Les observations et le nom de l'élève sortent de l'école vers un
// prestataire tiers (Anthropic) à chaque synthèse demandée. C'est le même
// choix que pour l'assistant IA, et il ne vaut que pour l'administrateur.

import { createClient } from "npm:@supabase/supabase-js@2";
import { repondreEnJson, statutPour } from "../_shared/claude.ts";
import { servir } from "../_shared/cors.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;

const adminClient = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

const SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["synthese", "points_forts", "points_a_travailler", "evolution"],
  properties: {
    synthese: {
      type: "string",
      description: "La synthèse en un ou deux paragraphes, en français.",
    },
    points_forts: { type: "array", items: { type: "string" } },
    points_a_travailler: { type: "array", items: { type: "string" } },
    evolution: {
      type: "string",
      description:
        "Une phrase sur la tendance au fil des semaines : en progrès, stable, en recul, ou pas assez de recul pour le dire.",
    },
  },
};

servir(async (req) => {
  try {
    if (req.method !== "POST") {
      return jsonResponse({ error: "Méthode non autorisée" }, 405);
    }

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return jsonResponse({ error: "Non authentifié." }, 401);

    const callerClient = createClient(SUPABASE_URL, ANON_KEY, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user: appelant } } = await callerClient.auth.getUser();
    if (!appelant) return jsonResponse({ error: "Non authentifié." }, 401);

    const { data: profil } = await adminClient
      .schema("socle").from("profiles")
      .select("role")
      .eq("id", appelant.id)
      .maybeSingle();
    if (profil?.role !== "admin") {
      return jsonResponse(
        { error: "La synthèse des appréciations est réservée à l'administrateur." },
        403,
      );
    }

    const { apprenant_id: apprenantId } = await req.json().catch(() => ({}));
    if (typeof apprenantId !== "string" || !apprenantId) {
      return jsonResponse({ error: "Élève manquant." }, 400);
    }

    const scolarite = adminClient.schema("scolarite");
    const [{ data: eleve }, { data: appreciations }, { data: rubriques }] =
      await Promise.all([
        scolarite.from("apprenants")
          .select("nom, prenom, type")
          .eq("id", apprenantId)
          .maybeSingle(),
        scolarite.from("appreciations")
          .select("semaine, auteur_nom, observation, appreciation_etoiles(rubrique_id, etoiles)")
          .eq("apprenant_id", apprenantId)
          .order("semaine", { ascending: true }),
        scolarite.from("rubriques_appreciation").select("id, libelle"),
      ]);

    if (!eleve) return jsonResponse({ error: "Élève introuvable." }, 404);

    const libelles = new Map(
      (rubriques ?? []).map((r: any) => [r.id, r.libelle]),
    );
    const semaines = (appreciations ?? []).map((a: any) => ({
      semaine: a.semaine,
      cadre: a.auteur_nom,
      observation: (a.observation ?? "").trim() || null,
      etoiles: Object.fromEntries(
        (a.appreciation_etoiles ?? []).map((e: any) => [
          libelles.get(e.rubrique_id) ?? "Rubrique retirée",
          e.etoiles,
        ]),
      ),
    }));

    if (!semaines.some((s) => s.observation)) {
      return jsonResponse(
        { error: "Aucune observation n'a encore été portée sur cet élève." },
        400,
      );
    }

    const consigne =
      `Tu assistes le commandement d'une école militaire (ENSOA). ` +
      `On te donne les appréciations hebdomadaires portées par les cadres sur ` +
      `un élève ou un stagiaire : pour chaque semaine, le cadre, ses étoiles ` +
      `par rubrique (1 = insuffisant, 5 = excellent) et son observation écrite. ` +
      `Rédige une synthèse sobre et factuelle, en français, à l'usage du ` +
      `commandement. Appuie-toi UNIQUEMENT sur ces données : n'invente aucun ` +
      `fait, aucun jugement qui n'y figure pas. Si deux cadres se contredisent, ` +
      `dis-le plutôt que de trancher. Ces informations sont confidentielles.`;

    const question =
      `Élève : ${eleve.nom} ${eleve.prenom}\n\n` +
      `Appréciations, de la plus ancienne à la plus récente :\n` +
      JSON.stringify(semaines);

    try {
      const reponse = await repondreEnJson({
        consigne,
        question,
        schema: SCHEMA,
        effort: "medium",
        maxTokens: 8000,
      });
      return jsonResponse(reponse);
    } catch (erreur) {
      return jsonResponse(
        { error: erreur instanceof Error ? erreur.message : String(erreur) },
        statutPour(erreur),
      );
    }
  } catch (erreur) {
    return jsonResponse({ error: String(erreur) }, 500);
  }
});
