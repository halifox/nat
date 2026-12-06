plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeystore = providers.environmentVariable("NAT_ANDROID_KEYSTORE").orNull

android {
    if (releaseKeystore != null) {
        signingConfigs.create("distribution") {
            storeFile = file(releaseKeystore)
            storePassword = providers.environmentVariable("NAT_ANDROID_STORE_PASSWORD").get()
            keyAlias = providers.environmentVariable("NAT_ANDROID_KEY_ALIAS").get()
            keyPassword = providers.environmentVariable("NAT_ANDROID_KEY_PASSWORD").get()
        }
    }

    namespace = "com.halifox.nat_toolbox"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.halifox.nat_toolbox"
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
            signingConfig = signingConfigs.getByName(
                if (releaseKeystore == null) "debug" else "distribution"
            )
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
