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
        // Laissé pour mémoire : les deux déclinaisons le redéfinissent toutes
        // les deux, donc cette valeur ne s'applique jamais telle quelle.
        applicationId = "ci.ensoa.sig_ensoa"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // -----------------------------------------------------------------------
    // Deux applications, un seul code.
    //
    // Ce qui les rend distinctes pour Android, c'est `applicationId` et lui
    // seul : deux identifiants différents, donc deux applications qui
    // s'installent côte à côte sur le même téléphone, chacune avec son nom,
    // son icône et ses données. Changer l'identifiant d'une déclinaison déjà
    // posée sur le terrain revient à en faire une nouvelle application : les
    // données de l'ancienne restent, inaccessibles, et la mise à jour ne se
    // fait pas. `ci.ensoa.sig_ensoa` ne doit donc plus bouger.
    //
    // CONSÉQUENCE SUR LES COMMANDES, et c'est irréversible : dès qu'une
    // dimension existe, Gradle exige une déclinaison à chaque construction.
    // `flutter build apk` seul ne marche plus. Il faut désormais :
    //
    //     flutter build apk --release --flavor cadre -t lib/main.dart
    //     flutter build apk --release --flavor eleve -t lib/main_eleve.dart
    //
    // Les scripts de `outils/` s'en chargent. Toute note, tout raccourci ou
    // toute habitude qui lançait `flutter build apk` nu est devenu faux.
    // -----------------------------------------------------------------------
    // CE QUI DISTINGUE CHAQUE DÉCLINAISON, ET OÙ LE TROUVER. Seul
    // `applicationId` se déclare ici. Le nom affiché et la protection de
    // l'écran sont des RESSOURCES, dans :
    //
    //     android/app/src/cadre/res/values/declinaison.xml
    //     android/app/src/eleve/res/values/declinaison.xml
    //
    // et non des `resValue(...)` : AGP 9 désactive cette fonction par défaut,
    // et la construction échouerait sur « contains custom resource values,
    // but the feature is disabled ». Des fichiers de ressources ne dépendent
    // d'aucun drapeau. L'icône de l'élève suit le même chemin —
    // `src/eleve/res/`, fabriquée par `outils/icone_eleve.py`.
    flavorDimensions += "public"

    productFlavors {
        // L'application de l'encadrement : l'ERP entier, borné par le poste
        // de chacun. C'est celle qui est déjà installée à l'école.
        create("cadre") {
            dimension = "public"
            applicationId = "ci.ensoa.sig_ensoa"
        }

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
            // Les deux déclinaisons sont signées avec la même clé de
            // développement. C'est ce qui permet à l'application de cadre de
            // se mettre à jour par-dessus celle déjà installée à l'école,
            // sans désinstallation et sans perte de données.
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
