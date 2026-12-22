import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services") version "4.3.3" apply false
}

// The flat app (--dart-define=APP_STYLE=flat) is a second app: its own id and name, so it
// installs next to Party Games. Flutter hands the dart-defines to Gradle base64-encoded.
val dartDefines: List<String> = (project.findProperty("dart-defines") as String?)
    ?.split(",")
    ?.map { String(Base64.getDecoder().decode(it)) }
    ?: emptyList()
val flatApp = dartDefines.contains("APP_STYLE=flat")
val googleMobileAdsAppId = dartDefines
    .firstOrNull { it.startsWith("ADMOB_APP_ID=") }
    ?.substringAfter("=")
    ?.takeIf { it.isNotBlank() }
    ?: ""

if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
}

// Release signing key (android/key.properties + upload-keystore.jks, never committed).
// Without them (e.g. a CI build) release builds fall back to the debug key.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.shubhamgupta.partygames"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }

    defaultConfig {
        applicationId = if (flatApp) "com.shubhamgupta.partygames.flat" else "com.shubhamgupta.partygames"
        manifestPlaceholders["appLabel"] = if (flatApp) "RivalRooms flat" else "RivalRooms"
        manifestPlaceholders["googleMobileAdsAppId"] = googleMobileAdsAppId
        manifestPlaceholders["googleMobileAdsEnabled"] = googleMobileAdsAppId.isNotEmpty().toString()
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyProps.isNotEmpty()) {
            create("release") {
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // R8: shrink and optimise the release build. proguard-rules.pro keeps the
            // Flutter engine, plugins, ads/Play services and the app's own channels, which
            // are reached by reflection or from native code and must not be stripped.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Required by the Unity LevelPlay (ironSource) SDK, see the unity_levelplay_mediation README.
    implementation("com.google.android.gms:play-services-appset:16.0.2")
    implementation("com.google.android.gms:play-services-ads-identifier:18.0.1")
    // LevelPlay Unity Ads network (adapter 5.17.0 bundles unity-ads 4.22.0).
    implementation("com.unity3d.ads-mediation:unityads-adapter:5.17.0")
    // enableEdgeToEdge() for MainActivity (FlutterFragmentActivity is a ComponentActivity).
    implementation("androidx.activity:activity-ktx:1.10.1")
}
