import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Le canal, remplaçable dans les épreuves.
final ecranCompositionProvider = Provider<EcranComposition>(
  (ref) => const EcranComposition(),
);

/// Le canal qui parle à `MainActivity` pendant la composition d'un devoir.
///
/// Hors de l'APK (navigateur, tests), le canal n'existe pas : chaque appel
/// rend la valeur la plus prudente plutôt que de lever.
class EcranComposition {
  const EcranComposition();

  static const _canal = MethodChannel('ci.ensoa/composition');

  /// L'écran reste allumé tant que [allume] : sa mise en veille passerait
  /// pour une sortie de l'application, et fermerait la copie.
  Future<void> ecranAllume(bool allume) async {
    if (kIsWeb) return;
    try {
      await _canal.invokeMethod<void>('ecranAllume', allume);
    } on MissingPluginException {
      // Pas d'APK : rien à garder allumé.
    } on PlatformException {
      // Un écran qui s'éteint n'empêche pas de composer.
    }
  }

  /// Un appel sonne ou est en cours. Faux quand on ne peut pas le savoir :
  /// dans le doute, la sortie compte comme une sortie.
  Future<bool> enAppel() async {
    if (kIsWeb) return false;
    try {
      return await _canal.invokeMethod<bool>('enAppel') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
