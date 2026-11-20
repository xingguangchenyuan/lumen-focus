import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Only an explicit opt-in may use the standard Android test identity. A formal
// release never falls back to it, including direct/abbreviated Gradle tasks.
// Dart's Windows Platform.environment uppercases keys. Read the explicit CLI
// opt-in first, then the raw process environment (both case spellings), instead
// of relying on Gradle's case-sensitive ORG_GRADLE_PROJECT suffix mapping.
val testSigningSetting = gradle.startParameter.projectProperties["allowTestSigning"]
    ?: gradle.startParameter.projectProperties["ALLOWTESTSIGNING"]
    ?: System.getenv("ORG_GRADLE_PROJECT_allowTestSigning")
    ?: System.getenv("ORG_GRADLE_PROJECT_ALLOWTESTSIGNING")
    ?: providers.gradleProperty("allowTestSigning").orNull
    ?: providers.gradleProperty("ALLOWTESTSIGNING").orNull
if (testSigningSetting != null && testSigningSetting !in setOf("true", "false")) {
    throw GradleException("allowTestSigning must be the explicit value true or false.")
}
val helperBuildMode = System.getenv("LUMEN_BUILD_MODE")
if (helperBuildMode == "release" && testSigningSetting == "true") {
    throw GradleException("Formal release mode cannot enable test signing.")
}
if (helperBuildMode == "test" && testSigningSetting != "true") {
    throw GradleException("Explicit test mode requires allowTestSigning=true.")
}
val allowTestSigning = testSigningSetting == "true"
val signingPropertiesPath = providers.gradleProperty("releaseSigningProperties").orNull
    ?: System.getenv("LUMEN_RELEASE_SIGNING_PROPERTIES")?.takeIf { it.isNotEmpty() }
    ?: "key.properties"
val signingPropertiesFile = rootProject.file(signingPropertiesPath)
val signingProperties = Properties().apply {
    if (!allowTestSigning && signingPropertiesFile.isFile) {
        try {
            signingPropertiesFile.inputStream().use { load(it) }
        } catch (_: Exception) {
            throw GradleException("The selected production signing properties file is unreadable.")
        }
    }
}
fun signingValue(environmentName: String, propertyName: String): String? {
    if (allowTestSigning) return null
    val supplied = System.getenv(environmentName) ?: signingProperties.getProperty(propertyName)
    return supplied?.takeIf { it.isNotEmpty() }
}

val environmentStoreFile = System.getenv("LUMEN_RELEASE_STORE_FILE")?.takeIf { it.isNotEmpty() }
val productionStorePath = signingValue("LUMEN_RELEASE_STORE_FILE", "storeFile")
val productionStoreFile: File? = productionStorePath?.let { path ->
    val supplied = File(path)
    if (supplied.isAbsolute) supplied else File(
        if (environmentStoreFile != null) rootProject.projectDir else signingPropertiesFile.parentFile,
        path,
    )
}
val productionStorePassword = signingValue("LUMEN_RELEASE_STORE_PASSWORD", "storePassword")
val productionKeyAlias = signingValue("LUMEN_RELEASE_KEY_ALIAS", "keyAlias")
val productionKeyPassword = signingValue("LUMEN_RELEASE_KEY_PASSWORD", "keyPassword")
val productionFieldsComplete = productionStoreFile != null &&
    productionStorePassword != null && productionKeyAlias != null && productionKeyPassword != null
var productionSigningValidated = false

fun requireProductionSigning() {
    if (productionSigningValidated) return
    if (!productionFieldsComplete || productionStoreFile?.isFile != true) {
        throw GradleException(
            "Formal release requires a user-supplied production signing store, store password, " +
                "key alias and key password. Supply LUMEN_RELEASE_* or the selected key.properties. " +
                "For an explicit optimized TEST APK only, opt in with -PallowTestSigning=true.",
        )
    }
    val validator = rootProject.file("signing/ValidateProductionSigning.java")
    val javaExecutable = File(System.getProperty("java.home"), "bin/java" +
        if (System.getProperty("os.name").startsWith("Windows", true)) ".exe" else "")
    try {
        val command = ProcessBuilder(
            javaExecutable.absolutePath, validator.absolutePath,
            "--properties", signingPropertiesFile.absolutePath,
        ).directory(rootProject.projectDir)
        // Normalize the explicitly supplied path before running from a mirror.
        command.environment()["LUMEN_RELEASE_STORE_FILE"] = productionStoreFile!!.absolutePath
        val validation = command.start()
        validation.inputStream.bufferedReader().use { it.readText() }
        validation.errorStream.bufferedReader().use { it.readText() }
        if (validation.waitFor() != 0) {
            throw GradleException("Production signing validation failed. Check the supplied store and credentials; an Android debug identity is not accepted.")
        }
        productionSigningValidated = true
    } catch (_: Exception) {
        // Do not forward exception causes, process output or credential values.
        throw GradleException("Production signing validation failed. Check the supplied store and credentials; an Android debug identity is not accepted.")
    }
}

val requestedTasks = gradle.startParameter.taskNames.map { it.substringAfterLast(':').lowercase() }
val aggregateArtifactTasks = setOf("assemble", "build", "bundle", "install", "publish", "buildneeded", "builddependents")
val requestsRelease = requestedTasks.any { "release" in it || it in aggregateArtifactTasks }
val requestsReleaseBundle = requestedTasks.any { ("release" in it && "bundle" in it) || it == "bundle" }
if (allowTestSigning && requestsReleaseBundle) {
    throw GradleException("AAB output requires production signing. Test signing is allowed only for an explicit APK.")
}
if (requestsRelease && !allowTestSigning) requireProductionSigning()
val applicationProject = project
gradle.taskGraph.whenReady {
    val releaseTasks = allTasks.filter { it.project == applicationProject && it.name.contains("release", true) }
    if (allowTestSigning && releaseTasks.any {
        it.name.equals("bundleRelease", true) || it.name.endsWith("ReleaseBundle", true)
    }) {
        throw GradleException("AAB output requires production signing. Test signing is APK-only.")
    }
    if (releaseTasks.isNotEmpty() && !allowTestSigning) requireProductionSigning()
}

android {
    namespace = "app.lumenfocus.lumen_focus"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "app.lumenfocus.lumen_focus"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["buildDistribution"] = "debug"
    }

    signingConfigs {
        if (allowTestSigning) {
            create("optimizedTest") {
                val testIdentity = getByName("debug")
                storeFile = testIdentity.storeFile
                storePassword = testIdentity.storePassword
                keyAlias = testIdentity.keyAlias
                keyPassword = testIdentity.keyPassword
                storeType = testIdentity.storeType
            }
        }
        if (!allowTestSigning && productionFieldsComplete) {
            create("production") {
                storeFile = productionStoreFile
                storePassword = productionStorePassword
                keyAlias = productionKeyAlias
                keyPassword = productionKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("debug")
            versionNameSuffix = "-debug"
            manifestPlaceholders["buildDistribution"] = "debug"
        }
        release {
            isDebuggable = false
            signingConfig = if (allowTestSigning) signingConfigs.getByName("optimizedTest")
                else signingConfigs.findByName("production")
            versionNameSuffix = if (allowTestSigning) "-test" else ""
            manifestPlaceholders["buildDistribution"] = if (allowTestSigning) "optimized-test" else "production"
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
