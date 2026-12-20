import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Le canal qui parle à `MainActivity` pendant une composition.
///
/// ⚠ POURQUOI MAINTENIR L'ÉCRAN ALLUMÉ EST UNE RÈGLE ET NON UN CONFORT.
/// Depuis le 11/12/2026, quitter l'application pendant un QCM ferme la copie.
/// Android met l'application en arrière-plan quand l'écran s'éteint : c'est
/// le MÊME signal que lorsque l'élève sort volontairement, et rien ne permet
/// de les distinguer côté Flutter. Sans ce drapeau, un élève qui réfléchit
/// plus longtemps que la mise en veille de son téléphone verrait sa copie
/// partir toute seule — la sanction frapperait d'abord celui qui prend le
/// temps de réfléchir.
///
/// Tout échec est avalé, et c'est délibéré : ce canal n'existe que sur
/// Android. Sur la PWA et sous les épreuves, il n'y a pas d'implantation, et
/// une composition ne doit pas s'interrompre pour une veille d'écran.
abstract final class EcranComposition {
  static const _canal = MethodChannel('ci.ensoa/composition');

  /// Maintient l'écran allumé, ou le relâche.
  ///
  /// À poser à l'ouverture du sujet et à retirer à la fermeture de l'écran :
  /// le laisser en permanence viderait la batterie de l'élève.
  static Future<void> garderAllume(bool allume) async {
    try {
      await _canal.invokeMethod<void>('ecranAllume', allume);
    } on MissingPluginException {
      // Pas Android : rien à faire.
    } catch (e) {
      // Une veille d'écran ne justifie pas d'interrompre une composition.
      debugPrint('Veille d\'écran : $e');
    }
  }
}
