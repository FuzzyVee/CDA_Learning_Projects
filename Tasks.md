<div style="text-align: right; margin-bottom: 12px;">
  <span style="font-size: 0.75em; background: #e0e0e0; color: #333; padding: 2px 8px; border-radius: 10px; font-weight: bold;">
     2026-10-29
  </span>
</div>
</div>

---
### Fase 1: Despliegue de la Infraestructura de Virtualización (MVs)

* [ ] **Ejecutar Script de PowerShell (** **StartUp.ps1** **)**:
  * [ ] Crear MV `master` (2 vCPUs, 2 GB RAM, 6 GB Disco, IP `192.168.56.10`).
  * [ ] Crear MV `worker1` (1 vCPU, 1 GB RAM, 4 GB Disco, IP `192.168.56.11`).
  * [ ] Crear MV `worker2` (1 vCPU, 1 GB RAM, 4 GB Disco, IP `192.168.56.12`).
* [ ] **Configurar Redes en VirtualBox**:
  * [ ] **NIC 1 (** **intnet** **/** **hpc\_net** **)**: Red privada aislada para tráfico HPC, Slurm, MPI y NFS.
  * [ ] **NIC 2 (** **NAT** **\+ Port Forwarding)**: Red para acceso SSH externo (puertos `2220`, `2221`, `2222`) y descargas de paquetes.
* [ ] **Configurar Red e Identidad en el SO Linux**:
  * [ ] Asignar nombres de host (`hostnamectl set-hostname master`, `worker1`, `worker2`).
  * [ ] Configurar `/etc/hosts` en los 3 nodos asociando las IPs de la red privada `hpc_net`.

---

### Fase 2: Configuración de Servicios Base (En TODOS los nodos)

* [ ] **Sincronización Horaria (Chrony / NTP)**:
  * [ ] Instalar y configurar `chrony` en todos los nodos.
  * [ ] Verificar que la diferencia horaria entre nodos sea &lt; 1 segundo (requisito crítico de Munge).
* [ ] **Creación Homogénea de Usuarios (UID / GID)**:
  * [ ] Crear grupo y usuario para ejecución de trabajos (ej. `hpcuser` con UID/GID `1001` idéntico en los 3 nodos).
  * [ ] Verificar que los usuarios `slurm` y `munge` tengan UIDs/GIDs idénticos en todo el clúster.
* [ ] **Autenticación por Clave Pública SSH**:
  * [ ] Generar par de claves SSH (`ssh-keygen -t rsa`) para `hpcuser` en `master`.
  * [ ] Distribuir `id_rsa.pub` en `authorized_keys` de todos los nodos para permitir SSH transparente sin contraseña.

---

### Fase 3: Sistema de Archivos Compartido (NFS)

* [ ] **Configurar Servidor NFS en** **master**:
  * [ ] Instalar `nfs-kernel-server`.
  * [ ] Exportar directorio `/home/hpcuser` en `/etc/exports` para la red `192.168.56.0/24`.
  * [ ] Aplicar exportaciones (`exportfs -ra`) y reiniciar `nfs-kernel-server`.
* [ ] **Configurar Clientes NFS en** **worker1** **y** **worker2**:
  * [ ] Instalar `nfs-common`.
  * [ ] Montar `master:/home/hpcuser` en `/home/hpcuser` local.
  * [ ] Añadir la entrada correspondiente a `/etc/fstab` para montaje automático tras reinicio.

---

### Fase 4: Autenticación Segura con Munge

* [ ] **Instalar Munge**:
  * [ ] Instalar paquetes `munge` y `libmunge-dev` en `master`, `worker1` y `worker2`.
* [ ] **Generar y Distribuir la Clave de Autenticación**:
  * [ ] En `master`: Generar clave en `/etc/munge/munge.key`.
  * [ ] Ajustar permisos en `master`: `chown munge:munge /etc/munge/munge.key` y `chmod 400 /etc/munge/munge.key`.
  * [ ] Copiar `/etc/munge/munge.key` a los nodos `worker1` y `worker2` mediante `scp` manteniendo permisos idénticos.
* [ ] **Verificar y Arrancar Munge**:
  * [ ] Arrancar servicio Munge en los 3 nodos (`systemctl enable --now munge`).
  * [ ] Comprobar funcionamiento: `munge -n | ssh worker1 unmunge`.

---

### Fase 5: Instalación y Configuración del Gestor de Colas Slurm

* [ ] **Instalar Paquetes de Slurm**:
  * [ ] En `master`: Instalar `slurmctld` y `slurm-client`.
  * [ ] En `worker1` y `worker2`: Instalar `slurmd` y `slurm-client`.
* [ ] **Configurar** **/etc/slurm/slurm.conf**:
  * [ ] Establecer `ControlMachine=master` y `ControlAddr=192.168.56.10`.
  * [ ] Configurar parámetros de autenticación `AuthType=auth/munge`.
  * [ ] Declarar nodos de cómputo: `NodeName=worker[1-2] CPUs=1 RealMemory=900 State=UNKNOWN`.
  * [ ] Declarar partición de trabajo: `PartitionName=hpc_part Nodes=worker[1-2] Default=YES MaxTime=INFINITE State=UP`.
  * [ ] Replicar `/etc/slurm/slurm.conf` en los 3 nodos.
* [ ] **Iniciar Servicios de Slurm**:
  * [ ] En `master`: `systemctl enable --now slurmctld`.
  * [ ] En `worker1` y `worker2`: `systemctl enable --now slurmd`.
* [ ] **Verificar Estado del Clúster**:
  * [ ] Ejecutar `sinfo` desde `master` y confirmar estado `idle` en los nodos trabajadores.
  * [ ] Probar ejecución de comando paralelo básico: `srun -N 2 hostname`.

---

### Fase 6: Programación Paralela con OpenMPI y Benchmark de Rendimiento

* [ ] **Instalar OpenMPI**:
  * [ ] Instalar `openmpi-bin` y `libopenmpi-dev` en todos los nodos.
* [ ] **Desarrollar y Compilar Programa MPI**:
  * [ ] Escribir algoritmo de cómputo intensivo en C (ej. Cálculo paralelo de Pi mediante integración o producto de matrices).
  * [ ] Compilar programa en el directorio compartido NFS: `mpicc -O2 pi_mpi.c -o pi_mpi`.
* [ ] **Crear y Enviar Script Batch (** **job.sbatch** **)**:
  * [ ] Crear script con directivas `#SBATCH` (`-N 2`, `-n 4`, `--output=resultado.out`).
  * [ ] Enviar el trabajo a la cola de Slurm: `sbatch job.sbatch`.
  * [ ] Monitorizar cola con `squeue` y verificar fichero de salida.
* [ ] **Evaluación y Comparativa de Rendimiento**:
  * [ ] Medir tiempo de ejecución secuencial en 1 núcleo (`time ./pi_secuencial`).
  * [ ] Medir tiempo de ejecución distribuida en 2 y 4 núcleos (`time srun -n 4 ./pi_mpi`).
  * [ ] Calcular la aceleración (*Speedup = T1 / Tp*) y eficiencia (*Speedup / p*) para la memoria final del trabajo.