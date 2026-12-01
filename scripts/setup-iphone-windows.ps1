[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Distribution,
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$port = 27015
$ruleName = 'Vie-IPhone-WSL-USBMux'
$wslArgs = @()
if ($Distribution) {
    $wslArgs += @('--distribution', $Distribution)
}

if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    throw 'Install WSL 2 and Ubuntu first. See the Windows iPhone setup in README.md.'
}
$routes = & wsl.exe @wslArgs --exec ip -4 route show default
if ($LASTEXITCODE -ne 0) {
    throw 'Could not start Ubuntu on WSL. Run wsl --list --verbose and check the selected distribution.'
}

if (-not (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) {
    throw "Apple usbmux is not listening on 127.0.0.1:$port. Open Apple Devices, unlock the iPhone, and confirm it appears there. If using usbipd, detach the iPhone first."
}
Write-Host "Apple usbmux is listening on 127.0.0.1:$port."

$networkMode = & wsl.exe @wslArgs --exec sh -c 'if command -v wslinfo >/dev/null; then wslinfo --networking-mode; fi'
if ($networkMode -eq 'mirrored') {
    Write-Host 'WSL uses mirrored networking. Use 127.0.0.1:27015 from WSL.'
    return
}

$gateway = $routes | Select-String '^default via (\d+\.\d+\.\d+\.\d+)\b' | Select-Object -First 1
if (-not $gateway) {
    throw 'WSL has no IPv4 gateway. Check that Ubuntu is running in WSL 2 with NAT or mirrored networking.'
}
$listenAddress = $gateway.Matches[0].Groups[1].Value
$adapter = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $listenAddress -ErrorAction SilentlyContinue |
    Where-Object { $_.InterfaceAlias -like 'vEthernet (WSL*)' } | Select-Object -First 1
if (-not $adapter) {
    throw "The WSL gateway $listenAddress does not belong to a Windows WSL adapter. Check WSL networking settings."
}

$proxyRows = & netsh.exe interface portproxy show v4tov4
if ($LASTEXITCODE -ne 0) {
    throw 'Could not read the Windows portproxy configuration.'
}
$escapedAddress = [regex]::Escape($listenAddress)
$proxy = $proxyRows | Select-String "^\s*$escapedAddress\s+$port\s+(\S+)\s+(\d+)\s*$" | Select-Object -First 1
if ($proxy -and ($proxy.Matches[0].Groups[1].Value -ne '127.0.0.1' -or $proxy.Matches[0].Groups[2].Value -ne "$port")) {
    throw "An existing portproxy at ${listenAddress}:$port forwards to a different service. Review netsh interface portproxy show v4tov4."
}

if ($Check) {
    if (-not $proxy -or -not (Get-NetTCPConnection -LocalAddress $listenAddress -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) {
        throw "WSL relay is not listening on ${listenAddress}:$port. Run this script in Administrator PowerShell without -Check."
    }
    Write-Host "WSL relay is listening on ${listenAddress}:$port. Run bash scripts/check-iphone-wsl.sh to check pairing."
    return
}

if (-not $PSCmdlet.ShouldProcess("${listenAddress}:$port", 'Configure the WSL usbmux relay and firewall rule')) {
    return
}
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script in Administrator PowerShell, or use -Check for a read-only check.'
}

$firewall = @{
    Name = $ruleName
    Enabled = 'True'
    Direction = 'Inbound'
    Action = 'Allow'
    InterfaceAlias = $adapter.InterfaceAlias
    LocalAddress = $listenAddress
    RemoteAddress = 'LocalSubnet4'
    Protocol = 'TCP'
    LocalPort = $port
}
if (Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue) {
    Set-NetFirewallRule @firewall | Out-Null
} else {
    New-NetFirewallRule @firewall -DisplayName 'Vie iPhone WSL usbmux relay' | Out-Null
}

if (-not $proxy) {
    & netsh.exe interface portproxy add v4tov4 "listenaddress=$listenAddress" "listenport=$port" 'connectaddress=127.0.0.1' "connectport=$port"
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not configure the portproxy. Check that the Windows IP Helper service is running.'
    }
}
if (-not (Get-NetTCPConnection -LocalAddress $listenAddress -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) {
    throw "The portproxy is configured but ${listenAddress}:$port is not listening. Check that the Windows IP Helper service is running and rerun -Check."
}
Write-Host "WSL relay configured at ${listenAddress}:$port. Run bash scripts/check-iphone-wsl.sh to check pairing."
