plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    // Le namespace est celui du code Kotlin et de la classe `R`. Il ne change
    // pas d'une déclinaison à l'autre, et ce n'est pas lui qui identifie
    // l'application auprès d'Android : c'est `applicationId`, ci-dessous.
    namespace = "ci.ensoa.sig_ensoa"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // La déclinaison `eleve` le redéfinit, donc cette valeur ne s'applique
        // jamais telle quelle. Elle porte quand même le même identifiant, et
        // c'est voulu : y laisser `ci.ensoa.sig_ensoa` — l'identifiant de
        // l'ancienne application des cadres — tendrait un piège à qui
        // retirerait un jour la déclinaison. L'APK deviendrait silencieusement
        // celle des cadres et s'installerait par-dessus leur application.
        applicationId = "ci.ensoa.espace_eleve"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // -----------------------------------------------------------------------
    // UNE SEULE APPLICATION ANDROID : l'Espace Élève.
    //
    // Il y en avait deux. La déclinaison `cadre` — l'ERP entier, identifiant
    // `ci.ensoa.sig_ensoa` — a été retirée le 10/12/2026 : les tablettes de
    // l'école et les postes des cadres passent par la PWA, qui s'installe
    // depuis Chrome et se met à jour seule. Un APK pour eux n'avait plus de
    // destinataire.
    //
    // LES CADRES ONT DE NOUVEAU UN INSTALLABLE depuis le 11/12/2026, et il ne
    // passe pas par ce fichier : `android-twa/` est une coquille Android qui
    // CHARGE la PWA au lieu de l'embarquer, construite par
    // `outils/apk_cadres.ps1`. Elle porte `ci.ensoa.sig_ensoa`.
    //
    // ⚠ CONSÉQUENCE POUR QUI VOUDRAIT RECRÉER UNE DÉCLINAISON `cadre` ICI :
    // cet identifiant est DÉJÀ PRIS par la coquille. Deux APK qui le portent
    // s'écrasent l'un l'autre — installer l'un désinstalle l'autre —, et
    // comme ils ne sont pas signés différemment, Android ne s'y opposera
    // même pas. Il faut donc trancher : ou la coquille, ou une déclinaison
    // native, pas les deux sous le même nom.
    //
    // Si l'école tranche pour le natif, c'est un bloc `create("cadre")` avec
    // `applicationId = "ci.ensoa.sig_ensoa"`, plus un
    // `src/cadre/res/values/declinaison.xml` déclarant les MÊMES noms de
    // ressources que celui de l'élève — `app_label` et `ecran_protege` —,
    // sans quoi la construction échoue sur une ressource introuvable. Et il
    // faut retirer `android-twa/` dans le même geste.
    // ⚠ Cet identifiant est celui des applications posées sur le terrain : le
    // changer en ferait une nouvelle application, dont la mise à jour ne se
    // ferait pas et dont les anciennes données resteraient inaccessibles.
    //
    // POURQUOI GARDER UNE DIMENSION POUR UNE SEULE DÉCLINAISON. Parce que
    // `outils/apk_eleves.ps1` s'y adosse : il lit le bloc `create("eleve")`
    // pour vérifier l'identifiant avant de construire, et refuse si quelque
    // chose cloche. Ce filet vaut mieux qu'une ligne de configuration en
    // moins. Conséquence : Gradle exige toujours une déclinaison, donc
    //
    //     flutter build apk --release --flavor eleve -t lib/main_eleve.dart
    //
    // `flutter build apk` nu ne marche pas. Le script s'en charge.
    // -----------------------------------------------------------------------
    // CE QUI DISTINGUE LA DÉCLINAISON, ET OÙ LE TROUVER. Seul `applicationId`
    // se déclare ici. Le nom affiché et la protection de l'écran sont des
    // RESSOURCES, dans :
    //
    //     android/app/src/eleve/res/values/declinaison.xml
    //
    // et non des `resValue(...)` : AGP 9 désactive cette fonction par défaut,
    // et la construction échouerait sur « contains custom resource values,
    // but the feature is disabled ». Des fichiers de ressources ne dépendent
    // d'aucun drapeau. L'icône de l'élève suit le même chemin —
    // `src/eleve/res/`, fabriquée par `outils/icone_eleve.py`.
    flavorDimensions += "public"

    productFlavors {
        // L'application de l'élève : sa connexion, ses cours, ses devoirs, sa
        // situation. Rien d'autre n'est dans le binaire — pas caché : absent,
        // parce que `lib/main_eleve.dart` ne mène à aucun écran de cadre.
        create("eleve") {
            dimension = "public"
            applicationId = "ci.ensoa.espace_eleve"
        }
    }

    buildTypes {
        release {
            // Signée avec la clé de développement de ce poste,
            // `~/.android/debug.keystore`. C'est elle qui permet à une
            // nouvelle version de s'installer par-dessus celle déjà posée sur
            // un téléphone, sans désinstallation et sans perte de données.
            // **La perdre, c'est ne plus pouvoir mettre à jour les Espaces
            // Élève déjà installés : la sauvegarder.**
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
