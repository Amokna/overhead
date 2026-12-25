plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.overhead.tracker"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.overhead.tracker"
        minSdk = 26
        targetSdk = 36
        versionCode = 3
        versionName = "1.5"
    }
    // A shared key, so every build can be installed over the last one. It is public on purpose and
    // proves nothing about who made an APK: only install files from people you trust.
    signingConfigs {
        create("sideload") {
            storeFile = rootProject.file("sideload.keystore")
            storePassword = "android"; keyAlias = "sideload"; keyPassword = "android"
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.getByName("sideload")
        }
        debug { signingConfig = signingConfigs.getByName("sideload") }
    }
    // Both apps use the same data files and font.
    sourceSets["main"].assets.srcDir(rootProject.file("../Overhead/Resources"))
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    // Played straight from the APK, which needs it stored as it is.
    androidResources { noCompress += "flac" }
    buildFeatures { compose = true }
    testOptions { unitTests { isIncludeAndroidResources = true; all { t -> t.maxHeapSize = "2g"; t.systemProperty("pictures", rootProject.file("pictures").path); System.getenv("ROBOLECTRIC_REPO")?.let { t.systemProperty("robolectric.dependency.repo.url", it) } } } }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.10.01"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
}
