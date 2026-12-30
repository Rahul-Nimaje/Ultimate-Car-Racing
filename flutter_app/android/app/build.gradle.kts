import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.ultimate_racing"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Can never change once the game is in a shop. supabase/functions/race-invite/invite.ts names it too.
        applicationId = "com.shiftline.racing"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    packaging {
        // Compressed libraries make the download far smaller; Android unpacks them on install.
        jniLibs.useLegacyPackaging = true
    }

    androidResources {
        // Android skips dot-folders by default, but the game needs its .godot folder.
        ignoreAssetsPattern = "!.svn:!.git:!.gitignore:!.ds_store:!*.scc:!CVS:!thumbs.db:!picasa.ini:!*~"
    }

    // The same key on every computer, so a new demo installs over the old one. Kept out of git.
    val demoKey = rootProject.file("demo.keystore")
    if (demoKey.exists()) {
        signingConfigs.getByName("debug").storeFile = demoKey
    }

    // The key for shops; see docs/release.md. Without it, the build is signed for testing only.
    val shopKey = rootProject.file("key.properties")
    if (shopKey.exists()) {
        val key = Properties().apply { shopKey.inputStream().use(::load) }
        signingConfigs.create("shop") {
            storeFile = rootProject.file(key.getProperty("storeFile"))
            storePassword = key.getProperty("storePassword")
            keyAlias = key.getProperty("keyAlias")
            keyPassword = key.getProperty("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (shopKey.exists()) "shop" else "debug")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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

dependencies {
    // Keep in step with the editor version in tools/setup.sh.
    implementation("org.godotengine:godot:4.8.0.stable")
}
