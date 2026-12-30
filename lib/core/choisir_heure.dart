import 'package:flutter/material.dart';

/// Le choix d'une heure, toujours sur 24 heures et en français (demande de
/// l'école, 30/12/2026) : « 18:24 », jamais « 6:24 PM ».
///
/// Toute l'application passe par ici plutôt que par `showTimePicker` : le
/// cadran suit sinon le réglage du poste, qui est souvent en anglais.
Future<TimeOfDay?> choisirHeure({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    helpText: 'Choisir l\'heure',
    cancelText: 'Annuler',
    confirmText: 'OK',
    hourLabelText: 'Heure',
    minuteLabelText: 'Minute',
    errorInvalidText: 'Heure invalide',
    builder: (context, enfant) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: enfant!,
    ),
  );
}
