package com.walhallaa.chattest20241220

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/// Decrypts one E2EE message push inside `CallFcmService` (docs/design/e2ee.html
/// 10.2). The service runs in the app's process, so it calls the Rust crate that
/// is already in the app (`libconvex_flutter.so`, `nse_ffi.rs`) over JNI; there is
/// no Flutter engine.
///
/// Dart hands the 32-byte keystore key over the `monkeyhub/e2eeKey` channel on
/// every open; it is kept like `PushKey` (SharedPreferences `mh_e2ee_key`, wrapped
/// by a non-exportable Android Keystore AES key, alias `mh_e2ee_wrap`). The
/// keystore file is `<filesDir>/e2ee/keystore.sqlite`, which is where Dart's
/// `getApplicationSupportDirectory()` points on Android.
///
/// The decrypt consumes the MLS message key, so Rust parks the plaintext in the
/// encrypted keystore in the same transaction and the app imports it
/// (`lib/e2ee/e2ee_nse_stage.dart`). Every failure returns null: the caller keeps
/// the generic "New message" banner.
object E2eeNse {
    private const val TAG = "E2eeNse"
    private const val PREFS = "mh_e2ee_key"
    private const val PREF_BLOB = "blob"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val WRAP_ALIAS = "mh_e2ee_wrap"
    private const val TRANSFORM = "AES/GCM/NoPadding"
    private const val NONCE_BYTES = 12
    private const val TAG_BITS = 128
    private const val FETCH_TIMEOUT_MS = 5000

    @Volatile private var loaded = false

    private fun ensureLib(): Boolean {
        if (loaded) return true
        return try {
            System.loadLibrary("convex_flutter")
            loaded = true
            true
        } catch (t: Throwable) {
            Log.w(TAG, "native library unavailable: ${t.message}")
            false
        }
    }

    @JvmStatic
    private external fun nativeDecrypt(path: String, key: ByteArray, groupRef: ByteArray, ct: ByteArray): ByteArray?

    private fun wrapKey(create: Boolean): SecretKey? {
        val ks = KeyStore.getInstance(KEYSTORE)
        ks.load(null)
        (ks.getKey(WRAP_ALIAS, null) as? SecretKey)?.let { return it }
        if (!create) return null
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        gen.init(
            KeyGenParameterSpec.Builder(WRAP_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }

    fun store(ctx: Context, key: ByteArray): Boolean {
        if (key.size != 32) return false
        return try {
            val wrap = wrapKey(create = true) ?: return false
            val cipher = Cipher.getInstance(TRANSFORM)
            cipher.init(Cipher.ENCRYPT_MODE, wrap)
            val blob = cipher.iv + cipher.doFinal(key)
            ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putString(PREF_BLOB, Base64.encodeToString(blob, Base64.NO_WRAP)).commit()
        } catch (t: Throwable) {
            Log.w(TAG, "could not store keystore key: ${t.message}")
            false
        }
    }

    fun clear(ctx: Context) {
        ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().remove(PREF_BLOB).commit()
    }

    private fun load(ctx: Context): ByteArray? = try {
        val raw = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(PREF_BLOB, null)
        if (raw == null) null else {
            val blob = Base64.decode(raw, Base64.NO_WRAP)
            val wrap = wrapKey(create = false)
            if (wrap == null || blob.size <= NONCE_BYTES) null else {
                val cipher = Cipher.getInstance(TRANSFORM)
                cipher.init(Cipher.DECRYPT_MODE, wrap, GCMParameterSpec(TAG_BITS, blob.copyOfRange(0, NONCE_BYTES)))
                cipher.doFinal(blob, NONCE_BYTES, blob.size - NONCE_BYTES).takeIf { it.size == 32 }
            }
        }
    } catch (t: Throwable) {
        Log.w(TAG, "could not load keystore key: ${t.message}")
        null
    }

    /// The ciphertext row behind `fetch` = "1": (base64 ct, mlsGroupId) or null.
    /// Blocking, short timeouts; `onMessageReceived` runs on a worker thread.
    private fun fetchRow(data: Map<String, String>): Pair<String, String>? {
        val url = data["fetchUrl"] ?: return null
        if (!url.startsWith("https://")) return null
        val body = try {
            JSONObject()
                .put("messageId", data["messageId"] ?: return null)
                .put("userId", data["fetchUser"] ?: return null)
                .put("sig", data["fetchSig"] ?: return null)
                .toString().toByteArray(Charsets.UTF_8)
        } catch (t: Throwable) {
            return null
        }
        return try {
            val conn = URL(url).openConnection() as HttpURLConnection
            try {
                conn.requestMethod = "POST"
                conn.connectTimeout = FETCH_TIMEOUT_MS
                conn.readTimeout = FETCH_TIMEOUT_MS
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                conn.setFixedLengthStreamingMode(body.size)
                conn.outputStream.use { it.write(body) }
                if (conn.responseCode != 200) return null
                val json = JSONObject(conn.inputStream.use { String(it.readBytes(), Charsets.UTF_8) })
                val ct = json.optString("ct", "")
                val gid = json.optString("mlsGroupId", "")
                if (ct.isEmpty() || gid.isEmpty()) null else ct to gid
            } finally {
                conn.disconnect()
            }
        } catch (t: Throwable) {
            Log.d(TAG, "ciphertext fetch failed: ${t.message}")
            null
        }
    }

    /// The message text for an unsealed E2EE push (`e2ee` = "1", `ct`, `mlsGroupId`),
    /// or null: no key yet, group not on this device, epoch gap, a failed
    /// `fetch` = "1" row fetch, or a bare attachment with no caption.
    fun decryptBody(ctx: Context, data: Map<String, String>): String? {
        if (data["e2ee"] != "1") return null
        val ct: String
        val group: String
        if (data["fetch"] == "1") {
            // The ciphertext did not fit the envelope: read the row through the
            // sealed proof (`fetchUrl`/`fetchUser`/`fetchSig`, receiptToken.ts).
            val row = fetchRow(data) ?: return null
            ct = row.first
            group = row.second
        } else {
            ct = data["ct"] ?: return null
            group = data["mlsGroupId"] ?: return null
        }
        return try {
            val file = File(ctx.applicationContext.filesDir, "e2ee/keystore.sqlite")
            if (!file.exists() || !ensureLib()) return null
            val key = load(ctx) ?: return null
            val out = nativeDecrypt(
                file.absolutePath, key, group.toByteArray(Charsets.UTF_8),
                Base64.decode(ct, Base64.DEFAULT),
            ) ?: return null
            if (out.size < 4) return null
            val slen = ((out[0].toInt() and 0xff) shl 24) or ((out[1].toInt() and 0xff) shl 16) or
                ((out[2].toInt() and 0xff) shl 8) or (out[3].toInt() and 0xff)
            if (slen < 0 || 4 + slen > out.size) return null
            val json = JSONObject(String(out, 4 + slen, out.size - 4 - slen, Charsets.UTF_8))
            json.optString("t", "").trim().ifEmpty { null }
        } catch (t: Throwable) {
            Log.w(TAG, "could not decrypt push: ${t.message}")
            null
        }
    }
}
