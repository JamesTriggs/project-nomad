# Project N.O.M.A.D. - Start All Containers (Windows)
# PowerShell equivalent of start_nomad.sh

Write-Host "Finding Project N.O.M.A.D containers..."

# -a to include all containers (running and stopped)
$containers = docker ps -a --filter "name=^nomad_" --format "{{.Names}}" 2>$null

if (-not $containers) {
    Write-Host "No containers found for Project N.O.M.A.D. Is it installed?"
    exit 0
}

Write-Host "Found the following containers:"
$containers | ForEach-Object { Write-Host "  $_" }
Write-Host ""

foreach ($container in $containers) {
    Write-Host "Starting container: $container"
    docker start $container 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] Successfully started $container" -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] Failed to start $container" -ForegroundColor Red
    }
    Write-Host ""
}

Write-Host "Finished initiating start of all Project N.O.M.A.D containers."
