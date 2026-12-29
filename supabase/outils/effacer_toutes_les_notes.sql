-- ============================================================================
-- Efface TOUTES les notes enregistrées (demande de l'école, 29/12/2026).
--
-- ⚠ IRRÉVERSIBLE. Aucune copie n'est gardée.
--
-- CE QUI EST EFFACÉ :
--   - les notes des contrôles continus, examens et modules (scolarite.notes),
--     notes sportives comprises, et les demandes de suppression qui s'y
--     rattachaient ;
--   - les performances sportives saisies (scolarite.performances_sportives) ;
--   - les copies des devoirs QCM et leurs réponses
--     (scolarite.qcm_participations, scolarite.qcm_reponses) ;
--   - les contrôles d'essai posés pour ADAYE (« ESSAI - a supprimer… »,
--     supabase/outils/notes_essai_adaye.sql) : ce ne sont pas de vrais
--     contrôles, ils n'ont pas à rester une fois leurs notes parties.
--
-- CE QUI RESTE : les vrais contrôles, les modules, les séances de sport
-- programmées (le CROSS du 01/09/2026, par exemple), les barèmes, les devoirs
-- et leurs questions. On pourra donc ressaisir les notes dessus.
--
-- POURQUOI ON SUSPEND DES DÉCLENCHEURS. Une phase close refuse qu'on touche à
-- ses notes (`phase_ouverte`), et chaque note effacée préviendrait celui qui
-- en avait demandé la suppression (`notifier_suppression_note`). On les coupe
-- le temps de l'effacement, dans la même transaction : si quoi que ce soit
-- échoue, rien n'est effacé et ils sont remis tels quels.
--
-- À coller tel quel dans le SQL Editor. Le dernier résultat doit être
-- 0 | 0 | 0 | 0.
-- ============================================================================

begin;

alter table scolarite.notes disable trigger phase_ouverte;
alter table scolarite.notes disable trigger notifier_suppression_note;
alter table scolarite.performances_sportives disable trigger phase_ouverte;
alter table scolarite.performances_sportives disable trigger sync_note_performance;

delete from scolarite.qcm_participations;
delete from scolarite.performances_sportives;
delete from scolarite.notes;

alter table scolarite.controles disable trigger phase_ouverte;
delete from scolarite.controles where libelle like 'ESSAI - a supprimer%';
alter table scolarite.controles enable trigger phase_ouverte;

alter table scolarite.notes enable trigger phase_ouverte;
alter table scolarite.notes enable trigger notifier_suppression_note;
alter table scolarite.performances_sportives enable trigger phase_ouverte;
alter table scolarite.performances_sportives enable trigger sync_note_performance;

commit;

select
  (select count(*) from scolarite.notes) as notes,
  (select count(*) from scolarite.performances_sportives) as performances,
  (select count(*) from scolarite.qcm_participations) as copies_qcm,
  (select count(*) from scolarite.controles
    where libelle like 'ESSAI - a supprimer%') as controles_essai;
