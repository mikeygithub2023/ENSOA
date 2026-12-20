import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:sig_ensoa/core/telephone.dart';
import '../../models/apprenant.dart';
import '../../models/diplome_personnel.dart';
import 'pdf_header.dart';

/// La fiche individuelle, telle qu'on la pose dans un dossier.
///
/// UN SEUL DOCUMENT POUR L'ÉLÈVE ET POUR LE PERSONNEL, parce qu'ils sont une
/// seule et même table : `scolarite.apprenants`, distinguée par
/// `ApprenantType`. Deux générateurs auraient divergé au premier champ
/// ajouté d'un côté et oublié de l'autre.
///
/// Ce que l'un porte et pas l'autre est décidé par les mêmes règles qu'à
/// l'écran — `aUnEtatNominatif`, `aUneFormationCivile` —, et non par le type.
/// Un stagiaire dont quelqu'un a renseigné une rubrique DORH voit donc
/// paraître son état nominatif, exactement comme sur sa fiche à l'écran.
/// Si la règle change un jour, elle changera pour les deux à la fois.
///
/// CE QUE CETTE FICHE NE PORTE PAS : les permissions, absences, notes,
/// consultations et mouvements. Chacune de ces listes a déjà son propre
/// document imprimable, et les empiler ici donnerait une liasse là où on
/// demande une fiche.
///
/// Comme les sept autres documents de l'application, ce fichier NE DÉPEND
/// PAS DE FLUTTER : ni `rootBundle`, ni provider Riverpod. L'appelant charge
/// les armoiries, la police et la photo, et les passe. C'est ce qui permet
/// de l'éprouver en Dart pur.
pw.Document buildFicheApprenantPdf(
  Apprenant apprenant, {
  required pw.MemoryImage armoiries,
  required pw.ThemeData? theme,
  List<DiplomePersonnel> diplomes = const [],
  String? classeNom,
  String libelleClasse = 'Classe',
  String? sectionNom,
  String? divisionNom,
  pw.ImageProvider? photo,
  DateTime? editeeLe,
}) {
  final doc = pw.Document(theme: theme);
  final jour = editeeLe ?? DateTime.now();

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 24),
      header: (context) => context.pageNumber == 1
          ? pw.Column(
              children: [
                buildInstitutionalHeader(armoiries),
                pw.SizedBox(height: 14),
              ],
            )
          : pw.SizedBox(height: 0),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Fiche éditée le ${_dateFmt.format(jour)}',
              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
            ),
            pw.Text(
              'Page ${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
      build: (context) => [
        _titre(apprenant),
        pw.SizedBox(height: 6),
        _bandeauIdentite(apprenant, photo: photo, divisionNom: divisionNom),
        pw.SizedBox(height: 8),
        for (final bloc in blocsDeLaFiche(
          apprenant,
          classeNom: classeNom,
          libelleClasse: libelleClasse,
          sectionNom: sectionNom,
          diplomes: diplomes,
        ))
          _bloc(bloc.titre, bloc.champs),
      ],
    ),
  );

  return doc;
}

/// Un couple libellé / valeur, tel qu'il paraît sur la feuille.
typedef ChampFiche = ({String libelle, String valeur});

/// Un bloc titré de la fiche.
typedef BlocFiche = ({String titre, List<ChampFiche> champs});

/// CE QUE LA FICHE PORTE, avant toute mise en page.
///
/// Séparé du dessin à dessein : c'est ici que se décident les deux choses
/// qui méritent une épreuve plutôt que ma vigilance — le matricule d'un
/// officier, qui ne doit jamais s'imprimer en clair, et la frontière entre
/// la fiche d'un élève et celle d'un personnel. Le texte d'un PDF est
/// compressé et encodé en glyphes : on ne peut pas le relire dans les
/// octets produits. Une règle qu'on ne peut pas relire n'est pas tenue.
List<BlocFiche> blocsDeLaFiche(
  Apprenant apprenant, {
  String? classeNom,
  String libelleClasse = 'Classe',
  String? sectionNom,
  List<DiplomePersonnel> diplomes = const [],
}) {
  final militaires = diplomes
      .where((d) => d.nature == NatureDiplome.militaire)
      .toList();
  final civils = diplomes
      .where((d) => d.nature == NatureDiplome.civil)
      .toList();

  ChampFiche c(String libelle, String valeur) =>
      (libelle: libelle, valeur: valeur);

  return [
    (
      titre: 'CARRIÈRE',
      champs: [
        c('Type', apprenant.type.label),
        c('Statut', apprenant.statut.label),
        if (apprenant.type == ApprenantType.eleve)
          c(libelleClasse, _ou(classeNom)),
        c('Section', _ou(sectionNom, vide: 'Non affecté')),
        c('Grade', _ou(apprenant.grade)),
        if (apprenant.aUnEtatNominatif) ...[
          c('Catégorie', _ou(apprenant.categorie)),
          c('Code grade DORH', _ou(apprenant.codeGrade?.toString())),
        ],
      ],
    ),
    (
      titre: 'IDENTITÉ',
      champs: [
        c('Né(e) le', _jourEtAge(apprenant.dateNaissance)),
        c('Lieu de naissance', _ou(apprenant.lieuNaissance)),
        c('Sexe', _ou(apprenant.sexe)),
        c('Téléphone', telephoneLisible(apprenant.telephone)),
        c('E-mail', _ou(apprenant.email)),
        c('Ethnie', _ou(apprenant.ethnie)),
      ],
    ),
    if (apprenant.aUnEtatNominatif)
      (
        titre: 'AFFECTATION',
        champs: [
          c("Unité d'appartenance", _ou(apprenant.unite)),
          c('Position statutaire', _ou(apprenant.positionStatutaire)),
          c("Service d'affectation", _ou(apprenant.serviceAffectation)),
          c('Emploi tenu', _ou(apprenant.emploiTenu)),
          c("Arrivée dans l'unité", _jour(apprenant.dateArriveeUnite)),
          c('Durée en unité', _ou(dureeEnUnite(apprenant.dateArriveeUnite))),
        ],
      ),
    if (apprenant.aUnEtatNominatif)
      (
        titre: 'CARRIÈRE MILITAIRE',
        champs: [
          c('Mécano', _ou(apprenant.numeroMecano)),
          // Le matricule d'un officier ne s'imprime pas en clair. La règle
          // de `matriculeAffiche` vise explicitement « un écran ou une
          // liste imprimée », et une feuille circule plus qu'un écran.
          c('Matricule', _ou(apprenant.matriculeAffiche)),
          c('Début de service', _jour(apprenant.dateDebutService)),
          c('Nomination au grade', _jour(apprenant.dateNomination)),
          c('Départ à la retraite', _jour(apprenant.dateRetraite)),
        ],
      ),
    (
      titre: 'FILIATION',
      champs: [
        c('Situation matrimoniale', _ou(apprenant.situationMatrimoniale)),
        c('Enfant(s)', _ou(apprenant.nombreEnfants?.toString())),
        c('Nom et prénoms du père', _ou(apprenant.nomPere)),
        c('Nom et prénoms de la mère', _ou(apprenant.nomMere)),
      ],
    ),
    (
      titre: 'URGENCE & SANTÉ',
      champs: [
        c("Contact d'urgence", _ou(apprenant.urgenceNom)),
        c('Lien de parenté', _ou(apprenant.urgenceLien)),
        c('Contact(s)', telephoneLisible(apprenant.urgenceContact)),
        c('Autre contact', telephoneLisible(apprenant.contact)),
        c('Taille / Poids', _tailleEtPoids(apprenant)),
        c('Groupe sanguin', _ou(apprenant.groupeSanguin)),
      ],
    ),
    if (apprenant.aUnEtatNominatif) ...[
      (
        titre: 'FORMATION MILITAIRE',
        champs: [
          c('Domaine de spécialité', _ou(apprenant.domaine)),
          // Les diplômes paraissent un par ligne, libellé répété : sur une
          // feuille, une liste à puces dans une case se lit mal.
          for (final d in militaires) c('Diplôme militaire', _diplome(d)),
        ],
      ),
      (
        titre: 'SOLDE ET RÉGIE',
        champs: [
          c('Matricule solde', _ou(apprenant.matriculeSolde)),
          c('Régie DORH', _ou(apprenant.regieDorh)),
          c('Régie solde', _ou(apprenant.regieSolde)),
        ],
      ),
    ],
    if (apprenant.aUneFormationCivile || civils.isNotEmpty)
      (
        titre: 'FORMATION CIVILE',
        champs: [
          c('Qualification', _ou(apprenant.qualification)),
          c('Permis de conduire', _ou(apprenant.permisConduire)),
          for (final d in civils) c('Diplôme civil', _diplome(d)),
        ],
      ),
    // La fiche d'un élève ne porte pas d'observations (demande de l'école,
    // 20 décembre 2026) : elles restent à l'écran.
    if (apprenant.type != ApprenantType.eleve &&
        (apprenant.observations ?? '').trim().isNotEmpty)
      (titre: 'OBSERVATIONS', champs: [c('', apprenant.observations!.trim())]),
  ];
}

String _diplome(DiplomePersonnel d) => d.obtenuLe == null
    ? d.intitule
    : '${d.intitule} (${_dateFmt.format(d.obtenuLe!)})';

final _dateFmt = DateFormat('dd/MM/yyyy');

String _ou(String? valeur, {String vide = '—'}) {
  final v = (valeur ?? '').trim();
  return v.isEmpty ? vide : v;
}

String _jour(DateTime? quand) => quand == null ? '—' : _dateFmt.format(quand);

/// La date de naissance et l'âge ensemble : sur une feuille, celui qui lit
/// n'a pas de calculette, et c'est l'âge qui l'intéresse.
String _jourEtAge(DateTime? naissance) {
  if (naissance == null) return '—';
  final ans = ageEnAnnees(naissance);
  final date = _dateFmt.format(naissance);
  return ans == null ? date : '$date  ($ans ans)';
}

String _tailleEtPoids(Apprenant a) {
  final t = a.tailleCm;
  final p = a.poidsKg;
  if (t == null && p == null) return '—';
  final gauche = t == null ? '—' : '$t cm';
  final droite = p == null ? '—' : '$p kg';
  return '$gauche / $droite';
}

pw.Widget _titre(Apprenant apprenant) {
  return pw.Center(
    child: pw.Column(
      children: [
        pw.Text(
          'FICHE INDIVIDUELLE',
          style: pw.TextStyle(
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
            decoration: pw.TextDecoration.underline,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          apprenant.type.label.toUpperCase(),
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
      ],
    ),
  );
}

/// Le bandeau du haut : la photo, le nom, et les trois choses qu'on cherche
/// en prenant la feuille — grade, matricule, division.
pw.Widget _bandeauIdentite(
  Apprenant apprenant, {
  pw.ImageProvider? photo,
  String? divisionNom,
}) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.black, width: 0.75),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Le cadre de la photo est dessiné même sans photo : une fiche
        // imprimée sans portrait garde la place d'en coller un.
        pw.Container(
          width: 64,
          height: 80,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey600, width: 0.5),
          ),
          alignment: pw.Alignment.center,
          child: photo == null
              ? pw.Text(
                  'PHOTO',
                  style: const pw.TextStyle(
                    fontSize: 7,
                    color: PdfColors.grey600,
                  ),
                )
              : pw.Image(photo, fit: pw.BoxFit.cover),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                apprenant.nomComplet.toUpperCase(),
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 6),
              _paire('Grade', _ou(apprenant.grade)),
              _paire('Matricule', _ou(apprenant.matriculeAffiche)),
              _paire('Division', _ou(divisionNom)),
            ],
          ),
        ),
      ],
    ),
  );
}

pw.Widget _paire(String label, String valeur) {
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2),
    child: pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(
            text: '$label : ',
            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
          ),
          pw.TextSpan(text: valeur, style: const pw.TextStyle(fontSize: 8)),
        ],
      ),
    ),
  );
}

/// Un bloc titré, en deux colonnes de paires — la même disposition que les
/// cartes de la fiche à l'écran, pour qu'on retrouve ce qu'on a lu.
///
/// Les champs vides portent « — » plutôt que de disparaître : le modèle le
/// dit pour l'écran, et cela vaut plus encore sur papier, où une rubrique
/// absente ne se distingue pas d'une rubrique oubliée.
pw.Widget _bloc(String titre, List<ChampFiche> champs) {
  // Un bloc d'un seul champ sans libelle - les observations - tient sur
  // toute la largeur : le couper en deux colonnes hacherait le texte.
  if (champs.length == 1 && champs.first.libelle.isEmpty) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _titreDeBloc(titre),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 4),
            child: pw.Text(
              champs.first.valeur,
              style: const pw.TextStyle(fontSize: 8),
            ),
          ),
        ],
      ),
    );
  }

  final lignes = <pw.TableRow>[];
  for (var i = 0; i < champs.length; i += 2) {
    final gauche = champs[i];
    final droite = i + 1 < champs.length ? champs[i + 1] : null;
    lignes.add(
      pw.TableRow(
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1, horizontal: 4),
            child: _paire(gauche.libelle, gauche.valeur),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1, horizontal: 4),
            child: droite == null
                ? pw.SizedBox()
                : _paire(droite.libelle, droite.valeur),
          ),
        ],
      ),
    );
  }

  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        _titreDeBloc(titre),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(1),
            1: pw.FlexColumnWidth(1),
          },
          children: lignes,
        ),
      ],
    ),
  );
}

pw.Widget _titreDeBloc(String titre) {
  return pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 2),
    padding: const pw.EdgeInsets.symmetric(vertical: 1, horizontal: 4),
    color: PdfColors.grey300,
    child: pw.Text(
      titre,
      style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
    ),
  );
}
