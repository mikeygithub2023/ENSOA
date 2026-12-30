import 'package:flutter/material.dart';

import '../../models/controle.dart';
import '../../models/matiere.dart';
import '../../models/note.dart';
import '../../shared/widgets/common.dart';

/// Combien de notes une évaluation attend, et combien sont saisies.
///
/// Un module interarmes ou un stage attend une note par apprenant. Un
/// contrôle continu ou un examen en attend une par apprenant ET par
/// matière. Seules comptent les notes des apprenants de la phase : celle
/// d'un élève parti ne remplit plus rien.
({int saisies, int attendues}) avancementDesNotes({
  required Controle controle,
  required List<Note> notes,
  required Set<String> apprenants,
  required List<ControleMatiere> matieresDuControle,
}) {
  if (controle.type.surUnItem) {
    final notes0 = notes
        .where(
          (n) =>
              n.controleId == controle.id &&
              n.matiereId == controle.matiereId &&
              apprenants.contains(n.apprenantId),
        )
        .map((n) => n.apprenantId)
        .toSet();
    return (saisies: notes0.length, attendues: apprenants.length);
  }
  final matieres = {
    for (final m in matieresDuControle)
      if (m.controleId == controle.id) m.matiereId,
  };
  final saisies = notes
      .where(
        (n) =>
            n.controleId == controle.id &&
            matieres.contains(n.matiereId) &&
            apprenants.contains(n.apprenantId),
      )
      .map((n) => '${n.apprenantId}/${n.matiereId}')
      .toSet()
      .length;
  return (saisies: saisies, attendues: apprenants.length * matieres.length);
}

/// Combien d'apprenants ont une note à une séance sportive.
({int saisies, int attendues}) avancementDeLaSeance({
  required String seanceId,
  required List<Note> notes,
  required Set<String> apprenants,
}) {
  final notes0 = notes
      .where(
        (n) => n.sousModuleId == seanceId && apprenants.contains(n.apprenantId),
      )
      .map((n) => n.apprenantId)
      .toSet();
  return (saisies: notes0.length, attendues: apprenants.length);
}

/// « 12 / 40 notes » : vert quand tout est saisi, orangé sinon.
class AvancementChip extends StatelessWidget {
  const AvancementChip({super.key, required this.avancement});

  final ({int saisies, int attendues})? avancement;

  @override
  Widget build(BuildContext context) {
    final a = avancement;
    if (a == null) {
      return const SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final complet = a.attendues > 0 && a.saisies >= a.attendues;
    return Tooltip(
      message: 'Notes saisies sur notes attendues',
      child: StatusChip(
        label:
            '${a.saisies} / ${a.attendues} note${a.attendues > 1 ? 's' : ''}',
        level: complet ? AlertLevel.success : AlertLevel.warning,
      ),
    );
  }
}
