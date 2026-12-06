-- Une hospitalisation a une fin, et elle doit s'écrire.
--
-- LE DÉFAUT. La Situation de Prise d'Armes compte comme hospitalisé celui
-- dont une consultation du jour porte `hospitalisation_interne` ou
-- `hospitalisation_externe`. Du jour, et de ce jour seulement : il n'existe
-- nulle part de date de sortie, donc rien ne dit jusqu'à quand l'intéressé
-- est au lit. Un élève évacué le lundi repasse « présent » dès le mardi,
-- alors qu'il est enacore à l'hôpital. L'effectif ment, en silence — et
-- c'est le pire des mensonges, celui que personne ne vient corriger parce
-- que personne ne le voit.
--
-- Le repos médical, lui, a sa durée (`jours_repos`) : il s'éteint tout
-- seul. L'hospitalisation n'en a pas, et ne peut pas en avoir — aucun
-- médecin ne sait d'avance combien de jours il gardera son malade.
--
-- CE QUE CETTE MIGRATION POSE. Une colonne `hospitalisation_sortie_le`.
-- Tant qu'elle est nulle, l'hospitalisation court : l'intéressé reste
-- compté parmi les MALADES, jour après jour, jusqu'à ce que quelqu'un
-- écrive sa sortie.
--
-- Le défaut s'inverse donc : au lieu d'oublier un malade dès le lendemain,
-- l'école gardera un sorti tant que sa sortie n'est pas notée. C'est
-- délibéré. Un homme qui figure à tort dans « Malades » se voit à la prise
-- d'armes et se corrige d'un mot ; un homme qui manque à l'appel sans y
-- figurer ne se corrige jamais, puisque rien ne le signale.
--
-- LA CONVENTION DU JOUR DE SORTIE est celle des locaux disciplinaires
-- (`scolarite.locaux_disciplinaires.date_sortie`) : **le jour de la sortie,
-- l'intéressé est de nouveau sur les rangs**. Sorti le 7, il est présent le
-- 7. Une sortie portée au jour même de la consultation est donc permise et
-- veut dire « entré et ressorti dans la journée » : l'intéressé compte
-- alors comme consultant, ce qu'il était.
--
-- CE QUE CETTE MIGRATION NE FAIT PAS. Elle n'ajoute aucun écran. Tant que
-- l'application ne sait pas écrire cette colonne, elle reste nulle partout
-- et la SPA se comporte exactement comme aujourd'hui pour les
-- hospitalisations à venir. Rien ne casse : le dépôt Dart lit la table avec
-- `select()`, donc la colonne arrive sans être réclamée et le modèle
-- l'ignore.
-- ===========================================================================

-- --- 1. La colonne ---------------------------------------------------------

alter table scolarite.consultations_medicales
  add column if not exists hospitalisation_sortie_le date;

comment on column scolarite.consultations_medicales.hospitalisation_sortie_le is
  'Jour où l''intéressé quitte l''hôpital ou l''infirmerie. NUL = il y est '
  'encore. Le jour de la sortie, il est de nouveau sur les rangs (borne '
  'exclusive), comme pour locaux_disciplinaires.date_sortie.';

-- --- 2. Les hospitalisations déjà enregistrées -----------------------------
--
-- Sans ce rattrapage, toutes les hospitalisations passées deviendraient
-- d'un coup éternelles : chacune rouvrirait, et la SPA du lendemain
-- compterait parmi ses malades des hommes rentrés depuis des mois.
--
-- On leur donne donc la sortie que le comportement actuel leur prêtait
-- déjà : le lendemain de la consultation, c'est-à-dire « hospitalisé ce
-- jour-là, et pas au-delà ». Les consultations d'aujourd'hui ou à venir
-- restent ouvertes : ce sont les premières à relever de la nouvelle règle,
-- et laisser leur sortie nulle ne change rien à l'effectif du jour.

update scolarite.consultations_medicales
   set hospitalisation_sortie_le = date_souhaitee + 1
 where (hospitalisation_interne or hospitalisation_externe)
   and hospitalisation_sortie_le is null
   and date_souhaitee < current_date;

-- --- 3. Ce qu'une sortie ne peut pas être ----------------------------------
--
-- Les contraintes sont posées APRÈS le rattrapage : elles valident les
-- lignes existantes, qui doivent donc déjà s'y conformer.

alter table scolarite.consultations_medicales
  drop constraint if exists consultations_medicales_sortie_sans_entree;

alter table scolarite.consultations_medicales
  add constraint consultations_medicales_sortie_sans_entree
  check (
    hospitalisation_sortie_le is null
    or hospitalisation_interne
    or hospitalisation_externe
  );

alter table scolarite.consultations_medicales
  drop constraint if exists consultations_medicales_sortie_avant_entree;

alter table scolarite.consultations_medicales
  add constraint consultations_medicales_sortie_avant_entree
  check (
    hospitalisation_sortie_le is null
    or hospitalisation_sortie_le >= date_souhaitee
  );

-- --- 4. La sortie appartient au médecin ------------------------------------
--
-- `le_diagnostic_reste_au_medecin` épingle les colonnes que seuls
-- l'administrateur et le service de santé écrivent : la RLS ne sachant pas
-- filtrer par colonne, c'est un déclencheur qui s'en charge. La nouvelle
-- colonne en est une — faire sortir quelqu'un de l'hôpital est un acte
-- médical, pas une correction d'écriture.
--
-- ⚠ TROIS COLONNES Y MANQUAIENT DÉJÀ, et sont ajoutées ici par la même
-- occasion : `hospitalisation_interne_lieu`, `hospitalisation_externe_lieu`
-- et `examens_demandes`. Elles sont écrites par le médecin au moment où il
-- clôt la consultation, exactement comme celles qui étaient épinglées, mais
-- rien n'empêchait jusqu'ici un chef de division de récrire le nom de
-- l'hôpital ou les examens demandés. Le défaut est antérieur à cette
-- migration ; il aurait été malhonnête de refermer la fonction en le
-- laissant ouvert.

create or replace function scolarite.le_diagnostic_reste_au_medecin()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
begin
  -- L'administrateur et le service de santé écrivent ces colonnes ; eux
  -- seuls. Les autres peuvent toucher à la date et au motif de présentation.
  if socle.est_administrateur() or socle.current_role() = 'medecin' then
    return new;
  end if;

  new.statut := old.statut;
  new.jours_repos := old.jours_repos;
  new.exemption := old.exemption;
  new.exemption_details := old.exemption_details;
  new.hospitalisation_interne := old.hospitalisation_interne;
  new.hospitalisation_externe := old.hospitalisation_externe;
  new.hospitalisation_interne_lieu := old.hospitalisation_interne_lieu;
  new.hospitalisation_externe_lieu := old.hospitalisation_externe_lieu;
  new.hospitalisation_sortie_le := old.hospitalisation_sortie_le;
  new.examens_demandes := old.examens_demandes;
  new.pathologie := old.pathologie;
  new.pathologie_details := old.pathologie_details;
  return new;
end $$;

drop trigger if exists le_diagnostic_reste_au_medecin on scolarite.consultations_medicales;
create trigger le_diagnostic_reste_au_medecin
before update on scolarite.consultations_medicales
for each row execute function scolarite.le_diagnostic_reste_au_medecin();

-- ===========================================================================
-- CONTRÔLES — à lancer après la migration, et à me rapporter.
-- ===========================================================================

-- (a) La colonne est là, et elle accepte le vide.
--     ATTENDU : une ligne, hospitalisation_sortie_le / date / YES.
select column_name, data_type, is_nullable
  from information_schema.columns
 where table_schema = 'scolarite'
   and table_name = 'consultations_medicales'
   and column_name = 'hospitalisation_sortie_le';

-- (b) Les deux garde-fous sont posés.
--     ATTENDU : 2 lignes.
select conname as contrainte
  from pg_constraint
 where conrelid = 'scolarite.consultations_medicales'::regclass
   and conname in ('consultations_medicales_sortie_sans_entree',
                   'consultations_medicales_sortie_avant_entree')
 order by conname;

-- (c) Aucune hospitalisation PASSÉE n'est restée ouverte par le rattrapage.
--     Une ligne ici deviendrait un malade éternel.
--     ATTENDU : 0.
select count(*) as hospitalisations_passees_restees_ouvertes
  from scolarite.consultations_medicales
 where (hospitalisation_interne or hospitalisation_externe)
   and hospitalisation_sortie_le is null
   and date_souhaitee < current_date;

-- (d) Le déclencheur épingle bien la nouvelle colonne.
--     ATTENDU : true.
select pg_get_functiondef(oid) like '%hospitalisation_sortie_le := old%'
       as sortie_epinglee
  from pg_proc
 where oid = 'scolarite.le_diagnostic_reste_au_medecin()'::regprocedure;

-- (e) Qui, aujourd'hui, est compté hospitalisé — nommément.
--     C'est le contrôle qui parle à l'école plutôt qu'au serveur : si un nom
--     y figure alors que l'intéressé est rentré, c'est qu'il faut lui écrire
--     une sortie.
select a.matricule, a.nom, a.prenom,
       c.date_souhaitee as entre_le,
       case when c.hospitalisation_interne then coalesce(c.hospitalisation_interne_lieu, 'infirmerie')
            else coalesce(c.hospitalisation_externe_lieu, 'hôpital') end as ou,
       c.hospitalisation_sortie_le as sorti_le
  from scolarite.consultations_medicales c
  join scolarite.apprenants a on a.id = c.apprenant_id
 where (c.hospitalisation_interne or c.hospitalisation_externe)
   and (c.hospitalisation_sortie_le is null
        or c.hospitalisation_sortie_le > current_date)
 order by c.date_souhaitee;
