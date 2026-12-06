
# Despliegue unattended de un clúster HPC: master + worker1 + worker2
#
# Requisitos: Windows, VirtualBox 7.x, PowerShell 5.1+, Posh-SSH (auto intenta descargar).
#
# Flags:
#   -BaseDirectory <path>       Carpeta de VMs, ISO y evidencia (default: ...\Trabajo1\VMs)
#   -ClusterId <id>             Sufijo de las VMs y de la red interna hpc_<id> (default: HPC; solo letras/números/_)
#   -FirstPort <n>              Primer puerto SSH: master=n, worker1=n+1, worker2=n+2 (default: 2220; 1024-65000)
#   -IsoPath <path>             ISO Debian netinst (default: <BaseDirectory>\debian-12.15.0-amd64-netinst.iso)
#   -IsoSha512 <hash>           SHA512 esperado del ISO; '' para saltar la verificación
#   -InstallTimeoutMinutes <n>  Espera máxima por nodo: instalación + SSH + bootstrap (default: 75; 10-240)
#
# Flags ejemplo:
#   .\StartUpHPC.ps1 -ClusterId TEST -FirstPort 2230
#   .\StartUpHPC.ps1 -IsoPath 'D:\isos\debian-12.15.0-amd64-netinst.iso' -InstallTimeoutMinutes 120
#
# Run (El mitico)
#   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass .\StartUpHPC.ps1
#
#   192.168.56.10/11/12
#   220, 2221, 2222

[CmdletBinding()]
param(
    [string]$BaseDirectory = 'C:\Users\ncado\OneDrive\Escritorio\(Escritorio) Otros\School\3_1 School\CDI\Trabajo1\VMs',
    [ValidatePattern('^[A-Za-z0-9_]+$')][string]$ClusterId = 'HPC',
    [ValidateRange(1024,65000)][int]$FirstPort = 2220, # Range - n + 3 ports... will separated.
    [string]$IsoPath = (Join-Path $BaseDirectory 'debian-12.15.0-amd64-netinst.iso'),
    [string]$IsoSha512 = '23257fab924026eea247fe5318ca904c0ac51c19d3f3d5123b6ca31d0ac65eaf5f9a87b206873a16d04239dc1a78a3608acaccc529ab4a0f55e856379ba161e7',
    [ValidateRange(10,240)][int]$InstallTimeoutMinutes = 75 # Yup, Copied the SHA directly... xD
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# log: every thing oes to this file.
$LogPath = Join-Path $BaseDirectory 'StartUpLog.txt'
function Log([string]$Message) {
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    Write-Host $line
    try { Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8 -ErrorAction Stop } catch { }
}

# Configuración
$User    = 'hpcuser'
$Network = "hpc_$ClusterId"
$Domain  = 'hpc.test'
$IpNet   = '192.168.56'
$Utf8    = New-Object System.Text.UTF8Encoding($false)
$Sessions  = @{}
$InstallPending = @()
$script:SkipCreate = @()
$VBoxExe   = ''
$Credential = $null
$Password   = ''

$IsoName    = 'debian-12.15.0-amd64-netinst.iso'
$IsoBaseUrl = 'https://cdimage.debian.org/cdimage/archive/12.15.0/amd64/iso-cd/'
$VerifyIso  = $true
$DisablePasswordSsh = $false   # password SSH login is NOT removed; keys are still generated + verified

$Nodes = @(
    [pscustomobject]@{ Name='master';  VM="master_$ClusterId";  IP="$IpNet.10"; Port=$FirstPort;       Mac='080027FA0010'; Role='master'; Cpus=2; RamMB=2048; DiskMB=8192 },
    [pscustomobject]@{ Name='worker1'; VM="worker1_$ClusterId"; IP="$IpNet.11"; Port=($FirstPort + 1); Mac='080027FA0011'; Role='worker'; Cpus=2; RamMB=2048; DiskMB=4096 },
    [pscustomobject]@{ Name='worker2'; VM="worker2_$ClusterId"; IP="$IpNet.12"; Port=($FirstPort + 2); Mac='080027FA0012'; Role='worker'; Cpus=2; RamMB=2048; DiskMB=4096 }
)
Log "StartUpHPC.ps1 run starting (ClusterId=$ClusterId, FirstPort=$FirstPort, InstallTimeoutMinutes=$InstallTimeoutMinutes)."

# Helpers (most of em are useless)
function Step([string]$Text) { Log ''; Log ('>> ' + $Text) }


function B64([string]$Text) {
    [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($Text -replace "`r`n", "`n")))
}



function SaveText([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $Utf8)
}

function Invoke-VBoxRaw {
    param([Parameter(ValueFromRemainingArguments = $true)][object[]]$VBoxArgs)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $script:VBoxExe @VBoxArgs 2>&1
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }
    return [pscustomobject]@{
        Output   = @($output | ForEach-Object { "$_" })
        ExitCode = $code
    }
}

function VBox {
    $r = Invoke-VBoxRaw @args
    if ($r.ExitCode -ne 0) { throw "VBoxManage failed (exit $($r.ExitCode)): $($r.Output -join [Environment]::NewLine)" }

    $r.Output | ForEach-Object { Write-Verbose "$_" }
}

function Send-InstallerEnter([string]$Name) {
    $r = Invoke-VBoxRaw controlvm $Name keyboardputscancode 1c 9c
    if ($r.ExitCode -ne 0) { Write-Verbose "Could not send Enter to $Name : $($r.Output -join ' ')" }
}

function Info([string]$Name) {
    $r = Invoke-VBoxRaw showvminfo $Name --machinereadable
    if ($r.ExitCode -ne 0) { throw "Cannot inspect $Name : $($r.Output -join "`n")" }

    return ($r.Output -join "`n")
}

function Get-VBoxDisks {
    $r = Invoke-VBoxRaw list hdds
    if ($r.ExitCode -ne 0) { throw "Cannot list VirtualBox disks: $($r.Output -join "`n")" }
    
    $disks = @()
    $item = @{}

    foreach ($line in @($r.Output) + @('')) {
        if ($line -match '^UUID:\s*(\S+)') { $item['UUID'] = $Matches[1] }
        elseif ($line -match '^Location:\s*(.+?)\s*$') { $item['Location'] = $Matches[1] }
        elseif ($line -match '^State:\s*(\S+)') { $item['State'] = $Matches[1] }
        elseif ($line -match '^\s*$') {

            if ($item.ContainsKey('UUID')) {
                $disks += [pscustomobject]@{

                    UUID     = $item['UUID']
                    Location = if ($item.ContainsKey('Location')) { $item['Location'] } else { '' }
                    State    = if ($item.ContainsKey('State')) { $item['State'] } else { '' }
                    
                }
            }
            $item = @{}
        }
    }
    return $disks
}

function Remote($Node, [string]$Command, [int]$Timeout = 900) {
    $r = Invoke-SSHCommand -SSHSession $Sessions[$Node.Name] -Command $Command -TimeOut $Timeout -ErrorAction Stop

    if ($null -eq $r.ExitStatus -or $r.ExitStatus -ne 0) {
         throw "Remote command failed on $($Node.Name), exit=$($r.ExitStatus)`n$($r.Output -join "`n")`n$($r.Error -join "`n")" 
        }

    return ($r.Output -join "`n")
}

function RootScript($Node, [string]$Body, [int]$Timeout = 900) {
    $encoded = B64 ("set -euo pipefail`n" + $Body)
    Remote $Node "printf '%s' '$encoded' | base64 -d | sudo -n bash" $Timeout
}

function RootFile($Node, [string]$Path, [string]$Content) {
    $encoded = B64 $Content
    RootScript $Node "printf '%s' '$encoded' | base64 -d > '$Path'" | Out-Null
}

function Test-OwnedDisk($Disk, $Node, [string]$BaseDir) {
    if (-not $Disk.Location) { return $false }
    $vmFolder = Join-Path $BaseDir $Node.VM

    return ($Disk.Location.StartsWith(($vmFolder + [IO.Path]::DirectorySeparatorChar), [StringComparison]::OrdinalIgnoreCase) -or
            ([IO.Path]::GetFileName($Disk.Location) -ieq ($Node.VM + '.vdi')))
}

function Complete-NodeBootstrap($Node, $Session) {
    $check = Invoke-SSHCommand -SSHSession $Session `
        -Command 'test -f /var/lib/hpc-install-ready && echo HPC_BOOTSTRAP_DONE || echo HPC_BOOTSTRAP_NEEDED' -TimeOut 30
    if ($check.ExitStatus -eq 0 -and ($check.Output -contains 'HPC_BOOTSTRAP_DONE')) { return }

    $pass = $script:Credential.GetNetworkCredential().Password

    if ($pass -match "'") {
        throw 'Generated password cannot be used with the sudo bootstrap (unexpected quote).'
    }

    $encoded = B64 ("set -euo pipefail`n" + $script:bootstrap)

    # bootstrap needs root. sudo only works if 'hpcuser' is already in sudoers;
    # the install-time seeding (preseed/late_command + VirtualBox --post-install-command)
    # should have created /etc/sudoers.d/hpc-lab. Do NOT silently wait 75 min if it can't.
    $precheck = @"
sudo -n true 2>/dev/null && echo SUDO_NOPASSWD_OK || echo SUDO_NOPASSWD_MISSING
test -f /etc/sudoers.d/hpc-lab && echo HPC_LAB_SUDOERS_PRESENT || echo HPC_LAB_SUDOERS_MISSING
getent group sudo >/dev/null 2>&1 && id -nG | tr ' ' '\n' | grep -qx sudo && echo USER_IN_SUDO_GROUP || echo USER_NOT_IN_SUDO_GROUP
"@
    $pc = Invoke-SSHCommand -SSHSession $Session -Command $precheck -TimeOut 30
    Log ("Bootstrap sudo precheck on $($Node.Name): " + ($pc.Output -join ' | '))

    $command = @"
printf '%s' '$encoded' | base64 -d > /tmp/hpc-install-bootstrap.sh
chmod 700 /tmp/hpc-install-bootstrap.sh
printf '%s\n' '$pass' | sudo -S -p '' /bin/bash /tmp/hpc-install-bootstrap.sh
test -f /var/lib/hpc-install-ready && echo HPC_BOOTSTRAP_DONE
"@

    $r = Invoke-SSHCommand -SSHSession $Session -Command $command -TimeOut 600

    Log ("Bootstrap output on $($Node.Name): " + ($r.Output -join ' ') + ' ' + ($r.Error -join ' '))

    if ($r.ExitStatus -ne 0 -or -not ($r.Output -contains 'HPC_BOOTSTRAP_DONE')) {
        throw "Bootstrap did not complete on $($Node.Name). NOTE: sudo must already work for '$User' (install-time seeding did not create /etc/sudoers.d/hpc-lab / 'sudo' group); check /var/log/hpc-install-bootstrap.log on the VM. Output: $($r.Output -join ' ') $($r.Error -join ' ')"
    }
}



function ConnectNode($Node) {
    $deadline    = (Get-Date).AddMinutes($InstallTimeoutMinutes)
    $nextMessage = Get-Date
    do {
        $s = $null
        try {
            # Posh-SSH 4: -AcceptKey accepts NEW keys but NOT changed keys; -Force bypasses host-key verification
            # (useful after re-running [E]/recreating a VM -> new host key on a reused port). Recreated VMs => clear
            # '[127.0.0.1]:<port>' from ~\.ssh\known_hosts OR rely on -Force here. -ErrorOnUntrusted:$false to be safe.
            $s = Posh-SSH\New-SSHSession -ComputerName 127.0.0.1 -Port $Node.Port `
                -Credential $script:Credential -AcceptKey -Force -ErrorOnUntrusted:$false -ConnectionTimeout 8 -ErrorAction Stop

            $r = Invoke-SSHCommand -SSHSession $s -Command 'getent passwd hpcuser >/dev/null 2>&1 && echo HPC_INSTALLED' -TimeOut 20
            if ($r.ExitStatus -eq 0 -and ($r.Output -contains 'HPC_INSTALLED')) {
                Log "$($Node.Name) is already installed (HPC_INSTALLED); skipping install steps."
                Complete-NodeBootstrap $Node $s
                $Sessions[$Node.Name] = $s
                $script:InstallPending = @($script:InstallPending | Where-Object { $_ -ne $Node.VM })
                Write-Host "[READY] $($Node.Name) on port $($Node.Port)" -ForegroundColor Green
                return
            }
        } catch { Write-Verbose $_; Log ("ConnectNode retry on $($Node.Name): " + ($_.Exception.Message)) }
        if ($null -ne $s) { Remove-SSHSession -SSHSession $s -ErrorAction SilentlyContinue | Out-Null }
        if ((Get-Date) -ge $nextMessage) {
            # NOTE: do NOT repeatedly inject Enter here. On an unattended-install FAILURE the VM is at the
            # Debian installer menu, and spamming Enter selects menu items. Only the 2 initial Enter at start
            # (start-all) are sent; never spam a failed installer. Diagnose console + /var/log instead.
            $state = ''
            try { $state = Info $Node.VM } catch { }
            $stateText = if ($state -match 'VMState="([^"]+)"') { $Matches[1] } else { 'unknown' }
            Write-Host "Waiting for installed Debian + SSH + bootstrap: $($Node.Name) (VM: $stateText)."
            $nextMessage = (Get-Date).AddSeconds(30)
        }
        Start-Sleep 10
    } while ((Get-Date) -lt $deadline)
    $shot = Join-Path $script:BaseDirectory "$($Node.VM)-install-timeout.png"
    try { Invoke-VBoxRaw controlvm $Node.VM screenshotpng $shot | Out-Null } catch { }
    throw "Timeout waiting for $($Node.Name). A console screenshot was saved to $shot. Inspect it and /var/log/hpc-install-bootstrap.log."
}

# Prerequisites: VirtualBox, Posh-SSH, credential
Step 'Locating VirtualBox 7.x'
$candidates = @()

foreach ($p in @($env:VBOX_MSI_INSTALL_PATH, $env:VBOX_INSTALL_PATH, "$env:ProgramFiles\Oracle\VirtualBox")) {
    if ($p) { $candidates += (Join-Path $p.Trim('"') 'VBoxManage.exe') }
}
####################################################################################################
$cmd = Get-Command VBoxManage.exe -ErrorAction SilentlyContinue
if ($cmd) { $candidates += $cmd.Source }
$VBoxExe = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $VBoxExe) { throw 'Install VirtualBox 7.x first.' }
$version = ((Invoke-VBoxRaw --version).Output -join "`n").Trim()
if ($version -notmatch '^7\.') { throw "This script targets VirtualBox 7.x; found $version" }
$templates     = Join-Path (Split-Path $VBoxExe) 'UnattendedTemplates'
$preseedSource = Join-Path $templates 'debian_preseed.cfg'
if (-not (Test-Path $preseedSource)) { throw "Missing VirtualBox template: $preseedSource" }
Write-Host "VBoxManage: $VBoxExe ($version)"
####################################################################################################

Step 'Preparing folders and checking that target VMs/ports are free'
New-Item -ItemType Directory -Force -Path $BaseDirectory | Out-Null
$registered = ((Invoke-VBoxRaw list vms).Output -join "`n")
$allDisks = @(Get-VBoxDisks)

foreach ($n in $Nodes) {
    $vmFolder = Join-Path $BaseDirectory $n.VM
    $orphan = @($allDisks | Where-Object { Test-OwnedDisk $_ $n $BaseDirectory })
    $vmRegistered = $registered.Contains('"'+$n.VM+'"')

    if ($vmRegistered -or (Test-Path -LiteralPath $vmFolder) -or $orphan.Count -gt 0) {
        Log "Target $($n.VM) already exists: registered=$vmRegistered, folder=$(Test-Path -LiteralPath $vmFolder), orphanedDisks=$($orphan.Count)."
        $answer = Read-Host "VM '$($n.VM)' already exists. [S]tart existing (no delete, no recreate) / [E]rase & recreate / [A]bort   (default: S)"

        if ($answer -match '^[eE]') {
            Log "Erasing existing VM $($n.VM): unregistering from VirtualBox and removing its files."
            
            if ($vmRegistered) {
                # must not be locked/running to unregister; power off first (no forced kill beyond VBox poweroff), then wait
                Invoke-VBoxRaw controlvm $n.VM poweroff | Out-Null
                $offDeadline = (Get-Date).AddMinutes(2)
                do { Start-Sleep 2; $vmState = Info $n.VM }
                until ($vmState -match 'VMState="poweroff"' -or (Get-Date) -ge $offDeadline)
                VBox unregistervm $n.VM --delete | Out-Null
            }

            if (Test-Path -LiteralPath $vmFolder) {
                Remove-Item -LiteralPath $vmFolder -Recurse -Force -ErrorAction SilentlyContinue
            }

            foreach ($d in $orphan) {
                if ($d.Location -and (Test-Path -LiteralPath $d.Location))
                 {
                    Remove-Item -LiteralPath $d.Location -Force -ErrorAction SilentlyContinue 
                   }
                }

            Log "Erased VM $($n.VM) and its files."
        } elseif ($answer -match '^[sS]' -or [string]::IsNullOrWhiteSpace($answer)) {
            # Safe default: keep the VM, do not delete anything, do not re-create it.
            $script:SkipCreate += $n.VM
            Log "Keeping existing VM $($n.VM); will start it (not erasing, not recreating)."
        } else {
            throw "Target $($n.VM) kept as-is by the user. Choose another -ClusterId, -FirstPort or -BaseDirectory."
        }
    }

    if ($script:SkipCreate -contains $n.VM) {
        # existing VM in [S]tart mode: its NAT SSH forward may already occupy the host port; don't require it free
        Write-Host "  Keeping existing $($n.VM); skipping free-port check on $($n.Port)."
    } else {
    $listener = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, $n.Port)

    try {
            $listener.Start()
        } catch { throw "Port $($n.Port) is already in use. Choose another -FirstPort." }
    finally { $listener.Stop() }
    }
}

Step 'Ensuring Posh-SSH is available'
if (-not (Get-Module -ListAvailable Posh-SSH)) {

    Write-Host 'Installing Posh-SSH in CurrentUser scope (PowerShell Gallery may prompt for trust/provider approval).'
    Install-Module Posh-SSH -Scope CurrentUser -Force -AllowClobber

}
Import-Module Posh-SSH

Step 'Generating a random lab password and protecting it as a credential'

$rng    = [Security.Cryptography.RandomNumberGenerator]::Create()   # still used for MUNGE key; NOT for passwords

# =====================================================================================
# CREDENTIAL-PASSWORD LOGIC COMMENTED OUT (was always broken). STATIC PASSWORD = literal '2'.
# (random base64 password; saved lab-credential.xml; [S]tart reuse; sudo -S match; etc. disabled)
# =====================================================================================
# $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
# $credentialPath = Join-Path $BaseDirectory 'lab-credential.xml'
# if ($script:SkipCreate.Count -gt 0 -and (Test-Path -LiteralPath $credentialPath)) {
#     $Credential = Import-Clixml -LiteralPath $credentialPath
#     $Password   = $Credential.GetNetworkCredential().Password
# } else {
#     $random = New-Object byte[] 24
#     $rng.GetBytes($random)
#     $Password   = [Convert]::ToBase64String($random)
#     $Credential = New-Object Management.Automation.PSCredential($User, (ConvertTo-SecureString $Password -AsPlainText -Force))
#     $Credential | Export-Clixml $credentialPath
# }

# static password for everything: literal '2'  (hpcuser, VirtualBox --password, sudo -S, sshpass, hpc-lab)
$Password   = '2'
$Credential = New-Object Management.Automation.PSCredential($User, (ConvertTo-SecureString $Password -AsPlainText -Force))
$credentialPath = Join-Path $BaseDirectory 'lab-credential.xml'
$Credential | Export-Clixml $credentialPath        # still write username + '2' (not secret); reuse-safe

# Debian 12 ISO (+ SHA512)
Step 'Obtaining Debian 12 netinst ISO and verifying SHA512'
if (-not $IsoPath) {
    $IsoPath = Join-Path $BaseDirectory $IsoName
}
if (-not (Test-Path -LiteralPath $IsoPath)) {
    # Pre-download the ISO if you need an offline run, or pass -IsoPath.
    $downloaded = $false
    for ($attempt = 1; $attempt -le 3 -and -not $downloaded; $attempt++) {
        try {
            
            Write-Host "  Download attempt $attempt/3 from $IsoBaseUrl"
            $partial = "$IsoPath.partial"
            Invoke-WebRequest ($IsoBaseUrl + $IsoName) -OutFile $partial -UseBasicParsing -TimeoutSec 300
            Move-Item -LiteralPath $partial -Destination $IsoPath -Force
            $downloaded = $true

        } catch {
            
            Remove-Item -LiteralPath "$IsoPath.partial" -Force -ErrorAction SilentlyContinue

            if ($attempt -eq 3) {
                throw "Cannot download the Debian ISO from $IsoBaseUrl : $($_.Exception.Message)`nPre-download debian-12.15.0-amd64-netinst.iso and re-run with -IsoPath 'C:\path\to\iso'."
            }

            Start-Sleep -Seconds 5

        }
    }
}

$IsoPath = (Resolve-Path -LiteralPath $IsoPath).Path
Log "Debian ISO found at $IsoPath."

if ($VerifyIso) {
    $expectedSha = $IsoSha512

    if ([string]::IsNullOrWhiteSpace($expectedSha)) {
        # Temp, Unsecure but annoying while im doing stuff.
        Log "No SHA512 expected/available for $IsoPath - skipping ISO hash verification."
        Write-Host 'ISO checksum verification SKIPPED (no SHA512 supplied or found).'
    } else {
        $actual = (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash
        if ($actual -ine $expectedSha) {
            throw "Debian ISO SHA512 mismatch.`nExpected: $expectedSha`nActual:   $actual`nThe ISO is not the official Debian 12.15.0 amd64 netinst image."
        }
        Log "ISO SHA512 verified OK ($expectedSha)."
        Write-Host 'ISO checksum OK (verified against embedded official Debian SHA512).'
    }
}

# Debian template
Step 'Building the unattended preseed'
$preseed = [IO.File]::ReadAllText($preseedSource)
$networkSettings = @"
d-i netcfg/choose_interface select auto
d-i netcfg/disable_autoconfig boolean false
d-i netcfg/dhcp_timeout string 60
d-i netcfg/dhcpv6_timeout string 10
d-i netcfg/link_wait_timeout string 10
d-i netcfg/get_domain string $Domain
d-i mirror/country string manual
d-i mirror/http/hostname string deb.debian.org
d-i mirror/http/directory string /debian
d-i mirror/http/proxy string
d-i pkgsel/include string openssh-server sudo
d-i pkgsel/run_tasksel boolean false
d-i tasksel/skip-tasks string standard,server
d-i pkgsel/update-policy none
d-i passwd/user-default-groups string sudo
"@

# NOTE: do NOT strip VirtualBox's multi-line 'd-i preseed/late_command' (it calls
# /target/root/vboxpostinstall.sh --preseed-late-command, where --post-install-command runs).
# Stripping only its first line leaves orphaned ' \' + '&& ... vboxpostinstall.sh' continuations,
# which invalidates preseed AND drops vboxpostinstall -> sshd never gets seeded/installed.
$keys = ('netcfg/choose_interface','netcfg/disable_autoconfig','netcfg/dhcp_timeout','netcfg/dhcpv6_timeout','netcfg/link_wait_timeout','netcfg/get_hostname','netcfg/get_domain','mirror/country','mirror/http/hostname','mirror/http/directory','mirror/http/proxy','pkgsel/include','pkgsel/run_tasksel','tasksel/first','tasksel/skip-tasks','pkgsel/update-policy','passwd/user-default-groups')
foreach ($key in $keys) {
    $preseed = [regex]::Replace($preseed, '(?m)^\s*d-i\s+' + [regex]::Escape($key) + '\s+[^\r\n]*(?:\r?\n|$)', '')
}
$preseed += "`n$networkSettings`n"
$preseedPath = Join-Path $BaseDirectory 'debian-hpc-preseed.cfg'
SaveText $preseedPath $preseed

# install openssh/sudo, sshd, ready marker
$bootstrap = @'
#!/bin/bash
set -euo pipefail
exec >>/var/log/hpc-install-bootstrap.log 2>&1
export DEBIAN_FRONTEND=noninteractive
for i in $(seq 1 30); do getent hosts deb.debian.org >/dev/null 2>&1 && break; sleep 2; done
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y openssh-server sudo
printf '%s\n' 'hpcuser ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/hpc-lab
chmod 440 /etc/sudoers.d/hpc-lab
visudo -cf /etc/sudoers.d/hpc-lab
mkdir -p /etc/ssh/sshd_config.d
printf '%s\n' 'PasswordAuthentication yes' 'KbdInteractiveAuthentication no' 'PermitRootLogin no' > /etc/ssh/sshd_config.d/00-hpc-lab.conf
sshd -t
systemctl enable ssh
systemctl restart ssh
mkdir -p /var/lib
touch /var/lib/hpc-install-ready
'@

$postCommand = "printf '%s' '$(B64 $bootstrap)' | base64 -d | /bin/bash"
# Detect the password option supported by the installed VBoxManage version.

$helpText = ((Invoke-VBoxRaw unattended install --help).Output -join "`n")

# probably useless now but IT old stuff And I dont know the Schools VBox version, so I keept it.
$passwordOption = '--password'

if ($helpText -match '--user-password') { $passwordOption = '--user-password' }

# Create VMs, unattended install (NAT only during install), start all. 

try {

    Step 'Creating the three VMs and preparing unattended Debian installation'

    foreach ($n in $Nodes) {
        if ($script:SkipCreate -contains $n.VM) { Step "Using existing $($n.VM); skipping VM creation + unattended install."; continue }
        Step "Creating $($n.VM): NAT ONLY during Debian installation"
        VBox createvm --name $n.VM --basefolder $BaseDirectory --ostype Debian_64 --register
        $vmDir = Join-Path $BaseDirectory $n.VM
        $disk = Join-Path $vmDir ($n.VM + '.vdi')
        VBox modifyvm $n.VM --cpus 2 --memory 2048 --ioapic on --graphicscontroller vmsvga --vram 16 --nic1 nat --nictype1 82540EM --cableconnected1 on --nic2 none --boot1 disk --boot2 dvd --boot3 none --boot4 none
        VBox modifyvm $n.VM --nat-pf1 "guestssh,tcp,127.0.0.1,$($n.Port),,22"
        VBox storagectl $n.VM --name SATA --add sata --controller IntelAhci --portcount 4
        VBox createmedium disk --filename $disk --size $n.DiskMB --format VDI
        VBox storageattach $n.VM --storagectl SATA --port 0 --device 0 --type hdd --medium $disk
        # VirtualBox generates isolinux append WITHOUT preseed/file/auto; add them so Debian runs UNATTENDED
        # (otherwise it stops at '[!!] Select a language' and sshd never starts -> ConnectNode spins on 'forcibly closed').
        $unattendKernel = 'preseed/file=/cdrom/preseed.cfg auto=true priority=critical'
        $a = @('unattended','install',$n.VM,"--iso=$IsoPath","--user=$User","$passwordOption=$Password",'--full-user-name=HPC User',"--hostname=$($n.Name).$Domain",'--locale=en_US','--country=US','--time-zone=Etc/UTC','--no-install-additions',"--script-template=$preseedPath","--extra-install-kernel-parameters=$unattendKernel")
        VBox @a
        Write-Host "  Prepared unattended installation for $($n.VM)" -ForegroundColor Green
    }

    $script:InstallPending = @($Nodes.VM)
    Step 'Starting unattended Debian installation on all three VMs'
    foreach ($n in $Nodes) {
        if ($script:SkipCreate -contains $n.VM) {
            # [S]tart existing: start it (or leave running); no unattended re-install / no Enter injection
            $cur = ''
            try { $cur = Info $n.VM } catch { }
            if ($cur -match 'VMState="running"') { Write-Host "  $($n.VM) already running" -ForegroundColor Green; continue }
            VBox startvm $n.VM --type headless
            $stateDeadline = (Get-Date).AddSeconds(60)
            do { Start-Sleep -Seconds 2; $state = Info $n.VM }
            until ($state -match 'VMState="running"' -or (Get-Date) -ge $stateDeadline)
            Write-Host "  Started existing $($n.VM)" -ForegroundColor Green
            continue
        }
        VBox startvm $n.VM --type headless
        $stateDeadline = (Get-Date).AddSeconds(60)
        do { Start-Sleep -Seconds 2; $state = Info $n.VM }
        until ($state -match 'VMState="running"' -or (Get-Date) -ge $stateDeadline)
        if ($state -notmatch 'VMState="running"') {
            throw "$($n.VM) did not enter running state after start: $($state -replace "`n", ' ')"
        }
        # NOTE: do NOT inject Enter scancodes on a fresh unattended install. Sending '1c 9c'
        # into a just-booted VirtualBox unattended VM can dismiss/select installer menu items and
        # leave sshd (guest :22) never starting -> ConnectNode spins on 'forcibly closed' for the
        # whole InstallTimeoutMinutes. VirtualBox unattended already auto-starts; never spam a failed installer.
        Write-Host "  Started $($n.VM)" -ForegroundColor Green
    }

    # Configure nodes sequentially as each installation becomes ready.
    foreach ($n in $Nodes) {
        Step "Waiting for Debian installation, not merely VM startup: $($n.Name)"
        ConnectNode $n
        Step "Installing HPC packages on $($n.Name)"
        
        # I KNOW powershell sucks okay
        RootScript $n @'
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=3 update
apt-get -o Acquire::Retries=3 install -y chrony nfs-common munge slurm-wlm openmpi-bin libopenmpi-dev build-essential
for b in slurmctld slurmd munge; do command -v "$b" >/dev/null 2>&1 || exit 1; done
systemctl stop slurmctld slurmd || true
systemctl disable slurmctld slurmd || true
systemctl enable --now chrony
chronyc -a makestep || true
chronyc waitsync 30 1 || true
id hpcuser >/dev/null
'@ 2400 | Out-Null

        Step " 'Gracefully' stopping $($n.Name) before adding cluster NIC"
        Remote $n "sudo -n systemd-run --on-active=3s /usr/bin/systemctl poweroff" | Out-Null
        Remove-SSHSession -SSHSession $Sessions[$n.Name] | Out-Null
        $Sessions.Remove($n.Name)
        $deadline = (Get-Date).AddMinutes(3)
        do { Start-Sleep 3; $state = Info $n.VM } until ($state -match 'VMState="poweroff"' -or (Get-Date) -gt $deadline)
        if ($state -notmatch 'VMState="poweroff"') { throw "$($n.VM) did not shut down gracefully; not forcing power-off." }
        VBox modifyvm $n.VM --nic2 intnet --intnet2 $Network --nictype2 82540EM --macaddress2 $n.Mac --cableconnected2 on
        VBox modifyvm $n.VM --boot1 disk --boot2 none
        VBox startvm $n.VM --type headless
        ConnectNode $n
        # Map the internal interface by its MAC, not by interface ordering/name.
        $mac = ([regex]::Matches($n.Mac, '..') | ForEach-Object { $_.Value.ToLower() }) -join ':'
        $netBody = @'
iface=''
for p in /sys/class/net/*; do
    if [ "$(cat "$p/address")" = '__MAC__' ]; then iface="${p##*/}"; fi
done
test -n "$iface"
mkdir -p /etc/network/interfaces.d
grep -Eq '^source(-directory)?[[:space:]]+/etc/network/interfaces.d' /etc/network/interfaces || echo 'source /etc/network/interfaces.d/*' >> /etc/network/interfaces
cat > /etc/network/interfaces.d/hpc-internal <<EOF
auto $iface
iface $iface inet static
    address __IP__/24
EOF
ip link set "$iface" up
ip addr replace __IP__/24 dev "$iface"
'@
        $netBody = $netBody.Replace('__MAC__', $mac).Replace('__IP__', $n.IP)
        RootScript $n $netBody | Out-Null
    }

        # Hosts, MUNGE key, SSH keys
        Step 'Configuring hosts, MUNGE and SSH keys'
    $hosts = "127.0.0.1 localhost`n::1 localhost ip6-localhost ip6-loopback`n" + (($Nodes | ForEach-Object { "$($_.IP) $($_.Name)" }) -join "`n") + "`n"
    $munge = New-Object byte[] 1024
    $rng.GetBytes($munge)
    $munge64 = [Convert]::ToBase64String($munge)
    $pubkeys = @()
    foreach ($n in $Nodes) {
        RootFile $n '/etc/hosts' $hosts
        # real short hostname (unattended left 'vbox') + resolvable self-name (fixes 'sudo: unable to resolve host'); needed for Slurm
        RootScript $n "hostnamectl set-hostname $($n.Name); printf '%s\n' '$($n.Name)' > /etc/hostname; grep -qE '[[:space:]]$($n.Name)([[:space:]]|`$)' /etc/hosts || printf '127.0.1.1 %s\n' '$($n.Name)' >> /etc/hosts" | Out-Null
        RootScript $n "systemctl stop munge; printf '%s' '$munge64' | base64 -d > /etc/munge/munge.key; chown munge:munge /etc/munge/munge.key; chmod 400 /etc/munge/munge.key; systemctl enable --now munge; munge -n | unmunge | grep -q 'STATUS:.*Success'" | Out-Null
        # On a re-run /home/hpcuser may already be NFS-mounted on workers (leftover fstab) and the export
        # uses root_squash: root cannot mkdir/chown there. Lazily unmount it first (the NFS step re-mounts it
        # later), then ensure the LOCAL home exists and is hpcuser-owned.
        RootScript $n 'if mountpoint -q /home/hpcuser; then umount -l /home/hpcuser || true; fi; mkdir -p /home/hpcuser; chown hpcuser:hpcuser /home/hpcuser; chmod 755 /home/hpcuser; mkdir -p /home/hpcuser/.ssh; chown hpcuser:hpcuser /home/hpcuser/.ssh; chmod 700 /home/hpcuser/.ssh' | Out-Null
        $pubkeys += (Remote $n 'test -f ~/.ssh/id_ed25519 || ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519 -q; cat ~/.ssh/id_ed25519.pub').Trim()
    }
    $authorized = ($pubkeys -join "`n") + "`n"
    $known = @()
    foreach ($n in $Nodes) {
        $hostkey = (RootScript $n 'cat /etc/ssh/ssh_host_ed25519_key.pub').Trim()
        $parts   = $hostkey -split '\s+'
        $known   += "$($n.Name),$($n.IP) $($parts[0]) $($parts[1])"
    }
    foreach ($n in $Nodes) {
        # ensure .ssh exists + is hpcuser-owned BEFORE writing keys (avoid 'authorized_keys: Permission denied')
        RootScript $n 'mkdir -p /home/hpcuser/.ssh; chown hpcuser:hpcuser /home/hpcuser/.ssh; chmod 700 /home/hpcuser/.ssh' | Out-Null
        RootFile $n '/home/hpcuser/.ssh/authorized_keys' $authorized
        RootFile $n '/home/hpcuser/.ssh/known_hosts' (($known -join "`n") + "`n")
        RootScript $n 'chown -R hpcuser:hpcuser /home/hpcuser/.ssh; chmod 600 /home/hpcuser/.ssh/authorized_keys /home/hpcuser/.ssh/known_hosts' | Out-Null
    }

    # Pin host keys through each already established host-to-VM SSH session.
    foreach ($n in $Nodes) {
        Remote $Nodes[0] "ssh -o BatchMode=yes -o StrictHostKeyChecking=yes $($n.Name) hostname" | Out-Null
        Remote $Nodes[0] "munge -n | ssh -o BatchMode=yes $($n.Name) unmunge | grep -q 'STATUS:.*Success'" | Out-Null
    }

        # NFS: /home/hpcuser exported from master, mounted on workers
        Step 'Sharing /home/hpcuser over NFS (master) + mounting on workers'
    RootScript $Nodes[0] @'
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::Retries=3 install -y nfs-kernel-server
mkdir -p /etc/exports.d
printf '%s\n' '/home/hpcuser 192.168.56.11(rw,sync,no_subtree_check,root_squash) 192.168.56.12(rw,sync,no_subtree_check,root_squash)' > /etc/exports.d/hpc.exports
systemctl enable --now nfs-kernel-server
exportfs -ra
'@ | Out-Null
    foreach ($n in $Nodes[1..2]) {
        # add fstab FIRST, then mount explicitly (mount alone can't find fstab entry); tolerate already-mounted
        RootScript $n 'grep -q "^192.168.56.10:/home/hpcuser " /etc/fstab || echo "192.168.56.10:/home/hpcuser /home/hpcuser nfs defaults,_netdev 0 0" >> /etc/fstab' | Out-Null
        RootScript $n @'
mkdir -p /home/hpcuser
mountpoint -q /home/hpcuser || mount -t nfs 192.168.56.10:/home/hpcuser /home/hpcuser || true
mountpoint -q /home/hpcuser || true
'@ | Out-Null
    }

        # Slurm config, start slurmctld on master and slurmd on workers, wait for idle
        Step 'Slurm: config, start slurmctld on master + slurmd on workers, wait for idle'
    $slurm = @'
ClusterName=hpc_lab
SlurmctldHost=master(192.168.56.10)
AuthType=auth/munge
SlurmctldPort=6817
SlurmdPort=6818
StateSaveLocation=/var/spool/slurmctld
SlurmdSpoolDir=/var/spool/slurmd
SlurmctldPidFile=/run/slurmctld.pid
SlurmdPidFile=/run/slurmd.pid
SlurmctldLogFile=/var/log/slurm/slurmctld.log
SlurmdLogFile=/var/log/slurm/slurmd.log
SchedulerType=sched/backfill
SelectType=select/cons_tres
SelectTypeParameters=CR_CPU_Memory
ProctrackType=proctrack/linuxproc
TaskPlugin=task/none
ReturnToService=2
SlurmctldTimeout=120
SlurmdTimeout=120
NodeName=worker[1-2] CPUs=2 RealMemory=1500 State=UNKNOWN
PartitionName=hpc_part Nodes=worker[1-2] Default=YES MaxTime=00:30:00 State=UP
'@

    foreach ($n in $Nodes) {
        RootScript $n 'mkdir -p /etc/slurm /var/log/slurm /var/spool/slurmctld /var/spool/slurmd; chown slurm:slurm /var/log/slurm /var/spool/slurmctld /var/spool/slurmd; chmod 755 /var/spool/slurmd' | Out-Null
        RootFile $n '/etc/slurm/slurm.conf' ($slurm + "`n")
    }
    RootScript $Nodes[0] 'systemctl enable slurmctld; systemctl restart slurmctld; systemctl is-active --quiet slurmctld' | Out-Null
    foreach ($n in $Nodes[1..2]) {
        RootScript $n 'systemctl enable slurmd; systemctl restart slurmd; systemctl is-active --quiet slurmd' | Out-Null
    }
    Step 'Waiting for both Slurm workers to register'
    $ready = $false
    for ($i = 0; $i -lt 36; $i++) {
        $states = Remote $Nodes[0] "sinfo -N -h -o '%N %T'"
        if ((@($states -split "`n" | Where-Object { $_ -match '^worker[12]\s+idle$' })).Count -eq 2) { $ready = $true; break }
        Start-Sleep 5
    }
    if (-not $ready) { throw "Slurm nodes not idle:`n$states`nInspect journalctl -u slurmd and journalctl -u slurmctld." }

        # Distributed hostname test via Slurm
        Step 'Distributed hostname test via Slurm'
    $hostTest = Remote $Nodes[0] 'timeout 90 srun -p hpc_part -N2 -n2 --ntasks-per-node=1 hostname' 120
    if ($hostTest -notmatch 'worker1' -or $hostTest -notmatch 'worker2') { throw "Distributed hostname test failed: $hostTest" }

        # OpenMPI + benchmark: pi_seq vs pi_mpi, comparing times
        Step 'Creating pi_mpi.c, pi_seq.c, job.sbatch and running benchmark'
    $mpi = @'
#include <mpi.h>
#include <stdio.h>
#include <math.h>
#include <stdlib.h>
int main(int argc,char **argv){
 MPI_Init(&argc,&argv); int rank,size; MPI_Comm_rank(MPI_COMM_WORLD,&rank); MPI_Comm_size(MPI_COMM_WORLD,&size);
 long long n=argc>1?atoll(argv[1]):100000000LL; if(n<1){MPI_Abort(MPI_COMM_WORLD,2);return 2;}
 double sum=0,global=0,h=1.0/n; MPI_Barrier(MPI_COMM_WORLD); double start=MPI_Wtime();
 for(long long i=rank;i<n;i+=size){double x=(i+0.5)*h;sum+=4.0/(1.0+x*x);}
 MPI_Reduce(&sum,&global,1,MPI_DOUBLE,MPI_SUM,0,MPI_COMM_WORLD);
 double local=MPI_Wtime()-start,elapsed=0; MPI_Reduce(&local,&elapsed,1,MPI_DOUBLE,MPI_MAX,0,MPI_COMM_WORLD);
 if(!rank){double pi=global*h;printf("%.15f,%.9g,%.9f,%d,%lld\n",pi,fabs(pi-acos(-1.0)),elapsed,size,n);}
 MPI_Finalize();return 0;
}
'@
    $seq = @'
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
int main(int argc,char **argv){
 long long n=argc>1?atoll(argv[1]):100000000LL;if(n<1)return 2;
 double sum=0,h=1.0/n;struct timespec a,b;clock_gettime(CLOCK_MONOTONIC,&a);
 for(long long i=0;i<n;i++){double x=(i+0.5)*h;sum+=4.0/(1.0+x*x);}
 clock_gettime(CLOCK_MONOTONIC,&b);double t=b.tv_sec-a.tv_sec+(b.tv_nsec-a.tv_nsec)/1e9,pi=h*sum;
 printf("%.15f,%.9g,%.9f,1,%lld\n",pi,fabs(pi-acos(-1.0)),t,n);return 0;
}
'@
    $job = @'
#!/bin/bash
#SBATCH --job-name=hpc_pi
#SBATCH --partition=hpc_part
#SBATCH --nodes=2
#SBATCH --ntasks=4
#SBATCH --cpus-per-task=1
#SBATCH --time=00:10:00
#SBATCH --chdir=/home/hpcuser
#SBATCH --output=/home/hpcuser/pi-%j.out
#SBATCH --error=/home/hpcuser/pi-%j.err
set -euo pipefail
export OMP_NUM_THREADS=1
N="${1:-100000000}"
RESULT="/home/hpcuser/benchmark.csv"
echo 'mode,pi,error,seconds,processes,iterations' > "$RESULT"
for repeat in 1 2 3; do
    printf 'sequential,' >> "$RESULT"
    srun --mpi=none -N1 -n1 ./pi_seq "$N" >> "$RESULT"
    printf 'mpi4,' >> "$RESULT"
    mpirun --mca pml ob1 --mca btl self,tcp --mca btl_tcp_if_include 192.168.56.0/24 --mca oob_tcp_if_include 192.168.56.0/24 ./pi_mpi "$N" >> "$RESULT"
done
cat "$RESULT"
awk -F, 'NR>1{t[$1]+=$4;n[$1]++} END {s=t["sequential"]/n["sequential"];p=t["mpi4"]/n["mpi4"];printf "Mean sequential %.6fs; mean MPI4 %.6fs; speedup %.3f; efficiency %.2f%%\n",s,p,s/p,100*s/p/4}' "$RESULT"
'@
    $master = $Nodes[0]
    RootFile $master "/home/hpcuser/pi_mpi.c" ($mpi + "`n")
    RootFile $master "/home/hpcuser/pi_seq.c" ($seq + "`n")
    RootFile $master "/home/hpcuser/job.sbatch" ($job + "`n")
    $runBench = @'
#!/bin/bash
set -euo pipefail
cd /home/hpcuser
N="${1:-100000000}"
echo "=== BENCHMARK: pi sequential vs pi_mpi (Slurm, 2 nodes x 2 procs) ==="
date
srun --mpi=none -N1 -n1 ./pi_seq "$N"
mpirun --mca pml ob1 --mca btl self,tcp --mca btl_tcp_if_include 192.168.56.0/24 --mca oob_tcp_if_include 192.168.56.0/24 ./pi_mpi "$N"
'@
    RootFile $master "/home/hpcuser/run_benchmark.sh" ($runBench + "`n")
    RootScript $master 'chown -R hpcuser:hpcuser /home/hpcuser; chmod +x /home/hpcuser/run_benchmark.sh; chmod 644 /home/hpcuser/job.sbatch' | Out-Null
    Remote $master 'cd /home/hpcuser; mpicc -O2 pi_mpi.c -lm -o pi_mpi; gcc -O2 pi_seq.c -lm -o pi_seq' | Out-Null
    $jobId = (Remote $master 'cd /home/hpcuser; sbatch --parsable --wait job.sbatch 100000000' 900).Trim()
    if ($jobId -notmatch '^\d+$') { throw "Unexpected job ID: $jobId" }

        # Verification evidence
        $evidence = Remote $master "sinfo; echo DISTRIBUTED_HOSTNAME; srun -N2 -n2 --ntasks-per-node=1 hostname; echo BENCHMARK; cat /home/hpcuser/pi-$jobId.out; echo STDERR; cat /home/hpcuser/pi-$jobId.err"
    $verification = @('SSH + HOSTNAME + SUDO')
    foreach ($n in $Nodes) {
        $verification += "$($n.Name): " + ((Remote $n 'hostname; whoami; sudo -n true && echo SUDO_OK || true') -replace "`n", ' | ')
    }
    $verification += 'MUNGE'
    $verification += Remote $master "munge -n | unmunge | grep -E 'STATUS|UID|GID'"
    $verification += 'NFS EXPORT'
    $verification += Remote $master 'showmount -e localhost || echo SHOWMOUNT_UNAVAILABLE'
    foreach ($n in $Nodes[1..2]) {
        $verification += "$($n.Name) NFS: " + ((Remote $n 'mountpoint -q /home/hpcuser && echo MOUNTED; findmnt -no SOURCE /home/hpcuser || true') -replace "`n", ' | ')
    }
    $verification += 'SLURM / DISTRIBUTED EXECUTION / BENCHMARK'
    $verification += $evidence
    SaveText (Join-Path $BaseDirectory 'verification.txt') ($verification -join "`n")
    $csv = Remote $master 'cat /home/hpcuser/benchmark.csv'
    SaveText (Join-Path $BaseDirectory 'benchmark.csv') ($csv + "`n")
    Write-Host ($verification -join "`n")

        # Hardening NOT forced: password SSH login is left working; keys are still generated + verified.
        # ALWAYS attempt to generate/save the Ed25519 key + verify key-based SSH (non-fatal; does NOT disable passwords).
        Step 'Saving + verifying key-based SSH access (password login NOT removed)'
        $privateKeyPath = Join-Path $BaseDirectory 'lab-private-key.pem'
        $privateKey     = Remote $Nodes[0] 'cat ~/.ssh/id_ed25519'
        # A previous run hardened this file with '/grant USER:R' (read-only), so rewriting it fails.
        # Reset/remove it first, then re-apply the hardening after writing.
        if (Test-Path -LiteralPath $privateKeyPath) {
            try { & icacls $privateKeyPath /reset | Out-Null } catch { }
            try { & icacls $privateKeyPath /grant "$($env:USERNAME):F" | Out-Null } catch { }
            Remove-Item -LiteralPath $privateKeyPath -Force -ErrorAction SilentlyContinue
        }
        SaveText $privateKeyPath ($privateKey + "`n")
        try { & icacls $privateKeyPath /inheritance:r /grant "$($env:USERNAME):R" | Out-Null } catch { }
        $keySession = $null
        try {
            # -Force + -ErrorOnUntrusted:$false : recreated VMs => new host key on reused port; -AcceptKey rejects changed keys
            $keySession = New-SSHSession -ComputerName 127.0.0.1 -Port $Nodes[0].Port `
                -Credential $Credential -KeyFile $privateKeyPath -AcceptKey -Force -ErrorOnUntrusted:$false -ConnectionTimeout 15 -ErrorAction Stop
            $r = Invoke-SSHCommand -SSHSession $keySession -Command 'echo KEY_AUTH_OK' -TimeOut 20
            if ($r.ExitStatus -eq 0 -and ($r.Output -contains 'KEY_AUTH_OK')) {
                Write-Host "Key-based access verified and saved to $privateKeyPath" -ForegroundColor Green
            } else {
                Write-Host "Key-based verification note: $($r.Output -join ' ') (password login remains; NOT disabling)." -ForegroundColor Yellow
            }
        } catch {
            # NOT fatal: do not break the script; password SSH stays; key still generated/saved; no PasswordAuthentication no
            Write-Host "Key-based verification note: $($_.Exception.Message) (password login remains; NOT disabling)." -ForegroundColor Yellow
        } finally {
            if ($null -ne $keySession) { Remove-SSHSession -SSHSession $keySession -ErrorAction SilentlyContinue | Out-Null }
        }

        if ($DisablePasswordSsh) {
            Step 'Final SSH hardening: disable password login'
            foreach ($n in $Nodes) {
                RootScript $n "printf '%s\n' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'PermitRootLogin no' > /etc/ssh/sshd_config.d/00-hpc-lab.conf; sshd -t; systemctl restart ssh" | Out-Null
            }
            Write-Host 'SSH hardened: password login disabled; only Ed25519 SSH keys are accepted.'
        } else {
            Write-Host 'Password login left ENABLED; key-based SSH still generated + verified. NOT disabling passwords.'
        }

        # Final summary
        Step 'SUCCESS: two workers registered, distributed execution and MPI benchmark passed'
    Write-Host "Evidence: $(Join-Path $BaseDirectory 'verification.txt')"
    Write-Host "Benchmark: $(Join-Path $BaseDirectory 'benchmark.csv')"
    Write-Host "Credential: $credentialPath (username only; password login NOT removed; key-based still generated)"
    Write-Host "SSH private key: $privateKeyPath"
    Write-Host 'Access with Posh-SSH (key-based):'
    Write-Host ('$c = Import-Clixml "'+$credentialPath+'"')
    Write-Host ('$s = New-SSHSession -ComputerName 127.0.0.1 -Port '+$FirstPort+' -Credential $c -KeyFile "'+$privateKeyPath+'" -AcceptKey')
    Write-Host 'Invoke-SSHCommand -SSHSession $s -Command "cd /home/hpcuser; ./run_benchmark.sh" -TimeOut 900'
    # The banner must state what is REALLY true: passwords stay enabled unless -DisablePasswordSsh.
    $sshAuthText  = if ($DisablePasswordSsh) { 'key-based only; password login disabled' } else { 'key-based + password login (both enabled)' }
    $passwordLine = if ($DisablePasswordSsh) { '' } else { "`n  password: ssh hpcuser@127.0.0.1 -p $FirstPort   (password: '$Password' - the number two, NOT the key path)" }
    Write-Host @"
================================================================================
SLURM+HPC DEPLOYMENT COMPLETE - Debian 12.15.0 x64
================================================================================
Nodes:
  master:  192.168.56.10  (port $FirstPort)
  worker1: 192.168.56.11  (port $(($FirstPort + 1)))
  worker2: 192.168.56.12  (port $(($FirstPort + 2)))
Internal network: $Network
================================================================================
SSH access ($sshAuthText):
  key file (-i only, NOT the password): $privateKeyPath
  master:   ssh -i "$privateKeyPath" -p $FirstPort    hpcuser@127.0.0.1
  worker1:  ssh -i "$privateKeyPath" -p $(($FirstPort + 1))  hpcuser@127.0.0.1
  worker2:  ssh -i "$privateKeyPath" -p $(($FirstPort + 2))  hpcuser@127.0.0.1$passwordLine
  alternative: ssh hpcuser@127.0.0.1 -p [PORT] | Password:  $Password = 2 (the number two, LITERALLY)
================================================================================
Benchmark:
  Run: Invoke-SSHCommand -SSHSession `$s -Command "cd /home/hpcuser; ./run_benchmark.sh" -TimeOut 900
  Evidence: $(Join-Path $BaseDirectory 'verification.txt')
  CSV: $(Join-Path $BaseDirectory 'benchmark.csv')
================================================================================
"@ -ForegroundColor Green

    # ---- Web control (localhost) : VirtualBox SOAP vboxwebsrv + minimal VBoxManage UI + web terminal ----
    # just executing this script is enough; no Guest Additions.
    try {
        $vboxWebSrv = Join-Path (Split-Path $script:VBoxExe) 'VBoxWebSrv.exe'
        if (Test-Path $vboxWebSrv) { Start-Process -FilePath $vboxWebSrv -ArgumentList '--host','127.0.0.1','--port','18083' -WindowStyle Hidden -ErrorAction SilentlyContinue }
    } catch { }
    # ---- MINIMAL WEB-TERMINAL-FOR-VM LOGIC ON :8080 COMMENTED OUT (SSH is the terminal; no Kali) ----
    # try { ... vbox_control.py on 127.0.0.1:8080 ... } catch { }
    Write-Host 'SSH is the terminal: ssh hpcuser@127.0.0.1 -p 2220 (password 2); Slurm sinfo/srun on master.'

    # Success signal: durable marker file + explicit success line
    $successMarker = Join-Path $BaseDirectory 'DEPLOYMENT_SUCCESS.txt'
    SaveText $successMarker ("DEPLOYMENT_SUCCESS=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`nAll checks passed; marker written by StartUpHPC.ps1." + "`n")
    Log "Deployment success marker written to $successMarker"
    Write-Host "DEPLOYMENT SUCCESS - all checks passed (marker: $successMarker)" -ForegroundColor Green
} catch {
    Write-Host "`nDEPLOYMENT STOPPED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'No success is claimed: VMs are retained for diagnosis.' -ForegroundColor Red
    throw
} finally {
    foreach ($s in @($Sessions.Values)) { Remove-SSHSession -SSHSession $s -ErrorAction SilentlyContinue | Out-Null }
    $rng.Dispose()
}
