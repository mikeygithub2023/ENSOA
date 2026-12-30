-- ============================================================================
-- Une tâche quotidienne va à plusieurs personnes.
--
-- Le 10/12/2026, la tâche d'ACTIVITÉ a reçu plusieurs destinataires
-- (`20261210090000`). La tâche QUOTIDIENNE — celle qu'on s'écrit, ou qu'un
-- administrateur impute hors de toute activité — était restée à une seule
-- personne. Demande du 11/12/2026 : la même chose ici.
--
-- MÊME RÈGLE QUE POUR L'ACTIVITÉ, choisie par le commandement le 10/12/2026 :
-- une tâche confiée à cinq personnes reste UNE SEULE TÂCHE, et le premier qui
-- la déclare faite la ferme pour tout le monde. La règle est écrite sous la
-- liste dans le formulaire, avant l'envoi — mieux vaut la lire au moment de
-- choisir qu'après coup.
--
-- MÊME FORME, AUSSI : les destinataires sont un TABLEAU sur la tâche, et non
-- une table à part. Ce n'est pas de la paresse. Une table à part devrait être
-- lue par les politiques de `tache_quotidienne`, qui elles-mêmes la liraient,
-- et Postgres refuse ce genre de boucle (« infinite recursion detected in
-- policy »). Un tableau se lit dans la politique sans rien interroger.
--
-- `assigne_a` et `assigne_nom` SURVIVENT et valent désormais « le premier
-- destinataire ». Le déclencheur les tient à jour. Rien de ce qui les lit ne
-- casse, et une version plus ancienne de l'application reste servie : si elle
-- n'envoie que `assigne_a`, le déclencheur en fait le tableau.
--
-- CE QUI EST NOUVEAU PAR RAPPORT À L'ACTIVITÉ : `terminee_par`. Tant qu'une
-- tâche n'avait qu'un destinataire, savoir QUI l'avait cochée était gratuit —
-- c'était lui. À plusieurs, la question se pose, et la notification « Tâche
-- réalisée » envoyée à l'auteur nommerait le premier de la liste au lieu de
-- celui qui a fait le travail. La colonne répond, et la base la remplit : on
-- ne demande pas à l'application de dire qui elle est.
-- ============================================================================

-- --- 1. Les colonnes --------------------------------------------------------
alter table logistique.tache_quotidienne
  add column if not exists assignes uuid[] not null default '{}',
  -- Les noms sont recopiés, comme l'était `assigne_nom` : un agent n'a pas le
  -- droit de lire la fiche des autres, mais il doit lire leurs noms. Gardés
  -- aussi quand un compte disparaît — la tâche dit encore à qui elle allait.
  add column if not exists assignes_noms text[] not null default '{}',
  add column if not exists terminee_par uuid
    references socle.profiles(id) on delete set null,
  add column if not exists terminee_par_nom text not null default '';

comment on column logistique.tache_quotidienne.assignes is
  'Les comptes à qui la tâche est confiée, dans l''ordre où ils ont été '
  'choisis. Le premier est recopié dans `assigne_a`. Une seule tâche pour '
  'tous : le premier qui la coche la ferme pour les autres.';

comment on column logistique.tache_quotidienne.terminee_par is
  'Qui a coché la tâche. Nul tant qu''elle ne l''est pas.';

-- Les tâches déjà confiées à une personne rejoignent le tableau.
update logistique.tache_quotidienne
   set assignes = array[assigne_a],
       assignes_noms = array[assigne_nom]
 where cardinality(assignes) = 0;

create index if not exists tache_quotidienne_assignes_idx
  on logistique.tache_quotidienne using gin (assignes);

-- Une tâche sans destinataire n'a pas de sens : `assigne_a` est déjà
-- `not null`, le tableau suit.
alter table logistique.tache_quotidienne
  drop constraint if exists tache_quotidienne_destinataire_present;
alter table logistique.tache_quotidienne
  add constraint tache_quotidienne_destinataire_present
  check (cardinality(assignes) > 0);

-- --- 2. Imputée, ou personnelle ? -------------------------------------------
-- Une liste personnelle reste personnelle, y compris face à l'administrateur.
-- Elle l'est tant que l'auteur est le seul destinataire ; dès qu'un autre nom
-- y figure, la tâche est imputée et l'administrateur la suit.
--
-- Fonction plutôt qu'expression recopiée dans quatre politiques : la règle
-- change d'un seul endroit, et les politiques restent lisibles.
create or replace function logistique.tache_quotidienne_imputee(
  p_assignes uuid[],
  p_cree_par uuid
)
returns boolean
language sql
immutable
as $$
  select exists (
    select 1
      from unnest(coalesce(p_assignes, '{}')) x
     where x is distinct from p_cree_par
  );
$$;

grant execute on function logistique.tache_quotidienne_imputee(uuid[], uuid)
  to authenticated;

-- --- 3. Ce que l'application ne décide pas ----------------------------------
create or replace function logistique.preparer_tache_quotidienne()
returns trigger
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_propres        uuid[];
  v_anciens_ids    uuid[] := '{}';
  v_anciens_noms   text[] := '{}';
  v_ancien_termine timestamptz;
  v_ancien_par     uuid;
begin
  -- ⚠ ON NE LIT `old` QUE DANS CETTE BRANCHE. À l'insertion, `old` n'est pas
  -- assigné : PL/pgSQL lève une erreur dès qu'on en lit un champ.
  if tg_op = 'INSERT' then
    new.cree_par := coalesce(auth.uid(), new.cree_par);
  else
    v_anciens_ids    := coalesce(old.assignes, '{}');
    v_anciens_noms   := coalesce(old.assignes_noms, '{}');
    v_ancien_termine := old.terminee_le;
    v_ancien_par     := old.terminee_par;
    new.cree_par := old.cree_par;

    -- Un destinataire coche sa tâche ; il n'en réécrit pas le contenu, et il
    -- ne se débarrasse pas des autres.
    if auth.uid() is distinct from old.cree_par
       and not socle.est_administrateur() then
      new.description := old.description;
      new.echeance := old.echeance;
      new.priorite := old.priorite;
      new.assignes := old.assignes;
      new.assigne_a := old.assigne_a;
    end if;
  end if;

  -- Une version plus ancienne de l'application n'envoie que `assigne_a`.
  -- On la rattrape plutôt que de perdre son destinataire.
  if cardinality(coalesce(new.assignes, '{}')) = 0
     and new.assigne_a is not null then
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
  end if;

  select trim(coalesce(grade || ' ', '') || nom || ' ' || prenom)
    into new.cree_par_nom
  from socle.profiles where id = new.cree_par;
  new.cree_par_nom := coalesce(new.cree_par_nom, '');

  -- QUI A COCHÉ. La base le constate, l'application ne le déclare pas : elle
  -- pourrait se tromper de nom, ou mentir.
  --
  -- ⚠ `v_ancien_termine` et non `old.terminee_le` : à l'insertion `old`
  -- n'est pas assigné, et PL/pgSQL lève une erreur dès qu'on en lit un champ.
  -- Un `or tg_op = 'INSERT'` ne protège pas : l'ordre d'évaluation n'est pas
  -- garanti. Tout ce qui vient de `old` passe par une variable, plus haut.
  if new.terminee_le is not null and v_ancien_termine is null then
    new.terminee_par := auth.uid();
  elsif new.terminee_le is null then
    new.terminee_par := null;
  else
    new.terminee_par := v_ancien_par;
  end if;

  select trim(coalesce(grade || ' ', '') || nom || ' ' || prenom)
    into new.terminee_par_nom
  from socle.profiles where id = new.terminee_par;
  new.terminee_par_nom := coalesce(new.terminee_par_nom, '');

  return new;
end $$;

drop trigger if exists preparer_tache_quotidienne
  on logistique.tache_quotidienne;
create trigger preparer_tache_quotidienne
before insert or update on logistique.tache_quotidienne
for each row execute function logistique.preparer_tache_quotidienne();

-- --- 4. Qui est prévenu -----------------------------------------------------
-- Une tâche qu'on s'écrit à soi-même ne prévient personne.
create or replace function logistique.notifier_tache_quotidienne()
returns trigger
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_nouveaux       uuid[];
  v_autres         uuid[];
  -- Comme dans le déclencheur précédent : rien de `old` n'est lu hors de la
  -- branche UPDATE, sous peine d'erreur à l'insertion.
  v_anciens        uuid[] := '{}';
  v_ancien_termine timestamptz;
begin
  if tg_op = 'UPDATE' then
    v_anciens        := coalesce(old.assignes, '{}');
    v_ancien_termine := old.terminee_le;
  end if;
  -- LES NOUVEAUX VENUS, et eux seuls. Ceux qui l'avaient déjà ont été
  -- prévenus en leur temps ; les reprévenir à chaque correction de virgule
  -- apprend à ignorer les notifications.
  select coalesce(array_agg(x), '{}') into v_nouveaux
    from unnest(coalesce(new.assignes, '{}')) x
   where x is distinct from new.cree_par
     and not (x = any(v_anciens));

  if cardinality(v_nouveaux) > 0 then
    perform socle.notifier(
      v_nouveaux,
      'activite',
      'Nouvelle tâche imputée',
      new.description
    );
  end if;

  if tg_op = 'INSERT' then
    return new;
  end if;

  if v_ancien_termine is null and new.terminee_le is not null then
    -- L'auteur apprend que c'est fait, et par qui.
    if new.cree_par is not null
       and new.cree_par is distinct from new.terminee_par then
      perform socle.notifier(
        array[new.cree_par],
        'activite',
        'Tâche réalisée',
        coalesce(nullif(new.terminee_par_nom, '') || ' — ', '')
          || new.description
      );
    end if;

    -- LES AUTRES DESTINATAIRES DOIVENT L'APPRENDRE. C'est la contrepartie de
    -- la règle : une seule tâche, fermée par le premier. Sans ce message, un
    -- deuxième referait un travail déjà fait.
    select coalesce(array_agg(x), '{}') into v_autres
      from unnest(coalesce(new.assignes, '{}')) x
     where x is distinct from new.terminee_par
       and x is distinct from new.cree_par;

    if cardinality(v_autres) > 0 then
      perform socle.notifier(
        v_autres,
        'activite',
        'Tâche déjà faite',
        coalesce(nullif(new.terminee_par_nom, '') || ' — ', '')
          || new.description
      );
    end if;
  end if;

  return new;
end $$;

drop trigger if exists notifier_tache_quotidienne
  on logistique.tache_quotidienne;
create trigger notifier_tache_quotidienne
after insert or update on logistique.tache_quotidienne
for each row execute function logistique.notifier_tache_quotidienne();

-- --- 5. Les droits ----------------------------------------------------------
-- `assigne_a = auth.uid()` devient `auth.uid() = any(assignes)`. Tout le
-- reste est inchangé : l'auteur suit sa tâche, l'administrateur suit ce qui
-- est imputé, et personne ne lit la liste personnelle d'un autre.
drop policy if exists "tache quotidienne select" on logistique.tache_quotidienne;
create policy "tache quotidienne select" on logistique.tache_quotidienne
  for select to authenticated using (
    auth.uid() = any(assignes)
    or cree_par = auth.uid()
    or (
      socle.est_administrateur()
      and logistique.tache_quotidienne_imputee(assignes, cree_par)
    )
  );

drop policy if exists "tache quotidienne insert" on logistique.tache_quotidienne;
create policy "tache quotidienne insert" on logistique.tache_quotidienne
  for insert to authenticated with check (
    socle.est_de_l_ecole()
    and cree_par = auth.uid()
    and (
      not logistique.tache_quotidienne_imputee(assignes, cree_par)
      or socle.est_administrateur()
    )
  );

drop policy if exists "tache quotidienne update" on logistique.tache_quotidienne;
create policy "tache quotidienne update" on logistique.tache_quotidienne
  for update to authenticated
  using (
    auth.uid() = any(assignes)
    or cree_par = auth.uid()
    or (
      socle.est_administrateur()
      and logistique.tache_quotidienne_imputee(assignes, cree_par)
    )
  )
  with check (
    auth.uid() = any(assignes) or socle.est_administrateur()
  );

drop policy if exists "tache quotidienne delete" on logistique.tache_quotidienne;
create policy "tache quotidienne delete" on logistique.tache_quotidienne
  for delete to authenticated using (
    cree_par = auth.uid()
    or (
      socle.est_administrateur()
      and logistique.tache_quotidienne_imputee(assignes, cree_par)
    )
  );

-- L'API ne voit les nouvelles colonnes qu'une fois son cache rechargé.
notify pgrst, 'reload schema';
