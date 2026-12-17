[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string[]]$Migration,

    [Parameter()]
    [switch]$SkipSmokeTests
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$repoRootFull = [IO.Path]::GetFullPath($repoRoot).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$configPath = Join-Path $repoRoot "supabase/config.toml"
$baselinePath = Join-Path $repoRoot ".local/arena-schema-baseline.sql"
$testSource = Join-Path $repoRoot "scripts/arena-migration-chain.test.sql"

if (-not (Get-Command supabase -ErrorAction SilentlyContinue)) {
    throw "Supabase CLI is not installed. See https://supabase.com/docs/guides/local-development/cli/getting-started"
}
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw "Docker is not installed or not on PATH. Install and start Docker Desktop first."
}
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw "Missing supabase/config.toml. From the repository root, run: supabase init"
}
if (-not (Test-Path -LiteralPath $baselinePath -PathType Leaf)) {
    throw "Missing local schema snapshot: .local/arena-schema-baseline.sql. Follow docs/ARENA-LOCAL-DATABASE-TESTING.md."
}
if (-not (Test-Path -LiteralPath $testSource -PathType Leaf)) {
    throw "The pgTAP migration-chain test file is missing: $testSource"
}
if ($Migration.Count -eq 0) {
    throw "Supply at least one migration path."
}

# Validate every selected migration before creating a fresh, isolated disposable workspace.
$resolvedMigrations = @()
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

    $version = [Int64]$Matches['version']
    if ($null -ne $previousVersion -and $version -le $previousVersion) {
        throw "Migrations must be supplied in strictly increasing version order: $migrationFileName"
    }
    $previousVersion = $version
    $resolvedMigrations += [PSCustomObject]@{
        Path = $resolvedPath
        Name = $migrationFileName
    }
}

# Keep this ordered allowlist aligned with the twenty-five migrations exercised by the local integration runner.
$expectedMigrationNames = @(
    "20261214150334_20261211000200_enforce_account_deletion_session_freshness.sql",
    "20261214150340_20261211000300_wait_for_no_show_review_before_bracket.sql",
    "20261214150344_20261211001000_add_ai_review_claim_lease.sql",
    "20261214150349_20261211001600_record_ai_evidence_consent.sql",
    "20261214150354_20261211001800_allow_cleanup_of_unlinked_match_evidence.sql",
    "20261214150358_20261211034500_serialize_arena_scheduler_per_tournament.sql",
    "20261214150403_20261212010000_fix_player_delete_club_reservation_permissions.sql",
    "20261214150408_20261212020000_enforce_atomic_registration_capacity.sql",
    "20261214150413_20261214150000_schedule_tournament_48h_after_quota.sql",
    "20261214180318_restrict_legacy_player_profiles.sql",
    "20261214180343_allow_owner_instagram_visibility.sql",
    "20261214182014_clear_stale_pre_quota_start_date.sql",
    "20261214185946_require_instagram_for_arena_registration.sql",
    "20261214192639_retire_unused_player_cards_catalog.sql",
    "20261214205823_allow_resubmission_after_report_rejection.sql",
    "20261214210754_add_tactical_profile_visibility.sql",
    "20261214215903_grant_anonymous_community_read_helpers.sql",
    "20261214220303_guard_incomplete_arena_draw.sql",
    "20261214220751_complete_arena_player_registration_details.sql",
    "20261214221956_move_registration_completion_implementation_private.sql",
    "20261214222257_repair_verified_arena_email_flag_on_registration_completion.sql",
    "20261214222438_move_registration_completion_implementation_private_final.sql",
    "20261214222518_repair_private_registration_completion_email_flag.sql",
    "20261214223956_add_own_arena_registration_details_rpc_and_block_banned_completion.sql",
    "20261217040000_expire_function_rate_limit_counters.sql"
)
if (-not $SkipSmokeTests) {
    $actualMigrationNames = @($resolvedMigrations | ForEach-Object { $_.Name })
    if ($actualMigrationNames.Count -ne $expectedMigrationNames.Count) {
        throw "The pgTAP smoke suite requires the complete twenty-five-migration chain. Use -SkipSmokeTests only for a single-migration replay."
    }
    for ($i = 0; $i -lt $expectedMigrationNames.Count; $i++) {
        if ($actualMigrationNames[$i] -ne $expectedMigrationNames[$i]) {
            throw "The pgTAP smoke suite requires the complete ordered chain. Expected $($expectedMigrationNames[$i]) at position $($i + 1), received $($actualMigrationNames[$i])."
        }
    }
}

$configText = Get-Content -LiteralPath $configPath -Raw
$projectIdPattern = '(?m)^project_id\s*=\s*"[^"]+"\s*$'
if ($configText -notmatch $projectIdPattern) {
    throw "supabase/config.toml does not contain a standard project_id entry. Re-run supabase init and retry."
}
$testProjectId = "arena-test-" + [guid]::NewGuid().ToString("N").Substring(0, 8)
$testWorkspaceId = [guid]::NewGuid().ToString("N")
$testRoot = Join-Path $repoRoot (".local/arena-migration-test-" + $testWorkspaceId)
$projectIdRegex = [regex]::new($projectIdPattern)
$configText = $projectIdRegex.Replace($configText, ('project_id = "' + $testProjectId + '"'), 1)

# Use a unique workspace for this run. Never reuse or delete a pre-existing
# directory: it may contain files owned by the user or another process.
$startAttempted = $false
$locationPushed = $false
$workspaceCreated = $false
try {
    if (Test-Path -LiteralPath $testRoot) {
        throw "Refusing to reuse an existing test workspace: $testRoot"
    }
    New-Item -ItemType Directory -Path $testRoot | Out-Null
    $workspaceCreated = $true

    # The temporary workspace has no linked-project metadata. All database
    # commands below therefore target only this disposable local Supabase stack.
    $migrationsDir = Join-Path $testRoot "supabase/migrations"
    $testsDir = Join-Path $testRoot "supabase/tests"
    New-Item -ItemType Directory -Path $migrationsDir, $testsDir -Force | Out-Null

    $testConfigPath = Join-Path $testRoot "supabase/config.toml"
    [System.IO.File]::WriteAllText($testConfigPath, $configText, [System.Text.UTF8Encoding]::new($false))

    $seedPath = Join-Path $testRoot "supabase/seed.sql"
    $emptySeed = "-- Empty seed: migration tests use schema only." + [Environment]::NewLine
    [System.IO.File]::WriteAllText($seedPath, $emptySeed, [System.Text.UTF8Encoding]::new($false))

    Copy-Item -LiteralPath $baselinePath -Destination (Join-Path $migrationsDir "20000101000000_arena_schema_baseline.sql")
    Copy-Item -LiteralPath $testSource -Destination (Join-Path $testsDir "arena-migration-chain.test.sql")

    $index = 1
    foreach ($migration in $resolvedMigrations) {
        $indexText = $index.ToString("D6")
        $safeName = [IO.Path]::GetFileNameWithoutExtension($migration.Path) -replace '[^A-Za-z0-9_-]', '_'
        $destination = Join-Path $migrationsDir ("20000101{0}_test_{1}.sql" -f $indexText, $safeName)
        Copy-Item -LiteralPath $migration.Path -Destination $destination
        $index++
    }

    Push-Location $testRoot
    $locationPushed = $true
    Write-Host "Starting isolated local Supabase stack ($testProjectId)..."
    $startAttempted = $true
    supabase start
    if ($LASTEXITCODE -ne 0) {
        throw "supabase start failed with exit code $LASTEXITCODE."
    }

    Write-Host "Rebuilding the LOCAL database from the private baseline and $($resolvedMigrations.Count) selected migration(s)..."
    supabase db reset
    if ($LASTEXITCODE -ne 0) {
        throw "Local migration replay failed with exit code $LASTEXITCODE."
    }

    if ($SkipSmokeTests) {
        Write-Warning "pgTAP smoke tests were explicitly skipped; only SQL replay was checked."
        Write-Host "PASS: selected migration(s) replayed successfully on the local database."
    }
    else {
        Write-Host "Running pgTAP migration-chain smoke tests..."
        supabase test db
        if ($LASTEXITCODE -ne 0) {
            throw "supabase test db failed with exit code $LASTEXITCODE."
        }

        Write-Host "PASS: complete migration chain replayed and all pgTAP checks passed."
    }
}
finally {
    try {
        if ($startAttempted) {
            Write-Host "Stopping the isolated local Supabase stack and deleting its disposable volumes..."
            supabase stop --no-backup
            if ($LASTEXITCODE -ne 0) {
                Write-Warning "supabase stop --no-backup returned exit code $LASTEXITCODE. Check Docker Desktop for disposable local containers and volumes."
            }
        }
    }
    finally {
        try {
            if ($locationPushed) {
                Pop-Location
            }
        }
        finally {
            # Delete only the uniquely named directory created above. Verify
            # both its .local parent and generated name before recursive removal.
            $localRootFull = [IO.Path]::GetFullPath((Join-Path $repoRoot ".local")).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
            $testRootFull = [IO.Path]::GetFullPath($testRoot)
            $expectedWorkspaceName = "arena-migration-test-" + $testWorkspaceId
            if (-not $testRootFull.StartsWith($localRootFull, [StringComparison]::OrdinalIgnoreCase) -or
                [IO.Path]::GetFileName($testRootFull) -ne $expectedWorkspaceName) {
                throw "Refusing to remove a workspace outside the generated .local test directory."
            }
            if ($workspaceCreated -and (Test-Path -LiteralPath $testRoot -PathType Container)) {
                Remove-Item -LiteralPath $testRoot -Recurse -Force
            }
        }
    }
}
