-- ============================================================================
-- Le grade d'un élève suit sa PROMOTION, et non plus sa phase.
--
-- ⚠ CORRECTION D'UNE RÈGLE FAUSSE. L'école ne dit pas « de première année »
-- ni « de deuxième année ». Elle dit :
--
--     Elève sous-officier d'active de la 37ème promotion
--
-- Le grade est donc STABLE pendant toute la scolarité : un élève qui passe
-- de FCB en CA 1, puis en CA 2, garde exactement le même grade. C'est
-- l'inverse de ce que faisait le barrème précédent, qui réécrivait le grade
-- à chaque clôture de phase — ce déclencheur disparaît ici.
--
-- Le corps d'appartenance, lui, tient toujours à la division : un élève de
-- la Division de Formation des Spécialistes est « sous-officier
-- spécialiste », les autres sont « sous-officier d'active ».
--
-- Formule donnée par le commandement le 09/12/2026.
-- La même règle vit côté application (`grade_defaults.dart`). Si vous
-- modifiez ce barrème, modifiez aussi celui-là.
-- ============================================================================

-- --- Le barrème -------------------------------------------------------------
create or replace function scolarite.grade_de_la_promotion(
  p_promotion_nom text,
  p_division_code text
)
returns text
language sql
immutable
as $$
  with nettoye as (
    select btrim(coalesce(p_promotion_nom, '')) as nom
  ),
  juge as (
    select
      nom,
      lower(nom) as minuscules
    from nettoye
  )
  select case
    -- Pas de promotion nommée : rien à proposer.
    when nom = '' then null
    -- Le nom d'attente posé par la migration qui a créé les promotions ne
    -- s'écrit pas sur un bulletin.
    when minuscules like '%préciser%' or minuscules like '%preciser%' then null
    else
      case when p_division_code = 'formation_specialistes'
           then 'Elève sous-officier spécialiste de la '
           else 'Elève sous-officier d''active de la '
      end
      ||
      -- « 37ème promotion » se reprend tel quel ; « 37ème » reçoit le mot
      -- qui manque. Les deux façons de nommer une promotion existent.
      case when minuscules like '%promotion%'
           then lower(left(nom, 1)) || substr(nom, 2)
           else nom || ' promotion'
      end
  end
  from juge;
$$;

comment on function scolarite.grade_de_la_promotion(text, text) is
  'Le grade que porte un élève du fait de sa promotion, et de la division '
  'qui le forme. Nul quand la promotion n''est pas nommée — le grade saisi '
  'est alors conservé tel quel.';

-- --- Le grade ne suit plus la phase -----------------------------------------
--
-- Le déclencheur réécrivait le grade à chaque changement de phase. Avec la
-- règle juste, un changement de phase ne change rien au grade : le
-- déclencheur n'a plus d'objet, et le laisser en place écraserait les
-- grades corrigés. On le retire, puis on retire la fonction qu'il appelait.
drop trigger if exists apprenant_grade_suit_la_phase on scolarite.apprenants;
drop function if exists scolarite.appliquer_grade_de_phase();
drop function if exists scolarite.grade_de_la_phase(text, text);
drop function if exists scolarite.grade_de_la_phase(text);
