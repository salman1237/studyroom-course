package app.campus365.studyroom.course

import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The exam timer's boot clock (D-035): time since boot, counting deep sleep, which no wall-clock change moves,
        // and the boot count, so a reading is compared only with one from the same boot.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "studyroom/boot_clock").setMethodCallHandler { call, result ->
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
    }
}
