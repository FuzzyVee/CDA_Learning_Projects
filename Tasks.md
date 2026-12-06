# ==============================================================================
# SCRIPT DE AUTOMATIZACIÓN PARA CLÚSTER HPC (SLURM + OPENMPI) - VIRTUALBOX
# Asignatura: CDI - Trabajo 11
# ==============================================================================

# --- 1. CONFIGURACIÓN GENERAL Y RUTAS ---
$DIR_BASE = "C:\VMs_HPC"   # Directorio donde se guardarán las MVs (modifica la ruta si deseas)
$ID       = "HPC"
$ISO_PATH = ""             # Opcional: Ruta a la ISO (ej: "C:\ISOs\debian-12-netinst.iso")

# Crear el directorio base si no existe
if (!(Test-Path -Path $DIR_BASE)) {
    New-Item -Path $DIR_BASE -ItemType Directory | Out-Null
}

# Localizar VBoxManage.exe en el sistema
$BASE_VBOX = $env:VBOX_MSI_INSTALL_PATH
if ([string]::IsNullOrEmpty($BASE_VBOX)) { $BASE_VBOX = $env:VBOX_INSTALL_PATH }
if ([string]::IsNullOrEmpty($BASE_VBOX)) { $BASE_VBOX = "C:\Program Files\Oracle\VirtualBox" }
$VBOX_MANAGE = Join-Path $BASE_VBOX.Trim('"') "VBoxManage.exe"

if (!(Test-Path $VBOX_MANAGE)) {
    Write-Error "No se encontró VBoxManage.exe en '$VBOX_MANAGE'. Verifica la instalación de VirtualBox."
    exit 1
}
Write-Host ">> VBoxManage localizado en: $VBOX_MANAGE" -ForegroundColor Green

# --- 2. CONFIGURACIÓN DEL SERVIDOR DHCP PARA RED INTERNA ---
Write-Host ">> Configurando servidor DHCP para la red interna 'hpc_net'..." -ForegroundColor Cyan
& $VBOX_MANAGE dhcpserver add --netname "hpc_net" --ip 192.168.56.1 --netmask 255.255.255.0 --lowerip 192.168.56.10 --upperip 192.168.56.20 --enable 2>$null
if ($LASTEXITCODE -ne 0) {
    & $VBOX_MANAGE dhcpserver modify --netname "hpc_net" --ip 192.168.56.1 --netmask 255.255.255.0 --lowerip 192.168.56.10 --upperip 192.168.56.20 --enable 2>$null
}

# --- 3. DEFINICIÓN DE LA TOPOLOGÍA DEL CLÚSTER HPC ---
$MAQUINAS = @(
    @{
        Nombre   = "master_$ID"
        CPUs     = 2
        RAM      = 2048 # 2 GB RAM
        DiscoGB  = 6
        IP_Red   = "192.168.56.10"
        HostName = "master"
        SSHPort  = 2220
    },
    @{
        Nombre   = "worker1_$ID"
        CPUs     = 1
        RAM      = 1024 # 1 GB RAM
        DiscoGB  = 4
        IP_Red   = "192.168.56.11"
        HostName = "worker1"
        SSHPort  = 2221
    },
    @{
        Nombre   = "worker2_$ID"
        CPUs     = 1
        RAM      = 1024 # 1 GB RAM
        DiscoGB  = 4
        IP_Red   = "192.168.56.12"
        HostName = "worker2"
        SSHPort  = 2222
    }
)

# --- 4. CREACIÓN Y CONFIGURACIÓN DE CADA MÁQUINA VIRTUAL ---
foreach ($mv in $MAQUINAS) {
    $nombre = $mv.Nombre
    $path_mv = Join-Path $DIR_BASE $nombre

    # Verificar si la MV ya existe en el registro de VirtualBox
    $check_vm = & $VBOX_MANAGE list vms | Select-String "`"$nombre`""
    if ($null -eq $check_vm) {
        Write-Host "`n>> Creando Máquina Virtual: $nombre..." -ForegroundColor Cyan

        # 4.1 Registrar la MV
        & $VBOX_MANAGE createvm --name $nombre --basefolder "$DIR_BASE" --register --ostype "Debian_64"

        # 4.2 Asignar CPU, RAM, Gráficos y Portapapeles
        & $VBOX_MANAGE modifyvm $nombre --cpus $mv.CPUs --memory $mv.RAM --vram 16 --graphicscontroller vboxsvga --clipboard-mode bidirectional

        # 4.3 Interfaces de Red
        # NIC 1: Red Interna ('hpc_net') para Slurm, MPI y NFS
        & $VBOX_MANAGE modifyvm $nombre --nic1 intnet --intnet1 "hpc_net" --nictype1 82540EM --cableconnected1 on

        # NIC 2: NAT para salida a Internet y SSH hacia Windows Host
        & $VBOX_MANAGE modifyvm $nombre --nic2 nat --nictype2 82540EM --cableconnected2 on
        & $VBOX_MANAGE modifyvm $nombre --nat-pf2 "guestssh,tcp,,$($mv.SSHPort),,22"

        # 4.4 Controlador SATA y Disco Duro VDI
        $disco_path = Join-Path $path_mv "$nombre.vdi"
        $size_mb = $mv.DiscoGB * 1024

        & $VBOX_MANAGE storagectl $nombre --name "SATA_$nombre" --add sata --portcount 2
        & $VBOX_MANAGE createmedium disk --filename "$disco_path" --size $size_mb --format VDI
        & $VBOX_MANAGE storageattach $nombre --storagectl "SATA_$nombre" --port 0 --device 0 --type hdd --medium "$disco_path"

        # 4.5 Lector DVD (Montar ISO si existe la ruta)
        if (![string]::IsNullOrEmpty($ISO_PATH) -and (Test-Path $ISO_PATH)) {
            & $VBOX_MANAGE storageattach $nombre --storagectl "SATA_$nombre" --port 1 --device 0 --type dvddrive --medium "$ISO_PATH"
            Write-Host "   -> ISO montada correctamente: $ISO_PATH" -ForegroundColor Yellow
        } else {
            & $VBOX_MANAGE storageattach $nombre --storagectl "SATA_$nombre" --port 1 --device 0 --type dvddrive --medium emptydrive
        }

        # 4.6 Inyección de propiedades para scripts de arranque en Linux
        & $VBOX_MANAGE guestproperty set $nombre /HPC/ip $mv.IP_Red
        & $VBOX_MANAGE guestproperty set $nombre /HPC/hostname $mv.HostName
        & $VBOX_MANAGE guestproperty set $nombre /HPC/etc_hosts "192.168.56.10 master`n192.168.56.11 worker1`n192.168.56.12 worker2"

        Write-Host "   [OK] $nombre configurada (RAM: $($mv.RAM)MB, Disco: $($mv.DiscoGB)GB, IP: $($mv.IP_Red), SSH Port: $($mv.SSHPort))" -ForegroundColor Yellow
    } else {
        Write-Host ">> La Máquina Virtual $nombre ya existe. Omitiendo creación." -ForegroundColor Gray
    }
}

# --- 5. SOLICITUD DE ARRANQUE ---
Write-Host "`n>> ¿Deseas arrancar las 3 Máquinas Virtuales ahora? [S/N]" -ForegroundColor Green
$resp = Read-Host
if ($resp -match '^[sSyY]$') {
    foreach ($mv in $MAQUINAS) {
        Write-Host ">> Arrancando $($mv.Nombre)..." -ForegroundColor Cyan
        & $VBOX_MANAGE startvm $mv.Nombre
    }
}