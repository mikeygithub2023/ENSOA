-- Lecture seule : les comptes de cadre rattachés à une fiche d'élève, et les
-- règles de lecture des notifications (30/12/2026). Ne modifie rien.
-- Le SQL Editor ne montre que ce dernier résultat : tout tient en une ligne.
select
  (select count(*)
     from scolarite.apprenants a
     join socle.profiles pr on pr.id = a.profile_id
     where pr.role <> 'eleve_stagiaire') as comptes_de_cadre_sur_une_fiche,
  (select string_agg(
            coalesce(pr.prenom, '') || ' ' || coalesce(pr.nom, '')
              || ' (' || pr.role::text || ') sur la fiche '
              || coalesce(a.matricule, '?') || ' '
              || coalesce(a.nom, '') || ' ' || coalesce(a.prenom, ''),
            ' ; ')
     from scolarite.apprenants a
     join socle.profiles pr on pr.id = a.profile_id
     where pr.role <> 'eleve_stagiaire') as lesquels,
  (select string_agg(policyname || ' : ' || coalesce(qual, ''), ' | ')
     from pg_policies
     where schemaname = 'socle' and tablename = 'notifications'
       and cmd in ('SELECT', 'ALL')) as regles_de_lecture;
