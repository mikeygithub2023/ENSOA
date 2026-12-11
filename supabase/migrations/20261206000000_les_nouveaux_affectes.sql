-- Les nouveaux affectés, et ceux qui sont partis.
--
-- CE QUI MANQUAIT. L'école reçoit du personnel et en rend. Le journal des
-- mouvements (20261125010000) sait déjà l'écrire — affectation, mutation,
-- mise à disposition, reversement, retour — mais la fiche ne garde du
-- mouvement que son résultat. Deux questions restaient donc sans réponse :
--
--   1. QUI VIENT D'ARRIVER ? Un militaire affecté hier est, dans la liste
--      du personnel, un nom parmi deux cent cinquante-cinq. Rien ne le
--      distingue de celui qui sert à l'école depuis dix ans, et personne
--      ne peut dresser l'état des nouveaux affectés.
--   2. QUI EST PARTI ? Un reversé garde `statut = 'reverse'` et l'unité
--      qui l'a reçu, mais la Situation de Prise d'Armes le comptait encore
--      parmi les présents : elle ne regarde pas le statut. L'effectif de
--      l'école était donc faux d'autant d'hommes qu'elle en avait rendus.
--
-- CE QUE CETTE MIGRATION POSE. Une seule colonne : `nouvel_affecte`.
--
--   true  — il vient d'être affecté à l'école et n'a pas encore été fondu
--           dans son personnel. Il porte le titre de NOUVEL AFFECTÉ.
--   false — il est du personnel de l'école, comme les autres.
--
-- POURQUOI UNE COLONNE PLUTÔT QU'UNE DÉDUCTION DU JOURNAL. On aurait pu
-- dire « est nouvel affecté celui qui a un mouvement d'affectation ». Mais
-- l'école veut un GESTE : l'administrateur ou le chef du bureau RH décide
-- qu'un homme n'est plus un nouveau venu, et ce jour-là il le marque. Un
-- état déduit ne se marque pas — il faudrait effacer une ligne du journal,
-- or le journal ne se réécrit pas, c'est sa raison d'être.
--
-- LE DEUXIÈME POINT N'EST PAS ICI. Que le reversé sorte des présents est
-- une règle de lecture, pas une règle de stockage : la donnée (`statut =
-- 'reverse'`) existe déjà et est juste. C'est l'application qui ne la
-- regardait pas ; elle la regarde désormais.
--
-- À EXÉCUTER UNE FOIS dans Supabase → SQL Editor. Rejouable sans dégât.
-- ===========================================================================

-- --- 1. La colonne ---------------------------------------------------------
--
-- `default false` vaut rattrapage : les deux cent cinquante-cinq militaires
-- déjà enregistrés sont, par définition, le personnel en place. Aucun d'eux
-- ne doit se réveiller « nouvel affecté ».

alter table scolarite.apprenants
  add column if not exists nouvel_affecte boolean not null default false;

comment on column scolarite.apprenants.nouvel_affecte is
  'VRAI tant que ce militaire porte le titre de nouvel affecté. '
  'L''administrateur ou le chef du bureau RH le remet à FAUX le jour où '
  'l''intéressé devient du personnel de l''école comme un autre. '
  'Sans objet pour les élèves et les stagiaires.';

-- Ils sont peu nombreux face à l'effectif : un index partiel ne pèse que ce
-- qu'ils pèsent.
create index if not exists apprenants_nouvel_affecte_idx
  on scolarite.apprenants (nouvel_affecte)
  where nouvel_affecte;

-- --- 2. Un homme rendu n'est plus un nouvel arrivant -----------------------
--
-- `porter_mouvement_personnel` reporte le mouvement sur la fiche. On lui
-- ajoute une ligne, et une seule : le reversement éteint le titre. Sans
-- elle, un nouvel affecté reversé le mois suivant resterait inscrit à
-- l'état des nouveaux affectés d'une école qu'il a quittée.
--
-- L'affectation, elle, ne l'allume PAS. Le titre se donne par le bouton
-- « Nouvel affecté », qui ouvre la fiche et inscrit le mouvement du même
-- geste. Un mouvement d'affectation inscrit depuis la fiche d'un militaire
-- déjà présent — un reversé qui revient, un homme qu'on rattache à un
-- autre service — ne doit pas le faire reparaître en nouveau venu.
--
-- Le reste de la fonction est recopié tel qu'il est en production
-- (20261125010000_les_mouvements_du_personnel.sql) : `create or replace`
-- remplace le corps entier, il ne le complète pas.

create or replace function scolarite.porter_mouvement_personnel()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  fiche scolarite.apprenants%rowtype;
begin
  select * into fiche from scolarite.apprenants where id = new.apprenant_id;

  if not found then
    raise exception 'Ce militaire est introuvable.';
  end if;
  if fiche.type <> 'personnel' then
    raise exception
      'Les mouvements ne se tiennent que pour le personnel de l''école.';
  end if;

  new.cree_par := coalesce(auth.uid(), new.cree_par);
  new.statut_avant := fiche.statut;
  new.position_avant := fiche.position_statutaire;
  new.service_avant := fiche.service_affectation;
  new.unite_avant := fiche.unite;
  new.service_apres := nullif(trim(new.service_apres), '');
  new.unite_accueil := nullif(trim(new.unite_accueil), '');

  case new.nature
    when 'affectation', 'retour' then
      update scolarite.apprenants set
        statut = 'actif',
        position_statutaire = 'PERSONNEL AU SERVICE',
        unite = 'ENSOA',
        service_affectation = coalesce(new.service_apres, service_affectation)
      where id = new.apprenant_id;
    when 'mutation' then
      update scolarite.apprenants set
        service_affectation = new.service_apres
      where id = new.apprenant_id;
    when 'mise_a_disposition' then
      update scolarite.apprenants set
        statut = 'actif',
        position_statutaire = 'MIS A DISPOSITION',
        service_affectation = new.service_apres
      where id = new.apprenant_id;
    when 'reversement' then
      update scolarite.apprenants set
        statut = 'reverse',
        unite = new.unite_accueil,
        -- Celui qui est rendu à une autre unité cesse d'être un nouvel
        -- affecté de celle-ci.
        nouvel_affecte = false
      where id = new.apprenant_id;
  end case;

  return new;
end $$;

drop trigger if exists porter_mouvement_personnel
  on scolarite.mouvements_personnel;
create trigger porter_mouvement_personnel
  before insert on scolarite.mouvements_personnel
  for each row execute function scolarite.porter_mouvement_personnel();

-- --- 3. Qui écrit la colonne ----------------------------------------------
--
-- Personne de nouveau : les politiques d'écriture d'`apprenants` suffisent
-- et disent déjà ce que l'école voulait. L'administrateur écrit partout ;
-- `apprenants_update_chef_division` (20260829010018) ouvre l'écriture au
-- chef de division sur son propre effectif — pour le personnel, c'est le
-- chef du bureau RH de la Division de Commandement et Logistique. Soit,
-- mot pour mot, « l'administrateur ou le GRH ».
--
-- Il n'existe pas de rôle `grh` dans `socle.app_role` (admin,
-- chef_division, instructeur, eleve_stagiaire, medecin,
-- commandant_brigade, commandant_promotion) et cette migration n'en crée
-- pas : en ajouter un déplacerait bien plus que ce titre.

-- ===========================================================================
-- CONTRÔLES — à lancer après la migration, et à me rapporter.
-- ===========================================================================

-- (a) La colonne est là, non nulle, fausse par défaut.
--     ATTENDU : nouvel_affecte / boolean / NO / false.
select column_name, data_type, is_nullable, column_default
  from information_schema.columns
 where table_schema = 'scolarite'
   and table_name = 'apprenants'
   and column_name = 'nouvel_affecte';

-- (b) Aucun militaire déjà en place n'est devenu nouvel affecté.
--     ATTENDU : 0.
select count(*) as anciens_devenus_nouveaux
  from scolarite.apprenants
 where nouvel_affecte;

-- (c) Le reversement éteint bien le titre dans la fonction.
--     ATTENDU : true.
select pg_get_functiondef(oid) like '%nouvel_affecte = false%'
       as reversement_eteint_le_titre
  from pg_proc
 where oid = 'scolarite.porter_mouvement_personnel()'::regprocedure;

-- (d) Qui l'école compte aujourd'hui, et qui elle a rendu.
--     Les « presents » sont l'effectif que la Situation de Prise d'Armes
--     doit désormais afficher ; les « reverses » sont ceux qu'elle cessera
--     de compter. La somme des deux est ce qu'elle affichait avant.
select
  count(*) filter (where statut <> 'reverse')  as presents,
  count(*) filter (where statut =  'reverse')  as reverses,
  count(*)                                     as total_des_fiches
  from scolarite.apprenants
 where type = 'personnel';

-- (e) Nommément, ceux que l'école a rendus — c'est l'historique que la
--     sous-rubrique « Arrivées et départs » affichera.
select a.matricule, a.nom, a.prenom, a.unite as unite_d_accueil,
       m.date_effet as reverse_le, m.reference
  from scolarite.apprenants a
  left join lateral (
    select date_effet, reference
      from scolarite.mouvements_personnel
     where apprenant_id = a.id and nature = 'reversement'
     order by date_effet desc limit 1
  ) m on true
 where a.type = 'personnel' and a.statut = 'reverse'
 order by m.date_effet desc nulls last, a.nom;
