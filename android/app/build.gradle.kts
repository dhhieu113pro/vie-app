import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadKeyProperties = rootProject.file("key.properties")

android {
    namespace = "com.dhhieu113pro.vie_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.dhhieu113pro.vie_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Extract the native libraries for ONNX Runtime and the reader.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    if (uploadKeyProperties.isFile) {
        val properties = Properties().apply {
            uploadKeyProperties.inputStream().use { load(it) }
        }
        val uploadSigning = signingConfigs.create("upload") {
            storeFile = rootProject.file(requireNotNull(properties.getProperty("storeFile")))
            storePassword = requireNotNull(properties.getProperty("storePassword"))
            keyAlias = requireNotNull(properties.getProperty("keyAlias"))
            keyPassword = requireNotNull(properties.getProperty("keyPassword"))
        }
        buildTypes.named("release") { signingConfig = uploadSigning }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Required on the compile classpath to reference audio_service's AudioService.
    implementation("androidx.media:media:1.7.0")
    implementation("androidx.media3:media3-common:1.4.1")
    implementation("androidx.core:core-splashscreen:1.2.0")
}

flutter {
    source = "../.."
}
