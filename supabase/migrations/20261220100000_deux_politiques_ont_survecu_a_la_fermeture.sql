-- ============================================================================
-- Deux politiques ont survécu à « Être connecté ne suffit plus ».
--
-- Le 10/09/2026, la migration 20260910080000 a remplacé le prédicat de
-- vingt-deux politiques qui disaient seulement `auth.role() =
-- 'authenticated'` — c'est-à-dire « posséder un jeton quelconque » — par
-- `socle.est_de_l_ecole()`.
--
-- Deux lui ont échappé, et elles portaient encore l'ancien prédicat le
-- 20/12/2026 :
--
--     logistique.demande_reparation   « demande_reparation select »
--     logistique.panne                « panne select »
--
-- Toutes leurs voisines — le parc, les soutes, les mouvements, les
-- réparations — sont passées à `socle.est_de_l_ecole()`. Ces deux-là sont
-- des restes, pas une décision : rien dans le dépôt ne justifie qu'une panne
-- de véhicule soit plus ouverte qu'une réparation du même véhicule.
--
-- CE QUE CELA CHANGE VRAIMENT, mesuré et non supposé. L'inscription libre
-- est désactivée sur le projet (vérifié le 20/12 : /auth/v1/settings rend
-- `disable_signup: true`, confirmation d'adresse exigée, fournisseur email
-- seul). La menace décrite par la migration de septembre — un inconnu qui se
-- crée un compte avec la clé publishable lue dans l'APK — est donc fermée à
-- la porte d'entrée.
--
-- Il reste ceci, et c'est la raison de cette migration : `auth.role()` NE
-- VÉRIFIE PAS `actif`, alors que `socle.est_de_l_ecole()` le fait, par
-- `current_role()` et `current_user_role()`. Un compte DÉSACTIVÉ ou RADIÉ
-- conserve donc un jeton `authenticated` valide, et lit encore ces deux
-- tables. C'est mot pour mot le cas que l'en-tête de septembre disait
-- vouloir couvrir : « un compte d'élève radié dont on aurait oublié de
-- retirer le rôle ne doit pas, lui non plus, lire le parc ».
--
-- COMMENT. `alter policy` ne touche que le prédicat : la commande, les
-- rôles et le nom sont préservés. On ne recopie pas une définition, donc on
-- ne risque pas d'en abîmer une partie au passage.
--
-- CE QUE CELA NE CHANGE PAS. Tout compte actif de l'école garde exactement
-- ce qu'il lisait : ce correctif RESSERRE, il n'ouvre rien. Et le
-- cloisonnement entre services reste à faire — un élève, qui porte bien un
-- rôle (`eleve_stagiaire`, posé par l'edge function espaces-eleves), est
-- « de l'école » au sens de cette fonction et continue de lire le parc, les
-- soutes et les mouvements. C'était déjà vrai hier, c'est noté, et c'est une
-- décision à prendre, pas un défaut à corriger en passant.
--
-- POUR RELIRE L'ÉTAT DES LIEUX : supabase/outils/qui_voit_quoi.sql.
-- ============================================================================

alter policy "demande_reparation select" on logistique.demande_reparation
  using (socle.est_de_l_ecole());

alter policy "panne select" on logistique.panne
  using (socle.est_de_l_ecole());

notify pgrst, 'reload schema';
