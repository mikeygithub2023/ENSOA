-- ============================================================================
-- QUI VOIT QUOI — l'état des lieux de la RLS, à passer dans le SQL Editor
-- ============================================================================
--
-- POURQUOI CE FICHIER EXISTE
--
-- Le 20/12/2026, on s'est aperçu que le médecin lisait TOUTES les notes et
-- TOUS les contrôles de l'école. Pas à la suite d'une décision : une ligne
-- `socle.current_role() in ('admin', 'medecin')` avait été recopiée d'une
-- table à l'autre. Elle est restée des mois. Rien ne l'a signalée, parce que
-- RIEN NE SURVEILLE LA RLS DANS CE DÉPÔT : aucune épreuve ne la couvre, et
-- une migration peut élargir une politique sans que rien ne proteste.
--
-- ⚠ NE CONCLUEZ JAMAIS DEPUIS LES MIGRATIONS. SEUL `pg_policies` COMPTE.
--
-- Au premier passage, j'ai lu `supabase/migrations/*.sql` pour expliquer les
-- lignes sans rôle, et j'y ai vu `using (auth.role() = 'authenticated')` sur
-- presque toute la logistique. J'en ai conclu que n'importe quel compte
-- connecté, élèves compris, lisait le parc, les soutes et le personnel.
--
-- **C'était faux.** Les migrations contiennent des `create policy` qui ont
-- été REMPLACÉS depuis. L'état vivant, lui, ne montre ce motif que sur DEUX
-- lignes : `logistique.demande_reparation` et `logistique.panne`, en SELECT.
--
-- La leçon tient en une phrase, et elle vaut pour tout le fichier : une
-- migration dit ce qu'on a voulu un jour, `pg_policies` dit ce qui garde la
-- base ce matin. Ce sont deux choses différentes.
--
-- ⚠ IL Y A DEUX SYSTÈMES DE RÔLES, ET ILS NE SE PARLENT PAS
--
--   socle.app_role   via socle.current_role()        -> scolarite, socle
--     admin, chef_division, instructeur, eleve_stagiaire, medecin,
--     commandant_brigade, commandant_promotion
--
--   socle.user_role  via socle.current_user_role()   -> logistique
--     chef_soutien_technique, soutien_petrolier, garage, armurerie,
--     poste_police, officier_adjoint, sante, administrateur
--
-- Noter `admin` d'un côté et `administrateur` de l'autre : deux énumérations
-- distinctes, deux fonctions distinctes, des noms qui se ressemblent.
--
-- La première version de ce fichier ne connaissait que le premier système, et
-- rendait donc « aucun rôle cité » sur TOUTE la logistique — soixante tables
-- muettes. Un outil de contrôle qui ignore la moitié de ce qu'il contrôle est
-- pire qu'absent : il rassure. Les deux listes sont maintenant réunies dans
-- la CTE `roles_connus`.
--
-- SI L'UN DES DEUX ENUM GAGNE UNE VALEUR, AJOUTEZ-LA À `roles_connus` DANS
-- LES DEUX REQUÊTES. Un rôle oublié ne lève aucune erreur : il devient
-- simplement invisible, et c'est exactement la panne que ce fichier existe
-- pour empêcher.
--
-- ⚠ CE QUE CECI N'EST PAS
--
-- Ce n'est PAS une preuve. C'est une lecture TEXTUELLE des expressions, pas
-- leur évaluation. `current_role() <> 'medecin'` fait apparaître le médecin
-- comme cité alors que la politique l'EXCLUT : le sens est inversé. Un rôle
-- atteint à travers une fonction ou une vue n'apparaît pas du tout. Les
-- politiques permissives s'additionnent (OU), les restrictives se cumulent
-- (ET).
--
-- C'est une CARTE À LIRE DES YEUX, qui montre où regarder. Une case
-- surprenante est une question, pas un verdict — et une case rassurante
-- n'est pas un feu vert.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- 1. LA CARTE, triée par danger décroissant.
--
-- Les deux premières colonnes sont les alarmes :
--
--   tout_compte_connecte  une politique dit `auth.role() = 'authenticated'`.
--                         CE N'EST PAS UN CONTRÔLE DE RÔLE. Tout compte
--                         ouvert passe — y compris un élève, puisque
--                         l'espace élève s'authentifie sur la même base.
--                         Et le GRANT ne retient rien derrière : la
--                         migration du socle pose `grant select, insert,
--                         update, delete on all tables in schema logistique
--                         to authenticated`.
--   toujours_vrai         une politique dit `true`. Même effet, en plus franc.
--
-- `roles_cites` donne en clair les rôles nommés, les deux vocabulaires mêlés
-- puisqu'une table n'en emploie qu'un. `sans_role` compte les politiques qui
-- n'en nomment aucun : souvent légitime (« je ne vois que ma propre fiche »,
-- via auth.uid()), parfois une porte ouverte.
-- ----------------------------------------------------------------------------
with roles_connus(nom) as (
  values ('admin'), ('chef_division'), ('instructeur'), ('eleve_stagiaire'),
         ('medecin'), ('commandant_brigade'), ('commandant_promotion'),
         ('chef_soutien_technique'), ('soutien_petrolier'), ('garage'),
         ('armurerie'), ('poste_police'), ('officier_adjoint'), ('sante'),
         ('administrateur')
),
p as (
  select schemaname || '.' || tablename as objet,
         cmd,
         policyname,
         coalesce(qual, '') || ' ' || coalesce(with_check, '') as expr
    from pg_policies
   where schemaname in ('socle', 'scolarite', 'logistique')
),
r as (
  select p.objet,
         p.cmd,
         p.expr,
         (select string_agg(rc.nom, ', ' order by rc.nom)
            from roles_connus rc
           where p.expr like '%''' || rc.nom || '''%') as roles
    from p
)
select objet,
       cmd,
       count(*)                                                 as politiques,
       bool_or(expr ~ 'auth\.role\(\)\s*=\s*''authenticated''') as tout_compte_connecte,
       bool_or(btrim(expr) = 'true')                            as toujours_vrai,
       string_agg(distinct roles, '  /  ')                      as roles_cites,
       count(*) filter (where roles is null)                    as sans_role
  from r
 group by objet, cmd
 order by tout_compte_connecte desc, toujours_vrai desc, sans_role desc,
          objet, cmd;


-- ----------------------------------------------------------------------------
-- 2. LE DÉTAIL DES POLITIQUES QUI NE NOMMENT AUCUN RÔLE.
--
-- À juger une par une. Deux cas très différents se cachent ici :
--   - `auth.uid() = ...` : l'utilisateur ne voit que ce qui le concerne.
--     C'est bien, et c'est la forme la plus sûre qui soit.
--   - `auth.role() = 'authenticated'` ou `true` : TOUT COMPTE CONNECTÉ y
--     accède, quel que soit son rôle, élèves compris.
-- ----------------------------------------------------------------------------
with roles_connus(nom) as (
  values ('admin'), ('chef_division'), ('instructeur'), ('eleve_stagiaire'),
         ('medecin'), ('commandant_brigade'), ('commandant_promotion'),
         ('chef_soutien_technique'), ('soutien_petrolier'), ('garage'),
         ('armurerie'), ('poste_police'), ('officier_adjoint'), ('sante'),
         ('administrateur')
)
select pp.schemaname || '.' || pp.tablename as objet,
       pp.policyname,
       pp.cmd,
       pp.permissive,
       coalesce(pp.qual, pp.with_check)     as expression
  from pg_policies pp
 where pp.schemaname in ('socle', 'scolarite', 'logistique')
   and not exists (
         select 1
           from roles_connus rc
          where coalesce(pp.qual, '') || ' ' || coalesce(pp.with_check, '')
                like '%''' || rc.nom || '''%')
 order by objet, pp.policyname;


-- ----------------------------------------------------------------------------
-- 3. LES TABLES SANS GARDE DU TOUT.
--
-- Le trou que les deux requêtes précédentes ne peuvent PAS voir : elles
-- lisent `pg_policies`, donc une table sans la moindre politique n'y figure
-- pas, et une table dont la RLS est désactivée non plus. Ce sont pourtant
-- les deux cas les plus graves.
--
--   rls_active = false  →  la RLS ne s'applique pas. Toute personne
--                          connectée lit et écrit la table entière, quelles
--                          que soient les politiques écrites par ailleurs.
--   politiques  = 0     →  RLS active mais aucune politique : plus personne
--                          ne passe (sauf le propriétaire et service_role).
--                          Un écran vide sans message en est le symptôme.
--
-- LE RÉSULTAT ATTENDU NE PORTE QUE DES LIGNES « ATTENDU ». Une ligne
-- « A EXPLIQUER » est un vrai constat.
--
-- Pourquoi une colonne de verdict plutôt qu'un filtre : écarter d'office le
-- cas connu le rendrait invisible, et nul ne verrait le jour où sa RLS
-- serait désactivée. Mais le laisser paraître nu obligeait à re-chercher,
-- à chaque contrôle, pourquoi il est là — et une alarme qu'on réexplique
-- chaque fois finit par ne plus être lue. Elle paraît donc, mais elle se
-- nomme.
-- ----------------------------------------------------------------------------
select n.nspname || '.' || c.relname as objet,
       c.relrowsecurity              as rls_active,
       count(pol.polname)            as politiques,
       case
         when n.nspname = 'socle' and c.relname = 'secrets'
              and c.relrowsecurity and count(pol.polname) = 0
           then 'ATTENDU : coffre a secrets, lu seulement par des fonctions '
                || 'security definer. Aucune politique a dessein, et revoke '
                || 'all sur authenticated et anon (migration du 10/09/2026).'
         else 'A EXPLIQUER'
       end                           as verdict
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  left join pg_policy pol on pol.polrelid = c.oid
 where c.relkind = 'r'
   and n.nspname in ('socle', 'scolarite', 'logistique')
 group by n.nspname, c.relname, c.relrowsecurity
having c.relrowsecurity is false
    or count(pol.polname) = 0
 order by c.relrowsecurity, objet;


-- ----------------------------------------------------------------------------
-- 4. AUCUNE POLITIQUE NE SE CONTENTE D'UN JETON.
--
-- C'est la seule requête du fichier qui soit une ÉPREUVE et non une carte :
-- elle ne demande aucune interprétation. Son résultat attendu est VIDE, et
-- toute ligne est un défaut.
--
-- Elle cherche les deux prédicats qui ne vérifient rien :
--   `auth.role() = 'authenticated'`  posséder un jeton quelconque ;
--   `true`                           la même chose, en plus franc.
--
-- POURQUOI ELLE EXISTE. La migration 20260910080000 « Être connecté ne
-- suffit plus » a converti vingt-deux politiques. Deux lui ont échappé —
-- `logistique.demande_reparation` et `logistique.panne` — et personne ne
-- s'en est aperçu pendant trois mois, parce que RIEN NE VÉRIFIAIT SON
-- PROPRE TRAVAIL. Elles ont été corrigées le 20/12/2026 par la migration
-- 20261220100000, et ce balayage est passé à zéro ligne ce jour-là.
--
-- Une migration qui ferme une porte devrait toujours laisser derrière elle
-- de quoi prouver qu'elle l'a fermée. C'est ce que fait cette requête-ci.
-- Passez-la après chaque migration qui touche aux politiques.
--
-- ⚠ Noter que `auth.role()` NE VÉRIFIE PAS `actif`, là où
-- `socle.est_de_l_ecole()` le fait. C'est ce qui rendait ces deux politiques
-- lisibles par un compte désactivé ou radié, même l'inscription libre
-- fermée.
-- ----------------------------------------------------------------------------
select schemaname || '.' || tablename as objet,
       policyname,
       cmd,
       coalesce(qual, with_check) as expression
  from pg_policies
 where schemaname in ('socle', 'scolarite', 'logistique')
   and (coalesce(qual, '') || ' ' || coalesce(with_check, '') ~ 'auth\.role\(\)'
        or btrim(coalesce(qual, '')) = 'true'
        or btrim(coalesce(with_check, '')) = 'true')
 order by objet, policyname;
