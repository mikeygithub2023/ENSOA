-- Migration : le catalogue se range en trois, et le coefficient se fixe à
-- la saisie.
--
-- Décision de l'école du 30 décembre 2026 :
--
--   * Le catalogue (Instruction › Catalogue) tient trois familles d'items :
--     les MATIÈRES, les MODULES INTERARMES et les STAGES — plus les
--     activités sportives, qui ont leur propre table et ne bougent pas.
--
--   * Une note se rattache à l'une de cinq natures d'évaluation :
--       - Activités sportives  (type 'sport', inchangé : séances + barème) ;
--       - Modules interarmes   (type 'module') : un item de la famille
--         « module interarmes », un coefficient, une note par élève. Plus
--         de sous-modules ;
--       - Stages               (type 'stage', nouveau) : de même, sur un
--         item de la famille « stage » ;
--       - Contrôle continu / Examen ('continu' / 'intermediaire') :
--         plusieurs items de la famille « matière », chacun avec son
--         coefficient fixé à la saisie du contrôle.
--
--   * Les « affectations par phase » (`matiere_modules`) ne servent plus :
--     le coefficient d'une matière ne se lit plus dans une table à part,
--     il appartient au contrôle qui la porte (`controle_matieres`). La
--     table reste en place le temps de vider ses lignes (outil
--     `effacer_catalogue_et_evaluations.sql`) ; plus rien ne la lit.
--
-- Une note de module interarmes ou de stage porte la matière de son
-- contrôle (`notes.matiere_id`) : la contrainte « matière OU sous-module »
-- de la migration 051 est respectée sans changement, et le niveau par
-- matière que voit l'élève (`mon_profil_matieres`) les compte d'office.

-- --- 1. La famille d'un item du catalogue -----------------------------------
alter table scolarite.matieres
  add column if not exists categorie text not null default 'matiere';

alter table scolarite.matieres drop constraint if exists matieres_categorie_check;
alter table scolarite.matieres
  add constraint matieres_categorie_check
  check (categorie in ('matiere', 'module_interarmes', 'stage'));

create index if not exists matieres_categorie_idx
  on scolarite.matieres (categorie);

-- --- 2. Une nature d'évaluation de plus : le stage ---------------------------
alter table scolarite.controles drop constraint if exists controles_type_check;
alter table scolarite.controles
  add constraint controles_type_check
  check (type in ('continu', 'intermediaire', 'module', 'sport', 'stage'));

-- --- 3. Les matières d'un contrôle continu ou d'un examen --------------------
create table if not exists scolarite.controle_matieres (
  controle_id uuid not null
    references scolarite.controles (id) on delete cascade,
  matiere_id uuid not null
    references scolarite.matieres (id) on delete cascade,
  coefficient numeric(4, 2) not null check (coefficient > 0),
  created_at timestamptz not null default now(),
  primary key (controle_id, matiere_id)
);

create index if not exists controle_matieres_matiere_idx
  on scolarite.controle_matieres (matiere_id);

alter table scolarite.controle_matieres enable row level security;

-- Lire : qui lit le contrôle. La sous-requête passe elle-même par les
-- politiques de `controles` — la portée est exactement la sienne.
drop policy if exists controle_matieres_select on scolarite.controle_matieres;
create policy controle_matieres_select on scolarite.controle_matieres
  for select to authenticated
  using (
    exists (
      select 1 from scolarite.controles c
      where c.id = controle_matieres.controle_id
    )
  );

-- Poser les matières : qui peut créer le contrôle (migration du 03/09) —
-- l'administrateur, le chef de division dans sa division, le commandant
-- de promotion dans sa phase. Le Commandant de Brigade s'en tient au
-- sport, qui n'a pas de matières.
drop policy if exists controle_matieres_insert on scolarite.controle_matieres;
create policy controle_matieres_insert on scolarite.controle_matieres
  for insert to authenticated
  with check (
    exists (
      select 1 from scolarite.controles c
      where c.id = controle_matieres.controle_id
        and c.type in ('continu', 'intermediaire')
        and (
          socle.current_role() = 'admin'
          or (
            socle.current_role() = 'chef_division'
            and c.division_id = socle.current_division()
          )
          or (
            socle.current_role() = 'commandant_promotion'
            and scolarite.commande_la_phase(c.classe_id)
          )
        )
    )
  );

-- Les corriger ou les retirer touche au barème d'une promotion entière :
-- comme pour le contrôle lui-même, cela reste à l'administrateur.
drop policy if exists controle_matieres_admin on scolarite.controle_matieres;
create policy controle_matieres_admin on scolarite.controle_matieres
  for all to authenticated
  using (socle.current_role() = 'admin')
  with check (socle.current_role() = 'admin');

drop trigger if exists audit_controle_matieres on scolarite.controle_matieres;
create trigger audit_controle_matieres
  after insert or update or delete on scolarite.controle_matieres
  for each row execute function socle.audit_trigger();

-- Une phase close ne se retouche pas : ni ses contrôles, ni leurs matières.
create or replace function scolarite.trg_phase_ouverte_controle_matiere()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_classe uuid;
  v_ligne record;
begin
  v_ligne := coalesce(new, old);
  select c.classe_id into v_classe
  from scolarite.controles c
  where c.id = v_ligne.controle_id;
  if v_classe is not null then
    perform scolarite.exiger_phase_ouverte(v_classe);
  end if;
  return v_ligne;
end;
$$;

drop trigger if exists phase_ouverte on scolarite.controle_matieres;
create trigger phase_ouverte
  before insert or update or delete on scolarite.controle_matieres
  for each row execute function scolarite.trg_phase_ouverte_controle_matiere();

-- --- 4. Une note puise dans la bonne famille ---------------------------------
-- Un module interarmes se note sur un item « module interarmes », un stage
-- sur un item « stage », un contrôle continu ou un examen sur une matière
-- qu'il porte. Le contrôle le dit à l'écran ; la base le garantit.
create or replace function scolarite.trg_note_dans_sa_famille()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_type text;
  v_matiere uuid;
begin
  if new.sous_module_id is not null then
    return new;
  end if;

  select c.type, c.matiere_id into v_type, v_matiere
  from scolarite.controles c
  where c.id = new.controle_id;

  if v_type in ('module', 'stage') then
    if new.matiere_id is distinct from v_matiere then
      raise exception 'Cette note ne porte pas sur l''item de son évaluation.';
    end if;
  elsif v_type in ('continu', 'intermediaire') then
    if not exists (
      select 1 from scolarite.controle_matieres cm
      where cm.controle_id = new.controle_id
        and cm.matiere_id = new.matiere_id
    ) then
      raise exception 'Cette matière n''appartient pas à ce contrôle.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists note_dans_sa_famille on scolarite.notes;
create trigger note_dans_sa_famille
  before insert or update of controle_id, matiere_id on scolarite.notes
  for each row execute function scolarite.trg_note_dans_sa_famille();

-- --- Contrôle -----------------------------------------------------------------
select
  (select count(*) from information_schema.columns
    where table_schema = 'scolarite' and table_name = 'matieres'
      and column_name = 'categorie') as colonne_categorie,
  (select count(*) from information_schema.tables
    where table_schema = 'scolarite' and table_name = 'controle_matieres') as table_controle_matieres,
  (select count(*) from pg_trigger
    where tgname = 'note_dans_sa_famille') as garde_des_notes;
