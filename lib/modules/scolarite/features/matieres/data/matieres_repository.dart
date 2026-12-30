import 'package:sig_ensoa/core/supabase_client.dart';
import '../../../models/matiere.dart';

class MatieresRepository {
  Future<List<Matiere>> fetchCatalogue() async {
    final rows = await scolarite.from('matieres').select();
    final matieres = rows.map(Matiere.fromJson).toList();
    matieres.sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
    return matieres;
  }

  Future<void> createMatiere({
    required String code,
    required String nom,
    required CategorieMatiere categorie,
  }) {
    return scolarite.from('matieres').insert({
      'code': code,
      'nom': nom,
      'categorie': categorie.value,
    });
  }

  Future<void> updateMatiere({
    required String id,
    required String code,
    required String nom,
  }) {
    return scolarite
        .from('matieres')
        .update({'code': code, 'nom': nom})
        .eq('id', id);
  }

  Future<void> deleteMatiere(String id) {
    return scolarite.from('matieres').delete().eq('id', id);
  }

  /// Les matières des contrôles continus et des examens, avec le
  /// coefficient que chacun leur donne. La base ne rend que celles des
  /// contrôles que l'utilisateur peut lire.
  Future<List<ControleMatiere>> fetchControleMatieres() async {
    final rows = await scolarite.from('controle_matieres').select();
    return rows.map(ControleMatiere.fromJson).toList();
  }
}
