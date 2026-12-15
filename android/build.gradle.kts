allprojects {
    repositories {
        // Release runners share GitHub's IPs, and Maven Central rate-limits
        // them with HTTP 429 (this hit `flutter_secure_storage`'s
        // tink-android dependency). Prefer the same mirrors the CI init
        // script uses before falling back to the public repositories. Local
        // builds do not set CI and keep resolving directly.
        if (System.getenv("CI") != null) {
            maven { url = uri("https://maven.aliyun.com/repository/public") }
            maven {
                url = uri("https://maven-central.storage-download.googleapis.com/maven2/")
            }
        }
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
