-- Épreuves de la règle « un devoir se compose d'une traite » (30/12/2026).
-- Mode d'emploi en tête de epreuves_devoir_d_une_traite_socle.sql.
\set ON_ERROR_STOP on
set test.uid = '00000000-0000-0000-0000-0000000000f1';
\set d '''00000000-0000-0000-0000-0000000000d1'''
-- 1. ouverture
select '1 ouvrir' as e, etat, secondes_restantes between 1790 and 1800 as chrono from scolarite.qcm_ouvrir(:d);
select '1b sujet lisible' as e, count(*) = 4 as ok from scolarite.qcm_sujet(:d);
-- 2. réouverture dans la minute, copie vierge : pardonnée
select '2 reouvrir vierge' as e, etat from scolarite.qcm_ouvrir(:d);
-- 3. enregistrer une bonne case
select '3 enregistrer' as e, scolarite.qcm_enregistrer(:d, array['00000000-0000-0000-0000-0000000000c1']::uuid[]) as ouverte;
-- 4. réouverture avec réponse : fermée pour reprise, et la fermeture TIENT
select '4 reprise' as e, etat from scolarite.qcm_ouvrir(:d);
select '4b motif/note' as e, motif_fermeture, note, bareme, terminee_at is not null as close from scolarite.qcm_participations;
select '4c sujet fermé' as e, count(*) = 0 as ok from scolarite.qcm_sujet(:d);
select '4d deja remis' as e, etat from scolarite.qcm_ouvrir(:d);
select '4e enregistrer sur copie close' as e, scolarite.qcm_enregistrer(:d, array['00000000-0000-0000-0000-0000000000c3']::uuid[]) as ouverte;
-- 5. sortie
delete from scolarite.qcm_reponses; delete from scolarite.qcm_participations;
select '5 ouvrir' as e, etat from scolarite.qcm_ouvrir(:d);
select scolarite.qcm_quitter(:d, array['00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c4']::uuid[]);
select '5b sortie' as e, motif_fermeture, note from scolarite.qcm_participations;
select scolarite.qcm_quitter(:d, array[]::uuid[]);
select '5c rejouée, rien ne bouge' as e, motif_fermeture, note from scolarite.qcm_participations;
-- 6. temps écoulé : remise tardive ne prend pas les réponses envoyées
delete from scolarite.qcm_reponses; delete from scolarite.qcm_participations;
select '6 ouvrir' as e, etat from scolarite.qcm_ouvrir(:d);
select scolarite.qcm_enregistrer(:d, array['00000000-0000-0000-0000-0000000000c2']::uuid[]);
update scolarite.qcm_participations set commence_le = now() - interval '31 minutes';
select scolarite.qcm_remettre(:d, array['00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c3']::uuid[]);
select '6b temps ecoule' as e, motif_fermeture, note from scolarite.qcm_participations;
-- 7. remise normale
delete from scolarite.qcm_reponses; delete from scolarite.qcm_participations;
select '7 ouvrir' as e, etat from scolarite.qcm_ouvrir(:d);
select scolarite.qcm_remettre(:d, array['00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c3']::uuid[]);
select '7b remise' as e, motif_fermeture, note, bareme from scolarite.qcm_participations;
-- 8. échéance passée / pas encore
delete from scolarite.qcm_reponses; delete from scolarite.qcm_participations;
update scolarite.cours set date_remise = now() - interval '1 minute';
select '8 echeance' as e, etat from scolarite.qcm_ouvrir(:d);
update scolarite.cours set date_seance = now() + interval '1 hour', date_remise = now() + interval '2 hours';
select '8b pas encore' as e, etat, debut is not null as debut from scolarite.qcm_ouvrir(:d);
-- 9. fin sans heure = toute la journée ; limite = fin du devoir si plus proche
update scolarite.cours set date_seance = null, date_remise = (current_date::timestamp at time zone 'Africa/Abidjan');
select '9 sans heure, ouvert ce jour' as e, etat from scolarite.qcm_ouvrir(:d);
select '9b fin' as e, scolarite.fin_du_devoir(:d) = ((current_date + 1)::timestamp at time zone 'Africa/Abidjan') as ok;
delete from scolarite.qcm_reponses; delete from scolarite.qcm_participations;
update scolarite.cours set date_remise = now() + interval '10 minutes';
select '9c limite = fin' as e, etat, secondes_restantes between 590 and 600 as ok from scolarite.qcm_ouvrir(:d);
-- 10. copie échue fermée par l'instructeur
update scolarite.qcm_participations set commence_le = now() - interval '40 minutes';
update scolarite.cours set date_remise = now() - interval '5 minutes';
select scolarite.qcm_clore_les_copies_echues(:d);
select '10 clore echues' as e, motif_fermeture from scolarite.qcm_participations;
-- 11. ancienne application refusée ; appel compté
\set ON_ERROR_STOP off
select scolarite.qcm_commencer(:d);
\set ON_ERROR_STOP on
delete from scolarite.qcm_reponses; delete from scolarite.qcm_participations;
update scolarite.cours set date_remise = now() + interval '1 hour';
select etat from scolarite.qcm_ouvrir(:d);
select scolarite.qcm_signaler_appel(:d); select scolarite.qcm_signaler_appel(:d);
select '11 appels' as e, appels, terminee_at is null as ouverte from scolarite.qcm_participations;
-- 12. un autre compte
set test.uid = '00000000-0000-0000-0000-0000000000f9';
\set ON_ERROR_STOP off
select scolarite.qcm_ouvrir(:d);
select '12 sujet etranger' as e, count(*) from scolarite.qcm_sujet(:d);
