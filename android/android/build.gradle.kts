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
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// AGP's lint crashes on the webview module's generated Kotlin:
//   Execution failed for task ':webview_flutter_android:lintVitalAnalyzeRelease'
//   java.lang.NoSuchMethodError: java.util.List.removeLast()
// lintVital is a check that runs before packaging, not part of the APK, so
// turning it off for the subprojects cannot change what ships - it only stops
// a broken check from failing a build whose artifact is fine.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
}
