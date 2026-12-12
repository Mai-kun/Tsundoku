import java.io.File

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingVariables = listOf(
    "TSUNDOKU_ANDROID_KEYSTORE",
    "TSUNDOKU_ANDROID_STORE_PASSWORD",
    "TSUNDOKU_ANDROID_KEY_ALIAS",
    "TSUNDOKU_ANDROID_KEY_PASSWORD",
)
val releaseCredentials = signingVariables.map { providers.environmentVariable(it).orNull }
val hasReleaseCredentials = releaseCredentials.all { !it.isNullOrBlank() }
val fixtureSigning = providers.environmentVariable("TSUNDOKU_ANDROID_FIXTURE_SIGNING").orNull == "1"
check(releaseCredentials.all { it == null } || hasReleaseCredentials) {
    "Set all four Tsundoku Android signing variables together."
}
check(!fixtureSigning || !hasReleaseCredentials) {
    "Choose keystore signing or debug signing for an emulator fixture."
}

android {
    namespace = "dev.tsundoku.tsundoku_flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.tsundoku.tsundoku_flutter"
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

    val releaseSigning = if (hasReleaseCredentials) {
        signingConfigs.create("tsundokuRelease") {
            val keystore = File(requireNotNull(releaseCredentials[0]))
            check(keystore.isAbsolute && keystore.isFile) {
                "TSUNDOKU_ANDROID_KEYSTORE must name an absolute keystore file."
            }
            storeFile = keystore
            storePassword = releaseCredentials[1]
            keyAlias = releaseCredentials[2]
            keyPassword = releaseCredentials[3]
        }
    } else null

    buildTypes {
        release {
            signingConfig = releaseSigning ?: if (fixtureSigning) signingConfigs.getByName("debug") else null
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
