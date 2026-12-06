#!/bin/bash
# =============================================================================
# slurm_demo.sh - demostración REAL de Slurm en el clúster hpc_lab (v2)
# Cada sección imprime el comando exacto y su salida real.
# =============================================================================
set -u

section() { echo; echo "########################################################################"; echo "## $*"; echo "########################################################################"; }
run()     { echo; echo "\$ $*"; "$@"; } # corre
note()    { echo "  -> $*"; }
wait_job() { while squeue -h -j "$1" 2>/dev/null | /bin/grep -q .; do sleep 2; done; }

echo "# Slurm demo - $(date -u)"
echo "# host: $(hostname)  version: $(srun --version)"

# -----------------------------------------------------------------------------
section "1. Topología: nodos, partición y configuración"
run sinfo -o "%P %a %l %D %t %N"
run scontrol show partition hpc_part
run scontrol show node worker1
echo; echo "\$ scontrol show config | grep <claves>"
scontrol show config | /bin/grep -E "^(ClusterName|SlurmctldHost|SelectType|SelectTypeParameters|SchedulerType|ProctrackType|TaskPlugin|MpiDefault|AccountingStorageType|MaxNodeCount|SlurmctldPort|SlurmdPort)"
note "hpc_part tiene 2 nodos worker[1-2], 2 CPUs cada uno (4 slots). SelectType=cons_tres + CR_CPU_MEMORY. AccountingStorageType=none (por eso sacct no guarda historial)."

# -----------------------------------------------------------------------------
section "2. Selección de recursos: cómo reparte Slurm las tareas"
run srun -N2 -n2 --ntasks-per-node=1 hostname
run srun -N2 -n4 bash -c 'echo "host=$(hostname) PROCID=$SLURM_PROCID NODEID=$SLURM_NODEID LOCALID=$SLURM_LOCALID NTASKS=$SLURM_NTASKS NODELIST=$SLURM_NODELIST"'
note "Con -n4 se crean 4 tareas: 2 por nodo (2 CPUs cada nodo). SLURM_PROCID es el rango global y SLURM_NODEID el nodo."

# -----------------------------------------------------------------------------
section "3. Ciclo de vida de un job: PENDING -> RUNNING -> COMPLETED"
J1=$(sbatch --parsable -N2 -n4 --wrap 'sleep 20; echo "JOB1 master=$(hostname)"; srun -N2 -n2 hostname')
echo; echo "submitted J1=$J1 (-N2 -n4: ocupa los 4 slots)"
while [ "$(squeue -h -j "$J1" -o %T 2>/dev/null)" != "RUNNING" ]; do sleep 1; done
echo "J1 ya está RUNNING; ahora envío J2"
J2=$(sbatch --parsable --wrap 'echo "JOB2"; hostname')
echo "submitted J2=$J2 (mientras J1 corre, J2 no puede empezar)"
for i in 1 2 3 4 5 6 7 8; do
    R=$(squeue -h -j "$J2" -o %r 2>/dev/null)
    echo "  t=${i}s J2 ST=$(squeue -h -j "$J2" -o %T 2>/dev/null) Reason=$R"
    [ -n "$R" ] && [ "$R" != "None" ] && break
    sleep 1
done
run squeue
echo; echo "\$ scontrol show job $J2 | grep -E 'JobState|Reason'"
scontrol show job "$J2" | /bin/grep -E "JobState|Reason"
echo; echo "\$ scontrol show job $J1 | grep -E 'JobState|NodeList|NumNodes|NumCPUs|TRES'"
scontrol show job "$J1" | /bin/grep -E "JobState|NodeList|NumNodes|NumCPUs|TRES"
note "J2 queda PENDING con Reason=Resources: no hay slots libres. Slurm encola y asigna cuando se liberan."
scancel "$J2"; echo; echo "scancel $J2 (J2 cancelado)"
wait_job "$J1"
echo; echo "J1 terminado. Fichero de salida slurm-$J1.out:"; cat "slurm-$J1.out"

# -----------------------------------------------------------------------------
section "4. Estado de nodo: DRAIN y RESUME (reversible, requiere admin)"
run sudo -n scontrol update NodeName=worker1 State=DRAIN Reason="demo: drain temporal"
run sinfo -o "%P %D %t %N"
run sudo -n scontrol update NodeName=worker1 State=RESUME
sleep 3
run sinfo -o "%P %D %t %N"
note "DRAIN impide aceptar jobs nuevos; RESUME lo devuelve a idle. Se ha restaurado."

# -----------------------------------------------------------------------------
section "5. MPI entre nodos dentro de una reserva de Slurm"
cat > /home/hpcuser/mpi_hosts.sbatch <<'EOF'
#!/bin/bash
#SBATCH --job-name=mpi_hosts
#SBATCH --partition=hpc_part
#SBATCH --nodes=2
#SBATCH --ntasks=4
#SBATCH --output=/home/hpcuser/mpi_hosts-%j.out
echo "--- srun (pasos de Slurm) ---"
srun --mpi=none hostname
echo "--- mpirun (OpenMPI) ---"
mpirun --np 4 hostname
mpirun --np 4 bash -c 'echo "rank $OMPI_COMM_WORLD_RANK on $(hostname)"'
EOF
M=$(sbatch --parsable --wait mpi_hosts.sbatch)
echo; echo "sbatch --wait mpi_hosts.sbatch -> job $M"
cat "mpi_hosts-$M.out"
note "srun reparte pasos de Slurm; mpirun reparte rangos MPI (4 procesos, 2 nodos x 2)."

# -----------------------------------------------------------------------------
section "6. Job array: varias tareas con un solo sbatch"
AR=$(sbatch --parsable --array=1-2 --wrap 'sleep 2; echo "array task $SLURM_ARRAY_TASK_ID on $(hostname)"')
echo; echo "submitted array=$AR"
wait_job "${AR}_1"; wait_job "${AR}_2"
sleep 2
for f in slurm-${AR}_*.out; do echo "--- $f"; cat "$f"; done
note "SLURM_ARRAY_TASK_ID identifica cada tarea del array."

# -----------------------------------------------------------------------------
section "7. Cancelar un job en ejecución"
J3=$(sbatch --parsable --wrap 'sleep 60; echo "nunca deberías ver esto"')
echo "submitted J3=$J3"; sleep 2
run squeue -j "$J3"
run scancel "$J3"
sleep 1
echo; echo "\$ squeue -j $J3"; squeue -j "$J3" || true
note "scancel lo elimina: ya no aparece en la cola."

# -----------------------------------------------------------------------------
section "8. Estado final: cola vacía"
run squeue
run sinfo -N -o "%N %T"
echo; echo "# fin $(date -u)"
