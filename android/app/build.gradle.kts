plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

import java.util.Properties
import java.io.FileInputStream
import org.gradle.api.GradleException

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { stream ->
        keystoreProperties.load(stream)
    }
}

val resolvedKeyAlias: String? =
    (keystoreProperties["keyAlias"] as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv("CM_KEY_ALIAS")?.takeIf { it.isNotBlank() }
        ?: System.getenv("ANDROID_KEY_ALIAS")?.takeIf { it.isNotBlank() }

val resolvedKeyPassword: String? =
    (keystoreProperties["keyPassword"] as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv("CM_KEY_PASSWORD")?.takeIf { it.isNotBlank() }
        ?: System.getenv("ANDROID_KEY_PASSWORD")?.takeIf { it.isNotBlank() }

val resolvedStorePassword: String? =
    (keystoreProperties["storePassword"] as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv("CM_KEYSTORE_PASSWORD")?.takeIf { it.isNotBlank() }
        ?: System.getenv("ANDROID_KEYSTORE_PASSWORD")?.takeIf { it.isNotBlank() }

val resolvedStoreFilePath: String? =
    (keystoreProperties["storeFile"] as String?)?.takeIf { it.isNotBlank() }
        ?: System.getenv("CM_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
        ?: System.getenv("ANDROID_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }

val resolvedStoreFile = resolvedStoreFilePath?.let { file(it) }
val hasValidReleaseSigning =
    resolvedKeyAlias != null &&
    resolvedKeyPassword != null &&
    resolvedStorePassword != null &&
    resolvedStoreFile != null &&
    resolvedStoreFile.exists()

val isCiEnvironment =
    System.getenv("CI")?.equals("true", ignoreCase = true) == true ||
    System.getenv("REQUIRE_RELEASE_SIGNING")?.equals("true", ignoreCase = true) == true

val isReleaseBuildRequested = gradle.startParameter.taskNames.any { task ->
    task.contains("Release", ignoreCase = true)
}

if (isReleaseBuildRequested && !hasValidReleaseSigning) {
    if (isCiEnvironment) {
        throw GradleException(
            "Android release signing credentials are missing in CI! " +
            "Provide android/key.properties or CM_KEYSTORE_PATH / CM_KEYSTORE_PASSWORD / CM_KEY_ALIAS / CM_KEY_PASSWORD."
        )
    } else {
        logger.warn(
            "[CitySwim Release Warning] android/key.properties not found locally — " +
            "falling back to debug signing for local testing only. Do NOT upload this build to Google Play."
        )
    }
}

android {
    namespace = "city.swim.school"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "city.swim.school"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = resolvedKeyAlias
            keyPassword = resolvedKeyPassword
            storeFile = resolvedStoreFile
            storePassword = resolvedStorePassword
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasValidReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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
