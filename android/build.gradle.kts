// Файл: android/build.gradle.kts

// ✅ ДОБАВЛЕНО: Блок для настройки самой системы сборки Gradle
buildscript {
    val kotlinVersion by extra("1.9.23") // Убедитесь, что версия Kotlin актуальна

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

// Этот блок из вашего файла
allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Этот блок из вашего файла (настройка папки build)
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)


// ✅ ОБЪЕДИНЕННЫЙ БЛОК: Совмещаем ваши настройки и мои исправления
subprojects {
    // Ваша настройка для папок плагинов
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    
    // Ваша настройка зависимости
    project.evaluationDependsOn(":app")

    // ✅ ДОБАВЛЕНО: Принудительная установка Java 17 для всех плагинов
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

// Этот блок из вашего файла (задача clean)
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}