package com.walhallaa.chattest20241220

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/// The device's sealed-push key (docs/design/e2ee.html section 10.1b).
///
/// Dart makes 32 random bytes and hands them over once through the
/// `monkeyhub/pushKey` channel. They are kept in SharedPreferences `mh_push_key`
/// as `iv12 || AES-GCM(wrapKey, key)`, base64, where `wrapKey` is a non-exportable
/// AES key in the Android Keystore under alias `mh_push_wrap`. Everything here
/// works without Flutter or an Activity, so `CallFcmService` can open an
/// envelope in a dead process.
///
/// Envelope: `e = base64(nonce12 || ciphertext || tag16)`, AES-256-GCM,
/// AAD = "mh-push-v1", plaintext JSON {"v":1,"t","s","b","d":{...}}.
object PushKey {
    private const val TAG = "PushKey"
    private const val PREFS = "mh_push_key"
    private const val PREF_BLOB = "blob"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val WRAP_ALIAS = "mh_push_wrap"
    private const val TRANSFORM = "AES/GCM/NoPadding"
    private const val NONCE_BYTES = 12
    private const val TAG_BITS = 128
    private val AAD = "mh-push-v1".toByteArray(Charsets.UTF_8)

    private fun wrapKey(create: Boolean): SecretKey? {
        val ks = KeyStore.getInstance(KEYSTORE)
        ks.load(null)
        (ks.getKey(WRAP_ALIAS, null) as? SecretKey)?.let { return it }
        if (!create) return null
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        gen.init(
            KeyGenParameterSpec.Builder(
                WRAP_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }

    /// Stores (replaces) the 32-byte key. False when it could not be kept.
    fun store(ctx: Context, key: ByteArray): Boolean {
        if (key.size != 32) return false
        return try {
            val wrap = wrapKey(create = true) ?: return false
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(Cipher.ENCRYPT_MODE, wrap)
            val iv = cipher.iv
            val blob = iv + cipher.doFinal(key)
            ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(PREF_BLOB, Base64.encodeToString(blob, Base64.NO_WRAP))
                .commit()
        } catch (t: Throwable) {
            Log.w(TAG, "could not store push key: ${t.message}")
            false
        }
    }

    /// Forgets the key (sign-out). The Keystore wrapper is kept; it holds no secret of its own worth rotating.
    fun clear(ctx: Context) {
        ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().remove(PREF_BLOB).commit()
    }

    /// The stored 32-byte key, or null when there is none or it cannot be unwrapped.
    fun load(ctx: Context): ByteArray? {
        return try {
            val raw = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(PREF_BLOB, null) ?: return null
            val blob = Base64.decode(raw, Base64.NO_WRAP)
            if (blob.size <= NONCE_BYTES) return null
            val wrap = wrapKey(create = false) ?: return null
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(
                Cipher.DECRYPT_MODE,
                wrap,
                GCMParameterSpec(TAG_BITS, blob.copyOfRange(0, NONCE_BYTES)),
            )
            val key = cipher.doFinal(blob, NONCE_BYTES, blob.size - NONCE_BYTES)
            if (key.size == 32) key else null
        } catch (t: Throwable) {
            Log.w(TAG, "could not load push key: ${t.message}")
            null
        }
    }

    /// Opens an `e` value. On success returns the inner `d` keys as strings,
    /// plus `title` / `subtitle` / `body` from t / s / b (the keys
    /// ChatNotifications reads). Null on any failure.
    fun open(ctx: Context, envelope: String): Map<String, String>? {
        return try {
            val key = load(ctx) ?: return null
            val raw = Base64.decode(envelope, Base64.DEFAULT)
            if (raw.size < NONCE_BYTES + TAG_BITS / 8) return null
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(
                Cipher.DECRYPT_MODE,
                SecretKeySpec(key, "AES"),
                GCMParameterSpec(TAG_BITS, raw.copyOfRange(0, NONCE_BYTES)),
            )
            cipher.updateAAD(AAD)
            // Java's GCM wants ciphertext || tag, which is exactly what follows the nonce.
            val plain = cipher.doFinal(raw, NONCE_BYTES, raw.size - NONCE_BYTES)
            val json = JSONObject(String(plain, Charsets.UTF_8))
            val out = LinkedHashMap<String, String>()
            val d = json.optJSONObject("d")
            if (d != null) {
                val names = d.keys()
                while (names.hasNext()) {
                    val k = names.next()
                    if (d.isNull(k)) continue
                    out[k] = d.get(k).toString()
                }
            }
            if (json.has("t") && !json.isNull("t")) out["title"] = json.getString("t")
            if (json.has("s") && !json.isNull("s")) out["subtitle"] = json.getString("s")
            if (json.has("b") && !json.isNull("b")) out["body"] = json.getString("b")
            out
        } catch (t: Throwable) {
            Log.w(TAG, "could not open sealed push: ${t.message}")
            null
        }
    }
}
