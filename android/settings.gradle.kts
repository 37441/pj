pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        val flutterSdkPath = properties.getProperty("flutter.sdk")
        require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
        flutterSdkPath
    }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        // 国内镜像在前，mavenCentral 放最后：GitHub Actions 上 mavenCentral 经常 429。
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/public") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    // AGP 8.3.x + Gradle 8.6 是 Flutter 3.24 上被验证过最稳的组合。
    id("com.android.application") version "8.3.2" apply false
    // Kotlin 必须 >= 2.1.10：shared_preferences_android 2.4.7 是用 2.1.10 编的，
    // 用 1.8/1.9 会报 "Module was compiled with an incompatible version of Kotlin"。
    id("org.jetbrains.kotlin.android") version "2.1.10" apply false
}

include(":app")
