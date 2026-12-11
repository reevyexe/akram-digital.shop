[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$Migration
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$repoRootFull = [IO.Path]::GetFullPath($repoRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$configPath = Join-Path $repoRoot "supabase/config.toml"
$baselinePath = Join-Path $repoRoot ".local/arena-schema-baseline.sql"
$testRoot = Join-Path $repoRoot ".local/arena-migration-test"

if (-not (Get-Command supabase -ErrorAction SilentlyContinue)) {
    throw "Supabase CLI is not installed. See https://supabase.com/docs/guides/local-development/cli/getting-started"
}
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw "Docker is not installed or not on PATH. Install and start Docker Desktop first."
}
if (-not (Test-Path $configPath)) {
    throw "Missing supabase/config.toml. From the repository root, run: supabase init"
}
if (-not (Test-Path $baselinePath)) {
    throw "Missing local schema snapshot: .local/arena-schema-baseline.sql. Follow docs/ARENA-LOCAL-DATABASE-TESTING.md."
}
if ($Migration.Count -eq 0) {
    throw "Supply at least one migration path."
}

# The temporary workspace has no linked-project metadata. All database commands
# below therefore target only the isolated local Supabase stack.
if (Test-Path $testRoot) {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
}
$migrationsDir = Join-Path $testRoot "supabase/migrations"
New-Item -ItemType Directory -Path $migrationsDir -Force | Out-Null
$testConfigPath = Join-Path $testRoot "supabase/config.toml"
$configText = Get-Content -LiteralPath $configPath -Raw
if ($configText -notmatch '(?m)^project_id\s*=\s*"[^"]+"\s*[System.IO.File]::WriteAllText($testConfigPath, $configText, [System.Text.UTF8Encoding]::new($false))
$seedPath = Join-Path $testRoot "supabase/seed.sql"
$emptySeed = "-- Empty seed: migration tests use schema only." + [Environment]::NewLine
[System.IO.File]::WriteAllText($seedPath, $emptySeed, [System.Text.UTF8Encoding]::new($false))
$testsDir = Join-Path $testRoot "supabase/tests"
New-Item -ItemType Directory -Path $testsDir -Force | Out-Null
$testSource = Join-Path $repoRoot "scripts/arena-migration-chain.test.sql"
if (-not (Test-Path -LiteralPath $testSource -PathType Leaf)) {
    throw "The pgTAP migration-chain test file is missing: $testSource"
}
Copy-Item -LiteralPath $testSource -Destination (Join-Path $testsDir "arena-migration-chain.test.sql")
Copy-Item -LiteralPath $baselinePath -Destination (Join-Path $migrationsDir "20000101000000_arena_schema_baseline.sql")

$index = 1
$previousVersion = $null
foreach ($migrationPath in $Migration) {
    $candidatePath = [IO.Path]::GetFullPath((Join-Path $repoRoot $migrationPath))
    if (-not $candidatePath.StartsWith($repoRootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Migration path must stay inside the repository: $migrationPath"
    }
    $resolved = Resolve-Path -LiteralPath $candidatePath -ErrorAction Stop
    $resolvedPath = [IO.Path]::GetFullPath($resolved.Path)
    if (-not $resolvedPath.StartsWith($repoRootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Resolved migration path must stay inside the repository: $migrationPath"
    }
    if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf) -or [IO.Path]::GetExtension($resolvedPath) -ne ".sql") {
        throw "Not a SQL migration file: $migrationPath"
    }
    $migrationFileName = [IO.Path]::GetFileName($resolvedPath)
    if ($migrationFileName -notmatch '^(?<version>\d{14})_') {
        throw "Migration filename must start with a 14-digit version: $migrationFileName"
    }
    $version = [Int64]$Matches.version
    if ($null -ne $previousVersion -and $version -le $previousVersion) {
        throw "Migrations must be supplied in strictly increasing version order: $migrationFileName"
    }
    $previousVersion = $version
    $indexText = $index.ToString("D6")
    $safeName = [IO.Path]::GetFileNameWithoutExtension($resolvedPath) -replace '[^A-Za-z0-9_-]', '_'
    $destination = Join-Path $migrationsDir ("20000101{0}_test_{1}.sql" -f $indexText, $safeName)
    Copy-Item -LiteralPath $resolvedPath -Destination $destination
    $index++
}

Push-Location $testRoot
$startAttempted = $false
try {
    Write-Host "Starting isolated local Supabase stack..."
    $startAttempted = $true
    supabase start
    if ($LASTEXITCODE -ne 0) { throw "supabase start failed with exit code $LASTEXITCODE." }

    Write-Host "Rebuilding the LOCAL database from the private baseline and selected migrations..."
    supabase db reset
    if ($LASTEXITCODE -ne 0) { throw "Local migration replay failed with exit code $LASTEXITCODE." }

    Write-Host "Running pgTAP migration-chain smoke tests..."
    supabase test db
    if ($LASTEXITCODE -ne 0) { throw "supabase test db failed with exit code $LASTEXITCODE." }

    Write-Host "PASS: migrations replayed and all pgTAP migration-chain checks passed."
}
finally {
    if ($startAttempted) {
        Write-Host "Stopping the isolated local Supabase stack..."
        supabase stop --no-backup
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "supabase stop --no-backup returned exit code $LASTEXITCODE. Check Docker Desktop for the disposable local containers and volumes."
        }
    }
    Pop-Location
}
) {
    throw "supabase/config.toml does not contain a standard project_id entry. Re-run supabase init and retry."
}
$testProjectId = "arena-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
$configText = $configText -replace '(?m)^project_id\s*=\s*"[^"]+"\s*[System.IO.File]::WriteAllText($testConfigPath, $configText, [System.Text.UTF8Encoding]::new($false))
$seedPath = Join-Path $testRoot "supabase/seed.sql"
$emptySeed = "-- Empty seed: migration tests use schema only." + [Environment]::NewLine
[System.IO.File]::WriteAllText($seedPath, $emptySeed, [System.Text.UTF8Encoding]::new($false))
Copy-Item -LiteralPath $baselinePath -Destination (Join-Path $migrationsDir "20000101000000_arena_schema_baseline.sql")

$index = 1
$previousVersion = $null
foreach ($migrationPath in $Migration) {
    $candidatePath = [IO.Path]::GetFullPath((Join-Path $repoRoot $migrationPath))
    if (-not $candidatePath.StartsWith($repoRootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Migration path must stay inside the repository: $migrationPath"
    }
    $resolved = Resolve-Path -LiteralPath $candidatePath -ErrorAction Stop
    $resolvedPath = [IO.Path]::GetFullPath($resolved.Path)
    if (-not $resolvedPath.StartsWith($repoRootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Resolved migration path must stay inside the repository: $migrationPath"
    }
    if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf) -or [IO.Path]::GetExtension($resolvedPath) -ne ".sql") {
        throw "Not a SQL migration file: $migrationPath"
    }
    $migrationFileName = [IO.Path]::GetFileName($resolvedPath)
    if ($migrationFileName -notmatch '^(?<version>\d{14})_') {
        throw "Migration filename must start with a 14-digit version: $migrationFileName"
    }
    $version = [Int64]$Matches.version
    if ($null -ne $previousVersion -and $version -le $previousVersion) {
        throw "Migrations must be supplied in strictly increasing version order: $migrationFileName"
    }
    $previousVersion = $version
    $indexText = $index.ToString("D6")
    $safeName = [IO.Path]::GetFileNameWithoutExtension($resolvedPath) -replace '[^A-Za-z0-9_-]', '_'
    $destination = Join-Path $migrationsDir ("20000101{0}_test_{1}.sql" -f $indexText, $safeName)
    Copy-Item -LiteralPath $resolvedPath -Destination $destination
    $index++
}

Push-Location $testRoot
$startAttempted = $false
try {
    Write-Host "Starting isolated local Supabase stack..."
    $startAttempted = $true
    supabase start
    if ($LASTEXITCODE -ne 0) { throw "supabase start failed with exit code $LASTEXITCODE." }

    Write-Host "Rebuilding the LOCAL database from the private baseline and selected migrations..."
    supabase db reset
    if ($LASTEXITCODE -ne 0) { throw "Local migration replay failed with exit code $LASTEXITCODE." }

    Write-Host "PASS: selected migration(s) replayed successfully on the local database."
}
finally {
    if ($startAttempted) {
        Write-Host "Stopping the isolated local Supabase stack..."
        supabase stop --no-backup
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "supabase stop --no-backup returned exit code $LASTEXITCODE. Check Docker Desktop for the disposable local containers and volumes."
        }
    }
    Pop-Location
}
, ('project_id = "' + $testProjectId + '"')
[System.IO.File]::WriteAllText($testConfigPath, $configText, [System.Text.UTF8Encoding]::new($false))
$seedPath = Join-Path $testRoot "supabase/seed.sql"
$emptySeed = "-- Empty seed: migration tests use schema only." + [Environment]::NewLine
[System.IO.File]::WriteAllText($seedPath, $emptySeed, [System.Text.UTF8Encoding]::new($false))
Copy-Item -LiteralPath $baselinePath -Destination (Join-Path $migrationsDir "20000101000000_arena_schema_baseline.sql")

$index = 1
$previousVersion = $null
foreach ($migrationPath in $Migration) {
    $candidatePath = [IO.Path]::GetFullPath((Join-Path $repoRoot $migrationPath))
    if (-not $candidatePath.StartsWith($repoRootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Migration path must stay inside the repository: $migrationPath"
    }
    $resolved = Resolve-Path -LiteralPath $candidatePath -ErrorAction Stop
    $resolvedPath = [IO.Path]::GetFullPath($resolved.Path)
    if (-not $resolvedPath.StartsWith($repoRootFull, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Resolved migration path must stay inside the repository: $migrationPath"
    }
    if (-not (Test-Path -LiteralPath $resolvedPath -PathType Leaf) -or [IO.Path]::GetExtension($resolvedPath) -ne ".sql") {
        throw "Not a SQL migration file: $migrationPath"
    }
    $migrationFileName = [IO.Path]::GetFileName($resolvedPath)
    if ($migrationFileName -notmatch '^(?<version>\d{14})_') {
        throw "Migration filename must start with a 14-digit version: $migrationFileName"
    }
    $version = [Int64]$Matches.version
    if ($null -ne $previousVersion -and $version -le $previousVersion) {
        throw "Migrations must be supplied in strictly increasing version order: $migrationFileName"
    }
    $previousVersion = $version
    $indexText = $index.ToString("D6")
    $safeName = [IO.Path]::GetFileNameWithoutExtension($resolvedPath) -replace '[^A-Za-z0-9_-]', '_'
    $destination = Join-Path $migrationsDir ("20000101{0}_test_{1}.sql" -f $indexText, $safeName)
    Copy-Item -LiteralPath $resolvedPath -Destination $destination
    $index++
}

Push-Location $testRoot
$startAttempted = $false
try {
    Write-Host "Starting isolated local Supabase stack..."
    $startAttempted = $true
    supabase start
    if ($LASTEXITCODE -ne 0) { throw "supabase start failed with exit code $LASTEXITCODE." }

    Write-Host "Rebuilding the LOCAL database from the private baseline and selected migrations..."
    supabase db reset
    if ($LASTEXITCODE -ne 0) { throw "Local migration replay failed with exit code $LASTEXITCODE." }

    Write-Host "PASS: selected migration(s) replayed successfully on the local database."
}
finally {
    if ($startAttempted) {
        Write-Host "Stopping the isolated local Supabase stack..."
        supabase stop --no-backup
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "supabase stop --no-backup returned exit code $LASTEXITCODE. Check Docker Desktop for the disposable local containers and volumes."
        }
    }
    Pop-Location
}
