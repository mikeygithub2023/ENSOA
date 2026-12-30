-- Migration : une promotion reçoit ses trois phases.
--
-- Décision de l'école du 29 décembre 2026, qui revient sur celle du 20/12 :
-- une promotion de la Formation Initiale ou des Spécialistes se suit de
-- nouveau par phases — FCB, CA1, CA2 —, et la base les crée d'office avec
-- la promotion. La Formation Continue garde ses phases composées à la main.
--
-- ---------------------------------------------------------------------------
-- COMMENT SE SUIVENT LES TROIS PHASES
--
--   Elles existent dès la création ; seule FCB est ouverte. CA1 est
--   VERROUILLÉE tant que FCB n'est pas close, CA2 tant que CA1 ne l'est pas :
--   on n'y saisit rien. Clôturer une phase (`cloturer_phase`, migration 066,
--   inchangée) fait monter ses élèves actifs dans la suivante, qui s'ouvre
--   par là même.
--
--   C'est le verrou de la migration 066, que la 068 avait retiré quand elle
--   a interdit de créer une phase d'avance. On le rétablit, et la règle
--   « une seule phase ouverte » de la 068 s'efface devant la création
--   d'office : on la suspend le temps de poser les trois phases, par un
--   réglage local à la transaction (`scolarite.phases_d_office`).
--
--   Ce réglage lève aussi le verrou pour le module Sport que la base crée
--   à chaque nouvelle phase (`creer_module_sport`) : sans lui, CA1 et CA2
--   refuseraient leur propre module au moment de naître.
--
-- LES PROMOTIONS EXISTANTES (choix de l'école)
--
--   Une promotion de ces deux divisions qui n'a qu'un groupe — le groupe
--   caché du 21/12, qui porte le nom de la promotion — le voit renommé FCB,
--   et reçoit CA1 et CA2 après lui. Ses élèves, notes, absences et cours y
--   restent : rien ne change de ligne. Une promotion sans groupe reçoit les
--   trois. Une promotion déjà découpée en plusieurs phases n'est pas touchée.
-- ---------------------------------------------------------------------------

-- --- 1. La règle du 20/12 tombe --------------------------------------------
drop trigger if exists une_seule_phase_hors_decoupage on scolarite.classes;

-- --- 1 bis. Un nom de phase est unique dans SA PROMOTION ---------------------
-- La contrainte d'origine voulait un nom unique dans la division : deux
-- promotions de la Formation Initiale ne pouvaient pas avoir chacune leur
-- FCB (premier passage de cette migration, refusé le 29/12/2026 sur
-- « classes_division_id_type_nom_key »). Une phase est désormais unique par
-- promotion ; un stage, qui n'a pas de promotion, reste unique dans sa
-- division.
alter table scolarite.classes
  drop constraint if exists classes_division_id_type_nom_key;
create unique index if not exists classes_nom_unique_par_promotion
  on scolarite.classes (promotion_id, nom)
  where promotion_id is not null;
create unique index if not exists classes_nom_unique_hors_promotion
  on scolarite.classes (division_id, type, nom)
  where promotion_id is null;

-- --- 2. Une seule phase ouverte, sauf création d'office ---------------------
create or replace function scolarite.trg_classe_rang_et_unicite()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_ouverte text;
begin
  if new.type <> 'phase' or new.promotion_id is null then
    return new;
  end if;

  if coalesce(current_setting('scolarite.phases_d_office', true), '')
       <> 'on' then
    select nom into v_ouverte
    from scolarite.classes
    where promotion_id = new.promotion_id
      and type = 'phase'
      and cloturee_le is null
      and id is distinct from new.id
    order by ordre desc
    limit 1;

    if v_ouverte is not null then
      raise exception
        'La phase « % » est encore ouverte : clôturez-la avant d''en créer '
        'une nouvelle dans cette promotion.', v_ouverte;
    end if;
  end if;

  select coalesce(max(ordre), 0) + 1 into new.ordre
  from scolarite.classes
  where promotion_id = new.promotion_id and type = 'phase';

  return new;
end;
$$;

-- --- 3. Le verrou revient ---------------------------------------------------
create or replace function scolarite.exiger_phase_ouverte(p_classe_id uuid)
returns void
language plpgsql
stable
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_classe record;
begin
  select nom, cloturee_le, type into v_classe
  from scolarite.classes where id = p_classe_id;

  if v_classe.type is distinct from 'phase' then
    return;
  end if;

  if v_classe.cloturee_le is not null then
    raise exception
      'La phase « % » est clôturée : elle ne peut plus être modifiée.',
      v_classe.nom;
  end if;

  if coalesce(current_setting('scolarite.phases_d_office', true), '')
       <> 'on'
     and scolarite.phase_verrouillee(p_classe_id) then
    raise exception
      'La phase « % » n''est pas encore ouverte : clôturez d''abord la '
      'phase précédente.', v_classe.nom;
  end if;
end;
$$;

-- --- 4. Les trois phases d'une promotion ------------------------------------
create or replace function scolarite.poser_phases_d_office(p_promotion_id uuid)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_promotion record;
  v_nom text;
begin
  select p.id, p.division_id, p.nom into v_promotion
  from scolarite.promotions p where p.id = p_promotion_id;

  perform set_config('scolarite.phases_d_office', 'on', true);
  foreach v_nom in array array['FCB', 'CA1', 'CA2'] loop
    if not exists (
      select 1 from scolarite.classes c
       where c.promotion_id = p_promotion_id and c.nom = v_nom
    ) then
      insert into scolarite.classes (division_id, type, nom, promotion_id)
      values (v_promotion.division_id, 'phase', v_nom, p_promotion_id);
    end if;
  end loop;
  perform set_config('scolarite.phases_d_office', 'off', true);
end;
$$;

revoke execute on function scolarite.poser_phases_d_office(uuid) from public;

create or replace function scolarite.trg_groupe_de_la_promotion()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_code text;
begin
  select d.code into v_code
    from socle.divisions d
   where d.id = new.division_id;

  if v_code in ('formation_initiale', 'formation_specialistes') then
    perform scolarite.poser_phases_d_office(new.id);
    return new;
  end if;

  -- La Formation Continue compose ses phases ; la Division de Commandement
  -- n'a pas de promotion. Une division nouvelle garde le groupe unique du
  -- 21/12, au nom de la promotion.
  if v_code is null
     or v_code in ('formation_continue', 'commandement_logistique') then
    return new;
  end if;

  insert into scolarite.classes (division_id, type, nom, promotion_id)
  values (new.division_id, 'phase', new.nom, new.id);

  return new;
end;
$$;

-- --- 5. Les promotions existantes -------------------------------------------
-- Le groupe unique devient FCB.
update scolarite.classes c
   set nom = 'FCB'
  from scolarite.promotions p
  join socle.divisions d on d.id = p.division_id
 where c.promotion_id = p.id
   and c.type = 'phase'
   and d.code in ('formation_initiale', 'formation_specialistes')
   and (select count(*) from scolarite.classes c2
         where c2.promotion_id = p.id) = 1;

-- Puis CA1 et CA2 (ou les trois, pour une promotion qui n'en avait aucune).
do $$
declare
  v_id uuid;
begin
  for v_id in
    select p.id
      from scolarite.promotions p
      join socle.divisions d on d.id = p.division_id
     where d.code in ('formation_initiale', 'formation_specialistes')
       and (select count(*) from scolarite.classes c
             where c.promotion_id = p.id) <= 1
  loop
    perform scolarite.poser_phases_d_office(v_id);
  end loop;
end $$;

notify pgrst, 'reload schema';

-- Contrôle : promotions de ces deux divisions qui n'ont pas leurs trois
-- phases (0 attendu), et phases en attente d'ouverture (le double du nombre
-- de promotions reprises, à titre d'information).
select
  (select count(*)
     from scolarite.promotions p
     join socle.divisions d on d.id = p.division_id
    where d.code in ('formation_initiale', 'formation_specialistes')
      and (select count(*) from scolarite.classes c
            where c.promotion_id = p.id and c.type = 'phase') < 3)
    as promotions_incompletes,
  (select count(*)
     from scolarite.classes c
    where c.type = 'phase'
      and scolarite.phase_verrouillee(c.id)) as phases_en_attente;
