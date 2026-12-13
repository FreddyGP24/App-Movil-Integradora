plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val tt04Acceptance = providers.gradleProperty("tt04Acceptance").orNull == "true"
val hu25Acceptance = providers.gradleProperty("hu25Acceptance").orNull == "true"

if (!tt04Acceptance && !hu25Acceptance && file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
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
            if (tt04Acceptance) {
                manifestPlaceholders["appLabel"] = "TT-04 QA"
                applicationIdSuffix = ".tt04qa"
                versionNameSuffix = "-tt04qa"
            } else if (hu25Acceptance) {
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

dependencies {
    implementation("com.google.firebase:firebase-messaging:25.0.1")
}

flutter { source = "../.." }
