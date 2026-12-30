-- ============================================================================
-- LE REFUS DE VENTILER DIT ENFIN POURQUOI
-- ============================================================================
-- `logistique.depoter_en_interne` refusait déjà pour de bonnes raisons, mais
-- deux de ses refus n'arrivaient pas à l'écran.
--
-- La fonction les levait sous un code d'erreur emprunté à PostgreSQL —
-- `check_violation` (23514) pour le solde, `restrict_violation` (23001) pour
-- une répartition supprimée. Or `messageBaseDeDonnees` ne laisse passer tel
-- quel que **P0001**, le code par défaut de nos propres `raise exception` :
-- les autres codes désignent des refus que PostgreSQL rédige pour lui-même,
-- en anglais et en nommant ses tables, et l'application leur substitue donc
-- une phrase générique. Le soutier lisait « Une valeur saisie n'est pas
-- acceptée : elle sort de ce que cette rubrique autorise » là où la base
-- avait écrit combien de litres il restait et combien il en demandait.
--
-- Il suffit de retirer la clause `using errcode` : le code redevient P0001 et
-- la phrase française arrive intacte. Les messages eux-mêmes ne changent pas
-- d'un caractère, ni rien d'autre dans la fonction — le corps ci-dessous est
-- celui de `20260913000000_supprimer_une_repartition.sql`, moins ces deux
-- clauses.
--
-- ⚠ LE REFUS DE DROIT GARDE SON CODE. « Seul le soutien pétrolier ventile le
-- carburant » reste levé en `insufficient_privilege` (42501), auquel
-- l'application répond « Vous n'avez pas le droit d'effectuer cette
-- opération… ». C'est voulu : toutes les fonctions de la logistique refusent
-- ainsi, la phrase de remplacement est juste, et un refus de droit n'a pas à
-- renseigner celui qui n'a pas le droit.
--
-- Idempotente : `create or replace`, sans effet de bord.
-- ============================================================================

create or replace function logistique.depoter_en_interne(
  p_soute_id bigint,
  p_repartition_cible bigint,
  p_type_carburant text,
  p_quantite integer,
  p_motif text default null
)
returns bigint
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_source bigint;
  v_destination bigint;
  v_disponible integer;
  v_id bigint;
begin
  if not (
    socle.est_administrateur()
    or socle.current_user_role() in ('soutien_petrolier', 'chef_soutien_technique')
  ) then
    raise exception 'Seul le soutien pétrolier ventile le carburant.'
      using errcode = 'insufficient_privilege';
  end if;

  if p_quantite is null or p_quantite <= 0 then
    raise exception 'La quantité à transférer doit être positive.';
  end if;
  if p_type_carburant not in ('Gasoil', 'Super') then
    raise exception 'Type de carburant inconnu : %.', p_type_carburant;
  end if;

  -- Une répartition supprimée n'a plus de bénéficiaire : le carburant qu'on
  -- y verserait serait immobilisé, et invisible.
  if not exists (
    select 1 from logistique.repartition
    where id = p_repartition_cible and supprime_le is null
  ) then
    raise exception 'Cette répartition a été supprimée.';
  end if;

  select sts.id into v_source
  from logistique.soute_type_stock sts
  join logistique.repartition r on r.id = sts.repartition_id
  where sts.soute_id = p_soute_id
    and r.libelle = 'Activités Ordinaires'
    and r.supprime_le is null;

  if v_source is null then
    raise exception
      'Cette soute n''a pas de répartition « Activités Ordinaires ».';
  end if;

  select id into v_destination
  from logistique.soute_type_stock
  where soute_id = p_soute_id and repartition_id = p_repartition_cible;

  if v_destination is null then
    insert into logistique.soute_type_stock
      (soute_id, repartition_id, type_stock_id,
       qte_gasoil, qte_super, seuil_nominal, seuil_critique)
    values (p_soute_id, p_repartition_cible, null, 0, 0, 0, 0)
    returning id into v_destination;
  end if;

  if v_destination = v_source then
    raise exception
      'La destination est la répartition d''accueil : il n''y a rien à transférer.';
  end if;

  select case when p_type_carburant = 'Gasoil' then qte_gasoil else qte_super end
    into v_disponible
  from logistique.soute_type_stock
  where id = v_source
  for update;

  if v_disponible < p_quantite then
    raise exception
      'Activités Ordinaires ne contient que % L de %, et l''on en demande %.',
      v_disponible, p_type_carburant, p_quantite;
  end if;

  if p_type_carburant = 'Gasoil' then
    update logistique.soute_type_stock
       set qte_gasoil = qte_gasoil - p_quantite where id = v_source;
    update logistique.soute_type_stock
       set qte_gasoil = qte_gasoil + p_quantite where id = v_destination;
  else
    update logistique.soute_type_stock
       set qte_super = qte_super - p_quantite where id = v_source;
    update logistique.soute_type_stock
       set qte_super = qte_super + p_quantite where id = v_destination;
  end if;

  insert into logistique.depotage_interne
    (soute_id, source_stock_id, destination_stock_id,
     type_carburant, quantite, utilisateur_id, motif)
  values (p_soute_id, v_source, v_destination,
          p_type_carburant, p_quantite, auth.uid(), p_motif)
  returning id into v_id;

  return v_id;
end $$;

grant execute on function logistique.depoter_en_interne(
  bigint, bigint, text, integer, text) to authenticated;

-- ============================================================================
-- Contrôle : doit rendre 1 ligne, les deux colonnes à **false**.
-- Plus aucun code emprunté dans la fonction ; seul le refus de droit garde
-- le sien, et `insufficient_privilege` n'est pas cherché ici.
-- ============================================================================
select p.proname,
       p.prosrc like '%check_violation%'    as reste_check_violation,
       p.prosrc like '%restrict_violation%' as reste_restrict_violation
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'logistique'
  and p.proname = 'depoter_en_interne';
