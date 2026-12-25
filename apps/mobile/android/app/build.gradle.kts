import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing (F066, D-067): the upload key never enters git. One source only: `android/key.properties`
// (gitignored) when it exists, otherwise, in CI, the environment variables ANDROID_KEYSTORE_PATH,
// ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD. A relative store path is resolved against
// `android/` (where key.properties lives); an absolute path outside the repo is best. Nothing configured (no file, every
// variable unset or empty, as for an unset GitHub secret): release builds are signed with the debug key (the demo APK
// on GitHub "latest"), which Google Play refuses. Anything configured but incomplete, or a store file that doesn't
// exist, fails the build and names what is missing (never a value), so a half-set key never yields a debug-signed
// "release".
val keyFile = rootProject.file("key.properties")
val signingKeys = linkedMapOf(
    "storeFile" to "ANDROID_KEYSTORE_PATH",
    "storePassword" to "ANDROID_KEYSTORE_PASSWORD",
    "keyAlias" to "ANDROID_KEY_ALIAS",
    "keyPassword" to "ANDROID_KEY_PASSWORD",
)
val signing: Map<String, String?> = if (keyFile.exists()) {
    val props = Properties().apply { FileInputStream(keyFile).use { load(it) } }
    signingKeys.keys.associateWith { props.getProperty(it)?.takeIf { v -> v.isNotBlank() } }
} else {
    signingKeys.entries.associate { (prop, env) -> prop to System.getenv(env)?.takeIf { it.isNotBlank() } }
}
val hasUploadKey = keyFile.exists() || signing.values.any { it != null }
if (hasUploadKey) {
    val missing = signing.filterValues { it == null }.keys
        .map { if (keyFile.exists()) "$it (android/key.properties)" else signingKeys.getValue(it) }
    if (missing.isNotEmpty()) {
        throw GradleException("Release signing is configured but incomplete; missing: ${missing.joinToString()}")
    }
    if (!rootProject.file(signing.getValue("storeFile")!!).isFile) {
        throw GradleException("Release signing: the keystore file named by storeFile / ANDROID_KEYSTORE_PATH does not exist")
    }
}

android {
    namespace = "app.campus365.admissionaid"
    // flutter_local_notifications 23 (the daily reminder, F059) needs compileSdk 37 or later; Flutter's default is 36.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs library desugaring (its README, Gradle setup)
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // App id per Q-10 / D-064 (Mobile_Guidelines §1); never change it after the first store upload.
        applicationId = "app.campus365.admissionaid"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = rootProject.file(signing.getValue("storeFile")!!)
                storePassword = signing.getValue("storePassword")
                keyAlias = signing.getValue("keyAlias")
                keyPassword = signing.getValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The upload key when one is configured (above); otherwise debug signing, for the demo APK only.
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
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

dependencies {
    // for flutter_local_notifications (library desugaring); the version its README gives
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
