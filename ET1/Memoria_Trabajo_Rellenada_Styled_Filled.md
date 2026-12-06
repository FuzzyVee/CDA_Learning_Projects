
<div class="no-overflow">
<div style="max-width: 940px; margin: 0 auto; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; font-size: 16px; line-height: 1.6; color: #4f4f4f; background-color: #ffffff; box-sizing: border-box;">

<!-- PORTADA -->
<header style="background: #202729; color: #ffffff; padding: 40px 24px 28px; border-radius: 4px 4px 0 0;">
  <div style="display: flex; justify-content: space-between; align-items: flex-start; border-bottom: 1px solid #5d6668; padding-bottom: 14px;">
    <h1 style="font-weight: 400; font-size: 2.2rem; line-height: 1.1; margin: 0; color: #ffffff;">
      <span style="color: #63d297; font-weight: 700;">M</span>emoria de <span style="color: #63d297; font-weight: 700;">C</span>entros de <span style="color: #63d297; font-weight: 700;">D</span>atos
    </h1>
    <span style="text-transform: uppercase; text-align: center; padding: 2px 8px; font-size: 0.75rem; background: #e0e0e0; color: #333; border-radius: 10px; font-weight: bold; white-space: nowrap;">
      Practicas Grupo 4 / Trabajo 11 / ET1
    </span>
  </div>
  <p style="font-size: 1.3rem; color: #63d297; margin: 12px 0 6px; font-weight: 600;">Trabajos grupales</p>
  <p style="margin: 0; color: #e7ecea; font-size: 0.95rem;">Nicolas Cadorniga Paredes <span style="color: #9fb0aa;">·</span> Cintia Iglesias Rascado <span style="color: #9fb0aa;">·</span> Jose Alejandro Nosal <span style="color: #9fb0aa;">·</span> Centros de Datos (CDI / ET1) <span style="color: #9fb0aa;">·</span> [COMPLETAR ID del trabajo]</p>
</header>


# Portada



Clúster de computación de altas prestaciones (HPC) con Slurm y MPI

**Nombres y apellidos**

| Nombre | Apellidos  | Correo |
|--------|--------------------|----------------------------|
| Nicolas | Cadorniga Paredes | ncparedes23@esei.uvigo.es  |
| Cintia | Iglesias Rascado | cintiaosr03@gmail.com |
| Jose Alejandro | Nosal | alejandrondam@gmail.com |

**ID del trabajo:** Número 11 Grupo Práctico 4

**Asignatura:** Centros de Datos (CDI) · **Fecha:** 6 de diciembre de 2026

---

## Resumen

Este trabajo despliega un clúster HPC de 3 nodos — `master` + `worker1` + `worker2`\\ sobre Debian 12.15.0 + VirtualBox 7.x, con Slurm (partición `hpc_part`, `slurmctld` en master, `slurmd` en workers), MUNGE (autenticación), Chrony (relojes sincronizados, requisito de MUNGE), NFS (`/home/hpcuser` exportado por master), SSH  y OpenMPI. 

Se ejecuta un benchmark reproducible π por integración numérica (método del punto medio, `4/(1+x²)` en `[0,1]`): `pi_seq.c` (secuencial) vs `pi_mpi.c` (MPI, 4 procesos en 2 nodos), lanzado por Slurm y se guarda la salida a un `benchmark.csv` 

El script verifica `sinfo`, `srun -N2 -n2 hostname`, MUNGE, NFS, SSH/sudo, escribe `verification.txt` + `DEPLOYMENT_SUCCESS.txt`, y al terminar el benchmark guarda `benchmark.csv`.

**Resultado clave:** **3 ejecuciones**: `job 2` speedup 2.449 / 61.23 % (0.149575 s vs 0.061068 s), `job 8` 2.652 / 66.29 % (0.133888 s vs 0.050494 s), `job 11` 2.195 / 54.86 % (0.127087 s vs 0.057910 s, `benchmark.csv` actual); π=3.141592653590426 (`sequential`) / 3.141592653590217 (`mpi4`); error 6.33271213e-13 / 4.23661106e-13; N=100000000; 3 reps; fuentes `pi-2/8/11.out`, `benchmark.csv`, `verification.txt`. *(La memoria ET1 anterior, sobre la variante Alpine `ET1/StartUp.ps1`, reporta speedup ~3,90× / ~97 % en 4 núcleos — ver `ET1/Memoria_old.md`; NO es un resultado de este script.)*

---

## Entorno utilizado

> Se Desarrollo para una máquina Windows 11 Pro x64 (host) con VirtualBox 7.1.4r165100 y PowerShell 5.1 (con módulo `Posh-SSH`), para desplegar 3 VMs Debian 12.15.0 headless (`master_HPC`, `worker1_HPC`, `worker2_HPC`) en una red interna `hpc_HPC`

| | Valor  |
|-------|-------|
| Script | `ET1/StartUpHPC.ps1` (PowerShell); twin `ET1/StartUpHPC.sh` (Bash + `VBoxManage` + `sshpass` + `curl`) |
| Cómo se ejecuta | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass; .\ET1\StartUpHPC.ps1`| Requisitos previos | Windows; VirtualBox 7.x (comprueba `VBoxManage --version ^7.`); `VBoxManage`; plantilla `UnattendedTemplates/debian_preseed.cfg`; PowerShell 5.1+ (`Posh-SSH`, se instala solo; `Install-Module Posh-SSH -Scope CurrentUser -Force -AllowClobber`); red para ISO + paquetes, o `-IsoPath` local |
| Parámetros | `-BaseDirectory` (Directorio donde se crean las VMs) `-ClusterId` (Prenombre de las VMs), `-FirstPort` (Puerto inicial de Master), `-IsoPath` (ruta al archivo ISO), `-IsoSha512` (ruta al archivo SHA512), `-InstallTimeoutMinutes` (Espera máxima para la instalación de cada VM) |
| ISO | `debian-12.15.0-amd64-netinst.iso`; `https://cdimage.debian.org/cdimage/archive/12.15.0/amd64/iso-cd/`; SHA512 `23257fab…161e7` Si SHA512 vacío se los salta |
| VM ya existe | Entonces pregunta `¿Borrarlo y volver a crearlo? (Y/n) [por defecto: Y]`; Si No Entonces Empiza la Instalación |
| Artefactos que produce | `verification.txt`, `benchmark.csv`, `DEPLOYMENT_SUCCESS.txt`, `StartUpLog.txt`, `lab-private-key.pem`, `lab-credential.xml`, `debian-hpc-preseed.cfg`, `<VM>-install-timeout.png` (solo en timeout) |
| Entorno reproducible | Script: `ET1/StartUpHPC.ps1`  + OVA (opcional) |
| Señal de éxito | `DEPLOYMENT SUCCESS - all checks passed` + `DEPLOYMENT_SUCCESS.txt`; en fallo `DEPLOYMENT STOPPED`, `No success is claimed: VMs are retained for diagnosis`, sesión SSH cerrada, VMs quedan corriendo. |

### OVA


| Campo | Valor |
|-------|-------|
| Fichero OVA | `[COMPLETAR NOMBRE.ova]` (exportada de las 3 VMs desplegadas) |
| VMs incluidas | `master_HPC`, `worker1_HPC`, `worker2_HPC` |
| Usuario/clave | `hpcuser` + SSH por clave o contraseña `2` |
| Recursos por VM | master `2 vCPU / 2048 MB / 8192 MB`; workers `2 vCPU / 2048 MB / 4096 MB` |
| Cómo importar | `VBoxManage import [NOMBRE.ova]` |


---

## Descripción de las herramientas y tecnologías empleadas


| Categoría | Herramienta | Versión (repo/script) | Para qué se usa |
|-----------|-------------|-----------------------|-----------------|
| Hipervisor | VirtualBox | 7.1.4r165100 | 3 VMs `master_HPC`/`worker1_HPC`/`worker2_HPC` + `VBoxManage` -> `unattended install` + `debian_preseed.cfg` NAT + `intnet` |
| SO invitado | Debian | 12.15.0 `netinst` `x64` | base `systemd` `apt` usuario `hpcuser`, `sudo NOPASSWD` FQDN `*.hpc.test` |
| Automatización | PowerShell + VBoxManage + Posh-SSH | 5.1+/7.x PowerShell 7.6.10 | `ET1/StartUpHPC.ps1` los usa para crear el entorno |
| SSH | OpenSSH | OpenSSH_9.5p2/OpenSSH_9.2p1 | `ssh-keygen -t ed25519`, `authorized_keys`, `known_hosts` etc. |
| Scheduler | Slurm (`slurm-wlm`) | slurm-wlm 22.05.8 (Debian 12) | `slurm.conf` idéntico; `slurmctld`/`slurmd`; `hpc_part`; `sbatch`, `srun`, `sinfo`, `squeue`, `sacct`; `srun --mpi=none`; `srun -N2 -n2 … hostname` etc. |
| Autenticación | MUNGE | munge-0.5.15 (`munge` uid104/gid110) | `/etc/munge/munge.key` + `munge:munge` `0400`, `munge -n | unmunge`, `STATUS: Success`, `AuthType=auth/munge` |
| Almacenamiento | NFS (`nfs-kernel-server`, `nfs-common`) | 1:2.6.2-4+deb12u1 | `/home/hpcuser` exportado por master a `.11/.12`, `rw,sync,no_subtree_check,root_squash`, `_netdev`,libopenmpi-dev`, `mpicc`) | Open MPI 4.1.4 (Debian 12) | `pi_mpi`, 4 rangos / 2  `mountpoint -q` |
| Tiempo | Chrony | chrony 4.3 | `chrony`, `makestep`, `waitsync`, `chronyc sources`/`tracking`, < ~1 s (MUNGE/Slurm), UTC |
| MPI | OpenMPI (`openmpi-bin`, `libopenmpi-dev`, `mpicc`) | Open MPI 4.1.4 (Debian 12) | `pi_mpi`, 4 rangos / 2 nodos; `MPI_Init/Barrier/Wtime/Reduce/Finalize`; `mpirun`/`srun`; `--mca pml ob1 --mca btl self,tcp … 192.168.56.0/24`, `OMP_NUM_THREADS=1` |
| Benchmark | `pi_seq.c`, `pi_mpi.c`, `job.sbatch`, `run_benchmark.sh` | — | π por integración; `sequential` vs `mpi4`; `N=100000000`; 3 reps; `benchmark.csv`; `speedup`, `eficiencia`; `#SBATCH --time=00:10:00`; `MaxTime=00:30:00` |
| Red | VirtualBox NAT + intnet | — | NAT (SSH 127.0.0.1:2220->22 + Internet); red interna `hpc_HPC` `192.168.56.0/24`, `.10/.11/.12`, `hpc.test`, `/etc/hosts`, `d-i netcfg/get_domain hpc.test`, FQDN |
| Paquetes | `openssh-server sudo chrony nfs-common munge slurm-wlm openmpi-bin libopenmpi-dev build-essential nfs-kernel-server` | — | instalados por script |


---

## Breve descripción de las tecnologías utilizadas

**VirtualBox 7.1.4r165100:** hipervisor; crea 3 VMs Debian headless; `VBoxManage unattended install`; NAT + red interna; `screenshotpng`.
**Debian 12.15.0:** SO base, `systemd`, `apt`, `netinst`, preseed, FQDN `hpc.test`; bookworm 12.
**PowerShell (+ Posh-SSH / `VBoxManage`):** orquesta todo desde Windows; `ET1/StartUpHPC.ps1`.
**Bash:** alternativa `ET1/StartUpHPC.sh` (Linux, OpenSSH + `sshpass`).
**Slurm 22.05.8:** cola/gestor; `slurmctld`+`slurmd`; `hpc_part`; `worker[1-2]`; `sbatch`/`srun`. (`slurmctld` y `munge` activos al final.)
**MUNGE 0.5.15:** cripto simétrica ligera; autentica Slurm entre nodos; exige relojes sincronizados y UID/GID iguales.
**Chrony 4.3:** NTP; sincroniza relojes (UTC); `time.cloudflare.com`; offset < ~1 ms.
**NFS:** `/home/hpcuser` compartido; compilar una vez, ejecutar en todos.
**OpenSSH Ed25519:** acceso "sin" contraseña + endurecimiento (`no` password, `no` root).
**OpenMPI 4.1.4 + GCC 12.2.0:** `mpicc`, MPI, `-O2 -lm`, `mpirun`/`srun`.


---

## Descripción de la configuración realizada


### 1. VMs y red

**3 VMs:** `master`(`master_HPC`) + `worker1`(`worker1_HPC`) + `worker2`(`worker2_HPC`); `ClusterId=HPC`; `Domain=hpc.test`, **FQDN** `master.hpc.test`,`worker1.hpc.test`,`worker2.hpc.test` (verificado `hostname` = master/worker1/worker2).
**Recursos:** master `Cpus=2, RamMB=2048, DiskMB=8192`; workers `Cpus=2, RamMB=2048, DiskMB=4096`.
**Red:** NIC1 **NAT** + `nat-pf1 guestssh 127.0.0.1:PORT->22` (**2220/2221/2222**) durante instalación; NIC2 **intnet** `hpc_HPC`, MAC fijo (`080027FA0010/11/12`), IP estática `192.168.56.10/11/12`, `192.168.56.0/24`.
**`/etc/hosts`:** `192.168.56.10 master`, `.11 worker1`, `.12 worker2`.
- *(Nota honesta: `TODO.md` lista como problema "usa DHCP + IPs estáticas conflictivas" para `ET1/StartUp.ps1`; `ET1/StartUpHPC.ps1` no usa DHCP en `hpc_HPC`, usa `intnet` estático.)*

### 2. SO base y paquetes

- Debian 12.15.0 `netinst`, preseed; `openssh-server`, `sudo`, `hpcuser`, `NOPASSWD`; `d-i pkgsel/include` (Debian 12 bookworm, kernel 6.1.0-57-amd64).
- `apt-get install -y chrony nfs-common munge slurm-wlm openmpi-bin libopenmpi-dev build-essential` (+ `nfs-kernel-server` en master)
- Comprueba `command -v slurmctld slurmd munge` (OK: Slurm 22.05.8, MUNGE 0.5.15).

### 3. SSH

- `hpcuser`, Algorithim used of Ed25519 `~/.ssh/id_ed25519`, `authorized_keys` compartido (3 nodos + master->workers + `BatchMode`),
- Conocido: `known_hosts` `[127.0.0.1]:2220`, host key cambiada, `ssh-keygen -R 127.0.0.1` no basta -> borrar línea `^\[127\.0\.0\.1\]:2220`. `sudo -n` OK (verificado: `SUDO_OK` en los 3 nodos).

### 4. MUNGE + Chrony

- MUNGE (autenticación): se genera una única clave `/etc/munge/munge.key` de 1024 B en PowerShell y se copia en base64 a los 3 nodos, con dueño `munge:munge` y permisos `0400`; el demonio `munge` queda activo. Se valida en local (`munge -n | unmunge`) y entre nodos (`munge -n | ssh worker1 unmunge`), exigiendo `STATUS: Success` (verificado: `STATUS: Success (0)`).
- UID/GID idénticos  en los 3 nodos (`hpcuser`, `munge`, `slurm`), porque MUNGE y Slurm comparan credenciales por UID/GID: el `README` lo exige. Las notas ET1 citan `hpcuser` 1001 / `munge` 991 / `slurm` 64030 y `ET1/Memoria.md` `hpcuser` 1000:1000, pero en estas VMs los valores reales son `hpcuser`=1000:1000, `munge`=104:110 y `slurm`=64030. El script no los fija: hay que verificar `id` en cada nodo.
- Chrony (hora): se arranca antes que MUNGE y se fuerza el ajuste con `chronyc -a makestep` + `chronyc waitsync 30 1`, porque una credencial MUNGE lleva marca de tiempo y caducidad (TTL): si los relojes no cuadran, se rechaza aunque la clave sea correcta. `chronyc tracking` confirma `Etc/UTC` y desfase < 1 s (verificado, servidor `tick.espanix.net`: offset 25 µs, RMS 0,23 ms).

### 5. NFS

- En master se instala `nfs-kernel-server` y se exporta `/home/hpcuser` a los workers (`192.168.56.11` y `192.168.56.12`) con `rw,sync,no_subtree_check,root_squash`; después `exportfs -ra`.
- En worker1/worker2 se monta de forma persistente (`_netdev` en `fstab`) y se comprueba con `mountpoint -q`/`findmnt`: MOUNTED `192.168.56.10:/home/hpcuser` en los dos.
- El home se comparte, no se copia: se compila una vez en master y los binarios son visibles en todos los nodos. Con `root_squash`, root remoto se traduce a `nobody`, así que los ficheros deben trabajarse como `hpcuser` y con UID/GID consistentes (es justo lo que rompía una re-ejecución del script hasta hacer `umount -l` antes de tocar el home).
- `showmount -e` no está instalado en master (`SHOWMOUNT_UNAVAILABLE`), pero el montaje real sí se verificó en ambos workers.

### 6. Slurm

**`slurm.conf` idéntico en los 3 nodos:** `ClusterName=hpc_lab`, `SlurmctldHost=master(192.168.56.10)`, `AuthType=auth/munge`, puertos `6817` (slurmctld) y `6818` (slurmd), planificador `sched/backfill`, `SelectType=select/cons_tres` con `CR_CPU_Memory`, `ProctrackType=proctrack/linuxproc`, `TaskPlugin=task/none` y `ReturnToService=2`.
- Nodos y partición: `NodeName=worker[1-2] CPUs=2 RealMemory=1500 State=UNKNOWN` (el script escribe 2000, pero la VM real expone `RealMemory=1500`, con `free` ≈ 1967 MB) y `PartitionName=hpc_part Nodes=worker[1-2] Default=YES MaxTime=00:30:00 State=UP` (`MaxJobCount=10000`).
- Arranque y prueba: `slurmctld` en master y `slurmd` en los workers; el script espera a que ambos estén `idle` y lanza una ejecución distribuida `srun -N2 -n2 --ntasks-per-node=1 hostname`. Verificado: `srun` -> worker1 + worker2, `JobId=2/8/11` con `WEXITSTATUS 0`, y `slurmctld`/`munge` activos al final (a mitad de sesión `slurmctld` figuró `inactive` por reinicios de VM y se reinició sin cerrar las VMs).
- *(Nota honesta: `TODO.md` sobre `ET1/StartUp.ps1` dice "4 tareas / 1 CPU"; `ET1/StartUpHPC.ps1` declara `CPUs=2` con 2 vCPU, que sí encaja con `--ntasks=4`.)*

### 7. Benchmark

- En `master` `/home/hpcuser`: `pi_mpi.c`,`pi_seq.c`,`job.sbatch` (`644`),`run_benchmark.sh` (`+x`, no lo ejecuta el script); compila una vez `mpicc -O2 pi_mpi.c -lm -o pi_mpi`, `gcc -O2 pi_seq.c -lm -o pi_seq`; NFS hace binarios visibles; `sbatch --parsable --wait job.sbatch 100000000` -> `job id=2/8/11`; `pi-*.out`.
- `job.sbatch`: `hpc_part`, `--nodes=2 --ntasks=4 --cpus-per-task=1`, `--time=00:10:00`, `--chdir=/home/hpcuser`, `pi-%j.out/.err`, `OMP_NUM_THREADS=1`, `srun --mpi=none -N1 -n1 ./pi_seq`, `mpirun … ./pi_mpi`, 3 reps, `benchmark.csv`, `awk` speedup/eficiencia. mpi dentro de sbatch, no `srun`, para MPI (ver honestidad) (3 repeticiones; resultados arriba).

### 8. Endurecimiento (hardening)

- Objetivo: dejar SSH solo con clave. Se escribe `/etc/ssh/sshd_config.d/00-hpc-lab.conf` con `KbdInteractiveAuthentication no` y `PermitRootLogin no`, se valida con `sshd -t` y se reinicia `ssh`. La clave privada Ed25519 se guarda como `lab-private-key.pem` (y la credencial en `lab-credential.xml`).
- Estado real hoy en master: `PasswordAuthentication yes`, `KbdInteractiveAuthentication no`, `PermitRootLogin no`. Es decir, la autenticación por clave está generada y verificada (`KEY_AUTH_OK`), pero el login por contraseña sigue disponible a propósito; solo se desactiva si se activa `$DisablePasswordSsh`.

**Configuración propia añadida / pasos propios:** red interna `intnet` + NAT con port-forward SSH; FQDN `hpc.test`; scripts remotos en **base64**; `verification.txt`; `DEPLOYMENT_SUCCESS.txt`; captura de consola en timeout; `Log`/`StartUpLog.txt`.

---

## Desarrollo del trabajo


### Objetivo

Montar un clúster HPC pequeño y reproducible (3 MVs, gestor + 2 compute), con Slurm + MPI + NFS + MUNGE + relojes, y demostrar paralelismo comparando `pi_seq` vs `pi_mpi` (tiempo, speedup, eficiencia), entregando un script que deja todo configurado + capturas.

### Qué intentamos

Primero se investigó varios scripts de referencia (Tiene el trabajo basicamente ya hecho; "no lo vamos a usar" pero sirve de base-ayuda), y se eligió SO: se quiso usar Alpine (~130 MB, musl, OpenRC, apk;S) pero al final `ET1/StartUpHPC.ps1` va con Debian 12.15.0 porque unattended con Debian es lo conocido.

### Línea temporal (de `ET1/Memoria.md`)

| Cuándo (memoria) | Qué pasó | Qué se aprendió / arregló |
|---|---|---|
| 2026-10-20 | Investigación; script de referencia; VMs `*_HPC`, IPs fijas, 2220–2222; master más pesado | partir de ejemplo pero no usarlo tal cual |
| 2026-10-27 | ISO | ruta `cdimage` daba 404; `amd64/iso-cd/debian-12.15.0-amd64-netinst.iso` pero es `debian/12.15.0/...`; teclado es/en use `-` en vez de `/`  |
| 2026-10-31 | `StartUpHPC.psl`, params, helpers, steps | quoting frágil por SSH, se usa Truco de Over The Wire -> base64 + `base64 -d` |
| 2026-11-01 | errores sintaxis; VMs no se creaban si no se corría 2×; `BaseDirectory` | sintaxis; borrado VMs; VirtualBox default dir. |
| 2026-11-11 | rutas; red; FQDN para `unattended install` | `BaseDirectory`; `192.168.77.*` vs `192.168.56.*`; `/srv/hpc` vs `/home/hpcuser`; `Incomplete hostname 'master'` -> `master.hpc.test`; `Parser.ParseFile -> SYNTAX OK` |
| 2026-11-17 | mejoras de robustez | SHA512 skip; VM existente -> preguntar borrar/recrear; `Log` + `StartUpLog.txt` |
| 2026-11-24 | `ConnectNode` timeout (`DEPLOYMENT STOPPED`), problemas de SSH (`known_hosts` `[127.0.0.1]:2220`, host key cambiada), `sshpass` y `sudo -n` | esperar `HPC_INSTALLED`/`HPC_BOOTSTRAP_DONE`; borrar la entrada `[127.0.0.1]:2220` y re-confirmar host key; marker `DEPLOYMENT_SUCCESS.txt` |
| 2026-12-04 | `ET1/StartUpHPC.sh` paridad; `DEPLOYMENT_SUCCESS.txt`; `StartUpLog.txt`; `127.0.0.1:18083` (nota de memoria; no en `ET1/StartUpHPC.ps1`) | Bash sin Posh-SSH |
| 2026-12-05 | Desarrollo final, creando .ova | Se prepara Para exportar y entregar. |

### Metodología / pasos

1. Ejecutar `ET1/StartUpHPC.ps1` (o `ET1/StartUpHPC.sh`) en Windows 11 + VirtualBox 7.1.4; crea VMs, instala Debian, red, SSH, MUNGE, NFS y Slurm.
2. Esperar a que termine: `verification.txt`, `benchmark.csv` y `DEPLOYMENT_SUCCESS.txt` presente en `$BaseDirectory` (2026-12-05 21:14:52).
3. Conectar por SSH con clave: `ssh -i lab-private-key.pem -p 2220 hpcuser@127.0.0.1` (workers 2221/2222).
4. Verificado: `sinfo` idle `worker[1-2]`, `srun`->`worker1`+`worker2`, MUNGE `Success`, Chrony <1 ms, NFS MONTAJE `192.168.56.10:/home/hpcuser`, `id` `hpcuser` 1000, `munge` 104:110, `slurm` 64030.
5. `sbatch --parsable --wait job.sbatch 100000000` -> `job id=2`, `pi-2.out`, `benchmark.csv` (speedup 2.449 / eficiencia 61.23 %).
6. Evidencia real: `bash ET1/slurm_demo.sh`; su salida se incluye íntegra en el Anexo Z.1 de esta memoria.

### Problemas encontrados y soluciones

| Problema | Causa | Solución | Evidencia |
|---|---|---|---|
| Quoting por SSH | enviar código pelado | base64 + `base64 -d`, `RootScript`/`RootFile` | `ET1/StartUpHPC.ps1`; memoria `ET1/Memoria.md` 2026-10-31 |
| `Incomplete hostname 'master'` | `VBoxManage unattended` exige FQDN | `hpc.test`, `master.hpc.test`…, preseed `get_domain hpc.test` | memoria; `ET1/StartUpHPC.ps1` |
| VM no se crea / carpeta residual | reintentos, discos huérfanos | borrar VM, `VBox unregistervm --delete`, preguntar `[por defecto Y]` | `ET1/StartUpLog.txt`, memoria |
| `known_hosts` `[127.0.0.1]:2220` | host key recreada / puerto en nombre | borrar línea match `^\[127\.0\.0\.1\]:2220`, re-`yes` | memoria 2026-11-24 |
| `DEPLOYMENT STOPPED: Timeout waiting for master` | no llegó `HPC_INSTALLED` a tiempo | `InstallTimeoutMinutes`, `Complete-NodeBootstrap`, `HPC_BOOTSTRAP_DONE`, `screenshotpng`, inspect `/var/log/hpc-install-bootstrap.log`, `journalctl -u ssh`, VMs retenidas | memoria; código `ConnectNode` |
| UID/GID | NFS/Munge/Slurm exigen iguales | verificar `id`; (memoria ET1 cita 1001/991/64030; `ET1/StartUpHPC.ps1` no fija) | `README`, memoria |
| `root_squash` NFS | root remoto squasheado | `hpcuser` + uids consistentes | código NFS |
| `srun` vs `mpirun` | MPI en Slurm | `srun --mpi=none` seq; `mpirun --mca …` en sbatch; `srun -N2 -n4` Slurm-native como mejora sugerida | `job.sbatch` |
| ISO SHA512 no disponible | hash vacío | `ISO checksum verification SKIPPED` (no falla) | memoria `TO REFACTOR`; código |
| Sintaxis PowerShell | script grande | `Parser.ParseFile -> SYNTAX OK`; `$ErrorActionPreference='Stop'` | memoria; código |
| `slurmctld` inactivo / nodos `unk` | reinicios de VM del despliegue en curso | dejar terminar el despliegue; servicios activos | `sinfo idle` (2026-12-05) |
| `showmount` no instalado | paquete ausente | usar `findmnt` / `/etc/exports.d/hpc.exports` | `verification.txt` |
| Slurm `RealMemory=1500` vs 2000 del script | RAM real de la VM ~1967 MB | ajustar `slurm.conf` | `scontrol show node` |
| `PasswordAuthentication` sigue `yes` | el script no la quitó esta ejecución | revisar `sshd_config.d` y reiniciar ssh | `sshd -T` |

### Resultados obtenidos


| Modo | π | error | segundos (media 3) | procesos | N |
|------|---|-------|--------------------|----------|---|
| `sequential` (pi_seq, `srun -N1 -n1`) | 3.141592653590426 | 6.33271213e-13 | 0.149575 / 0.133888 / 0.127087 (jobs 2/8/11) | 1 | 100000000 |
| `mpi4` (pi_mpi, 2 nodos × 2 procs) | 3.141592653590217 | 4.23661106e-13 | 0.061068 / 0.050494 / 0.057910 (jobs 2/8/11) | 4 | 100000000 |

**Speedup (secuencial / MPI4):** **2.449 / 2.652 / 2.195** (jobs 2/8/11) · **Eficiencia:** **61.23 / 66.29 / 54.86 %**  *(fórmula en `awk`; no se inventa)*


---

## Comandos utilizados para el despliegue del trabajo

**Comandos Para recrear el sistema.** + `ET1/StartUpHPC.ps1`
> Filesystem as It should be created.
>
>VMs   <- -BaseDirectory
>|
>|-- master_HPC\                  # VM master de VirtualBox (script la haze )
>|   |-- master_HPC.vbox
>|   |-- master_HPC.vdi           
>|   |-- Logs\
>|   L__ Unattended-*-preseed.cfg 
>|-- worker1_HPC\                 # VM worker1 de VirtualBox 
>|   |-- worker1_HPC.vbox
>|   |-- worker1_HPC.vdi
>|   L__ ...
>|-- worker2_HPC\
>|   L__ ...
>|
>|-- debian-12.15.0-amd64-netinst.iso   # ISO (se descarga aquí si falta)
>|-- debian-hpc-preseed.cfg            
>|
>|-- verification.txt                 
>|-- benchmark.csv                    
>|-- DEPLOYMENT_SUCCESS.txt           
>|-- lab-private-key.pem            
>L__ lab-credential.xml              

### 1. Ejecutar el script (Windows PowerShell)

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass ;
.\ET1\StartUpHPC.ps1                                  
```

### 2. Acceso por SSH (clave, tras endurecimiento; `hpcuser`; NOPASSWD sudo)

```powershell
$Base = '<BaseDirectory>'                               # tu Directorio con el VM's
$c = Import-Clixml "$Base\lab-credential.xml"           # Aca se creara la clave
$s = New-SSHSession -ComputerName 127.0.0.1 -Port 2220 -Credential $c -KeyFile 
"$Base\lab-private-key.pem" -AcceptKey
Invoke-SSHCommand -SSHSession $s -Command "hostname; id; whoami" -TimeOut 30
Invoke-SSHCommand -SSHSession $s -Command "cd /home/hpcuser; sbatch --parsable --wait job.sbatch 100000000" 
```
- To connect to each of the machines:

```bash
ssh -i "<Base>/lab-private-key.pem" -p 2220 hpcuser@127.0.0.1   # master
ssh -i "<Base>/lab-private-key.pem" -p 2221 hpcuser@127.0.0.1   # worker1
ssh -i "<Base>/lab-private-key.pem" -p 2222 hpcuser@127.0.0.1   # worker2
```

### 3. Verificación del clúster (en `master`, como `hpcuser`)

```bash
hostname; id; whoami
sudo -n true && echo SUDO_OK
sinfo                                          # hpc_part, worker[1-2] idle
sinfo -N
srun -N2 -n2 --ntasks-per-node=1 hostname      # -> worker1 worker2
squeue; sacct -j <JOB_ID>
munge -n | unmunge | grep STATUS               # STATUS: Success (3 nodos)
munge -n | ssh worker1 unmunge | grep STATUS
chronyc sources; chronyc tracking              # < ~1 s
findmnt -no SOURCE /home/hpcuser               # workers -> 192.168.56.10:/home/hpcuser
showmount -e localhost; ls -l /home/hpcuser
```

### 4. Benchmark (en `master`, `/home/hpcuser`)

```bash
cd /home/hpcuser
# ficheros que crea el script: pi_mpi.c pi_seq.c job.sbatch run_benchmark.sh
sbatch job.sbatch 100000000                    # usa job.sbatch generado
sbatch --parsable --wait job.sbatch 100000000  # como hace el script; espera fin
squeue
cat /home/hpcuser/benchmark.csv
cat /home/hpcuser/pi-*.out /home/hpcuser/pi-*.err
# recompilar a mano:
mpicc -O2 pi_mpi.c -lm -o pi_mpi
gcc   -O2 pi_seq.c -lm -o pi_seq
# otras ejecuciones:
srun --mpi=none -N1 -n1 ./pi_seq 100000000
srun -N2 -n4 ./pi_mpi 100000000                # Slurm-native (sugerencia; el script usa mpirun)
./run_benchmark.sh 100000000                   # [OJO: NO envuelve sbatch; ver honestidad]
```

### 5. Captura la VM (Principalmente por si da errores)

```powershell
$VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'   # o VBoxManage en PATH
$Base = '<BaseDirectory>'
New-Item -ItemType Directory -Force "$Base\Evidence" | Out-Null
foreach ($vm in 'master_HPC','worker1_HPC','worker2_HPC') {
    & $VBoxManage controlvm $vm screenshotpng "$Base\Evidence\$vm.png"
}
```

### 6. Otros comandos usados 

```text
VBoxManage createvm/modifyvm/createmedium/storageattach/unattended install/startvm/controlvm/list hdds/unregistervm
VBoxManage list runningvms / showvminfo --machinereadable / controlvm screenshotpng; systemctl is-active|status; journalctl -u slurmctld; scontrol show node|config; dpkg-query -W; ip -br a; timedatectl; chronyc sources|tracking; munge -n | unmunge; findmnt; last reboot
```

---

## Capturas que demuestran el funcionamiento

**"Capturas donde se demuestre el funcionamiento"** **No se admiten vídeos.**

> Cómo leerlo: cada captura tiene su comando (PowerShell en Windows, SSH ya configurado, contraseña temporal `2`) y justo debajo la Imagen. `<BaseDirectory>` es la carpeta `VMs` del despliegue.

**Identidad y nodos**

#### C1 - identidad del usuario y sudo en master

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "hostname; id; whoami; sudo -n true && echo SUDO_OK"
```

![C1 - identidad y sudo](capturas/C1.png)

#### C14 - mismos UID/GID en los 3 nodos

```powershell
foreach ($p in 2220,2221,2222) { ssh -p $p hpcuser@127.0.0.1 "id hpcuser" }
```

![C14 - id hpcuser en los 3 nodos](capturas/C14.png)

**Slurm**

#### C2 - partición y nodos idle

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "sinfo; sinfo -N -o '%N %T'"
```

![C2 - sinfo con worker[1-2] idle](capturas/C2.png)
![C2 - sinfo con worker[1-2] idle](capturas/C2_alt.png)


#### C3 - ejecución distribuida

```powershell
ssh -p 2220 hpcuser@127.0.0.1 'srun -N2 -n2 --ntasks-per-node=1 bash -c ''echo OK on $(hostname) task=$SLURM_PROCID/$SLURM_NTASKS; exit 0''; echo "srun rc=$?"'
```

![C3 - srun en worker1 y worker2 con rc=0](capturas/C3.png)


#### C8 - cola y envío de job

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "sbatch --wrap='sleep 10; hostname'; squeue; scontrol show job"
```

![C8 - squeue y job enviado](capturas/C8.png)

#### C15 - Script custom para prueba completa de Slurm

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "bash /home/hpcuser/slurm_demo.sh"
```
![C15 - Prueba General](capturas/C15.png)



**Servicios del clúster**

#### C4 - MUNGE funciona

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "munge -n | unmunge"
```

![C4 - MUNGE STATUS Success](capturas/C4.png)

(repetir en los puertos 2221 y 2222)

#### C5 - relojes sincronizados (Chrony)

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "chronyc sources; chronyc tracking"
```

![C5 - chronyc tracking offset < 1 s](capturas/C5.png)

#### C6 - home compartido por NFS

```powershell
ssh -p 2221 hpcuser@127.0.0.1 "echo 'prueba NFS desde worker1' > /home/hpcuser/nfs_prueba.txt; findmnt -no SOURCE /home/hpcuser"
ssh -p 2220 hpcuser@127.0.0.1 "cat /home/hpcuser/nfs_prueba.txt"
ssh -p 2222 hpcuser@127.0.0.1 "cat /home/hpcuser/nfs_prueba.txt"
ssh -p 2222 hpcuser@127.0.0.1 "findmnt"
```

![C6 - fichero escrito en worker1 leído en master y worker2](capturas/C6.png)


#### C7 - SSH por clave, sudo y hardening

```powershell
ssh -v -i "<BaseDirectory>\lab-private-key.pem" -o PreferredAuthentications=publickey -o PasswordAuthentication=no -p 2220 hpcuser@127.0.0.1 "hostname; sudo -n id" 2>&1 | Select-String 'Authenticated|master|uid='
ssh -o PreferredAuthentications=publickey -o PasswordAuthentication=no -o BatchMode=yes -p 2220 hpcuser@127.0.0.1 hostname
ssh -p 2220 hpcuser@127.0.0.1 "sudo -n sshd -T | grep -e passwordauthentication -e kbdinteractiveauthentication -e permitrootlogin -e pubkeyauthentication"
```


![C7 - autenticación publickey real y sudo root](capturas/C7.png)



**Benchmark**

#### C9 - salida del job MPI

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "cat /home/hpcuser/pi-*.out"
```

![C9 - pi, error, speedup y eficiencia](capturas/C9.png)

#### C10 - CSV del benchmark

```powershell
ssh -p 2220 hpcuser@127.0.0.1 "cat /home/hpcuser/benchmark.csv"
Get-Content "<BaseDirectory>\benchmark.csv"
```

![C10 - benchmark.csv](capturas/C10.png)

**Artefactos del script** (en `<BaseDirectory>\VMs\`)

#### C11 - evidencia de la ejecución

```powershell
Get-Content "<BaseDirectory>\verification.txt"
```

![C11 - verification.txt](capturas/C11.png)

#### C12 - marker de éxito (Con existir prueba funcionamiento)

```powershell
Test-path "<BaseDirectory>\DEPLOYMENT_SUCCESS.txt"
```

![C12 - DEPLOYMENT_SUCCESS](capturas/C12.png)

#### C13 - log del despliegue

```powershell
Get-Content "<BaseDirectory>\StartUpLog.txt" -Tail 40
```

**Posicion De Script** (durante debug lo gaurdaba en `$PSScriptRoot\StartupLog.txt`)


![C13 - StartUpLog.txt](capturas/C13.png)



---

## Conclusiones


**Objetivo:** montar 3-MV HPC con Slurm+MPI+MUNGE+Chrony+NFS+SSH y benchmark reproducible; script con todo configurado. `README`/`Requirements`. *(alcanzado en la ejecución verificada: `sinfo` idle, `srun` distribuido, MUNGE/NFS/SSH/Chrony OK y benchmark `job id=2` exitoso)*
**Lo que funcionó (según memoria ET1, no tu resultado medido):** clúster 3 nodos, `sinfo idle`, `srun -N2 -n2 hostname`, MUNGE, NFS, SSH Ed25519, Chrony<1s, UID/GID, base64-quoting, FQDN, señal `DEPLOYMENT SUCCESS`. **Live hoy verificado; `DEPLOYMENT_SUCCESS.txt` presente (21:14:52); `slurmctld` activo; speedup 2.195–2.652.**
**Resultado clave:** **speedup 2.195–2.652 / eficiencia 54.86–66.29 %** en 3 ejecuciones (`job 2/8/11`; última 2.195 / 54.86 %; 3 reps, N=1e8, 4 procs/2 nodos). *(Memoria ET1 antigua, otro script: ~3,90×/~97 %.)*
**Aprendizajes:** Slurm/MPI/MUNGE/NFS/SSH/Chrony, unattended VirtualBox, FQDN, UID/GID, `root_squash`, `known_hosts`, `sbatch`/`srun`, `srun` vs `mpirun`, base64. La eficiencia 61 % (frente al ~97 % que sugiere `PROOF.md`) indica margen: la red interna virtualizada y el arranque MPI pesan; `srun -n4` podría mejorar.
**Problemas:** listados arriba + `TODO.md`.
**Qué NO funcionó / limitaciones honestas:** `ET1/StartUp.ps1` (Alpine) **no está en esta copia** y `TODO.md` lo marca incompleto; `ET1/StartUpHPC.ps1` corrige mucho pero **`ET1/StartUpHPC.ps1` ya produjo `verification.txt`+`benchmark.csv`; live se verifica `sinfo`/`srun`/MUNGE/Chrony/NFS; `slurmctld` reiniciado; `DEPLOYMENT_SUCCESS.txt` presente**, `sbatch --wait`/`mpirun`-en-`sbatch` no probados por mí, no `AcroForm`, `PROOF.md`/`Chats.md` rutas/nombres divergentes, `Set-ExecutionPolicy` header erróneo, `220` vs `2220`, `C:\HPC_Lab_VMs` vs `…\VMs`, `hpcuser` **1000**, `munge` **104:110**, `slurm` **64030**, `root_squash`, `run_benchmark.sh` no en sbatch, chequeos superficiales (no se verifica π/error/speedup/filas; `sbatch --wait`+`Remote`, `;` sin `set -e` en compilar), **no `srun` para MPI**, etc. [COMPLETAR lo vuestro]
**Mejoras futuras (`TODO` + `TO REFACTOR` + honestidad previa):** corregir `ET1/StartUp.ps1` o usar `ET1/StartUpHPC.ps1`; `srun -n4` vs `mpirun`; `set -e` compilar; verificar `benchmark.csv`/π/speedup; fijar UID/GID; `KbdInteractiveAuthentication no`/`PermitRootLogin no`; responder hostname FQDN; arreglar `Set-ExecutionPolicy`; `PROOF.md` nombres reales; `;cluster` `--parsable`; `srun`-en-`job.sbatch`; **no repetir secretos**. [COMPLETAR]

---

## Bibliografía utilizada

  Para organizar el trabajo en grupo.

> [!WARNING]  AI USAGE WARNING DISCLAIMER
> Model : I Don't know I have this automatized, and Prompt being:
>```Given Current Information about this project, write a Tasks.md acording to this Template.md that containes given checkmarks to follow as to do list, and a timeline of the project as to being complete once all marks are checked.```
 
> [!WARNING]  AI USAGE WARNING DISCLAIMER
> Model : I Don't know I have this automatized, and Prompt being:
>``` Traduce el script de powershell para tener cambios equivalentes a su cotnraparte de StartUpHPC.ps1```
 
 

**Slurm Workload Manager Documentation.** https://slurm.schedmd.com/documentation.html (accedido 2026-11-01).
**Slurm `sbatch` example.** https://doc.hpc.iter.es/latest/en/slurm/example_script.html (accedido 2026-11-11). *(`References.md`.)*
**Open MPI Documentation / FAQ / Tutorials.** https://www.open-mpi.org/doc/ · https://www.open-mpi.org/faq/ (accedido 2026-11-11).
**MUNGE — Authentication Service.** https://github.com/dun/munge · https://dun.github.io/munge/ (accedido 2026-11-11).
**Debian 12 (Bookworm) Release Notes / Installation Guide.** https://www.debian.org/releases/bookworm/ (accedido 2026-10-27).
**Debian `netinst` ISO (D12.15.0).** https://cdimage.debian.org/cdimage/archive/12.15.0/amd64/iso-cd/debian-12.15.0-amd64-netinst.iso (accedido 2026-10-27).
**VirtualBox Manual / `VBoxManage` / Unattended.** https://www.virtualbox.org/manual/ (accedido 2026-10-31).
**Reddit: VirtualBox unattended guest install / hostname FQDN.** https://www.reddit.com/r/virtualbox/comments/h7eja0/complete_newb_question_unattended_guest_install/ (accedido 2026-11-11). *(`References.md`, memoria.)*
**`nfs(5)`, `exports(5)`.** https://man7.org/linux/man-pages/man5/exports.5.html (accedido 2026-11-11).
**Chrony documentation.** https://chrony-project.org/documentation.html (accedido 2026-11-11).
**OpenSSH.** https://www.openssh.com/manual.html (accedido 2026-12-04).
**Slurm + MPI (maltsev-andrey).** https://github.com/maltsev-andrey/hpc-cluster-slurm-mpi (accedido 2026-10-20). *(`References.md`.)*
**intro2HPC (marcohernandezusal).** https://github.com/marcohernandezusal/intro2HPC (accedido 2026-10-20). *(`References.md`.)*
**slurm-mini-cluster (KrxGu).** https://github.com/KrxGu/slurm-mini-cluster (accedido 2026-10-20). *(`References.md`.)*
**NFS Best Practices (Red Hat).** https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/9/html/managing_file_systems/setting-up-an-nfs-server_managing-file-systems (accedido 2026-11-17). *(`ET1/Memoria_old.md`.)*
**[Archivos propios del Repo]** `Requirements.md`, `PROOF.md`, `README.md`, `TODO.md`, `References.md`, `Tasks.md`, `ET1/Memoria.md`, `ET1/StartUpHPC.ps1`, `ET1/StartUpLog.txt`. (accedido 2026-12-05).
**Posh-SSH (módulo SSH de PowerShell).** https://github.com/darkoperator/Posh-SSH (accedido 2026-10-31).

---

## Anexos

### A. `job.sbatch` (generado por `ET1/StartUpHPC.ps1`, `/home/hpcuser/job.sbatch`, `chmod 644`)

> Estos archivos Generados por `ET1/StarUpHPC.ps1` son los usados en las propias pruebas

```bash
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
```

### B. `pi_mpi.c` (`mpicc -O2 pi_mpi.c -lm -o pi_mpi`; en master `/home/hpcuser`, NFS compartido)

```c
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
```

### C. `pi_seq.c` (`gcc -O2 pi_seq.c -lm -o pi_seq`)

```c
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
```

### D. `run_benchmark.sh`

```bash
#!/bin/bash
set -euo pipefail
cd /home/hpcuser
N="${1:-100000000}"
echo "=== BENCHMARK: pi sequential vs pi_mpi (Slurm, 2 nodes x 2 procs) ==="
date
srun --mpi=none -N1 -n1 ./pi_seq "$N"
mpirun --mca pml ob1 --mca btl self,tcp --mca btl_tcp_if_include 192.168.56.0/24 --mca oob_tcp_if_include 192.168.56.0/24 ./pi_mpi "$N"
```

### E. `slurm.conf` (idéntico en los 3 nodos)

```ini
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
NodeName=worker[1-2] CPUs=2 RealMemory=2000 State=UNKNOWN
PartitionName=hpc_part Nodes=worker[1-2] Default=YES MaxTime=00:30:00 State=UP
```

### F. Evidencia generada En la Maquina Origen

`verification.txt`, `benchmark.csv`, `DEPLOYMENT_SUCCESS.txt`, `StartUpLog.txt`, `pi-<jobid>.out`, `pi-<jobid>.err`, `lab-credential.xml`, `lab-private-key.pem`, `debian-hpc-preseed.cfg`, `<VM>-install-timeout.png`.


</div>



## Anexo Z.1 - Salida real de `ET1/slurm_demo.sh` (2026-12-05, master)

> Copiada tal cual de la ejecución en `master`. Cada línea `$ ...` es el comando exacto ejecutado y debajo va su salida real. No sera igual que la Captura pero es el mismo script.

```text
# Slurm demo - Sat Dec  5 08:38:16 PM UTC 2026
# host: master  version: slurm-wlm 22.05.8

########################################################################
## 1. Topologia: nodos, particion y configuracion
########################################################################

$ sinfo -o %P %a %l %D %t %N
PARTITION AVAIL TIMELIMIT NODES STATE NODELIST
hpc_part* up 30:00 2 idle worker[1-2]

$ scontrol show partition hpc_part
PartitionName=hpc_part
   AllowGroups=ALL AllowAccounts=ALL AllowQos=ALL
   AllocNodes=ALL Default=YES QoS=N/A
   DefaultTime=NONE DisableRootJobs=NO ExclusiveUser=NO GraceTime=0 Hidden=NO
   MaxNodes=UNLIMITED MaxTime=00:30:00 MinNodes=0 LLN=NO MaxCPUsPerNode=UNLIMITED
   Nodes=worker[1-2]
   PriorityJobFactor=1 PriorityTier=1 RootOnly=NO ReqResv=NO OverSubscribe=NO
   OverTimeLimit=NONE PreemptMode=OFF
   State=UP TotalCPUs=4 TotalNodes=2 SelectTypeParameters=NONE
   JobDefaults=(null)
   DefMemPerNode=UNLIMITED MaxMemPerNode=UNLIMITED
   TRES=cpu=4,mem=3000M,node=2,billing=4


$ scontrol show node worker1
NodeName=worker1 Arch=x86_64 CoresPerSocket=1 
   CPUAlloc=0 CPUEfctv=2 CPUTot=2 CPULoad=0.01
   AvailableFeatures=(null)
   ActiveFeatures=(null)
   Gres=(null)
   NodeAddr=worker1 NodeHostName=worker1 Version=22.05.8
   OS=Linux 6.1.0-57-amd64 #1 SMP PREEMPT_DYNAMIC Debian 6.1.192-3 (2026-11-26) 
   RealMemory=1500 AllocMem=0 FreeMem=1745 Sockets=2 Boards=1
   State=IDLE ThreadsPerCore=1 TmpDisk=0 Weight=1 Owner=N/A MCS_label=N/A
   Partitions=hpc_part 
   BootTime=2026-12-05T20:13:19 SlurmdStartTime=2026-12-05T20:14:37
   LastBusyTime=2026-12-05T20:28:08
   CfgTRES=cpu=2,mem=1500M,billing=2
   AllocTRES=
   CapWatts=n/a
   CurrentWatts=0 AveWatts=0
   ExtSensorsJoules=n/s ExtSensorsWatts=0 ExtSensorsTemp=n/s


$ scontrol show config | grep <claves>
AccountingStorageType   = accounting_storage/none
ClusterName             = hpc_lab
MaxNodeCount            = 2
MpiDefault              = none
ProctrackType           = proctrack/linuxproc
SchedulerType           = sched/backfill
SelectType              = select/cons_tres
SelectTypeParameters    = CR_CPU_MEMORY
SlurmctldHost[0]        = master(192.168.56.10)
SlurmctldPort           = 6817
SlurmdPort              = 6818
TaskPlugin              = task/none
TaskPluginParam         = (null type)
  -> hpc_part tiene 2 nodos worker[1-2], 2 CPUs cada uno (4 slots). SelectType=cons_tres + CR_CPU_MEMORY. AccountingStorageType=none (por eso sacct no guarda historial).

########################################################################
## 2. Selecci├│n de recursos: c├│mo reparte Slurm las tareas
########################################################################

$ srun -N2 -n2 --ntasks-per-node=1 hostname
worker1
worker2

$ srun -N2 -n4 bash -c echo "host=$(hostname) PROCID=$SLURM_PROCID NODEID=$SLURM_NODEID LOCALID=$SLURM_LOCALID NTASKS=$SLURM_NTASKS NODELIST=$SLURM_NODELIST"
srun: job 43 queued and waiting for resources
srun: job 43 has been allocated resources
host=worker2 PROCID=2 NODEID=1 LOCALID=0 NTASKS=4 NODELIST=worker[1-2]
host=worker2 PROCID=3 NODEID=1 LOCALID=1 NTASKS=4 NODELIST=worker[1-2]
host=worker1 PROCID=0 NODEID=0 LOCALID=0 NTASKS=4 NODELIST=worker[1-2]
host=worker1 PROCID=1 NODEID=0 LOCALID=1 NTASKS=4 NODELIST=worker[1-2]
  -> Con -n4 se crean 4 tareas: 2 por nodo (2 CPUs cada nodo). SLURM_PROCID es el rango global y SLURM_NODEID el nodo.

########################################################################
## 3. Ciclo de vida de un job: PENDING -> RUNNING -> COMPLETED
########################################################################

submitted J1=44 (-N2 -n4: ocupa los 4 slots)
J1 ya est├í RUNNING; ahora env├¡o J2
submitted J2=45 (mientras J1 corre, J2 no puede empezar)
  t=1s J2 ST=PENDING Reason=None
  t=2s J2 ST=PENDING Reason=None
  t=3s J2 ST=PENDING Reason=None
  t=4s J2 ST=PENDING Reason=Resources

$ squeue
             JOBID PARTITION     NAME     USER ST       TIME  NODES NODELIST(REASON)
                45  hpc_part     wrap  hpcuser PD       0:00      1 (Resources)
                44  hpc_part     wrap  hpcuser  R       0:03      2 worker[1-2]

$ scontrol show job 45 | grep -E 'JobState|Reason'
   JobState=PENDING Reason=Resources Dependency=(null)

$ scontrol show job 44 | grep -E 'JobState|NodeList|NumNodes|NumCPUs|TRES'
   JobState=RUNNING Reason=None Dependency=(null)
   ReqNodeList=(null) ExcNodeList=(null)
   NodeList=worker[1-2]
   NumNodes=2 NumCPUs=4 NumTasks=4 CPUs/Task=1 ReqB:S:C:T=0:0:*:*
   TRES=cpu=4,mem=3000M,node=2,billing=4
  -> J2 queda PENDING con Reason=Resources: no hay slots libres. Slurm encola y asigna cuando se liberan.

scancel 45 (J2 cancelado)

J1 terminado. Fichero de salida slurm-44.out:
JOB1 master=worker1
worker2
worker1

########################################################################
## 4. Estado de nodo: DRAIN y RESUME (reversible, requiere admin)
########################################################################

$ sudo -n scontrol update NodeName=worker1 State=DRAIN Reason=demo: drain temporal

$ sinfo -o %P %D %t %N
PARTITION NODES STATE NODELIST
hpc_part* 1 drain worker1
hpc_part* 1 idle worker2

$ sudo -n scontrol update NodeName=worker1 State=RESUME

$ sinfo -o %P %D %t %N
PARTITION NODES STATE NODELIST
hpc_part* 2 idle worker[1-2]
  -> DRAIN impide aceptar jobs nuevos; RESUME lo devuelve a idle. Se ha restaurado.

########################################################################
## 5. MPI entre nodos dentro de una reserva de Slurm
########################################################################

sbatch --wait mpi_hosts.sbatch -> job 46
--- srun (pasos de Slurm) ---
worker1
worker2
worker2
worker1
--- mpirun (OpenMPI) ---
worker1
worker1
worker2
worker2
rank 0 on worker1
rank 1 on worker1
rank 2 on worker2
rank 3 on worker2
  -> srun reparte pasos de Slurm; mpirun reparte rangos MPI (4 procesos, 2 nodos x 2).

########################################################################
## 6. Job array: varias tareas con un solo sbatch
########################################################################

submitted array=47
--- slurm-47_1.out
array task 1 on worker1
--- slurm-47_2.out
array task 2 on worker2
  -> SLURM_ARRAY_TASK_ID identifica cada tarea del array.

########################################################################
## 7. Cancelar un job en ejecucion
########################################################################
submitted J3=49

$ squeue -j 49
             JOBID PARTITION     NAME     USER ST       TIME  NODES NODELIST(REASON)
                49  hpc_part     wrap  hpcuser  R       0:01      1 worker1

$ scancel 49

$ squeue -j 49
             JOBID PARTITION     NAME     USER ST       TIME  NODES NODELIST(REASON)
  -> scancel lo elimina: ya no aparece en la cola.

########################################################################
## 8. Estado final: cola vacia
########################################################################

$ squeue
             JOBID PARTITION     NAME     USER ST       TIME  NODES NODELIST(REASON)

$ sinfo -N -o %N %T
NODELIST STATE
worker1 idle
worker2 idle

# fin Sat Dec  5 08:39:03 PM UTC 2026
```

## Anexo Z.2 - `benchmark.csv` (job 11, la ejecución más reciente)

```csv
mode,pi,error,seconds,processes,iterations
sequential,3.141592653590426,6.33271213e-13,0.132412809,1,100000000
mpi4,3.141592653590217,4.23661106e-13,0.056363584,4,100000000
sequential,3.141592653590426,6.33271213e-13,0.120516371,1,100000000
mpi4,3.141592653590217,4.23661106e-13,0.064198279,4,100000000
sequential,3.141592653590426,6.33271213e-13,0.128331649,1,100000000
mpi4,3.141592653590217,4.23661106e-13,0.053169038,4,100000000
```

Resumen de las ejecuciones (`pi-*.out` / `verification.txt`):

- `job 2`: mean sequential 0.149575 s; mean MPI4 0.061068 s; speedup 2.449; eficiencia 61.23 %
- `job 8`: mean sequential 0.133888 s; mean MPI4 0.050494 s; speedup 2.652; eficiencia 66.29 %
- `job 11` (actual): mean sequential 0.127087 s; mean MPI4 0.057910 s; speedup 2.195; eficiencia 54.86 %

Qué representa cada cosa:

**`mode`**: `sequential` = `pi_seq` en un solo proceso; `mpi4` = `pi_mpi` con 4 procesos OpenMPI repartidos en 2 nodos.
**`pi` / `error`**: el valor de π calculado por integración numérica y su error absoluto frente a `acos(-1)`, para comprobar que el paralelismo no altera el resultado.
**`seconds`**: el tiempo de la parte de cálculo (Wall time medido con `MPI_Wtime`/`clock_gettime`), el dato con el que se comparan modos.
**`processes` / `iterations`**: cuántos procesos intervinieron y cuántos puntos (`N=100000000`) se integraron.
**speedup** = tiempo secuencial medio / tiempo MPI4 medio: cuántas veces más rápido va en paralelo (ideal 4 con 4 procesos).
**eficiencia** = speedup / 4: qué fracción del ideal se aprovecha; el 55–66 % indica que el arranque de MPI y la red virtualizada pesan, no que el cálculo esté mal asi que sale ese resultado.

## Anexo Z.3 - `verification.txt`

```text
SSH + HOSTNAME + SUDO
master: master | hpcuser | SUDO_OK
worker1: worker1 | hpcuser | SUDO_OK
worker2: worker2 | hpcuser | SUDO_OK
MUNGE
STATUS:          Success (0)
UID:             hpcuser (1000)
GID:             hpcuser (1000)
NFS EXPORT
SHOWMOUNT_UNAVAILABLE
worker1 NFS: MOUNTED | 192.168.56.10:/home/hpcuser
worker2 NFS: MOUNTED | 192.168.56.10:/home/hpcuser
SLURM / DISTRIBUTED EXECUTION / BENCHMARK
PARTITION AVAIL  TIMELIMIT  NODES  STATE NODELIST
hpc_part*    up      30:00      2   idle worker[1-2]
DISTRIBUTED_HOSTNAME
worker1
worker2
BENCHMARK
mode,pi,error,seconds,processes,iterations
sequential,3.141592653590426,6.33271213e-13,0.132412809,1,100000000
mpi4,3.141592653590217,4.23661106e-13,0.056363584,4,100000000
sequential,3.141592653590426,6.33271213e-13,0.120516371,1,100000000
mpi4,3.141592653590217,4.23661106e-13,0.064198279,4,100000000
sequential,3.141592653590426,6.33271213e-13,0.128331649,1,100000000
mpi4,3.141592653590217,4.23661106e-13,0.053169038,4,100000000
Mean sequential 0.127087s; mean MPI4 0.057910s; speedup 2.195; efficiency 54.86%
STDERR
```
</div>
