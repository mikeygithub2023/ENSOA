-- Migration : la Formation Initiale et les Spécialistes ne découpent plus
-- une promotion en phases.
--
-- Règle de l'école du 20 décembre 2026. Jusqu'ici, une promotion de ces deux
-- divisions se suivait par phases successives — FCB, CA1, CA2 — qui se
-- clôturaient l'une après l'autre en faisant monter les élèves, chacune
-- pesant son coefficient dans la moyenne générale. C'est fini : une
-- promotion s'y suit d'un bloc. Seule la Formation Continue conserve le
-- découpage.
--
-- ---------------------------------------------------------------------------
-- CE QUE CETTE MIGRATION N'EFFACE PAS, ET POURQUOI
--
--   Rien. Pas une ligne. La phase (`scolarite.classes`) porte les
--   apprenants, les permissions, les absences, les consultations et visites
--   médicales, les contrôles et leurs notes, les cours et les locaux
--   disciplinaires : c'est tout le dossier de l'école. La migration 050, qui
--   a créé les phases, avait déjà refusé de l'emporter — « Les supprimer
--   aurait emporté le dossier médical et disciplinaire de l'école, ce qui
--   n'était pas l'objet. » Cela vaut encore.
--
--   Les promotions déjà découpées restent donc découpées, lisibles, et leurs
--   bulletins continuent de se calculer. La règle ferme l'avenir, pas le
--   passé : elle interdit d'AJOUTER un groupe à une promotion qui en a déjà
--   un, là où le découpage n'a plus cours.
--
-- CE QU'ELLE NE FAIT PAS NON PLUS : requalifier ces phases en stages. Une
--   phase appartient à une promotion, un stage n'en a pas (contrainte
--   `classes_rattachement`, déclencheur `stage_sans_promotion`). Les
--   requalifier retirerait à ces divisions leurs promotions ET leurs
--   sections, et le déclencheur du module Sport supprimerait au passage ses
--   séances et ses notes. Le type reste donc `phase` ; ce qui disparaît est
--   la machinerie du découpage, pas le rattachement.
--
-- ---------------------------------------------------------------------------
-- POURQUOI UN DÉCLENCHEUR ET NON UN SEUL CONTRÔLE À L'ÉCRAN
--
--   L'écran refuse déjà le second groupe, et explique pourquoi. Mais un
--   écran ne garde rien : la table est exposée par PostgREST, et un chef de
--   division écrit dans sa division. Une règle de gestion qui ne vit que
--   dans le Dart est une convention, pas une règle.
--
--   Un index unique partiel ne suffirait pas : la condition dépend du code
--   de la division, qui est dans une autre table. D'où le déclencheur.
--
-- LA LISTE DES DIVISIONS QUI DÉCOUPENT EST ÉCRITE DEUX FOIS — ici et dans
--   `lib/modules/scolarite/models/division.dart`. C'est un doublon assumé :
--   le client ne peut pas lire une fonction SQL pour décider ce qu'il
--   affiche, et le serveur ne peut pas faire confiance au client. Si
--   l'école rouvre le découpage quelque part, LES DEUX sont à reprendre.

create or replace function scolarite.trg_une_seule_phase_hors_decoupage()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
declare
  v_code text;
  v_deja text;
begin
  -- Un stage ne se range sous aucune promotion : la question ne s'y pose pas.
  if new.promotion_id is null then
    return new;
  end if;

  select d.code into v_code
    from socle.divisions d
   where d.id = new.division_id;

  -- La Formation Continue découpe encore. Une division que la table ne porte
  -- pas (v_code nul) n'est pas bornée ici : la clé étrangère s'en charge.
  if v_code is null or v_code = 'formation_continue' then
    return new;
  end if;

  select c.nom into v_deja
    from scolarite.classes c
   where c.promotion_id = new.promotion_id
     and c.id is distinct from new.id
   limit 1;

  if v_deja is not null then
    raise exception
      'Cette promotion a deja son groupe (%). Depuis le 20/12/2026, la division % ne decoupe plus une promotion en phases.',
      v_deja, v_code
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

-- Seules l'insertion et le rattachement déclenchent le contrôle : renommer
-- une phase existante, changer son coefficient ou la clôturer restent
-- possibles. Le passé n'est pas remis en cause.
drop trigger if exists une_seule_phase_hors_decoupage on scolarite.classes;
create trigger une_seule_phase_hors_decoupage
  before insert or update of promotion_id, division_id on scolarite.classes
  for each row execute function scolarite.trg_une_seule_phase_hors_decoupage();

notify pgrst, 'reload schema';
