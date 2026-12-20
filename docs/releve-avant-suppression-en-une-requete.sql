-- ============================================================================
-- Ce que la suppression du personnel emporterait — tout en UNE requête.
--
-- Même relevé que `releve-avant-suppression-du-personnel.sql`, mais en une
-- seule instruction : le SQL Editor n'affiche que le résultat de la dernière,
-- et l'autre feuille en compte quatre. Ici, un seul « Run » montre tout.
--
-- N'écrit rien. Tout ce qui n'est pas à zéro est une perte à accepter.
-- ============================================================================

with personnel as (
  select * from scolarite.apprenants where type = 'personnel'
),
releve as (

  -- 1. Les fiches elles-mêmes.
  select 1 as bloc, 'Fiches du personnel' as quoi,
         count(*) as lignes, null::bigint as militaires
    from personnel
  union all
  select 1, 'dont reversées hors ENSOA',
         count(*) filter (where statut = 'reverse'), null
    from personnel
  union all
  select 1, 'dont liées à un compte applicatif',
         count(*) filter (where profile_id is not null), null
    from personnel
  union all
  select 1, 'dont munies d''une photo',
         count(*) filter (where photo_path is not null), null
    from personnel

  -- 2. Ce qui part en cascade, table par table.
  union all
  select 2, 'Dossiers de pension (pièces cochées et scans)',
         count(*), count(distinct d.apprenant_id)
    from scolarite.dossiers_pension d join personnel p on p.id = d.apprenant_id
  union all
  select 2, 'Décorations reçues',
         count(*), count(distinct r.apprenant_id)
    from scolarite.decorations_recues r join personnel p on p.id = r.apprenant_id
  union all
  select 2, 'Mouvements du personnel (journal)',
         count(*), count(distinct m.apprenant_id)
    from scolarite.mouvements_personnel m join personnel p on p.id = m.apprenant_id
  union all
  select 2, 'Absences',
         count(*), count(distinct a.apprenant_id)
    from scolarite.absences a join personnel p on p.id = a.apprenant_id
  union all
  select 2, 'Permissions',
         count(*), count(distinct x.apprenant_id)
    from scolarite.permissions x join personnel p on p.id = x.apprenant_id
  union all
  select 2, 'Locaux disciplinaires (punitions)',
         count(*), count(distinct l.apprenant_id)
    from scolarite.locaux_disciplinaires l join personnel p on p.id = l.apprenant_id
  union all
  select 2, 'Consultations médicales',
         count(*), count(distinct c.apprenant_id)
    from scolarite.consultations_medicales c join personnel p on p.id = c.apprenant_id
  union all
  select 2, 'Antécédents médicaux',
         count(*), count(distinct t.apprenant_id)
    from scolarite.antecedents_medicaux t join personnel p on p.id = t.apprenant_id
  union all
  select 2, 'Visites médicales',
         count(*), count(distinct v.apprenant_id)
    from scolarite.visites_medicales_apprenants v join personnel p on p.id = v.apprenant_id
  union all
  select 2, 'Diplômes rattachés aux fiches',
         count(*), count(distinct ad.apprenant_id)
    from scolarite.apprenant_diplomes ad join personnel p on p.id = ad.apprenant_id
  union all
  select 2, 'Notes',
         count(*), count(distinct n.apprenant_id)
    from scolarite.notes n join personnel p on p.id = n.apprenant_id
  union all
  select 2, 'Participations aux QCM',
         count(*), count(distinct q.apprenant_id)
    from scolarite.qcm_participations q join personnel p on p.id = q.apprenant_id
  union all
  select 2, 'Performances sportives',
         count(*), count(distinct s.apprenant_id)
    from scolarite.performances_sportives s join personnel p on p.id = s.apprenant_id

  -- 3. Les fichiers déposés, qui NE partent PAS en cascade.
  --    `storage.objects` n'a pas de clé étrangère vers les fiches : ces
  --    fichiers resteraient dans les dépôts sans plus rien désigner.
  union all
  select 3, 'Dépôt « ' || bucket_id || ' » (reste après suppression)',
         count(*), null
    from storage.objects
   where bucket_id in ('apprenant-photos', 'dossiers-pension')
   group by bucket_id

  -- 4. Les comptes qui perdraient leur fiche.
  --    Le compte survit ; c'est le lien qui se rompt. Les règles écrites en
  --    `profile_id = auth.uid()` cesseraient de reconnaître ces personnes.
  union all
  select 4,
         coalesce(a.grade, '?') || ' ' || a.nom || ' ' || coalesce(a.prenom, '')
           || '  →  compte « ' || coalesce(pr.nom_complet, '?') || ' » ('
           || coalesce(pr.role::text, '?') || ')',
         null, null
    from personnel a
    join socle.profiles pr on pr.id = a.profile_id
)
select
  case bloc
    when 1 then '1 — les fiches'
    when 2 then '2 — ce qui part en cascade'
    when 3 then '3 — les fichiers qui RESTENT'
    else '4 — les comptes qui perdraient leur fiche'
  end as section,
  quoi,
  lignes,
  militaires
from releve
order by bloc, lignes desc nulls last, quoi;
