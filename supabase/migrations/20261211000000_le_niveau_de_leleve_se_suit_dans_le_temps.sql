-- ============================================================================
-- Le niveau de l'élève se suit dans le temps, toujours sans note.
--
-- L'école a voulu, le 10/12/2026, que l'élève sache dans quelles matières il
-- est fort, moyen ou faible : `mon_profil_matieres()` le lui dit. Elle veut
-- maintenant, le 11/12/2026, qu'il voie AUSSI s'il progresse — une courbe
-- générale et une courbe par matière.
--
-- ⚠ POURQUOI LA COURBE NE PEUT PAS ÊTRE CONTINUE, ET POURQUOI C'EST LE POINT
-- LE PLUS IMPORTANT DE CE FICHIER.
--
-- La tentation est de rendre un indice lissé — « 72 sur 100 », ou une
-- hauteur en pixels — pour obtenir un tracé agréable. Ce serait rendre la
-- note. Toute fonction CONTINUE et CROISSANTE de la moyenne s'inverse : il
-- suffit de connaître la formule pour remonter au chiffre, et la formule est
-- dans l'application, sur le téléphone de l'élève, lisible par quiconque sait
-- ouvrir un APK. Un indice continu, c'est la note avec une autre unité.
--
-- La courbe ne rend donc QUE le palier — faible, moyen, fort. Trois valeurs,
-- un tracé en marches. Elle montre un franchissement de seuil, jamais une
-- position dans le seuil. C'est moins joli ; c'est la seule forme qui tienne
-- la règle de l'école.
--
-- CE QUE CHAQUE POINT VAUT. Le palier d'un point n'est pas celui du contrôle
-- seul : c'est celui de la MOYENNE CUMULÉE depuis le premier contrôle, la
-- même pondération par coefficient qu'au bulletin. Deux conséquences
-- voulues : la courbe ne saute pas à chaque accident de parcours, et aucun
-- point au-delà du premier ne se rapporte à une note isolée.
--
-- Le premier point, lui, est bien le palier de la première note. On ne peut
-- pas faire autrement : une courbe commence quelque part. Cela ne découvre
-- rien de neuf — `mon_profil_matieres()` dit déjà le palier d'une matière où
-- l'élève n'a qu'une note.
--
-- CE QUI N'Y FIGURE PAS. Les notes de module et de sport portent un
-- `sous_module_id` et aucun `matiere_id` : elles n'entrent ni dans le profil
-- ni dans les courbes. Une matière sans note n'apparaît pas — elle n'est pas
-- un point faible, elle n'a simplement pas encore été évaluée.
--
-- L'AXE DU TEMPS est `controles.created_at` : la table des contrôles ne porte
-- aucune autre date. C'est l'instant de l'enregistrement, pas celui de
-- l'épreuve. L'ordre est le bon ; l'espacement ne l'est pas, et c'est
-- pourquoi l'application trace les points à intervalle régulier plutôt
-- qu'à l'échelle des jours.
-- ============================================================================

-- Le palier, écrit UNE SEULE FOIS pour toute la base.
--
-- Les seuils de l'école, sur 20 : 14 et plus fort, 10 à 14 moyen, en dessous
-- faible. Ils vivaient dans le corps de `mon_profil_matieres()` ; la courbe
-- devait les répéter, et deux copies d'un seuil finissent par diverger — le
-- jour où l'école relèvera la barre, une seule des deux bougerait et l'élève
-- lirait deux vérités sur le même écran.
--
-- La fonction est `immutable` : elle ne lit rien, elle ne fait que trancher.
-- Elle ne touche à aucune donnée, donc elle n'a pas besoin d'être `security
-- definer` — et n'étant pas `security definer`, elle n'ouvre rien.
create or replace function scolarite.palier_de_moyenne(moyenne numeric)
returns text
language sql
immutable
as $$
  select case
    when moyenne is null then null
    when moyenne >= 14 then 'fort'
    when moyenne >= 10 then 'moyen'
    else 'faible'
  end;
$$;

comment on function scolarite.palier_de_moyenne(numeric) is
  'Le palier de l''école pour une moyenne sur 20. Seule definition des seuils.';

-- `mon_profil_matieres()` reprend le palier à la source commune.
--
-- Le reste de la fonction est inchangé : mêmes colonnes, même ordre, même
-- pondération. Seul le `case` disparaît au profit de l'appel.
create or replace function scolarite.mon_profil_matieres()
returns table (
  matiere_nom text,
  matiere_code text,
  niveau_atteint text,
  nombre_notes integer
)
language sql
security definer
set search_path = scolarite, socle, public
as $$
  with moi as (
    select a.id
    from scolarite.apprenants a
    where a.profile_id = auth.uid()
  ),
  par_matiere as (
    select
      n.matiere_id as mid,
      sum(n.note * c.coefficient) / nullif(sum(c.coefficient), 0) as moy,
      count(*)::integer as nb
    from scolarite.notes n
    join scolarite.controles c on c.id = n.controle_id
    join moi on n.apprenant_id = moi.id
    where n.matiere_id is not null
    group by n.matiere_id
  )
  select
    m.nom,
    m.code,
    scolarite.palier_de_moyenne(pm.moy),
    pm.nb
  from par_matiere pm
  join scolarite.matieres m on m.id = pm.mid
  where pm.moy is not null
  order by pm.moy desc, m.nom;
$$;

-- L'évolution du palier de l'élève connecté, contrôle après contrôle.
--
-- Une ligne par point de courbe. `matiere_nom` nul marque la COURBE
-- GÉNÉRALE : toutes matières confondues, dans l'ordre des contrôles.
--
-- `rang` est le numéro du point dans sa propre courbe (1, 2, 3…). C'est lui
-- l'abscisse, et non la date : deux contrôles enregistrés le même jour
-- doivent occuper deux abscisses distinctes, sans quoi la courbe se replie
-- sur elle-même. `quand` reste rendu pour l'étiquette, pas pour la position.
--
-- Les départages d'égalité se font sur `n.id` et non sur la note : trier par
-- la note rendrait l'ordre des points dépendant de leur valeur, c'est-à-dire
-- reconstituerait un classement des notes entre elles.
create or replace function scolarite.mon_evolution_niveau()
returns table (
  matiere_nom text,
  matiere_code text,
  rang integer,
  quand date,
  niveau_atteint text
)
language sql
security definer
set search_path = scolarite, socle, public
as $$
  with moi as (
    select a.id
    from scolarite.apprenants a
    where a.profile_id = auth.uid()
  ),
  mes_notes as (
    select
      n.id as nid,
      n.matiere_id as mid,
      c.created_at as instant,
      n.note,
      c.coefficient
    from scolarite.notes n
    join scolarite.controles c on c.id = n.controle_id
    join moi on n.apprenant_id = moi.id
    where n.matiere_id is not null
  ),
  cumul_matiere as (
    select
      mid,
      instant,
      row_number() over (
        partition by mid order by instant, nid
      )::integer as rang,
      sum(note * coefficient) over (
        partition by mid order by instant, nid
        rows between unbounded preceding and current row
      ) / nullif(
        sum(coefficient) over (
          partition by mid order by instant, nid
          rows between unbounded preceding and current row
        ), 0
      ) as moy
    from mes_notes
  ),
  cumul_general as (
    select
      instant,
      row_number() over (order by instant, nid)::integer as rang,
      sum(note * coefficient) over (
        order by instant, nid
        rows between unbounded preceding and current row
      ) / nullif(
        sum(coefficient) over (
          order by instant, nid
          rows between unbounded preceding and current row
        ), 0
      ) as moy
    from mes_notes
  )
  select
    m.nom,
    m.code,
    cm.rang,
    cm.instant::date,
    scolarite.palier_de_moyenne(cm.moy)
  from cumul_matiere cm
  join scolarite.matieres m on m.id = cm.mid
  where cm.moy is not null
  union all
  select
    null,
    null,
    cg.rang,
    cg.instant::date,
    scolarite.palier_de_moyenne(cg.moy)
  from cumul_general cg
  where cg.moy is not null
  order by 1 nulls first, 3;
$$;

-- Exécutables par les seuls utilisateurs connectés — et pour chacun, les
-- fonctions ne lisent que ses propres notes, quelle que soit la main qui
-- les appelle.
revoke execute on function scolarite.palier_de_moyenne(numeric) from public;
grant execute on function scolarite.palier_de_moyenne(numeric) to authenticated;

revoke execute on function scolarite.mon_evolution_niveau() from public;
grant execute on function scolarite.mon_evolution_niveau() to authenticated;
