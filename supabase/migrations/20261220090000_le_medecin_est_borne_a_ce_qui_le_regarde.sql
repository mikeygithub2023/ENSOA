-- ============================================================================
-- Le médecin est borné à ce qui le regarde.
--
-- Demande du 20/12/2026, après la restriction du registre du personnel.
--
-- CE QU'ON A TROUVÉ. Le rôle `medecin` lisait **toutes les notes et tous les
-- contrôles de l'école**, sans borne de division ni de promotion. Ce n'était
-- pas une décision : le commentaire d'origine le dit lui-même — « même
-- schéma de droits que permissions/absences/consultations ». La ligne a été
-- recopiée d'une table à l'autre, et personne n'a relu ce qu'elle donnait
-- une fois posée sur les notes.
--
-- Il pouvait aussi CRÉER des cours. L'application ne le lui propose nulle
-- part : le rôle `medecin` ne porte que `gererConsultations`,
-- `gererVisitesMedicales`, `gererPharmacie` et `gererDepensesSante`. C'était
-- un droit d'écriture sans écran, donc sans usage et sans surveillance.
--
-- ⚠ CE QU'ON NE TOUCHE PAS, ET POURQUOI. `apprenants_select_global` laisse
-- le médecin lire TOUTES les fiches, personnel compris, et cela reste. Ses
-- écrans listent les patients par classe (`apprenantsByClasseProvider`,
-- `consultations_medicales_tab_view`) : le borner à une division
-- l'empêcherait de soigner la moitié de l'école. Un médecin scolaire doit
-- pouvoir ouvrir le dossier de n'importe qui — c'est la définition de son
-- travail, pas une faille.
--
-- Les absences et les permissions lui restent ouvertes elles aussi : un
-- repos prescrit et une permission de convalescence sont des faits
-- médicaux, et elles paraissent dans la fiche de l'apprenant qu'il consulte.
-- Les retirer viderait un panneau qu'il utilise, pour un gain nul.
--
-- ⚠ AUCUNE ÉPREUVE AUTOMATIQUE NE GARDE CECI. Les politiques RLS ne sont
-- jouées par aucun test du dépôt. Ce qui les tient est ce commentaire et la
-- relecture. Si vous ajoutez un rôle à une politique « globale », demandez-
-- vous ce que ce rôle y lira vraiment — c'est exactement la question qui
-- n'a pas été posée ici.
-- ============================================================================

-- --- 1. Les notes et les contrôles ne le regardent pas ----------------------
-- `alter policy` plutôt que `drop` puis `create` : la politique garde son
-- nom et sa commande, et une faute de frappe échoue au lieu de laisser la
-- table sans politique du tout.
alter policy controles_select_global on scolarite.controles
  using (socle.current_role() = 'admin');

alter policy notes_select_global on scolarite.notes
  using (socle.current_role() = 'admin');

-- --- 2. Il ne crée pas de cours ---------------------------------------------
-- Repris mot pour mot de la migration 037, moins `medecin`. Le reste — le
-- chef de division et l'instructeur bornés à leur division — ne bouge pas.
alter policy cours_insert on scolarite.cours
  with check (
    socle.current_role() = 'admin'
    or (
      socle.current_role() in ('chef_division', 'instructeur')
      and division_id = socle.current_division()
    )
  );

notify pgrst, 'reload schema';
