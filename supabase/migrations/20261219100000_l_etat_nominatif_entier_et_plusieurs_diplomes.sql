-- ============================================================================
-- L'état nominatif entier sur la fiche, et plusieurs diplômes par militaire.
--
-- Deux demandes de l'école (19 décembre 2026), à partir de l'état nominatif
-- transmis à la DORH (« ... A LA DATE DU 15 MAI 2026(3) ») :
--
--   « il faut que toutes les colonnes apparaissent sur la fiche du personnel
--     et que leur modification soit possible » ;
--   « pour les diplômes il faut prévoir le cas où une personne peut avoir
--     plusieurs diplômes ».
--
-- 1. LA DURÉE EN UNITÉ. C'était la seule colonne du classeur que la base ne
--    tenait pas. Le classeur la calcule (DATEDIF(…, TODAY())) à partir d'une
--    date d'arrivée : on range cette DATE, et la fiche recalcule la durée à
--    l'ouverture — une durée rangée serait fausse le mois suivant.
--    Un mouvement d'affectation, de retour ou de reversement la pose
--    désormais lui-même : c'est le jour où l'on entre dans une unité.
--
-- 2. LES DIPLÔMES. La fiche n'avait qu'un diplôme militaire (et sa date) et
--    qu'un diplôme civil. La table `scolarite.diplomes_personnel` en tient
--    autant qu'il en faut, militaires ou civils, chacun avec sa date
--    d'obtention.
--
--    Les anciennes colonnes `diplome_militaire`, `diplome_militaire_obtenu_le`
--    et `diplome_civil` restent : des imports et des feuilles SQL les
--    écrivent encore. Elles deviennent un reflet de la liste :
--      · une fiche qui ENTRE avec ces colonnes remplies (import du classeur,
--        feuille SQL) voit ses diplômes rangés dans la liste ;
--      · quand la liste change, ces colonnes reprennent le diplôme le plus
--        récent de chaque nature — ce que montrait l'état nominatif.
--
--    Pour le personnel, les pastilles du catalogue (`apprenant_diplomes`)
--    passent dans la liste comme diplômes civils : une seule façon de dire
--    les diplômes d'un militaire. Les élèves et stagiaires gardent leurs
--    pastilles, rien ne change pour eux.
--
-- Rejouable : chaque étape vérifie ce qui existe avant d'écrire.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. La date d'arrivée dans l'unité
-- ----------------------------------------------------------------------------
alter table scolarite.apprenants
  add column if not exists date_arrivee_unite date;

comment on column scolarite.apprenants.date_arrivee_unite is
  'Le jour où ce militaire est arrivé dans son unité. La « durée en unité » '
  'de l''état nominatif DORH s''en déduit à l''affichage.';

-- Le mouvement la pose : on reprend la fonction entière (create or replace
-- remplace le corps, il ne le complète pas), telle qu'en production depuis
-- 20261206000000_les_nouveaux_affectes.sql, avec la seule date en plus.
create or replace function scolarite.porter_mouvement_personnel()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  fiche scolarite.apprenants%rowtype;
begin
  select * into fiche from scolarite.apprenants where id = new.apprenant_id;

  if not found then
    raise exception 'Ce militaire est introuvable.';
  end if;
  if fiche.type <> 'personnel' then
    raise exception
      'Les mouvements ne se tiennent que pour le personnel de l''école.';
  end if;

  new.cree_par := coalesce(auth.uid(), new.cree_par);
  new.statut_avant := fiche.statut;
  new.position_avant := fiche.position_statutaire;
  new.service_avant := fiche.service_affectation;
  new.unite_avant := fiche.unite;
  new.service_apres := nullif(trim(new.service_apres), '');
  new.unite_accueil := nullif(trim(new.unite_accueil), '');

  case new.nature
    when 'affectation', 'retour' then
      update scolarite.apprenants set
        statut = 'actif',
        position_statutaire = 'PERSONNEL AU SERVICE',
        unite = 'ENSOA',
        service_affectation = coalesce(new.service_apres, service_affectation),
        -- Il entre (ou rentre) à l'école ce jour-là.
        date_arrivee_unite = new.date_effet
      where id = new.apprenant_id;
    when 'mutation' then
      update scolarite.apprenants set
        service_affectation = new.service_apres
      where id = new.apprenant_id;
    when 'mise_a_disposition' then
      update scolarite.apprenants set
        statut = 'actif',
        position_statutaire = 'MIS A DISPOSITION',
        service_affectation = new.service_apres
      where id = new.apprenant_id;
    when 'reversement' then
      update scolarite.apprenants set
        statut = 'reverse',
        unite = new.unite_accueil,
        -- Celui qui est rendu à une autre unité cesse d'être un nouvel
        -- affecté de celle-ci.
        nouvel_affecte = false,
        -- Et sa durée en unité se compte désormais dans l'unité d'accueil.
        date_arrivee_unite = new.date_effet
      where id = new.apprenant_id;
  end case;

  return new;
end $$;

-- Les mouvements déjà inscrits disent quand chacun est entré dans son unité :
-- le dernier d'entre eux fait foi.
update scolarite.apprenants a set
  date_arrivee_unite = m.date_effet
from (
  select distinct on (apprenant_id) apprenant_id, date_effet
  from scolarite.mouvements_personnel
  where nature in ('affectation', 'retour', 'reversement')
  order by apprenant_id, date_effet desc, created_at desc
) m
where m.apprenant_id = a.id
  and a.date_arrivee_unite is null;

-- ----------------------------------------------------------------------------
-- 2. Les diplômes du personnel
-- ----------------------------------------------------------------------------
create table if not exists scolarite.diplomes_personnel (
  id uuid primary key default gen_random_uuid(),
  apprenant_id uuid not null
    references scolarite.apprenants (id) on delete cascade,
  nature text not null check (nature in ('militaire', 'civil')),
  intitule text not null check (length(trim(intitule)) > 0),
  obtenu_le date,
  created_at timestamptz not null default now()
);

comment on table scolarite.diplomes_personnel is
  'Les diplômes militaires et civils d''un membre du personnel, autant '
  'qu''il en a, chacun avec sa date d''obtention.';

-- Un même diplôme ne s'inscrit pas deux fois sur une fiche, quelle que soit
-- la casse ou les espaces autour.
create unique index if not exists diplomes_personnel_unique
  on scolarite.diplomes_personnel (apprenant_id, nature, upper(trim(intitule)));

create index if not exists diplomes_personnel_apprenant_idx
  on scolarite.diplomes_personnel (apprenant_id);

alter table scolarite.diplomes_personnel enable row level security;

-- Lecture : qui voit la fiche voit ses diplômes. La sous-requête passe par
-- la RLS d'`apprenants` elle-même — pas une règle de plus à tenir à jour.
drop policy if exists diplomes_personnel_select on scolarite.diplomes_personnel;
create policy diplomes_personnel_select on scolarite.diplomes_personnel
  for select to authenticated
  using (
    exists (
      select 1 from scolarite.apprenants a
      where a.id = diplomes_personnel.apprenant_id
    )
  );

-- Écriture : l'administrateur, et le chef de division sur son effectif —
-- pour le personnel, le chef du bureau RH de la DCL. Les mêmes que pour le
-- dossier de pension.
drop policy if exists diplomes_personnel_ecriture_admin
  on scolarite.diplomes_personnel;
create policy diplomes_personnel_ecriture_admin on scolarite.diplomes_personnel
  for all to authenticated
  using (socle.current_role() = 'admin' or socle.est_administrateur())
  with check (socle.current_role() = 'admin' or socle.est_administrateur());

drop policy if exists diplomes_personnel_ecriture_division
  on scolarite.diplomes_personnel;
create policy diplomes_personnel_ecriture_division
  on scolarite.diplomes_personnel
  for all to authenticated
  using (
    socle.current_role() = 'chef_division'
    and scolarite.releve_de_ma_division(apprenant_id)
  )
  with check (
    socle.current_role() = 'chef_division'
    and scolarite.releve_de_ma_division(apprenant_id)
  );

grant select, insert, update, delete on scolarite.diplomes_personnel
  to authenticated;

drop trigger if exists audit_diplomes_personnel on scolarite.diplomes_personnel;
create trigger audit_diplomes_personnel
  after insert or update or delete on scolarite.diplomes_personnel
  for each row execute function socle.audit_trigger();

-- ----------------------------------------------------------------------------
-- 3. Les anciennes colonnes suivent la liste
--
-- Le plus récent de chaque nature ; sans date, le dernier inscrit. Une
-- liste vidée vide la colonne.
-- ----------------------------------------------------------------------------
create or replace function scolarite.refleter_diplomes_personnel()
returns trigger
language plpgsql
security definer
set search_path = scolarite, public
as $$
declare
  cible uuid := coalesce(new.apprenant_id, old.apprenant_id);
  militaire record;
  civil record;
begin
  select intitule, obtenu_le into militaire
  from scolarite.diplomes_personnel
  where apprenant_id = cible and nature = 'militaire'
  order by obtenu_le desc nulls last, created_at desc
  limit 1;

  select intitule into civil
  from scolarite.diplomes_personnel
  where apprenant_id = cible and nature = 'civil'
  order by obtenu_le desc nulls last, created_at desc
  limit 1;

  update scolarite.apprenants set
    diplome_militaire = militaire.intitule,
    diplome_militaire_obtenu_le = militaire.obtenu_le,
    diplome_civil = civil.intitule
  where id = cible
    and (diplome_militaire is distinct from militaire.intitule
         or diplome_militaire_obtenu_le is distinct from militaire.obtenu_le
         or diplome_civil is distinct from civil.intitule);

  return null;
end $$;

drop trigger if exists refleter_diplomes_personnel
  on scolarite.diplomes_personnel;
create trigger refleter_diplomes_personnel
  after insert or update or delete on scolarite.diplomes_personnel
  for each row execute function scolarite.refleter_diplomes_personnel();

-- ----------------------------------------------------------------------------
-- 4. Une fiche qui entre avec ses diplômes les voit rangés dans la liste
--
-- L'import du classeur et les feuilles SQL écrivent les anciennes colonnes.
-- Sans cette passerelle, ces diplômes resteraient invisibles sur la fiche,
-- qui ne lit plus que la liste.
-- ----------------------------------------------------------------------------
create or replace function scolarite.ranger_diplomes_a_l_entree()
returns trigger
language plpgsql
security definer
set search_path = scolarite, public
as $$
begin
  if nullif(trim(new.diplome_militaire), '') is not null then
    insert into scolarite.diplomes_personnel
      (apprenant_id, nature, intitule, obtenu_le)
    values
      (new.id, 'militaire', trim(new.diplome_militaire),
       new.diplome_militaire_obtenu_le)
    on conflict do nothing;
  end if;
  if nullif(trim(new.diplome_civil), '') is not null then
    insert into scolarite.diplomes_personnel (apprenant_id, nature, intitule)
    values (new.id, 'civil', trim(new.diplome_civil))
    on conflict do nothing;
  end if;
  return null;
end $$;

drop trigger if exists ranger_diplomes_a_l_entree on scolarite.apprenants;
create trigger ranger_diplomes_a_l_entree
  after insert on scolarite.apprenants
  for each row execute function scolarite.ranger_diplomes_a_l_entree();

-- ----------------------------------------------------------------------------
-- 5. Reprise de ce qui est déjà saisi
-- ----------------------------------------------------------------------------
-- UNE SEULE instruction, et ce n'est pas un détail. Le reflet (étape 3)
-- récrit les anciennes colonnes à chaque diplôme inséré : reprises en deux
-- fois, le premier diplôme militaire aurait remis `diplome_civil` à vide
-- avant que la seconde ne le lise, et le diplôme civil de l'état nominatif
-- était perdu. Une instruction lit toute la table avant d'écrire, et ses
-- déclencheurs ne passent qu'après.
--
-- Les pastilles du catalogue (personnel seulement) sont datées une seconde
-- plus tôt : à date d'obtention égale (aucune), le reflet garde le diplôme
-- civil de l'état nominatif plutôt qu'une pastille.
insert into scolarite.diplomes_personnel
  (apprenant_id, nature, intitule, obtenu_le, created_at)
select id, 'militaire', trim(diplome_militaire), diplome_militaire_obtenu_le,
       now()
from scolarite.apprenants
where nullif(trim(diplome_militaire), '') is not null
union all
select id, 'civil', trim(diplome_civil), null, now()
from scolarite.apprenants
where nullif(trim(diplome_civil), '') is not null
union all
select ad.apprenant_id, 'civil', trim(d.nom), null, now() - interval '1 second'
from scolarite.apprenant_diplomes ad
join scolarite.diplomes d on d.id = ad.diplome_id
join scolarite.apprenants a on a.id = ad.apprenant_id
where a.type = 'personnel'
  and length(trim(d.nom)) > 0
on conflict do nothing;

delete from scolarite.apprenant_diplomes ad
using scolarite.apprenants a
where a.id = ad.apprenant_id
  and a.type = 'personnel';

-- ===========================================================================
-- CONTRÔLE — à lancer après la migration, et à me rapporter.
--
-- ATTENDU : colonne_date = 1, table_rls = true, politiques = 3,
-- declencheurs = 2, et des diplômes repris (militaires et civils > 0 si le
-- personnel est importé).
-- ===========================================================================
select
  (select count(*) from information_schema.columns
    where table_schema = 'scolarite' and table_name = 'apprenants'
      and column_name = 'date_arrivee_unite') as colonne_date,
  (select relrowsecurity from pg_class
    where oid = 'scolarite.diplomes_personnel'::regclass) as table_rls,
  (select count(*) from pg_policies
    where schemaname = 'scolarite' and tablename = 'diplomes_personnel')
    as politiques,
  (select count(*) from pg_trigger
    where tgname in ('refleter_diplomes_personnel',
                     'ranger_diplomes_a_l_entree')) as declencheurs,
  (select count(*) from scolarite.diplomes_personnel
    where nature = 'militaire') as diplomes_militaires,
  (select count(*) from scolarite.diplomes_personnel
    where nature = 'civil') as diplomes_civils;
