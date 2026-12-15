import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use(keystoreProperties::load)
}

val releaseSigningKeys = listOf("storePassword", "keyPassword", "keyAlias", "storeFile")
val hasReleaseSigningProperties = releaseSigningKeys.all { key ->
    val value = keystoreProperties.getProperty(key)
    !value.isNullOrBlank() &&
        value != "YOUR_KEYSTORE_PASSWORD" &&
        value != "YOUR_KEY_ALIAS" &&
        value != "YOUR_KEYSTORE_FILE"
}
val requestedReleaseTask = gradle.startParameter.taskNames.any { taskName ->
    taskName.substringAfterLast(":").contains("release", ignoreCase = true)
}
val releaseKeystoreFile = keystoreProperties.getProperty("storeFile")?.let(rootProject::file)

if (requestedReleaseTask) {
    if (!hasReleaseSigningProperties) {
        throw GradleException(
            "Release signing is not configured. Set valid signing values in android/key.properties."
        )
    }
    if (releaseKeystoreFile == null || !releaseKeystoreFile.isFile) {
        throw GradleException(
            "The release keystore configured in android/key.properties was not found."
        )
    }
}

android {
    namespace = "com.topheights"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.topheights"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (hasReleaseSigningProperties && releaseKeystoreFile != null) {
        signingConfigs.create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = releaseKeystoreFile
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

flutter {
    source = "../.."
}
