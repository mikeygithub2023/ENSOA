package ci.ensoa.sig_ensoa

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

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
     * valeur de `R.bool.ecran_protege`, que chaque déclinaison fixe dans
     * `build.gradle.kts`.
     *
     *  - **eleve** : `true`. C'est la raison d'être de cette déclinaison. Un
     *    élève qui compose un QCM photographiait son écran pour demander les
     *    réponses à une intelligence artificielle ; la capture lui est
     *    maintenant fermée.
     *  - **cadre** : `false`. Un cadre doit pouvoir photographier une
     *    anomalie pour la signaler. La décision de l'école portait sur la
     *    version élève, et l'étendre aux cadres leur retirerait ce moyen sans
     *    qu'ils l'aient demandé. Un seul mot à changer dans
     *    `build.gradle.kts` si l'école en décide autrement.
     *
     * CE QUE LE DRAPEAU NE FAIT PAS, et il faut le savoir avant de s'y fier :
     *
     *  - Il n'empêche pas qu'on photographie l'écran avec un AUTRE appareil.
     *    Aucun réglage logiciel ne le peut ; c'est une mesure de discipline,
     *    pas de technique.
     *  - **Il ne vaut que pour un APK Flutter natif.** NI la PWA ouverte dans
     *    Chrome, NI la coquille TWA de `android-twa/`, qui ne fait qu'ouvrir
     *    le site dans Chrome : le contenu y est dessiné par le navigateur,
     *    dans sa propre fenêtre, que ce drapeau n'atteint pas. Poser
     *    FLAG_SECURE sur la LauncherActivity d'une TWA ne protège qu'un écran
     *    vide.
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
}
