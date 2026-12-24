package com.walhallaa.chattest20241220

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract.CommonDataKinds.Email
import android.provider.ContactsContract.Contacts
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import java.util.concurrent.Executors

/**
 * Reads the address book for contact sync (docs/design/contact-sync.md). The
 * Android twin of `ios/Runner/ContactsBridge.swift`: same channel, same answers.
 *
 * Names and emails only, handed to Dart and kept nowhere here.
 */
object ContactsBridge {
    const val PERMISSION_REQUEST = 0x0CA3
    private const val CHANNEL = "monkeyhub/contacts"
    private const val PREFS = "contacts_bridge"
    private const val ASKED = "asked"

    private var activityRef: WeakReference<Activity>? = null
    private var pending: MethodChannel.Result? = null
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(activity: Activity, engine: FlutterEngine) {
        activityRef = WeakReference(activity)
        val context = activity.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(status(context))
                    "request" -> request(context, result)
                    "read" -> worker.execute {
                        val people = try {
                            read(context)
                        } catch (_: Exception) {
                            null
                        }
                        main.post { result.success(people) }
                    }
                    "openSettings" -> result.success(openSettings(context))
                    else -> result.notImplemented()
                }
            }
    }

    private fun granted(context: Context) = ContextCompat.checkSelfPermission(
        context, Manifest.permission.READ_CONTACTS
    ) == PackageManager.PERMISSION_GRANTED

    /**
     * Android cannot tell "never asked" from "refused for good", so having
     * asked once is remembered. A refusal that may be asked again is "ask".
     */
    private fun status(context: Context): String {
        if (granted(context)) return "granted"
        val asked = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(ASKED, false)
        val again = activityRef?.get()?.let {
            ActivityCompat.shouldShowRequestPermissionRationale(
                it, Manifest.permission.READ_CONTACTS
            )
        } ?: false
        return if (asked && !again) "denied" else "ask"
    }

    private fun request(context: Context, result: MethodChannel.Result) {
        val activity = activityRef?.get()
        if (granted(context) || activity == null || pending != null) {
            result.success(status(context))
            return
        }
        pending = result
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(ASKED, true).apply()
        ActivityCompat.requestPermissions(
            activity, arrayOf(Manifest.permission.READ_CONTACTS), PERMISSION_REQUEST
        )
    }

    /** The prompt closed, or the activity holding it went away. */
    fun onPermissionAnswered(context: Context) {
        val result = pending ?: return
        pending = null
        result.success(status(context.applicationContext))
    }

    private fun openSettings(context: Context): Boolean = try {
        context.startActivity(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", context.packageName, null)
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        true
    } catch (_: Exception) {
        false
    }

    private fun read(context: Context): List<Map<String, Any>> {
        val emails = HashMap<Long, MutableList<String>>()
        context.contentResolver.query(
            Email.CONTENT_URI, arrayOf(Email.CONTACT_ID, Email.ADDRESS), null, null, null
        )?.use { c ->
            while (c.moveToNext()) {
                val address = c.getString(1) ?: continue
                emails.getOrPut(c.getLong(0)) { mutableListOf() }.add(address)
            }
        }
        val people = ArrayList<Map<String, Any>>()
        context.contentResolver.query(
            Contacts.CONTENT_URI,
            arrayOf(Contacts._ID, Contacts.DISPLAY_NAME_PRIMARY),
            null, null, Contacts.SORT_KEY_PRIMARY
        )?.use { c ->
            while (c.moveToNext()) {
                val name = c.getString(1)?.trim()
                if (name.isNullOrEmpty()) continue
                val id = c.getLong(0)
                people.add(
                    mapOf("id" to id.toString(), "name" to name,
                        "emails" to (emails[id] ?: emptyList<String>()))
                )
            }
        }
        return people
    }
}
