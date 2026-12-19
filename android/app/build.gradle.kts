// App de Android de Serie JB (Trabajo) (mismo código Flutter que la de Windows).
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// FIRMA FIJA: Android solo deja instalar una versión nueva ENCIMA de la anterior (sin desinstalar y sin
// perder los datos del celular) si las dos están firmadas con la misma clave. Se usa una clave de
// depuración estándar (contraseña pública «android»), guardada en este repositorio
// (android/app/firma-seriejb.jks + android/firma.properties) por decisión del dueño: app personal, sin
// secretos. NO cambiar ni borrar esos archivos: con otra clave habría que desinstalar la app del celular.
val firma = Properties().apply {
    val f = rootProject.file("firma.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hayFirmaFija = firma.getProperty("storeFile") != null

android {
    namespace = "com.boccanera.seriejb"
    // (flutter_local_notifications del Calendario pide un Android SDK nuevo para compilar)
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // (flutter_local_notifications del Calendario usa fechas de Java 8+ también en Android viejos)
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.boccanera.seriejb"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hayFirmaFija) {
            create("fija") {
                storeFile = file(firma.getProperty("storeFile"))
                storePassword = firma.getProperty("storePassword")
                keyAlias = firma.getProperty("keyAlias")
                keyPassword = firma.getProperty("keyPassword")
            }
        }
    }

    // Solo celulares ARM (todos los Android de verdad): se descarta la carpeta x86_64 que trae un
    // plugin sin el motor de Flutter (en un emulador x86 la app no arrancaría igual).
    packaging {
        jniLibs {
            excludes += setOf("lib/x86_64/**", "lib/x86/**")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hayFirmaFija) "fija" else "debug")
            isMinifyEnabled = false
            isShrinkResources = false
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // (Calendario: notificación fija y permisos: NotificationCompat, ServiceCompat, ActivityCompat)
    implementation("androidx.core:core-ktx:1.13.1")
}
