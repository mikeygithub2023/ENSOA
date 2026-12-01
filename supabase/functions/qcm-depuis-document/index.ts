// Edge Function : qcm-depuis-document
//
// L'instructeur importe son support de cours — Word, PowerPoint ou PDF — et
// reçoit une proposition de QCM qu'il corrige avant de l'enregistrer.
//
// Quatre partis pris tiennent le reste :
//
//   1. **La fonction ne touche à rien.** Elle ne crée aucune question, ne
//      modifie aucun devoir : elle rend du JSON. C'est l'application qui
//      remplit le formulaire, et c'est l'instructeur qui enregistre. Un
//      modèle de langage se trompe ; il ne doit jamais écrire seul dans le
//      cahier de notes d'une école.
//
//   2. **La clé du modèle ne quitte pas le serveur**, comme pour
//      `assistant-ia`. Embarquée dans l'application, elle serait lisible par
//      quiconque décompresse l'APK, et facturable à l'école par n'importe
//      qui. Voir `_shared/claude.ts`.
//
//   3. **Le document sort de l'école.** Son texte part chez Anthropic, un
//      prestataire tiers. C'est du support pédagogique, pas un dossier
//      nominatif — mais quiconque reprend ce code doit le savoir avant d'y
//      faire passer autre chose qu'un cours.
//
//   4. **Ce que le modèle rend est vérifié avant d'être rendu.** Le schéma
//      imposé à la réponse garantit la forme ; il ne garantit pas le sens.
//      Une question sans énoncé, sans bonne réponse, ou avec une seule
//      proposition respecte le schéma à la lettre — et est écartée ici.
//      L'application ne doit jamais avoir à se défendre d'un QCM de travers.
//
// Réservée à qui tient les cours : administrateur, chef de division,
// commandant de promotion, commandant de brigade. Les mêmes que
// `Permission.gererCours` côté application.

import { createClient } from "npm:@supabase/supabase-js@2";
import {
  MODELE,
  repondreEnJson,
  statutPour,
} from "../_shared/claude.ts";
import { servir } from "../_shared/cors.ts";
import { DocumentIllisible, extraireTexte } from "./extraction.ts";
import {
  MAX_PROPOSITIONS,
  MIN_PROPOSITIONS,
  type Question,
  propositionsMelangees,
  questionsRetenues,
  SCHEMA_QCM,
} from "./questions.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;

const adminClient = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

/// Les rôles qui tiennent les cours — l'équivalent serveur de
/// `Permission.gererCours`.
const ROLES_INSTRUCTION = [
  "admin",
  "chef_division",
  "commandant_promotion",
  "commandant_brigade",
];

/// Dix mégaoctets : un support de cours illustré y tient, un classeur
/// numérisé non. Au-delà, c'est l'envoi qui échouerait, et plus tard.
const MAX_OCTETS = 10 * 1024 * 1024;

/// Bornes du nombre de questions demandées. Une seule question ne vaut pas
/// un QCM ; au-delà de trente, le modèle se répète et on paie pour cela.
const MIN_QUESTIONS = 3;
const MAX_QUESTIONS = 30;

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/// Base64 vers octets. `atob` rend une chaîne dont chaque signe est un octet.
function depuisBase64(contenu: string): Uint8Array {
  const binaire = atob(contenu);
  const octets = new Uint8Array(binaire.length);
  for (let i = 0; i < binaire.length; i++) octets[i] = binaire.charCodeAt(i);
  return octets;
}

function consigneSysteme(nombre: number, consigne: string): string {
  return `Tu prépares un questionnaire à choix multiples pour l'École ` +
    `Nationale des Sous-Officiers d'Active de Côte d'Ivoire. Tu écris en ` +
    `français militaire, clair et sobre.\n\n` +
    `Règles :\n` +
    `- Tire EXCLUSIVEMENT tes questions du document fourni. N'ajoute aucune ` +
    `connaissance extérieure, n'invente aucun chiffre, aucun nom, aucune ` +
    `procédure qui n'y figure pas.\n` +
    `- Propose ${nombre} question(s), ou moins si le document ne porte pas ` +
    `assez de matière. Mieux vaut six bonnes questions que douze creuses.\n` +
    `- Chaque question compte de ${MIN_PROPOSITIONS} à ${MAX_PROPOSITIONS} ` +
    `propositions, dont au moins une juste et au moins une fausse.\n` +
    `- Les propositions fausses doivent être plausibles : une erreur que ` +
    `l'élève pourrait réellement commettre, pas une absurdité.\n` +
    `- N'écris pas « Lequel de ces énoncés… selon le document » : l'élève ` +
    `n'a pas le document sous les yeux pendant l'épreuve.\n` +
    `- Ne numérote pas les questions ni les propositions : l'application ` +
    `s'en charge.\n` +
    (consigne ? `\nConsigne de l'instructeur : ${consigne}\n` : "") +
    `\nRéponds en JSON strict, exactement sous cette forme :\n` +
    `{"questions":[{"enonce":"...","propositions":[` +
    `{"texte":"...","correcte":true},{"texte":"...","correcte":false}]}]}`;
}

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

    const { data: profil, error: erreurProfil } = await adminClient
      .schema("socle").from("profiles")
      .select("role")
      .eq("id", appelant.id)
      .maybeSingle();

    // Une lecture de profil en panne et un refus de droits sont deux choses
    // différentes : l'une se répare, l'autre s'accepte.
    if (erreurProfil) {
      return jsonResponse(
        {
          error: "Votre profil n'a pas pu être lu sur le serveur : " +
            erreurProfil.message,
        },
        500,
      );
    }
    if (!profil || !ROLES_INSTRUCTION.includes(profil.role ?? "")) {
      return jsonResponse(
        {
          error: "Réservé à qui tient les cours : administrateur, chef de " +
            "division, commandant de promotion ou de brigade.",
        },
        403,
      );
    }

    const corps = await req.json().catch(() => null);
    const nom = typeof corps?.nom === "string" ? corps.nom : "";
    const contenu = typeof corps?.contenu === "string" ? corps.contenu : "";
    if (!nom || !contenu) {
      return jsonResponse({ error: "Document manquant." }, 400);
    }

    const nombre = Math.min(
      MAX_QUESTIONS,
      Math.max(MIN_QUESTIONS, Number(corps?.nombre) || 10),
    );
    const consigne = typeof corps?.consigne === "string"
      ? corps.consigne.trim().slice(0, 500)
      : "";

    let octets: Uint8Array;
    try {
      octets = depuisBase64(contenu);
    } catch (_) {
      return jsonResponse({ error: "Document illisible à la réception." }, 400);
    }
    if (octets.length > MAX_OCTETS) {
      return jsonResponse({
        error: `Ce document pèse ${Math.round(octets.length / 1048576)} Mo ; ` +
          `la limite est de ${MAX_OCTETS / 1048576} Mo.`,
      }, 413);
    }

    let extrait;
    try {
      extrait = await extraireTexte(nom, octets);
    } catch (erreur) {
      if (erreur instanceof DocumentIllisible) {
        return jsonResponse({ error: erreur.message }, 422);
      }
      throw erreur;
    }

    let brut: Record<string, unknown>;
    try {
      brut = await repondreEnJson({
        consigne: consigneSysteme(nombre, consigne),
        question: `Document « ${nom} » :

${extrait.texte}`,
        schema: SCHEMA_QCM,
        // Tirer des questions d'un document est un travail de lecture, pas
        // de raisonnement : l'effort moyen y suffit, et le plus haut ne
        // ferait que coûter.
        effort: "medium",
      });
    } catch (erreur) {
      return jsonResponse(
        { error: erreur instanceof Error ? erreur.message : String(erreur) },
        statutPour(erreur),
      );
    }

    // Le schéma garantit la forme, jamais le sens : une question sans bonne
    // réponse le respecte parfaitement. C'est ici qu'on la refuse.
    //
    // Et on mélange : le modèle écrit toujours la bonne réponse en premier.
    const questions: Question[] = propositionsMelangees(
      questionsRetenues(brut),
    );

    if (questions.length === 0) {
      return jsonResponse({
        error: "Aucune question exploitable n'a pu être tirée de ce " +
          "document. Essayez un support plus détaillé, ou rédigez le QCM " +
          "à la main.",
      }, 422);
    }

    return jsonResponse({
      questions,
      // De quoi dire à l'instructeur ce qui a réellement été lu : un
      // document coupé donne un QCM qui ignore sa fin, et il doit le savoir.
      signes: extrait.signes,
      tronque: extrait.tronque,
      demandees: nombre,
    });
  } catch (erreur) {
    return jsonResponse({ error: String(erreur) }, 500);
  }
});
