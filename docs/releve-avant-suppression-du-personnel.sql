-- ============================================================================
-- Ce que la suppression du personnel emporterait — relevé AVANT d'agir.
--
-- Cette feuille n'écrit rien. Elle compte, pour les seules fiches de type
-- « personnel », tout ce qui s'y accroche en `on delete cascade` et qui
-- partirait avec elles, sans retour possible.
--
-- À lancer dans le SQL Editor avant la suppression. Tout ce qui n'est pas à
-- zéro est une perte à accepter en connaissance de cause.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Les fiches elles-mêmes.
-- ----------------------------------------------------------------------------
select
  count(*) as fiches_personnel,
  count(*) filter (where statut = 'reverse') as dont_reverses,
  count(*) filter (where profile_id is not null) as liees_a_un_compte,
  count(*) filter (where photo_path is not null) as avec_photo
from scolarite.apprenants
where type = 'personnel';

-- ----------------------------------------------------------------------------
-- 2. Ce qui part en cascade, table par table.
--
--    « lignes » compte les enregistrements détruits ; « militaires » compte
--    combien de personnes en portent au moins un.
-- ----------------------------------------------------------------------------
with personnel as (
  select id from scolarite.apprenants where type = 'personnel'
),
compte as (
  select 'Dossiers de pension (pièces cochées et scans)' as quoi,
         count(*) as lignes, count(distinct d.apprenant_id) as militaires
    from scolarite.dossiers_pension d
    join personnel p on p.id = d.apprenant_id
  union all
  select 'Décorations reçues',
         count(*), count(distinct r.apprenant_id)
    from scolarite.decorations_recues r
    join personnel p on p.id = r.apprenant_id
  union all
  select 'Mouvements du personnel (journal)',
         count(*), count(distinct m.apprenant_id)
    from scolarite.mouvements_personnel m
    join personnel p on p.id = m.apprenant_id
  union all
  select 'Absences',
         count(*), count(distinct a.apprenant_id)
    from scolarite.absences a
    join personnel p on p.id = a.apprenant_id
  union all
  select 'Permissions',
         count(*), count(distinct x.apprenant_id)
    from scolarite.permissions x
    join personnel p on p.id = x.apprenant_id
  union all
  select 'Locaux disciplinaires (punitions)',
         count(*), count(distinct l.apprenant_id)
    from scolarite.locaux_disciplinaires l
    join personnel p on p.id = l.apprenant_id
  union all
  select 'Consultations médicales',
         count(*), count(distinct c.apprenant_id)
    from scolarite.consultations_medicales c
    join personnel p on p.id = c.apprenant_id
  union all
  select 'Antécédents médicaux',
         count(*), count(distinct t.apprenant_id)
    from scolarite.antecedents_medicaux t
    join personnel p on p.id = t.apprenant_id
  union all
  select 'Visites médicales',
         count(*), count(distinct v.apprenant_id)
    from scolarite.visites_medicales_apprenants v
    join personnel p on p.id = v.apprenant_id
  union all
  select 'Diplômes rattachés aux fiches',
         count(*), count(distinct ad.apprenant_id)
    from scolarite.apprenant_diplomes ad
    join personnel p on p.id = ad.apprenant_id
  union all
  select 'Notes',
         count(*), count(distinct n.apprenant_id)
    from scolarite.notes n
    join personnel p on p.id = n.apprenant_id
  union all
  select 'Participations aux QCM',
         count(*), count(distinct q.apprenant_id)
    from scolarite.qcm_participations q
    join personnel p on p.id = q.apprenant_id
  union all
  select 'Performances sportives',
         count(*), count(distinct s.apprenant_id)
    from scolarite.performances_sportives s
    join personnel p on p.id = s.apprenant_id
)
select quoi, lignes, militaires
from compte
order by lignes desc, quoi;

-- ----------------------------------------------------------------------------
-- 3. Les fichiers déposés, qui NE partent PAS en cascade.
--
--    `storage.objects` n'a pas de clé étrangère vers les fiches : ces
--    fichiers resteraient dans les dépôts sans plus rien désigner. Le chemin
--    d'un scan de pension commence par l'identifiant de la fiche, celui d'une
--    photo porte le nom donné à l'import.
-- ----------------------------------------------------------------------------
select
  bucket_id as depot,
  count(*) as fichiers
from storage.objects
where bucket_id in ('apprenant-photos', 'dossiers-pension')
group by bucket_id
order by bucket_id;

-- ----------------------------------------------------------------------------
-- 4. Les comptes qui perdraient leur fiche.
--
--    Le compte survit à la suppression ; c'est le lien qui se rompt. Les
--    règles écrites en `profile_id = auth.uid()` cesseraient de reconnaître
--    ces personnes, qui ne retrouveraient plus leur propre dossier.
-- ----------------------------------------------------------------------------
select
  a.numero_mecano,
  a.grade,
  a.nom,
  a.prenom,
  pr.nom_complet as compte,
  pr.role
from scolarite.apprenants a
join socle.profiles pr on pr.id = a.profile_id
where a.type = 'personnel'
order by a.nom, a.prenom;
