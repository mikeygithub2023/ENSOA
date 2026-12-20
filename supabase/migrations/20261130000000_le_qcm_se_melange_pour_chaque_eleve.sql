-- Migration : le sujet d'un QCM se présente dans un ordre propre à chaque
-- élève — questions et propositions.
--
-- Pourquoi côté base, et non dans l'application : parce qu'un ordre décidé
-- par le client n'est pas un ordre. Deux élèves côte à côte comparent leur
-- écran ; celui qui lit les échanges réseau voit la liste telle qu'elle part
-- du serveur. Mélanger à l'affichage ne protégerait de rien. `qcm_sujet` est
-- déjà l'endroit où le sujet se dépouille de la colonne `correcte` : c'est
-- le même endroit, pour la même raison.
--
-- **Le mélange est tiré du couple (élève, question)**, par `md5`, et non par
-- `random()`. La différence compte :
--
--   - `random()` rendrait un ordre neuf à chaque appel. Un élève qui perd le
--     réseau, rafraîchit la page ou revient sur sa copie retrouverait un
--     sujet renuméroté, et ne saurait plus où il en était.
--   - `md5(élève || question)` rend toujours le même ordre pour le même
--     élève, et un autre pour son voisin. Rien n'est stocké : l'ordre se
--     recalcule, identique, aussi longtemps que l'élève et la question
--     existent.
--
-- Ce que cela ne change pas, et qu'il faut savoir en relisant :
--
--   - **La notation ne bouge pas d'un point.** `qcm_remettre` reçoit des
--     identifiants de propositions, jamais des positions. Un élève qui coche
--     « la troisième » envoie l'identifiant de ce qu'il a coché, et le
--     barème se calcule sur `correcte`. Deux élèves qui cochent la même
--     bonne réponse à des places différentes ont la même note.
--   - **L'instructeur garde son ordre.** Il compose et relit son QCM par les
--     tables (`qcm_questions.ordre`), que cette fonction ne touche pas.
--     `qcm_sujet` ne sert que l'élève — elle exige une fiche apprenant
--     rattachée à la classe du devoir.
--
-- Les colonnes `question_ordre` et `proposition_ordre` rendent désormais le
-- rang **dans le sujet de cet élève**, et non le rang de composition. C'est
-- délibéré : un client qui retrie sur ces colonnes — c'est leur raison
-- d'être — doit retrouver l'ordre mélangé, et non le défaire sans le savoir.

create or replace function scolarite.qcm_sujet(p_devoir_id uuid)
returns table (
  question_id uuid,
  question_ordre integer,
  enonce text,
  proposition_id uuid,
  proposition_ordre integer,
  texte text
)
language sql
security definer
set search_path = scolarite, socle, public
as $$
  -- L'élève qui demande, et le cloisonnement avec lui : la fonction
  -- contourne RLS, c'est donc ici — et nulle part ailleurs — que l'on
  -- vérifie que le devoir est bien celui de sa classe. Vide, tout le reste
  -- est vide.
  with moi as (
    select a.id
    from scolarite.apprenants a
    join scolarite.cours c on c.classe_id = a.classe_id
    where c.id = p_devoir_id
      and a.profile_id = auth.uid()
    limit 1
  ),
  questions as (
    select
      q.id,
      q.enonce,
      (row_number() over (order by md5(moi.id::text || q.id::text)) - 1)
        ::integer as rang
    from scolarite.qcm_questions q
    cross join moi
    where q.devoir_id = p_devoir_id
  ),
  -- Les propositions se mélangent par question : la bonne réponse ne doit
  -- pas davantage se deviner à sa place qu'une question à son numéro. Cela
  -- vaut aussi pour les QCM écrits à la main, où l'on écrit volontiers la
  -- bonne réponse en premier sans y penser.
  propositions as (
    select
      p.question_id,
      p.id,
      p.texte,
      (row_number() over (
        partition by p.question_id
        order by md5(moi.id::text || p.id::text)
      ) - 1)::integer as rang
    from scolarite.qcm_propositions p
    join scolarite.qcm_questions q on q.id = p.question_id
    cross join moi
    where q.devoir_id = p_devoir_id
  )
  select q.id, q.rang, q.enonce, p.id, p.rang, p.texte
  from questions q
  join propositions p on p.question_id = q.id
  order by q.rang, p.rang;
$$;

grant execute on function scolarite.qcm_sujet(uuid) to authenticated;
