-- ============================================================================
-- Des notes d'essai pour ADAYE, afin de voir l'espace élève vivant.
--
-- POURQUOI CE FICHIER EXISTE. « Mon niveau par matière » et « Mon avancement »
-- ne montrent rien tant que l'élève n'a aucune note : les sections disent
-- qu'aucune matière n'est évaluée, ce qui est juste mais ne prouve rien. Ce
-- script pose de quoi juger les deux écrans sur pièces.
--
-- ⚠ CE SONT DE FAUSSES NOTES. Elles portent toutes le libellé
-- « ESSAI - a supprimer » et le paragraphe 6 les retire en une commande.
-- Elles n'entrent PAS dans les bulletins (`controles.inclus_bulletin` vaut
-- `false` à la création), mais elles sont bien le niveau que l'élève voit, et
-- un cadre qui ouvre ses notes les verra. Ne les laissez pas traîner.
--
-- CINQ MATIÈRES, HUIT CONTRÔLES CHACUNE, SUR HUIT SEMAINES — 40 notes.
-- Les valeurs sont attribuées par RANG ALPHABÉTIQUE de la matière :
--
--   rang 1  montée franche            6  9 12 15 17 19 20 20
--   rang 2  décrochage                13 11  9  7  5  4  3  2
--   rang 3  stable                    11 12 11 13 12 11 13 12
--   rang 4  creux puis remontée       14 11  8  6  9 13 16 18
--   rang 5  montée tardive             8 10 12 15 17 18 19 20
--
-- LE PALIER AFFICHÉ N'EST PAS CELUI DU CONTRÔLE : c'est celui de la MOYENNE
-- CUMULÉE depuis le début, comme le fait `mon_evolution_niveau()`. Une moyenne
-- cumulée est LENTE : plus il y a de notes derrière, moins une note nouvelle
-- la déplace. Les valeurs ci-dessus ont donc été calculées à la main pour que
-- les cumuls franchissent vraiment les seuils 14 et 10. Voici la forme que
-- chaque courbe doit prendre (f = à renforcer, M = acquis, F = point fort) :
--
--   rang 1   f f f M M M F F     deux marches vers le haut
--   rang 2   M M M M f f f f     une marche vers le bas
--   rang 3   M M M M M M M M     plate, et c'est un cas utile à voir
--   rang 4   F M M f f M M M     descend, touche le fond, remonte
--   rang 5   f f M M M M F F     deux marches, plus tard
--
-- À l'arrivée : deux points forts, deux acquis, un à renforcer.
--
-- LA COURBE GÉNÉRALE monte d'une marche au tout début, puis ne bouge plus :
--
--   générale   f M M M … M     40 points, un seul changement de palier
--
-- Le premier point est à renforcer parce que la première note posée vaut 8 et
-- qu'elle est seule ; dès la deuxième le cumul passe 10 et il n'en redescend
-- plus. Ensuite elle reste plate, et c'est normal : elle moyenne les cinq
-- matières, qui se compensent. Ne la prenez pas pour une panne — c'est
-- précisément ce qu'un élève doit lire : son niveau d'ensemble bouge peu quand
-- une matière monte pendant qu'une autre descend.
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
-- 2. TABLE RASE — retire les essais d'un passage précédent.
--
-- Ce script remplace une version plus courte (3 matières, 4 contrôles). Les
-- dates sont posées à la main et les anciens contrôles occupaient déjà les
-- trois dernières semaines : on ne peut pas ajouter des points « après » eux.
-- On repart donc de zéro, ce qui rend aussi le script rejouable à volonté.
--
-- La portée est le libellé d'essai, et lui seul. Aucune note réelle n'est
-- touchée. Les notes partent avec les contrôles : `notes.controle_id` est en
-- `on delete cascade`.
-- ----------------------------------------------------------------------------
delete from scolarite.controles where libelle like 'ESSAI - a supprimer%';

-- ----------------------------------------------------------------------------
-- 3. LES CONTRÔLES — huit par matière, étalés sur huit semaines.
--
-- `created_at` est posé à la main : c'est la seule date que porte la table des
-- contrôles, et c'est elle qui ordonne les courbes. Les heures décalent les
-- matières entre elles pour que la courbe générale les entrelace au lieu de
-- les empiler sur la même abscisse, et pour que l'ordre soit déterminé.
--
-- `limit 5` fixe le nombre de matières. Montez-le si vous voulez plus de
-- cartes à l'écran : les rangs au-delà de 5 reprendront la dernière série.
--
-- Le `where not exists` protège d'un doublement si vous relancez CE
-- paragraphe seul, sans le paragraphe 2.
-- ----------------------------------------------------------------------------
with eleve as (
  select a.id, a.division_id, a.classe_id
  from scolarite.apprenants a
  where a.id = '3961c373-06eb-4359-910d-39179dbe16b7'
    and a.classe_id is not null
),
matieres_retenues as (
  select
    mm.matiere_id,
    row_number() over (order by m.nom) as rang_matiere
  from scolarite.matiere_modules mm
  join scolarite.matieres m on m.id = mm.matiere_id
  join eleve e on mm.classe_id = e.classe_id
  order by m.nom
  limit 5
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
    days => ((8 - n) * 7)::int,
    hours => t.rang_matiere::int
  )
from matieres_retenues t
join scolarite.matieres m on m.id = t.matiere_id
cross join generate_series(1, 8) as n
cross join eleve e
where not exists (
  select 1
  from scolarite.controles c
  where c.classe_id = e.classe_id
    and c.libelle like 'ESSAI - a supprimer%'
);

-- ----------------------------------------------------------------------------
-- 4. LES NOTES — une par contrôle, pour ADAYE seule.
--
-- La valeur n'est pas écrite en face d'un identifiant : elle se déduit du RANG
-- du contrôle dans sa matière et du rang de la matière. Le script reste donc
-- juste même si les contrôles du paragraphe 3 ont reçu d'autres identifiants,
-- et il ne peut pas décaler une note d'une matière à l'autre.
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
    when 1 then (array[ 6,  9, 12, 15, 17, 19, 20, 20])[es.rang_controle]
    when 2 then (array[13, 11,  9,  7,  5,  4,  3,  2])[es.rang_controle]
    when 3 then (array[11, 12, 11, 13, 12, 11, 13, 12])[es.rang_controle]
    when 4 then (array[14, 11,  8,  6,  9, 13, 16, 18])[es.rang_controle]
    else (array[ 8, 10, 12, 15, 17, 18, 19, 20])[es.rang_controle]
  end
from essais es
cross join eleve e
on conflict on constraint notes_controle_apprenant_matiere_key do nothing;

-- ----------------------------------------------------------------------------
-- 5. LA FORME DE CHAQUE COURBE — pour contrôler sans ouvrir l'application.
--
-- Cette requête refait à la main ce que `mon_evolution_niveau()` calcule, car
-- la fonction est jugée sur `auth.uid()` : dans l'éditeur SQL il n'y a aucune
-- session, donc elle ne rendrait rien. Même fenêtre, même ordre, même seuils.
--
-- Comparez `forme_de_la_courbe` aux formes annoncées dans l'en-tête. C'est la
-- courbe elle-même, écrite en lettres.
-- ----------------------------------------------------------------------------
with brut as (
  select
    m.nom as matiere,
    c.created_at as instant,
    n.id as nid,
    n.note,
    c.coefficient
  from scolarite.notes n
  join scolarite.controles c on c.id = n.controle_id
  join scolarite.matieres m on m.id = n.matiere_id
  where n.apprenant_id = '3961c373-06eb-4359-910d-39179dbe16b7'
    and c.libelle like 'ESSAI - a supprimer%'
),
par_matiere as (
  select
    matiere as courbe,
    row_number() over (partition by matiere order by instant, nid) as rang,
    scolarite.palier_de_moyenne(
      sum(note * coefficient) over (
        partition by matiere order by instant, nid
        rows between unbounded preceding and current row
      )
      / nullif(sum(coefficient) over (
          partition by matiere order by instant, nid
          rows between unbounded preceding and current row
        ), 0)
    ) as palier
  from brut
),
generale as (
  select
    'TOUTES MATIERES' as courbe,
    row_number() over (order by instant, nid) as rang,
    scolarite.palier_de_moyenne(
      sum(note * coefficient) over (
        order by instant, nid
        rows between unbounded preceding and current row
      )
      / nullif(sum(coefficient) over (
          order by instant, nid
          rows between unbounded preceding and current row
        ), 0)
    ) as palier
  from brut
),
tout as (
  select * from par_matiere
  union all
  select * from generale
)
select
  courbe,
  count(*) as points,
  string_agg(
    case palier when 'fort' then 'F' when 'moyen' then 'M' else 'f' end,
    ' ' order by rang
  ) as forme_de_la_courbe,
  (array_agg(palier order by rang desc))[1] as palier_final
from tout
group by courbe
order by (courbe = 'TOUTES MATIERES') desc, courbe;

-- ----------------------------------------------------------------------------
-- 6. LE RETRAIT — à passer dès que vous avez vu les écrans.
-- ----------------------------------------------------------------------------
-- delete from scolarite.controles where libelle like 'ESSAI - a supprimer%';
