<#
.NON-PRODUCTION
    Diagnostic script for connectivity testing only.
    This script is intended for troubleshooting and validation, not for production automation.

.SYNOPSIS
    Veeam Vault Azure Connectivity Test with silent Azure DNS Zone Endpoint discovery.

.DESCRIPTION
    Tests outbound connectivity to selected Veeam and Azure endpoints on TCP 443.
    Also tries to discover Azure DNS Zone Blob endpoints silently.

    The script checks:
    - DNS resolution
    - TCP port 443 connectivity

    The script does not check:
    - Authentication
    - Permissions
    - Successful login
    - Blob/container access
#>

$ErrorActionPreference = "Continue"

function Test-TcpPort {
    param(
        [Parameter(Mandatory = $true)]
        [string]$HostName,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [int]$TimeoutMs = 5000
    )

    $client = $null

    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $asyncResult = $client.BeginConnect($HostName, $Port, $null, $null)
        $success = $asyncResult.AsyncWaitHandle.WaitOne($TimeoutMs, $false)

        if (-not $success) {
            return $false
        }

        $client.EndConnect($asyncResult)
        return $true
    }
    catch {
        return $false
    }
    finally {
        if ($client -ne $null) {
            try {
                $client.Close()
            }
            catch {}
        }
    }
}

function Resolve-HostSafe {
    param(
        [Parameter(Mandatory = $true)]
        [string]$HostName
    )

    try {
        $addresses = [System.Net.Dns]::GetHostAddresses($HostName) |
            Select-Object -ExpandProperty IPAddressToString -Unique

        return @($addresses)
    }
    catch {
        return @()
    }
}

function Test-Endpoint {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Endpoint
    )

    $ips = Resolve-HostSafe -HostName $Endpoint.HostName

    $dnsOk = $ips.Count -gt 0
    $tcpOk = $false

    if ($dnsOk) {
        $tcpOk = Test-TcpPort -HostName $Endpoint.HostName -Port $Endpoint.Port
    }

    if ($dnsOk -and $tcpOk) {
        $overallStatus = "OK"
    }
    else {
        $overallStatus = "FAIL"
    }

    [PSCustomObject]@{
        Status   = $overallStatus
        Name     = $Endpoint.Name
        HostName = $Endpoint.HostName
        Port     = $Endpoint.Port
        DNS      = if ($dnsOk) { "OK" } else { "FAIL" }
        TCP      = if ($tcpOk) { "OK" } else { "FAIL" }
        IPs      = if ($ips.Count -gt 0) { $ips -join ", " } else { "-" }
        Note     = $Endpoint.Note
    }
}

function Find-AzureDnsZoneBlobEndpoints {
    param(
        [Parameter(Mandatory = $true)]
        [string]$StorageAccount
    )

    $foundEndpoints = @()
    $candidates = @()

    # Microsoft documents the format as:
    # <storage-account>.z[00-99].blob.storage.azure.net
    #
    # To be practical, this script checks both:
    # z1, z2, ... z99
    # z00, z01, ... z99
    #
    # Discovery is silent. Only matches are reported.

    foreach ($i in 0..99) {
        $candidates += "z$i"
        $candidates += ("z{0:D2}" -f $i)
    }

    $candidates = $candidates | Select-Object -Unique

    foreach ($zone in $candidates) {
        $hostName = "$StorageAccount.$zone.blob.storage.azure.net"
        $ips = Resolve-HostSafe -HostName $hostName

        if ($ips.Count -gt 0) {
            $foundEndpoints += [PSCustomObject]@{
                Zone     = $zone
                HostName = $hostName
                IPs      = $ips -join ", "
            }
        }
    }

    return @($foundEndpoints)
}

Clear-Host

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host " Veeam Vault Azure Connectivity Test" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

$storageAccount = Read-Host "Enter Azure Storage Account name only, for example mystorageaccount"
$storageAccount = $storageAccount.Trim().ToLower()

if ([string]::IsNullOrWhiteSpace($storageAccount)) {
    Write-Host ""
    Write-Host "ERROR: Storage Account name must not be empty." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit 1
}

Write-Host ""
Write-Host "Storage Account:" -ForegroundColor Cyan
Write-Host "  $storageAccount"
Write-Host ""

$endpoints = @()

$endpoints += [PSCustomObject]@{
    Name     = "Veeam License Server"
    HostName = "vbr.butler.veeam.com"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "My Veeam Portal"
    HostName = "my.veeam.com"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "Veeam Cloud Portal"
    HostName = "cloud.veeam.com"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "Azure Blob Core"
    HostName = "$storageAccount.blob.core.windows.net"
    Port     = 443
    Note     = "Standard Azure Blob endpoint"
}

$endpoints += [PSCustomObject]@{
    Name     = "Azure Login Windows"
    HostName = "login.windows.net"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "VDC Vault"
    HostName = "vdc-vault.veeamdatacloud.com"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "VDC Vault B2C Login"
    HostName = "vdcvault.b2clogin.com"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "Microsoft Online Login"
    HostName = "login.microsoftonline.com"
    Port     = 443
    Note     = "HTTPS"
}

$endpoints += [PSCustomObject]@{
    Name     = "Veeam Login"
    HostName = "login.veeam.com"
    Port     = 443
    Note     = "HTTPS"
}

Write-Host "Searching for Azure DNS Zone Blob endpoint..." -ForegroundColor Cyan

$dnsZoneEndpoints = Find-AzureDnsZoneBlobEndpoints -StorageAccount $storageAccount

if ($dnsZoneEndpoints.Count -gt 0) {
    Write-Host ""
    Write-Host "Azure DNS Zone Blob endpoint found:" -ForegroundColor Green

    $dnsZoneEndpoints |
        Format-Table Zone, HostName, IPs -AutoSize

    foreach ($dnsZoneEndpoint in $dnsZoneEndpoints) {
        $endpoints += [PSCustomObject]@{
            Name     = "Azure DNS Zone Blob Endpoint $($dnsZoneEndpoint.Zone)"
            HostName = $dnsZoneEndpoint.HostName
            Port     = 443
            Note     = "Discovered by public DNS lookup"
        }
    }
}
else {
    Write-Host "No Azure DNS Zone Blob endpoint found by public DNS lookup." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Note:" -ForegroundColor Yellow
Write-Host "  The incomplete endpoint '$storageAccount.blob.storage.azure.net' is not tested."
Write-Host "  Valid Azure DNS Zone Blob endpoints use this format:"
Write-Host "  $storageAccount.zXX.blob.storage.azure.net"
Write-Host ""

Write-Host "Total endpoints to test: $($endpoints.Count)" -ForegroundColor Cyan
Write-Host ""

Write-Host "Starting connectivity tests..." -ForegroundColor Cyan
Write-Host ""

$results = @()

foreach ($endpoint in $endpoints) {
    Write-Host "Testing $($endpoint.HostName):$($endpoint.Port) ..." -NoNewline

    $result = Test-Endpoint -Endpoint $endpoint
    $results += $result

    if ($result.Status -eq "OK") {
        Write-Host " OK" -ForegroundColor Green
    }
    else {
        Write-Host " FAIL" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host " Result Report" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

$results |
    Format-Table Status, Name, HostName, Port, DNS, TCP, Note -AutoSize

$total = $results.Count
$ok = ($results | Where-Object { $_.Status -eq "OK" }).Count
$fail = ($results | Where-Object { $_.Status -eq "FAIL" }).Count

Write-Host ""
Write-Host "Summary:" -ForegroundColor Cyan
Write-Host "  Total:      $total"
Write-Host "  Successful: $ok" -ForegroundColor Green

if ($fail -eq 0) {
    Write-Host "  Failed:     $fail" -ForegroundColor Green
}
else {
    Write-Host "  Failed:     $fail" -ForegroundColor Red
}

Write-Host ""
Write-Host "Storage Account Summary:" -ForegroundColor Cyan
Write-Host "  Storage Account:        $storageAccount"
Write-Host "  Standard Blob Endpoint: $storageAccount.blob.core.windows.net"

if ($dnsZoneEndpoints.Count -gt 0) {
    Write-Host "  Azure DNS Zone Blob Endpoint(s):" -ForegroundColor Green

    foreach ($dnsZoneEndpoint in $dnsZoneEndpoints) {
        Write-Host "    $($dnsZoneEndpoint.HostName)"
    }
}
else {
    Write-Host "  Azure DNS Zone Blob Endpoint(s): None found by public DNS lookup" -ForegroundColor Yellow
}

if ($fail -gt 0) {
    Write-Host ""
    Write-Host "Failed connections:" -ForegroundColor Red
    Write-Host ""

    $results |
        Where-Object { $_.Status -eq "FAIL" } |
        Format-Table Name, HostName, Port, DNS, TCP, Note -AutoSize

    Write-Host ""
    Write-Host "Interpretation:" -ForegroundColor Yellow
    Write-Host "  DNS = FAIL  -> Hostname could not be resolved."
    Write-Host "  TCP = FAIL  -> Hostname was resolved, but TCP port 443 is not reachable."
    Write-Host ""
    Write-Host "Possible causes:"
    Write-Host "  - Outbound firewall rule blocks the connection"
    Write-Host "  - Proxy is required"
    Write-Host "  - DNS resolution issue"
    Write-Host "  - SSL inspection or network filtering"
    Write-Host "  - Storage Account name is wrong or not publicly resolvable"
}

Write-Host ""
Write-Host "Done." -ForegroundColor Cyan
Read-Host "Press Enter to exit"
