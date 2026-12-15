import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Signing material is injected by CI as `android/key.properties` plus the
// keystore it points at. Neither is ever committed: see .gitignore and AGENTS.md.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

// A CI release — a tag push or a manual dispatch — must be signed. Producing an
// unsigned artifact and publishing it silently is worse than failing the run.
val isCiRelease = System.getenv("GITHUB_ACTIONS") == "true" &&
    (
        System.getenv("GITHUB_REF_TYPE") == "tag" ||
            System.getenv("GITHUB_EVENT_NAME") == "workflow_dispatch"
        )
if (isCiRelease && !hasReleaseKeystore) {
    throw GradleException(
        "Refusing to build a release in CI without signing material: " +
            "android/key.properties is missing. Configure ANDROID_KEYSTORE_BASE64, " +
            "ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD.",
    )
}

android {
    namespace = "com.dw.meshbase"
    // permission_handler_android requires compiling against API 37 or later
    // (its AAR metadata declares it); the Flutter 3.50 default is 36.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.dw.meshbase"
        // Read from the toolchain rather than pinned here, so an SDK bump is
        // visible in one place.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Supplied by CI as --build-name / --build-number, which Flutter writes
        // into local.properties; the tag decides the version name.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // Local release builds are signed with the debug key so
                // `flutter run --release` works on a developer machine.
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
