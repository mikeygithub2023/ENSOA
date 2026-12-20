-- Migration : une promotion porte son groupe sans le dire.
--
-- Demande de l'école du 21 décembre 2026 : « les promotions n'ont pas de
-- groupes ». Hors Formation Continue, une promotion ne se découpe plus
-- (migration du 20/12) ; le groupe unique qui restait n'était qu'un détail
-- technique, et pourtant il fallait le créer à la main dans Instruction ›
-- Matières avant de pouvoir inscrire un seul élève. La 36e promotion de la
-- Formation Initiale en est restée bloquée.
--
-- ---------------------------------------------------------------------------
-- POURQUOI LE GROUPE RESTE EN BASE
--
--   `scolarite.classes` porte tout le dossier de l'école : l'inscription de
--   l'élève, les matières affectées, les contrôles et leurs notes, les
--   absences, les permissions, les consultations, les cours, les locaux
--   disciplinaires. L'effacer emporterait tout cela ; l'utilisateur a choisi
--   de le rendre invisible, non de l'effacer. Rien n'est supprimé ici.
--
-- CE QUE FAIT LA MIGRATION
--
--   1. Toute promotion créée hors Formation Continue reçoit aussitôt son
--      groupe, du même nom qu'elle.
--   2. Les promotions existantes qui n'en ont pas le reçoivent.
--   3. Celles qui n'en ont qu'un le voient renommé comme elles (« FCB » de
--      la 37e devient « 37ème promotion ») : partout où l'écran nomme le
--      groupe d'un élève, il nomme donc sa promotion. Une promotion de ces
--      divisions déjà découpée en plusieurs phases n'est pas touchée : ses
--      phases ont un sens, et ses bulletins se lisent par elles.
--
-- La liste des divisions qui découpent reste écrite dans
-- `trg_une_seule_phase_hors_decoupage` et dans `division.dart` ; le même
-- test (code nul ou formation_continue) est repris ici. La Division de
-- Commandement n'a pas de promotion : elle n'est pas concernée.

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

  if v_code is null
     or v_code in ('formation_continue', 'commandement_logistique') then
    return new;
  end if;

  insert into scolarite.classes (division_id, type, nom, promotion_id)
  values (new.division_id, 'phase', new.nom, new.id);

  return new;
end;
$$;

drop trigger if exists groupe_de_la_promotion on scolarite.promotions;
create trigger groupe_de_la_promotion
  after insert on scolarite.promotions
  for each row execute function scolarite.trg_groupe_de_la_promotion();

-- Le renommage suit la promotion : une promotion renommée renomme son
-- groupe unique, sans quoi l'écran garderait l'ancien nom.
create or replace function scolarite.trg_groupe_suit_sa_promotion()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
begin
  if new.nom is distinct from old.nom
     and (select count(*) from scolarite.classes c
           where c.promotion_id = new.id) = 1 then
    update scolarite.classes
       set nom = new.nom
     where promotion_id = new.id
       and nom = old.nom;
  end if;
  return new;
end;
$$;

drop trigger if exists groupe_suit_sa_promotion on scolarite.promotions;
create trigger groupe_suit_sa_promotion
  after update of nom on scolarite.promotions
  for each row execute function scolarite.trg_groupe_suit_sa_promotion();

-- 2. Les promotions sans groupe le reçoivent.
insert into scolarite.classes (division_id, type, nom, promotion_id)
select p.division_id, 'phase', p.nom, p.id
  from scolarite.promotions p
  join socle.divisions d on d.id = p.division_id
 where d.code not in ('formation_continue', 'commandement_logistique')
   and not exists (
     select 1 from scolarite.classes c where c.promotion_id = p.id
   );

-- 3. Le groupe unique prend le nom de sa promotion.
update scolarite.classes c
   set nom = p.nom
  from scolarite.promotions p
  join socle.divisions d on d.id = p.division_id
 where c.promotion_id = p.id
   and d.code not in ('formation_continue', 'commandement_logistique')
   and c.nom <> p.nom
   and (select count(*) from scolarite.classes c2
         where c2.promotion_id = p.id) = 1;

notify pgrst, 'reload schema';

-- Contrôle : aucune promotion de ces divisions sans groupe (0 attendu), et
-- les groupes uniques qui ne portent pas le nom de leur promotion (0).
select
  (select count(*)
     from scolarite.promotions p
     join socle.divisions d on d.id = p.division_id
    where d.code not in ('formation_continue', 'commandement_logistique')
      and not exists (select 1 from scolarite.classes c
                       where c.promotion_id = p.id)) as promotions_sans_groupe,
  (select count(*)
     from scolarite.classes c
     join scolarite.promotions p on p.id = c.promotion_id
     join socle.divisions d on d.id = p.division_id
    where d.code not in ('formation_continue', 'commandement_logistique')
      and c.nom <> p.nom
      and (select count(*) from scolarite.classes c2
            where c2.promotion_id = p.id) = 1) as groupes_mal_nommes;
