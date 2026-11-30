plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.lidia.labflow_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = JavaVersion.VERSION_17.toString() }

    defaultConfig {
        manifestPlaceholders["appLabel"] = "LIDIA LabFlow"
        applicationId = "com.lidia.labflow_mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
            if (providers.gradleProperty("tt04Acceptance").orNull == "true") {
                manifestPlaceholders["appLabel"] = "TT-04 QA"
                applicationIdSuffix = ".tt04qa"
                versionNameSuffix = "-tt04qa"
            } else if (providers.gradleProperty("hu25Acceptance").orNull == "true") {
                manifestPlaceholders["appLabel"] = "LIDIA QA"
                applicationIdSuffix = ".hu25qa"
                versionNameSuffix = "-hu25qa"
            }
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

flutter { source = "../.." }
