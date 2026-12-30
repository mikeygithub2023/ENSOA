-- ============================================================================
-- Le serveur impose le changement du mot de passe d'ouverture.
--
-- CE QUE CETTE MIGRATION CORRIGE. L'espace élève s'ouvre avec le numéro de
-- téléphone pour mot de passe. Ce numéro n'est pas un secret : il figure sur
-- la fiche et les camarades le connaissent. Le garde-fou était
-- `doit_changer_mot_de_passe`, et il ne gardait rien :
--
--   1. AUCUNE POLITIQUE NE LISAIT LE DRAPEAU. Seul le routeur Flutter le
--      lisait, pour envoyer vers l'écran de changement. Or l'application est
--      un binaire que l'élève contrôle, et l'URL du projet comme la clé
--      publishable sont dedans. Un camarade appelait /auth/v1/token avec le
--      numéro, obtenait un jeton pleinement valide, et lisait les notes, les
--      absences, les consultations médicales et les locaux disciplinaires
--      sans jamais voir l'écran de changement.
--
--   2. LE DRAPEAU SE BAISSAIT SANS RIEN CHANGER. `profiles_update_self`
--      autorise chacun à écrire sa propre ligne. Un seul UPDATE suffisait :
--        update socle.profiles set doit_changer_mot_de_passe = false
--        where id = auth.uid();
--      Le mot de passe restait le numéro, et l'écran de changement ne
--      revenait plus jamais.
--
-- Les deux sont traités ici, dans cet ordre : d'abord rendre le drapeau
-- digne de foi (§1 et §2), ensuite s'en servir pour fermer la base (§3 à §5).
--
-- ⚠ ORDRE DE DÉPLOIEMENT. Cette migration doit être appliquée AVANT de
-- déployer la version de `espaces-eleves` qui repose le numéro comme mot de
-- passe d'ouverture. Dans l'autre sens, il existe une fenêtre pendant
-- laquelle chaque élève peut lire le dossier de ses camarades.
--
-- CE QU'ELLE NE FAIT PAS. Empêcher quelqu'un de reprendre son numéro comme
-- mot de passe APRÈS en avoir choisi un autre : l'empreinte aura changé, le
-- drapeau sera tombé. Cela demande une action délibérée du titulaire contre
-- lui-même, et le fermer exigerait de comparer en clair (pgcrypto + le
-- numéro). À reprendre si le besoin s'en fait sentir.
--
-- ÉPROUVÉE AVANT LIVRAISON, sur un Postgres 16 jetable portant un schéma
-- réduit aux FORMES rencontrées ici (politique qualifiée et non qualifiée,
-- `exists` imbriqué, `for all` avec `using` et `with check`, politique
-- `restrictive`, fonction `security definer` de lecture, fonction
-- d'affectation). Sept comportements vérifiés :
--
--   1. élève au drapeau levé        → fiche 0, notes 0, fonction 0
--   2. élève au drapeau baissé      → fiche 1, notes 1, fonction 1
--   3. il baisse son drapeau sans changer de mot de passe
--                                   → drapeau RELEVÉ, et il ne voit rien
--   4. il change vraiment, puis baisse → drapeau tombé, empreinte effacée,
--                                      et il voit enfin les siens
--   5. et SEULEMENT les siens       → sa note, pas celle de sa camarade
--   6. élève désactivé             → fiche 0, fonction 0 (seconde porte)
--   7. `enregistrer_appareil`       → intacte, l'appareil garde son titulaire
--
-- Rejouée une seconde fois : elle ne retouche que ce qui reste à faire.
--
-- ⚠ CE QUE LE BANC NE PROUVE PAS. Qu'aucune des 22 politiques réelles n'ait
-- une forme que la substitution manquerait. C'est le contrôle (a) de §5 qui
-- le dit, sur VOTRE base, après coup. Lisez-le.
-- ============================================================================


-- ============================================================================
-- §1. L'empreinte du mot de passe d'ouverture.
--
-- Pour savoir si le mot de passe a VRAIMENT été remplacé, il faut un point
-- de comparaison. On retient l'empreinte de celui posé à l'ouverture — un
-- md5 du hachage bcrypt que garde `auth.users`, donc ni le mot de passe ni
-- rien qui permette de le retrouver.
--
-- Le sel de bcrypt garantit qu'un nouveau mot de passe donne un hachage
-- différent, même si c'est le même texte.
--
-- POURQUOI UN DÉCLENCHEUR ET NON LES FONCTIONS SERVEUR. Trois fonctions
-- lèvent ce drapeau — `creer-compte`, `espaces-eleves`,
-- `reinitialiser-mot-de-passe` —, et une quatrième viendra. Posée ici, la
-- règle vaut pour toutes, y compris pour un UPDATE fait à la main dans le
-- SQL Editor.
-- ============================================================================

-- ⚠ CE DONT CE DÉCLENCHEUR DÉPEND, ET QUI NE SE VOIT PAS D'ICI. Les trois
-- fonctions serveur posent le mot de passe AVANT de lever le drapeau. Si
-- l'une venait à faire l'inverse, l'empreinte retiendrait l'ANCIEN mot de
-- passe : le titulaire pourrait baisser son drapeau sans rien changer, et
-- §2 n'y verrait que du feu. `test/ordre_mot_de_passe_drapeau_test.dart`
-- garde cet ordre.

alter table socle.profiles
  add column if not exists empreinte_ouverture text;

comment on column socle.profiles.empreinte_ouverture is
  'Empreinte du mot de passe posé à l''ouverture, retenue quand '
  '`doit_changer_mot_de_passe` est levé. Sert uniquement à vérifier que le '
  'mot de passe a changé avant de laisser le drapeau retomber. Posée par le '
  'déclencheur `retenir_empreinte_ouverture` ; ne pas écrire à la main.';

create or replace function socle.retenir_empreinte_ouverture()
returns trigger
language plpgsql
security definer
set search_path = socle, public
as $$
begin
  -- On ne retient l'empreinte qu'au moment où le drapeau se LÈVE : c'est
  -- là, et là seulement, qu'un mot de passe d'ouverture vient d'être posé.
  if new.doit_changer_mot_de_passe
     and (tg_op = 'INSERT' or not coalesce(old.doit_changer_mot_de_passe, false))
  then
    select md5(u.encrypted_password)
      into new.empreinte_ouverture
      from auth.users u
     where u.id = new.id;
  end if;

  -- Le drapeau retombé, l'empreinte n'a plus d'objet : la garder ferait
  -- croire qu'elle dit encore quelque chose du mot de passe en cours.
  if not new.doit_changer_mot_de_passe then
    new.empreinte_ouverture := null;
  end if;

  return new;
end $$;

drop trigger if exists retenir_empreinte_ouverture on socle.profiles;
create trigger retenir_empreinte_ouverture
before insert or update on socle.profiles
for each row execute function socle.retenir_empreinte_ouverture();

-- Les comptes dont le drapeau est DÉJÀ levé n'ont pas d'empreinte : le
-- déclencheur n'existait pas quand il a été posé. Sans ce rattrapage, §2 les
-- laisserait baisser leur drapeau sans rien changer — exactement le défaut
-- qu'on ferme.
update socle.profiles p
   set empreinte_ouverture = md5(u.encrypted_password)
  from auth.users u
 where u.id = p.id
   and p.doit_changer_mot_de_passe
   and p.empreinte_ouverture is null;


-- ============================================================================
-- §2. Le drapeau ne retombe que si le mot de passe a changé.
--
-- On étend `nul_ne_se_promeut_lui_meme`, qui surveille déjà le seul cas qui
-- compte : quelqu'un qui modifie SA PROPRE ligne sans être administrateur.
-- Son commentaire d'origine disait laisser passer « son propre changement de
-- mot de passe, qui baisse le drapeau ». C'est précisément ce qui n'était
-- pas vérifié : la ligne baissait le drapeau, le mot de passe ne changeait
-- pas.
--
-- Comme le reste de ce déclencheur, on RÉIMPOSE au lieu de lever une erreur :
-- l'écran de changement envoie la ligne entière, et le faire échouer
-- empêcherait quelqu'un de changer son mot de passe — c'est-à-dire
-- exactement ce qu'on veut qu'il fasse.
-- ============================================================================

create or replace function socle.nul_ne_se_promeut_lui_meme()
returns trigger
language plpgsql
security definer
set search_path = socle, public
as $$
declare
  empreinte_actuelle text;
begin
  if auth.uid() is null or auth.uid() <> old.id then
    return new;
  end if;

  if socle.est_administrateur() then
    return new;
  end if;

  -- Les colonnes qui portent le pouvoir.
  new.role := old.role;
  new.role_logistique := old.role_logistique;
  new.profil_personnalise_id := old.profil_personnalise_id;
  new.actif := old.actif;
  new.division_id := old.division_id;
  new.promotion_id := old.promotion_id;
  new.cellule_id := old.cellule_id;
  new.matricule := old.matricule;

  -- Et l'empreinte elle-même : sans cette ligne, il suffirait de l'effacer
  -- pour que la vérification ci-dessous n'ait plus rien à comparer.
  new.empreinte_ouverture := old.empreinte_ouverture;

  -- Baisser le drapeau exige que le mot de passe ait VRAIMENT changé.
  if old.doit_changer_mot_de_passe
     and not new.doit_changer_mot_de_passe
     and old.empreinte_ouverture is not null
  then
    select md5(u.encrypted_password)
      into empreinte_actuelle
      from auth.users u
     where u.id = old.id;

    if empreinte_actuelle is not distinct from old.empreinte_ouverture then
      -- Le mot de passe est resté celui de l'ouverture. Le drapeau reste
      -- levé, donc la base reste fermée (§3).
      new.doit_changer_mot_de_passe := true;
    end if;
  end if;

  return new;
end $$;


-- ============================================================================
-- §3. L'identité qui n'existe qu'une fois le compte en ordre.
--
-- `socle.uid_en_service()` rend `auth.uid()` — ou NULL si le compte est
-- désactivé, ou si son mot de passe d'ouverture n'a pas été remplacé.
--
-- C'EST UN RÉTRÉCISSEMENT, ET C'EST CE QUI REND SÛRE LA RÉÉCRITURE DE §4.
-- Partout où elle remplace `auth.uid()`, elle rend la même chose ou NULL,
-- jamais autre chose. Une erreur de réécriture peut donc fermer un accès —
-- cela se voit tout de suite et se répare — mais ne peut pas en ouvrir un.
--
-- Pourquoi `actif` figure ici alors qu'il est déjà dans `current_role()` :
-- les politiques de l'élève ne passent PAS par `current_role()`, elles
-- comparent `apprenants.profile_id` à `auth.uid()`. Un élève désactivé
-- continuait donc de lire son dossier. Cette migration ferme les deux.
-- ============================================================================

create or replace function socle.uid_en_service()
returns uuid
language sql
security definer
stable
set search_path = socle, public
as $$
  select p.id
    from socle.profiles p
   where p.id = auth.uid()
     and p.actif
     and not p.doit_changer_mot_de_passe;
$$;

grant execute on function socle.uid_en_service() to authenticated;


-- ============================================================================
-- §4. Refermer les 22 politiques et les 8 fonctions qui ouvraient le dossier
--     de l'élève.
--
-- POURQUOI UNE RÉÉCRITURE AUTOMATIQUE ET NON 30 `create policy` À LA MAIN.
-- Les définitions écrites dans les fichiers de migration sont un HISTORIQUE,
-- pas l'état courant : plusieurs de ces politiques ont été redéfinies par des
-- migrations postérieures. Les retaper depuis les anciens fichiers
-- annulerait ces correctifs — dont ceux d'un audit de sécurité. On lit donc
-- le catalogue vivant, qui seul dit ce qui s'applique aujourd'hui, et on y
-- opère UNE substitution :
--
--     profile_id = auth.uid()   ->   profile_id = socle.uid_en_service()
--
-- Ce que cette substitution ne peut pas faire : ouvrir quoi que ce soit.
-- `uid_en_service()` rend `auth.uid()` ou NULL (§3). Le pire défaut possible
-- est une porte fermée à tort — visible à la première connexion, et réparable
-- en redonnant `auth.uid()`.
--
-- ⚠ POUR LES FONCTIONS, le motif exige un point devant : `a.profile_id`.
-- C'est délibéré. `scolarite.enregistrer_appareil` contient
-- `set profile_id = auth.uid()` — une AFFECTATION, pas un contrôle d'accès.
-- La réécrire y poserait NULL et casserait l'enregistrement des appareils
-- pour les notifications. Le point la laisse de côté, et §5 le vérifie.
-- ============================================================================

do $reecriture$
declare
  p record;
  requete text;
  n integer := 0;
begin
  for p in
    select schemaname, tablename, policyname, permissive, roles, cmd,
           qual, with_check
      from pg_policies
     where schemaname in ('socle', 'scolarite')
       and (coalesce(qual, '') like '%profile_id = auth.uid()%'
         or coalesce(with_check, '') like '%profile_id = auth.uid()%')
     order by schemaname, tablename, policyname
  loop
    execute format('drop policy %I on %I.%I',
                   p.policyname, p.schemaname, p.tablename);

    requete := format(
      'create policy %I on %I.%I as %s for %s to %s',
      p.policyname, p.schemaname, p.tablename,
      case when p.permissive = 'PERMISSIVE' then 'permissive'
           else 'restrictive' end,
      p.cmd,
      (select string_agg(quote_ident(r), ', ') from unnest(p.roles) as r));

    if p.qual is not null then
      requete := requete || format(' using (%s)',
        replace(p.qual, 'profile_id = auth.uid()',
                        'profile_id = socle.uid_en_service()'));
    end if;

    if p.with_check is not null then
      requete := requete || format(' with check (%s)',
        replace(p.with_check, 'profile_id = auth.uid()',
                              'profile_id = socle.uid_en_service()'));
    end if;

    execute requete;
    n := n + 1;
    raise notice 'politique refermée : %.% — %',
      p.schemaname, p.tablename, p.policyname;
  end loop;
  raise notice '--- % politique(s) réécrite(s) ---', n;
end
$reecriture$;

do $reecriture$
declare
  f record;
  n integer := 0;
begin
  -- `offset 0` est une barrière d'optimisation, et elle n'est pas
  -- décorative : sans elle le planificateur évalue `pg_get_functiondef`
  -- AVANT le filtre de schéma, le heurte à une fonction d'agrégat et
  -- s'arrête sur « array_agg is an aggregate function ». `prokind = 'f'`
  -- écarte agrégats, fenêtres et procédures, dont la définition ne se lit
  -- pas ainsi. Mesuré sur un Postgres 16 : sans les deux, la migration
  -- échoue.
  for f in
    with candidates as (
      select pr.oid, ns.nspname, pr.proname
        from pg_proc pr
        join pg_namespace ns on ns.oid = pr.pronamespace
       where ns.nspname in ('socle', 'scolarite')
         and pr.prosecdef
         and pr.prokind = 'f'
       offset 0
    )
    select oid, nspname, proname
      from candidates
     where pg_get_functiondef(oid) like '%.profile_id = auth.uid()%'
     order by nspname, proname
  loop
    execute replace(pg_get_functiondef(f.oid),
                    '.profile_id = auth.uid()',
                    '.profile_id = socle.uid_en_service()');
    n := n + 1;
    raise notice 'fonction refermée : %.%', f.nspname, f.proname;
  end loop;
  raise notice '--- % fonction(s) réécrite(s) ---', n;
end
$reecriture$;


-- ============================================================================
-- §5. CONTRÔLES. Lisez-les : ils disent si la migration a tenu.
-- ============================================================================

-- (a) Ce qui compare encore `profile_id` à `auth.uid()`.
--     ATTENDU : une seule ligne, `scolarite.enregistrer_appareil`, et son
--     motif doit être « affectation » — pas « contrôle d'accès ».
--     Toute autre ligne est une porte restée ouverte.
with fonctions as (
  -- `offset 0` : même barrière qu'au §4. Voir le commentaire là-bas.
  select pr.oid, ns.nspname, pr.proname
    from pg_proc pr
    join pg_namespace ns on ns.oid = pr.pronamespace
   where ns.nspname in ('socle', 'scolarite')
     and pr.prokind = 'f'
   offset 0
)
select 'fonction' as objet, nspname || '.' || proname as nom,
       case when pg_get_functiondef(oid) like '%set profile_id = auth.uid()%'
            then 'affectation (normal)'
            else '⚠ CONTRÔLE D''ACCÈS RESTÉ OUVERT' end as motif
  from fonctions
 where pg_get_functiondef(oid) like '%profile_id = auth.uid()%'
union all
select 'politique', schemaname || '.' || tablename || ' / ' || policyname,
       '⚠ CONTRÔLE D''ACCÈS RESTÉ OUVERT'
  from pg_policies
 where schemaname in ('socle', 'scolarite')
   and (coalesce(qual, '') like '%profile_id = auth.uid()%'
     or coalesce(with_check, '') like '%profile_id = auth.uid()%')
 order by 1, 2;

-- (b) Combien de politiques passent désormais par le filtre.
--     ATTENDU : 22 ou plus.
select count(*) as politiques_refermees
  from pg_policies
 where schemaname in ('socle', 'scolarite')
   and (coalesce(qual, '') like '%uid_en_service%'
     or coalesce(with_check, '') like '%uid_en_service%');

-- (c) Qui est aujourd'hui tenu à la porte, et pourquoi.
--     Un compte qui figure ici ne lit RIEN tant qu'il n'a pas changé son mot
--     de passe. C'est voulu. S'il s'agit d'un cadre en service qui ne
--     comprend pas, c'est à lui de le changer — pas à vous de baisser le
--     drapeau, ce qui ne marche plus (§2).
select p.nom, p.prenom, p.role::text as role, p.actif,
       p.doit_changer_mot_de_passe,
       (p.empreinte_ouverture is not null) as empreinte_retenue,
       (u.last_sign_in_at is not null)     as deja_connecte
  from socle.profiles p
  left join auth.users u on u.id = p.id
 where p.doit_changer_mot_de_passe or not p.actif
 order by p.doit_changer_mot_de_passe desc, p.nom;

-- (d) Un compte au drapeau levé SANS empreinte pourrait baisser son drapeau
--     sans rien changer : le rattrapage de §1 ne l'aurait pas atteint.
--     ATTENDU : 0.
select count(*) as drapeaux_sans_empreinte
  from socle.profiles
 where doit_changer_mot_de_passe and empreinte_ouverture is null;
