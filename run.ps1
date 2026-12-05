$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $files = @(Get-ChildItem -LiteralPath . -Filter '*.sql' -File)
    if ($files.Count -ne 1) { throw 'Expected one assignment .sql file in the project root.' }

    docker compose up -d --wait --wait-timeout 240
    if ($LASTEXITCODE) { throw 'Stack startup failed. See docker compose logs.' }

    $report = docker compose exec -T trino trino --user guest --output-format CSV --file "/assignment/$($files[0].Name)"
    if ($LASTEXITCODE) { throw 'Trino could not execute the assignment.' }
    $report | Out-Host

    $tables = 'region', 'nation', 'customer', 'supplier', 'part', 'orders', 'partsupp', 'lineitem'
    foreach ($table in $tables) {
        $full = @($report -match ('^"' + $table + '","(\d+)","(\d+)","0"$'))
        $versions = @($report -eq ('"' + $table + '","0"'))
        if ($full.Count -ne 1 -or $versions.Count -ne 1) {
            throw "Source count or satellite version check failed for $table"
        }
    }

    docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 -U student -d warehouse -f /checks/verify.sql
    if ($LASTEXITCODE) { throw 'DDS verification failed.' }
    Write-Host 'PASS: full load, links, daily selection and repeat load.'
}
finally {
    Pop-Location
}
