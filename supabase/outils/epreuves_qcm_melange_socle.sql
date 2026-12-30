-- Le petit monde sur lequel s'éprouve scolarite.qcm_sujet : trois élèves, un
-- devoir de dix questions à quatre propositions, la bonne réponse en
-- première place partout — comme le modèle l'écrivait.
--
-- ⚠ À NE JAMAIS LANCER SUR LA BASE DE L'ÉCOLE. Voir le mode d'emploi en tête
-- de `epreuves_qcm_melange.sql`, qui porte les épreuves elles-mêmes. La
-- garde ci-dessous refuse de s'exécuter là où la scolarité porte déjà des
-- apprenants.
do $garde$
begin
  if exists (select 1 from information_schema.tables
             where table_schema = 'scolarite' and table_name = 'apprenants')
  then
    raise exception
      'REFUS : ce schéma existe déjà. Ces épreuves ne se lancent que sur un '
      'PostgreSQL jetable.';
  end if;
end $garde$;

create schema scolarite;
create schema socle;
create schema auth;

-- L'appelant, tel que Supabase le fournit.
create function auth.uid() returns uuid
language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;

create table scolarite.cours (id uuid primary key, classe_id uuid);
create table scolarite.apprenants (
  id uuid primary key, classe_id uuid, profile_id uuid
);
create table scolarite.qcm_questions (
  id uuid primary key, devoir_id uuid, ordre integer, enonce text
);
create table scolarite.qcm_propositions (
  id uuid primary key, question_id uuid, ordre integer,
  texte text, correcte boolean
);
create role authenticated;

-- Un devoir de dix questions à quatre propositions, deux élèves de la même
-- classe, un troisième d'une autre.
insert into scolarite.cours values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000a1');

insert into scolarite.apprenants values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000f1'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000f2'),
  ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-0000000000a9', '00000000-0000-0000-0000-0000000000f3');

insert into scolarite.qcm_questions
select
  ('10000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
  '00000000-0000-0000-0000-0000000000c1',
  i - 1,
  'Question ' || i
from generate_series(1, 10) i;

insert into scolarite.qcm_propositions
select
  ('20000000-0000-0000-0000-0000' || lpad(i::text, 4, '0') || lpad(j::text, 4, '0'))::uuid,
  ('10000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
  j - 1,
  'Q' || i || ' proposition ' || j,
  j = 1  -- la bonne réponse en première place, comme le modèle l'écrivait
from generate_series(1, 10) i, generate_series(1, 4) j;
