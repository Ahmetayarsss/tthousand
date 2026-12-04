// Thousand (Flutter). Paket adı ve imza eski (React Native) uygulamayla aynı: yeni APK telefondakinin üstüne kurulur,
// ilerleme (SQLite/ExpoSQLiteStorage) kalır. Sürüm kodu hiç küçülmemeli: CI'da --build-number=1000+GITHUB_RUN_NUMBER.
// İmza: IMZA_DOSYASI (PKCS12, takma adı "thousand") ve IMZA_PAROLA ortam değişkenleri varsa onlarla, yoksa hata
// ayıklama anahtarıyla (yalnız deneme; o APK telefondakinin üstüne kurulmaz).
plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.ahmetayarsss.thousand"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.ahmetayarsss.thousand"
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val imzaDosyasi = System.getenv("IMZA_DOSYASI")
    val imzaParola = System.getenv("IMZA_PAROLA")
    val imzaVar = !imzaDosyasi.isNullOrBlank() && !imzaParola.isNullOrBlank()
    signingConfigs {
        if (imzaVar) {
            create("yayin") {
                storeFile = file(imzaDosyasi!!)
                storeType = "PKCS12"
                storePassword = imzaParola
                keyAlias = "thousand"
                keyPassword = imzaParola
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (imzaVar) "yayin" else "debug")
            // WorkManager'ın veritabanı ve arka plan işlerimiz sınıf adıyla kurulur: küçültmede atılmasın.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    // Yayın derlemesindeki zorunlu lint denetimi (lintVitalAnalyzeRelease) lint aracının kendi hatasıyla çöküyor
    // ("Unexpected failure during lint analysis"); derlemeyi durdurmasın.
    lint {
        checkReleaseBuilds = false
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
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.media:media:1.7.0")          // MediaSession, kilit ekranı / kulaklık düğmeleri
    // Arka planda kontrol ve zamanlı hatırlatmalar (2.9.1 yayın derlemesinde açılışta çöküyordu; proguard-rules.pro).
    implementation("androidx.work:work-runtime:2.11.2")
}
