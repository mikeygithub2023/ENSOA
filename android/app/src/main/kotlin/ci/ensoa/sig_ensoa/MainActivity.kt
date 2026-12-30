package ci.ensoa.sig_ensoa

import android.content.Context
import android.media.AudioManager
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /**
     * L'application refuse d'être capturée — selon la déclinaison.
     *
     * FLAG_SECURE couvre d'un seul geste la capture d'écran, l'enregistrement
     * vidéo, le partage d'écran et la vignette de la liste des applications
     * récentes — celle-ci montrait encore le dernier écran consulté à qui
     * prenait la tablette en main.
     *
     * CE N'EST PAS POSÉ ICI EN DUR, et le détail compte : le drapeau suit la
     * valeur de `R.bool.ecran_protege`, déclarée en ressource dans
     * `android/app/src/eleve/res/values/declinaison.xml`.
     *
     * Elle y vaut `true`, et c'est la raison d'être de cette application. Un
     * élève qui compose un QCM photographiait son écran pour demander les
     * réponses à une intelligence artificielle ; la capture lui est
     * maintenant fermée.
     *
     * Une seconde déclinaison a existé — **cadre**, l'ERP entier, où le
     * booléen valait `false` pour qu'un cadre puisse photographier une
     * anomalie et la signaler. Elle a été retirée le 10/12/2026 : l'école
     * passe par la PWA. La lecture conditionnelle reste, parce qu'elle dit la
     * règle : la protection appartient à la déclinaison, pas au code.
     *
     * CE QUE LE DRAPEAU NE FAIT PAS, et il faut le savoir avant de s'y fier :
     *
     *  - Il n'empêche pas qu'on photographie l'écran avec un AUTRE appareil.
     *    Aucun réglage logiciel ne le peut ; c'est une mesure de discipline,
     *    pas de technique.
     *  - **Il ne vaut que pour un APK Flutter natif.** La PWA ouverte dans
     *    Chrome ne peut pas le porter : le contenu y est dessiné par le
     *    navigateur, dans sa propre fenêtre, que ce drapeau n'atteint pas.
     *    C'est pour cela, et pour cela seulement, que l'Espace Élève reste
     *    un APK quand tout le reste de l'école est passé à la PWA.
     *
     * ⚠ LES CADRES ONT DE NOUVEAU UN INSTALLABLE depuis le 11/12/2026, et
     * ce n'est pas un retour en arrière : `android-twa/` est une coquille qui
     * CHARGE la PWA. Ce fichier-ci ne la concerne en rien — elle ne contient
     * pas de code Flutter, donc pas de `MainActivity`, donc aucun moyen de
     * porter ce drapeau. Ne comptez jamais sur elle pour fermer une capture.
     */
    override fun onCreate(savedInstanceState: Bundle?) {
        if (resources.getBoolean(R.bool.ecran_protege)) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE,
            )
        }
        super.onCreate(savedInstanceState)
    }

    /**
     * Le canal de la composition d'un devoir (règle du 30/12/2026 : sortir
     * de l'application remet la copie, un appel ne la ferme pas).
     *
     *  - `ecranAllume(bool)` : l'écran reste allumé pendant la composition.
     *    CE N'EST PAS DU CONFORT : Android met l'application en arrière-plan
     *    quand l'écran s'éteint, le même signal qu'une sortie. Sans ce
     *    drapeau, l'élève qui réfléchit plus longtemps que la mise en veille
     *    verrait sa copie partir. Android le retire seul si l'activité meurt.
     *
     *  - `enAppel()` : un appel sonne ou est en cours. Lu sur le mode audio
     *    du système, qui ne demande AUCUNE permission : sonnerie, appel
     *    téléphonique, ou appel par une application (WhatsApp…).
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ci.ensoa/composition",
        ).setMethodCallHandler { appel, reponse ->
            when (appel.method) {
                "ecranAllume" -> {
                    val allume = appel.arguments as? Boolean ?: false
                    runOnUiThread {
                        if (allume) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    reponse.success(null)
                }
                "enAppel" -> {
                    val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    val mode = audio.mode
                    reponse.success(
                        mode == AudioManager.MODE_RINGTONE ||
                            mode == AudioManager.MODE_IN_CALL ||
                            mode == AudioManager.MODE_IN_COMMUNICATION,
                    )
                }
                else -> reponse.notImplemented()
            }
        }
    }
}
