// La scolarité se partage entre deux bureaux.
//
// L'écran de l'effectif portait sept onglets pour tout le monde ; chacun n'y
// avait affaire qu'à trois ou quatre. L'instruction tient la notation, les
// ressources humaines tiennent la personne.
//
// Ce qu'on garde sous contrôle ici : qu'aucun bureau ne reçoive le travail de
// l'autre, que la liste nominative reste aux deux, et que le rangement du menu
// par section reste vrai — même s'il ne s'écrit nulle part dans la colonne.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/features/shell/app_shell.dart';
import 'package:sig_ensoa/features/shell/nav_items.dart';
import 'package:sig_ensoa/models/profil.dart';
import 'package:sig_ensoa/modules/logistique/data/models/notification_item.dart';
import 'package:sig_ensoa/modules/logistique/data/repositories/misc_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/bureaux.dart';
import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/entity_tabs.dart';

class _SansNotification extends NotificationsNotifier {
  @override
  Future<void> refresh() async {}

  @override
  List<AppNotification> build() => const [];
}

const _administrateur = Profil(
  id: 'p1',
  nom: 'DJAMA',
  prenom: 'Yannick',
  roleLogistique: RoleLogistique.administrateur,
);

Profil _profil(RoleScolarite role) =>
    Profil(id: 'p2', nom: 'KOUAME', prenom: 'Yao', roleScolarite: role);

List<SectionNav> _sections(Profil profil) => sectionsVues(elementsPour(profil));

Future<void> _ouvrirLeMenu(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        notificationsProvider.overrideWith(_SansNotification.new),
        profilCourantProvider.overrideWith((ref) async => _administrateur),
      ],
      child: const MaterialApp(
        // Un chemin hors des modules : le cadre ne déclenche alors aucun
        // rechargement, et la barre se dessine seule.
        home: AppShell(location: '/administration', child: SizedBox.shrink()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  epreuvesDuPartageParBureau();

  group('les onglets de chaque bureau', () {
    test("l'instruction reçoit la notation et les appréciations", () {
      expect(ongletsDuBureau(Bureau.instruction, avecClasse: true), [
        OngletEffectif.effectif,
        OngletEffectif.resultats,
        OngletEffectif.controles,
        OngletEffectif.appreciations,
      ]);
      // L'onglet « Notes » de la rubrique Instruction, sans la liste.
      expect(
        ongletsDuBureau(
          Bureau.instruction,
          avecClasse: true,
          notesSeulement: true,
        ),
        [
          OngletEffectif.controles,
          OngletEffectif.resultats,
          OngletEffectif.appreciations,
        ],
      );
    });

    test('ni la scolarité ni les RH ne reçoivent de note', () {
      final onglets = ongletsDuBureau(Bureau.scolarite, avecClasse: true);
      expect(onglets, [
        OngletEffectif.priseArmes,
        OngletEffectif.effectif,
        OngletEffectif.statistiques,
        OngletEffectif.consultations,
        OngletEffectif.permissions,
        OngletEffectif.absences,
        OngletEffectif.locauxDisciplinaires,
      ]);
      expect(onglets, isNot(contains(OngletEffectif.resultats)));
      expect(onglets, isNot(contains(OngletEffectif.controles)));
    });

    // Le dossier de pension et les décorations ne regardent que le
    // personnel. Un élève ne part pas à la retraite depuis l'école, et on
    // ne décore pas une promotion en cours d'instruction : ces deux
    // onglets n'ouvriraient à la scolarité qu'une liste vide.
    test('le dossier et les décorations sont aux RH seules', () {
      for (final avecClasse in [true, false]) {
        final rh = ongletsDuBureau(Bureau.personnel, avecClasse: avecClasse);
        expect(rh, contains(OngletEffectif.dossierPension));
        expect(rh, contains(OngletEffectif.decorations));
        // Et elles ferment la barre, après ce qui se relève au quotidien.
        expect(rh.sublist(rh.length - 2), [
          OngletEffectif.dossierPension,
          OngletEffectif.decorations,
        ]);

        for (final autre in [Bureau.instruction, Bureau.scolarite]) {
          final onglets = ongletsDuBureau(autre, avecClasse: avecClasse);
          expect(onglets, isNot(contains(OngletEffectif.dossierPension)));
          expect(onglets, isNot(contains(OngletEffectif.decorations)));
        }
      }
    });

    // Les appréciations sont à l'instruction seule depuis le 29/12/2026 —
    // elles étaient à la scolarité. Un cadre de l'école n'est pas apprécié
    // par son commandant de promotion.
    test("les appréciations sont à l'instruction seule", () {
      for (final avecClasse in [true, false]) {
        expect(
          ongletsDuBureau(Bureau.instruction, avecClasse: avecClasse),
          contains(OngletEffectif.appreciations),
        );
        for (final autre in [Bureau.scolarite, Bureau.personnel]) {
          expect(
            ongletsDuBureau(autre, avecClasse: avecClasse),
            isNot(contains(OngletEffectif.appreciations)),
          );
        }
      }
    });

    // Tout le reste leur est commun : les deux bureaux posent les mêmes
    // questions — présent, absent, en permission, aux locaux —, et seul
    // change à qui.
    test('pour le reste, les deux bureaux se suivent', () {
      const propres = {
        OngletEffectif.dossierPension,
        OngletEffectif.decorations,
        OngletEffectif.appreciations,
      };
      for (final avecClasse in [true, false]) {
        List<OngletEffectif> sansLesPropres(Bureau b) =>
            ongletsDuBureau(b, avecClasse: avecClasse)
                .where((o) => !propres.contains(o))
                .toList();
        expect(
          sansLesPropres(Bureau.personnel),
          sansLesPropres(Bureau.scolarite),
        );
      }
    });

    // Elle est le chemin vers la fiche de chacun : la retirer à un bureau
    // l'empêcherait d'ouvrir le dossier de l'élève qu'il cherche.
    test('la liste nominative reste aux trois', () {
      for (final bureau in Bureau.values) {
        for (final avecClasse in [true, false]) {
          expect(
            ongletsDuBureau(bureau, avecClasse: avecClasse),
            contains(OngletEffectif.effectif),
            reason: '$bureau doit garder sa liste nominative',
          );
        }
      }
    });

    // Sous « toutes phases / stages », ni les résultats ni les contrôles ni
    // les statistiques n'ont de portée définie : ils ne paraissent pas.
    test("sans phase retenue, ce qui n'a pas de portée s'efface", () {
      // Les appréciations se cumulent sans peine sur une promotion : elles
      // restent.
      expect(ongletsDuBureau(Bureau.instruction, avecClasse: false), [
        OngletEffectif.effectif,
        OngletEffectif.appreciations,
      ]);
      expect(
        ongletsDuBureau(Bureau.scolarite, avecClasse: false),
        isNot(contains(OngletEffectif.statistiques)),
      );
    });
  });

  group('les sections du menu', () {
    // Le rangement reste vrai même s'il ne s'écrit nulle part : c'est lui qui
    // décide de l'ordre des entrées dans la colonne.
    test("l'administrateur voit les cinq bureaux, dans l'ordre", () {
      expect(_sections(_administrateur), [
        SectionNav.commun,
        SectionNav.instruction,
        SectionNav.scolarite,
        SectionNav.personnel,
        SectionNav.sante,
        SectionNav.soutienTechnique,
      ]);
    });

    test('une section sans entrée visible n’apparaît pas', () {
      // Le médecin ne tient que la santé.
      expect(_sections(_profil(RoleScolarite.medecin)), [
        SectionNav.commun,
        SectionNav.sante,
      ]);

      // Le commandant de division tient l'instruction et la scolarité,
      // rien de la santé ni du soutien technique.
      //
      // ⚠ LE PERSONNEL NE LUI EST PLUS OUVERT (20/12/2026). Sans savoir si
      // sa division instruit, on ne lui retire rien — SAUF le registre du
      // personnel de l'école, réservé à l'administrateur et au bureau RH.
      // Ailleurs l'ignorance ouvre, ici elle ferme.
      final sections = _sections(_profil(RoleScolarite.chefDivision));
      expect(sections, contains(SectionNav.instruction));
      expect(sections, contains(SectionNav.scolarite));
      expect(sections, isNot(contains(SectionNav.personnel)));
      expect(sections, isNot(contains(SectionNav.sante)));
      expect(sections, isNot(contains(SectionNav.soutienTechnique)));
    });

    test('les ressources humaines ne s’ouvrent pas à qui instruit', () {
      // Demandé le 20/12/2026 : le registre du personnel n'est ouvert qu'à
      // l'administrateur et au bureau RH. Un commandant de division garde la
      // scolarité, il perd le personnel.
      final chemins = elementsPour(
        _profil(RoleScolarite.chefDivision),
      ).map((e) => e.chemin);
      expect(chemins, contains('/scolarite'));
      expect(chemins, isNot(contains('/ressources-humaines')));

      // Le bureau RH, lui, l'a : sa division n'instruit personne.
      final rh = elementsPour(
        _profil(RoleScolarite.chefDivision),
        divisionInstruit: false,
      ).map((e) => e.chemin);
      expect(rh, contains('/ressources-humaines'));

      // L'élève n'a pas à lire la situation de ses camarades.
      final eleve = elementsPour(
        _profil(RoleScolarite.eleveStagiaire),
      ).map((e) => e.chemin);
      expect(eleve, isNot(contains('/scolarite')));
      expect(eleve, isNot(contains('/ressources-humaines')));
    });
  });

  group('la barre', () {
    // Les sections ne s'écrivent pas dans la colonne : on les avait posées en
    // intertitres, et elles hachaient la lecture plus qu'elles n'éclairaient.
    testWidgets('elle ne porte aucun intertitre de section', (tester) async {
      await _ouvrirLeMenu(tester, const Size(1600, 1400));
      for (final libelle in [
        'INSTRUCTION',
        'SCOLARITÉ',
        'RESSOURCES HUMAINES',
        'SANTÉ',
        'SOUTIEN TECHNIQUE',
        'GÉNÉRAL',
      ]) {
        expect(
          find.text(libelle),
          findsNothing,
          reason: '« $libelle » ne doit pas coiffer la colonne',
        );
      }
    });

    testWidgets('chaque bureau y porte son entrée', (tester) async {
      await _ouvrirLeMenu(tester, const Size(1600, 1400));
      expect(find.text('Instruction'), findsOneWidget);
      expect(find.text('Scolarité'), findsOneWidget);
      expect(find.text('Ressources humaines'), findsOneWidget);
    });

    testWidgets('repliée, elle ne garde que les icônes', (tester) async {
      await _ouvrirLeMenu(tester, const Size(800, 1400));
      expect(find.text('Ressources humaines'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Ressources humaines',
        ),
        findsOneWidget,
      );
    });
  });
}

/// L'effectif que chaque bureau tient, sous « Toutes » comme ailleurs.
///
/// La prise d'armes de la Scolarité annonçait 459 militaires là où les trois
/// divisions de formation n'en totalisaient que 203 : sous « Toutes », les
/// onglets de situation recevaient l'école entière, personnel compris. Ils
/// ne manient que des identifiants et ne pouvaient pas faire le partage
/// eux-mêmes ; c'est l'écran qui le leur dit désormais, par
/// `apprenantsDuBureau`.
Apprenant _personne(
  String id,
  ApprenantType type, {
  String? sectionId,
}) => Apprenant(
  id: id,
  divisionId: 'div',
  type: type,
  nom: 'NOM',
  prenom: id,
  statut: ApprenantStatut.actif,
  sectionId: sectionId,
);

final _ecole = <Apprenant>[
  _personne('e1', ApprenantType.eleve, sectionId: 's1'),
  _personne('e2', ApprenantType.eleve, sectionId: 's2'),
  _personne('st1', ApprenantType.stagiaire),
  _personne('p1', ApprenantType.personnel),
  _personne('p2', ApprenantType.personnel, sectionId: 's1'),
];

void epreuvesDuPartageParBureau() {
  group('chacun son effectif', () {
    test('la scolarité ne tient que les élèves et les stagiaires', () {
      expect(
        apprenantsDuBureau(_ecole, bureau: Bureau.scolarite),
        {'e1', 'e2', 'st1'},
      );
    });

    test('les ressources humaines ne tiennent que le personnel', () {
      expect(
        apprenantsDuBureau(_ecole, bureau: Bureau.personnel),
        {'p1', 'p2'},
      );
    });

    test('l\'instruction ne tient pas le personnel non plus', () {
      expect(
        apprenantsDuBureau(_ecole, bureau: Bureau.instruction),
        {'e1', 'e2', 'st1'},
      );
    });

    test('la section retenue restreint encore, sans mêler les bureaux', () {
      // 'p2' est dans la même section que 'e1' : la section ne doit pas le
      // ramener dans la scolarité.
      expect(
        apprenantsDuBureau(
          _ecole,
          bureau: Bureau.scolarite,
          sectionRetenue: 's1',
        ),
        {'e1'},
      );
    });

    test('aucun bureau ne tient l\'école entière', () {
      final scolarite = apprenantsDuBureau(_ecole, bureau: Bureau.scolarite);
      final personnel = apprenantsDuBureau(_ecole, bureau: Bureau.personnel);
      expect(scolarite.intersection(personnel), isEmpty);
      expect(scolarite.length + personnel.length, _ecole.length);
    });
  });
}
