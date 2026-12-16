plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.roavvy.prod"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Java 17: required by AGP 8.x / Flutter 3.41 and by firebase_auth,
        // photo_manager, flutter_facebook_auth, cloud_functions (all target 17).
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications 10+ needs core library desugaring.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.roavvy.prod"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // 24 (Android 7.0): Firebase BoM 33 needs >= 23; 24 is also Flutter
        // 3.41's default and covers every plugin in pubspec.yaml.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // M228 / ADR-187: Roavvy Dev (roavvy-dev) and Roavvy (roavvy-prod) install
    // side by side. Firebase options come from Dart (AppEnv); the per-flavor
    // google-services.json files under src/<flavor>/ are kept for reference
    // (the google-services Gradle plugin is not applied).
    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
            applicationId = "com.roavvy.dev"
            manifestPlaceholders["appName"] = "Roavvy Dev"
            // AppEnv.urlScheme (Shopify "return_to" deep link).
            manifestPlaceholders["urlScheme"] = "roavvy-dev"
            // google_sign_in reads this to request an ID token (the
            // google-services plugin that would generate it is not applied).
            // Web OAuth client (type 3) of roavvy-dev.
            resValue(
                "string",
                "default_web_client_id",
                "418872422426-aark7av54jrhih2iv201v2vqs6mrcp34.apps.googleusercontent.com",
            )
        }
        create("prod") {
            dimension = "env"
            applicationId = "com.roavvy.prod"
            manifestPlaceholders["appName"] = "Roavvy"
            manifestPlaceholders["urlScheme"] = "roavvy"
            resValue(
                "string",
                "default_web_client_id",
                "457696483088-f0ldn85i8m55ln0ahnilngv2v9vqkfuc.apps.googleusercontent.com",
            )
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

dependencies {
    // PhotoScanPlugin / ThumbnailPlugin: EXIF GPS, capture date, orientation.
    implementation("androidx.exifinterface:exifinterface:1.3.7")
}

dependencies {
    // HeroAnalysisPlugin: on-device ML Kit (bundled models, no network) in
    // place of Apple Vision classify / face / saliency requests.
    implementation("com.google.mlkit:image-labeling:17.0.9")
    implementation("com.google.mlkit:face-detection:16.1.7")
    implementation("com.google.mlkit:object-detection:17.0.2")
    implementation("androidx.exifinterface:exifinterface:1.3.7")
}
