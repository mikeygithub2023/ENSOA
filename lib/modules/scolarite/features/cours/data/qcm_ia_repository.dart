import 'dart:convert';
import 'dart:typed_data';

import 'package:sig_ensoa/core/supabase_client.dart';

/// Une proposition de réponse telle que le modèle l'a rendue — rien n'est
/// encore enregistré.
class PropositionProposee {
  const PropositionProposee({required this.texte, required this.correcte});

  final String texte;
  final bool correcte;

  factory PropositionProposee.fromJson(Map<String, dynamic> json) {
    return PropositionProposee(
      texte: json['texte'] as String? ?? '',
      correcte: json['correcte'] as bool? ?? false,
    );
  }
}

/// Une question proposée : un énoncé, des propositions, et c'est tout. Pas
/// d'identifiant, pas de devoir — elle n'existe que dans le formulaire tant
/// que l'instructeur ne l'a pas enregistrée.
class QuestionProposee {
  const QuestionProposee({required this.enonce, required this.propositions});

  final String enonce;
  final List<PropositionProposee> propositions;

  factory QuestionProposee.fromJson(Map<String, dynamic> json) {
    return QuestionProposee(
      enonce: json['enonce'] as String? ?? '',
      propositions: [
        for (final p in (json['propositions'] as List<dynamic>? ?? const []))
          PropositionProposee.fromJson(Map<String, dynamic>.from(p as Map)),
      ],
    );
  }
}

/// Ce que la fonction serveur rend : les questions, et de quoi dire ce
/// qu'elle a réellement lu du document.
class QcmPropose {
  const QcmPropose({
    required this.questions,
    required this.signes,
    required this.tronque,
  });

  final List<QuestionProposee> questions;

  /// Signes du document, avant toute coupe.
  final int signes;

  /// Vrai si le document dépassait ce que le serveur envoie au modèle : la
  /// fin n'a pas été lue, et l'instructeur doit le savoir avant de croire
  /// le QCM complet.
  final bool tronque;
}

/// Le poids maximum d'un document importé. La même limite qu'au serveur :
/// mieux vaut un refus immédiat qu'un envoi de dix mégaoctets qui échoue au
/// bout de la ligne.
const int maxOctetsDocument = 10 * 1024 * 1024;

/// Les formats que le serveur sait ouvrir.
const List<String> extensionsDocument = ['docx', 'pptx', 'pdf', 'txt', 'md'];

/// Propose un QCM à partir d'un document de cours.
///
/// Rien n'est écrit : la fonction serveur lit le document, interroge le
/// modèle, et rend des questions. C'est l'instructeur qui les corrige et les
/// enregistre — un modèle de langage ne doit jamais écrire seul dans le
/// cahier de notes d'une école.
class QcmIaRepository {
  Future<QcmPropose> proposer({
    required String nom,
    required Uint8List octets,
    required int nombre,
    String consigne = '',
  }) async {
    final reponse = await supabase.functions.invoke(
      'qcm-depuis-document',
      body: {
        'nom': nom,
        'contenu': base64Encode(octets),
        'nombre': nombre,
        if (consigne.trim().isNotEmpty) 'consigne': consigne.trim(),
      },
    );

    final data = reponse.data;
    // `invoke` ne lève pas toujours : un refus rédigé par la fonction peut
    // arriver ici avec son propre message, et c'est celui-là qu'il faut
    // montrer, pas « erreur du serveur ».
    if (data is Map && data['error'] != null) {
      throw Exception(data['error'].toString());
    }
    if (data is! Map) {
      throw Exception('Le serveur n\'a rien renvoyé d\'exploitable.');
    }

    return QcmPropose(
      questions: [
        for (final q in (data['questions'] as List<dynamic>? ?? const []))
          QuestionProposee.fromJson(Map<String, dynamic>.from(q as Map)),
      ],
      signes: (data['signes'] as num?)?.toInt() ?? 0,
      tronque: data['tronque'] == true,
    );
  }
}
