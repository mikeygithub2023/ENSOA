-- ============================================================================
-- Un devoir commence et finit à une HEURE, plus seulement à une date.
--
-- Demande du 11/12/2026. `date_seance` (pour un devoir : la remise aux
-- apprenants, donc le début) et `date_remise` (l'échéance, donc la fin)
-- étaient des `date` : une épreuve de 14 h à 16 h ne pouvait pas se dire.
--
-- ⚠ LA RÈGLE QUI PROTÈGE L'EXISTANT : UNE DATE SANS HEURE VAUT TOUTE LA
-- JOURNÉE. Minuit veut dire « pas d'heure » — c'est déjà la convention des
-- tâches quotidiennes (`aUneHeure` dans `taches_vue.dart`), et l'application
-- la reprend telle quelle. Sans elle, convertir « à rendre le 10/12 » en
-- « 10/12 à 00 h 00 » mettrait en retard, d'un seul coup, tous les devoirs
-- déjà donnés : ils seraient dépassés dès la première minute de leur
-- journée d'échéance.
--
-- LE FUSEAU EST ÉCRIT EN TOUTES LETTRES. `date::timestamptz` interpréterait
-- la date dans le fuseau de la SESSION, qui n'est pas le même selon qu'on
-- passe par l'API, par l'éditeur SQL ou par une tâche de fond. L'école est à
-- Africa/Abidjan (UTC+0 toute l'année, sans heure d'été) : on le dit, et la
-- conversion donne le même résultat partout.
--
-- CE QUE CETTE MIGRATION NE FAIT PAS : rendre l'échéance OPPOSABLE. Rien, ni
-- ici ni ailleurs, n'empêche aujourd'hui un élève de composer après l'heure
-- — l'écran lui dit même « composez tout de même, puis signalez-le à votre
-- instructeur ». L'heure est donc une indication plus fine, pas une barrière.
-- La rendre opposable est un autre travail, et une autre décision.
-- ============================================================================

alter table scolarite.cours
  alter column date_seance type timestamptz
    using (date_seance::timestamp at time zone 'Africa/Abidjan'),
  alter column date_remise type timestamptz
    using (date_remise::timestamp at time zone 'Africa/Abidjan');

comment on column scolarite.cours.date_seance is
  'Pour un cours ou un exercice : la séance. Pour un devoir : la remise aux '
  'apprenants, c''est-à-dire le début. Minuit signifie « sans heure ».';

comment on column scolarite.cours.date_remise is
  'L''échéance d''un devoir, c''est-à-dire la fin. Minuit signifie « sans '
  'heure » : l''élève a alors la journée entière.';

-- --- La notification dit l'heure quand il y en a une ------------------------
-- Même fonction qu'en migration 045, à ceci près que le message porte
-- désormais l'heure si le devoir en a une. `at time zone` ramène l'instant à
-- l'heure de l'école : sans lui, `to_char` écrirait l'heure du fuseau de la
-- session, et un devoir de 14 h paraîtrait à 13 h ou à 15 h selon qui lit.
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

  -- Une question orpheline ou rattachée à autre chose qu'un devoir ne
  -- concerne personne.
  if devoir.id is null or devoir.type <> 'devoir' then
    return new;
  end if;

  -- ⚠ LE DÉCLENCHEUR TIRE À CHAQUE QUESTION INSÉRÉE. Sans ce garde-fou, un
  -- QCM de vingt questions enverrait vingt notifications. Repris tel quel de
  -- la migration 045 : ne le retirez pas en réécrivant la fonction.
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
    -- Minuit veut dire « sans heure » : on n'écrit pas « à 00 h 00 », qui se
    -- lirait comme une échéance à la minute près.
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
  where a.classe_id = devoir.classe_id
    and a.profile_id is not null;

  return new;
end;
$$;

notify pgrst, 'reload schema';
