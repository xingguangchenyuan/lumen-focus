param([string]$JdkRoot = 'D:\dev\jdk21')
$ErrorActionPreference = 'Stop'
$package = Split-Path $PSScriptRoot -Parent
$token = [guid]::NewGuid().ToString('N')
$temporary = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('lumen-registry-' + $token)))
if (Test-Path -LiteralPath $temporary) { throw 'Refusing to reuse a registry-test directory.' }
New-Item -ItemType Directory -Path $temporary | Out-Null
$owner = Join-Path $temporary '.lumen-registry-test-owner'
Set-Content -LiteralPath $owner -Value $token
try {
    $tests = @('LeaseRegistry', 'TimerDisplaySnapshot')
    $sourceRoot = Join-Path $package 'android/src/main/java/app/lumenfocus/timer_guard'
    $testRoot = Join-Path $PSScriptRoot 'java/app/lumenfocus/timer_guard'
    $sources = foreach ($name in $tests) {
        Join-Path $sourceRoot "$name.java"
        Join-Path $testRoot "${name}Test.java"
    }
    & (Join-Path $JdkRoot 'bin/javac.exe') -d $temporary @sources
    if ($LASTEXITCODE -ne 0) { throw 'Plain-JDK timer test compilation failed.' }
    foreach ($name in $tests) {
        & (Join-Path $JdkRoot 'bin/java.exe') -cp $temporary "app.lumenfocus.timer_guard.${name}Test"
        if ($LASTEXITCODE -ne 0) { throw "Plain-JDK test failed: $name" }
    }
} finally {
    $base = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $temporary.StartsWith($base, [StringComparison]::OrdinalIgnoreCase) -or
        -not (Test-Path -LiteralPath $owner) -or (Get-Content -LiteralPath $owner -Raw).Trim() -ne $token) {
        throw 'Refusing to remove an unowned registry-test directory.'
    }
    Remove-Item -LiteralPath $temporary -Recurse -Force
}
