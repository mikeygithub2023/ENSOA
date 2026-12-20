/// Militaire ou civil : les deux colonnes de diplômes de l'état nominatif
/// de la DORH.
enum NatureDiplome {
  militaire('Militaire'),
  civil('Civil');

  const NatureDiplome(this.label);

  final String label;

  static NatureDiplome depuis(String? valeur) =>
      valeur == 'civil' ? NatureDiplome.civil : NatureDiplome.militaire;
}

/// Un diplôme d'un membre du personnel (`scolarite.diplomes_personnel`).
///
/// Un militaire en a souvent plusieurs : un CM1 puis un BMS, un BAC puis une
/// licence. L'état nominatif n'en tenait qu'un de chaque nature ; la fiche
/// les tient tous, chacun avec sa date d'obtention.
class DiplomePersonnel {
  const DiplomePersonnel({
    this.id,
    required this.nature,
    required this.intitule,
    this.obtenuLe,
  });

  /// Nul tant que le diplôme n'est pas enregistré.
  final String? id;
  final NatureDiplome nature;
  final String intitule;
  final DateTime? obtenuLe;

  factory DiplomePersonnel.fromJson(Map<String, dynamic> json) {
    final obtenu = json['obtenu_le'] as String?;
    return DiplomePersonnel(
      id: json['id'] as String?,
      nature: NatureDiplome.depuis(json['nature'] as String?),
      intitule: (json['intitule'] as String? ?? '').trim(),
      obtenuLe: obtenu == null ? null : DateTime.parse(obtenu),
    );
  }

  Map<String, dynamic> toInsertJson(String apprenantId) => {
    'apprenant_id': apprenantId,
    'nature': nature.name,
    'intitule': intitule.trim(),
    'obtenu_le': obtenuLe == null
        ? null
        : '${obtenuLe!.year.toString().padLeft(4, '0')}-'
              '${obtenuLe!.month.toString().padLeft(2, '0')}-'
              '${obtenuLe!.day.toString().padLeft(2, '0')}',
  };

  DiplomePersonnel copyWith({
    NatureDiplome? nature,
    String? intitule,
    DateTime? obtenuLe,
    bool effacerDate = false,
  }) => DiplomePersonnel(
    id: id,
    nature: nature ?? this.nature,
    intitule: intitule ?? this.intitule,
    obtenuLe: effacerDate ? null : (obtenuLe ?? this.obtenuLe),
  );
}

/// La liste telle qu'elle s'écrit : sans intitulé vide, sans doublon (même
/// nature, même intitulé à la casse et aux espaces près — la base refuserait
/// le second), dans l'ordre de la saisie.
List<DiplomePersonnel> diplomesAEnregistrer(List<DiplomePersonnel> saisis) {
  final vus = <String>{};
  final retenus = <DiplomePersonnel>[];
  for (final d in saisis) {
    final intitule = d.intitule.trim();
    if (intitule.isEmpty) continue;
    final cle = '${d.nature.name}|${intitule.toUpperCase()}';
    if (!vus.add(cle)) continue;
    retenus.add(d.copyWith(intitule: intitule));
  }
  return retenus;
}

/// Les diplômes d'une nature, du plus récent au plus ancien ; ceux sans date
/// en dernier.
List<DiplomePersonnel> diplomesDeNature(
  List<DiplomePersonnel> diplomes,
  NatureDiplome nature,
) {
  final liste = diplomes.where((d) => d.nature == nature).toList();
  liste.sort((a, b) {
    if (a.obtenuLe == null && b.obtenuLe == null) return 0;
    if (a.obtenuLe == null) return 1;
    if (b.obtenuLe == null) return -1;
    return b.obtenuLe!.compareTo(a.obtenuLe!);
  });
  return liste;
}
