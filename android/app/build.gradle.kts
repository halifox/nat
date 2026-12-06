plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.halifox.nat_tester"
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
        applicationId = "com.halifox.nat_tester"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    providers.environmentVariable("NAT_DTLS_ANDROID_JNI_LIBS").orNull?.let { directory ->
        val libraries = file(directory)
        require(libraries.isDirectory) { "NAT_DTLS_ANDROID_JNI_LIBS must be a directory." }
        val abis = libraries.listFiles()?.filter { it.isDirectory }.orEmpty()
        require(abis.isNotEmpty() && abis.all { abi ->
            File(abi, "libssl.so").isFile && File(abi, "libcrypto.so").isFile
        }) { "Every supplied ABI must contain libssl.so and libcrypto.so." }
        sourceSets.getByName("main").jniLibs.srcDir(libraries)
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
