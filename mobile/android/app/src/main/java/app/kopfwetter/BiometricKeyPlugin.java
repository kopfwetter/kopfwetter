package app.kopfwetter;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.Build;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyPermanentlyInvalidatedException;
import android.security.keystore.KeyProperties;
import android.util.Base64;

import androidx.biometric.BiometricManager;
import androidx.biometric.BiometricPrompt;
import androidx.core.content.ContextCompat;
import androidx.fragment.app.FragmentActivity;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/**
 * Biometrisches Entsperren: Ein AES-Schlüssel im Android Keystore, der nur nach starker Biometrie (Klasse 3) benutzt
 * werden kann und bei neu angelernten Fingerabdrücken ungültig wird, verschlüsselt das Geheimnis der App (den
 * Datenschlüssel). Gespeichert wird nur der Geheimtext; er ist ohne den Keystore-Schlüssel wertlos und nicht im Backup.
 */
@CapacitorPlugin(name = "KwBiometric")
public class BiometricKeyPlugin extends Plugin {
    private static final String KEY_ALIAS = "kopfwetter-unlock-v1";
    private static final String PREFS = "kopfwetter-unlock";
    private static final int AUTH = BiometricManager.Authenticators.BIOMETRIC_STRONG;

    private interface CipherAction { void run(Cipher cipher) throws Exception; }

    private SharedPreferences prefs() { return getContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE); }

    @PluginMethod
    public void isAvailable(PluginCall call) {
        int r = BiometricManager.from(getContext()).canAuthenticate(AUTH);
        JSObject ret = new JSObject();
        ret.put("available", r == BiometricManager.BIOMETRIC_SUCCESS);
        ret.put("type", "biometric");
        ret.put("reason", r == BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED ? "none-enrolled"
                : r == BiometricManager.BIOMETRIC_SUCCESS ? "" : "unavailable");
        ret.put("stored", prefs().contains("ct"));
        call.resolve(ret);
    }

    @PluginMethod
    public void store(PluginCall call) {
        String secret = call.getString("secret");
        if (secret == null || secret.isEmpty()) { call.reject("secret missing", "BAD_INPUT"); return; }
        try {
            clear();
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.ENCRYPT_MODE, createKey());
            prompt(call, cipher, (c) -> {
                byte[] ct = c.doFinal(secret.getBytes(StandardCharsets.UTF_8));
                prefs().edit().putString("iv", b64(c.getIV())).putString("ct", b64(ct)).apply();
                call.resolve();
            });
        } catch (Exception e) {
            clear();
            call.reject("store failed", "STORE_FAILED", e);
        }
    }

    @PluginMethod
    public void load(PluginCall call) {
        String iv = prefs().getString("iv", null), ct = prefs().getString("ct", null);
        if (iv == null || ct == null) { call.reject("nothing stored", "NOT_STORED"); return; }
        try {
            KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            SecretKey key = (SecretKey) ks.getKey(KEY_ALIAS, null);
            if (key == null) { clear(); call.reject("key missing", "NOT_STORED"); return; }
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP)));
            prompt(call, cipher, (c) -> {
                byte[] plain = c.doFinal(Base64.decode(ct, Base64.NO_WRAP));
                JSObject ret = new JSObject();
                ret.put("secret", new String(plain, StandardCharsets.UTF_8));
                java.util.Arrays.fill(plain, (byte) 0);
                call.resolve(ret);
            });
        } catch (KeyPermanentlyInvalidatedException e) {
            clear();
            call.reject("biometrics changed", "INVALIDATED");
        } catch (Exception e) {
            call.reject("load failed", "LOAD_FAILED", e);
        }
    }

    @PluginMethod
    public void remove(PluginCall call) {
        clear();
        call.resolve();
    }

    private void clear() {
        prefs().edit().clear().apply();
        try {
            KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
            ks.load(null);
            if (ks.containsAlias(KEY_ALIAS)) ks.deleteEntry(KEY_ALIAS);
        } catch (Exception ignored) { }
    }

    private SecretKey createKey() throws Exception {
        KeyGenParameterSpec.Builder b = new KeyGenParameterSpec.Builder(KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setUserAuthenticationRequired(true)
                .setInvalidatedByBiometricEnrollment(true);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            b.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG);   // jede Nutzung einzeln bestätigen
        }
        KeyGenerator kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
        kg.init(b.build());
        return kg.generateKey();
    }

    private void prompt(PluginCall call, Cipher cipher, CipherAction onSuccess) {
        FragmentActivity activity = (FragmentActivity) getActivity();
        activity.runOnUiThread(() -> {
            BiometricPrompt bp = new BiometricPrompt(activity, ContextCompat.getMainExecutor(getContext()),
                    new BiometricPrompt.AuthenticationCallback() {
                        @Override
                        public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult result) {
                            try {
                                BiometricPrompt.CryptoObject co = result.getCryptoObject();
                                if (co == null || co.getCipher() == null) throw new IllegalStateException("no cipher");
                                onSuccess.run(co.getCipher());
                            } catch (Exception e) {
                                call.reject("crypto failed", "CRYPTO_FAILED", e);
                            }
                        }

                        @Override
                        public void onAuthenticationError(int code, CharSequence msg) {
                            boolean canceled = code == BiometricPrompt.ERROR_USER_CANCELED
                                    || code == BiometricPrompt.ERROR_NEGATIVE_BUTTON || code == BiometricPrompt.ERROR_CANCELED;
                            boolean lockout = code == BiometricPrompt.ERROR_LOCKOUT || code == BiometricPrompt.ERROR_LOCKOUT_PERMANENT;
                            call.reject(msg.toString(), canceled ? "CANCELED" : lockout ? "LOCKOUT" : "AUTH_ERROR");
                        }
                    });
            BiometricPrompt.PromptInfo info = new BiometricPrompt.PromptInfo.Builder()
                    .setTitle(call.getString("title", "Kopfwetter"))
                    .setSubtitle(call.getString("subtitle", ""))
                    .setNegativeButtonText(call.getString("cancel", "Abbrechen"))
                    .setAllowedAuthenticators(AUTH)
                    .setConfirmationRequired(false)
                    .build();
            bp.authenticate(info, new BiometricPrompt.CryptoObject(cipher));
        });
    }

    private static String b64(byte[] b) { return Base64.encodeToString(b, Base64.NO_WRAP); }
}
