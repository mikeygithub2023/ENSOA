/*
 * Copyright 2020 Google Inc.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
package ci.ensoa.sig_ensoa;

import android.content.SharedPreferences;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.widget.Button;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

import com.google.androidbrowserhelper.trusted.TwaLauncher;

import java.net.HttpURLConnection;
import java.net.URL;

/**
 * Le lanceur de SIG ENSOA.
 *
 * Tant que l'application n'a jamais été chargée sur l'appareil, Chrome ne peut
 * rien afficher d'elle sans réseau : il montrerait sa propre page d'erreur, au
 * nom du site. On vérifie donc d'abord que le serveur répond ; s'il ne répond
 * pas, c'est un écran aux couleurs de l'ENSOA qui le dit, avec « Réessayer ».
 *
 * Une fois l'application chargée une fois, son service worker la garde en
 * cache : elle s'ouvre même sans réseau, et l'on n'attend plus rien.
 */
public class LauncherActivity
        extends com.google.androidbrowserhelper.trusted.LauncherActivity {

    private static final String PREFERENCES = "sig_ensoa";
    private static final String DEJA_CHARGEE = "deja_chargee";
    private static final int DELAI_MS = 8000;

    /** Chrome. Voir {@link #createTwaLauncher()} pour la raison. */
    private static final String CHROME = "com.android.chrome";

    private static final int NAVY = Color.parseColor("#101F3C");
    private static final int GRIS = Color.parseColor("#6B7690");

    private final Handler principal = new Handler(Looper.getMainLooper());

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        // PAYSAGE, DANS LES DEUX SENS. `SENSOR_LANDSCAPE` et non `LANDSCAPE` :
        // le second fige UNE seule direction, et une tablette retournee de
        // 180 degres -- prise par l'autre bord, ce qui arrive sans cesse
        // quand on la pose sur une table et qu'on la fait glisser vers son
        // voisin -- garderait l'image a l'envers. Le premier accepte les
        // deux paysages et bascule de l'un a l'autre.
        //
        // C'est aussi ce que veut dire `"orientation": "landscape"` dans
        // `web/manifest.json` : la specification web entend par la LES deux
        // paysages (`landscape-primary` designerait un seul sens). Les deux
        // chemins -- PWA installee depuis Chrome, et cette coquille -- se
        // comportent donc enfin pareil.
        //
        // Poser une orientation fait planter l'application sur Android 8.0
        // et en dessous, a cause du fond transparent : on ne la pose qu'a
        // partir d'Oreo. Cela ne vise que l'ecran d'accueil ; Chrome
        // respecte de toute facon la consigne passee par la meta-donnee
        // SCREEN_ORIENTATION du manifeste.
        // Voir https://github.com/GoogleChromeLabs/bubblewrap/issues/496
        if (Build.VERSION.SDK_INT > Build.VERSION_CODES.O) {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
        } else {
            setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED);
        }
        if (!dejaChargee()) verifierServeur();
    }

    /**
     * CHROME D'ABORD, ET POUR UNE SEULE RAISON : L'ORIENTATION.
     *
     * La bibliothèque choisit par défaut le navigateur par défaut de
     * l'appareil, pourvu qu'il sache tenir une « Trusted Web Activity ».
     * Sur les tablettes Samsung de l'école, c'est **Samsung Internet**.
     *
     * Et Samsung Internet tient la coquille correctement — relevé sur une
     * Galaxy Tab Active Pro le 11/12/2026 : plein écran, aucune barre
     * d'adresse, les liens de ressources numériques reconnus. Il lui manque
     * une seule chose, mais elle est demandée : il **ignore la méta-donnée
     * SCREEN_ORIENTATION**, qui est une extension propre à Chrome. La
     * consigne « paysage » du manifeste ne lui parvient donc jamais, et
     * l'application suivait l'orientation de la tablette — portrait, sur une
     * tablette dont la rotation automatique est coupée.
     *
     * Poser l'orientation sur CETTE activité-ci ne suffit pas : elle n'est
     * que l'écran d'accueil. Le contenu vit dans l'activité du navigateur,
     * qui ne nous appartient pas.
     *
     * CE QUE CE CHOIX COÛTE, et qu'il faut savoir avant de le défaire : la
     * session vit dans le navigateur. Passer de Samsung Internet à Chrome
     * **déconnecte une fois** le cadre déjà connecté.
     *
     * Si Chrome est absent ou désactivé, on rend la main au choix par
     * défaut : mieux vaut une coquille en portrait qu'une coquille qui ne
     * s'ouvre pas.
     */
    @Override
    protected TwaLauncher createTwaLauncher() {
        if (chromeUtilisable()) {
            return new TwaLauncher(this, CHROME);
        }
        return super.createTwaLauncher();
    }

    private boolean chromeUtilisable() {
        try {
            return getPackageManager()
                    .getApplicationInfo(CHROME, 0)
                    .enabled;
        } catch (PackageManager.NameNotFoundException absent) {
            return false;
        }
    }

    @Override
    protected boolean shouldLaunchImmediately() {
        return dejaChargee();
    }

    private boolean dejaChargee() {
        return getSharedPreferences(PREFERENCES, MODE_PRIVATE)
                .getBoolean(DEJA_CHARGEE, false);
    }

    private void verifierServeur() {
        afficher(false);
        final String adresse = getLaunchingUrl().toString();
        new Thread(() -> {
            boolean repond = false;
            HttpURLConnection connexion = null;
            try {
                connexion = (HttpURLConnection) new URL(adresse).openConnection();
                connexion.setConnectTimeout(DELAI_MS);
                connexion.setReadTimeout(DELAI_MS);
                connexion.setRequestMethod("HEAD");
                int code = connexion.getResponseCode();
                repond = code >= 200 && code < 400;
            } catch (Exception ignore) {
                // Pas de réseau, serveur muet ou adresse bloquée : même écran.
            } finally {
                if (connexion != null) connexion.disconnect();
            }
            final boolean ok = repond;
            principal.post(() -> {
                if (isFinishing()) return;
                if (ok) {
                    SharedPreferences.Editor e =
                            getSharedPreferences(PREFERENCES, MODE_PRIVATE).edit();
                    e.putBoolean(DEJA_CHARGEE, true).apply();
                    launchTwa();
                } else {
                    afficher(true);
                }
            });
        }).start();
    }

    /** L'écran d'attente, ou celui de l'échec avec son bouton « Réessayer ». */
    private void afficher(boolean echec) {
        LinearLayout ecran = new LinearLayout(this);
        ecran.setOrientation(LinearLayout.VERTICAL);
        ecran.setGravity(Gravity.CENTER);
        ecran.setBackgroundColor(Color.WHITE);
        int marge = dp(32);
        ecran.setPadding(marge, marge, marge, marge);

        ImageView logo = new ImageView(this);
        logo.setImageResource(R.drawable.splash);
        logo.setAdjustViewBounds(true);
        ecran.addView(logo, new LinearLayout.LayoutParams(dp(120), dp(120)));

        TextView titre = texte(
                echec ? "Connexion impossible" : "SIG ENSOA", 20, NAVY, true);
        ecran.addView(titre, marges(dp(20)));

        if (echec) {
            ecran.addView(texte(
                    "Le serveur de SIG ENSOA ne répond pas.\n"
                            + "Vérifiez la connexion Internet de l'appareil, puis réessayez.",
                    15, GRIS, false), marges(dp(8)));

            Button reessayer = new Button(this);
            reessayer.setText("Réessayer");
            reessayer.setAllCaps(false);
            reessayer.setTextColor(Color.WHITE);
            reessayer.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
            GradientDrawable fond = new GradientDrawable();
            fond.setColor(NAVY);
            fond.setCornerRadius(dp(24));
            reessayer.setBackground(fond);
            reessayer.setPadding(dp(32), 0, dp(32), 0);
            reessayer.setOnClickListener(v -> verifierServeur());
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT, dp(48));
            p.topMargin = dp(24);
            ecran.addView(reessayer, p);
        } else {
            ecran.addView(texte("Connexion au serveur…", 15, GRIS, false), marges(dp(8)));
            ProgressBar attente = new ProgressBar(this);
            LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(dp(36), dp(36));
            p.topMargin = dp(20);
            ecran.addView(attente, p);
        }
        setContentView(ecran);
    }

    private TextView texte(String contenu, int taille, int couleur, boolean gras) {
        TextView t = new TextView(this);
        t.setText(contenu);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, taille);
        t.setTextColor(couleur);
        t.setGravity(Gravity.CENTER);
        if (gras) t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    private LinearLayout.LayoutParams marges(int haut) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        p.topMargin = haut;
        return p;
    }

    private int dp(int valeur) {
        return Math.round(valeur * getResources().getDisplayMetrics().density);
    }
}
