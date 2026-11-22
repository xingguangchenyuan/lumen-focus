param(
    [ValidateSet('debug', 'test', 'release')][string]$Mode = 'release',
    [ValidateSet('apk', 'aab')][string]$Artifact = 'apk',
    [string]$SigningProperties = '',
    # Extra compile-time constants, for example UPDATE_BASE_URL=https://example.com/lumen
    [string[]]$DartDefines = @(),
    [string]$FlutterRoot = 'D:\dev\flutter',
    [string]$AndroidSdk = 'D:\Android\Sdk',
    [string]$JdkRoot = 'D:\dev\jdk21',
    [string]$PubCache = 'D:\dev\cache\pub',
    [string]$CMakeRoot = 'D:\Visual Studio\VS\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake',
    [string]$NinjaDirectory = 'D:\Visual Studio\VS\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja'
)

# This script may be invoked with & inside an existing PowerShell process.
# Save presence as well as value so an initially absent variable is removed,
# rather than leaking a test-signing opt-in into a later direct Gradle build.
$modifiedEnvironmentNames = @(
    'LUMEN_BUILD_MODE', 'ORG_GRADLE_PROJECT_allowTestSigning',
    'LUMEN_RELEASE_STORE_FILE', 'LUMEN_RELEASE_SIGNING_PROPERTIES',
    'ORG_GRADLE_PROJECT_releaseSigningProperties',
    'JAVA_HOME', 'ANDROID_HOME', 'PUB_CACHE', 'PATH',
    'HTTP_PROXY', 'HTTPS_PROXY', 'NO_PROXY', 'JAVA_TOOL_OPTIONS'
)
$environmentSnapshot = @{}
foreach ($name in $modifiedEnvironmentNames) {
    $environmentSnapshot[$name] = @{
        Present = Test-Path -LiteralPath ('Env:' + $name)
        Value = [Environment]::GetEnvironmentVariable($name, 'Process')
    }
}
$originalErrorActionPreference = $ErrorActionPreference
$locationPushed = $false
try {
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$androidProject = Join-Path $project 'android'
if ($Artifact -eq 'aab' -and $Mode -ne 'release') {
    throw 'AAB output requires formal release signing. Explicit test artifacts are APK-only.'
}
# Override inherited opt-ins. Only this invocation's -Mode test can choose a
# standard Android test identity; the formal release path cannot inherit one.
$env:LUMEN_BUILD_MODE = $Mode
$env:ORG_GRADLE_PROJECT_allowTestSigning = if ($Mode -eq 'test') { 'true' } else { 'false' }
$propertiesInput = if ($SigningProperties) { $SigningProperties }
    elseif ($env:LUMEN_RELEASE_SIGNING_PROPERTIES) { $env:LUMEN_RELEASE_SIGNING_PROPERTIES }
    else { Join-Path $androidProject 'key.properties' }
$signingPropertiesPath = if ([IO.Path]::IsPathRooted($propertiesInput)) {
    [IO.Path]::GetFullPath($propertiesInput)
} else { [IO.Path]::GetFullPath((Join-Path $androidProject $propertiesInput)) }
$signingStorePath = $null
if ($Mode -eq 'release') {
    $java = Join-Path $JdkRoot 'bin/java.exe'
    if (-not (Test-Path -LiteralPath $java)) { throw 'A JDK is required to validate formal release signing.' }
    if ($env:LUMEN_RELEASE_STORE_FILE -and -not [IO.Path]::IsPathRooted($env:LUMEN_RELEASE_STORE_FILE)) {
        $env:LUMEN_RELEASE_STORE_FILE = [IO.Path]::GetFullPath((Join-Path $androidProject $env:LUMEN_RELEASE_STORE_FILE))
    }
    # Java Properties handles escapes/continuations identically in script and
    # Gradle validation. No password or key alias is put on a command line.
    $validationOutput = @(& $java (Join-Path $androidProject 'signing/ValidateProductionSigning.java') --properties $signingPropertiesPath)
    if ($LASTEXITCODE -ne 0) {
        throw 'Formal release blocked: valid user-supplied signing material is required. No test-signing fallback was used.'
    }
    $resolvedStore = @($validationOutput | Where-Object { $_ -is [string] -and $_.StartsWith('storeFile=') })
    if ($resolvedStore.Count -ne 1) { throw 'Production signing validation returned no usable store path.' }
    $signingStorePath = $resolvedStore[0].Substring('storeFile='.Length)
    $env:LUMEN_RELEASE_STORE_FILE = $signingStorePath
    $env:LUMEN_RELEASE_SIGNING_PROPERTIES = $signingPropertiesPath
    $env:ORG_GRADLE_PROJECT_releaseSigningProperties = $signingPropertiesPath
}

$flutter = Join-Path $FlutterRoot 'bin/flutter.bat'
foreach ($required in @($flutter, (Join-Path $JdkRoot 'bin/java.exe'), $AndroidSdk)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "Build dependency not found: $required" }
}
$buildProject = $project
if ($project -match '[^\x00-\x7F]') {
    $rootHash = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($project))).Substring(0, 12).ToLowerInvariant()
    $stagingBase = [IO.Path]::GetFullPath((Join-Path (Split-Path $FlutterRoot -Parent) 'build-work'))
    $buildProject = [IO.Path]::GetFullPath((Join-Path $stagingBase ('lumen_focus_' + $rootHash)))
    if ($buildProject -match '[^\x00-\x7F]' -or -not $buildProject.StartsWith($stagingBase + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'The staging path must be an owned ASCII child directory.'
    }
    $owner = Join-Path $buildProject '.lumen-build-owner'
    if (Test-Path -LiteralPath $owner) {
        if (-not [string]::Equals((Get-Content -LiteralPath $owner -Raw).Trim(), $project, [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Refusing to reuse a staging directory owned by another project.'
        }
    } elseif ((Test-Path -LiteralPath $buildProject) -and @(Get-ChildItem -LiteralPath $buildProject -Force).Count -gt 0) {
        throw 'Refusing to synchronize an unowned non-empty staging directory.'
    }
    New-Item -ItemType Directory -Force -Path $buildProject | Out-Null
    Set-Content -LiteralPath $owner -Value $project -Encoding utf8
    Write-Output ('Build source mirrored to owned ASCII directory: ' + $buildProject)
    # /MIR removes stale source only in the checked, owned child above. Never
    # mirror signing stores or credentials into this separate build directory.
    $excludeFiles = @('.flutter-plugins-dependencies', '.lumen-build-owner', 'key.properties', 'signing.properties', 'release-signing.properties', '*.keystore', '*.jks', '*.p12', '*.pfx', '*.pem', '.env', '.env.*', $signingPropertiesPath)
    if ($signingStorePath) { $excludeFiles += $signingStorePath }
    & robocopy.exe $project $buildProject /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP /XD .git .dart_tool build .idea .gradle .cxx .dsh-vision-router artifacts /XF @excludeFiles
    if ($LASTEXITCODE -ge 8) { throw ('Source synchronization failed: ' + $LASTEXITCODE) }
}
$env:JAVA_HOME = $JdkRoot
$env:ANDROID_HOME = $AndroidSdk
$env:PUB_CACHE = $PubCache
if (Test-Path -LiteralPath (Join-Path $CMakeRoot 'bin/cmake.exe')) {
    $env:PATH = (Join-Path $CMakeRoot 'bin') + ';' + $NinjaDirectory + ';' + $env:PATH
    $propertiesPath = Join-Path $buildProject 'android/local.properties'
    $properties = if (Test-Path -LiteralPath $propertiesPath) { Get-Content -LiteralPath $propertiesPath -Raw } else { '' }
    $cmakeLine = 'cmake.dir=' + ($CMakeRoot -replace '\\', '/')
    if ($properties -match '(?m)^cmake\.dir=.*$') {
        $properties = [regex]::Replace($properties, '(?m)^cmake\.dir=.*$', $cmakeLine)
    } else { $properties = $properties.TrimEnd() + "`n" + $cmakeLine + "`n" }
    Set-Content -LiteralPath $propertiesPath -Value $properties -Encoding utf8
}

# Build downloads follow the already enabled Windows proxy only in this process.
# Signing credentials must use LUMEN_RELEASE_* or the selected properties file,
# never JAVA_TOOL_OPTIONS, Gradle command-line properties, or printed arguments.
$proxy = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
if ($proxy.ProxyEnable -eq 1 -and $proxy.ProxyServer -match '^[\w.\-]+:\d+$') {
    $env:HTTP_PROXY = 'http://' + $proxy.ProxyServer
    $env:HTTPS_PROXY = $env:HTTP_PROXY
    $env:NO_PROXY = 'localhost,127.0.0.1'
    $proxyAddress = [uri]$env:HTTP_PROXY
    $javaProxy = '-Dhttp.proxyHost={0} -Dhttp.proxyPort={1} -Dhttps.proxyHost={0} -Dhttps.proxyPort={1} -Dhttp.nonProxyHosts=localhost|127.*' -f $proxyAddress.Host, $proxyAddress.Port
    $env:JAVA_TOOL_OPTIONS = (($env:JAVA_TOOL_OPTIONS ?? '') + ' ' + $javaProxy).Trim()
}

$flutterMode = if ($Mode -eq 'debug') { 'debug' } else { 'release' }
$distribution = if ($Mode -eq 'test') { 'optimized-test' } elseif ($Mode -eq 'debug') { 'debug' } else { 'production' }
# Compile-time constants such as UPDATE_BASE_URL must reach the build that ships,
# so they are passed on the same command line as the mode.
$defineArguments = @()
foreach ($define in $DartDefines) {
    if ([string]::IsNullOrWhiteSpace($define)) { continue }
    if ($define -notmatch '^[A-Za-z_][A-Za-z0-9_]*=') {
        throw ('Dart define must look like NAME=value: ' + $define)
    }
    $defineArguments += ('--dart-define=' + $define)
}
Push-Location $buildProject
$locationPushed = $true
    & $flutter pub get
    if ($LASTEXITCODE -ne 0) { throw ('Flutter dependency resolution failed (exit code ' + $LASTEXITCODE + ').') }
    if ($Artifact -eq 'aab') {
        & $flutter build appbundle --release --no-pub @defineArguments
    } else {
        & $flutter build apk "--$flutterMode" --no-pub @defineArguments
    }
    if ($LASTEXITCODE -ne 0) { throw ('Flutter ' + $Artifact + ' build failed (exit code ' + $LASTEXITCODE + ').') }
    $extension = if ($Artifact -eq 'aab') { 'aab' } else { 'apk' }
    $relativeOutput = if ($Artifact -eq 'aab') { 'build/app/outputs/bundle/release' } else { 'build/app/outputs/flutter-apk' }
    $source = Join-Path $buildProject ($relativeOutput + '/app-' + $flutterMode + '.' + $extension)
    $output = Join-Path $project $relativeOutput
    New-Item -ItemType Directory -Force -Path $output | Out-Null
    $artifactName = 'app-' + $Mode + '.' + $extension
    $destination = Join-Path $output $artifactName
    if (-not [string]::Equals([IO.Path]::GetFullPath($source), [IO.Path]::GetFullPath($destination), [StringComparison]::OrdinalIgnoreCase)) {
        Copy-Item -LiteralPath $source -Destination $destination -Force
    }
    $versionMatch = [regex]::Match((Get-Content -LiteralPath (Join-Path $buildProject 'pubspec.yaml') -Raw), '(?m)^version:\s*(\S+)')
    $metadata = [ordered]@{
        format = 'lumen-focus-build/v1'
        sourceVersion = $versionMatch.Groups[1].Value
        requestedMode = $Mode
        flutterBuildMode = $flutterMode
        distribution = $distribution
        artifact = $artifactName
        signingIdentity = if ($Mode -eq 'release') { 'user-supplied-production' } else { 'android-debug-test-key' }
        explicitTestSigning = $Mode -eq 'test'
        formalSigningValidated = $Mode -eq 'release'
        bytes = (Get-Item -LiteralPath $destination).Length
        sha256 = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $metadata | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath ($destination + '.metadata.json') -Encoding utf8
    Write-Output ($distribution + ' artifact copied to: ' + $destination)
} finally {
    try {
        if ($locationPushed) { Pop-Location }
    } finally {
        try {
            foreach ($name in $modifiedEnvironmentNames) {
                $previous = $environmentSnapshot[$name]
                if ($previous.Present) {
                    [Environment]::SetEnvironmentVariable($name, [string]$previous.Value, 'Process')
                } else {
                    Remove-Item -LiteralPath ('Env:' + $name) -ErrorAction SilentlyContinue
                }
            }
        } finally {
            $ErrorActionPreference = $originalErrorActionPreference
        }
    }
}
