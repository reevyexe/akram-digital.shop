[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$Migration
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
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
$testProjectId = "arena-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
$configText = [regex]::Replace($configText, '(?m)^project_id\s*=\s*"[^"]+"\s* -Destination (Join-Path $migrationsDir "20000101000000_arena_schema_baseline.sql")

$index = 1
foreach ($migrationPath in $Migration) {
    $resolved = Resolve-Path -LiteralPath (Join-Path $repoRoot $migrationPath) -ErrorAction Stop
    if ([IO.Path]::GetExtension($resolved.Path) -ne ".sql") {
        throw "Not a SQL migration: $migrationPath"
    }
    $indexText = $index.ToString("D6")
    $safeName = [IO.Path]::GetFileNameWithoutExtension($resolved.Path) -replace '[^A-Za-z0-9_-]', '_'
    $destination = Join-Path $migrationsDir ("20000101{0}_test_{1}.sql" -f $indexText, $safeName)
    Copy-Item -LiteralPath $resolved.Path -Destination $destination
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
        supabase stop
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "supabase stop returned exit code $LASTEXITCODE. Check Docker Desktop for the local containers."
        }
    }
    Pop-Location
}
, "project_id = `"$testProjectId`"")
Set-Content -LiteralPath $testConfigPath -Value $configText -Encoding utf8
Copy-Item -LiteralPath $baselinePath -Destination (Join-Path $migrationsDir "20000101000000_arena_schema_baseline.sql")

$index = 1
foreach ($migrationPath in $Migration) {
    $resolved = Resolve-Path -LiteralPath (Join-Path $repoRoot $migrationPath) -ErrorAction Stop
    if ([IO.Path]::GetExtension($resolved.Path) -ne ".sql") {
        throw "Not a SQL migration: $migrationPath"
    }
    $indexText = $index.ToString("D6")
    $safeName = [IO.Path]::GetFileNameWithoutExtension($resolved.Path) -replace '[^A-Za-z0-9_-]', '_'
    $destination = Join-Path $migrationsDir ("20000101{0}_test_{1}.sql" -f $indexText, $safeName)
    Copy-Item -LiteralPath $resolved.Path -Destination $destination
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
        supabase stop
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "supabase stop returned exit code $LASTEXITCODE. Check Docker Desktop for the local containers."
        }
    }
    Pop-Location
}
