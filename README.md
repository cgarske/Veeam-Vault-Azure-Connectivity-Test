# Veeam Vault Azure Connectivity Test

![Version](https://img.shields.io/badge/version-1.1-blue) ![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207.x-5391FE)

A PowerShell diagnostic script that checks whether a Veeam Backup & Replication (VBR) server or Veeam gateway server can reach the endpoints required for **Veeam Data Cloud Vault** backed by **Azure Blob Storage**.

> [!WARNING]
> **Non-production tool.** This script is meant for troubleshooting and pre-deployment validation only. It is not intended for production automation.

## What it does

For every endpoint, the script checks:

| Check | Description |
|-------|-------------|
| **DNS** | Whether the hostname resolves with the internal DNS of the machine |
| **Public DNS** | Only if the internal DNS fails: whether the name resolves via a public DNS server (default `8.8.8.8`). Shows whether the problem is the internal DNS or the name itself |
| **TCP** | Whether a TCP connection to the port can be established (IPv4 and IPv6, up to 3 resolved addresses) |
| **TLS** | For HTTPS service endpoints: TLS 1.2 handshake, certificate trust, name match and issuer. Detects possible **SSL inspection** |
| **HTTP** | For the Azure Blob endpoint: a direct HTTPS `HEAD` request. Any HTTP answer from Azure proves that the endpoint is reachable end to end |
| **Proxy** *(optional)* | HTTP(S) `HEAD` request through the Windows system proxy (`-TestProxy`) |

It does **not** check:

- Authentication or login
- Permissions
- Blob or container access

A green result means "the network path is open", not "Veeam Vault will work".

### Why not ping?

Azure Storage does not answer ICMP, so `ping <account>.blob.core.windows.net` always fails, even when everything works. The script tests the endpoint the way Veeam uses it instead: DNS, TCP 443, TLS and an HTTPS request.

## Features

- Tests Veeam licensing, portal and Vault integration endpoints
- Tests Microsoft Entra ID (Azure AD) login endpoints
- Tests the Azure Blob endpoint of your storage account, with automatic **Azure DNS zone endpoint discovery** and an **HTTPS reachability test**
- **Public DNS comparison** for names that do not resolve internally
- Tests certificate, CRL and OCSP endpoints on port 443 **and** port 80
- Tests sample hosts for the wildcard requirement `*.amazontrust.com`
- TLS issuer check to spot SSL inspection
- Optional proxy test using the Windows system proxy and default credentials
- Results grouped by category, colored console output, summary and interpretation
- Export to **CSV** or **JSON**
- Exit codes for use in scripts and monitoring
- Fully non-interactive mode for remote or scheduled runs

## Requirements

- Windows with **Windows PowerShell 5.1** or **PowerShell 7.x**
- Outbound DNS resolution on the machine being tested
- No administrator rights and no additional modules required
- For the public DNS comparison: the `Resolve-DnsName` cmdlet (included in Windows 8 / Server 2012 and later) and outbound DNS (UDP/TCP 53) to the public DNS server. If either is missing, the comparison is reported as `N/A` and everything else still works

## Usage

1. Copy `Test-VeeamVaultConnectivity.ps1` to the machine you want to validate, e.g. the **Veeam Backup Server** or **Veeam Gateway Server**.
2. If the file was downloaded from the internet, unblock it:

   ```powershell
   Unblock-File .\Test-VeeamVaultConnectivity.ps1
   ```

3. Run it.

**Interactive** (prompts for the storage account name):

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\Test-VeeamVaultConnectivity.ps1
```

**With parameters:**

```powershell
.\Test-VeeamVaultConnectivity.ps1 -StorageAccount mystorageaccount
```

**Unattended, with proxy test and CSV export:**

```powershell
.\Test-VeeamVaultConnectivity.ps1 -StorageAccount mystorageaccount -TestProxy -ExportPath .\result.csv -NoPause
```

**With your own public DNS server** (e.g. when only a specific resolver is allowed outbound):

```powershell
.\Test-VeeamVaultConnectivity.ps1 -StorageAccount mystorageaccount -PublicDnsServer 1.1.1.1
```

Use `-NoPause` whenever the script runs without someone at the console (scheduled task, remote session, RMM tool), so it does not wait for Enter.

> [!TIP]
> If PowerShell blocks the script because of the execution policy, run `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` as a **separate** command first, or use the `powershell.exe -ExecutionPolicy Bypass -File ...` call shown above.

### Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `-StorageAccount` | Azure storage account name. A full blob URL is accepted and reduced to the account name. Prompts if omitted. | – |
| `-TimeoutMs` | Timeout per connection attempt in milliseconds (500–60000) | `5000` |
| `-SkipTlsCheck` | Skips the TLS handshake and issuer check | off |
| `-TestProxy` | Additionally tests each endpoint through the Windows system proxy | off |
| `-PublicDnsServer` | Public DNS server used for the comparison when the internal DNS fails | `8.8.8.8` |
| `-SkipPublicDnsCheck` | Skips the public DNS comparison | off |
| `-ExportPath` | Exports results. `.json` → JSON, any other extension → CSV (delimiter follows the system culture, so Excel opens it correctly) | – |
| `-NoPause` | Does not wait for Enter before exiting | off |

Full help is available via:

```powershell
Get-Help .\Test-VeeamVaultConnectivity.ps1 -Full
```

### Exit codes

| Code | Meaning |
|------|---------|
| `0` | All endpoints OK |
| `1` | At least one endpoint failed |
| `2` | Invalid input (e.g. invalid storage account name) |
| `3` | No failures, but at least one warning |

## Tested endpoints

### Veeam services

| Endpoint | Port | Applies to | TLS check |
|----------|------|------------|-----------|
| `vbr.butler.veeam.com` | 443 | VBR | ✔ |
| `autolk.veeam.com` | 443 | VBR | ✔ |
| `my.veeam.com` | 443 | VBR | ✔ |
| `cloud.veeam.com` | 443 | VBR | ✔ |
| `vdc-vault-integration-prod.veeamdatacloud.com` | 443 | VBR | ✔ |
| `vdc-vault.veeamdatacloud.com` | 443 | VBR | ✔ |
| `vdcvault.b2clogin.com` | 443 | VBR | ✔ |
| `login.veeam.com` | 443 | VBR | ✔ |

### Microsoft login

| Endpoint | Port | Applies to | TLS check |
|----------|------|------------|-----------|
| `login.microsoftonline.com` | 443 | VBR | ✔ |
| `login.windows.net` | 443 | VBR | ✔ |

### Azure Blob Storage

| Endpoint | Port | Applies to | TLS check | HTTPS test |
|----------|------|------------|-----------|------------|
| `<account>.blob.core.windows.net` **or** `<account>.z<N>.blob.storage.azure.net` | 443 | VBR / Gateway | ✔ | ✔ |

### Certificate services (CA / CRL / OCSP)

Tested on **443** (as listed in the requirements) and on **80** (the port normally used for CRL, OCSP and CA issuer downloads).

| Endpoint | Ports | Applies to |
|----------|-------|------------|
| `cacerts.digicert.com` | 443, 80 | VBR / Gateway |
| `cacerts.geotrust.com` | 443, 80 | VBR / Gateway |
| `caissuers.microsoft.com` | 443, 80 | VBR / Gateway |
| `crl3.digicert.com` | 443, 80 | VBR / Gateway |
| `crl4.digicert.com` | 443, 80 | VBR / Gateway |
| `ocsp.digicert.com` | 443, 80 | VBR / Gateway |
| `oneocsp.microsoft.com` | 80 | VBR / Gateway |

### Wildcard requirements (sample hosts)

Wildcards cannot be tested as literal hostnames, so known hosts are tested as samples. The wildcard rules themselves should still be verified in the firewall.

| Wildcard | Port | Sample hosts tested |
|----------|------|---------------------|
| `*.amazontrust.com` | 80 | Root CA 1 and Starfield Root G2 OCSP/CRL (`ocsp.rootca1`, `crl.rootca1`, `ocsp.rootg2`, `crl.rootg2`) and Amazon RSA 2048 M01/M04 OCSP/CRL (`ocsp.r2m01`, `crl.r2m01`, `ocsp.r2m04`, `crl.r2m04`) |
| `*.ss2.us` | 80 | None (no verified sample host) |
| `*.blob.storage.azure.net` | 443 | Discovered automatically (see below) |

The Amazon RSA 2048 M01/M04 intermediates issue the certificates of several Veeam endpoints (for example `vbr.butler.veeam.com`, `my.veeam.com` and `login.veeam.com`), so their OCSP/CRL hosts are the most relevant ones. All Amazon hostnames are taken from the official [Amazon Trust Services CRL and OCSP endpoint list](https://www.amazontrust.com/repository/crl-and-ocsp-endpoints).

> [!NOTE]
> Some requirement lists name `*.s2.us`. This is most likely a typo for `*.ss2.us` (Starfield). Verify against the current Veeam documentation.

## Azure Blob endpoint formats

A storage account uses **one** of two hostname formats, depending on how it was created:

| Format | Example | Notes |
|--------|---------|-------|
| **Standard endpoint** | `<account>.blob.core.windows.net` | Used by almost all storage accounts |
| **Azure DNS zone endpoint** | `<account>.z<N>.blob.storage.azure.net` (N = 1 to 50, no zero padding) | Allows many more storage accounts per subscription and region. In preview; retirement announced by Microsoft for March 2027 |

An account with a DNS zone endpoint has **no** `blob.core.windows.net` name, and the zone number cannot be derived from the account name. For Veeam Vault the storage account is managed by Veeam, so the firewall should allow both `*.blob.core.windows.net` and `*.blob.storage.azure.net` on port 443.

The script finds the right endpoint in this order and stops at the first match:

1. Standard endpoint via the internal DNS
2. DNS zone endpoint `z1`–`z50` via the internal DNS
3. Standard endpoint via the public DNS server
4. DNS zone endpoint `z1`–`z50` via the public DNS server

If the endpoint is only found via public DNS (steps 3–4), it is still tested. The report then shows `DNS = FAIL`, `PublicDNS = OK` and points to an internal DNS problem. If nothing is found, the standard endpoint is reported as `DNS = FAIL` with a hint to check the account name or private endpoint DNS.

## Interpreting results

| Result | Meaning |
|--------|---------|
| `DNS = FAIL` | The hostname could not be resolved with the internal DNS |
| `PublicDNS = OK` | The name exists publicly: **internal DNS problem** (forwarder, `privatelink` zone, DNS filtering) |
| `PublicDNS = FAIL` | The name does not exist publicly either (wrong name, or only reachable privately) |
| `PublicDNS = N/A` | Public DNS server not reachable (outbound DNS blocked) or `Resolve-DnsName` not available |
| `TCP = FAIL` | The hostname resolved, but the port is not reachable |
| `TLS = FAIL` | TCP works, but the TLS handshake failed (filtering, IPS, TLS policy) |
| `TLS = WARN` | Certificate untrusted, name mismatch, or issued by an unknown CA (**possible SSL inspection**) |
| `HTTP = OK` | Azure answered the HTTPS request. Status codes like `400`, `403` or `404` are **expected** because the request is not authenticated; the answer itself proves reachability |
| `HTTP = FAIL` | TLS works, but no HTTP answer came back |
| `Status = WARN` with *Reachable via proxy only* | Direct connection fails, but the endpoint works through the system proxy |

The **TLS details** table shows the certificate issuer for each HTTPS endpoint. If it shows your firewall vendor or an internal CA instead of DigiCert, Microsoft, Amazon etc., the traffic is being inspected. Veeam Vault connections should be excluded from SSL inspection.

Common causes of failures:

- An outbound firewall rule blocks the connection
- A proxy is required for outbound traffic (run again with `-TestProxy`)
- DNS resolution issues (internal DNS, conditional forwarders, split DNS, `privatelink.blob.core.windows.net` zones)
- SSL inspection or other network filtering
- Wrong storage account name, or the account is only reachable via private endpoints

### Notes on the proxy test

- Uses the Windows system proxy (WinINET / auto-config) and the current user's default credentials.
- Any HTTP response from the target counts as reachable. `407`, `502` and `504` are treated as failures because they usually come from the proxy itself.
- A `403` may also come from the proxy blocking the request; check the `ProxyDetail` column.

### Manual checks

To verify a single endpoint by hand:

```powershell
# DNS: internal vs. public
Resolve-DnsName mystorageaccount.blob.core.windows.net
Resolve-DnsName mystorageaccount.blob.core.windows.net -Server 8.8.8.8

# TCP 443
Test-NetConnection mystorageaccount.blob.core.windows.net -Port 443

# HTTPS (shows certificate issuer and HTTP status; 400/403/404 = reachable)
curl.exe -sv https://mystorageaccount.blob.core.windows.net/ -o NUL
```

## Example output

```
==============================================
 Result Report
==============================================

   Category: Veeam

Status AppliesTo Name                 HostName             Port DNS TCP TLS HTTP
------ --------- ----                 --------             ---- --- --- --- ----
OK     VBR       Veeam License Server vbr.butler.veeam.com  443 OK  OK  OK  -
...

   Category: Azure Blob

Status AppliesTo     Name                           HostName                               Port DNS TCP TLS HTTP
------ ---------     ----                           --------                               ---- --- --- --- ----
OK     VBR / Gateway Azure Blob (standard endpoint) mystorageaccount.blob.core.windows.net  443 OK  OK  OK  OK

Summary:
  Total:      32
  Successful: 32
  Warnings:   0
  Failed:     0

Storage Account Summary:
  Storage Account: mystorageaccount
  Blob Endpoint:   mystorageaccount.blob.core.windows.net (standard endpoint)
  Resolved via:    internal DNS
  HTTPS test:      HTTP 400 - Azure answered, endpoint is reachable
```

## Limitations

- The TLS check only uses TLS 1.2 and does not check certificate revocation.
- The "unknown issuer" detection is based on a list of common public CAs and is a hint, not proof.
- The HTTPS test is only performed for the Azure Blob endpoint.
- The public DNS comparison needs outbound DNS to the public DNS server; in locked-down networks it reports `N/A`.
- The proxy test does not use proxy settings configured inside Veeam itself.
- The endpoint list reflects the requirements at the time of writing. Always compare it with the current Veeam documentation.

## Changelog

### v1.1

- Added parameters: `-StorageAccount`, `-TimeoutMs`, `-SkipTlsCheck`, `-TestProxy`, `-PublicDnsServer`, `-SkipPublicDnsCheck`, `-ExportPath`, `-NoPause`
- Added TLS handshake and certificate issuer check (SSL inspection detection)
- Added direct HTTPS test for the Azure Blob endpoint (replacement for ping, which Azure Storage does not answer)
- Added public DNS comparison for names that do not resolve internally
- Azure Blob discovery now also uses public DNS to detect internal DNS problems
- Added optional proxy test via the Windows system proxy
- Added CSV / JSON export
- Added exit codes
- Storage account name validation; full blob URLs are accepted
- DNS zone discovery limited to `z1`–`z50` (the documented range), runs only if the standard endpoint does not resolve, stops at the first match
- Certificate endpoints are tested on port 80 in addition to 443
- Sample hosts for `*.amazontrust.com`, including the OCSP/CRL hosts of the Amazon intermediates that issue Veeam certificates
- TCP test connects to the resolved addresses directly (IPv4 and IPv6)
- Results keep their logical order and are grouped by category
- Fixed comment-based help (`Get-Help` now works)
- Removed `Clear-Host`

### v1.0

- Initial version: DNS and TCP tests, silent Azure DNS zone endpoint discovery

## Disclaimer

This project is not affiliated with, endorsed by, or supported by Veeam Software or Microsoft. Use at your own risk. The script only performs DNS lookups, TCP/TLS connection attempts and HTTP `HEAD` requests; it makes no changes to the system apart from writing the optional export file.

## License

Add your preferred license here (e.g. MIT).
