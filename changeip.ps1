#Requires -RunAsAdministrator

<#
.SYNOPSIS
    Find a network interface by IPv4 address and change its DNS servers.
    ด้านล่างเป็น PowerShell Script ที่ค้นหา Network Interface จาก IP Address 192.168.10.10 แล้วเปลี่ยนเฉพาะ DNS Server ของ Interface นั้น โดยไม่เปลี่ยน IP Address, Subnet Mask หรือ Default Gateway

.EXAMPLE
    .\changeip.ps1 "192.168.1.29" "192.168.1.23" "192.168.1.24"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$InterfaceIPAddress,

    [Parameter(Mandatory = $true, Position = 1)]
    [string]$PrimaryDNS,

    [Parameter(Mandatory = $true, Position = 2)]
    [string]$SecondaryDNS
)

$ErrorActionPreference = "Stop"

function Test-IPv4Address {
    param (
        [Parameter(Mandatory = $true)]
        [string]$Address
    )

    $ParsedAddress = $null

    if (-not [System.Net.IPAddress]::TryParse(
        $Address,
        [ref]$ParsedAddress
    )) {
        return $false
    }

    return (
        $ParsedAddress.AddressFamily -eq
        [System.Net.Sockets.AddressFamily]::InterNetwork
    )
}

try {
    # Validate all input addresses.
    if (-not (Test-IPv4Address -Address $InterfaceIPAddress)) {
        throw "Invalid interface IPv4 address: $InterfaceIPAddress"
    }

    if (-not (Test-IPv4Address -Address $PrimaryDNS)) {
        throw "Invalid primary DNS IPv4 address: $PrimaryDNS"
    }

    if (-not (Test-IPv4Address -Address $SecondaryDNS)) {
        throw "Invalid secondary DNS IPv4 address: $SecondaryDNS"
    }

    Write-Host ""
    Write-Host "Searching for network interface..." -ForegroundColor Cyan
    Write-Host "Target IPv4 address : $InterfaceIPAddress"

    $GetIPParameters = @{
        IPAddress     = $InterfaceIPAddress
        AddressFamily = "IPv4"
        ErrorAction   = "SilentlyContinue"
    }

    # Find interface by configured IPv4 address.
    $IPConfigurations = @(
        Get-NetIPAddress @GetIPParameters
    )

    if ($IPConfigurations.Count -eq 0) {
        throw "No network interface was found with IP address $InterfaceIPAddress"
    }

    if ($IPConfigurations.Count -gt 1) {
        $MatchedInterfaces = @(
            $IPConfigurations | ForEach-Object {
                "$($_.InterfaceAlias) (Index $($_.InterfaceIndex))"
            }
        )

        throw (
            "Multiple interfaces were found: " +
            ($MatchedInterfaces -join ", ")
        )
    }

    $IPConfiguration = $IPConfigurations[0]
    $InterfaceIndex  = $IPConfiguration.InterfaceIndex
    $InterfaceAlias  = $IPConfiguration.InterfaceAlias

    Write-Host ""
    Write-Host "Interface found:" -ForegroundColor Green
    Write-Host "Interface alias : $InterfaceAlias"
    Write-Host "Interface index : $InterfaceIndex"
    Write-Host "IP address      : $InterfaceIPAddress"

    $GetDNSParameters = @{
        InterfaceIndex = $InterfaceIndex
        AddressFamily  = "IPv4"
        ErrorAction    = "Stop"
    }

    $OldDNSServers = @(
        (Get-DnsClientServerAddress @GetDNSParameters).ServerAddresses
    )

    if ($OldDNSServers.Count -gt 0) {
        Write-Host "Current DNS     : $($OldDNSServers -join ', ')"
    }
    else {
        Write-Host "Current DNS     : No DNS servers configured"
    }

    Write-Host ""
    Write-Host "Changing DNS servers..." -ForegroundColor Yellow
    Write-Host "Primary DNS     : $PrimaryDNS"
    Write-Host "Secondary DNS   : $SecondaryDNS"

    $SetDNSParameters = @{
        InterfaceIndex = $InterfaceIndex
        ServerAddresses = @(
            $PrimaryDNS
            $SecondaryDNS
        )
        ErrorAction = "Stop"
    }

    # Change only DNS server addresses.
    Set-DnsClientServerAddress @SetDNSParameters

    # Read the configuration again for verification.
    $NewDNSServers = @(
        (Get-DnsClientServerAddress @GetDNSParameters).ServerAddresses
    )

    $DNSIsCorrect = (
        $NewDNSServers.Count -eq 2 -and
        $NewDNSServers[0] -eq $PrimaryDNS -and
        $NewDNSServers[1] -eq $SecondaryDNS
    )

    if (-not $DNSIsCorrect) {
        throw (
            "DNS verification failed. Current DNS addresses: " +
            ($NewDNSServers -join ", ")
        )
    }

    Write-Host ""
    Write-Host "DNS configuration updated successfully." `
        -ForegroundColor Green

    Write-Host ""
    Write-Host "Final configuration:"
    Write-Host "Interface alias : $InterfaceAlias"
    Write-Host "Interface index : $InterfaceIndex"
    Write-Host "IP address      : $InterfaceIPAddress"
    Write-Host "Primary DNS     : $($NewDNSServers[0])"
    Write-Host "Secondary DNS   : $($NewDNSServers[1])"

    exit 0
}
catch {
    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
