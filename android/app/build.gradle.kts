import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.cadence_ai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.cadenceai.music"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val rawStoreFile = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
                val rawStorePassword = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()
                val rawKeyAlias = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
                val rawKeyPassword = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()

                require(rawStoreFile.isNotEmpty()) { "storeFile is missing in android/key.properties" }
                require(rawStorePassword.isNotEmpty()) { "storePassword is missing in android/key.properties" }
                require(rawKeyAlias.isNotEmpty()) { "keyAlias is missing in android/key.properties" }
                require(rawKeyPassword.isNotEmpty()) { "keyPassword is missing in android/key.properties" }

                val resolvedStoreFile = rootProject.file(rawStoreFile).let { candidate ->
                    if (candidate.exists()) candidate else file(rawStoreFile)
                }
                require(resolvedStoreFile.exists()) {
                    "Release keystore not found at ${resolvedStoreFile.path}"
                }

                storeFile = resolvedStoreFile
                storePassword = rawStorePassword
                keyAlias = rawKeyAlias
                keyPassword = rawKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Never silently fall back to debug signing for release artifacts.
            // Configure android/key.properties (see android/key.properties.example)
            // before generating a signed release APK/AAB.
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                null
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
