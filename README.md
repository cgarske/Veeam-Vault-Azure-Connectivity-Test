# Veeam Vault Azure Connectivity Test

A PowerShell diagnostic script that checks whether a Veeam Backup & Replication (VBR) server or Veeam gateway server can reach the endpoints required for **Veeam Data Cloud Vault** backed by **Azure Blob Storage**.

> [!WARNING]
> **Non-production tool.** This script is meant for troubleshooting and pre-deployment validation only. It is not intended for production automation.

## What it does

For every endpoint, the script checks:

| Check | Description |
|-------|-------------|
| **DNS** | Whether the hostname resolves to at least one IP address |
| **TCP** | Whether a TCP connection to the given port can be established (5 s timeout) |

It does **not** check:

- Authentication or login
- Permissions
- Blob or container access
- TLS handshake / SSL inspection
- Proxy-based connectivity (connections are made directly)

A green result therefore means "the network path is open", not "Veeam Vault will work".

## Features

- Tests Veeam licensing, portal and Vault integration endpoints
- Tests Microsoft Entra ID (Azure AD) login endpoints
- Tests the standard Azure Blob endpoint of your storage account (`<account>.blob.core.windows.net`)
- **Silent Azure DNS zone endpoint discovery:** probes `<account>.zXX.blob.storage.azure.net` via public DNS and adds any match to the test list automatically
- Tests certificate, CRL and OCSP endpoints (DigiCert, GeoTrust, Microsoft)
- Lists wildcard requirements that cannot be tested directly
- Colored console output with a summary and an interpretation of failures

## Requirements

- Windows with **Windows PowerShell 5.1** or **PowerShell 7.x**
- Outbound DNS resolution on the machine being tested
- No administrator rights and no additional modules required

## Usage

1. Copy the script to the machine you want to validate, e.g. the **Veeam Backup Server** or **Veeam Gateway Server**.
2. If the file was downloaded from the internet, unblock it:

   ```powershell
   Unblock-File .\Test-VeeamVaultConnectivity.ps1
   ```

3. Run it:

   ```powershell
   powershell.exe -ExecutionPolicy Bypass -File .\Test-VeeamVaultConnectivity.ps1
   ```

4. When prompted, enter the **Azure storage account name only** (for example `mystorageaccount`, not the full URL).

The script is interactive and waits for **Enter** before closing.

## Tested endpoints

### Veeam services

| Endpoint | Port | Applies to |
|----------|------|------------|
| `vbr.butler.veeam.com` | 443 | VBR |
| `autolk.veeam.com` | 443 | VBR |
| `my.veeam.com` | 443 | VBR |
| `cloud.veeam.com` | 443 | VBR |
| `vdc-vault-integration-prod.veeamdatacloud.com` | 443 | VBR |
| `vdc-vault.veeamdatacloud.com` | 443 | VBR |
| `vdcvault.b2clogin.com` | 443 | VBR |
| `login.veeam.com` | 443 | VBR |

### Microsoft login

| Endpoint | Port | Applies to |
|----------|------|------------|
| `login.microsoftonline.com` | 443 | VBR |
| `login.windows.net` | 443 | VBR |

### Azure Blob Storage

| Endpoint | Port | Applies to |
|----------|------|------------|
| `<account>.blob.core.windows.net` | 443 | VBR / Gateway |
| `<account>.zXX.blob.storage.azure.net` (only if discovered) | 443 | VBR / Gateway |

### Certificate services (CA / CRL / OCSP)

| Endpoint | Port | Applies to |
|----------|------|------------|
| `cacerts.digicert.com` | 443 | VBR / Gateway |
| `cacerts.geotrust.com` | 443 | VBR / Gateway |
| `caissuers.microsoft.com` | 443 | VBR / Gateway |
| `crl3.digicert.com` | 443 | VBR / Gateway |
| `crl4.digicert.com` | 443 | VBR / Gateway |
| `ocsp.digicert.com` | 443 | VBR / Gateway |
| `oneocsp.microsoft.com` | 80 | VBR / Gateway |

### Not directly testable (wildcards)

| Destination | Port |
|-------------|------|
| `*.blob.storage.azure.net` | 443 |
| `*.s2.us` | 80 |
| `*.amazontrust.com` | 80 |

Wildcards cannot be tested as literal hostnames. They are listed in the report so they can be verified in the firewall rule set manually.

## Azure DNS zone endpoints

Storage accounts created with **Azure DNS zone endpoints** do not use `<account>.blob.core.windows.net`. Instead their hostname looks like:

```
<account>.z<NN>.blob.storage.azure.net
```

The zone number is not known in advance, so the script resolves the candidate names via public DNS. Only matches are displayed and added to the test list. If no match is found, nothing is shown.

## Interpreting results

| Result | Meaning |
|--------|---------|
| `DNS = FAIL` | The hostname could not be resolved |
| `DNS = OK`, `TCP = FAIL` | The hostname resolved, but the port is not reachable |
| `DNS = OK`, `TCP = OK` | The network path is open |

Common causes of failures:

- An outbound firewall rule blocks the connection
- A proxy is required for outbound traffic
- DNS resolution issues (internal DNS, conditional forwarders, split DNS)
- SSL inspection or other network filtering
- Wrong storage account name, or the account is not publicly resolvable (e.g. private endpoints only)

## Example output

```
==============================================
 Result Report
==============================================

Status AppliesTo     Name                     HostName                              Port DNS TCP  Note
------ ---------     ----                     --------                              ---- --- ---  ----
OK     VBR           Veeam License Server     vbr.butler.veeam.com                   443 OK  OK   HTTPS
FAIL   VBR / Gateway Azure Blob Core          mystorageaccount.blob.core.windows.net 443 OK  FAIL Standard Azure Blob endpoint
...

Summary:
  Total:      18
  Successful: 17
  Failed:     1
```

## Limitations

- Direct TCP only; proxies configured in Windows or in Veeam are not used.
- A successful TCP connection does not prove that TLS succeeds (e.g. with SSL inspection).
- The endpoint list reflects the requirements at the time of writing. Always compare it with the current Veeam documentation.

## Disclaimer

This project is not affiliated with, endorsed by, or supported by Veeam Software or Microsoft. Use at your own risk. The script only performs read-only DNS lookups and TCP connection attempts; it makes no changes to the system.

## License

MIT

