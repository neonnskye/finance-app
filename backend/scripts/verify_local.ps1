<#
.SYNOPSIS
    Verifies local Dhare backend health, SQLite readiness, authentication, and ADB reverse forwarding.
.DESCRIPTION
    Performs non-destructive checks against the loopback backend without sending
    live NaraRouter LLM requests or printing secrets/tokens.
#>
[CmdletBinding()]
param(
    [int]$Port = 8080
)

$ErrorActionPreference = 'Stop'
$baseUrl = "http://127.0.0.1:$Port"

Write-Host "1. Checking backend health at $baseUrl/health ..."
try {
    $healthResp = Invoke-WebRequest -Uri "$baseUrl/health" -Method Get -TimeoutSec 5 -UseBasicParsing
    $health = $healthResp.Content | ConvertFrom-Json
    Write-Host "   status=$($health.status), env=$($health.environment), storage_ready=$($health.storage_ready), auth_required=$($health.auth_required), credentials_configured=$($health.credentials_configured), model=$($health.model)"
    if ($health.status -ne 'ok' -or $health.storage_ready -ne $true) {
        throw 'Backend health check reported degraded status or unready SQLite storage.'
    }
} catch {
    Write-Error "Backend health check failed at $baseUrl/health. Ensure start_local.ps1 is running. Details: $($_.Exception.Message)"
    exit 1
}

if ($health.auth_required -eq $true) {
    Write-Host "2. Verifying unauthenticated request rejection on $baseUrl/v1/metrics ..."
    try {
        $null = Invoke-WebRequest -Uri "$baseUrl/v1/metrics" -Method Get -TimeoutSec 5 -UseBasicParsing
        Write-Error 'Expected 401 Unauthorized for unauthenticated /v1/metrics request.'
        exit 1
    } catch {
        $statusCode = [int]$_.Exception.Response.StatusCode
        if ($statusCode -ne 401 -and $statusCode -ne 503) {
            Write-Error "Unexpected status code $statusCode for unauthenticated /v1/metrics."
            exit 1
        }
        Write-Host "   Unauthenticated /v1/metrics rejected cleanly (HTTP $statusCode)."
    }
}

$clientToken = [Environment]::GetEnvironmentVariable('DHARE_BACKEND_CLIENT_TOKEN', 'Process')
if (-not [string]::IsNullOrWhiteSpace($clientToken)) {
    Write-Host "3. Verifying authenticated /v1/metrics access ..."
    $headers = @{ Authorization = "Bearer $clientToken" }
    $metricsResp = Invoke-WebRequest -Uri "$baseUrl/v1/metrics" -Method Get -Headers $headers -TimeoutSec 5 -UseBasicParsing
    $metrics = $metricsResp.Content | ConvertFrom-Json
    Write-Host "   Metrics OK: total_requests=$($metrics.total_requests), successful_interpretations=$($metrics.successful_interpretations)"
} else {
    Write-Host '3. Skipping authenticated /v1/metrics check (DHARE_BACKEND_CLIENT_TOKEN not set in shell).'
}

$adbCmd = Get-Command adb -ErrorAction SilentlyContinue
if ($null -ne $adbCmd) {
    Write-Host "4. Checking ADB reverse forwarding for tcp:$Port ..."
    $reverseList = & adb reverse --list 2>&1
    if ($LASTEXITCODE -eq 0) {
        $matching = $reverseList | Where-Object { $_ -match "tcp:$Port" }
        if ($matching) {
            Write-Host "   ADB reverse active: $matching"
        } else {
            Write-Warning "No ADB reverse mapping found for tcp:$Port. Run: adb reverse tcp:$Port tcp:$Port"
        }
    } else {
        Write-Warning "adb reverse --list did not succeed (connect USB debugging device if testing physically): $reverseList"
    }
} else {
    Write-Host '4. adb not found on PATH; skipping ADB reverse check.'
}

Write-Host 'Local backend verification completed.'
