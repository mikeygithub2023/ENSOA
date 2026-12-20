-- Les appréciations hebdomadaires des cadres sur les élèves.
--
-- L'école voulait voir de près l'évolution et l'attitude de ses élèves. Les
-- notes ne le disent pas : elles mesurent ce qu'un élève sait, pas ce qu'il
-- est au rang. **Ces appréciations ne touchent donc rien de la notation** —
-- ni module, ni contrôle, ni bulletin. Elles vivent à part.
--
-- Trois tables, et la raison de chacune :
--
--  1. `rubriques_appreciation` — ce sur quoi on apprécie. Un catalogue, que
--     l'école modifie elle-même : ajouter une rubrique ne demande ni
--     migration ni déploiement. Une rubrique retirée du service se désactive
--     au lieu de s'effacer, pour que les appréciations déjà portées gardent
--     leur sens.
--  2. `appreciations` — un cadre, un élève, une semaine, et une observation
--     libre. La clé unique porte sur les trois : deux cadres peuvent chacun
--     apprécier le même élève la même semaine, et c'est voulu — deux regards
--     valent mieux qu'un, et nul ne réécrit celui d'un autre.
--  3. `appreciation_etoiles` — une ligne par rubrique notée, de 1 à 5.
--     **L'absence de ligne est « non évalué »**, et ce n'est pas la même
--     chose qu'une étoile : un cadre qui n'a rien observé ne doit pas être
--     forcé de noter, sans quoi les moyennes mentent.
--
-- La semaine est son lundi. Un entier « semaine 48 » se compare mal d'une
-- année à l'autre et se trie mal ; une date se trie, se soustrait et
-- s'affiche.
-- ===========================================================================

-- --- 1. Le lundi d'une date ------------------------------------------------
create or replace function scolarite.lundi_de(p_jour date)
returns date
language sql
immutable
as $$
  select (date_trunc('week', p_jour))::date;
$$;

-- --- 2. Le catalogue des rubriques -----------------------------------------
create table if not exists scolarite.rubriques_appreciation (
  id uuid primary key default gen_random_uuid(),
  libelle text not null unique,
  -- Les rubriques se lisent dans un ordre voulu, pas alphabétique.
  ordre integer not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

-- Les sept rubriques de départ, demandées telles quelles par l'école. Elle
-- en ajoutera ou en retirera depuis l'application ; ce n'est qu'un point de
-- départ, pas une liste arrêtée.
insert into scolarite.rubriques_appreciation (libelle, ordre) values
  ('Discipline et comportement', 10),
  ('Tenue et présentation', 20),
  ('Esprit de corps', 30),
  ('Aptitude physique', 40),
  ('Résultats en instruction', 50),
  ('Initiative et sens du commandement', 60),
  ('Assiduité', 70)
on conflict (libelle) do nothing;

-- --- 3. L'appréciation -----------------------------------------------------
create table if not exists scolarite.appreciations (
  id uuid primary key default gen_random_uuid(),
  apprenant_id uuid not null
    references scolarite.apprenants (id) on delete cascade,
  -- L'auteur est nommé sous chaque appréciation : on sait qui a vu quoi.
  --
  -- Son nom est gardé **à côté** de son identifiant, et non à la place.
  -- Un cadre muté dont on ferme le compte ne doit ni bloquer la fermeture
  -- (`on delete restrict` l'aurait fait), ni laisser une appréciation
  -- anonyme derrière lui. Le lien se dénoue, le nom reste.
  auteur_id uuid references socle.profiles (id) on delete set null,
  auteur_nom text not null default '',
  semaine date not null,
  observation text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint appreciations_semaine_lundi
    check (semaine = (date_trunc('week', semaine))::date),
  unique (apprenant_id, auteur_id, semaine)
);

create index if not exists appreciations_apprenant_idx
  on scolarite.appreciations (apprenant_id, semaine desc);
create index if not exists appreciations_semaine_idx
  on scolarite.appreciations (semaine desc);

-- --- 4. Les étoiles --------------------------------------------------------
create table if not exists scolarite.appreciation_etoiles (
  id uuid primary key default gen_random_uuid(),
  appreciation_id uuid not null
    references scolarite.appreciations (id) on delete cascade,
  rubrique_id uuid not null
    references scolarite.rubriques_appreciation (id) on delete cascade,
  etoiles smallint not null check (etoiles between 1 and 5),
  unique (appreciation_id, rubrique_id)
);

create index if not exists appreciation_etoiles_appreciation_idx
  on scolarite.appreciation_etoiles (appreciation_id);

-- --- 5. Qui peut apprécier qui ---------------------------------------------
--
-- Un commandant de brigade ou de promotion ne juge que sa promotion ; un
-- chef de division, que sa division. L'école voulait que le chef de
-- division apprécie lui aussi, pas seulement qu'il lise : il est ici.
--
-- Le personnel est écarté : ces appréciations suivent une scolarité, et un
-- adjudant de la DCL n'en suit aucune. La règle est en base et non à
-- l'écran, pour qu'une erreur de saisie ne puisse pas la contourner.
--
-- La promotion se lit sur `apprenants.promotion_id`, et non sur la classe :
-- la migration 065 a tranché cela — `promotion_id` dit où l'élève est
-- inscrit, `classe_id` seulement la phase qu'il suit aujourd'hui. Passer
-- par la classe reviendrait à perdre un élève à chaque changement de phase.
--
-- Un stagiaire n'a pas de promotion : son stage est son seul rattachement.
-- Il relève donc du chef de division, et d'aucun commandant de promotion.
create or replace function scolarite.peut_apprecier(p_apprenant_id uuid)
returns boolean
language sql
security definer
stable
set search_path = scolarite, socle, public
as $$
  select exists (
    select 1
    from scolarite.apprenants a
    where a.id = p_apprenant_id
      and a.type <> 'personnel'
      and (
        socle.est_administrateur()
        or (
          socle.current_role() = 'chef_division'
          and socle.current_division() is not null
          and a.division_id = socle.current_division()
        )
        or (
          socle.current_role() in ('commandant_brigade', 'commandant_promotion')
          and socle.current_promotion() is not null
          and a.promotion_id = socle.current_promotion()
        )
      )
  );
$$;

grant execute on function scolarite.peut_apprecier(uuid) to authenticated;

-- --- 6. Nul ne signe à la place d'un autre ---------------------------------
--
-- L'auteur ne se saisit pas : il se constate. Le client envoie l'élève, la
-- semaine et ses étoiles ; la base met le nom dessous. Un administrateur
-- peut corriger une appréciation, pas s'en attribuer une.
--
-- La modification ne déplace rien : ni l'auteur, ni l'élève, ni la semaine.
-- On corrige ce qu'on a écrit, on ne le transporte pas sur quelqu'un
-- d'autre ni sur une autre semaine.
create or replace function scolarite.trg_appreciation_auteur()
returns trigger
language plpgsql
security definer
set search_path = scolarite, socle, public
as $$
begin
  if tg_op = 'INSERT' then
    new.auteur_id := auth.uid();
    new.auteur_nom := coalesce(
      (select nom_complet from socle.profiles where id = auth.uid()), ''
    );
  else
    new.auteur_id := old.auteur_id;
    new.auteur_nom := old.auteur_nom;
    new.apprenant_id := old.apprenant_id;
    new.semaine := old.semaine;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists appreciation_auteur on scolarite.appreciations;
create trigger appreciation_auteur
  before insert or update on scolarite.appreciations
  for each row execute function scolarite.trg_appreciation_auteur();

-- --- 7. La fenêtre d'écriture ----------------------------------------------
--
-- La semaine courante et celle qui précède. Un cadre remplit souvent le
-- lundi la semaine qui vient de s'achever ; au-delà, l'appréciation est un
-- fait daté qu'on ne récrit plus — l'administrateur excepté.
create or replace function scolarite.semaine_ouverte(p_semaine date)
returns boolean
language sql
stable
as $$
  select p_semaine
           between (date_trunc('week', current_date))::date - 7
              and (date_trunc('week', current_date))::date;
$$;

grant execute on function scolarite.semaine_ouverte(date) to authenticated;

-- --- 8. Les règles d'accès -------------------------------------------------
--
-- L'élève ne voit pas la sienne. C'est un choix de l'école, et il tient à
-- une raison : une appréciation écrite pour le commandement ne s'écrit pas
-- comme une appréciation lue par l'intéressé. Aucune politique n'ouvre ces
-- tables à `eleve_stagiaire` ; le jour où l'école voudra la lui montrer, ce
-- sera une restitution d'entretien, et une autre table.
alter table scolarite.rubriques_appreciation enable row level security;
alter table scolarite.appreciations enable row level security;
alter table scolarite.appreciation_etoiles enable row level security;

-- Le catalogue se lit par tous ceux qui apprécient, et ne s'écrit que par
-- l'administrateur : une rubrique est une règle commune à l'école.
drop policy if exists rubriques_appreciation_select on scolarite.rubriques_appreciation;
create policy rubriques_appreciation_select on scolarite.rubriques_appreciation
  for select to authenticated
  using (
    socle.est_administrateur()
    or socle.current_role() in (
      'chef_division', 'commandant_brigade', 'commandant_promotion'
    )
  );

drop policy if exists rubriques_appreciation_ecrire on scolarite.rubriques_appreciation;
create policy rubriques_appreciation_ecrire on scolarite.rubriques_appreciation
  for all to authenticated
  using (socle.est_administrateur())
  with check (socle.est_administrateur());

-- Les cadres se lisent les uns les autres sur les élèves dont ils
-- répondent : c'est tout l'intérêt de deux regards.
drop policy if exists appreciations_select on scolarite.appreciations;
create policy appreciations_select on scolarite.appreciations
  for select to authenticated
  using (scolarite.peut_apprecier(apprenant_id));

drop policy if exists appreciations_insert on scolarite.appreciations;
create policy appreciations_insert on scolarite.appreciations
  for insert to authenticated
  with check (
    scolarite.peut_apprecier(apprenant_id)
    and (socle.est_administrateur() or scolarite.semaine_ouverte(semaine))
  );

-- Chacun corrige la sienne, tant que la semaine est ouverte. Le déclencheur
-- interdit déjà d'en changer l'auteur, l'élève ou la semaine.
drop policy if exists appreciations_update on scolarite.appreciations;
create policy appreciations_update on scolarite.appreciations
  for update to authenticated
  using (
    socle.est_administrateur()
    or (auteur_id = auth.uid() and scolarite.semaine_ouverte(semaine))
  )
  with check (
    socle.est_administrateur()
    or (auteur_id = auth.uid() and scolarite.semaine_ouverte(semaine))
  );

drop policy if exists appreciations_delete on scolarite.appreciations;
create policy appreciations_delete on scolarite.appreciations
  for delete to authenticated
  using (
    socle.est_administrateur()
    or (auteur_id = auth.uid() and scolarite.semaine_ouverte(semaine))
  );

-- Les étoiles suivent leur appréciation : mêmes droits, par ricochet.
drop policy if exists appreciation_etoiles_select on scolarite.appreciation_etoiles;
create policy appreciation_etoiles_select on scolarite.appreciation_etoiles
  for select to authenticated
  using (
    exists (
      select 1 from scolarite.appreciations ap
      where ap.id = appreciation_id
        and scolarite.peut_apprecier(ap.apprenant_id)
    )
  );

drop policy if exists appreciation_etoiles_ecrire on scolarite.appreciation_etoiles;
create policy appreciation_etoiles_ecrire on scolarite.appreciation_etoiles
  for all to authenticated
  using (
    exists (
      select 1 from scolarite.appreciations ap
      where ap.id = appreciation_id
        and (
          socle.est_administrateur()
          or (ap.auteur_id = auth.uid()
              and scolarite.semaine_ouverte(ap.semaine))
        )
    )
  )
  with check (
    exists (
      select 1 from scolarite.appreciations ap
      where ap.id = appreciation_id
        and (
          socle.est_administrateur()
          or (ap.auteur_id = auth.uid()
              and scolarite.semaine_ouverte(ap.semaine))
        )
    )
  );

-- --- 9. Les moyennes -------------------------------------------------------
--
-- L'école veut une appréciation générale de la section et de la promotion.
-- C'est **la moyenne des valeurs renseignées** : les rubriques laissées en
-- « non évalué » n'ont pas de ligne, donc ne pèsent pas. On moyenne les
-- étoiles elles-mêmes, jamais des moyennes d'élèves — une section où deux
-- cadres ont jugé dix élèves et un seul en a jugé cent ne doit pas pencher
-- du côté du plus bavard.
--
-- Ces vues portent **leur propre** règle d'accès, la même que la table :
-- `peut_apprecier`. On pourrait croire plus simple de les laisser en
-- `security_invoker` et de s'en remettre aux politiques des tables jointes ;
-- ce serait une erreur, et elle a été constatée à l'épreuve. La politique de
-- lecture des apprenants borne un commandant **par la classe**
-- (`commande_la_phase(classe_id)`), alors qu'une appréciation se porte sur
-- la **promotion**. Un élève inscrit mais pas encore versé dans une phase
-- disparaissait donc des moyennes tout en recevant des appréciations.
--
-- La vue appelle donc la même fonction que la table, et ne s'appuie sur
-- aucune règle voisine qui pourrait diverger.
create or replace view scolarite.appreciation_valeurs as
  select
    ap.id            as appreciation_id,
    ap.apprenant_id,
    ap.auteur_id,
    ap.semaine,
    a.section_id,
    a.promotion_id,
    a.division_id,
    e.rubrique_id,
    e.etoiles
  from scolarite.appreciations ap
  join scolarite.appreciation_etoiles e on e.appreciation_id = ap.id
  join scolarite.apprenants a on a.id = ap.apprenant_id
  where scolarite.peut_apprecier(ap.apprenant_id);

create or replace view scolarite.appreciation_moyenne_eleve as
  select
    apprenant_id,
    semaine,
    round(avg(etoiles)::numeric, 2) as moyenne,
    count(*)                        as valeurs,
    count(distinct auteur_id)       as auteurs
  from scolarite.appreciation_valeurs
  group by apprenant_id, semaine;

create or replace view scolarite.appreciation_moyenne_section as
  select
    section_id,
    semaine,
    round(avg(etoiles)::numeric, 2) as moyenne,
    count(*)                        as valeurs,
    count(distinct apprenant_id)    as eleves
  from scolarite.appreciation_valeurs
  where section_id is not null
  group by section_id, semaine;

create or replace view scolarite.appreciation_moyenne_promotion as
  select
    promotion_id,
    semaine,
    round(avg(etoiles)::numeric, 2) as moyenne,
    count(*)                        as valeurs,
    count(distinct apprenant_id)    as eleves
  from scolarite.appreciation_valeurs
  where promotion_id is not null
  group by promotion_id, semaine;

grant select on scolarite.appreciation_valeurs            to authenticated;
grant select on scolarite.appreciation_moyenne_eleve      to authenticated;
grant select on scolarite.appreciation_moyenne_section    to authenticated;
grant select on scolarite.appreciation_moyenne_promotion  to authenticated;

-- --- 10. Contrôle ----------------------------------------------------------
-- Ce que la feuille doit afficher : 7 rubriques, 3 tables en RLS, 8
-- politiques, 4 vues.
select
  (select count(*) from scolarite.rubriques_appreciation) as rubriques,
  (select count(*) from pg_tables
     where schemaname = 'scolarite'
       and tablename in ('rubriques_appreciation', 'appreciations',
                         'appreciation_etoiles')
       and rowsecurity) as tables_en_rls,
  (select count(*) from pg_policies
     where schemaname = 'scolarite'
       and tablename in ('rubriques_appreciation', 'appreciations',
                         'appreciation_etoiles')) as politiques,
  (select count(*) from pg_views
     where schemaname = 'scolarite'
       and viewname like 'appreciation%') as vues;
