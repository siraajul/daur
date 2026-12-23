import java.util.Base64

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// --dart-define=DAUR_PREVIEW=true builds "Daur Preview": its own app beside the original, with its own data
val previewRelease = providers.gradleProperty("dart-defines").getOrElse("")
    .split(',').filter { it.isNotBlank() }
    .map { String(Base64.getDecoder().decode(it)) }
    .contains("DAUR_PREVIEW=true")

android {
    namespace = "com.siraj.daur"
    compileSdk = 37 // permission_handler_android needs 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true // flutter_local_notifications
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (previewRelease) "com.siraj.daur.preview" else "com.siraj.daur"
        manifestPlaceholders["daurAppLabel"] = if (previewRelease) "Daur Preview" else "Daur"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26 // Health Connect needs Android 8+
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Named outright: the implicit debug key is made afresh on a CI machine that has none
        create("family") {
            storeFile = file(System.getenv("DAUR_FAMILY_KEYSTORE") ?: "${System.getProperty("user.home")}/.android/debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("family")
            // Keep all resources: notification icons are named only from Dart, which the shrinker
            // can't see, so it stripped ic_stat_daur and every reminder failed in release builds.
            isShrinkResources = false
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
}
