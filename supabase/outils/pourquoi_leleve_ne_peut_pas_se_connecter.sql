-- Pourquoi l'élève n'arrive pas à se connecter ?
--
-- À coller dans le SQL Editor de Supabase. **Cette requête ne modifie rien.**
--
-- CE QU'ELLE MONTRE. Pour chaque espace élève ouvert : le nom, le numéro de
-- téléphone porté par la fiche, l'adresse réellement enregistrée dans
-- `auth.users`, et l'adresse que l'application compose quand l'élève saisit
-- son numéro à l'écran de connexion.
--
-- Les deux colonnes `adresse_*` doivent être identiques. Si elles diffèrent,
-- aucun mot de passe au monde ne fera entrer l'élève : Supabase cherche un
-- compte à une adresse qui n'existe pas, et répond « identifiants
-- incorrects » — le même message que pour un mot de passe faux.
--
-- LE DÉFAUT DU 2026-12-01. Elles diffèrent.
--
--   La fonction serveur `espaces-eleves` écrit  0554878408@eleve.ensoa.ci
--   L'application compose, elle,                0554878408@sig.ensoa.ci
--
-- `eleve.ensoa.ci` n'apparaît nulle part ailleurs : ni dans `creer-compte`,
-- ni dans `lib/core/identite.dart`, ni dans le bundle servi en ligne
-- (vérifié : `sig.ensoa.ci` y figure, `eleve.ensoa.ci` n'y figure pas).
-- C'est un domaine orphelin, connu du seul serveur qui l'écrit.
--
-- ET UN SECOND DÉFAUT, INDÉPENDANT. `espaces-eleves` ne pose plus le numéro
-- de téléphone comme mot de passe : il en tire un au hasard, et le rend à
-- l'application une seule fois, dans le champ `motDePasse`. Or
-- `ResultatEspace.fromJson` ne lit pas ce champ, et l'écran de bilan ne
-- l'affiche pas. Le mot de passe est donc perdu à la seconde où le compte
-- naît — il n'est stocké nulle part, `auth.users` n'en garde qu'une
-- empreinte. Même avec la bonne adresse, personne ne pourrait entrer.
--
-- La colonne `mot_de_passe_connu` ci-dessous dit lequel des deux régimes a
-- produit le compte : `non — tiré au hasard et perdu` signifie qu'il faut
-- refermer puis rouvrir l'espace, ou réinitialiser le mot de passe.

select
  a.nom,
  a.prenom,
  a.telephone                                   as telephone_sur_la_fiche,
  regexp_replace(coalesce(a.telephone, ''), '\D', '', 'g')
                                                as numero_normalise,
  u.email                                       as adresse_en_base,
  regexp_replace(coalesce(a.telephone, ''), '\D', '', 'g')
    || '@sig.ensoa.ci'                          as adresse_composee_par_lapp,
  (u.email = regexp_replace(coalesce(a.telephone, ''), '\D', '', 'g')
    || '@sig.ensoa.ci')                         as les_deux_concordent,
  p.doit_changer_mot_de_passe,
  (u.last_sign_in_at is not null)               as deja_connecte,
  u.last_sign_in_at,
  u.created_at::date                            as espace_ouvert_le,
  case
    when u.email like '%@eleve.ensoa.ci'
      then 'non — tiré au hasard et perdu à la création'
    else 'à vérifier'
  end                                           as mot_de_passe_connu,
  d.nom                                         as division,
  a.id                                          as apprenant_id,
  a.profile_id                                  as compte_id
from scolarite.apprenants a
join auth.users u      on u.id = a.profile_id
left join socle.profiles p   on p.id = a.profile_id
left join socle.divisions d  on d.id = a.division_id
where a.profile_id is not null
  and a.type <> 'personnel'
order by les_deux_concordent, a.nom, a.prenom;
