-- ============================================================================
-- Une activité dure plusieurs jours ; une tâche se confie à plusieurs.
--
-- 1. LA PLAGE DE DATES. Une activité se tenait sur un instant unique. Une
--    revue d'effectifs, un stage, une permission de détente durent plusieurs
--    jours : `date_fin` les dit. Elle reste nulle pour ce qui tient sur une
--    seule date — la quasi-totalité de l'existant.
--
-- 2. PLUSIEURS DESTINATAIRES POUR UNE SEULE TÂCHE. Jusqu'ici une tâche allait
--    à un service, ou à UNE personne. Elle va désormais à plusieurs, et reste
--    UNE SEULE TÂCHE : le premier qui la déclare faite la ferme pour tout le
--    monde, et c'est lui que `terminee_par` retient. Choix du commandement du
--    10/12/2026, préféré à une ligne par personne.
--
--    Les destinataires sont un TABLEAU sur la tâche, et non une table à part.
--    Ce n'est pas de la paresse : une table à part devrait être lue par les
--    politiques de `tache_activite`, qui elles-mêmes la liraient — Postgres
--    refuse ce genre de boucle (« infinite recursion detected in policy »).
--    Un tableau se lit dans la politique sans rien interroger.
--
--    `assigne_a` et `assigne_nom` SURVIVENT, et valent désormais « le premier
--    destinataire ». Le déclencheur les tient à jour. Rien de ce qui les lit
--    ne casse, et une version plus ancienne de l'application reste servie.
-- ============================================================================

-- --- 1. La plage de dates ---------------------------------------------------
alter table logistique.activite
  add column if not exists date_fin timestamptz;

comment on column logistique.activite.date_fin is
  'Fin de l''activité, quand elle dure plus d''un instant. Nulle pour une '
  'activité qui tient sur sa seule date de début.';

alter table logistique.activite
  drop constraint if exists activite_plage_coherente;
alter table logistique.activite
  add constraint activite_plage_coherente
  check (date_fin is null or date_fin >= date_activite);

-- --- 2. Les destinataires d'une tâche ---------------------------------------
alter table logistique.tache_activite
  add column if not exists assignes uuid[] not null default '{}',
  -- Les noms sont recopiés par le déclencheur, comme l'était `assigne_nom` :
  -- un chef de service n'a pas le droit de lire toutes les fiches, mais il
  -- doit lire le nom de qui fait la tâche. Gardés aussi quand un compte
  -- disparaît — la tâche dit encore à qui elle allait.
  add column if not exists assignes_noms text[] not null default '{}';

comment on column logistique.tache_activite.assignes is
  'Les comptes à qui la tâche est confiée, dans l''ordre où ils ont été '
  'choisis. Le premier est recopié dans `assigne_a`.';

-- Les tâches déjà confiées à une personne rejoignent le tableau.
update logistique.tache_activite
   set assignes = array[assigne_a],
       assignes_noms = array[assigne_nom]
 where assigne_a is not null
   and cardinality(assignes) = 0;

create index if not exists tache_activite_assignes_idx
  on logistique.tache_activite using gin (assignes);

-- Au plus un service ; et un destinataire au moins, service ou personne.
alter table logistique.tache_activite
  drop constraint if exists tache_activite_destinataire_unique;
alter table logistique.tache_activite
  add constraint tache_activite_destinataire_unique check (
    (acteur is not null)::int + (profil_personnalise_id is not null)::int <= 1
    and (
      acteur is not null
      or profil_personnalise_id is not null
      or cardinality(assignes) > 0
      or assigne_nom <> ''
    )
  );

-- --- Ce que l'application ne décide pas -------------------------------------
create or replace function logistique.preparer_tache_activite()
returns trigger
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_compte        uuid;
  v_propres       uuid[];
  v_anciens_ids   uuid[] := '{}';
  v_anciens_noms  text[] := '{}';
  v_ancien_acteur text;
  v_ancien_profil uuid;
  v_a_verifier    boolean;
begin
  -- ⚠ ON NE LIT `old` QUE DANS CETTE BRANCHE. À l'insertion, `old` n'est
  -- pas assigné : PL/pgSQL lève une erreur dès qu'on en lit un champ, et
  -- le `or` d'une expression SQL ne garantit pas d'évaluer de gauche à
  -- droite. Tout ce qui suit ne travaille donc que sur des variables.
  if tg_op = 'UPDATE' then
    v_anciens_ids   := coalesce(old.assignes, '{}');
    v_anciens_noms  := coalesce(old.assignes_noms, '{}');
    v_ancien_acteur := old.acteur;
    v_ancien_profil := old.profil_personnalise_id;
  end if;

  -- Une version plus ancienne de l'application n'envoie que `assigne_a`.
  -- On la rattrape plutôt que de perdre son destinataire.
  if cardinality(coalesce(new.assignes, '{}')) = 0 and new.assigne_a is not null
  then
    new.assignes := array[new.assigne_a];
  end if;

  -- Sans nuls ni doublons, et dans l'ordre où ils ont été choisis : le
  -- premier nommé reste le premier.
  select coalesce(array_agg(u.x order by u.ord), '{}')
    into v_propres
    from (
      select x, min(ord) as ord
        from unnest(coalesce(new.assignes, '{}')) with ordinality as t(x, ord)
       where x is not null
       group by x
    ) u;

  v_a_verifier := tg_op = 'INSERT'
    or v_propres is distinct from v_anciens_ids
    or new.acteur is distinct from v_ancien_acteur
    or new.profil_personnalise_id is distinct from v_ancien_profil;

  if v_a_verifier then
    foreach v_compte in array v_propres loop
      if not exists (
        select 1 from socle.profiles where id = v_compte and actif
      ) then
        raise exception 'Une des personnes choisies n''a plus de compte actif.'
          using errcode = 'check_violation';
      end if;
      if (new.acteur is not null or new.profil_personnalise_id is not null)
         and not logistique.est_du_service(
           v_compte, new.acteur, new.profil_personnalise_id)
      then
        raise exception
          'Une des personnes choisies n''appartient pas au service choisi.'
          using errcode = 'check_violation';
      end if;
    end loop;
  end if;

  new.assignes := v_propres;

  -- Le nom vient de la fiche ; si le compte a disparu, celui qui était déjà
  -- écrit prend le relais, retrouvé par l'identifiant et non par la place.
  select coalesce(array_agg(
           coalesce(
             nullif(trim(coalesce(p.grade || ' ', '')
                         || coalesce(p.nom, '') || ' '
                         || coalesce(p.prenom, '')), ''),
             (select a.nom
                from unnest(v_anciens_ids, v_anciens_noms) as a(id, nom)
               where a.id = u.x
               limit 1),
             ''
           ) order by u.ord), '{}')
    into new.assignes_noms
    from unnest(v_propres) with ordinality as u(x, ord)
    left join socle.profiles p on p.id = u.x;

  -- Le premier destinataire, pour tout ce qui lit encore une seule personne.
  if cardinality(v_propres) > 0 then
    new.assigne_a   := v_propres[1];
    new.assigne_nom := coalesce(new.assignes_noms[1], '');
  else
    new.assigne_a := null;
    -- Seule exception : le compte d'une tâche confiée à une personne seule a
    -- disparu. Son nom reste, sans quoi la tâche ne dirait plus à qui elle
    -- allait.
    if tg_op = 'INSERT'
       or new.acteur is not null
       or new.profil_personnalise_id is not null then
      new.assigne_nom := '';
    end if;
  end if;

  return new;
end $$;

drop trigger if exists preparer_tache_activite on logistique.tache_activite;
create trigger preparer_tache_activite
before insert or update on logistique.tache_activite
for each row execute function logistique.preparer_tache_activite();

-- --- Qui est prévenu --------------------------------------------------------
-- L'ancienne forme prenait UNE personne. La garder à côté de la nouvelle
-- rendrait tout appel avec un troisième argument nul ambigu : on la retire.
drop function if exists logistique.destinataires_de_la_tache(text, uuid, uuid);

create or replace function logistique.destinataires_de_la_tache(
  p_acteur text,
  p_profil_personnalise_id uuid,
  p_assignes uuid[]
)
returns setof uuid
language sql
security definer
stable
set search_path = logistique, socle, public
as $$
  -- Des personnes nommées : elles seules. Sinon, tout le service.
  select x
    from unnest(coalesce(p_assignes, '{}')) x
  union
  select d
    from logistique.destinataires_de_la_tache(
           p_acteur, p_profil_personnalise_id) d
   where cardinality(coalesce(p_assignes, '{}')) = 0;
$$;

create or replace function logistique.notifier_tache_assignee()
returns trigger
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare v_titre text;
begin
  select titre into v_titre
  from logistique.activite where id = new.activite_id;

  perform socle.notifier(
    array(
      select logistique.destinataires_de_la_tache(
        new.acteur, new.profil_personnalise_id, new.assignes)
    ),
    'activite',
    'Nouvelle tâche assignée',
    coalesce(v_titre || ' — ', '') || new.description
  );
  return new;
end $$;

create or replace function logistique.notifier_statut_tache()
returns trigger
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_titre   text;
  v_nouveaux uuid[];
begin
  select titre into v_titre
  from logistique.activite where id = new.activite_id;

  -- Une tâche élargie ou redonnée : les nouveaux venus l'apprennent, et eux
  -- seuls. Ceux qui l'avaient déjà ont été prévenus en leur temps.
  if new.statut = 'a_faire' then
    select coalesce(array_agg(x), '{}') into v_nouveaux
      from unnest(coalesce(new.assignes, '{}')) x
     where not (x = any(coalesce(old.assignes, '{}')));

    if cardinality(v_nouveaux) > 0 then
      perform socle.notifier(
        v_nouveaux,
        'activite',
        'Nouvelle tâche assignée',
        coalesce(v_titre || ' — ', '') || new.description
      );
    end if;
  end if;

  if new.statut = old.statut then
    return new;
  end if;

  if new.statut = 'terminee' then
    -- C'est l'Officier Adjoint qui valide : lui seul a besoin de le savoir.
    perform socle.notifier(
      array(select socle.par_role_logistique('officier_adjoint')),
      'activite',
      'Tâche terminée — à valider',
      coalesce(v_titre || ' — ', '') || new.description
    );
  elsif new.statut = 'validee' then
    perform socle.notifier(
      array(
        select logistique.destinataires_de_la_tache(
          new.acteur, new.profil_personnalise_id, new.assignes)
      ),
      'activite',
      'Tâche validée',
      coalesce(v_titre || ' — ', '') || new.description
    );
  end if;
  return new;
end $$;

create or replace function logistique.notifier_activite_supprimee()
returns trigger
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
begin
  perform socle.notifier(
    array(
      select distinct d
      from logistique.tache_activite t,
        lateral logistique.destinataires_de_la_tache(
          t.acteur, t.profil_personnalise_id, t.assignes) d
      where t.activite_id = old.id
        and t.statut in ('a_faire', 'terminee')
    ),
    'activite',
    'Activité supprimée',
    old.titre || ' — ses tâches sont retirées.'
  );
  return old;
end $$;

-- --- Ce que les personnes désignées voient et font --------------------------
-- Les politiques permissives s'additionnent : celles des services restent,
-- et celle du destinataire unique est désormais couverte par celles-ci.
drop policy if exists "tache select assignes" on logistique.tache_activite;
create policy "tache select assignes" on logistique.tache_activite
  for select to authenticated using (auth.uid() = any(assignes));

-- Ils déclarent la tâche faite ; ils ne peuvent pas la donner à un autre.
drop policy if exists "tache update assignes" on logistique.tache_activite;
create policy "tache update assignes" on logistique.tache_activite
  for update to authenticated
  using (auth.uid() = any(assignes))
  with check (auth.uid() = any(assignes));
