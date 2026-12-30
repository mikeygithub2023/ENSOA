// Le catalogue en trois familles et le coefficient fixé à la saisie
// (demande de l'école, 30/12/2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/avancement_notes.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/moyennes.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/register_controle_dialog.dart';
import 'package:sig_ensoa/modules/scolarite/models/classe.dart';
import 'package:sig_ensoa/modules/scolarite/models/controle.dart';
import 'package:sig_ensoa/modules/scolarite/models/matiere.dart';
import 'package:sig_ensoa/modules/scolarite/models/note.dart';
import 'package:sig_ensoa/modules/scolarite/models/sous_module.dart';

Controle _controle(String id, ControleType type, num coef, {String? item}) =>
    Controle(
      id: id,
      divisionId: 'd',
      classeId: 'c',
      type: type,
      libelle: id,
      coefficient: coef,
      matiereId: item,
    );

Note _note(String controle, String? matiere, num valeur) => Note(
  id: '$controle-$matiere',
  controleId: controle,
  apprenantId: 'a',
  matiereId: matiere,
  note: valeur,
);

const _catalogue = [
  Matiere(id: 'maths', code: 'M', nom: 'Mathématiques'),
  Matiere(id: 'fr', code: 'F', nom: 'Français'),
  Matiere(
    id: 'topo',
    code: 'T',
    nom: 'Topographie',
    categorie: CategorieMatiere.moduleInterarmes,
  ),
  Matiere(
    id: 'combat',
    code: 'C',
    nom: 'Combat',
    categorie: CategorieMatiere.moduleInterarmes,
  ),
  Matiere(
    id: 'terrain',
    code: 'S',
    nom: 'Stage terrain',
    categorie: CategorieMatiere.stage,
  ),
];

void main() {
  group('chaque nature puise dans sa famille', () {
    test('la famille de chaque évaluation', () {
      expect(ControleType.module.categorie, CategorieMatiere.moduleInterarmes);
      expect(ControleType.stage.categorie, CategorieMatiere.stage);
      expect(ControleType.continu.categorie, CategorieMatiere.matiere);
      expect(ControleType.examen.categorie, CategorieMatiere.matiere);
      expect(ControleType.sport.categorie, isNull);
    });

    test('un module interarmes ne propose que les modules interarmes', () {
      final items = itemsDisponibles(
        type: ControleType.module,
        catalogue: _catalogue,
        controlesDeLaClasse: const [],
      );
      expect(items.map((m) => m.id), ['combat', 'topo']);
    });

    test('un stage ne propose que les stages', () {
      final items = itemsDisponibles(
        type: ControleType.stage,
        catalogue: _catalogue,
        controlesDeLaClasse: const [],
      );
      expect(items.map((m) => m.id), ['terrain']);
    });

    test('un module déjà évalué dans la phase n\'est plus proposé', () {
      final items = itemsDisponibles(
        type: ControleType.module,
        catalogue: _catalogue,
        controlesDeLaClasse: [
          _controle('m1', ControleType.module, 2, item: 'topo'),
        ],
      );
      expect(items.map((m) => m.id), ['combat']);
      // Sauf pour le contrôle qu'on modifie.
      final enEdition = itemsDisponibles(
        type: ControleType.module,
        catalogue: _catalogue,
        controlesDeLaClasse: [
          _controle('m1', ControleType.module, 2, item: 'topo'),
        ],
        excludeControleId: 'm1',
      );
      expect(enEdition.map((m) => m.id), ['combat', 'topo']);
    });

    test('un contrôle continu reprend toutes les matières', () {
      final items = itemsDisponibles(
        type: ControleType.continu,
        catalogue: _catalogue,
        controlesDeLaClasse: [_controle('cc1', ControleType.continu, 1)],
      );
      expect(items.map((m) => m.id), ['fr', 'maths']);
    });
  });

  group('le coefficient se fixe à la saisie', () {
    test('un module interarmes ou un stage se note directement', () {
      final notes = [_note('m1', 'topo', 14), _note('s1', 'terrain', 12)];
      expect(
        noteAuControle(
          _controle('m1', ControleType.module, 2, item: 'topo'),
          notes,
          const {},
        ),
        14,
      );
      expect(
        noteAuControle(
          _controle('s1', ControleType.stage, 1, item: 'terrain'),
          notes,
          const {},
        ),
        12,
      );
    });

    test('chaque contrôle pondère ses matières à sa façon', () {
      final coefs = coefficientsMatieres(const [
        ControleMatiere(controleId: 'cc1', matiereId: 'maths', coefficient: 3),
        ControleMatiere(controleId: 'cc1', matiereId: 'fr', coefficient: 1),
        ControleMatiere(controleId: 'cc2', matiereId: 'maths', coefficient: 1),
        ControleMatiere(controleId: 'cc2', matiereId: 'fr', coefficient: 1),
      ]);
      final notes = [
        _note('cc1', 'maths', 16),
        _note('cc1', 'fr', 8),
        _note('cc2', 'maths', 16),
        _note('cc2', 'fr', 8),
      ];
      // (16×3 + 8×1) / 4 = 14
      expect(moyenneMatieres(notes, 'cc1', coefs), 14);
      // (16 + 8) / 2 = 12 : la même matière, un autre poids.
      expect(moyenneMatieres(notes, 'cc2', coefs), 12);
    });

    test('la moyenne générale pèse chaque évaluation par son coefficient', () {
      final controles = [
        _controle('m1', ControleType.module, 2, item: 'topo'),
        _controle('cc1', ControleType.continu, 1),
      ];
      final coefs = coefficientsMatieres(const [
        ControleMatiere(controleId: 'cc1', matiereId: 'maths', coefficient: 1),
      ]);
      final notes = [_note('m1', 'topo', 15), _note('cc1', 'maths', 9)];
      // (15×2 + 9×1) / 3 = 13
      expect(
        moyenneGenerale(
          controles: controles,
          notes: notes,
          coefMatiereById: coefs,
        ),
        13,
      );
    });
  });

  test('chaque séance sportive pèse son coefficient, le Sport aucun', () {
    // Le module Sport garde le coefficient 1 posé par la base : il ne doit
    // plus compter. Seules ses séances pèsent, chacune à son coefficient.
    final controles = [
      _controle('sport', ControleType.sport, 1),
      _controle('m1', ControleType.module, 1, item: 'topo'),
    ];
    const seances = [
      SousModule(
        id: 'cross',
        moduleId: 'sport',
        nom: 'Cross',
        coefficient: 3,
        nature: NatureSousModule.sport,
      ),
      SousModule(
        id: 'corde',
        moduleId: 'sport',
        nom: 'Corde',
        coefficient: 1,
        nature: NatureSousModule.sport,
      ),
    ];
    final notes = [
      const Note(
        id: 'n1',
        controleId: 'sport',
        apprenantId: 'a',
        sousModuleId: 'cross',
        note: 18,
      ),
      const Note(
        id: 'n2',
        controleId: 'sport',
        apprenantId: 'a',
        sousModuleId: 'corde',
        note: 10,
      ),
      _note('m1', 'topo', 8),
    ];
    // (18×3 + 10×1 + 8×1) / 5 = 14,4
    expect(
      moyenneGenerale(
        controles: controles,
        notes: notes,
        coefMatiereById: const {},
        sousModules: seances,
      ),
      closeTo(14.4, 1e-9),
    );
  });

  group('notes saisies sur notes attendues', () {
    Note n(String c, String? m, String a, {String? seance}) => Note(
      id: '$c-$m-$a-$seance',
      controleId: c,
      apprenantId: a,
      matiereId: m,
      sousModuleId: seance,
      note: 10,
    );
    const eleves = {'a', 'b', 'c'};

    test('un module attend une note par élève', () {
      final av = avancementDesNotes(
        controle: _controle('m1', ControleType.module, 2, item: 'topo'),
        notes: [n('m1', 'topo', 'a'), n('m1', 'topo', 'b')],
        apprenants: eleves,
        matieresDuControle: const [],
      );
      expect((av.saisies, av.attendues), (2, 3));
    });

    test('un contrôle continu attend une note par élève et par matière', () {
      final av = avancementDesNotes(
        controle: _controle('cc1', ControleType.continu, 1),
        notes: [
          n('cc1', 'maths', 'a'),
          n('cc1', 'fr', 'a'),
          n('cc1', 'maths', 'b'),
          // Un élève parti de la phase ne compte plus.
          n('cc1', 'maths', 'parti'),
        ],
        apprenants: eleves,
        matieresDuControle: const [
          ControleMatiere(
            controleId: 'cc1',
            matiereId: 'maths',
            coefficient: 1,
          ),
          ControleMatiere(controleId: 'cc1', matiereId: 'fr', coefficient: 2),
        ],
      );
      expect((av.saisies, av.attendues), (3, 6));
    });

    test('une séance attend une note par élève', () {
      final av = avancementDeLaSeance(
        seanceId: 'cross',
        notes: [
          n('sport', null, 'a', seance: 'cross'),
          n('sport', null, 'b', seance: 'corde'),
        ],
        apprenants: eleves,
      );
      expect((av.saisies, av.attendues), (1, 3));
    });
  });

  test('les libellés suivent la demande de l\'école', () {
    expect(
      ControleType.module.sectionLabel(ClasseType.phase),
      'Modules interarmes',
    );
    expect(
      ControleType.sport.sectionLabel(ClasseType.phase),
      'Activités sportives',
    );
    expect(ControleType.stage.sectionLabel(ClasseType.phase), 'Stages');
    expect(CategorieMatiere.values.map((c) => c.onglet), [
      'Matières',
      'Modules interarmes',
      'Stages',
    ]);
    expect(controleTypeFromString('stage'), ControleType.stage);
    expect(ControleType.stage.value, 'stage');
  });
}
