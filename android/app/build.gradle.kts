import java.util.Properties


plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.prismmusic.prism_music"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    lint {
        disable.add("EasterEgg")
        abortOnError = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }



    defaultConfig {
        // Prism Music - Privacy-first music streaming app
        applicationId = "com.prismmusic.app"
        // Minimum SDK 24 for proper audio/permission handling
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode ?: 1
        versionName = flutter.versionName
    }

    val compressJniLibs = project.hasProperty("compressJniLibs") &&
        project.property("compressJniLibs") == "true"

    packaging {
        jniLibs {
            useLegacyPackaging = compressJniLibs
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                storeFile = file(requireNotNull(keystoreProperties.getProperty("storeFile")) { "Missing storeFile in key.properties" })
                storePassword = requireNotNull(keystoreProperties.getProperty("storePassword")) { "Missing storePassword in key.properties" }
                keyAlias = requireNotNull(keystoreProperties.getProperty("keyAlias")) { "Missing keyAlias in key.properties" }
                keyPassword = requireNotNull(keystoreProperties.getProperty("keyPassword")) { "Missing keyPassword in key.properties" }
            }
        }
    }

    val allowDebugSigning = project.hasProperty("debugSigning") && project.property("debugSigning") == "true"

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Require production key.properties for signed release builds.
            // Debug key signing is never used implicitly for release builds;
            // it requires explicit -PdebugSigning=true for local/CI test builds.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else if (allowDebugSigning) {
                signingConfigs.getByName("debug")
            } else {
                null
            }
        }
    }
}

flutter {
    source = "../.."
}
