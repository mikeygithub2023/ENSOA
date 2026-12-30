-- ============================================================================
-- Un devoir se compose d'une traite, dans son délai (demande du 30/12/2026).
--
-- Trois règles, toutes tenues PAR LE SERVEUR — le téléphone n'en est que le
-- chemin rapide, jamais la garantie :
--
--   1. PAS HORS DÉLAI. Le sujet ne s'ouvre qu'entre l'heure de début et
--      l'heure de fin du devoir. Une fois la limite passée — fin du temps
--      imparti ou fin du devoir, la première des deux —, plus aucune réponse
--      n'est acceptée : la copie se ferme avec ce qui était déjà enregistré.
--      Trente secondes de battement couvrent le trajet réseau, rien de plus.
--
--   2. PAS DE REPRISE. Une copie ouverte ne se rouvre pas. Rouvrir le sujet
--      ferme la copie, avec ce qui était déjà enregistré. Seule exception :
--      dans la première minute, tant qu'aucune réponse n'est enregistrée —
--      c'est la réponse perdue d'un réseau qui hoquette, pas une reprise.
--
--   3. SORTIR, C'EST REMETTRE. L'application signale la sortie
--      (`qcm_quitter`) : la copie se ferme sur-le-champ. Si le téléphone n'a
--      pas pu le dire — application tuée, pas de réseau —, la règle 2 la
--      ferme à la tentative suivante. Un appel téléphonique, lui, ne ferme
--      rien : le téléphone le reconnaît et le signale (`qcm_signaler_appel`),
--      et l'instructeur en voit le compte.
--
-- Les réponses partent au serveur à chaque case cochée (`qcm_enregistrer`) :
-- une copie fermée d'office est notée sur ce que l'élève avait coché, et non
-- comptée blanche.
--
-- `qcm_commencer`, qu'appellent les versions 4.1.5 et antérieures de
-- l'Espace Élève, REFUSE désormais : elles ne savent ni enregistrer au fil de
-- l'eau ni signaler une sortie. L'élève est invité à installer la 4.1.6.
-- ============================================================================

-- --- 1. Ce que la copie garde de sa fermeture --------------------------------
alter table scolarite.qcm_participations
  add column if not exists motif_fermeture text
    check (motif_fermeture in ('remise', 'sortie', 'reprise', 'temps_ecoule')),
  add column if not exists appels integer not null default 0;

comment on column scolarite.qcm_participations.motif_fermeture is
  'remise : l''eleve a remis sa copie ; sortie : il a quitte l''application ; '
  'reprise : il a rouvert un sujet deja ouvert ; temps_ecoule : la limite '
  'est passee. Nul pour les copies d''avant le 30/12/2026.';

comment on column scolarite.qcm_participations.appels is
  'Appels telephoniques recus pendant la composition. Ils ne ferment pas la '
  'copie ; l''instructeur en voit le compte.';

-- --- 2. Les limites -----------------------------------------------------------
-- La fin d'un devoir. Minuit veut dire « sans heure » : le devoir court alors
-- toute la journée (même convention que `porteUneHeure`, models/cours.dart).
create or replace function scolarite.fin_du_devoir(p_devoir_id uuid)
returns timestamptz
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select case
    when c.date_remise is null then null
    when (c.date_remise at time zone 'Africa/Abidjan')::time = '00:00:00'
      then (((c.date_remise at time zone 'Africa/Abidjan')::date + 1)::timestamp)
             at time zone 'Africa/Abidjan'
    else c.date_remise
  end
  from scolarite.cours c
  where c.id = p_devoir_id;
$$;

-- L'instant où la copie cesse d'accepter des réponses : la fin du temps
-- imparti ou la fin du devoir, la première des deux. Nul : aucune limite.
create or replace function scolarite.limite_de_la_copie(p_participation uuid)
returns timestamptz
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select least(
    case when c.duree_minutes is null then null
         else p.commence_le + make_interval(mins => c.duree_minutes) end,
    scolarite.fin_du_devoir(c.id)
  )
  from scolarite.qcm_participations p
  join scolarite.cours c on c.id = p.devoir_id
  where p.id = p_participation;
$$;

-- --- 3. Clore une copie avec ce qui est déjà enregistré ----------------------
-- Réservée aux fonctions ci-dessous. Idempotente : une copie close ne bouge
-- plus.
create or replace function scolarite.clore_copie(
  p_participation uuid,
  p_motif text
)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_devoir uuid;
  v_note   integer;
  v_bareme integer;
begin
  select p.devoir_id into v_devoir
  from scolarite.qcm_participations p
  where p.id = p_participation and p.terminee_at is null
  for update;

  if v_devoir is null then
    return;
  end if;

  -- Même barème que toujours : +1 par bonne case cochée, −1 par mauvaise.
  select count(*) into v_bareme
  from scolarite.qcm_questions q
  join scolarite.qcm_propositions p on p.question_id = q.id
  where q.devoir_id = v_devoir and p.correcte;

  select coalesce(sum(case when p.correcte then 1 else -1 end), 0)
    into v_note
  from scolarite.qcm_reponses r
  join scolarite.qcm_propositions p on p.id = r.proposition_id
  where r.participation_id = p_participation;

  update scolarite.qcm_participations
    set note = v_note,
        bareme = v_bareme,
        terminee_at = now(),
        hors_delai = false,
        motif_fermeture = p_motif
    where id = p_participation;
end;
$$;

revoke execute on function scolarite.clore_copie(uuid, text)
  from public, authenticated;

-- Remplace les réponses enregistrées d'une copie.
create or replace function scolarite.ranger_reponses(
  p_participation uuid,
  p_devoir_id uuid,
  p_propositions uuid[]
)
returns void
language sql
security definer
set search_path = scolarite, socle, public
as $$
  delete from scolarite.qcm_reponses where participation_id = p_participation;

  insert into scolarite.qcm_reponses (participation_id, proposition_id)
  select p_participation, p.id
  from scolarite.qcm_propositions p
  join scolarite.qcm_questions q on q.id = p.question_id
  where q.devoir_id = p_devoir_id and p.id = any(p_propositions);
$$;

revoke execute on function scolarite.ranger_reponses(uuid, uuid, uuid[])
  from public, authenticated;

-- La copie ouverte de l'appelant pour ce devoir, close d'office si sa limite
-- est passée. Nul : rien d'ouvert.
create or replace function scolarite.ma_copie_ouverte(p_devoir_id uuid)
returns uuid
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_apprenant uuid := scolarite.mon_apprenant_pour(p_devoir_id);
  v_participation uuid;
  v_limite timestamptz;
begin
  if v_apprenant is null then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  select p.id into v_participation
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id
    and p.apprenant_id = v_apprenant
    and p.terminee_at is null;

  if v_participation is null then
    return null;
  end if;

  v_limite := scolarite.limite_de_la_copie(v_participation);
  if v_limite is not null and now() > v_limite + interval '30 seconds' then
    perform scolarite.clore_copie(v_participation, 'temps_ecoule');
    return null;
  end if;

  return v_participation;
end;
$$;

revoke execute on function scolarite.ma_copie_ouverte(uuid)
  from public, authenticated;

-- --- 4. Ouvrir le sujet --------------------------------------------------------
-- ⚠ ELLE NE LÈVE JAMAIS APRÈS AVOIR FERMÉ UNE COPIE. Une exception défait
-- tout ce que la fonction a écrit : la fermeture serait annulée et l'élève
-- pourrait rouvrir indéfiniment. L'issue se dit donc dans `etat` :
--   ouvert          la copie est ouverte, le chronomètre court ;
--   deja_remis      la copie est close ;
--   pas_encore      le devoir n'est pas encore ouvert ;
--   echeance_passee le devoir est clos, la copie n'a jamais été ouverte ;
--   temps_ecoule    la limite est passée, la copie vient d'être close ;
--   ferme_reprise   la copie avait déjà été ouverte : elle vient d'être close.
create or replace function scolarite.qcm_ouvrir(p_devoir_id uuid)
returns table (
  etat text,
  demarre_a timestamptz,
  secondes_restantes integer,
  debut timestamptz
)
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_apprenant uuid;
  v_participation uuid;
  v_debut timestamptz;
  v_termine timestamptz;
  v_seance timestamptz;
  v_fin timestamptz;
  v_limite timestamptz;
begin
  v_apprenant := scolarite.mon_apprenant_pour(p_devoir_id);

  select c.date_seance into v_seance
  from scolarite.cours c
  where c.id = p_devoir_id and c.type = 'devoir';

  if v_apprenant is null or not found then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  v_fin := scolarite.fin_du_devoir(p_devoir_id);

  select p.id, p.commence_le, p.terminee_at
    into v_participation, v_debut, v_termine
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id and p.apprenant_id = v_apprenant;

  if v_termine is not null then
    return query select 'deja_remis'::text, v_debut, null::integer, v_seance;
    return;
  end if;

  if v_participation is not null then
    v_limite := scolarite.limite_de_la_copie(v_participation);

    if v_limite is not null and now() > v_limite + interval '30 seconds' then
      perform scolarite.clore_copie(v_participation, 'temps_ecoule');
      return query select 'temps_ecoule'::text, v_debut, null::integer, v_seance;
      return;
    end if;

    -- La réponse perdue d'un réseau qui hoquette : l'élève n'a encore rien
    -- coché, et la copie a moins d'une minute.
    if now() - v_debut > interval '1 minute'
       or exists (
         select 1 from scolarite.qcm_reponses r
         where r.participation_id = v_participation
       ) then
      perform scolarite.clore_copie(v_participation, 'reprise');
      return query select 'ferme_reprise'::text, v_debut, null::integer, v_seance;
      return;
    end if;
  else
    -- Minuit veut dire « sans heure » : le devoir est ouvert dès le début de
    -- sa journée.
    if v_seance is not null and now() < v_seance then
      return query select 'pas_encore'::text, null::timestamptz, null::integer, v_seance;
      return;
    end if;

    if v_fin is not null and now() >= v_fin then
      return query select 'echeance_passee'::text, null::timestamptz, null::integer, v_seance;
      return;
    end if;

    insert into scolarite.qcm_participations (devoir_id, apprenant_id, commence_le)
    values (p_devoir_id, v_apprenant, now())
    returning id, commence_le into v_participation, v_debut;

    v_limite := scolarite.limite_de_la_copie(v_participation);
  end if;

  return query select
    'ouvert'::text,
    v_debut,
    case when v_limite is null then null::integer
         else greatest(0, floor(extract(epoch from (v_limite - now())))::integer)
    end,
    v_seance;
end;
$$;

revoke execute on function scolarite.qcm_ouvrir(uuid) from public;
grant execute on function scolarite.qcm_ouvrir(uuid) to authenticated;

-- --- 5. Enregistrer au fil de l'eau --------------------------------------------
-- Rend vrai tant que la copie est ouverte ; faux quand elle est close — par
-- le temps, ou parce qu'elle l'était déjà. Le téléphone en déduit qu'il faut
-- cesser de composer.
create or replace function scolarite.qcm_enregistrer(
  p_devoir_id uuid,
  p_propositions uuid[]
)
returns boolean
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_participation uuid := scolarite.ma_copie_ouverte(p_devoir_id);
begin
  if v_participation is null then
    return false;
  end if;

  perform scolarite.ranger_reponses(v_participation, p_devoir_id, p_propositions);
  return true;
end;
$$;

revoke execute on function scolarite.qcm_enregistrer(uuid, uuid[]) from public;
grant execute on function scolarite.qcm_enregistrer(uuid, uuid[]) to authenticated;

-- --- 6. Quitter : la copie part avec ce qu'elle porte ---------------------------
-- Idempotente : le téléphone la rejoue quand il doute qu'elle soit passée.
create or replace function scolarite.qcm_quitter(
  p_devoir_id uuid,
  p_propositions uuid[]
)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_participation uuid := scolarite.ma_copie_ouverte(p_devoir_id);
begin
  if v_participation is null then
    return;
  end if;

  perform scolarite.ranger_reponses(v_participation, p_devoir_id, p_propositions);
  perform scolarite.clore_copie(v_participation, 'sortie');
end;
$$;

revoke execute on function scolarite.qcm_quitter(uuid, uuid[]) from public;
grant execute on function scolarite.qcm_quitter(uuid, uuid[]) to authenticated;

-- Un appel reçu pendant la composition : il ne ferme rien, il se compte.
create or replace function scolarite.qcm_signaler_appel(p_devoir_id uuid)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_participation uuid := scolarite.ma_copie_ouverte(p_devoir_id);
begin
  if v_participation is not null then
    update scolarite.qcm_participations
      set appels = appels + 1
      where id = v_participation;
  end if;
end;
$$;

revoke execute on function scolarite.qcm_signaler_appel(uuid) from public;
grant execute on function scolarite.qcm_signaler_appel(uuid) to authenticated;

-- --- 7. Remettre ---------------------------------------------------------------
-- Même signature qu'avant. Passé la limite, les réponses envoyées ne sont
-- plus prises : la copie se ferme sur ce qui était enregistré.
create or replace function scolarite.qcm_remettre(
  p_devoir_id uuid,
  p_propositions uuid[]
)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_participation uuid := scolarite.ma_copie_ouverte(p_devoir_id);
begin
  if v_participation is null then
    -- Close par le temps à l'instant, ou déjà close : rien à prendre.
    return;
  end if;

  perform scolarite.ranger_reponses(v_participation, p_devoir_id, p_propositions);
  perform scolarite.clore_copie(v_participation, 'remise');
end;
$$;

-- --- 8. Les anciennes versions de l'application -----------------------------
create or replace function scolarite.qcm_commencer(p_devoir_id uuid)
returns table (demarre_a timestamptz, secondes_restantes integer)
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
begin
  raise exception 'Installez la version 4.1.6 de l''Espace Élève pour composer ce devoir.';
end;
$$;

-- --- 9. Les copies que personne ne fermera ----------------------------------
-- L'élève qui ne revient jamais laisse une copie ouverte. L'instructeur la
-- ferme en ouvrant les résultats : celles dont la limite est passée partent
-- en « temps écoulé ». Une copie sans limite reste ouverte : il n'y a rien à
-- quoi la mesurer.
create or replace function scolarite.qcm_clore_les_copies_echues(p_devoir_id uuid)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v record;
  v_limite timestamptz;
begin
  if not scolarite.peut_gerer_le_cours(p_devoir_id) then
    return;
  end if;

  for v in
    select p.id from scolarite.qcm_participations p
    where p.devoir_id = p_devoir_id and p.terminee_at is null
  loop
    v_limite := scolarite.limite_de_la_copie(v.id);
    if v_limite is not null and now() > v_limite + interval '30 seconds' then
      perform scolarite.clore_copie(v.id, 'temps_ecoule');
    end if;
  end loop;
end;
$$;

revoke execute on function scolarite.qcm_clore_les_copies_echues(uuid) from public;
grant execute on function scolarite.qcm_clore_les_copies_echues(uuid) to authenticated;

-- --- 10. Le sujet ne se lit que copie ouverte --------------------------------
-- Sans cela, le sujet se lirait avant l'heure ou après la fermeture, par un
-- appel direct à la base : la règle n'aurait rien fermé.
create or replace function scolarite.qcm_sujet(p_devoir_id uuid)
returns table (
  question_id uuid,
  question_ordre integer,
  enonce text,
  proposition_id uuid,
  proposition_ordre integer,
  texte text
)
language sql
security definer
set search_path = scolarite, socle, public
as $$
  with moi as (
    select a.id
    from scolarite.apprenants a
    where a.id = scolarite.mon_apprenant_pour(p_devoir_id)
      and exists (
        select 1 from scolarite.qcm_participations p
        where p.devoir_id = p_devoir_id
          and p.apprenant_id = a.id
          and p.terminee_at is null
      )
  ),
  questions as (
    select
      q.id,
      q.enonce,
      (row_number() over (order by md5(moi.id::text || q.id::text)) - 1)
        ::integer as rang
    from scolarite.qcm_questions q
    cross join moi
    where q.devoir_id = p_devoir_id
  ),
  propositions as (
    select
      p.question_id,
      p.id,
      p.texte,
      (row_number() over (
        partition by p.question_id
        order by md5(moi.id::text || p.id::text)
      ) - 1)::integer as rang
    from scolarite.qcm_propositions p
    join scolarite.qcm_questions q on q.id = p.question_id
    cross join moi
    where q.devoir_id = p_devoir_id
  )
  select q.id, q.rang, q.enonce, p.id, p.rang, p.texte
  from questions q
  join propositions p on p.question_id = q.id
  order by q.rang, p.rang;
$$;

notify pgrst, 'reload schema';

-- Vérification : les sept fonctions sont là. Attendu : 7.
select count(*) as fonctions
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'scolarite'
  and p.proname in (
    'qcm_ouvrir', 'qcm_enregistrer', 'qcm_quitter', 'qcm_signaler_appel',
    'qcm_remettre', 'qcm_clore_les_copies_echues', 'clore_copie'
  );
