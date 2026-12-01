-- Qui sont les « comptes élèves sans fiche » ?
--
-- À coller dans le SQL Editor de Supabase. **Cette requête ne modifie rien.**
--
-- POURQUOI ELLE EXISTE. Le 2026-12-01, l'écran Administration › Espaces
-- élèves signalait 10 comptes élèves sans fiche d'apprenant et proposait de
-- les fermer. Les noms étaient ceux de CADRES : Adjudant ABBAS, CNE BENIE,
-- Capitaine TIA, LTN TRAORE… Le bouton échouait alors — il appelait une
-- fonction serveur renommée —, ce qui a protégé ces comptes par accident.
-- Le bouton est corrigé. **Il fermera donc pour de bon ce qu'on lui donne.**
--
-- ⚠ CE QUE LA PREMIÈRE VERSION DE CETTE REQUÊTE A RATÉ. Elle cherchait
-- `role = 'eleve_stagiaire'` et rendait ZÉRO ligne, alors que l'écran en
-- affichait dix. L'écart est la découverte :
--
--   `socle.app_role` compte SEPT valeurs ; l'application n'en connaît que
--   six. `instructeur` manque à sa table de correspondance, et
--   `appRoleFromString` fait retomber tout rôle non reconnu sur
--   `eleveStagiaire`. Or `instructeur` est la valeur PAR DÉFAUT de
--   `socle.profiles`, posée par le déclencheur `handle_new_user` à chaque
--   création de compte.
--
-- Conséquence : tout compte resté sur `instructeur` est affiché comme
-- « Élève / Stagiaire », n'a aucune fiche d'apprenant, et paraît donc être
-- un compte élève orphelin. Son titulaire porte en outre, DANS
-- L'APPLICATION, les seules permissions d'un élève — il ne peut pas faire
-- son travail.
--
-- La requête liste donc les comptes dont le rôle n'est PAS reconnu par
-- l'application, et non ceux dont le rôle est `eleve_stagiaire`.
--
-- CE QU'IL NE FAUT PAS EN FAIRE. Ne pas fermer ces comptes : ils ne sont pas
-- orphelins, ils sont mal étiquetés. Fermer coûterait à leur titulaire son
-- accès, et au journal d'audit la trace de ce qu'il a fait. Le remède est de
-- leur rendre leur poste.

with connus as (
  -- Exactement ce que `_valeursScolarite` contient dans lib/core/roles.dart.
  -- Si cette liste et celle du code divergent, c'est le code qu'il faut
  -- relire : c'est lui qui décide de ce qu'un cadre peut faire.
  select unnest(array[
    'admin',
    'chef_division',
    'commandant_promotion',
    'commandant_brigade',
    'eleve_stagiaire',
    'medecin'
  ]) as role
)
select
  p.nom,
  p.prenom,
  p.grade,
  p.role::text                                    as role_en_base,
  (p.role::text in (select role from connus))     as role_reconnu,
  -- Ce que l'application croit lire. C'est elle qui décide des permissions.
  case
    when p.role::text in (select role from connus) then p.role::text
    else 'eleve_stagiaire  (repli)'
  end                                             as role_vu_par_lapplication,
  p.role_logistique::text                         as role_logistique,
  p.actif,
  d.nom                                           as division,
  p.created_at::date                              as ouvert_le,
  u.email,
  (u.last_sign_in_at is not null)                 as deja_connecte,
  u.last_sign_in_at::date                         as derniere_connexion,
  -- Une fiche de personnel au même nom : la marque d'un cadre.
  exists (
    select 1 from scolarite.apprenants a
    where a.type = 'personnel'
      and upper(trim(a.nom)) = upper(trim(p.nom))
      and upper(trim(a.prenom)) = upper(trim(p.prenom))
  )                                               as fiche_personnel,
  -- Une fiche d'élève au même nom : le compte n'est pas orphelin, il est
  -- seulement détaché. Le rattacher vaut mieux que le fermer.
  exists (
    select 1 from scolarite.apprenants a
    where a.type <> 'personnel'
      and upper(trim(a.nom)) = upper(trim(p.nom))
      and upper(trim(a.prenom)) = upper(trim(p.prenom))
  )                                               as fiche_eleve,
  p.id                                            as compte_id
from socle.profiles p
left join socle.divisions d on d.id = p.division_id
left join auth.users u on u.id = p.id
where
  -- Le critère de l'écran, reconstitué : ce que l'application PREND pour un
  -- élève — le vrai rôle, ou n'importe quel rôle qu'elle ne sait pas lire.
  (p.role = 'eleve_stagiaire' or p.role::text not in (select role from connus))
  and not exists (
    select 1 from scolarite.apprenants a where a.profile_id = p.id
  )
order by role_reconnu, p.nom, p.prenom;
