-- ÉPREUVES de scolarite.qcm_sujet — le sujet mélangé pour chaque élève.
--
-- ⚠ À NE JAMAIS LANCER SUR LA BASE DE L'ÉCOLE. Ces épreuves s'exécutent sur
-- un PostgreSQL jetable, dans cet ordre exact :
--
--   docker run -d --rm --name pgqcm -e POSTGRES_PASSWORD=x postgres:16-alpine
--   docker cp supabase/outils/epreuves_qcm_melange_socle.sql pgqcm:/socle.sql
--   docker cp supabase/outils/epreuves_qcm_melange.sql pgqcm:/epreuves.sql
--   docker cp supabase/migrations/20261130000000_le_qcm_se_melange_pour_chaque_eleve.sql pgqcm:/migration.sql
--   docker exec pgqcm psql -U postgres -q -f /socle.sql
--   docker exec pgqcm psql -U postgres -q -f /migration.sql
--   docker exec pgqcm psql -U postgres    -f /epreuves.sql
--   docker stop pgqcm
--
-- L'ordre compte : la migration ne peut pas se poser avant les tables, et
-- les épreuves pas avant la migration.
--
-- Ce que les neuf épreuves établissent, et pourquoi chacune compte :
--
--   1. Le même élève retrouve son sujet à l'identique — sans quoi un
--      rafraîchissement renumérote sa copie sous ses yeux. C'est l'épreuve
--      qu'une version tirée à `random()` échoue.
--   2-4. Deux élèves de la même classe reçoivent des ordres différents,
--      questions ET propositions. C'est l'épreuve que l'ancienne version,
--      triée sur `ordre`, échoue.
--   5-6. Rien ne se perd, rien ne se double, les rangs rendus se suivent.
--   7. La bonne réponse ne reste pas en tête des dix questions.
--   8-9. Le cloisonnement tient : ni un élève d'une autre classe, ni un
--      compte sans fiche apprenant ne reçoit le sujet. La fonction
--      contourne RLS ; c'est elle seule qui garde la porte.

\set ON_ERROR_STOP on

create function pg_temp.sujet(p_uid text)
returns table (qid uuid, qrang integer, pid uuid, prang integer)
language plpgsql as $$
begin
  perform set_config('test.uid', p_uid, false);
  return query
    select s.question_id, s.question_ordre, s.proposition_id, s.proposition_ordre
    from scolarite.qcm_sujet('00000000-0000-0000-0000-0000000000c1'::uuid) s;
end $$;

-- La signature du sujet d'un élève : l'ordre exact, questions et
-- propositions, tel qu'il le lit.
create function pg_temp.signature(p_uid text) returns text
language sql as $$
  select string_agg(qid::text || ':' || pid::text, '>' order by qrang, prang)
  from pg_temp.sujet(p_uid);
$$;

do $$
declare
  a1 text; a2 text; b text; vide text;
  n integer;
begin
  a1 := pg_temp.signature('00000000-0000-0000-0000-0000000000f1');
  a2 := pg_temp.signature('00000000-0000-0000-0000-0000000000f1');
  b  := pg_temp.signature('00000000-0000-0000-0000-0000000000f2');

  -- 1. Stable : le même élève retrouve son sujet, à l'identique.
  if a1 is distinct from a2 then
    raise exception 'ECHEC 1 : le sujet change entre deux appels du même élève';
  end if;
  raise notice 'OK 1 — le même élève retrouve exactement son sujet';

  -- 2. Propre à chacun : son voisin n'a pas le même.
  if a1 = b then
    raise exception 'ECHEC 2 : deux élèves reçoivent le même ordre';
  end if;
  raise notice 'OK 2 — deux élèves de la même classe reçoivent des ordres différents';

  -- 3. L'ordre des QUESTIONS diffère, pas seulement celui des propositions.
  select count(*) into n from (
    select qid, qrang from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1') group by 1,2
    except
    select qid, qrang from pg_temp.sujet('00000000-0000-0000-0000-0000000000f2') group by 1,2
  ) d;
  if n = 0 then
    raise exception 'ECHEC 3 : les questions sortent dans le même ordre pour les deux';
  end if;
  raise notice 'OK 3 — % question(s) sur 10 changent de numéro d''un élève à l''autre', n;

  -- 4. L'ordre des PROPOSITIONS diffère aussi.
  select count(*) into n from (
    select pid, prang from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1')
    except
    select pid, prang from pg_temp.sujet('00000000-0000-0000-0000-0000000000f2')
  ) d;
  if n = 0 then
    raise exception 'ECHEC 4 : les propositions sortent dans le même ordre';
  end if;
  raise notice 'OK 4 — % proposition(s) sur 40 changent de place', n;

  -- 5. Rien ne se perd : 10 questions, 40 propositions, les mêmes.
  select count(*) into n from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1');
  if n <> 40 then
    raise exception 'ECHEC 5 : % lignes servies au lieu de 40', n;
  end if;
  select count(*) into n from (
    select distinct pid from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1')
    except select id from scolarite.qcm_propositions
  ) d;
  if n <> 0 then
    raise exception 'ECHEC 5 : % proposition(s) servie(s) qui n''existent pas', n;
  end if;
  raise notice 'OK 5 — les 10 questions et leurs 40 propositions sont servies, sans doublon ni perte';

  -- 6. Les rangs se suivent : 0..9 pour les questions, 0..3 par question.
  select count(*) into n from (
    select distinct qrang from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1')
  ) d;
  if n <> 10 then
    raise exception 'ECHEC 6 : % numéros de question distincts au lieu de 10', n;
  end if;
  select count(*) into n from (
    select qid from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1')
    group by qid having array_agg(prang order by prang) <> array[0,1,2,3]
  ) d;
  if n <> 0 then
    raise exception 'ECHEC 6 : % question(s) dont les propositions ne sont pas numérotées 0..3', n;
  end if;
  raise notice 'OK 6 — les rangs rendus sont contigus : 0..9, et 0..3 par question';

  -- 7. La bonne réponse ne reste pas en tête : elle l'était pour les dix.
  select count(*) into n
  from pg_temp.sujet('00000000-0000-0000-0000-0000000000f1') s
  join scolarite.qcm_propositions p on p.id = s.pid
  where p.correcte and s.prang = 0;
  if n = 10 then
    raise exception 'ECHEC 7 : la bonne réponse est encore en tête des 10 questions';
  end if;
  raise notice 'OK 7 — la bonne réponse n''arrive en tête que de % question(s) sur 10', n;

  -- 8. Le cloisonnement tient : un élève d'une autre classe ne reçoit rien.
  vide := pg_temp.signature('00000000-0000-0000-0000-0000000000f3');
  if vide is not null then
    raise exception 'ECHEC 8 : un élève d''une autre classe reçoit le sujet';
  end if;
  raise notice 'OK 8 — un élève d''une autre classe ne reçoit rien';

  -- 9. Un compte sans fiche apprenant non plus.
  vide := pg_temp.signature('00000000-0000-0000-0000-0000000000ff');
  if vide is not null then
    raise exception 'ECHEC 9 : un compte sans fiche apprenant reçoit le sujet';
  end if;
  raise notice 'OK 9 — un compte sans fiche apprenant ne reçoit rien';

  raise notice '--- LES 9 ÉPREUVES PASSENT ---';
end $$;
