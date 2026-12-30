-- ============================================================================
-- Efface le catalogue et les évaluations (demande de l'école, 30/12/2026),
-- pour repartir sur les nouvelles règles : Matières, Modules interarmes et
-- Stages au catalogue, coefficient fixé à la saisie.
--
-- ⚠ IRRÉVERSIBLE. Aucune copie n'est gardée.
-- ⚠ À LANCER APRÈS la migration 20261230090000_le_catalogue_se_range_en_trois
--   (le script coupe un déclencheur que cette migration pose).
--
-- CE QUI EST EFFACÉ :
--   - les matières du catalogue (scolarite.matieres) ;
--   - les affectations par phase et leurs coefficients
--     (scolarite.matiere_modules) ;
--   - les modules, leurs sous-modules, les contrôles continus et les examens
--     (scolarite.controles hors Sport), avec leurs notes ;
--   - les séances de sport programmées (Grimper, CROSS…) et ce qui s'y
--     rattache — performances et notes.
--
-- CE QUI RESTE : les activités sportives et leurs barèmes, le module Sport
-- de chaque phase (la base le recrée d'office, il doit exister), les cours,
-- exercices et devoirs — qui perdent seulement leur lien vers une matière
-- effacée : leur champ « matière » redevient vide.
--
-- POURQUOI ON SUSPEND DES DÉCLENCHEURS. Une phase close refuse qu'on touche
-- à ses contrôles, séances, notes ou cours (`phase_ouverte`), et chaque note
-- effacée préviendrait celui qui en avait demandé la suppression. On les
-- coupe le temps de l'effacement, dans la même transaction : si quoi que ce
-- soit échoue, rien n'est effacé et ils sont remis tels quels.
--
-- À coller tel quel dans le SQL Editor. Le dernier résultat doit être
-- 0 | 0 | 0 | 0 | 0 | 0.
-- ============================================================================

begin;

alter table scolarite.notes disable trigger phase_ouverte;
alter table scolarite.notes disable trigger notifier_suppression_note;
alter table scolarite.performances_sportives disable trigger phase_ouverte;
alter table scolarite.performances_sportives disable trigger sync_note_performance;
alter table scolarite.seances_sportives disable trigger phase_ouverte;
alter table scolarite.sous_modules disable trigger phase_ouverte;
alter table scolarite.controle_matieres disable trigger phase_ouverte;
alter table scolarite.controles disable trigger phase_ouverte;
alter table scolarite.cours disable trigger phase_ouverte;

-- Les séances de sport : le sous-module emporte séance, performances, notes.
delete from scolarite.sous_modules where nature = 'sport';

-- Les évaluations hors Sport : sous-modules, notes et matières suivent.
delete from scolarite.controles where type <> 'sport';

-- Les cours gardent leur contenu, sans matière.
update scolarite.cours set matiere_id = null where matiere_id is not null;

delete from scolarite.matiere_modules;
delete from scolarite.matieres;

alter table scolarite.notes enable trigger phase_ouverte;
alter table scolarite.notes enable trigger notifier_suppression_note;
alter table scolarite.performances_sportives enable trigger phase_ouverte;
alter table scolarite.performances_sportives enable trigger sync_note_performance;
alter table scolarite.seances_sportives enable trigger phase_ouverte;
alter table scolarite.sous_modules enable trigger phase_ouverte;
alter table scolarite.controle_matieres enable trigger phase_ouverte;
alter table scolarite.controles enable trigger phase_ouverte;
alter table scolarite.cours enable trigger phase_ouverte;

commit;

select
  (select count(*) from scolarite.matieres) as matieres,
  (select count(*) from scolarite.matiere_modules) as affectations,
  (select count(*) from scolarite.controles where type <> 'sport') as evaluations,
  (select count(*) from scolarite.sous_modules) as sous_modules_et_seances,
  (select count(*) from scolarite.notes) as notes,
  (select count(*) from scolarite.cours where matiere_id is not null) as cours_lies;
