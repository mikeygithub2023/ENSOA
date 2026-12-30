-- Le petit monde des épreuves de 20261230140000_un_devoir_se_compose_d_une_traite.sql.
-- ⚠ À NE JAMAIS LANCER SUR LA BASE DE L'ÉCOLE : PostgreSQL jetable seulement.
--   docker run -d --rm --name pgdev -e POSTGRES_PASSWORD=x postgres:16-alpine
--   (MSYS_NO_PATHCONV=1 sous Git Bash) docker cp ce fichier, la migration, puis les épreuves ;
--   psql -f socle, psql -f migration, psql -f épreuves. Douze issues attendues, lues à l'œil.
create schema scolarite; create schema socle; create schema auth;
create role authenticated;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table scolarite.cours (id uuid primary key, type text, date_seance timestamptz, date_remise timestamptz, duree_minutes int, matiere_id uuid);
create table scolarite.apprenants (id uuid primary key, profile_id uuid, statut text default 'actif');
create table scolarite.qcm_questions (id uuid primary key, devoir_id uuid, ordre int default 0, enonce text);
create table scolarite.qcm_propositions (id uuid primary key, question_id uuid, ordre int default 0, texte text, correcte boolean);
create table scolarite.qcm_participations (id uuid primary key default gen_random_uuid(), devoir_id uuid, apprenant_id uuid, commence_le timestamptz, terminee_at timestamptz, note int, bareme int, hors_delai boolean default false, unique(devoir_id, apprenant_id));
create table scolarite.qcm_reponses (participation_id uuid, proposition_id uuid);
create function scolarite.mon_apprenant_pour(p uuid) returns uuid language sql stable as $$ select a.id from scolarite.apprenants a where a.profile_id = auth.uid() $$;
create function scolarite.peut_gerer_le_cours(p uuid) returns boolean language sql stable as $$ select true $$;
-- un élève, un devoir de 2 questions
insert into scolarite.apprenants values ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000f1');
insert into scolarite.cours values ('00000000-0000-0000-0000-0000000000d1','devoir', now() - interval '1 hour', now() + interval '1 hour', 30, null);
insert into scolarite.qcm_questions values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000d1',0,'Q1'),('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000d1',1,'Q2');
insert into scolarite.qcm_propositions values
 ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000b1',0,'bonne',true),
 ('00000000-0000-0000-0000-0000000000c2','00000000-0000-0000-0000-0000000000b1',1,'fausse',false),
 ('00000000-0000-0000-0000-0000000000c3','00000000-0000-0000-0000-0000000000b2',0,'bonne',true),
 ('00000000-0000-0000-0000-0000000000c4','00000000-0000-0000-0000-0000000000b2',1,'fausse',false);
