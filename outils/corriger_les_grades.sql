-- ============================================================================
-- Pourquoi un élève porte encore « de première année », et comment y mettre
-- fin. À passer dans le SQL Editor.
--
-- La migration du 09/12/2026 a corrigé LA RÈGLE : elle propose le bon grade
-- aux nouvelles inscriptions et a retiré le déclencheur qui réécrivait
-- « de première année » à chaque clôture de phase. Elle n'a touché AUCUNE
-- fiche déjà écrite — d'où ce qui s'affiche encore dans l'espace élève, qui
-- lit simplement `scolarite.apprenants.grade`.
-- ============================================================================

-- --- 1. L'ÉTAT DES LIEUX (ne modifie rien) ----------------------------------
-- Une ligne par élève actif. `grade_propose` à NULL veut dire que sa
-- promotion n'est pas nommée : voyez le point 3.
select a.nom, a.prenom,
       c.nom   as phase,
       p.nom   as promotion,
       d.code  as division,
       a.grade as grade_actuel,
       scolarite.grade_de_la_promotion(p.nom, d.code) as grade_propose
from scolarite.apprenants a
left join scolarite.classes    c on c.id = a.classe_id and c.type = 'phase'
left join scolarite.promotions p on p.id = c.promotion_id
left join socle.divisions      d on d.id = a.division_id
where a.type = 'eleve' and a.statut = 'actif'
order by p.nom nulls first, c.nom, a.nom, a.prenom;

-- --- 2. LA CORRECTION (écrit) -----------------------------------------------
-- Décommentez après avoir lu la liste. N'agit que là où un grade peut être
-- calculé : un élève dont la promotion n'est pas nommée est laissé tel quel.
-- ⚠ Écrase les grades saisis à la main.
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

-- --- 3. SI « grade_propose » EST VIDE ---------------------------------------
-- C'est que la promotion de la phase n'est pas nommée, ou porte encore le nom
-- d'attente « Promotion à préciser ». La règle refuse alors d'écrire quoi que
-- ce soit : « de la promotion à préciser » n'a rien à faire sur un bulletin.
--
-- Voyez ce que portent vos promotions :
--
--   select p.id, p.nom, d.nom as division, count(c.id) as phases
--     from scolarite.promotions p
--     join socle.divisions   d on d.id = p.division_id
--     left join scolarite.classes c on c.promotion_id = p.id
--    group by p.id, p.nom, d.nom
--    order by d.nom, p.nom;
--
-- Nommez-les depuis l'application — « Matières » puis l'onglet des
-- promotions —, ou ici même :
--
--   update scolarite.promotions set nom = '37ème promotion' where id = '...';
--
-- « 37ème promotion » est repris tel quel ; « 37ème » recevrait le mot qui
-- manque. Puis revenez au point 1.
