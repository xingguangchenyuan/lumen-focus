[CmdletBinding()]
param(
    [string]$JavaHome = $env:JAVA_HOME
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$sourceRoot = Join-Path $PSScriptRoot 'recurring_reminders'
$runRoot = Join-Path $sourceRoot ('.work/' + [guid]::NewGuid().ToString('N'))
$classes = Join-Path $runRoot 'classes'
New-Item -ItemType Directory -Path $classes -Force | Out-Null

if ($JavaHome) {
    $java = Join-Path $JavaHome 'bin/java.exe'
    $javac = Join-Path $JavaHome 'bin/javac.exe'
} else {
    $java = (Get-Command java -ErrorAction Stop).Source
    $javac = (Get-Command javac -ErrorAction Stop).Source
}
$core = Join-Path $projectRoot 'android/app/src/main/java/app/lumenfocus/lumen_focus/recurring/RecurringReminderCore.java'
$dateTime = Join-Path $projectRoot 'android/app/src/main/java/app/lumenfocus/lumen_focus/recurring/RecurringReminderDateTime.java'
$checks = Join-Path $sourceRoot 'RecurringReminderChecks.java'
$guard = Join-Path $projectRoot 'android/app/src/main/java/app/lumenfocus/lumen_focus/recurring/RecurringReminderDatabaseGuard.java'
$connection = Join-Path $projectRoot 'lib/data/connection_native.dart'
$schema = Join-Path $projectRoot 'lib/data/database.dart'
$packageConfigPath = Join-Path $projectRoot '.dart_tool/package_config.json'
if (-not (Test-Path $packageConfigPath)) { throw 'Resolve path_provider_android 2.3.1 before testing its database path.' }
$packageConfig = [System.IO.File]::ReadAllText($packageConfigPath) | ConvertFrom-Json
$pathProviderPackage = $packageConfig.packages | Where-Object { $_.name -eq 'path_provider_android' }
if ($null -eq $pathProviderPackage -or $pathProviderPackage.rootUri -notmatch 'path_provider_android-2\.3\.1') {
    throw 'The locked path_provider_android version changed; re-verify the database path.'
}
$pathProviderRoot = ([uri]$pathProviderPackage.rootUri).LocalPath
$pathProvider = Join-Path $pathProviderRoot 'lib/src/path_provider_android_real.dart'
$guardText = [System.IO.File]::ReadAllText($guard)
$connectionText = [System.IO.File]::ReadAllText($connection)
$schemaText = [System.IO.File]::ReadAllText($schema)
$pathProviderText = [System.IO.File]::ReadAllText($pathProvider)
foreach ($required in @(
    'SQLiteDatabase.OPEN_READONLY',
    'SQLiteDatabase.openDatabase',
    'context.getFilesDir()',
    'lumen_focus.sqlite',
    'recurring_series_entries',
    'recurrence_exceptions',
    'tasks AS t',
    't.is_completed = 1',
    's.enabled = 1',
    'template.getString("recurrence")',
    'template.getString("reminderAt")',
    'RecurringReminderDateTime.parse(',
    'effectiveStart.equals(rule.startDate)',
    'seriesId',
    'occurrenceKey')) {
    if (-not $guardText.Contains($required)) { throw "Database guard is missing: $required" }
}
if (-not $connectionText.Contains('lumen_focus.sqlite')) { throw 'The app SQLite filename changed.' }
foreach ($table in @('RecurringSeriesEntries', 'RecurrenceExceptions', 'class Tasks')) {
    if (-not $schemaText.Contains($table)) { throw "Schema is missing table declaration: $table" }
}
foreach ($column in @('schemaVersion => 3', 'seriesId', 'templateJson', 'enabled', 'occurrenceKey', 'isCompleted')) {
    if (-not $schemaText.Contains($column)) { throw "Schema is missing queried column/version: $column" }
}
if (-not $pathProviderText.Contains('getApplicationSupportPath') -or
    -not $pathProviderText.Contains('_applicationContext.filesDir')) {
    throw 'path_provider_android no longer maps application support to filesDir; review the database guard.'
}
& $javac --release 17 -encoding UTF-8 -d $classes $core $dateTime $checks
if ($LASTEXITCODE -ne 0) { throw "Recurring reminder JVM compilation failed: $LASTEXITCODE" }

$entry = 'app.lumenfocus.lumen_focus.recurring.RecurringReminderChecks'
function Invoke-Check {
    param([string[]]$Arguments, [int]$ExpectedExit = 0)
    & $java -cp $classes $entry @Arguments
    $actual = $LASTEXITCODE
    if ($actual -ne $ExpectedExit) {
        throw "Recurring reminder check $($Arguments[0]) exited $actual (expected $ExpectedExit)"
    }
    if ($ExpectedExit -ne 0) {
        Write-Host "PASS intentional process halt: $($Arguments[0]) (exit $actual)"
    }
}

Invoke-Check -Arguments @('unit', (Join-Path $runRoot 'unit'))

# Each line starts a distinct JVM. No Dart/UI/engine, original sync input or
# in-memory scheduler survives from one process to the next.
$continuation = Join-Path $runRoot 'continuation'
Invoke-Check -Arguments @('seed', $continuation)
Invoke-Check -Arguments @('trigger', $continuation, '2044-02-28')
Invoke-Check -Arguments @('trigger', $continuation, '2044-02-29', 'deny-notifications')
Invoke-Check -Arguments @('trigger', $continuation, '2044-03-01')
Invoke-Check -Arguments @('trigger', $continuation, '2044-03-02')

$receiveCrash = Join-Path $runRoot 'receive-crash'
Invoke-Check -Arguments @('seed', $receiveCrash)
Invoke-Check -Arguments @('crash-receive', $receiveCrash) -ExpectedExit 72
Invoke-Check -Arguments @('repair', $receiveCrash)
Invoke-Check -Arguments @('trigger', $receiveCrash, '2044-02-29')
Invoke-Check -Arguments @('trigger', $receiveCrash, '2044-03-01')

$deleteCrash = Join-Path $runRoot 'delete-crash'
Invoke-Check -Arguments @('seed', $deleteCrash)
Invoke-Check -Arguments @('crash-delete', $deleteCrash) -ExpectedExit 73
Invoke-Check -Arguments @('verify-delete', $deleteCrash)

Write-Host "PASS: production core recurrence, fresh-JVM continuation, notification failure and crash recovery."
Write-Host "Evidence directory: $runRoot"
