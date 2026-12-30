-- ============================================================================
-- Les notifications de devoir vont aux élèves seuls (demande du 30/12/2026).
--
-- Le Commandant de l'école a reçu « Nouveau devoir » : son compte est
-- rattaché à une fiche d'élève de la promotion. La notification suit
-- désormais le RÔLE du compte, pas seulement la fiche.
-- ============================================================================

create or replace function scolarite.notify_eleves_on_devoir()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  devoir      scolarite.cours%rowtype;
  matiere_nom text;
  quand_local timestamp;
  quand_texte text;
begin
  select * into devoir from scolarite.cours where id = new.devoir_id;

  if devoir.id is null or devoir.type <> 'devoir' then
    return new;
  end if;

  -- ⚠ LE DÉCLENCHEUR TIRE À CHAQUE QUESTION INSÉRÉE. Sans ce garde-fou, un
  -- QCM de vingt questions enverrait vingt notifications. Ne le retirez pas
  -- en réécrivant la fonction.
  if exists (
    select 1 from socle.notifications n where n.cours_id = devoir.id
  ) then
    return new;
  end if;

  select m.nom into matiere_nom
  from scolarite.matieres m where m.id = devoir.matiere_id;

  if devoir.date_remise is not null then
    quand_local := devoir.date_remise at time zone 'Africa/Abidjan';
    quand_texte := to_char(quand_local, 'DD/MM/YYYY');
    -- Minuit veut dire « sans heure ».
    if quand_local::time <> '00:00:00' then
      quand_texte := quand_texte || ' à ' || to_char(quand_local, 'HH24"h"MI');
    end if;
  end if;

  insert into socle.notifications (
    profile_id, type, title, message, cours_id
  )
  select
    a.profile_id,
    'devoir',
    'Nouveau devoir',
    'Le devoir « ' || devoir.titre || ' »'
      || coalesce(' (' || matiere_nom || ')', '')
      || ' vous a été donné'
      || coalesce(', à composer avant le ' || quand_texte, '')
      || '.',
    devoir.id
  from scolarite.apprenants a
  -- Les élèves et stagiaires seuls : un compte de cadre rattaché par erreur
  -- à une fiche d'élève ne reçoit pas les devoirs de la promotion.
  join socle.profiles pr
    on pr.id = a.profile_id
   and pr.role = 'eleve_stagiaire'
   and pr.actif
  where a.statut = 'actif'
    and (
      (devoir.promotion_id is not null and a.promotion_id = devoir.promotion_id)
      or (devoir.promotion_id is null and a.classe_id = devoir.classe_id)
    );

  return new;
end;
$$;

notify pgrst, 'reload schema';

-- Les notifications de devoir déjà reçues par un cadre, retirées.
delete from socle.notifications n
using socle.profiles pr
where pr.id = n.profile_id
  and n.type = 'devoir'
  and pr.role <> 'eleve_stagiaire';

-- Vérification (le SQL Editor ne montre que ce dernier résultat) :
--   devoirs_chez_un_cadre — attendu 0 ;
--   comptes_de_cadre_sur_une_fiche — la cause : un compte de cadre rattaché
--   à une fiche d'élève. À corriger dans la fiche, pas ici.
select
  (select count(*)
     from socle.notifications n
     join socle.profiles pr on pr.id = n.profile_id
     where n.type = 'devoir' and pr.role <> 'eleve_stagiaire')
    as devoirs_chez_un_cadre,
  (select string_agg(
            pr.prenom || ' ' || pr.nom || ' (' || pr.role || ') sur la fiche de '
              || a.prenom || ' ' || a.nom,
            ' ; ')
     from scolarite.apprenants a
     join socle.profiles pr on pr.id = a.profile_id
     where pr.role <> 'eleve_stagiaire')
    as comptes_de_cadre_sur_une_fiche;
