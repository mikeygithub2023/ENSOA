import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/apprenants/fiche_apprenant_pdf.dart';
import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/models/diplome_personnel.dart';

/// Ce que porte la fiche individuelle imprimée.
///
/// POURQUOI ON ÉPROUVE LE CONTENU ET NON LE PDF. Le texte d'un document PDF
/// est compressé, et écrit en codes de glyphes dès qu'une police est
/// embarquée : on ne peut pas le relire dans les octets produits. Une règle
/// qu'on ne peut pas relire n'est pas tenue — elle repose sur la vigilance
/// de celui qui relit le code, et la vigilance s'use. `blocsDeLaFiche`
/// existe pour cela : elle rend ce que la feuille portera, avant la mise en
/// page, et c'est sur elle que portent ces épreuves.
///
/// Ce qu'elles ne disent pas : si la feuille est belle, si une colonne
/// déborde, si un bloc se coupe en bas de page. Cela se voit, cela ne se
/// mesure pas ici.
void main() {
  Apprenant faire({
    required ApprenantType type,
    String? matricule,
    int? codeGrade,
    String? categorie,
    String? qualification,
    String? observations,
  }) {
    return Apprenant(
      id: 'id-1',
      divisionId: 'div-1',
      type: type,
      nom: 'KOUASSI',
      prenom: 'Yao Jean',
      statut: ApprenantStatut.actif,
      matricule: matricule,
      codeGrade: codeGrade,
      categorie: categorie,
      qualification: qualification,
      observations: observations,
    );
  }

  List<String> titres(List<BlocFiche> blocs) =>
      blocs.map((b) => b.titre).toList();

  String? valeur(List<BlocFiche> blocs, String libelle) {
    for (final b in blocs) {
      for (final c in b.champs) {
        if (c.libelle == libelle) return c.valeur;
      }
    }
    return null;
  }

  group('le matricule d\'un officier', () {
    test('NE S\'IMPRIME JAMAIS EN CLAIR', () {
      // Code grade 10 et plus : du sous-lieutenant au colonel.
      final blocs = blocsDeLaFiche(
        faire(
          type: ApprenantType.personnel,
          matricule: '123456',
          codeGrade: 12,
        ),
      );

      // Ni dans la rubrique Matricule...
      expect(valeur(blocs, 'Matricule'), isNot('123456'));
      expect(valeur(blocs, 'Matricule'), mentionMatriculeSecret);

      // ...ni nulle part ailleurs sur la feuille. C'est l'assertion qui
      // compte : un champ ajouté un jour et nourri de `matricule` plutôt
      // que de `matriculeAffiche` ferait tomber celle-ci, pas l'autre.
      final toutLeTexte = blocs
          .expand((b) => b.champs)
          .map((c) => c.valeur)
          .join(' | ');
      expect(toutLeTexte, isNot(contains('123456')));
    });

    test('celui d\'un sous-officier s\'imprime', () {
      final blocs = blocsDeLaFiche(
        faire(type: ApprenantType.personnel, matricule: '654321', codeGrade: 6),
      );
      expect(valeur(blocs, 'Matricule'), '654321');
    });
  });

  group('la frontière entre l\'élève et le personnel', () {
    test('un élève ne porte pas d\'état nominatif', () {
      final blocs = blocsDeLaFiche(faire(type: ApprenantType.eleve));
      expect(
        titres(blocs),
        isNot(contains(anyOf('AFFECTATION', 'CARRIÈRE MILITAIRE'))),
      );
      expect(titres(blocs), isNot(contains('SOLDE ET RÉGIE')));
      // Mais il garde ce qui vaut pour tous.
      expect(titres(blocs), containsAll(['CARRIÈRE', 'IDENTITÉ', 'FILIATION']));
    });

    test('un personnel le porte', () {
      final blocs = blocsDeLaFiche(faire(type: ApprenantType.personnel));
      expect(
        titres(blocs),
        containsAll(['AFFECTATION', 'CARRIÈRE MILITAIRE', 'SOLDE ET RÉGIE']),
      );
    });

    test('LA RÈGLE EST `aUnEtatNominatif`, PAS LE TYPE : un stagiaire dont une '
        'rubrique DORH est remplie le porte aussi', () {
      // Même règle qu'à l'écran. Si l'un des deux change un jour sans
      // l'autre, la feuille cessera de dire ce que la fiche affiche.
      final blocs = blocsDeLaFiche(
        faire(type: ApprenantType.stagiaire, categorie: 'Sous-officier'),
      );
      expect(titres(blocs), contains('AFFECTATION'));
    });

    test('la classe ne paraît que pour un élève', () {
      expect(
        valeur(
          blocsDeLaFiche(faire(type: ApprenantType.eleve), classeNom: '1re C'),
          'Classe',
        ),
        '1re C',
      );
      expect(
        valeur(
          blocsDeLaFiche(
            faire(type: ApprenantType.personnel),
            classeNom: '1re C',
          ),
          'Classe',
        ),
        isNull,
      );
    });
  });

  group('les rubriques vides', () {
    test('portent un tiret plutôt que de disparaître', () {
      // Une rubrique absente ne se distingue pas, sur papier, d'une rubrique
      // oubliée. Le modèle le dit pour l'écran ; cela vaut plus encore ici.
      final blocs = blocsDeLaFiche(faire(type: ApprenantType.eleve));
      expect(valeur(blocs, 'Lieu de naissance'), '—');
      expect(valeur(blocs, 'Nom et prénoms du père'), '—');
    });

    test('mais un bloc entier sans contenu ne paraît pas', () {
      final sans = blocsDeLaFiche(faire(type: ApprenantType.eleve));
      expect(titres(sans), isNot(contains('OBSERVATIONS')));
      expect(titres(sans), isNot(contains('FORMATION CIVILE')));

      final avec = blocsDeLaFiche(
        faire(
          type: ApprenantType.personnel,
          qualification: 'Maçon',
          observations: 'Rien à signaler.',
        ),
      );
      expect(titres(avec), containsAll(['FORMATION CIVILE', 'OBSERVATIONS']));
    });

    test('l\'élève n\'a jamais d\'observations imprimées', () {
      final blocs = blocsDeLaFiche(
        faire(type: ApprenantType.eleve, observations: 'Très bon élément.'),
      );
      expect(titres(blocs), isNot(contains('OBSERVATIONS')));
    });
  });

  group('les diplômes', () {
    test('paraissent tous, chacun sur sa ligne, avec leur date', () {
      final blocs = blocsDeLaFiche(
        faire(type: ApprenantType.personnel),
        diplomes: [
          DiplomePersonnel(
            nature: NatureDiplome.militaire,
            intitule: 'BSAT',
            obtenuLe: DateTime(2019, 5, 12),
          ),
          const DiplomePersonnel(
            nature: NatureDiplome.militaire,
            intitule: 'CM1',
          ),
          const DiplomePersonnel(
            nature: NatureDiplome.civil,
            intitule: 'BTS MAINTENANCE',
          ),
        ],
      );

      final militaire = blocs.firstWhere(
        (b) => b.titre == 'FORMATION MILITAIRE',
      );
      final lignes = militaire.champs
          .where((c) => c.libelle == 'Diplôme militaire')
          .map((c) => c.valeur)
          .toList();
      expect(lignes, ['BSAT (12/05/2019)', 'CM1']);

      // Le civil ne se mélange pas au militaire.
      expect(lignes.join(), isNot(contains('BTS')));
      final civile = blocs.firstWhere((b) => b.titre == 'FORMATION CIVILE');
      expect(
        civile.champs.where((c) => c.libelle == 'Diplôme civil').length,
        1,
      );
    });
  });
}
