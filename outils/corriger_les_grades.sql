-- ============================================================================
-- CORRECTION DES ÉLÈVES DÉJÀ ENREGISTRÉS — à passer SEULEMENT si vous le
-- voulez, et APRÈS la migration 20261209120000_le_grade_suit_la_promotion.
--
-- ⚠ CET ORDRE ÉCRASE LES GRADES SAISIS À LA MAIN. Il ne touche qu'aux élèves
-- actifs dont la phase est rattachée à une promotion nommée.
--
-- Lisez d'abord, écrivez ensuite : la première requête ne modifie rien et
-- vous montre exactement ce qui changerait.
-- ============================================================================

-- --- 1. CE QUI CHANGERAIT (ne modifie rien) ---------------------------------
select
  a.nom, a.prenom,
  c.nom      as phase,
  p.nom      as promotion,
  a.grade    as grade_actuel,
  scolarite.grade_de_la_promotion(p.nom, d.code) as grade_propose
from scolarite.apprenants a
join scolarite.classes    c on c.id = a.classe_id and c.type = 'phase'
join scolarite.promotions p on p.id = c.promotion_id
join socle.divisions      d on d.id = a.division_id
where a.type = 'eleve'
  and a.statut = 'actif'
  and scolarite.grade_de_la_promotion(p.nom, d.code) is not null
  and a.grade is distinct from scolarite.grade_de_la_promotion(p.nom, d.code)
order by p.nom, c.nom, a.nom, a.prenom;

-- --- 2. LA CORRECTION (écrit) -----------------------------------------------
-- Décommentez pour l'appliquer, une fois la liste ci-dessus vérifiée.
--
-- update scolarite.apprenants a
--    set grade = scolarite.grade_de_la_promotion(p.nom, d.code)
--   from scolarite.classes    c,
--        scolarite.promotions p,
--        socle.divisions      d
--  where c.id = a.classe_id and c.type = 'phase'
--    and p.id = c.promotion_id
--    and d.id = a.division_id
--    and a.type = 'eleve'
--    and a.statut = 'actif'
--    and scolarite.grade_de_la_promotion(p.nom, d.code) is not null
--    and a.grade is distinct from scolarite.grade_de_la_promotion(p.nom, d.code);
