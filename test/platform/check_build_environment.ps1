param([string]$Helper = (Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'tool/build_android.ps1'))

$ErrorActionPreference = 'Stop'
$names = @(
    'LUMEN_BUILD_MODE', 'ORG_GRADLE_PROJECT_allowTestSigning',
    'LUMEN_RELEASE_STORE_FILE', 'LUMEN_RELEASE_SIGNING_PROPERTIES',
    'ORG_GRADLE_PROJECT_releaseSigningProperties',
    'JAVA_HOME', 'ANDROID_HOME', 'PUB_CACHE', 'PATH',
    'HTTP_PROXY', 'HTTPS_PROXY', 'NO_PROXY', 'JAVA_TOOL_OPTIONS'
)
function Get-EnvironmentSnapshot {
    $saved = @{}
    foreach ($name in $names) {
        $saved[$name] = @{
            Present = Test-Path -LiteralPath ('Env:' + $name)
            Value = [Environment]::GetEnvironmentVariable($name, 'Process')
        }
    }
    return $saved
}
function Restore-EnvironmentSnapshot($saved) {
    foreach ($name in $names) {
        if ($saved[$name].Present) {
            [Environment]::SetEnvironmentVariable($name, [string]$saved[$name].Value, 'Process')
        } else {
            Remove-Item -LiteralPath ('Env:' + $name) -ErrorAction SilentlyContinue
        }
    }
}
function Assert-EnvironmentUnchanged($saved) {
    foreach ($name in $names) {
        $present = Test-Path -LiteralPath ('Env:' + $name)
        if ($present -ne $saved[$name].Present) { throw ('Environment presence leaked: ' + $name) }
        if ($present -and -not [string]::Equals([Environment]::GetEnvironmentVariable($name, 'Process'), $saved[$name].Value, [StringComparison]::Ordinal)) {
            throw ('Environment value was not restored: ' + $name)
        }
    }
}
function Set-ControlledValues($initial) {
    $values = @{
        LUMEN_BUILD_MODE = 'release'
        ORG_GRADLE_PROJECT_allowTestSigning = 'false'
        LUMEN_RELEASE_STORE_FILE = 'relative/original.store'
        LUMEN_RELEASE_SIGNING_PROPERTIES = 'relative/original.properties'
        ORG_GRADLE_PROJECT_releaseSigningProperties = 'original gradle path.properties'
        JAVA_HOME = 'original java value'
        ANDROID_HOME = 'original SDK value'
        PUB_CACHE = 'original pub value'
        PATH = ([string]$initial['PATH'].Value) + ';lumen-original-path-marker'
        HTTP_PROXY = 'http://127.0.0.1:1111'
        HTTPS_PROXY = ''
        NO_PROXY = ' original-host,127.0.0.2 '
        JAVA_TOOL_OPTIONS = ' -Dlumen.original=true  '
    }
    foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, [string]$values[$name], 'Process') }
    if (-not (Test-Path -LiteralPath Env:HTTPS_PROXY)) {
        throw 'This host must support existing empty environment values for the exact-restore case.'
    }
}
function Invoke-MissingToolFailure($helperPath, $missingRoot) {
    $failed = $false
    try {
        & $helperPath -Mode test -FlutterRoot $missingRoot -SigningProperties (Join-Path $missingRoot 'absent.properties')
    } catch {
        if ($_.Exception.Message -notmatch 'Build dependency not found') { throw 'Missing-tool fixture failed at an unexpected boundary.' }
        $failed = $true
    }
    if (-not $failed) { throw 'Missing-tool test mode unexpectedly succeeded.' }
}

$initial = Get-EnvironmentSnapshot
$location = (Get-Location).Path
$fixture = $null
$fixtureToken = [guid]::NewGuid().ToString('N')
try {
    $tokens = $null; $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Helper, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count) { throw 'Build helper has PowerShell parser errors.' }
    if ($ast.FindAll({param($node) $node -is [System.Management.Automation.Language.ExitStatementAst]}, $true).Count) {
        throw 'Build helper must throw/return through cleanup, not exit the calling process.'
    }
    $helperText = Get-Content -LiteralPath $Helper -Raw
    foreach ($assignment in [regex]::Matches($helperText, '\$env:([A-Za-z0-9_]+)\s*=')) {
        if ($assignment.Groups[1].Value -notin $names) { throw 'An environment mutation is missing from the scope fixture.' }
    }

    foreach ($name in $names) { Remove-Item -LiteralPath ('Env:' + $name) -ErrorAction SilentlyContinue }
    foreach ($name in $names) { if (Test-Path -LiteralPath ('Env:' + $name)) { throw ('Absent fixture variable still exists: ' + $name) } }
    $absent = Get-EnvironmentSnapshot
    Invoke-MissingToolFailure $Helper (Join-Path ([IO.Path]::GetTempPath()) ('lumen-no-tools-' + $fixtureToken))
    Assert-EnvironmentUnchanged $absent
    if ((Get-Location).Path -ne $location) { throw 'Missing-tool invocation changed the caller location.' }

    Set-ControlledValues $initial
    $original = Get-EnvironmentSnapshot
    Invoke-MissingToolFailure $Helper (Join-Path ([IO.Path]::GetTempPath()) ('lumen-no-tools-' + $fixtureToken))
    Assert-EnvironmentUnchanged $original

    # Exercise a failure after JAVA_HOME, SDK, PUB_CACHE, PATH/proxy mutation and
    # Push-Location. These inert files are not Flutter/JDK binaries or key stores.
    $fixture = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('lumen-build-env-' + $fixtureToken)))
    if ($fixture -match '[^\x00-\x7F]') { throw 'Environment-scope fixture requires an ASCII temp root.' }
    if (Test-Path -LiteralPath $fixture) { throw 'Refusing to reuse an environment-scope fixture directory.' }
    New-Item -ItemType Directory -Path $fixture | Out-Null
    Set-Content -LiteralPath (Join-Path $fixture '.lumen-environment-test-owner') -Value $fixtureToken
    $fixtureProject = Join-Path $fixture 'project'
    $fixtureTool = Join-Path $fixtureProject 'tool'
    $fakeFlutter = Join-Path $fixture 'flutter'
    $fakeJdk = Join-Path $fixture 'jdk'
    $fakeCmake = Join-Path $fixture 'cmake'
    $fakeSdk = Join-Path $fixture 'sdk'
    foreach ($directory in @($fixtureTool, (Join-Path $fixtureProject 'android'), (Join-Path $fakeFlutter 'bin'), (Join-Path $fakeJdk 'bin'), (Join-Path $fakeCmake 'bin'), $fakeSdk)) {
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
    }
    $fixtureHelper = Join-Path $fixtureTool 'build_android.ps1'
    Copy-Item -LiteralPath $Helper -Destination $fixtureHelper
    Set-Content -LiteralPath (Join-Path $fakeFlutter 'bin/flutter.bat') -Value "@echo off`r`nexit /b 23`r`n" -Encoding ascii
    [IO.File]::WriteAllBytes((Join-Path $fakeJdk 'bin/java.exe'), [byte[]]@())
    [IO.File]::WriteAllBytes((Join-Path $fakeCmake 'bin/cmake.exe'), [byte[]]@())
    $nativeFailed = $false
    try {
        & $fixtureHelper -Mode test -FlutterRoot $fakeFlutter -JdkRoot $fakeJdk -AndroidSdk $fakeSdk -PubCache (Join-Path $fixture 'pub') -CMakeRoot $fakeCmake -NinjaDirectory (Join-Path $fixture 'ninja')
    } catch {
        if ($_.Exception.Message -notmatch 'Flutter dependency resolution failed \(exit code 23\)') { throw 'Inert subprocess fixture failed at an unexpected boundary.' }
        $nativeFailed = $true
    }
    if (-not $nativeFailed) { throw 'Inert subprocess fixture unexpectedly succeeded.' }
    Assert-EnvironmentUnchanged $original
    if ((Get-Location).Path -ne $location) { throw 'Subprocess failure changed the caller location.' }
    Write-Output 'Same-process build environment checks: passed (absent, exact values including empty, subprocess failure).'
} finally {
    Restore-EnvironmentSnapshot $initial
    if ($fixture -and (Test-Path -LiteralPath $fixture)) {
        $owner = Join-Path $fixture '.lumen-environment-test-owner'
        $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
        if (-not $fixture.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -or
            -not (Test-Path -LiteralPath $owner) -or (Get-Content -LiteralPath $owner -Raw).Trim() -ne $fixtureToken) {
            throw 'Refusing to remove an unowned fixture directory.'
        }
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}
# The inert subprocess intentionally returned 23; this checker succeeded.
# Do not exit the caller or leave that expected native code as its result.
$global:LASTEXITCODE = 0
