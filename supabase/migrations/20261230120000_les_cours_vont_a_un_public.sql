-- ============================================================================
-- Les cours vont à un public, les exercices et les devoirs à une promotion
-- (demande de l'école, 30/12/2026).
--
-- Jusqu'ici, toute ressource pédagogique se déposait dans UNE phase ou UN
-- stage (`classe_id`), et seuls ses élèves la voyaient. La règle change :
--
--   COURS — déposé pour l'un des six publics :
--     esoa_s        les élèves de la Formation Initiale et des Spécialistes
--                   dont l'accès est actif ;
--     modules_armes les stagiaires de la Formation Continue dont le stage
--                   n'est ni CA1, ni CA2, ni BA1, ni BA2 ;
--     ca1 … ba2     les stagiaires de la Formation Continue dont le stage
--                   porte ce nom.
--   EXERCICE, DEVOIR — déposé pour une PROMOTION de la Formation Initiale
--     ou des Spécialistes ; la phase ne compte plus.
--
-- Qui dépose : l'encadrement de la Formation Initiale et des Spécialistes
-- pour ESOA/S et pour leurs promotions ; celui de la Formation Continue pour
-- ses cinq publics ; l'administrateur partout.
--
-- Les ressources déjà déposées sont classées d'office : un cours de phase va
-- à ESOA/S, un cours de stage au public de son stage, un exercice ou un
-- devoir à la promotion de sa phase. Seuls les exercices et devoirs d'un
-- stage de la Formation Continue, qui n'ont pas de promotion, gardent leur
-- stage : ils restent lisibles par ses stagiaires.
-- ============================================================================

-- --- 1. Les colonnes --------------------------------------------------------
alter table scolarite.cours
  add column if not exists public text
    check (public in ('esoa_s', 'modules_armes', 'ca1', 'ca2', 'ba1', 'ba2')),
  add column if not exists promotion_id uuid
    references scolarite.promotions (id) on delete cascade;

alter table scolarite.cours alter column classe_id drop not null;

create index if not exists cours_public_idx on scolarite.cours (public);
create index if not exists cours_promotion_idx on scolarite.cours (promotion_id);

-- --- 2. Le public d'un stage, d'après son nom -------------------------------
-- « CA1 », « Stage CA 1 », « ba-2 2026 » : le nom porte CA ou BA suivi de 1
-- ou 2, détaché du reste. Tout autre stage relève des modules armes. Le
-- pendant Dart est `publicDuStage` (models/cours.dart) : changer l'un, c'est
-- changer l'autre.
create or replace function scolarite.public_du_stage(p_nom text)
returns text
language sql
immutable
as $$
  select case
    when m is null then 'modules_armes'
    else lower(m[1]) || m[2]
  end
  from (
    select regexp_match(
      coalesce(p_nom, ''),
      '(?:^|[^[:alnum:]])(CA|BA)[[:space:]-]*([12])(?:$|[^[:alnum:]])',
      'i'
    ) as m
  ) s;
$$;

grant execute on function scolarite.public_du_stage(text) to authenticated;

-- --- 3. Reprise de l'existant -----------------------------------------------
-- Une phase close refuse toute écriture sur ses ressources : le classement
-- d'office doit pourtant les toucher toutes.
alter table scolarite.cours disable trigger phase_ouverte;

update scolarite.cours co
set public = case
      when d.code in ('formation_initiale', 'formation_specialistes')
        then 'esoa_s'
      else scolarite.public_du_stage(c.nom)
    end,
    classe_id = null
from scolarite.classes c
join socle.divisions d on d.id = c.division_id
where co.classe_id = c.id
  and co.type = 'cours'
  and d.code in ('formation_initiale', 'formation_specialistes', 'formation_continue');

update scolarite.cours co
set promotion_id = c.promotion_id,
    classe_id = null
from scolarite.classes c
where co.classe_id = c.id
  and co.type <> 'cours'
  and c.promotion_id is not null;

alter table scolarite.cours enable trigger phase_ouverte;

-- Désormais : un cours a un public, un exercice ou un devoir une promotion.
-- `not valid` tolère les exercices et devoirs de stage gardés ci-dessus ;
-- toute ressource nouvelle, elle, doit s'y conformer.
alter table scolarite.cours drop constraint if exists cours_public_ou_promotion;
alter table scolarite.cours
  add constraint cours_public_ou_promotion check (
    (type = 'cours' and public is not null and promotion_id is null)
    or (type <> 'cours' and public is null and promotion_id is not null)
  ) not valid;

-- --- 4. À qui va une ressource ----------------------------------------------
-- Les publics de l'appelant, s'il est élève ou stagiaire avec un accès
-- actif : compte ouvert, non suspendu, et inscription en cours.
create or replace function scolarite.mes_publics()
returns setof text
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select case
    when d.code in ('formation_initiale', 'formation_specialistes')
      then 'esoa_s'
    when d.code = 'formation_continue' and c.type = 'stage'
      then scolarite.public_du_stage(c.nom)
  end
  from scolarite.apprenants a
  join socle.profiles p on p.id = a.profile_id and p.actif
  join socle.divisions d on d.id = a.division_id
  left join scolarite.classes c on c.id = a.classe_id
  where a.profile_id = auth.uid()
    and a.statut = 'actif';
$$;

grant execute on function scolarite.mes_publics() to authenticated;

-- L'élève à qui la ressource est destinée, s'il s'agit de l'appelant. C'est
-- le cloisonnement des fonctions du QCM, qui contournent RLS.
create or replace function scolarite.mon_apprenant_pour(p_cours_id uuid)
returns uuid
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select a.id
  from scolarite.cours co
  join scolarite.apprenants a on a.profile_id = auth.uid()
  where co.id = p_cours_id
    and (
      (co.public is not null
         and co.public in (select scolarite.mes_publics()))
      or (co.promotion_id is not null and a.promotion_id = co.promotion_id)
      or (co.public is null and co.promotion_id is null
            and co.classe_id = a.classe_id)
    )
  order by (a.statut = 'actif') desc
  limit 1;
$$;

grant execute on function scolarite.mon_apprenant_pour(uuid) to authenticated;

-- --- 5. Qui gère une ressource ----------------------------------------------
-- Un public relève de l'encadrement des divisions qu'il dessert.
create or replace function scolarite.gere_le_public(p_public text)
returns boolean
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select socle.est_administrateur()
    or exists (
      select 1
      from socle.divisions d
      where d.code = any (
          case when p_public = 'esoa_s'
            then array['formation_initiale', 'formation_specialistes']
            else array['formation_continue']
          end)
        and (
          (socle.current_role() in ('chef_division', 'instructeur')
             and d.id = socle.current_division())
          or (socle.current_role() in ('commandant_promotion', 'commandant_brigade')
             and exists (
               select 1 from scolarite.promotions pr
               where pr.id = socle.current_promotion()
                 and pr.division_id = d.id))
        )
    );
$$;

grant execute on function scolarite.gere_le_public(text) to authenticated;

-- Une promotion relève de l'encadrement de sa division, et de ses
-- commandants.
create or replace function scolarite.gere_la_promotion(p_promotion_id uuid)
returns boolean
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select socle.est_administrateur()
    or exists (
      select 1
      from scolarite.promotions pr
      where pr.id = p_promotion_id
        and (
          (socle.current_role() in ('chef_division', 'instructeur')
             and pr.division_id = socle.current_division())
          or (socle.current_role() in ('commandant_promotion', 'commandant_brigade')
             and pr.id = socle.current_promotion())
        )
    );
$$;

grant execute on function scolarite.gere_la_promotion(uuid) to authenticated;

-- La règle d'une ligne : son public, sinon sa promotion, sinon — exercices
-- et devoirs de stage d'avant — son stage.
create or replace function scolarite.gere_la_ressource(
  p_public text,
  p_promotion_id uuid,
  p_classe_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = scolarite, socle, public
as $$
  select case
    when p_public is not null then scolarite.gere_le_public(p_public)
    when p_promotion_id is not null then scolarite.gere_la_promotion(p_promotion_id)
    else socle.est_administrateur()
      or scolarite.commande_la_phase(p_classe_id)
      or exists (
        select 1 from scolarite.classes c
        where c.id = p_classe_id
          and socle.current_role() in ('chef_division', 'instructeur')
          and c.division_id = socle.current_division())
  end;
$$;

grant execute on function scolarite.gere_la_ressource(text, uuid, uuid) to authenticated;

-- Les documents et les QCM passent par cette fonction : elle suit la règle.
create or replace function scolarite.peut_gerer_le_cours(p_cours_id uuid)
returns boolean
language sql
security definer
stable
set search_path = scolarite, socle, public
as $$
  select socle.est_administrateur()
      or exists (
        select 1
        from scolarite.cours co
        where co.id = p_cours_id
          and scolarite.gere_la_ressource(co.public, co.promotion_id, co.classe_id)
      );
$$;

-- --- 6. Les politiques ------------------------------------------------------
drop policy if exists cours_select_staff on scolarite.cours;
drop policy if exists cours_select_own on scolarite.cours;
drop policy if exists cours_select_commandant on scolarite.cours;
drop policy if exists cours_insert on scolarite.cours;
drop policy if exists cours_update on scolarite.cours;
drop policy if exists cours_delete on scolarite.cours;
drop policy if exists cours_insert_commandant on scolarite.cours;
drop policy if exists cours_update_commandant on scolarite.cours;
drop policy if exists cours_delete_commandant on scolarite.cours;
drop policy if exists cours_write_admin on scolarite.cours;
drop policy if exists cours_write_division_staff on scolarite.cours;

create policy cours_lire on scolarite.cours
  for select to authenticated
  using (
    scolarite.gere_la_ressource(public, promotion_id, classe_id)
    or (public is not null and public in (select scolarite.mes_publics()))
    or (promotion_id is not null and promotion_id in (
          select a.promotion_id from scolarite.apprenants a
          where a.profile_id = auth.uid()))
    or (public is null and promotion_id is null and classe_id in (
          select a.classe_id from scolarite.apprenants a
          where a.profile_id = auth.uid()))
  );

create policy cours_deposer on scolarite.cours
  for insert to authenticated
  with check (
    socle.current_role() is distinct from 'eleve_stagiaire'
    and scolarite.gere_la_ressource(public, promotion_id, classe_id)
  );

-- L'auteur garde la main sur ce qu'il a déposé, comme avant.
create policy cours_modifier on scolarite.cours
  for update to authenticated
  using (
    scolarite.gere_la_ressource(public, promotion_id, classe_id)
    or created_by = auth.uid()
  );

create policy cours_retirer on scolarite.cours
  for delete to authenticated
  using (
    scolarite.gere_la_ressource(public, promotion_id, classe_id)
    or created_by = auth.uid()
  );

-- --- 7. Le QCM : la destination remplace la classe --------------------------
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
  -- L'élève qui demande, et le cloisonnement avec lui : vide, tout le reste
  -- est vide.
  with moi as (
    select scolarite.mon_apprenant_pour(p_devoir_id) as id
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
      and moi.id is not null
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
      and moi.id is not null
  )
  select q.id, q.rang, q.enonce, p.id, p.rang, p.texte
  from questions q
  join propositions p on p.question_id = q.id
  order by q.rang, p.rang;
$$;

create or replace function scolarite.qcm_commencer(p_devoir_id uuid)
returns table (demarre_a timestamptz, secondes_restantes integer)
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_apprenant_id uuid;
  v_duree integer;
  v_debut timestamptz;
  v_termine timestamptz;
begin
  v_apprenant_id := scolarite.mon_apprenant_pour(p_devoir_id);

  if v_apprenant_id is null or not exists (
    select 1 from scolarite.cours c
    where c.id = p_devoir_id and c.type = 'devoir'
  ) then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  select c.duree_minutes into v_duree
  from scolarite.cours c where c.id = p_devoir_id;

  select p.commence_le, p.terminee_at into v_debut, v_termine
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id and p.apprenant_id = v_apprenant_id;

  if v_termine is not null then
    raise exception 'Vous avez déjà composé ce devoir.';
  end if;

  if v_debut is null then
    insert into scolarite.qcm_participations (
      devoir_id, apprenant_id, commence_le
    )
    values (p_devoir_id, v_apprenant_id, now())
    returning qcm_participations.commence_le into v_debut;
  end if;

  return query
    select
      v_debut,
      case
        when v_duree is null then null::integer
        else greatest(
          0,
          v_duree * 60
            - floor(extract(epoch from (now() - v_debut)))::integer
        )
      end;
end;
$$;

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
  v_apprenant_id uuid;
  v_participation_id uuid;
  v_duree integer;
  v_debut timestamptz;
  v_termine timestamptz;
  v_note integer;
  v_bareme integer;
  v_hors_delai boolean := false;
begin
  v_apprenant_id := scolarite.mon_apprenant_pour(p_devoir_id);

  if v_apprenant_id is null then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  select c.duree_minutes into v_duree
  from scolarite.cours c where c.id = p_devoir_id;

  select p.id, p.commence_le, p.terminee_at
    into v_participation_id, v_debut, v_termine
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id and p.apprenant_id = v_apprenant_id;

  if v_termine is not null then
    raise exception 'Vous avez déjà composé ce devoir.';
  end if;

  -- Copie remise sans être passée par `qcm_commencer` : on l'accepte, sans
  -- pouvoir juger du délai.
  if v_participation_id is null then
    insert into scolarite.qcm_participations (
      devoir_id, apprenant_id, commence_le
    )
    values (p_devoir_id, v_apprenant_id, now())
    returning id, qcm_participations.commence_le
      into v_participation_id, v_debut;
  end if;

  if v_duree is not null and v_debut is not null then
    v_hors_delai := now()
      > v_debut + make_interval(mins => v_duree) + interval '2 minutes';
  end if;

  -- Points maximum : une bonne réponse rapporte un point.
  select count(*) into v_bareme
  from scolarite.qcm_questions q
  join scolarite.qcm_propositions p on p.question_id = q.id
  where q.devoir_id = p_devoir_id and p.correcte;

  -- Chaque proposition cochée compte +1 si elle est juste, −1 sinon. Une
  -- proposition étrangère à ce devoir est ignorée.
  select coalesce(sum(case when p.correcte then 1 else -1 end), 0)
    into v_note
  from scolarite.qcm_propositions p
  join scolarite.qcm_questions q on q.id = p.question_id
  where q.devoir_id = p_devoir_id
    and p.id = any(p_propositions);

  update scolarite.qcm_participations
    set note = v_note,
        bareme = v_bareme,
        terminee_at = now(),
        hors_delai = v_hors_delai
    where id = v_participation_id;

  delete from scolarite.qcm_reponses where participation_id = v_participation_id;

  insert into scolarite.qcm_reponses (participation_id, proposition_id)
  select v_participation_id, p.id
  from scolarite.qcm_propositions p
  join scolarite.qcm_questions q on q.id = p.question_id
  where q.devoir_id = p_devoir_id and p.id = any(p_propositions);
end;
$$;

-- --- 8. La notification d'un devoir va à sa promotion -----------------------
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
  where a.profile_id is not null
    and a.statut = 'actif'
    and (
      (devoir.promotion_id is not null and a.promotion_id = devoir.promotion_id)
      or (devoir.promotion_id is null and a.classe_id = devoir.classe_id)
    );

  return new;
end;
$$;

notify pgrst, 'reload schema';

-- Vérification : cours sans public, exercices/devoirs sans promotion ni
-- stage. Attendu : 0 | 0.
select
  (select count(*) from scolarite.cours
     where type = 'cours' and public is null) as cours_sans_public,
  (select count(*) from scolarite.cours
     where type <> 'cours' and promotion_id is null and classe_id is null)
    as ressources_sans_destination;
