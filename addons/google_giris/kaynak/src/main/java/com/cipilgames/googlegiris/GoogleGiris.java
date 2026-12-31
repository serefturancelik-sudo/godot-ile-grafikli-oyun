package com.cipilgames.googlegiris;

import android.app.Activity;
import android.content.Intent;

import com.google.android.gms.auth.api.identity.AuthorizationRequest;
import com.google.android.gms.auth.api.identity.AuthorizationResult;
import com.google.android.gms.auth.api.identity.Identity;
import com.google.android.gms.common.api.ApiException;
import com.google.android.gms.common.api.CommonStatusCodes;
import com.google.android.gms.common.api.Scope;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/**
 * Android'in kendi Google penceresiyle giriş. Oyunu paket adı ve imzasından Google tanır,
 * bu yüzden içinde kimlik veya şifre yoktur. Oyuna yalnız bir saatlik erişim anahtarı döner.
 */
public class GoogleGiris extends GodotPlugin {
    private static final int REQUEST = 7311;
    private static final String OK = "giris_tamam", ERROR = "giris_hata";

    public GoogleGiris(Godot godot) { super(godot); }

    @Override
    public String getPluginName() { return "GoogleGiris"; }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        return Set.of(new SignalInfo(OK, String.class), new SignalInfo(ERROR, Integer.class));
    }

    /** scopes: boşlukla ayrılmış izinler. Cevap giris_tamam(anahtar) veya giris_hata(kod) sinyaliyle gelir. */
    @UsedByGodot
    public void giris(String scopes) {
        final Activity activity = getActivity();
        if (activity == null) { fail(CommonStatusCodes.INTERNAL_ERROR); return; }
        final List<Scope> list = new ArrayList<>();
        for (String s : scopes.split(" ")) list.add(new Scope(s));
        activity.runOnUiThread(() -> Identity.getAuthorizationClient(activity)
            .authorize(AuthorizationRequest.builder().setRequestedScopes(list).build())
            .addOnSuccessListener(result -> {
                if (!result.hasResolution() || result.getPendingIntent() == null) { finish(result); return; }
                try { // oyuncu hesabını seçip izin verecek
                    activity.startIntentSenderForResult(result.getPendingIntent().getIntentSender(), REQUEST, null, 0, 0, 0);
                } catch (Exception e) { fail(CommonStatusCodes.INTERNAL_ERROR); }
            })
            .addOnFailureListener(this::fail));
    }

    /** Hesabı unutur: sonraki girişte başka hesap seçilebilir. */
    @UsedByGodot
    public void cikis() {
        final Activity activity = getActivity();
        if (activity != null) activity.runOnUiThread(() -> Identity.getSignInClient(activity).signOut());
    }

    @Override
    public void onMainActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode != REQUEST) return;
        final Activity activity = getActivity();
        if (activity == null || data == null) { fail(CommonStatusCodes.CANCELED); return; }
        try {
            finish(Identity.getAuthorizationClient(activity).getAuthorizationResultFromIntent(data));
        } catch (ApiException e) { fail(e); }
    }

    private void finish(AuthorizationResult result) {
        final String token = result.getAccessToken();
        if (token == null || token.isEmpty()) fail(CommonStatusCodes.INTERNAL_ERROR);
        else emitSignal(OK, token);
    }

    private void fail(Exception e) { fail(e instanceof ApiException ? ((ApiException) e).getStatusCode() : CommonStatusCodes.INTERNAL_ERROR); }
    private void fail(int code) { emitSignal(ERROR, code); }
}
