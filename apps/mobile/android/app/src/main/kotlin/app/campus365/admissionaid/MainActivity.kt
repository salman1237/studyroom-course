package app.campus365.admissionaid

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // What the browser came back with after "Continue with Google" (F064), until the sign-in page takes it. In memory only.
    private var authReturn: String? = null
    private var authChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) keepAuthReturn(intent) // a restored activity has the old intent again
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (keepAuthReturn(intent)) authChannel?.invokeMethod("returned", null)
    }

    private fun keepAuthReturn(intent: Intent?): Boolean {
        val uri = intent?.data ?: return false
        if (intent.action != Intent.ACTION_VIEW || uri.scheme != "admissionaid" || uri.host != "auth") return false
        // opened again from the recent apps: the same old answer
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        authReturn = uri.toString()
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        authChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "admissionaid/auth_return").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "take") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(authReturn)
                authReturn = null
            }
        }
        // The exam timer's boot clock (D-035): time since boot, counting deep sleep, which no wall-clock change moves,
        // and the boot count, so a reading is compared only with one from the same boot.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "admissionaid/boot_clock").setMethodCallHandler { call, result ->
            if (call.method != "read") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val boot = try {
                Settings.Global.getInt(contentResolver, Settings.Global.BOOT_COUNT)
            } catch (e: Settings.SettingNotFoundException) {
                -1
            }
            result.success(mapOf("boot" to boot, "ms" to SystemClock.elapsedRealtime()))
        }
        // The university guide's links (F076): a web page, the maps app at a place (geo:), the dialer (tel:, never a
        // call by itself) or an email draft (mailto:). Answers false when nothing on the phone can open it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "admissionaid/links").setMethodCallHandler { call, result ->
            val url = call.argument<String>("url")
            if (call.method != "open" || url == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val uri = Uri.parse(url)
            val action = when (uri.scheme) {
                "https", "http", "geo" -> Intent.ACTION_VIEW
                "tel" -> Intent.ACTION_DIAL
                "mailto" -> Intent.ACTION_SENDTO
                else -> null
            }
            if (action == null) {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                startActivity(Intent(action, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(true)
            } catch (e: ActivityNotFoundException) {
                result.success(false)
            } catch (e: Exception) {
                result.success(false) // e.g. a SecurityException from an activity that needs a permission
            }
        }
    }
}
