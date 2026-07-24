<#
.NON-PRODUCTION
    Diagnostic script for connectivity testing only.
    This script is intended for troubleshooting and validation, not for production automation.

.SYNOPSIS
    Veeam Vault Azure Connectivity Test with silent Azure DNS Zone Endpoint discovery.

.DESCRIPTION
    Tests outbound connectivity to selected Veeam, Azure and certificate service endpoints.

    The script checks:
    - DNS resolution
    - TCP connectivity

    The script does not check:
    - Authentication
    - Permissions
    - Successful login
    - Blob/container access

.NOTES
    Run this script on the machine from which connectivity must be validated,
    for example the Veeam Backup Server or the Veeam Gateway Server.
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

function Add-Endpoint {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [string]$HostName,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [string]$AppliesTo = "VBR / Gateway",

        [string]$Note = ""
    )

    $script:endpoints += [PSCustomObject]@{
        Name      = $Name
        HostName  = $HostName
        Port      = $Port
        AppliesTo = $AppliesTo
        Note      = $Note
    }
}

function Add-SkippedRequirement {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Destination,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [string]$Reason
    )

    $script:skippedRequirements += [PSCustomObject]@{
        Destination = $Destination
        Port        = $Port
        Reason      = $Reason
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
        Status    = $overallStatus
        AppliesTo = $Endpoint.AppliesTo
        Name      = $Endpoint.Name
        HostName  = $Endpoint.HostName
        Port      = $Endpoint.Port
        DNS       = if ($dnsOk) { "OK" } else { "FAIL" }
        TCP       = if ($tcpOk) { "OK" } else { "FAIL" }
        IPs       = if ($ips.Count -gt 0) { $ips -join ", " } else { "-" }
        Note      = $Endpoint.Note
    }
}

function Find-AzureDnsZoneBlobEndpoints {
    param(
        [Parameter(Mandatory = $true)]
        [string]$StorageAccount
    )

    $foundEndpoints = @()
    $candidates = @()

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
$skippedRequirements = @()

# ---------------------------------------------------------------------
# Veeam Backup Server / Veeam service endpoints
# ---------------------------------------------------------------------

Add-Endpoint `
    -Name "Veeam License Server" `
    -HostName "vbr.butler.veeam.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "Veeam Auto License Update" `
    -HostName "autolk.veeam.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "My Veeam Portal" `
    -HostName "my.veeam.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "Veeam Cloud Portal" `
    -HostName "cloud.veeam.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "Veeam Data Cloud Vault Integration" `
    -HostName "vdc-vault-integration-prod.veeamdatacloud.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "VDC Vault" `
    -HostName "vdc-vault.veeamdatacloud.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "VDC Vault B2C Login" `
    -HostName "vdcvault.b2clogin.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "Veeam Login" `
    -HostName "login.veeam.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

# ---------------------------------------------------------------------
# Microsoft / Azure login endpoints
# ---------------------------------------------------------------------

Add-Endpoint `
    -Name "Microsoft Online Login" `
    -HostName "login.microsoftonline.com" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

Add-Endpoint `
    -Name "Azure Login Windows" `
    -HostName "login.windows.net" `
    -Port 443 `
    -AppliesTo "VBR" `
    -Note "HTTPS"

# ---------------------------------------------------------------------
# Azure Blob endpoints
# ---------------------------------------------------------------------

Add-Endpoint `
    -Name "Azure Blob Core" `
    -HostName "$storageAccount.blob.core.windows.net" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "Standard Azure Blob endpoint"

# Silent Azure DNS Zone Endpoint discovery.
# Only show output if there is a match.

$dnsZoneEndpoints = Find-AzureDnsZoneBlobEndpoints -StorageAccount $storageAccount

if ($dnsZoneEndpoints.Count -gt 0) {
    Write-Host "Azure DNS Zone Blob endpoint found:" -ForegroundColor Green

    $dnsZoneEndpoints |
        Format-Table Zone, HostName, IPs -AutoSize

    foreach ($dnsZoneEndpoint in $dnsZoneEndpoints) {
        Add-Endpoint `
            -Name "Azure DNS Zone Blob Endpoint $($dnsZoneEndpoint.Zone)" `
            -HostName $dnsZoneEndpoint.HostName `
            -Port 443 `
            -AppliesTo "VBR / Gateway" `
            -Note "Discovered by public DNS lookup"
    }
}

# Wildcard from requirement.
# This is not directly testable as a literal hostname.

Add-SkippedRequirement `
    -Destination "* .blob.storage.azure.net" `
    -Port 443 `
    -Reason "Wildcard cannot be tested directly. Valid format is <storage-account>.zXX.blob.storage.azure.net and is discovered silently."

# ---------------------------------------------------------------------
# Certificate / CRL / OCSP endpoints from the screenshot
# ---------------------------------------------------------------------

Add-Endpoint `
    -Name "DigiCert CA Certificates" `
    -HostName "cacerts.digicert.com" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "Certificate service"

Add-Endpoint `
    -Name "GeoTrust CA Certificates" `
    -HostName "cacerts.geotrust.com" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "Certificate service"

Add-Endpoint `
    -Name "Microsoft CA Issuers" `
    -HostName "caissuers.microsoft.com" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "Certificate service"

Add-Endpoint `
    -Name "DigiCert CRL3" `
    -HostName "crl3.digicert.com" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "Certificate Revocation List"

Add-Endpoint `
    -Name "DigiCert CRL4" `
    -HostName "crl4.digicert.com" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "Certificate Revocation List"

Add-Endpoint `
    -Name "DigiCert OCSP" `
    -HostName "ocsp.digicert.com" `
    -Port 443 `
    -AppliesTo "VBR / Gateway" `
    -Note "OCSP"

Add-Endpoint `
    -Name "Microsoft OCSP" `
    -HostName "oneocsp.microsoft.com" `
    -Port 80 `
    -AppliesTo "VBR / Gateway" `
    -Note "OCSP over HTTP"

# ---------------------------------------------------------------------
# Wildcard requirements from screenshot
# ---------------------------------------------------------------------

Add-SkippedRequirement `
    -Destination "*.s2.us" `
    -Port 80 `
    -Reason "Wildcard cannot be tested directly without a concrete hostname."

Add-SkippedRequirement `
    -Destination "*.amazontrust.com" `
    -Port 80 `
    -Reason "Wildcard cannot be tested directly without a concrete hostname."

# ---------------------------------------------------------------------
# De-duplicate endpoints by HostName + Port
# ---------------------------------------------------------------------

$endpoints = $endpoints |
    Sort-Object HostName, Port -Unique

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
    Format-Table Status, AppliesTo, Name, HostName, Port, DNS, TCP, Note -AutoSize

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

if ($fail -gt 0) {
    Write-Host ""
    Write-Host "Failed connections:" -ForegroundColor Red
    Write-Host ""

    $results |
        Where-Object { $_.Status -eq "FAIL" } |
        Format-Table AppliesTo, Name, HostName, Port, DNS, TCP, Note -AutoSize

    Write-Host ""
    Write-Host "Interpretation:" -ForegroundColor Yellow
    Write-Host "  DNS = FAIL  -> Hostname could not be resolved."
    Write-Host "  TCP = FAIL  -> Hostname was resolved, but TCP port is not reachable."
    Write-Host ""
    Write-Host "Possible causes:"
    Write-Host "  - Outbound firewall rule blocks the connection"
    Write-Host "  - Proxy is required"
    Write-Host "  - DNS resolution issue"
    Write-Host "  - SSL inspection or network filtering"
    Write-Host "  - Storage Account name is wrong or not publicly resolvable"
}

if ($skippedRequirements.Count -gt 0) {
    Write-Host ""
    Write-Host "Requirements not directly testable:" -ForegroundColor Yellow
    Write-Host ""

    $skippedRequirements |
        Format-Table Destination, Port, Reason -AutoSize
}

Write-Host ""
Write-Host "Done." -ForegroundColor Cyan
Read-Host "Press Enter to exit"
