-- Qui sont les « comptes élèves sans fiche » ?
--
-- À coller dans le SQL Editor de Supabase. **Cette requête ne modifie rien.**
--
-- POURQUOI ELLE EXISTE. Le 2026-12-01, l'écran Administration › Espaces
-- élèves signalait 10 comptes élèves sans fiche d'apprenant, et proposait de
-- les fermer. Les noms étaient ceux de CADRES : Adjudant ABBAS, CNE BENIE,
-- Capitaine TIA, LTN TRAORE… Le bouton échouait alors — il appelait une
-- fonction serveur renommée —, ce qui a protégé ces comptes par accident.
-- Le bouton est corrigé. **Il fermera donc pour de bon ce qu'on lui donne.**
--
-- Un compte « élève sans fiche » peut être deux choses très différentes :
--
--   1. un vrai reliquat : un élève parti, dont la fiche a été supprimée et
--      dont le compte survit, encore capable d'ouvrir un espace vide ;
--   2. un compte de PERSONNEL à qui l'on a donné le rôle `eleve_stagiaire`
--      par erreur à l'ouverture. Celui-là ne doit surtout pas être fermé :
--      il faut lui rendre son poste. Le fermer ferait perdre à son titulaire
--      son accès, et au journal d'audit la trace de qui a fait quoi.
--
-- Ce que les colonnes permettent de trancher :
--
--   fiche_personnel   le nom ou le matricule correspond à une fiche de
--                     personnel existante -> c'est un cadre, cas 2.
--   fiche_eleve       une fiche d'élève porte le même nom -> le compte n'a
--                     simplement pas été rattaché ; rattacher plutôt que
--                     fermer.
--   deja_connecte     le compte a servi. Le fermer coupe quelqu'un.
--   role_logistique   un rôle logistique posé à côté du rôle scolarité est
--                     la signature d'un compte de cadre.

select
  p.nom,
  p.prenom,
  p.grade,
  p.role::text                                    as role_scolarite,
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
where p.role = 'eleve_stagiaire'
  -- C'est exactement le critère de l'écran : aucun apprenant ne pointe vers
  -- ce compte.
  and not exists (
    select 1 from scolarite.apprenants a where a.profile_id = p.id
  )
order by p.nom, p.prenom;
