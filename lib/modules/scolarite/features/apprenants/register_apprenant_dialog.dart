import 'package:sig_ensoa/core/formulaire.dart';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/diplome.dart';
import '../../models/diplome_personnel.dart';
import '../../models/division.dart';
import '../../models/promotion.dart';
import '../../models/section.dart';
import '../matieres/providers/matieres_providers.dart';
import '../../models/mouvement_personnel.dart';
import 'data/apprenants_repository.dart';
import 'data/mouvements_repository.dart';
import 'providers/mouvements_providers.dart';
import 'grade_defaults.dart';
import 'providers/apprenants_providers.dart';
import 'package:sig_ensoa/core/telephone.dart';

const _situationMatrimonialeOptions = [
  'Célibataire',
  'Marié(e)',
  'Divorcé(e)',
  'Veuf(ve)',
];
const _groupeSanguinOptions = [
  'A+',
  'A-',
  'B+',
  'B-',
  'AB+',
  'AB-',
  'O+',
  'O-',
];

/// Les étapes de la boîte, nommées plutôt que numérotées.
///
/// « Carrière militaire » ne paraît que sur une fiche de personnel : un rang
/// ne dirait donc plus laquelle, la liste changeant d'une fiche à l'autre.
enum _Etape { identite, carriere, filiation, urgence, formation, recap }

class _StepDef {
  const _StepDef(this.id, this.label);
  final _Etape id;
  final String label;
}

/// Ouvre le formulaire d'enregistrement d'une fiche — reprend les rubriques
/// de la fiche signalétique papier (DFS), réparties en étapes. Le type, la
/// division et la classe/stage ne sont pas demandés : on est déjà dans une
/// portée précise au moment d'ouvrir ce formulaire.
///
/// [classe] est nulle pour le personnel de l'école : la Division de
/// Commandement et Logistique n'instruit personne, elle n'a ni phase ni
/// stage où ouvrir une fiche. C'est ce qui distingue les trois types —
/// phase : élève, stage : stagiaire, rien : personnel.
Future<void> showRegisterApprenantDialog(
  BuildContext context, {
  required Division division,
  required Classe? classe,
  Promotion? promotion,
  Apprenant? existing,
  bool nouvelAffecte = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(24),
      child: _RegisterApprenantDialog(
        division: division,
        classe: classe,
        promotion: promotion,
        existing: existing,
        nouvelAffecte: nouvelAffecte,
      ),
    ),
  );
}

class _RegisterApprenantDialog extends ConsumerStatefulWidget {
  const _RegisterApprenantDialog({
    required this.division,
    required this.classe,
    this.promotion,
    this.existing,
    this.nouvelAffecte = false,
  });

  final Division division;

  /// La phase où l'élève commence — celle où il se trouve aujourd'hui.
  /// Pour un stagiaire, son stage. Nulle pour le personnel de l'école.
  final Classe? classe;

  /// La promotion dans laquelle l'élève est inscrit. C'est elle qui le
  /// rattache à l'école : il suivra toutes ses phases. Nulle pour un
  /// stagiaire.
  final Promotion? promotion;
  final Apprenant? existing;

  /// La fiche s'ouvre pour un militaire qui ARRIVE à l'école : elle porte le
  /// titre de nouvel affecté, et son mouvement d'affectation s'inscrit dans
  /// la foulée. Sans objet en modification — un titre ne se donne pas en
  /// corrigeant un numéro de téléphone.
  final bool nouvelAffecte;

  @override
  ConsumerState<_RegisterApprenantDialog> createState() =>
      _RegisterApprenantDialogState();
}

class _RegisterApprenantDialogState
    extends ConsumerState<_RegisterApprenantDialog> {
  final _formKey = GlobalKey<FormState>();

  final _matriculeCtrl = TextEditingController();
  final _gradeCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();
  final _prenomsCtrl = TextEditingController();
  final _telephoneCtrl = TextEditingController();
  final _ethnieCtrl = TextEditingController();
  final _lieuNaissanceCtrl = TextEditingController();
  final _enfantsCtrl = TextEditingController();
  final _pereCtrl = TextEditingController();
  final _mereCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _urgenceNomCtrl = TextEditingController();
  final _urgenceLienCtrl = TextEditingController();
  final _urgenceContactCtrl = TextEditingController();
  final _tailleCtrl = TextEditingController();
  final _poidsCtrl = TextEditingController();
  final _qualificationCtrl = TextEditingController();
  final _permisCtrl = TextEditingController();

  // --- L'état nominatif de la DORH ---------------------------------------
  // Il n'arrivait que par l'import du classeur Excel : une catégorie fausse,
  // un mécano mal lu, une date de retraite absente ne se corrigeaient qu'en
  // réimportant tout.
  final _codeGradeCtrl = TextEditingController();
  final _mecanoCtrl = TextEditingController();
  final _emploiTenuCtrl = TextEditingController();
  final _diplomeMilitaireCtrl = TextEditingController();
  final _domaineCtrl = TextEditingController();
  final _diplomeCivilCtrl = TextEditingController();
  final _matriculeSoldeCtrl = TextEditingController();
  final _regieDorhCtrl = TextEditingController();
  final _regieSoldeCtrl = TextEditingController();
  final _observationsCtrl = TextEditingController();
  String? _categorie;
  DateTime? _dateDebutService;
  DateTime? _dateNomination;
  DateTime? _dateRetraite;
  DateTime? _diplomeMilitaireObtenuLe;

  // --- L'affectation : unité, position, service, arrivée dans l'unité ------
  // Ouverte à la saisie le 19 décembre 2026, à la demande de l'école. Un
  // mouvement reste la façon de dire un changement réel ; ces champs
  // corrigent une donnée mal reçue.
  final _uniteCtrl = TextEditingController();
  final _positionCtrl = TextEditingController();
  final _serviceFicheCtrl = TextEditingController();
  DateTime? _dateArriveeUnite;

  /// Les diplômes militaires et civils du personnel, autant qu'il en a.
  final List<_DiplomeSaisi> _diplomesPersonnel = [];

  /// Vrai quand la liste a été lue en base (ou qu'il n'y avait rien à lire,
  /// pour une fiche neuve). Tant qu'elle ne l'est pas, le brouillon ne dit
  /// rien des diplômes : récrire une liste qu'on n'a pas lue l'effacerait.
  bool _diplomesPersonnelLus = false;
  int _prochaineCleDiplome = 0;

  // --- Ce qui n'existe que pour un nouvel affecté ---------------------------
  final _serviceCtrl = TextEditingController();
  final _referenceCtrl = TextEditingController();
  final _observationAffectationCtrl = TextEditingController();

  /// Le jour où l'affectation prend effet. Posée à aujourd'hui à l'ouverture
  /// plutôt que laissée vide : une arrivée se saisit le jour où elle a lieu,
  /// et une date obligatoire qu'on oublie de remplir arrête un formulaire de
  /// cinq étapes à la dernière.
  DateTime? _dateAffectation;

  DateTime? _dateNaissance;
  String? _situationMatrimoniale;
  String? _sexe;
  ApprenantStatut _statut = ApprenantStatut.actif;
  String? _groupeSanguin;
  int _currentStep = 0;
  bool _submitting = false;

  /// Le motif du dernier refus, affiché dans la boîte plutôt qu'en bandeau.
  String? _erreur;

  /// Diplômes ajoutés au catalogue pendant cette session mais pas encore
  /// confirmés en base — fusionnés avec le catalogue Supabase (`diplomesProvider`)
  /// à chaque ouverture du sélecteur.
  List<String> _diplomesDisponibles = [];
  final Set<String> _selectedDiplomes = {};

  Uint8List? _photoBytes;
  String? _photoName;
  String? _existingPhotoUrl;

  bool get _isEditing => widget.existing != null;

  /// La section de sa promotion, quand la répartition est faite.
  String? _sectionId;

  /// Ce que la fiche décrit, déduit de la portée : une phase tient des
  /// élèves, un stage des stagiaires, et l'absence des deux — la Division
  /// de Commandement et Logistique — du personnel.
  String get _typeFiche => switch (widget.classe?.type) {
    ClasseType.phase => 'eleve',
    ClasseType.stage => 'stagiaire',
    null => 'personnel',
  };

  /// Cette fiche tient-elle un état nominatif ?
  ///
  /// Le personnel de l'école arrive avec le sien — catégorie, mécano, dates
  /// de carrière, régies, emploi tenu. Un élève en formation n'en porte
  /// rien : lui ouvrir l'étape allongerait d'une page l'inscription d'une
  /// promotion entière, pour des champs qui resteraient vides. Le stagiaire
  /// suit l'élève : sa fiche relève de la Scolarité, pas du bureau RH.
  bool get _tientUnEtatNominatif => _typeFiche == 'personnel';

  /// Les étapes de cette fiche-ci.
  List<_StepDef> get _steps => [
    const _StepDef(_Etape.identite, 'Identité'),
    if (_tientUnEtatNominatif)
      const _StepDef(_Etape.carriere, 'Carrière militaire'),
    const _StepDef(_Etape.filiation, 'Filiation'),
    const _StepDef(_Etape.urgence, 'Urgence & santé'),
    const _StepDef(_Etape.formation, 'Formation'),
    const _StepDef(_Etape.recap, 'Récapitulatif'),
  ];

  /// OFF, SOF, MDR — et la catégorie déjà portée par la fiche si elle n'en
  /// est pas une. Les listes reçues en ont parfois d'autres ; une liste
  /// fermée les perdrait à la première correction.
  List<String> get _categoriesProposees {
    const connues = ['OFF', 'SOF', 'MDR'];
    final existante = widget.existing?.categorie?.trim();
    return [
      ...connues,
      if (existante != null &&
          existante.isNotEmpty &&
          !connues.contains(existante))
        existante,
    ];
  }

  /// La promotion où l'élève est inscrit, d'où qu'on la tienne : de
  /// l'écran qui a ouvert le formulaire, de la fiche qu'on modifie, ou de
  /// la phase elle-même. Nulle pour un stagiaire et pour le personnel —
  /// c'est elle qui décide si la section se demande.
  String? get _promotionId =>
      widget.promotion?.id ??
      widget.existing?.promotionId ??
      widget.classe?.promotionId;

  /// Le mot qui désigne la fiche, au singulier.
  String get _motFiche => switch (widget.classe?.type) {
    ClasseType.phase => 'élève',
    ClasseType.stage => 'stagiaire',
    null => widget.nouvelAffecte ? 'nouvel affecté' : 'membre du personnel',
  };

  @override
  void initState() {
    super.initState();
    if (widget.nouvelAffecte) _dateAffectation = DateTime.now();
    final existing = widget.existing;
    if (existing == null) {
      final classe = widget.classe;
      if (classe != null && classe.type == ClasseType.phase) {
        // Le grade se lit sur la PROMOTION de la phase, pas sur la
        // phase elle-même. Tant que les promotions ne sont pas
        // chargées, on ne propose rien plutôt que de proposer faux.
        final promotions =
            ref.read(promotionsListProvider).value ?? const <Promotion>[];
        final promotion = promotions
            .where((p) => p.id == classe.promotionId)
            .map((p) => p.nom)
            .firstOrNull;
        _gradeCtrl.text =
            gradeDeLaPromotion(promotion, divisionCode: widget.division.code) ??
            '';
      }
      return;
    }

    _sectionId = existing.sectionId;

    _matriculeCtrl.text = existing.matricule ?? '';
    _gradeCtrl.text = existing.grade ?? '';
    _nomCtrl.text = existing.nom;
    _prenomsCtrl.text = existing.prenom;
    _telephoneCtrl.text = existing.telephone ?? '';
    _ethnieCtrl.text = existing.ethnie ?? '';
    _lieuNaissanceCtrl.text = existing.lieuNaissance ?? '';
    _enfantsCtrl.text = existing.nombreEnfants?.toString() ?? '';
    _pereCtrl.text = existing.nomPere ?? '';
    _mereCtrl.text = existing.nomMere ?? '';
    _emailCtrl.text = existing.email ?? '';
    _urgenceNomCtrl.text = existing.urgenceNom ?? '';
    _urgenceLienCtrl.text = existing.urgenceLien ?? '';
    _urgenceContactCtrl.text = existing.urgenceContact ?? '';
    _tailleCtrl.text = existing.tailleCm?.toString() ?? '';
    _poidsCtrl.text = existing.poidsKg?.toString() ?? '';
    _qualificationCtrl.text = existing.qualification ?? '';
    _permisCtrl.text = existing.permisConduire ?? '';

    // ⚠ L'état nominatif se reprend TOUJOURS, même quand l'étape ne paraît
    // pas — fiche d'élève ou de stagiaire. La modification écrit maintenant
    // ces colonnes : un champ laissé vide les effacerait, et c'est
    // exactement la panne que le partage des colonnes avait arrêtée.
    _categorie = existing.categorie;
    _codeGradeCtrl.text = existing.codeGrade?.toString() ?? '';
    _mecanoCtrl.text = existing.numeroMecano ?? '';
    _emploiTenuCtrl.text = existing.emploiTenu ?? '';
    _dateDebutService = existing.dateDebutService;
    _dateNomination = existing.dateNomination;
    _dateRetraite = existing.dateRetraite;
    _diplomeMilitaireCtrl.text = existing.diplomeMilitaire ?? '';
    _diplomeMilitaireObtenuLe = existing.diplomeMilitaireObtenuLe;
    _domaineCtrl.text = existing.domaine ?? '';
    _diplomeCivilCtrl.text = existing.diplomeCivil ?? '';
    _matriculeSoldeCtrl.text = existing.matriculeSolde ?? '';
    _regieDorhCtrl.text = existing.regieDorh ?? '';
    _regieSoldeCtrl.text = existing.regieSolde ?? '';
    _observationsCtrl.text = existing.observations ?? '';
    _uniteCtrl.text = existing.unite ?? '';
    _positionCtrl.text = existing.positionStatutaire ?? '';
    _serviceFicheCtrl.text = existing.serviceAffectation ?? '';
    _dateArriveeUnite = existing.dateArriveeUnite;
    _dateNaissance = existing.dateNaissance;
    _situationMatrimoniale = existing.situationMatrimoniale;
    _sexe = existing.sexe;
    _statut = existing.statut;
    _groupeSanguin = existing.groupeSanguin;

    if (_tientUnEtatNominatif) {
      ref
          .read(apprenantsRepositoryProvider)
          .fetchDiplomesPersonnel(existing.id)
          .then((diplomes) {
            if (!mounted) return;
            setState(() {
              _diplomesPersonnel
                ..clear()
                ..addAll(diplomes.map(_saisir));
              _diplomesPersonnelLus = true;
            });
          })
          // Liste illisible : on la laisse en place plutôt que de risquer de
          // l'effacer — le brouillon n'en dira rien.
          .catchError((Object _) {});
    }

    ref.read(apprenantsRepositoryProvider).fetchDiplomes(existing.id).then((
      diplomes,
    ) {
      if (!mounted) return;
      setState(() {
        _diplomesDisponibles = diplomes;
        _selectedDiplomes.addAll(diplomes);
      });
    });

    final photoPath = existing.photoPath;
    if (photoPath != null) {
      ref.read(apprenantsRepositoryProvider).getPhotoSignedUrl(photoPath).then((
        url,
      ) {
        if (!mounted) return;
        setState(() => _existingPhotoUrl = url);
      });
    }
  }

  bool _photoRemoved = false;

  /// L'appareil photo n'existe que sur la tablette : `image_picker` ne sait
  /// pas ouvrir de caméra sur le poste de travail, et proposer un bouton qui
  /// ne fait rien serait pire que de ne pas le proposer. Sur le web (PWA), on
  /// s'en tient au choix de fichier, qui ouvre lui-même la caméra là où le
  /// navigateur le permet — un bouton « prendre une photo » n'y est pas sûr.
  bool get _peutPhotographier =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Prise de vue sur place — l'élève est devant l'agent qui l'inscrit.
  ///
  /// La photo est réduite avant d'être gardée : une fiche signalétique n'a
  /// pas besoin des douze mégapixels de la tablette, et l'envoi comme le
  /// stockage s'en trouvent allégés d'autant.
  Future<void> _prendrePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 800,
      imageQuality: 75,
      preferredCameraDevice: CameraDevice.rear,
    );
    if (photo == null) return;
    final octets = await photo.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photoBytes = octets;
      _photoName = photo.name.isEmpty ? 'photo.jpg' : photo.name;
      _photoRemoved = false;
    });
  }

  Future<void> _pickPhoto() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null) return;
    final file = result.files.single;
    if (file.bytes == null) return;
    setState(() {
      _photoBytes = file.bytes;
      _photoName = file.name;
      _photoRemoved = false;
    });
  }

  void _clearPhoto() => setState(() {
    _photoBytes = null;
    _photoName = null;
    _existingPhotoUrl = null;
    _photoRemoved = true;
  });

  @override
  void dispose() {
    for (final c in [
      _matriculeCtrl,
      _gradeCtrl,
      _nomCtrl,
      _prenomsCtrl,
      _telephoneCtrl,
      _ethnieCtrl,
      _lieuNaissanceCtrl,
      _enfantsCtrl,
      _pereCtrl,
      _mereCtrl,
      _emailCtrl,
      _urgenceNomCtrl,
      _urgenceLienCtrl,
      _urgenceContactCtrl,
      _tailleCtrl,
      _poidsCtrl,
      _qualificationCtrl,
      _permisCtrl,
      _codeGradeCtrl,
      _mecanoCtrl,
      _emploiTenuCtrl,
      _diplomeMilitaireCtrl,
      _domaineCtrl,
      _diplomeCivilCtrl,
      _matriculeSoldeCtrl,
      _regieDorhCtrl,
      _regieSoldeCtrl,
      _observationsCtrl,
      _uniteCtrl,
      _positionCtrl,
      _serviceFicheCtrl,
      _serviceCtrl,
      _referenceCtrl,
      _observationAffectationCtrl,
      _nouveauDiplomeCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Le champ de saisie d'un nouveau diplôme. Il appartient au formulaire et
  /// non à la boîte : créé puis libéré au tour de celle-ci, il mourait sous
  /// les yeux de son `TextField`. Car `showDialog` rend la main au `pop`,
  /// alors que la boîte est encore en train de s'effacer et que son champ se
  /// reconstruit — d'où « A TextEditingController was used after being
  /// disposed », l'exception qui interrompait la reconstruction et emportait
  /// avec elle le diplôme qu'on venait de saisir.
  final _nouveauDiplomeCtrl = TextEditingController();

  Future<void> _openDiplomesPicker() async {
    _nouveauDiplomeCtrl.clear();
    final catalogue =
        ref.read(diplomesProvider).value?.map((d) => d.nom) ?? const [];
    final tempAvailable = {...catalogue, ..._diplomesDisponibles}.toList()
      ..sort();
    final tempSelected = Set<String>.from(_selectedDiplomes);
    final newDiplomeCtrl = _nouveauDiplomeCtrl;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Diplôme(s)'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final d in tempAvailable)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(d),
                            value: tempSelected.contains(d),
                            onChanged: (checked) => setDialogState(() {
                              if (checked == true) {
                                tempSelected.add(d);
                              } else {
                                tempSelected.remove(d);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: newDiplomeCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Nouveau diplôme...',
                          isDense: true,
                        ),
                        onSubmitted: (_) => setDialogState(() {
                          final value = newDiplomeCtrl.text.trim();
                          if (value.isEmpty ||
                              tempAvailable.any(
                                (d) => d.toLowerCase() == value.toLowerCase(),
                              )) {
                            return;
                          }
                          tempAvailable.add(value);
                          tempSelected.add(value);
                          newDiplomeCtrl.clear();
                        }),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      tooltip: 'Ajouter ce diplôme à la liste',
                      onPressed: () => setDialogState(() {
                        final value = newDiplomeCtrl.text.trim();
                        if (value.isEmpty ||
                            tempAvailable.any(
                              (d) => d.toLowerCase() == value.toLowerCase(),
                            )) {
                          return;
                        }
                        tempAvailable.add(value);
                        tempSelected.add(value);
                        newDiplomeCtrl.clear();
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                setState(() {
                  _diplomesDisponibles = tempAvailable;
                  _selectedDiplomes
                    ..clear()
                    ..addAll(tempSelected);
                });
                Navigator.of(context).pop();
              },
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
  }

  void _goNext() {
    if (!validerFormulaire(context, _formKey)) return;
    if (_currentStep < _steps.length - 1) {
      setState(() => _currentStep++);
    } else {
      _submit();
    }
  }

  void _goBack() => setState(() => _currentStep--);

  String? _emptyToNull(String value) =>
      value.trim().isEmpty ? null : value.trim();

  ApprenantDraft _buildDraft() {
    return ApprenantDraft(
      divisionId: widget.division.id,
      classeId: widget.classe?.id,
      type: _typeFiche,
      sectionId: _sectionId,
      matricule: _emptyToNull(_matriculeCtrl.text),
      nom: _nomCtrl.text.trim(),
      prenom: _prenomsCtrl.text.trim(),
      grade: _emptyToNull(_gradeCtrl.text),
      sexe: _sexe,
      statut: _statut,
      telephone: _emptyToNull(_telephoneCtrl.text),
      ethnie: _emptyToNull(_ethnieCtrl.text),
      dateNaissance: _dateNaissance,
      lieuNaissance: _emptyToNull(_lieuNaissanceCtrl.text),
      situationMatrimoniale: _situationMatrimoniale,
      nombreEnfants: int.tryParse(_enfantsCtrl.text.trim()),
      nomPere: _emptyToNull(_pereCtrl.text),
      nomMere: _emptyToNull(_mereCtrl.text),
      email: _emptyToNull(_emailCtrl.text),
      urgenceNom: _emptyToNull(_urgenceNomCtrl.text),
      urgenceLien: _emptyToNull(_urgenceLienCtrl.text),
      urgenceContact: _emptyToNull(_urgenceContactCtrl.text),
      tailleCm: num.tryParse(_tailleCtrl.text.trim().replaceAll(',', '.')),
      poidsKg: num.tryParse(_poidsCtrl.text.trim().replaceAll(',', '.')),
      groupeSanguin: _groupeSanguin,
      qualification: _emptyToNull(_qualificationCtrl.text),
      permisConduire: _emptyToNull(_permisCtrl.text),
      // L'état nominatif part TOUJOURS, même d'une fiche qui n'a pas
      // l'étape : ce sont alors les valeurs lues à l'ouverture, réécrites à
      // l'identique. Les omettre reviendrait à les effacer, puisque la
      // modification tient désormais ces colonnes.
      categorie: _categorie,
      codeGrade: int.tryParse(_codeGradeCtrl.text.trim()),
      numeroMecano: _emptyToNull(_mecanoCtrl.text),
      dateDebutService: _dateDebutService,
      dateNomination: _dateNomination,
      dateRetraite: _dateRetraite,
      emploiTenu: _emptyToNull(_emploiTenuCtrl.text),
      diplomeMilitaire: _emptyToNull(_diplomeMilitaireCtrl.text),
      diplomeMilitaireObtenuLe: _diplomeMilitaireObtenuLe,
      domaine: _emptyToNull(_domaineCtrl.text),
      diplomeCivil: _emptyToNull(_diplomeCivilCtrl.text),
      matriculeSolde: _emptyToNull(_matriculeSoldeCtrl.text),
      regieDorh: _emptyToNull(_regieDorhCtrl.text),
      regieSolde: _emptyToNull(_regieSoldeCtrl.text),
      observations: _emptyToNull(_observationsCtrl.text),
      // Le titre ne se donne qu'à l'ouverture de la fiche. En modification,
      // on reporte ce qui est déjà en base : le brouillon dit alors la vérité
      // sur la fiche, et le récapitulatif avec lui.
      //
      // `nouvel_affecte` ne part d'ailleurs plus en base lors d'une
      // modification — ApprenantDraft.toUpdateJson n'écrit que les colonnes
      // du formulaire. Ce report reste la seconde barrière : l'une protège
      // la colonne, l'autre la valeur qu'on affiche.
      nouvelAffecte: _isEditing
          ? (widget.existing?.nouvelAffecte ?? false)
          : widget.nouvelAffecte,
      // Un nouvel affecté reçoit son service, sa position et son unité du
      // mouvement d'affectation inscrit dans la foulée ; toute autre fiche
      // les tient de la saisie (préremplie en modification).
      serviceAffectation: _ouvreUnNouvelAffecte
          ? _emptyToNull(_serviceCtrl.text)?.toUpperCase()
          : _emptyToNull(_serviceFicheCtrl.text)?.toUpperCase(),
      positionStatutaire: _ouvreUnNouvelAffecte
          ? null
          : _emptyToNull(_positionCtrl.text)?.toUpperCase(),
      unite: _ouvreUnNouvelAffecte
          ? null
          : _emptyToNull(_uniteCtrl.text)?.toUpperCase(),
      dateArriveeUnite: _ouvreUnNouvelAffecte
          ? _dateAffectation
          : _dateArriveeUnite,
      diplomes: _selectedDiplomes.toList(),
      diplomesPersonnel:
          _tientUnEtatNominatif && (!_isEditing || _diplomesPersonnelLus)
          ? [
              for (final d in _diplomesPersonnel)
                DiplomePersonnel(
                  nature: d.nature,
                  intitule: d.intitule,
                  obtenuLe: d.obtenuLe,
                ),
            ]
          : null,
      photoBytes: _photoBytes,
      photoFileName: _photoName,
      removePhoto: _photoRemoved,
    );
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _erreur = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final draft = _buildDraft();

    try {
      final repository = ref.read(apprenantsRepositoryProvider);
      if (_isEditing) {
        await repository.updateApprenant(widget.existing!.id, draft);
      } else {
        final nouvelId = await repository.createApprenant(draft);
        if (widget.nouvelAffecte) {
          // La fiche existe, l'affectation s'inscrit au journal. Le
          // déclencheur serveur en tire le reste — statut, position, unité
          // ENSOA, service —, ce que la fiche seule ne saurait poser.
          //
          // Les deux écritures ne sont pas une transaction : si celle-ci
          // échoue, la fiche demeure, sans mouvement. C'est le moindre mal —
          // le militaire est enregistré, et le mouvement se réinscrit depuis
          // sa fiche. L'inverse, effacer la fiche, perdrait la saisie.
          await ref
              .read(mouvementsRepositoryProvider)
              .inscrire(
                MouvementDraft(
                  apprenantId: nouvelId,
                  nature: NatureMouvement.affectation,
                  dateEffet: _dateAffectation ?? DateTime.now(),
                  serviceApres: _emptyToNull(_serviceCtrl.text)?.toUpperCase(),
                  reference: _emptyToNull(_referenceCtrl.text),
                  observation: _emptyToNull(_observationAffectationCtrl.text),
                ),
              );
        }
      }
      ref.invalidate(apprenantsListProvider);
      if (_isEditing) {
        ref.invalidate(apprenantByIdProvider(widget.existing!.id));
        ref.invalidate(diplomesPersonnelProvider(widget.existing!.id));
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Modifications enregistrées.'
                : widget.nouvelAffecte
                ? 'Nouvel affecté enregistré. Son affectation est inscrite '
                      'à son journal.'
                : 'Fiche enregistrée avec succès.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _erreur = 'L\'enregistrement a été refusé : ${messageErreur(e)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 660,
      height: 700,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _isEditing
                        ? 'Modifier un $_motFiche'
                        : 'Enregistrer un $_motFiche',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: _ContextBanner(
              division: widget.division,
              classe: widget.classe,
              promotion: widget.promotion,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (_currentStep + 1) / _steps.length,
                minHeight: 6,
                backgroundColor: AppColors.border,
                valueColor: const AlwaysStoppedAnimation(AppColors.blueDeep),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    for (var i = 0; i < _steps.length; i++)
                      _buildAccordionSection(i),
                  ],
                ),
              ),
            ),
          ),
          // Le motif d'un refus reste dans la boîte. En bandeau, il passait
          // derrière le clavier de la tablette : l'enregistrement échouait
          // sans qu'on sache jamais pourquoi.
          if (_erreur != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text(
                _erreur!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                TextButton(
                  onPressed: _submitting
                      ? null
                      : (_currentStep == 0
                            ? () => Navigator.of(context).pop()
                            : _goBack),
                  child: Text(_currentStep == 0 ? 'Annuler' : 'Précédent'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _submitting ? null : _goNext,
                  child: _submitting
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _currentStep < _steps.length - 1
                              ? 'Suivant'
                              : (_isEditing
                                    ? 'Enregistrer les modifications'
                                    : 'Enregistrer'),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccordionSection(int index) {
    final isCurrent = index == _currentStep;
    final isDone = index < _currentStep;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(
          color: isCurrent
              ? AppColors.blueDeep.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadii.control),
            onTap: isDone ? () => setState(() => _currentStep = index) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCurrent || isDone
                          ? AppColors.blueDeep
                          : AppColors.blueMist,
                      border: isCurrent || isDone
                          ? null
                          : Border.all(color: AppColors.border),
                    ),
                    child: isDone
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : Text(
                            '${index + 1}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: isCurrent
                                  ? Colors.white
                                  : AppColors.inkMuted,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _steps[index].label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isCurrent || isDone
                          ? AppColors.navy
                          : AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isCurrent)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _buildStepContent(index),
            ),
        ],
      ),
    );
  }

  List<Section> get _sectionsDisponibles {
    final promotionId = _promotionId;
    if (promotionId == null) return const [];
    return ref.watch(sectionsParPromotionProvider(promotionId));
  }

  Widget _buildStepContent(int step) {
    switch (_steps[step].id) {
      case _Etape.identite:
        return Column(
          key: const ValueKey('step-identite'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _FieldRow([
              TextFormField(
                controller: _matriculeCtrl,
                decoration: const InputDecoration(labelText: 'Matricule'),
                // L'élève peut n'avoir pas encore de matricule : il le
                // reçoit à l'incorporation. Le stagiaire et le militaire de
                // l'école en ont un depuis longtemps, et c'est par lui
                // qu'on les retrouve.
                validator: widget.classe?.type != ClasseType.phase
                    ? (v) => (v == null || v.trim().isEmpty)
                          ? 'Champ requis'
                          : null
                    : null,
              ),
              TextFormField(
                controller: _gradeCtrl,
                decoration: const InputDecoration(labelText: 'Grade'),
              ),
            ]),
            // La section ne paraît que là où elle existe : une promotion
            // qui n'a pas encore été répartie, un stage ou le personnel
            // n'ont rien à y choisir. Elle se crée depuis l'écran des
            // promotions, pas ici — ce formulaire affecte, il n'organise
            // pas.
            if (_sectionsDisponibles.isNotEmpty)
              _FieldRow([
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _sectionId,
                  decoration: const InputDecoration(labelText: 'Section'),
                  items: [
                    const DropdownMenuItem<String?>(child: Text('Non affecté')),
                    for (final section in _sectionsDisponibles)
                      DropdownMenuItem<String?>(
                        value: section.id,
                        child: Text(section.nom),
                      ),
                  ],
                  onChanged: (value) => setState(() => _sectionId = value),
                ),
              ]),
            // Le statut ne se choisit pas à l'inscription — on n'inscrit
            // pas quelqu'un déjà radié — mais il doit pouvoir être repris
            // ensuite : c'est ici qu'on radie, suspend ou diplôme.
            if (_isEditing)
              _FieldRow([
                DropdownButtonFormField<ApprenantStatut>(
                  isExpanded: true,
                  initialValue: _statut,
                  decoration: const InputDecoration(labelText: 'Statut'),
                  items: [
                    // « Reversé » vient d'un mouvement, qui dit où et
                    // quand : il ne se pose pas d'ici.
                    for (final s in ApprenantStatut.values)
                      if (s != ApprenantStatut.reverse ||
                          _statut == ApprenantStatut.reverse)
                        DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (value) =>
                      setState(() => _statut = value ?? _statut),
                ),
              ]),
            _FieldRow([
              // Le sexe décide du barème appliqué aux épreuves sportives :
              // sans lui, une performance reste sans note.
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _sexe,
                decoration: const InputDecoration(labelText: 'Sexe'),
                items: const [
                  DropdownMenuItem(value: 'M', child: Text('Masculin')),
                  DropdownMenuItem(value: 'F', child: Text('Féminin')),
                ],
                onChanged: (value) => setState(() => _sexe = value),
              ),
              TextFormField(
                controller: _nomCtrl,
                decoration: const InputDecoration(labelText: 'Nom'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Champ requis' : null,
              ),
              TextFormField(
                controller: _prenomsCtrl,
                decoration: const InputDecoration(labelText: 'Prénoms'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Champ requis' : null,
              ),
            ]),
            _FieldRow([
              TextFormField(
                controller: _telephoneCtrl,
                decoration: const InputDecoration(labelText: 'Téléphone'),
                keyboardType: TextInputType.phone,
              ),
            ]),
            _FieldRow([
              _DatePickerField(
                label: 'Né(e) le',
                value: _dateNaissance,
                onChanged: (date) => setState(() => _dateNaissance = date),
              ),
              TextFormField(
                controller: _lieuNaissanceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Lieu de naissance',
                ),
              ),
            ]),
            TextFormField(
              controller: _emailCtrl,
              decoration: const InputDecoration(labelText: 'E-mail'),
              keyboardType: TextInputType.emailAddress,
            ),
            if (widget.nouvelAffecte) ...[
              const SizedBox(height: 20),
              const _SubSectionLabel('Affectation à l\'école'),
              // Ce bloc n'existe que pour une arrivée. Ce qu'on y saisit ne
              // va pas sur la fiche mais au journal des mouvements : c'est
              // lui qui garde d'où vient l'homme et par quel texte.
              _FieldRow([
                _DatePickerField(
                  label: 'Affecté le *',
                  value: _dateAffectation,
                  // Une affectation peut être signée pour plus tard : la
                  // date d'effet va jusqu'à un an devant, comme dans la
                  // boîte des mouvements.
                  lastDate: DateTime.now().add(const Duration(days: 366)),
                  onChanged: (date) => setState(() => _dateAffectation = date),
                ),
                TextFormField(
                  controller: _serviceCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Service d\'affectation',
                  ),
                ),
              ]),
              _FieldRow([
                TextFormField(
                  controller: _referenceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Référence (décision, note de service)',
                  ),
                ),
              ]),
              TextFormField(
                controller: _observationAffectationCtrl,
                decoration: const InputDecoration(labelText: 'Observation'),
                maxLines: 2,
              ),
              const SizedBox(height: 8),
              const Text(
                'Il portera le titre de nouvel affecté jusqu\'à ce que '
                'l\'administrateur ou le chef du bureau RH le marque comme '
                'personnel de l\'école.',
                style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            _PhotoPicker(
              bytes: _photoBytes,
              fileName: _photoName,
              networkUrl: _existingPhotoUrl,
              onPick: _pickPhoto,
              onCapture: _peutPhotographier ? _prendrePhoto : null,
              onClear: _clearPhoto,
            ),
          ],
        );
      case _Etape.carriere:
        return _buildCarriereContent();
      case _Etape.filiation:
        return Column(
          key: const ValueKey('step-filiation'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _FieldRow([
              // L'ethnie relève de la filiation, pas de l'identité
              // administrative : elle se lit à côté des parents.
              TextFormField(
                controller: _ethnieCtrl,
                decoration: const InputDecoration(labelText: 'Ethnie'),
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _situationMatrimoniale,
                decoration: const InputDecoration(
                  labelText: 'Situation matrimoniale',
                ),
                items: [
                  for (final s in _situationMatrimonialeOptions)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (value) =>
                    setState(() => _situationMatrimoniale = value),
              ),
              TextFormField(
                controller: _enfantsCtrl,
                decoration: const InputDecoration(labelText: 'Enfant(s)'),
                keyboardType: TextInputType.number,
              ),
            ]),
            _FieldRow([
              TextFormField(
                controller: _pereCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom et prénoms du père',
                ),
              ),
              TextFormField(
                controller: _mereCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom et prénoms de la mère',
                ),
              ),
            ]),
          ],
        );
      case _Etape.urgence:
        return Column(
          key: const ValueKey('step-urgence-sante'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SubSectionLabel('Contact d\'urgence'),
            _FieldRow([
              TextFormField(
                controller: _urgenceNomCtrl,
                decoration: const InputDecoration(labelText: 'Nom et prénoms'),
              ),
              TextFormField(
                controller: _urgenceLienCtrl,
                decoration: const InputDecoration(labelText: 'Lien de parenté'),
              ),
            ]),
            TextFormField(
              controller: _urgenceContactCtrl,
              decoration: const InputDecoration(labelText: 'Contact(s)'),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 16),
            const _SubSectionLabel('Données médicales'),
            _FieldRow([
              TextFormField(
                controller: _tailleCtrl,
                decoration: const InputDecoration(labelText: 'Taille (cm)'),
                keyboardType: TextInputType.number,
              ),
              TextFormField(
                controller: _poidsCtrl,
                decoration: const InputDecoration(labelText: 'Poids (kg)'),
                keyboardType: TextInputType.number,
              ),
            ]),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _groupeSanguin,
              decoration: const InputDecoration(labelText: 'Groupe sanguin'),
              items: [
                for (final g in _groupeSanguinOptions)
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (value) => setState(() => _groupeSanguin = value),
            ),
          ],
        );
      case _Etape.formation:
        return Column(
          key: const ValueKey('step-formation'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_tientUnEtatNominatif) ...[
              const _SubSectionLabel('Formation militaire'),
              ..._lignesDeDiplomes(NatureDiplome.militaire),
              _FieldRow([
                TextFormField(
                  controller: _domaineCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Domaine de spécialité',
                  ),
                ),
              ]),
              const SizedBox(height: 20),
              const _SubSectionLabel('Formation civile'),
              ..._lignesDeDiplomes(NatureDiplome.civil),
              const SizedBox(height: 8),
            ] else ...[
              // L'élève et le stagiaire gardent les pastilles du catalogue ;
              // le personnel tient ses diplômes dans les listes ci-dessus.
              const _SubSectionLabel('Diplôme(s)'),
              if (_selectedDiplomes.isEmpty)
                const Text(
                  'Aucun diplôme sélectionné.',
                  style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final d in _selectedDiplomes)
                      InputChip(
                        label: Text(d),
                        onDeleted: () =>
                            setState(() => _selectedDiplomes.remove(d)),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openDiplomesPicker,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Ajouter un diplôme'),
              ),
              const SizedBox(height: 16),
            ],
            _FieldRow([
              TextFormField(
                controller: _qualificationCtrl,
                decoration: const InputDecoration(labelText: 'Qualification'),
              ),
              TextFormField(
                controller: _permisCtrl,
                decoration: const InputDecoration(
                  labelText: 'Permis de conduire',
                ),
              ),
            ]),
          ],
        );
      case _Etape.recap:
        return _buildRecapContent();
    }
  }

  /// Ouvre-t-on la fiche d'un nouvel affecté ? Son affectation se saisit
  /// alors en tête de boîte, et le mouvement la porte sur la fiche.
  bool get _ouvreUnNouvelAffecte => !_isEditing && widget.nouvelAffecte;

  _DiplomeSaisi _saisir(DiplomePersonnel d) => _DiplomeSaisi(
    cle: _prochaineCleDiplome++,
    nature: d.nature,
    intitule: d.intitule,
    obtenuLe: d.obtenuLe,
  );

  /// Les lignes d'une nature de diplômes, et le bouton qui en ajoute une.
  List<Widget> _lignesDeDiplomes(NatureDiplome nature) {
    final lignes = _diplomesPersonnel.where((d) => d.nature == nature).toList();
    final libelle = nature == NatureDiplome.militaire
        ? 'Diplôme militaire'
        : 'Diplôme civil';
    return [
      if (_isEditing && !_diplomesPersonnelLus)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'Lecture des diplômes…',
            style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
          ),
        )
      else if (lignes.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'Aucun diplôme renseigné.',
            style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
          ),
        ),
      for (final d in lignes)
        Row(
          key: ValueKey('diplome-${d.cle}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextFormField(
                  initialValue: d.intitule,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(labelText: libelle),
                  onChanged: (v) => d.intitule = v,
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _DatePickerField(
                  label: 'Obtenu le',
                  value: d.obtenuLe,
                  onChanged: (date) => setState(() => d.obtenuLe = date),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Retirer ce diplôme',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _diplomesPersonnel.remove(d)),
            ),
          ],
        ),
      if (!_isEditing || _diplomesPersonnelLus)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => setState(
              () => _diplomesPersonnel.add(
                _DiplomeSaisi(cle: _prochaineCleDiplome++, nature: nature),
              ),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: Text(
              nature == NatureDiplome.militaire
                  ? 'Ajouter un diplôme militaire'
                  : 'Ajouter un diplôme civil',
            ),
          ),
        ),
      const SizedBox(height: 12),
    ];
  }

  /// L'état nominatif, tel que la DORH le tient — toutes ses colonnes.
  Widget _buildCarriereContent() {
    return Column(
      key: const ValueKey('step-carriere'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldRow([
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: _categorie,
            decoration: const InputDecoration(labelText: 'Catégorie'),
            items: [
              const DropdownMenuItem<String?>(child: Text('Non renseignée')),
              for (final c in _categoriesProposees)
                DropdownMenuItem<String?>(
                  value: c,
                  child: Text(libelleCategorie(c) ?? c),
                ),
            ],
            onChanged: (value) => setState(() => _categorie = value),
          ),
          TextFormField(
            controller: _codeGradeCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Code grade DORH'),
            validator: (v) {
              final texte = (v ?? '').trim();
              if (texte.isEmpty || int.tryParse(texte) != null) return null;
              return 'Un nombre, ou rien';
            },
          ),
        ]),
        _FieldRow([
          TextFormField(
            controller: _mecanoCtrl,
            decoration: const InputDecoration(labelText: 'N° mécanographique'),
          ),
          TextFormField(
            controller: _emploiTenuCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Emploi tenu'),
          ),
        ]),
        _FieldRow([
          _DatePickerField(
            label: 'Début de service',
            value: _dateDebutService,
            onChanged: (date) => setState(() => _dateDebutService = date),
          ),
          _DatePickerField(
            label: 'Nomination au grade',
            value: _dateNomination,
            onChanged: (date) => setState(() => _dateNomination = date),
          ),
        ]),
        _FieldRow([
          _DatePickerField(
            label: 'Départ à la retraite',
            value: _dateRetraite,
            // Elle tombe des dizaines d'années devant : le calendrier doit
            // pouvoir l'atteindre, là où une date de naissance s'arrête à
            // aujourd'hui.
            lastDate: DateTime(2100),
            onChanged: (date) => setState(() => _dateRetraite = date),
          ),
        ]),
        if (!_ouvreUnNouvelAffecte) ...[
          const SizedBox(height: 20),
          const _SubSectionLabel('Affectation'),
          _FieldRow([
            TextFormField(
              controller: _uniteCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Unité d\'appartenance',
              ),
            ),
            TextFormField(
              controller: _positionCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Position statutaire',
              ),
            ),
          ]),
          _FieldRow([
            TextFormField(
              controller: _serviceFicheCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Service d\'affectation',
              ),
            ),
            _DatePickerField(
              label: 'Arrivée dans l\'unité',
              value: _dateArriveeUnite,
              onChanged: (date) => setState(() => _dateArriveeUnite = date),
            ),
          ]),
          if (dureeEnUnite(_dateArriveeUnite) case final duree?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Durée en unité : $duree',
                style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
              ),
            ),
          const Text(
            'Un vrai changement d\'unité ou de service s\'inscrit plutôt par un '
            'mouvement, depuis la fiche : il garde la date et le texte qui '
            'l\'ordonne. Ces champs corrigent une donnée mal reçue.',
            style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 20),
        const _SubSectionLabel('Solde et régie'),
        _FieldRow([
          TextFormField(
            controller: _matriculeSoldeCtrl,
            decoration: const InputDecoration(labelText: 'Matricule solde'),
          ),
          TextFormField(
            controller: _regieDorhCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Régie DORH'),
          ),
          TextFormField(
            controller: _regieSoldeCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Régie solde'),
          ),
        ]),
        const SizedBox(height: 20),
        const _SubSectionLabel('Observations'),
        TextFormField(
          controller: _observationsCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Observations (colonne OBS de l\'état nominatif)',
          ),
        ),
      ],
    );
  }

  /// Les diplômes d'une nature comme le récapitulatif les lit : « CM1
  /// (30/06/2015), BMS1 ».
  String _diplomesLus(NatureDiplome nature) {
    final lus = [
      for (final d in _diplomesPersonnel)
        if (d.nature == nature && d.intitule.trim().isNotEmpty)
          d.obtenuLe == null
              ? d.intitule.trim().toUpperCase()
              : '${d.intitule.trim().toUpperCase()} (${_jourLu(d.obtenuLe)})',
    ];
    return lus.isEmpty ? '—' : lus.join(', ');
  }

  /// Une date comme le récapitulatif la lit, ou un tiret.
  static String _jourLu(DateTime? jour) =>
      jour == null ? '—' : DateFormat('dd/MM/yyyy').format(jour);

  Widget _buildRecapContent() {
    final draft = _buildDraft();
    return Column(
      key: const ValueKey('step-recap'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Vérifiez les informations avant d\'enregistrer.',
          style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        _RecapPhotoRow(
          bytes: _photoBytes,
          networkUrl: _existingPhotoUrl,
          removed: _photoRemoved,
        ),
        const SizedBox(height: 8),
        if (widget.nouvelAffecte)
          _RecapSection(
            title: 'Affectation à l\'école',
            rows: {
              'Affecté le': _dateAffectation == null
                  ? '—'
                  : DateFormat('dd/MM/yyyy').format(_dateAffectation!),
              'Service': draft.serviceAffectation ?? '—',
              'Référence': _emptyToNull(_referenceCtrl.text) ?? '—',
              'Observation':
                  _emptyToNull(_observationAffectationCtrl.text) ?? '—',
              'Titre': 'Nouvel affecté',
            },
          ),
        _RecapSection(
          title: 'Identité',
          rows: {
            'Matricule': draft.matricule ?? '—',
            'Grade': draft.grade ?? '—',
            'Nom': draft.nom,
            'Prénoms': draft.prenom,
            'Téléphone': telephoneLisible(draft.telephone),
            'Né(e) le': draft.dateNaissance == null
                ? '—'
                : DateFormat('dd/MM/yyyy').format(draft.dateNaissance!),
            'Lieu de naissance': draft.lieuNaissance ?? '—',
            'E-mail': draft.email ?? '—',
          },
        ),
        if (_tientUnEtatNominatif) ...[
          _RecapSection(
            title: 'Carrière militaire',
            rows: {
              'Catégorie': libelleCategorie(draft.categorie) ?? '—',
              'Code grade DORH': draft.codeGrade?.toString() ?? '—',
              'N° mécanographique': draft.numeroMecano ?? '—',
              'Emploi tenu': draft.emploiTenu ?? '—',
              'Début de service': _jourLu(draft.dateDebutService),
              'Nomination au grade': _jourLu(draft.dateNomination),
              'Départ à la retraite': _jourLu(draft.dateRetraite),
            },
          ),
          if (!_ouvreUnNouvelAffecte)
            _RecapSection(
              title: 'Affectation',
              rows: {
                'Unité d\'appartenance': draft.unite ?? '—',
                'Position statutaire': draft.positionStatutaire ?? '—',
                'Service d\'affectation': draft.serviceAffectation ?? '—',
                'Arrivée dans l\'unité': _jourLu(draft.dateArriveeUnite),
                'Durée en unité': dureeEnUnite(draft.dateArriveeUnite) ?? '—',
              },
            ),
          _RecapSection(
            title: 'Solde et régie',
            rows: {
              'Matricule solde': draft.matriculeSolde ?? '—',
              'Régie DORH': draft.regieDorh ?? '—',
              'Régie solde': draft.regieSolde ?? '—',
              'Observations': draft.observations ?? '—',
            },
          ),
        ],
        _RecapSection(
          title: 'Filiation',
          rows: {
            'Ethnie': draft.ethnie ?? '—',
            'Situation matrimoniale': draft.situationMatrimoniale ?? '—',
            'Enfant(s)': draft.nombreEnfants?.toString() ?? '—',
            'Nom et prénoms du père': draft.nomPere ?? '—',
            'Nom et prénoms de la mère': draft.nomMere ?? '—',
          },
        ),
        _RecapSection(
          title: 'Urgence & santé',
          rows: {
            'Contact d\'urgence': draft.urgenceNom ?? '—',
            'Lien de parenté': draft.urgenceLien ?? '—',
            'Contact(s)': telephoneLisible(draft.urgenceContact),
            'Taille': draft.tailleCm != null ? '${draft.tailleCm} cm' : '—',
            'Poids': draft.poidsKg != null ? '${draft.poidsKg} kg' : '—',
            'Groupe sanguin': draft.groupeSanguin ?? '—',
          },
        ),
        _RecapSection(
          title: 'Formation',
          rows: {
            if (_tientUnEtatNominatif) ...{
              'Diplômes militaires': _diplomesLus(NatureDiplome.militaire),
              'Domaine de spécialité': draft.domaine ?? '—',
              'Diplômes civils': _diplomesLus(NatureDiplome.civil),
            } else
              'Diplôme(s)': draft.diplomes.isEmpty
                  ? '—'
                  : draft.diplomes.join(', '),
            'Qualification': draft.qualification ?? '—',
            'Permis de conduire': draft.permisConduire ?? '—',
          },
        ),
      ],
    );
  }
}

/// Rappelle la division et la classe/stage dans lesquels l'enregistrement se
/// fait — non modifiable, puisqu'on y est déjà avant d'ouvrir le formulaire.
/// Bloc de relecture d'une rubrique dans le récapitulatif — libellé/valeur,
/// les champs vides affichent "—" pour que l'utilisateur voie d'un coup
/// d'œil ce qui manque avant de valider.
class _RecapSection extends StatelessWidget {
  const _RecapSection({required this.title, required this.rows});

  final String title;
  final Map<String, String> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.blueMist,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          for (final entry in rows.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 190,
                    child: Text(
                      entry.key,
                      style: const TextStyle(
                        color: AppColors.inkMuted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      entry.value,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RecapPhotoRow extends StatelessWidget {
  const _RecapPhotoRow({
    required this.bytes,
    required this.networkUrl,
    required this.removed,
  });

  final Uint8List? bytes;
  final String? networkUrl;
  final bool removed;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = bytes != null || networkUrl != null;
    return Row(
      children: [
        if (bytes != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(
              bytes!,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
            ),
          )
        else if (networkUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              networkUrl!,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
            ),
          )
        else
          const Icon(Icons.person_outline, color: AppColors.inkMuted, size: 32),
        const SizedBox(width: 12),
        Text(
          hasPhoto
              ? 'Photo ajoutée'
              : (removed ? 'Photo retirée' : 'Aucune photo'),
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 13),
        ),
      ],
    );
  }
}

class _ContextBanner extends StatelessWidget {
  const _ContextBanner({
    required this.division,
    required this.classe,
    this.promotion,
  });

  final Division division;

  /// Nulle pour le personnel : il n'a ni phase ni stage.
  final Classe? classe;

  /// Renseignée pour un élève : c'est la promotion qui l'inscrit, la phase
  /// n'est que celle où il commence.
  final Promotion? promotion;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.blueMist,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.groups_outlined,
            size: 18,
            color: AppColors.blueDeep,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              // La promotion prime quand elle est connue : c'est elle qui
              // inscrit l'élève. Sans elle, on nomme le rattachement pour
              // ce qu'il est — une phase ou un stage —, jamais l'un pour
              // l'autre.
              promotion != null
                  ? 'Promotion : ${promotion!.intitule} · ${division.nom}'
                  : classe == null
                  ? 'Personnel · ${division.nom}'
                  : '${classe!.type == ClasseType.phase ? "Phase" : "Stage"} : '
                        '${classe!.nom} · ${division.nom}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.blueDeep,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubSectionLabel extends StatelessWidget {
  const _SubSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: AppColors.navy,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Place deux champs côte à côte, comme dans la fiche papier.
class _FieldRow extends StatelessWidget {
  const _FieldRow(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 20),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
  }
}

/// Un diplôme tel qu'il se saisit : modifiable sur place, et repéré par une
/// clé stable pour que retirer une ligne ne déplace pas la saisie des autres.
class _DiplomeSaisi {
  _DiplomeSaisi({
    required this.cle,
    required this.nature,
    this.intitule = '',
    this.obtenuLe,
  });

  final int cle;
  final NatureDiplome nature;
  String intitule;
  DateTime? obtenuLe;
}

class _DatePickerField extends StatelessWidget {
  const _DatePickerField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.lastDate,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  /// Le dernier jour choisissable. Par défaut aujourd'hui — une date de
  /// naissance ne se prend pas dans l'avenir ; une date d'affectation, si.
  final DateTime? lastDate;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime(2000),
          firstDate: DateTime(1950),
          lastDate: lastDate ?? DateTime.now(),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(
          value != null ? DateFormat('dd/MM/yyyy').format(value!) : '',
        ),
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.bytes,
    required this.fileName,
    required this.onPick,
    required this.onClear,
    this.onCapture,
    this.networkUrl,
  });

  final Uint8List? bytes;
  final String? fileName;
  final String? networkUrl;
  final VoidCallback onPick;
  final VoidCallback onClear;

  /// Prendre la photo sur place. Nul sur le poste de travail, qui n'a pas
  /// d'appareil : l'inscription s'y fait sur pièces, avec une photo déjà
  /// numérisée.
  final VoidCallback? onCapture;

  @override
  Widget build(BuildContext context) {
    if (bytes != null || networkUrl != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppRadii.control),
          color: AppColors.blueMist,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: bytes != null
                  ? Image.memory(
                      bytes!,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    )
                  : Image.network(
                      networkUrl!,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                fileName ?? 'Photo actuelle',
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onCapture != null)
              IconButton(
                icon: const Icon(Icons.photo_camera_outlined, size: 20),
                tooltip: 'Reprendre la photo avec la tablette',
                onPressed: onCapture,
              ),
            TextButton(onPressed: onPick, child: const Text('Changer')),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              tooltip: 'Retirer la photo',
              onPressed: onClear,
            ),
          ],
        ),
      );
    }

    // Sur tablette, l'élève est devant vous : le premier geste est de le
    // photographier, pas de chercher un fichier. Les deux voies restent
    // ouvertes, la prise de vue en tête.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadii.control),
        color: AppColors.blueMist,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.add_a_photo_outlined, color: AppColors.inkMuted),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (onCapture != null)
                FilledButton.tonalIcon(
                  onPressed: onCapture,
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Prendre la photo'),
                ),
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: Text(
                  onCapture == null
                      ? 'Ajouter une photo'
                      : 'Choisir un fichier',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
