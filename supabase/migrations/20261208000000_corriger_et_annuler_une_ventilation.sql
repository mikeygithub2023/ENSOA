-- ============================================================================
-- Corriger ou annuler une ventilation.
--
-- Jusqu'ici une ventilation était définitive. Une quantité mal frappée, un
-- carburant confondu, BA1 servie à la place de CA2 : rien ne se reprenait, et
-- le seul recours était de ventiler en sens inverse — ce qui n'existe pas,
-- puisque la ventilation ne va que des Activités Ordinaires vers une
-- affectation. Le journal gardait donc une ligne fausse, et le stock avec.
--
-- POURQUOI DANS LA BASE, ET NON DANS L'APPLICATION.
-- Les trois raisons de `depoter_en_interne` valent ici mot pour mot — le
-- contrôle de solde inviolable, l'atomicité, la ligne de stock créée à la
-- demande — et une quatrième s'y ajoute :
--
--   4. Reprendre EXACTEMENT ce qui a été donné, à la ligne près. La table
--      garde les deux lignes de stock concernées et non les seules
--      répartitions ; c'est pour cela qu'elle le fait (voir
--      20260912000000_le_depotage_interne.sql). Une correction qui
--      recalculerait la ligne d'arrivée depuis la répartition rendrait le
--      carburant ailleurs si la soute ou la répartition avait changé entre
--      temps.
--
-- POURQUOI DÉFAIRE PUIS REFAIRE, ET NON APPLIQUER UN ÉCART.
-- La quantité n'est pas seule à changer : le carburant, la répartition
-- servie et la soute peuvent changer avec elle, et un écart n'irait alors
-- pas au bon endroit. On rend donc d'abord ce qui avait été pris, puis on
-- reprend selon la saisie nouvelle — le même raisonnement que la correction
-- d'un dépotage.
--
-- POURQUOI L'ANNULATION PEUT ÊTRE REFUSÉE.
-- Annuler un dépotage fait ressortir du carburant de l'école : le stock peut
-- y devenir négatif, et c'est voulu, un stock négatif se voit et se corrige.
-- Une ventilation, elle, ne fait entrer ni sortir un litre : elle déplace. Si
-- BA1 a déjà distribué ce qu'elle avait reçu, lui reprendre ces litres ne les
-- ferait pas revenir — cela creuserait BA1 et gonflerait les Activités
-- Ordinaires du même montant. Le total de la soute mentirait dans les deux
-- sens à la fois. On refuse donc, en disant quoi corriger d'abord.
--
-- À EXÉCUTER dans Supabase -> SQL Editor.
-- ============================================================================

-- ============================================================================
-- Rendre ce qu'une ventilation avait donné.
--
-- Le temps commun à la correction et à l'annulation : la destination restitue,
-- la source retrouve. La fonction verrouille la ligne du journal et la rend à
-- son appelant, qui sait ensuite quoi en faire — la mettre à jour, ou la
-- supprimer.
--
-- Elle n'est pas offerte aux comptes connectés (`revoke ... from public`) :
-- elle déplace du carburant sans rien écrire au journal, et n'a de sens
-- qu'appelée par les deux fonctions ci-dessous. Elle contrôle tout de même
-- les droits elle-même, pour qu'un oubli de privilège ne devienne pas une
-- porte dérobée.
-- ============================================================================
create or replace function logistique.reprendre_ventilation(p_id bigint)
returns logistique.depotage_interne
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_ligne logistique.depotage_interne;
  v_detenu integer;
  v_nom text;
begin
  if not (
    socle.est_administrateur()
    or socle.current_user_role() in ('soutien_petrolier', 'chef_soutien_technique')
  ) then
    raise exception 'Seul le soutien pétrolier reprend une ventilation.'
      using errcode = 'insufficient_privilege';
  end if;

  select * into v_ligne
  from logistique.depotage_interne
  where id = p_id
  for update;

  if not found then
    raise exception
      'Cette ventilation n''existe plus. Rafraîchissez l''écran.';
  end if;

  -- Ce que la répartition servie détient encore, du carburant ventilé.
  -- `for update` la verrouille : deux corrections de la même ligne ne peuvent
  -- pas lire toutes deux le même solde et le rendre deux fois.
  select case
           when v_ligne.type_carburant = 'Gasoil' then qte_gasoil
           else qte_super
         end
    into v_detenu
  from logistique.soute_type_stock
  where id = v_ligne.destination_stock_id
  for update;

  if v_detenu is null then
    -- Le motif passe en paramètre et non en format : RAISE attend un
    -- littéral unique, tandis qu'un paramètre est une expression, où deux
    -- chaînes voisines se recollent et la phrase peut tenir sa marge.
    raise exception '%',
      'La répartition servie par cette ventilation n''a plus de ligne de '
      'stock. Signalez-le à l''administrateur.';
  end if;

  if v_detenu < v_ligne.quantite then
    select r.libelle into v_nom
    from logistique.soute_type_stock sts
    join logistique.repartition r on r.id = sts.repartition_id
    where sts.id = v_ligne.destination_stock_id;

    raise exception '%', format(
      '%s ne détient plus que %s L de %s : sur les %s L ventilés, une '
      'partie a déjà été distribuée. Corrigez ou annulez ces distributions '
      'avant de revenir sur la ventilation.',
      coalesce(v_nom, 'La répartition servie'),
      v_detenu, v_ligne.type_carburant, v_ligne.quantite);
  end if;

  if v_ligne.type_carburant = 'Gasoil' then
    update logistique.soute_type_stock
       set qte_gasoil = qte_gasoil - v_ligne.quantite
     where id = v_ligne.destination_stock_id;
    update logistique.soute_type_stock
       set qte_gasoil = qte_gasoil + v_ligne.quantite
     where id = v_ligne.source_stock_id;
  else
    update logistique.soute_type_stock
       set qte_super = qte_super - v_ligne.quantite
     where id = v_ligne.destination_stock_id;
    update logistique.soute_type_stock
       set qte_super = qte_super + v_ligne.quantite
     where id = v_ligne.source_stock_id;
  end if;

  return v_ligne;
end $$;

revoke execute on function logistique.reprendre_ventilation(bigint) from public;

-- ============================================================================
-- Corriger une ventilation.
--
-- La ligne garde son identifiant, sa date et son auteur : on corrige un
-- transfert, on n'en invente pas un second. Ce qui change est ce que l'agent
-- avait pu saisir de travers — la soute, le carburant, la répartition servie,
-- la quantité, le motif.
-- ============================================================================
create or replace function logistique.corriger_depotage_interne(
  p_id bigint,
  p_soute_id bigint,
  p_repartition_cible bigint,
  p_type_carburant text,
  p_quantite integer,
  p_motif text default null
)
returns void
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
declare
  v_source bigint;
  v_destination bigint;
  v_disponible integer;
begin
  if not (
    socle.est_administrateur()
    or socle.current_user_role() in ('soutien_petrolier', 'chef_soutien_technique')
  ) then
    raise exception 'Seul le soutien pétrolier corrige une ventilation.'
      using errcode = 'insufficient_privilege';
  end if;

  if p_quantite is null or p_quantite <= 0 then
    raise exception 'La quantité à transférer doit être positive.';
  end if;
  if p_type_carburant not in ('Gasoil', 'Super') then
    raise exception 'Type de carburant inconnu : %.', p_type_carburant;
  end if;

  -- --- On rend d'abord --------------------------------------------------
  -- Le solde de la saisie nouvelle se juge APRÈS la restitution : corriger
  -- 500 L en 600 L ne demande que 100 L de plus, et l'exiger en entier
  -- refuserait une correction que la soute peut tenir.
  perform logistique.reprendre_ventilation(p_id);

  -- --- La source : les Activités Ordinaires de la soute saisie -----------
  select sts.id into v_source
  from logistique.soute_type_stock sts
  join logistique.repartition r on r.id = sts.repartition_id
  where sts.soute_id = p_soute_id
    and r.libelle = 'Activités Ordinaires';

  if v_source is null then
    raise exception
      'Cette soute n''a pas de répartition « Activités Ordinaires ».';
  end if;

  -- --- La destination, créée si elle n'existe pas encore -----------------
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

  -- --- Le solde ----------------------------------------------------------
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

  -- --- Le mouvement, selon la saisie nouvelle ----------------------------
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

  update logistique.depotage_interne
     set soute_id = p_soute_id,
         source_stock_id = v_source,
         destination_stock_id = v_destination,
         type_carburant = p_type_carburant,
         quantite = p_quantite,
         motif = p_motif
   where id = p_id;
end $$;

grant execute on function logistique.corriger_depotage_interne(
  bigint, bigint, bigint, text, integer, text) to authenticated;

-- ============================================================================
-- Annuler une ventilation.
--
-- Le carburant retourne en Activités Ordinaires, et la ligne quitte le
-- journal. Elle ne reste pas barrée : une ventilation annulée n'a rien
-- déplacé, et un journal qui garde ce qui n'a pas eu lieu se relit mal.
-- L'écriture de la table d'audit, elle, garde la trace de l'annulation.
-- ============================================================================
create or replace function logistique.annuler_depotage_interne(p_id bigint)
returns void
language plpgsql
security definer
set search_path = logistique, socle, public
as $$
begin
  if not (
    socle.est_administrateur()
    or socle.current_user_role() in ('soutien_petrolier', 'chef_soutien_technique')
  ) then
    raise exception 'Seul le soutien pétrolier annule une ventilation.'
      using errcode = 'insufficient_privilege';
  end if;

  perform logistique.reprendre_ventilation(p_id);
  delete from logistique.depotage_interne where id = p_id;
end $$;

grant execute on function logistique.annuler_depotage_interne(bigint)
  to authenticated;

-- ============================================================================
-- Contrôle (a) : les trois fonctions sont en place. Doit rendre 3 lignes.
-- ============================================================================
select p.proname, p.prosecdef as security_definer
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'logistique'
  and p.proname in (
    'reprendre_ventilation',
    'corriger_depotage_interne',
    'annuler_depotage_interne'
  )
order by p.proname;

-- ============================================================================
-- Contrôle (b) : aucune ventilation ne prélève ailleurs qu'en Activités
-- Ordinaires, et aucune ne se sert elle-même. Doit rendre 0 ligne.
-- ============================================================================
select di.id, r.libelle as source
from logistique.depotage_interne di
join logistique.soute_type_stock sts on sts.id = di.source_stock_id
join logistique.repartition r on r.id = sts.repartition_id
where r.libelle <> 'Activités Ordinaires'
   or di.source_stock_id = di.destination_stock_id;
