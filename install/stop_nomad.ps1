# Project N.O.M.A.D. - Stop All Containers (Windows)
# PowerShell equivalent of stop_nomad.sh

Write-Host "Finding running Docker containers for Project N.O.M.A.D..."

$containers = docker ps --filter "name=^nomad_" --format "{{.Names}}" 2>$null

if (-not $containers) {
    Write-Host "No running containers found for Project N.O.M.A.D."
    exit 0
}

Write-Host "Found the following running containers:"
$containers | ForEach-Object { Write-Host "  $_" }
Write-Host ""

foreach ($container in $containers) {
    Write-Host "Gracefully stopping container: $container"
    docker stop $container 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] Successfully stopped $container" -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] Failed to stop $container" -ForegroundColor Red
    }
    Write-Host ""
}

Write-Host "Finished initiating graceful shutdown of all Project N.O.M.A.D containers."
