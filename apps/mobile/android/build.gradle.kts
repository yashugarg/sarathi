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
}
// Some plugins (flutter_pcm_sound) compile against an old SDK, but their androidx
// dependencies need a newer one, which breaks checkReleaseAarMetadata. Build every
// library module against the app's compileSdk. Registered before evaluationDependsOn
// so the hook is in place before the plugin projects evaluate.
subprojects {
    afterEvaluate {
        val appCompileSdk =
            project(":app").extensions.getByType<com.android.build.api.dsl.ApplicationExtension>().compileSdk
        extensions.findByType<com.android.build.api.dsl.LibraryExtension>()?.compileSdk = appCompileSdk
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
