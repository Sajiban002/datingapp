import org.gradle.api.tasks.Delete
import java.util.Properties

buildscript {
    val kotlinVersion by extra("1.9.23")

    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath("com.android.tools.build:gradle:8.2.0")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
        classpath("com.google.gms:google-services:4.4.2")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    afterEvaluate {
        if (project.hasProperty("android")) {
            val androidExt = project.extensions.findByName("android")
            if (androidExt is com.android.build.gradle.BaseExtension) {
                androidExt.compileOptions.sourceCompatibility = JavaVersion.VERSION_17
                androidExt.compileOptions.targetCompatibility = JavaVersion.VERSION_17
                // Фикс AGP 8: старые плагины (напр. flutter_windowmanager) не
                // задают namespace — подставляем group модуля или запасное имя.
                if (androidExt.namespace == null) {
                    val grp = project.group.toString()
                    androidExt.namespace =
                        if (grp.isNotBlank()) grp
                        else "com.fix." + project.name.replace("-", "_")
                }
                // Старые плагины не задают compileSdk → AGP падает на Java 9+.
                // Принудительно компилируем плагины (не :app) против SDK 35.
                if (project.name != "app") {
                    androidExt.compileSdkVersion(35)
                }
            }
        }

        tasks.withType<JavaCompile>().configureEach {
            sourceCompatibility = "17"
            targetCompatibility = "17"
        }

        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
            kotlinOptions {
                jvmTarget = "17"
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}