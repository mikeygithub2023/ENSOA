-- ============================================================================
-- Des notes d'essai pour ADAYE, afin de voir l'espace élève vivant.
--
-- POURQUOI CE FICHIER EXISTE. « Mon niveau par matière » et « Mon avancement »
-- ne montrent rien tant que l'élève n'a aucune note : les sections disent
-- qu'aucune matière n'est évaluée, ce qui est juste mais ne prouve rien. Ce
-- script pose de quoi juger les deux écrans sur pièces.
--
-- ⚠ CE SONT DE FAUSSES NOTES. Elles portent toutes le libellé
-- « ESSAI - a supprimer » et le paragraphe 4 les retire en une commande.
-- Ne les laissez pas traîner : elles entrent dans les moyennes de la phase
-- comme n'importe quelles autres.
--
-- CE QUE LES TROIS TRAJECTOIRES MONTRENT, une par matière, quatre contrôles
-- chacune, répartis sur les trois dernières semaines :
--
--   matière 1 (par ordre alphabétique)   8, 14, 17, 19   faible → moyen → fort
--   matière 2                           16, 12,  6,  4   fort → moyen → faible
--   matière 3                           12, 11, 12, 13   moyen, stable
--
-- Le palier affiché n'est pas celui du contrôle : c'est celui de la MOYENNE
-- CUMULÉE, comme le fait `mon_evolution_niveau()`. Les valeurs ci-dessus ont
-- été choisies pour que les cumuls franchissent les seuils 14 et 10 et que
-- les trois courbes ne se ressemblent pas. À l'arrivée, l'élève voit un
-- point fort, un acquis et un à renforcer : un de chaque.
--
-- Les contrôles sont de coefficient 1 pour que le cumul reste lisible.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. QUI EST-CE ? À lire AVANT d'insérer quoi que ce soit.
--
-- L'identifiant ci-dessous vient d'une conversation, pas de la base. Si cette
-- requête ne rend pas ADAYE, n'allez pas plus loin : vous poseriez des notes
-- fausses sur le dossier de quelqu'un d'autre.
-- ----------------------------------------------------------------------------
select
  a.id,
  a.matricule,
  a.nom,
  a.prenom,
  c.nom as phase,
  d.nom as division
from scolarite.apprenants a
left join scolarite.classes c on c.id = a.classe_id
left join socle.divisions d on d.id = a.division_id
where a.id = '3961c373-06eb-4359-910d-39179dbe16b7';

-- ----------------------------------------------------------------------------
-- 2. LES CONTRÔLES — quatre par matière, étalés sur trois semaines.
--
-- `created_at` est posé à la main : c'est la seule date que porte la table
-- des contrôles, et c'est elle qui ordonne les courbes. Les heures décalent
-- les matières entre elles pour que la courbe générale les entrelace au lieu
-- de les empiler sur la même abscisse.
--
-- Le `where not exists` rend le script rejouable sans dégât : s'il reste des
-- essais, il ne fait rien. Sans lui, un second passage doublerait tout.
-- ----------------------------------------------------------------------------
with eleve as (
  select a.id, a.division_id, a.classe_id
  from scolarite.apprenants a
  where a.id = '3961c373-06eb-4359-910d-39179dbe16b7'
    and a.classe_id is not null
),
trois_matieres as (
  select
    mm.matiere_id,
    row_number() over (order by m.nom) as rang_matiere
  from scolarite.matiere_modules mm
  join scolarite.matieres m on m.id = mm.matiere_id
  join eleve e on mm.classe_id = e.classe_id
  order by m.nom
  limit 3
)
insert into scolarite.controles
  (division_id, classe_id, matiere_id, type, libelle, coefficient, created_at)
select
  e.division_id,
  e.classe_id,
  t.matiere_id,
  'continu',
  'ESSAI - a supprimer - ' || m.nom || ' - controle ' || n,
  1,
  now() - make_interval(
    days => ((4 - n) * 7)::int,
    hours => t.rang_matiere::int
  )
from trois_matieres t
join scolarite.matieres m on m.id = t.matiere_id
cross join generate_series(1, 4) as n
cross join eleve e
where not exists (
  select 1
  from scolarite.controles c
  where c.classe_id = e.classe_id
    and c.libelle like 'ESSAI - a supprimer%'
);

-- ----------------------------------------------------------------------------
-- 3. LES NOTES — une par contrôle, pour ADAYE seule.
--
-- La valeur n'est pas écrite en face d'un identifiant : elle se déduit du
-- RANG du contrôle dans sa matière et du rang de la matière. Le script reste
-- donc juste même si les contrôles du paragraphe 2 ont reçu d'autres
-- identifiants, et il ne peut pas décaler une note d'une matière à l'autre.
-- ----------------------------------------------------------------------------
with eleve as (
  select a.id, a.classe_id
  from scolarite.apprenants a
  where a.id = '3961c373-06eb-4359-910d-39179dbe16b7'
),
essais as (
  select
    c.id as controle_id,
    c.matiere_id,
    row_number() over (
      partition by c.matiere_id order by c.created_at
    )::int as rang_controle,
    dense_rank() over (order by m.nom)::int as rang_matiere
  from scolarite.controles c
  join scolarite.matieres m on m.id = c.matiere_id
  join eleve e on c.classe_id = e.classe_id
  where c.libelle like 'ESSAI - a supprimer%'
)
insert into scolarite.notes (controle_id, apprenant_id, matiere_id, note)
select
  es.controle_id,
  e.id,
  es.matiere_id,
  case es.rang_matiere
    when 1 then (array[8, 14, 17, 19])[es.rang_controle]
    when 2 then (array[16, 12, 6, 4])[es.rang_controle]
    else (array[12, 11, 12, 13])[es.rang_controle]
  end
from essais es
cross join eleve e
on conflict on constraint notes_controle_apprenant_matiere_key do nothing;

-- ----------------------------------------------------------------------------
-- 4. LE RETRAIT — à passer dès que vous avez vu les écrans.
--
-- Les notes partent avec les contrôles : `notes.controle_id` est en
-- `on delete cascade`.
-- ----------------------------------------------------------------------------
-- delete from scolarite.controles where libelle like 'ESSAI - a supprimer%';

-- ----------------------------------------------------------------------------
-- 5. CE QUI DEVRAIT S'ÊTRE POSÉ — pour contrôler sans ouvrir l'application.
-- ----------------------------------------------------------------------------
select
  m.nom as matiere,
  count(*) as nombre_de_notes,
  scolarite.palier_de_moyenne(
    sum(n.note * c.coefficient) / nullif(sum(c.coefficient), 0)
  ) as palier_final
from scolarite.notes n
join scolarite.controles c on c.id = n.controle_id
join scolarite.matieres m on m.id = n.matiere_id
where n.apprenant_id = '3961c373-06eb-4359-910d-39179dbe16b7'
  and c.libelle like 'ESSAI - a supprimer%'
group by m.nom
order by m.nom;
