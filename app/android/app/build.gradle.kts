import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Push (plan 0070, slice 8): the Firebase project's google-services.json is
// the owner's, never committed (the repo is public). The release workflow
// writes it from the GOOGLE_SERVICES_JSON secret when that is set; without
// it the plugin is not applied, the build has no Firebase app, and Ansi skips
// push registration quietly (PushBridge.kt answers no token).
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Release signing lives outside the repo: android/key.properties (gitignored)
// points at the keystore. Without it, release builds fall back to debug keys —
// installable, but a different signature, so devices with the real-signed app
// will refuse the update.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "io.ansi.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (the kitchen timers) schedules through
        // java.time, which older Android needs desugared.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // The permanent Android identity (Play package name — "Ansi").
        // Changing this orphans installed copies (updates won't apply). The
        // io.ansi.app:// OAuth deep-link scheme is a separate string that now
        // happens to match; they are still independent — changing one does not
        // change the other, and the scheme also needs a Supabase dashboard edit.
        applicationId = "io.ansi.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Health Connect's client needs Android 8 (API 26) or later.
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystoreProperties.isNotEmpty()) {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Release builds are arm64 only: the phones are Pixels, and CI
            // cuts the sideload APK from the AAB (docs/release.md §3).
            // `--target-platform` compiles only arm64 Dart, but the plugins'
            // native code (barcode, SQLite, PowerSync) would still ship for
            // every ABI, and a bundle with a plugin's armeabi-v7a library and
            // no libflutter.so is offered to 32-bit phones and crashes there.
            // This only takes because gradle.properties sets
            // disable-abi-filtering: otherwise the Flutter plugin resets
            // defaultConfig's filters to all three ABIs, and AGP unions them
            // with these. Debug builds keep every ABI (the CI emulator is
            // x86_64).
            ndk {
                abiFilters += "arm64-v8a"
            }
            signingConfig = if (keystoreProperties.isNotEmpty()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Health Connect, spoken to directly from MainActivity (features/health).
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    // Push (plan 0070): FCM, spoken to directly from AnsiPushService and
    // PushBridge (features/push). Inert until google-services.json is there.
    implementation("com.google.firebase:firebase-messaging:26.0.3")
}
