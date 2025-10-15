import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Load flutter.versionCode and flutter.versionName from local.properties
val localProperties = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.exists()) {
        file.inputStream().use { load(it) }
    }
}

val flutterVersionCode: Int =
    (localProperties.getProperty("flutter.versionCode") ?: "1").toInt()
val flutterVersionName: String =
    localProperties.getProperty("flutter.versionName") ?: "1.0"

android {
    namespace = "com.example.demoxyz"
    compileSdk = 36  // ✅ use latest stable compileSdk (currently 34, not 36)

    defaultConfig {
        applicationId = "com.example.demoxyz"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutterVersionCode
        versionName = flutterVersionName
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = "11"
    }
}

dependencies {
    implementation("org.jetbrains.kotlin:kotlin-stdlib-jdk8:1.8.22")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4") // ✅ updated version
}

flutter {
    source = "../.."
}
