-- ============================================================================
-- La copie survit à la sortie, et la sortie la ferme.
--
-- Demande du 11/12/2026 : quitter l'application pendant une composition doit
-- fermer la copie. Dix secondes de grâce, pour absorber une notification ou
-- une fausse manœuvre sans rien céder à la fraude.
--
-- ⚠ POURQUOI LE SERVEUR, ET PAS LE TÉLÉPHONE. Un minuteur posé dans
-- l'application ne survit pas à l'application : il suffirait à l'élève de la
-- balayer hors des applications récentes pour que rien ne se ferme jamais.
-- La sortie est donc ÉCRITE côté serveur (`sortie_le`), et c'est l'ouverture
-- suivante du sujet qui la constate. Le minuteur du téléphone reste utile —
-- il ferme tout de suite, sans attendre un retour qui peut ne jamais venir —
-- mais il n'est que le chemin rapide, jamais la garantie.
--
-- ⚠ POURQUOI ENREGISTRER AVANT DE FERMER. Une fermeture déclenchée à
-- l'instant de la sortie n'arrive pas toujours : Android peut tuer le
-- processus dès la mise en pause, sans garantir le moindre délai, et le
-- téléphone peut n'avoir aucun réseau. Le serveur doit donc déjà connaître
-- les réponses : `qcm_enregistrer` les lui donne au fil de l'eau, et
-- `qcm_fermer_sur_sortie` ferme avec ce qu'il a. Sans cela, la fermeture
-- n'aurait rien à fermer et l'élève serait sanctionné ET privé de son
-- travail.
--
-- CE QUE CES FONCTIONS NE FONT PAS : rendre une note à l'élève. Comme
-- `qcm_remettre`, elles la calculent et la rangent ; elle ne remonte pas.
-- ============================================================================

-- --- 1. Ce que la copie garde de la sortie ----------------------------------
alter table scolarite.qcm_participations
  add column if not exists fermee_sur_sortie boolean not null default false,
  add column if not exists sorties integer not null default 0,
  add column if not exists sortie_le timestamptz;

comment on column scolarite.qcm_participations.fermee_sur_sortie is
  'Vrai quand la copie a ete fermee parce que l''eleve a quitte '
  'l''application pendant la composition, et non parce qu''il l''a remise.';

comment on column scolarite.qcm_participations.sorties is
  'Nombre de sorties constatees pendant la composition, y compris celles '
  'rentrees dans les dix secondes de grace et qui n''ont donc rien ferme.';

comment on column scolarite.qcm_participations.sortie_le is
  'Instant de la derniere sortie NON RENTREE. Mis a null des que l''eleve '
  'revient a temps, puisque chaque sauvegarde ordinaire l''efface. S''il '
  'est encore pose a l''ouverture suivante, c''est que l''eleve n''est '
  'jamais revenu dans le delai : la copie se ferme.';

-- --- 2. Enregistrer sans clore ----------------------------------------------
-- p_sortie = true  : l'élève vient de quitter l'écran. On horodate.
-- p_sortie = false : sauvegarde ordinaire, ou retour dans le délai. On
--                    efface l'horodatage — ce qui rend la chose
--                    auto-réparante : si l'appel de retour s'est perdu
--                    faute de réseau, la sauvegarde suivante le rattrape.
create or replace function scolarite.qcm_enregistrer(
  p_devoir_id uuid,
  p_propositions uuid[],
  p_sortie boolean default false
)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_apprenant_id  uuid;
  v_participation uuid;
  v_termine       timestamptz;
begin
  select a.id into v_apprenant_id
  from scolarite.apprenants a
  join scolarite.cours c on c.classe_id = a.classe_id
  where a.profile_id = auth.uid() and c.id = p_devoir_id;

  if v_apprenant_id is null then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  select p.id, p.terminee_at into v_participation, v_termine
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id and p.apprenant_id = v_apprenant_id;

  -- Pas de participation : le sujet n'a pas été ouvert. On n'en crée
  -- surtout pas une — ce serait un chronomètre armé par une sauvegarde,
  -- donc du temps volé à l'élève.
  if v_participation is null then
    return;
  end if;

  -- Copie déjà close : une sauvegarde tardive ne la rouvre pas et ne change
  -- pas ce qu'elle contient. On sort en silence, sans erreur — le téléphone
  -- peut très bien avoir envoyé cette sauvegarde avant la fermeture et
  -- qu'elle arrive après.
  if v_termine is not null then
    return;
  end if;

  update scolarite.qcm_participations
    set sorties   = sorties + (case when p_sortie then 1 else 0 end),
        sortie_le = case when p_sortie then now() else null end
    where id = v_participation;

  delete from scolarite.qcm_reponses where participation_id = v_participation;

  insert into scolarite.qcm_reponses (participation_id, proposition_id)
  select v_participation, p.id
  from scolarite.qcm_propositions p
  join scolarite.qcm_questions q on q.id = p.question_id
  where q.devoir_id = p_devoir_id and p.id = any(p_propositions);
end;
$$;

revoke execute on function scolarite.qcm_enregistrer(uuid, uuid[], boolean)
  from public;
grant execute on function scolarite.qcm_enregistrer(uuid, uuid[], boolean)
  to authenticated;

-- --- 3. Fermer une copie avec ce qui est déjà rangé -------------------------
-- Elle ne reçoit AUCUNE réponse : elle ferme avec ce que `qcm_enregistrer` a
-- déjà écrit. C'est ce qui la rend utilisable depuis un téléphone qui n'a
-- plus que quelques instants à vivre, et rejouable sans risque.
create or replace function scolarite.fermer_copie_sur_sortie(
  p_participation uuid,
  p_devoir_id uuid
)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_debut      timestamptz;
  v_duree      integer;
  v_note       integer;
  v_bareme     integer;
  v_hors_delai boolean := false;
begin
  select p.commence_le into v_debut
  from scolarite.qcm_participations p where p.id = p_participation;

  select c.duree_minutes into v_duree
  from scolarite.cours c where c.id = p_devoir_id;

  if v_duree is not null and v_debut is not null then
    v_hors_delai := now()
      > v_debut + make_interval(mins => v_duree) + interval '2 minutes';
  end if;

  -- Même barème que `qcm_remettre` : +1 par bonne case, −1 par mauvaise.
  select count(*) into v_bareme
  from scolarite.qcm_questions q
  join scolarite.qcm_propositions p on p.question_id = q.id
  where q.devoir_id = p_devoir_id and p.correcte;

  -- Les réponses viennent de la TABLE, pas du téléphone : il n'est plus là
  -- pour les envoyer, et c'est tout l'intérêt.
  select coalesce(sum(case when p.correcte then 1 else -1 end), 0)
    into v_note
  from scolarite.qcm_reponses r
  join scolarite.qcm_propositions p on p.id = r.proposition_id
  where r.participation_id = p_participation;

  update scolarite.qcm_participations
    set note              = v_note,
        bareme            = v_bareme,
        terminee_at       = now(),
        hors_delai        = v_hors_delai,
        fermee_sur_sortie = true
    where id = p_participation;
end;
$$;

revoke execute on function scolarite.fermer_copie_sur_sortie(uuid, uuid)
  from public, authenticated;

-- Le chemin rapide, appelé par le téléphone quand il est encore en vie.
-- IDEMPOTENTE, et c'est essentiel : le téléphone la rejoue quand il n'est
-- pas sûr qu'elle soit passée. Lever une erreur sur une copie déjà close
-- ferait croire à une panne à un élève qui n'y peut rien.
create or replace function scolarite.qcm_fermer_sur_sortie(p_devoir_id uuid)
returns void
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_apprenant_id  uuid;
  v_participation uuid;
  v_termine       timestamptz;
begin
  select a.id into v_apprenant_id
  from scolarite.apprenants a
  join scolarite.cours c on c.classe_id = a.classe_id
  where a.profile_id = auth.uid() and c.id = p_devoir_id;

  if v_apprenant_id is null then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  select p.id, p.terminee_at into v_participation, v_termine
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id and p.apprenant_id = v_apprenant_id;

  if v_participation is null or v_termine is not null then
    return;
  end if;

  perform scolarite.fermer_copie_sur_sortie(v_participation, p_devoir_id);
end;
$$;

revoke execute on function scolarite.qcm_fermer_sur_sortie(uuid) from public;
grant execute on function scolarite.qcm_fermer_sur_sortie(uuid) to authenticated;

-- --- 4. L'ouverture constate la sortie jamais rentrée -----------------------
-- Reprise mot pour mot de la migration 047, avec un seul ajout : le bloc
-- marqué « SORTIE JAMAIS RENTRÉE ». Tout le reste — le refus d'un devoir
-- d'une autre phase, le refus d'une copie déjà composée, le chronomètre qui
-- ne repart pas de zéro, les noms de colonnes de sortie différents de ceux
-- des tables pour éviter l'ambiguïté — doit rester tel quel.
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
  v_participation uuid;
  v_sortie timestamptz;
begin
  select a.id, c.duree_minutes into v_apprenant_id, v_duree
  from scolarite.apprenants a
  join scolarite.cours c on c.classe_id = a.classe_id
  where a.profile_id = auth.uid()
    and c.id = p_devoir_id
    and c.type = 'devoir';

  if v_apprenant_id is null then
    raise exception 'Ce devoir ne vous est pas destiné.';
  end if;

  select p.id, p.commence_le, p.terminee_at, p.sortie_le
    into v_participation, v_debut, v_termine, v_sortie
  from scolarite.qcm_participations p
  where p.devoir_id = p_devoir_id and p.apprenant_id = v_apprenant_id;

  -- SORTIE JAMAIS RENTRÉE. L'élève a quitté l'écran et n'est pas revenu
  -- dans le délai : son téléphone n'a pas pu fermer la copie, soit qu'il
  -- l'ait tué, soit qu'il n'ait pas eu de réseau. Le serveur la ferme ici,
  -- avant tout le reste, et l'élève tombe alors sur « déjà composé ».
  --
  -- Les dix secondes sont la grâce accordée côté téléphone ; on garde la
  -- même ici pour que les deux chemins disent la même chose.
  if v_termine is null
     and v_sortie is not null
     and now() > v_sortie + interval '10 seconds' then
    perform scolarite.fermer_copie_sur_sortie(v_participation, p_devoir_id);
    v_termine := now();
  end if;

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

revoke execute on function scolarite.qcm_commencer(uuid) from public;
grant execute on function scolarite.qcm_commencer(uuid) to authenticated;

notify pgrst, 'reload schema';
