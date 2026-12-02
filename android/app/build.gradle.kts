import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Push needs the Firebase Android app's google-services.json (Firebase console,
// app ca.papemosque.app). Without it the app still builds and push stays off
// (PushPlatform.start() returns the unsupported platform), as on iOS without
// GoogleService-Info.plist.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// The Play upload key (since 1.4.1). Never in the repository: Codemagic gives it
// through android_signing (CM_KEYSTORE_PATH, CM_KEYSTORE_PASSWORD, CM_KEY_ALIAS,
// CM_KEY_PASSWORD); a local release build reads android/key.properties
// (storeFile, storePassword, keyAlias, keyPassword), which .gitignore excludes.
// Without either, release builds use the debug key, which Play refuses, and
// the android-release workflow stops before building (docs/ANDROID_RELEASE.md).
val uploadKey: Map<String, String>? = run {
    val env = System.getenv()
    val ciPath = env["CM_KEYSTORE_PATH"]
    if (!ciPath.isNullOrEmpty()) {
        mapOf(
            "storeFile" to ciPath,
            "storePassword" to env["CM_KEYSTORE_PASSWORD"].orEmpty(),
            "keyAlias" to env["CM_KEY_ALIAS"].orEmpty(),
            "keyPassword" to env["CM_KEY_PASSWORD"].orEmpty(),
        )
    } else {
        val file = rootProject.file("key.properties")
        if (!file.exists()) {
            null
        } else {
            val p = Properties().apply { file.inputStream().use { load(it) } }
            listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
                .associateWith { p.getProperty(it).orEmpty() }
        }
    }
}

android {
    namespace = "ca.papemosque.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "ca.papemosque.app"
        // Android 7.0. Decided for the first Play release; Flutter 3.38's default too.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadKey != null) {
            create("upload") {
                storeFile = rootProject.file(uploadKey.getValue("storeFile"))
                storePassword = uploadKey.getValue("storePassword")
                keyAlias = uploadKey.getValue("keyAlias")
                keyPassword = uploadKey.getValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (uploadKey != null) "upload" else "debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // JVM tests of the widget's logic (src/test): ./gradlew :app:testDebugUnitTest.
    // org.json because Android's own copy is a stub off the device.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
