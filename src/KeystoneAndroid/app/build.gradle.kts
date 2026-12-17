plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

android {
    namespace = "ch.keystone.phone"
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    defaultConfig {
        applicationId = "ch.keystone.phone"
        minSdk = 30
        targetSdk = 36
        versionCode = providers.gradleProperty("build").orNull?.toInt() ?: 1
        versionName = "0.1.0"
    }
    androidResources { localeFilters += listOf("en", "de") }
    buildFeatures { compose = true; buildConfig = true }
    buildTypes {
        debug { buildConfigField("boolean", "TEST_PAIRING", "true") }
        release {
            // `-PtestPairing`: the shrunk app with the pairing the emulator needs (DebugPairing.kt). build.sh never sets it.
            buildConfigField("boolean", "TEST_PAIRING", "${providers.gradleProperty("testPairing").isPresent}")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            // Installed by hand, not from a store: signed with the key of whoever builds it.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    lint { abortOnError = true; disable += setOf("GradleDependency", "OldTargetApi", "AndroidGradlePluginVersion", "NewerVersionAvailable") }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.10.0")
    implementation("androidx.camera:camera-camera2:1.7.0")
    implementation("androidx.camera:camera-lifecycle:1.7.0")
    implementation("androidx.camera:camera-view:1.7.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
    implementation("com.google.zxing:core:3.5.4")
    testImplementation("junit:junit:4.13.2")
}
