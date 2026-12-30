import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/situation_du_jour.dart';
import 'package:sig_ensoa/modules/scolarite/models/absence.dart';
import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/models/consultation_medicale.dart';
import 'package:sig_ensoa/modules/scolarite/models/local_disciplinaire.dart';
import 'package:sig_ensoa/modules/scolarite/models/permission.dart';

/// La Situation de Prise d'Armes range chacun dans une rubrique et une
/// seule. Ce qui se vérifie ici, c'est ce rangement — pas l'écran qui
/// l'affiche : `situationDuJour` reçoit le jour en paramètre, donc une
/// épreuve peut se placer la veille, le dernier jour d'un repos ou le
/// lendemain, ce qu'aucune épreuve ne pourrait faire avec `DateTime.now()`.

/// Le jour de référence de toutes les épreuves : mercredi 2 décembre 2026.
final leJour = DateTime(2026, 12, 2);

const moi = 'eleve-1';
const unAutre = 'eleve-2';

ConsultationMedicale _consultation({
  String id = 'c1',
  String apprenantId = moi,
  required DateTime date,
  int? joursRepos,
  bool interne = false,
  bool externe = false,
  String? lieuInterne,
  String? lieuExterne,
  Pathologie? pathologie,
  ConsultationType type = ConsultationType.routine,
}) {
  return ConsultationMedicale(
    id: id,
    apprenantId: apprenantId,
    divisionId: 'div',
    classeId: 'cls',
    dateSouhaitee: date,
    type: type,
    statut: ConsultationStatut.terminee,
    exemption: false,
    hospitalisationInterne: interne,
    hospitalisationExterne: externe,
    hospitalisationInterneLieu: lieuInterne,
    hospitalisationExterneLieu: lieuExterne,
    joursRepos: joursRepos,
    pathologie: pathologie,
  );
}

Permission _permission({
  String apprenantId = moi,
  required DateTime depart,
  required DateTime retour,
}) {
  return Permission(
    id: 'p1',
    apprenantId: apprenantId,
    divisionId: 'div',
    classeId: 'cls',
    dateDepart: depart,
    dateRetour: retour,
  );
}

Absence _absence({
  String apprenantId = moi,
  required DateTime debut,
  DateTime? fin,
  bool justifiee = false,
}) {
  return Absence(
    id: 'a1',
    apprenantId: apprenantId,
    divisionId: 'div',
    classeId: 'cls',
    dateDebut: debut,
    dateFin: fin,
    justifiee: justifiee,
  );
}

LocalDisciplinaire _arrets({
  String apprenantId = moi,
  required DateTime debut,
  int jours = 3,
}) {
  return LocalDisciplinaire(
    id: 'l1',
    apprenantId: apprenantId,
    divisionId: 'div',
    classeId: 'cls',
    dateDebut: debut,
    jours: jours,
    motif: 'Retard',
  );
}

SituationDuJour situer({
  List<Permission> permissions = const [],
  List<Absence> absences = const [],
  List<ConsultationMedicale> consultations = const [],
  List<LocalDisciplinaire> locaux = const [],
  DateTime? jour,
}) {
  return situationDuJour(
    apprenantId: moi,
    permissions: permissions,
    absences: absences,
    consultations: consultations,
    locaux: locaux,
    jour: jour ?? leJour,
  );
}

void main() {
  epreuvesDesListes();
  group('les malades ne font qu\'une rubrique', () {
    test('un hospitalisé est un malade', () {
      final s = situer(
        consultations: [_consultation(date: leJour, interne: true)],
      );
      expect(s.categorie, CategorieSpa.malade);
    });

    test('un repos médical est un malade', () {
      final s = situer(
        consultations: [_consultation(date: leJour, joursRepos: 3)],
      );
      expect(s.categorie, CategorieSpa.malade);
    });

    test('les deux tombent dans la même rubrique', () {
      // C'est tout l'objet de la fusion : un chef qui compte ses malades ne
      // doit plus additionner deux cases de tête.
      final consultations = [
        _consultation(id: 'c1', apprenantId: moi, date: leJour, interne: true),
        _consultation(
          id: 'c2',
          apprenantId: unAutre,
          date: leJour,
          joursRepos: 2,
        ),
      ];
      final categories = [moi, unAutre].map(
        (id) => situationDuJour(
          apprenantId: id,
          permissions: const [],
          absences: const [],
          consultations: consultations,
          locaux: const [],
          jour: leJour,
        ).categorie,
      );
      expect(categories, everyElement(CategorieSpa.malade));
    });
  });

  group('le détail dit lequel des deux', () {
    test('l\'hospitalisation dit où, quand on le sait', () {
      final s = situer(
        consultations: [
          _consultation(date: leJour, externe: true, lieuExterne: 'CHU'),
        ],
      );
      expect(s.detail, 'Hospitalisé (externe) — CHU');
    });

    test('sans lieu, elle dit au moins interne ou externe', () {
      final s = situer(
        consultations: [_consultation(date: leJour, interne: true)],
      );
      expect(s.detail, 'Hospitalisé (interne)');
    });

    test('le repos dit jusqu\'à quand', () {
      // Trois jours à partir du mercredi 2 : le dernier est le vendredi 4.
      final s = situer(
        consultations: [_consultation(date: leJour, joursRepos: 3)],
      );
      expect(s.detail, 'Repos médical jusqu\'au 04/12');
    });

    test('un présent n\'a aucun détail', () {
      expect(situer().categorie, CategorieSpa.present);
      expect(situer().detail, isNull);
    });
  });

  group('le repos court jusqu\'à son dernier jour', () {
    test('le dernier jour, il retient encore', () {
      final s = situer(
        consultations: [
          _consultation(date: DateTime(2026, 11, 30), joursRepos: 3),
        ],
        jour: DateTime(2026, 12, 2),
      );
      expect(s.categorie, CategorieSpa.malade);
    });

    test('le lendemain, il ne retient plus', () {
      final s = situer(
        consultations: [
          _consultation(date: DateTime(2026, 11, 30), joursRepos: 3),
        ],
        jour: DateTime(2026, 12, 3),
      );
      expect(s.categorie, CategorieSpa.present);
    });
  });

  group('l\'ordre des priorités', () {
    test('l\'infirmerie passe avant les arrêts', () {
      final s = situer(
        consultations: [_consultation(date: leJour, joursRepos: 2)],
        locaux: [_arrets(debut: leJour)],
      );
      expect(s.categorie, CategorieSpa.malade);
    });

    test('l\'hospitalisation passe avant l\'absence', () {
      final s = situer(
        consultations: [_consultation(date: leJour, interne: true)],
        absences: [_absence(debut: DateTime(2026, 12, 1))],
      );
      expect(s.categorie, CategorieSpa.malade);
    });

    test('les arrêts passent avant l\'absence', () {
      final s = situer(
        absences: [_absence(debut: DateTime(2026, 12, 1))],
        locaux: [_arrets(debut: leJour)],
      );
      expect(s.categorie, CategorieSpa.auxArrets);
    });

    test('une consultation du jour sans repos ni lit est un consultant', () {
      final s = situer(
        consultations: [
          _consultation(date: leJour, pathologie: Pathologie.paludisme),
        ],
      );
      expect(s.categorie, CategorieSpa.consultant);
      expect(s.detail, 'Paludisme');
    });

    test('sans pathologie retenue, le type de consultation suffit', () {
      final s = situer(
        consultations: [
          _consultation(date: leJour, type: ConsultationType.urgence),
        ],
      );
      expect(s.detail, 'Urgence');
    });
  });

  group('les autres rubriques', () {
    test('une permission en cours retient, et dit le retour', () {
      final s = situer(
        permissions: [
          _permission(
            depart: DateTime(2026, 12, 1),
            retour: DateTime(2026, 12, 7),
          ),
        ],
      );
      expect(s.categorie, CategorieSpa.permissionnaire);
      expect(s.detail, 'Retour le 07/12');
    });

    test('une permission rentrée la veille ne retient plus', () {
      // Le statut du modèle se calcule sur l'heure du jour ; ici, c'est le
      // jour demandé qui décide — sans quoi cette épreuve n'existerait pas.
      final s = situer(
        permissions: [
          _permission(
            depart: DateTime(2026, 11, 28),
            retour: DateTime(2026, 12, 1),
          ),
        ],
      );
      expect(s.categorie, CategorieSpa.present);
    });

    test('les arrêts disent jusqu\'à quand', () {
      final s = situer(locaux: [_arrets(debut: leJour, jours: 4)]);
      expect(s.categorie, CategorieSpa.auxArrets);
      expect(s.detail, 'Arrêts jusqu\'au 05/12');
    });

    test('une absence dit si elle est justifiée', () {
      expect(
        situer(absences: [_absence(debut: leJour)]).detail,
        'Absence non justifiée',
      );
      expect(
        situer(absences: [_absence(debut: leJour, justifiee: true)]).detail,
        'Absence justifiée',
      );
    });

    test('ce qui concerne un autre ne retient personne', () {
      final s = situer(
        consultations: [
          _consultation(apprenantId: unAutre, date: leJour, interne: true),
        ],
        absences: [_absence(apprenantId: unAutre, debut: leJour)],
        locaux: [_arrets(apprenantId: unAutre, debut: leJour)],
      );
      expect(s.categorie, CategorieSpa.present);
    });
  });
}

Apprenant _militaire({
  required String id,
  String nom = 'KOUASSI',
  String prenom = 'Yao',
  ApprenantStatut statut = ApprenantStatut.actif,
  bool nouvelAffecte = false,
}) {
  return Apprenant(
    id: id,
    divisionId: 'div',
    type: ApprenantType.personnel,
    nom: nom,
    prenom: prenom,
    statut: statut,
    nouvelAffecte: nouvelAffecte,
  );
}

void epreuvesDesListes() {
  group('un reverse n\'est plus un present', () {
    test('il sort de l\'effectif que la prise d\'armes ventile', () {
      final effectif = [
        _militaire(id: '1', nom: 'ABOLE'),
        _militaire(id: '2', nom: 'TRAORE', statut: ApprenantStatut.reverse),
      ];
      expect(presentsALEcole(effectif).map((a) => a.id), ['1']);
    });

    test('les autres statuts ne disent rien du lieu : ils restent comptes',
        () {
      // Radie, diplome, suspendu : la fiche n'est plus ordinaire, mais
      // l'homme est toujours a l'ecole. Les ecarter serait une autre
      // decision, que personne n'a prise.
      final effectif = [
        _militaire(id: '1', statut: ApprenantStatut.radie),
        _militaire(id: '2', statut: ApprenantStatut.suspendu),
        _militaire(id: '3', statut: ApprenantStatut.diplome),
      ];
      expect(presentsALEcole(effectif).length, 3);
    });

    test('il passe dans l\'historique des rendus', () {
      final parti = _militaire(id: '2', statut: ApprenantStatut.reverse);
      final effectif = [_militaire(id: '1'), parti];
      expect(rendusAUneAutreUnite(effectif).map((a) => a.id), ['2']);
    });

    test('aucun militaire ne tombe entre les deux listes', () {
      // La garde de la garde : present ou rendu, et jamais ni l'un ni
      // l'autre, ni les deux.
      final effectif = [
        _militaire(id: '1'),
        _militaire(id: '2', statut: ApprenantStatut.reverse),
        _militaire(id: '3', nouvelAffecte: true),
        _militaire(id: '4', statut: ApprenantStatut.radie),
      ];
      final presents = presentsALEcole(effectif).map((a) => a.id).toSet();
      final rendus = rendusAUneAutreUnite(effectif).map((a) => a.id).toSet();
      expect(presents.intersection(rendus), isEmpty);
      expect(presents.union(rendus), {'1', '2', '3', '4'});
    });
  });

  group('les nouveaux affectes', () {
    test('seul celui qui porte le titre y figure', () {
      final effectif = [
        _militaire(id: '1'),
        _militaire(id: '2', nouvelAffecte: true),
      ];
      expect(nouveauxAffectes(effectif).map((a) => a.id), ['2']);
    });

    test('un nouvel affecte reverse quitte la liste', () {
      // Il a ete rendu : il n'est plus un nouvel arrivant de cette ecole.
      // La base l'eteint aussi (le declencheur du reversement), mais la
      // lecture ne doit pas dependre de ce que la base a bien voulu faire.
      final effectif = [
        _militaire(
          id: '2',
          nouvelAffecte: true,
          statut: ApprenantStatut.reverse,
        ),
      ];
      expect(nouveauxAffectes(effectif), isEmpty);
      expect(rendusAUneAutreUnite(effectif).map((a) => a.id), ['2']);
    });

    test('un nouvel affecte reste compte parmi les presents', () {
      // Il vient d'arriver, mais il est la : il doit paraitre au rapport.
      final effectif = [_militaire(id: '2', nouvelAffecte: true)];
      expect(presentsALEcole(effectif).map((a) => a.id), ['2']);
    });

    test('la liste est rangee par nom, puis par prenom', () {
      final effectif = [
        _militaire(id: '3', nom: 'KOUASSI', prenom: 'Yao', nouvelAffecte: true),
        _militaire(id: '1', nom: 'ABOLE', prenom: 'Konan', nouvelAffecte: true),
        _militaire(id: '2', nom: 'KOUASSI', prenom: 'Ali', nouvelAffecte: true),
      ];
      expect(nouveauxAffectes(effectif).map((a) => a.id), ['1', '2', '3']);
    });

    test('aucun titre par defaut', () {
      // Les deux cent cinquante-cinq militaires deja enregistres ne doivent
      // pas se reveiller nouveaux affectes : c'est ce que dit le `default
      // false` de la migration, et ce que dit le modele.
      expect(_militaire(id: '1').nouvelAffecte, isFalse);
      expect(nouveauxAffectes([_militaire(id: '1')]), isEmpty);
    });
  });
}
