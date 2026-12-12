import com.android.build.api.dsl.ApplicationExtension
import com.android.build.api.variant.LibraryAndroidComponentsExtension
import groovy.lang.Closure
import javax.inject.Inject
import org.gradle.process.ExecOperations
import org.gradle.process.ExecResult
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

plugins {
    id("com.android.application") apply false
    id("org.jetbrains.kotlin.android") apply false
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // file_picker 11.0.3 skips its Kotlin plugin on AGP 9, even in legacy Kotlin mode.
    if (name == "file_picker" && providers.gradleProperty("android.builtInKotlin").orNull == "false") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
            tasks.withType<KotlinCompile>().configureEach {
                compilerOptions.jvmTarget.set(JvmTarget.JVM_17)
            }
        }
    }

    // Both native libraries pin API 31, below the API required by the resolved AndroidX graph.
    if (name == "super_native_extensions" || name == "irondash_engine_context") {
        pluginManager.withPlugin("com.android.library") {
            extensions.getByType<LibraryAndroidComponentsExtension>().finalizeDsl { library ->
                library.compileSdk = rootProject.project(":app").extensions.getByType<ApplicationExtension>().compileSdk
            }
        }

        // The bundled CargoKit invokes the Project.exec method removed in Gradle 9.
        val cargoProject = this
        val execOperations = objects.newInstance<CargoKitServices>().execOperations
        extra["exec"] = object : Closure<ExecResult>(cargoProject) {
            fun doCall(configure: Closure<*>): ExecResult =
                execOperations.exec { cargoProject.configure(this, configure) }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

abstract class CargoKitServices {
    @get:Inject
    abstract val execOperations: ExecOperations
}
