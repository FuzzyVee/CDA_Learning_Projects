<!-- ================================================================== -->
<!-- MEMORIA DEL TRABAJO GRUPO - CLÚSTER HPC (CDI / ET1)                -->
<!-- Vee + Sergio Creo  ·  2026-10-29 -> 2026-11-24                       -->
<!-- ================================================================== -->

<div class="no-overflow">
<div style="max-width: 940px; margin: 0 auto; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; font-size: 16px; line-height: 1.6; color: #4f4f4f; background-color: #ffffff; box-sizing: border-box;">

<!-- PORTADA -->
<header style="background: #202729; color: #ffffff; padding: 40px 24px 28px; border-radius: 4px 4px 0 0;">
  <div style="display: flex; justify-content: space-between; align-items: flex-start; border-bottom: 1px solid #5d6668; padding-bottom: 14px;">
    <h1 style="font-weight: 400; font-size: 2.2rem; line-height: 1.1; margin: 0; color: #ffffff;">
      <span style="color: #63d297; font-weight: 700;">M</span>emoria de <span style="color: #63d297; font-weight: 700;">C</span>entros de <span style="color: #63d297; font-weight: 700;">D</span>atos
    </h1>
    <span style="text-transform: uppercase; text-align: center; padding: 2px 8px; font-size: 0.75rem; background: #e0e0e0; color: #333; border-radius: 10px; font-weight: bold; white-space: nowrap;">
      2026-10-29 -> 2026-11-24
    </span>
  </div>
  <p style="font-size: 1.3rem; color: #63d297; margin: 12px 0 6px; font-weight: 600;">Trabajos grupales</p>

  <p style="margin: 0; color: #e7ecea; font-size: 0.95rem;">Vee + Apellidos <span style="color: #9fb0aa;">·</span> Sergio Creo</p>
</header>

</div>
</div>

<div style="border-left: 3px solid #63d297; padding-left: 14px; margin: 15px 0;">

Esto es más un diario que una memoria formal. Lo que intentamos montar fue un clúster HPC pequeño - `master_HPC`, `worker1_HPC`, `worker2_HPC` - con Debian 12.15.0, Slurm (partición `hpc_part`), NFS exportando `/home/hpcuser` desde master, MUNGE, SSH con claves Ed25519, OpenMPI y el benchmark `pi_seq` vs `pi_mpi`.

No teníamos claro desde el principio cómo iba a salir. Muchas cosas las fuimos descubriendo a base de probar, romper, leer un poco y volver a probar. Los horarios también fueron los reales: casi siempre nos poníamos después de clase o por la tarde, sobre las 6, y había noches que se alargaban hasta la 1 o las 2 porque ya que estabas metido querías dejar algo cerrado.

Para no ir a ciegas del todo también miramos material que fuimos guardando en `References.md`: el repo de maltsev-andrey sobre Slurm+MPI, el ejemplo de sbatch de HPC ITER, intro2HPC de marcohernandezusal y slurm-mini-cluster de KrxGu. No es que siguiéramos uno al pie de la letra, pero nos sirvieron para comparar ideas cuando nos atascábamos.

## Día 2026-10-20 - Investigando el script de referencia y eligiendo el sistema base

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[20:10]</span>
  <span style="color: #333; font-weight: 600;">Investigacion.</span>
</div>

Lo primero de todo fue Investigar sobre el proyecto en si Y como llevarlo acabo, Una rapida busqueda devuelve un script de referencia que crea ya las VMs del clúster, No lo vamos a Usar pero junto a varios hara de referencia.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[21:00]</span>
  <span style="color: #333; font-weight: 600;">Investigacion Recursos</span>
</div>

nodos master_HPC/worker1_HPC/worker2_HPC con IPs fijas y puertos SSH 2220–2222. Viendo cuanto toma cada para que (Master es mas pesada)

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[02:20]</span>
  <span style="color: #333; font-weight: 600;">ISo decidida</span>
</div>

Intente de todo Y busque en muchas docuementaciones porque realmente queria que Alpine funcionase, O hacerla con BuildRoot pero estoy muy ocupado y la unica que conozco usar como unatended es Debian, asi que me decidi por Debian 12.15.0.

## Día 2026-10-27 - Buscando la URL del ISO y acercándonos al script

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[19:05]</span>
  <span style="color: #333; font-weight: 600;">Buscando la URL del ISO</span>
</div>
  buscando la URL de la ISO: probamos rutas de cdimage que antes seguro funcionaban y ya no existían (404). Si pregunntas porque tardde tanto ahora te cuento.
<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[20:30]</span>
  <span style="color: #333; font-weight: 600;">Found ISO</span>
</div>

  `amd64/iso-cd/debian-12.15.0-amd64-netinst.iso` y verificamos el SHA512 contra el oficial. Resulta que soy un idiota y al usar teclado ingles/español me equivoque y puse `debian/12.15.0/amd64/netinst.iso` en vez de `debian-12.15.0-amd64-netinst.iso` y el SHA512 no coincidía... Ya la verdad, Pero como devolvia algo pense que era otra cosa

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[21:50]</span>
  <span style="color: #333; font-weight: 600;">Workflow, Para organizar en Grupos</span>
</div>

  Para organizar el trabajo en grupos, Personalmente tengo muy definido como hacerlo, aunque luego funciona como le da la gana.
> [!WARNING]  AI USAGE WARNING DISCLAIMER
> Model : I Don't know I have this automatized, and Prompt being:
>```Given Current Information about this project, write a Tasks.md acording to this Template.md that containes given checkmarks to follow as to do list, and a timeline of the project as to being complete once all marks are checked.```

## Día 2026-10-31 - Creando StartUpHPC.psl - params, helpers y los steps de despliegue

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[18:11]</span>
  <span style="color: #333; font-weight: 600;">Creando script</span>
</div>

params, helpers (Borrows from More than one) y los steps de despliegue: prerrequisitos, ISO, preseed, VM creation, inicio, configuración secuencial, MUNGE, SSH keys, NFS, Slurm, benchmark y todo eso.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[19:40]</span>
  <span style="color: #333; font-weight: 600;">Problemas... Extraños?</span>
</div>

Un Problema recurrente va en que el quoting frágil al enviar scripts por SSH - envías código a la consola de las VMs y el quoting pasa a reírte. EN OverTheWire recuerdo que una solución recurente era usar base64 y `base64 -d` para enviar scripts completos y que no se rompa el quoting.

## Día 2026-11-01 - Desarrollo del Script

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[17:24]</span>
  <span style="color: #333; font-weight: 600;">Errores en cantidad y sintaxis.</span>
</div>

Al intentar ejecutar el script, se encontraron varios errores entre los parámetros y la sintaxis, enntendiblemente al intetar desarrollar un script de esta magnitud en un solo día, es normal que se presenten errores.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[20:40]</span>
  <span style="color: #333; font-weight: 600;">Corrección de Errores</span>
</div>

Muy pocos dimos corregido, entre ellos que las maquinas ni empezaban a crearse si no corrias el script dos veces, y que el directorio de las VMs no es el que ponias en el script, sino que es el que tiene VirtualBox por defecto, y que si no lo tenias en cuenta, el script no funcionaba.

## Día 2026-11-11 -  Creando el Script en si (No hay clase Ni examen cerca.)

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[8:05]</span>
  <span style="color: #333; font-weight: 600;">Problema de las rutas</span>
</div>

Para el problema de los scripts de la raíz se anade: `BaseDirectory` con default de `C:\HPC_Lab_VMs`; el script de `ET1/StartUpHPC.psl` usaba `$HOME/HPC_Lab_VMs` y aunque eso se cogio directamente de scripts de clase, por alguna razon $HOME no funcionaba bien.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[8:21]</span>
  <span style="color: #333; font-weight: 600;">Diferencias de red </span>
</div>

`StartUp.psl` usaba IPs 192.168.77.10/11/12; `StartUpHPC.sh` usa 192.168.56.10/11/12 (convención del proyecto ET1). Home compartido: `/srv/hpc` vs `/home/hpcuser`.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[8:40]</span>
  <span style="color: #333; font-weight: 600;">Llaves Ssh</span>
</div>

Revisando claves SSH, rutas, puertos, y que se pueda acceder a travas de ssh a lasVMs.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[8:49]</span>
  <span style="color: #333; font-weight: 600;">Prueba 1</span>
</div>

USando el StartUpHPC.ps1 con los datos reales para el primer intento real... Tiene muchos problemas aun.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[9:10]</span>
  <span style="color: #333; font-weight: 600;">Unattended Attempt</span>
</div>
Intentando usar el `VBoxManage unattended install` en ET1/StartUpHPC.ps1. claramente no funciona pero los errores es lo que interesa. Especificamente Fallamos porque el hostname debe ser un FQDN (Fully Qualified Domain Name o nombre de dominio completo)

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[Cant Remember]</span>
  <span style="color: #333; font-weight: 600;">Errorr de unattended install</span>
</div>

Error al ejecutar `VBoxManage unattended install`:
> `VBoxManage.exe: error: Incomplete hostname 'master' - must include both a name and a domain`

VirtualBox valida el hostname en `Unattended::setHostname` (`src/VBox/Main/src-server/UnattendedImpl.cpp`); con una sola etiqueta devuelve E_INVALIDARG.

### Solution Searching [XX:XX] Just throut the day.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[1X:XX]</span>
  <span style="color: #333; font-weight: 600;">Test 1</span>
</div>

Intentamos pasar a VirtualBox un hostname completo a mano con comandos de prueba rápida en la shell de VBox para ver qué espera.

Probando opciones y lo que StackOverflow nos decía; nada parece funcionar bien.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[1X:XX]</span>
  <span style="color: #333; font-weight: 600;">Test 2</span>
</div>

Estuvimos un rato, pero el error no se iba; vamos a volver a leer el mensaje exacto de VBoxManage de nuevo y buscar que en la documentacion de VirtualBox Y reinstalando las VMs.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[1X:XX]</span>
  <span style="color: #333; font-weight: 600;">Test 1.1</span>
</div>

ejecutando muchos comandos de `VBoxManage unattended install --hostname=...` varias veces en consola para ver al instante qué aceptar, pero no parece aparcer ni arrelgarse.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[1X:XX]</span>
  <span style="color: #333; font-weight: 600;">Test 1.2</span>
</div>

Aun intenando recrearlo o arreglarlo pero es imposible repodicirlo.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[1X:XX]</span>
  <span style="color: #333; font-weight: 600;">Test 1.3</span>
</div>

`VBoxManage unattended install --hostname=master` -> E_INVALIDARG (put_Hostname) Entre otras cosas alomejor es porque el preseed de Debian declara `d-i netcfg/get_domain string hpc.test`, así que cuadran pero aparece el error de hostname incompleto. Probamos con `--hostname=master.hpc.test` y `--hostname=master.hpc.test --domain=hpc.test` y nada.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[18:40]</span>
  <span style="color: #333; font-weight: 600;">Took a break</span>
</div>

Estuvimos revisando despues de un descanso y aunque no sea la solucion tal cual, `https://www.reddit.com/r/virtualbox/comments/h7eja0/complete_newb_question_unattended_guest_install/` ayudo mucho

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[20:10]</span>
  <span style="color: #333; font-weight: 600;">Solucion</span>
</div>

Conclusión: el hostname debe ser FQDN - `master.hpc.test` style. Creamos `$Domain = 'hpc.test'` en los scripts. !Importante que de la forma que estava haciendo el Unattended install me estava fallando a la mitazd Y no la estaba recreando asi que al no borrar basura no iba, probablemente anteriores intentos funcionasesn


<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[21:13]</span>
  <span style="color: #333; font-weight: 600;">Fix</span>
</div>

Pasamos a `master.hpc.test`, `worker1.hpc.test`, `worker2.hpc.test`; el preseed de Debian declara `d-i netcfg/get_domain string hpc.test`, así que cuadran.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[22:44]</span>
  <span style="color: #333; font-weight: 600;">Syntaxis</span>
</div>

Verificación con Parser.ParseFile -> SYNTAX OK en los scripts por si acaso.

## Día 2026-11-17 - Preparando para El PC ajenoo


<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[18:15]</span>
  <span style="color: #333; font-weight: 600;">Ignorando SHA checksums</span>
</div>

Si no hay hash SHA512 disponible/expected, el script no fallaba; saltaba la verificación con un aviso... decidimos que Its not a bug its a feature y añadimos un workaround: `ISO checksum verification SKIPPED` cuando el SHA está vacío/no está disponible. Porque tengiamos miedo de que all no iba y descargar archivos alli cuesta.


<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[21:40]</span>
  <span style="color: #333; font-weight: 600;">Reutilización</span>
</div>

Como actualmente el sript solo crea las VMs decidimos añadir una opcion a si ya existen borrarlas y volver a crearlas.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[22:55]</span>
  <span style="color: #333; font-weight: 600;">Time clarity</span>
</div>

Añadimos al `Log` y al `StartUpLog.txt` líneas timestamped para dejar rastro de lo que hacía el script y de las decisiones.

## Día 2026-11-21 - Memoria Update

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[23:41]</span>
  <span style="color: #333; font-weight: 600;">Estilos</span>
</div>

Me gusta mucho css Asi que actualize algunas cosas, teoria de colores etc ya que despues de entregal el trabajo de IU me dio por hacerlo.

## Día 2026-11-24 - Fallo de despliegue y problemas de SSH

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[11:11]</span>
  <span style="color: #333; font-weight: 600;">Connect node</span>
</div>

El script quedó en `ConnectNode` (línea 188) y dio `DEPLOYMENT STOPPED: Timeout waiting for master` - el `throw` de la línea 220 después de 75 min sin que el check `getent passwd hpcuser && test ! -d /target` (línea 198) pasara; las VMs se quedan “retained for diagnosis” y se guardó un screenshot con VBOX GUI mostrando que `master.hpc.test` estaba en la pantalla de login de Debian 12.15.0, así que el problema no era que la VM no arrancara, sino que el script no podía conectarse por SSH.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[14:21]</span>
  <span style="color: #333; font-weight: 600;">Problema de conexión SSH</span>
</div>

Conexión por SSH falló: `Host key for [127.0.0.1]:2220` has changed and you have requested strict checking” y “Password authentication is disabled to avoid man-in-the-middle attacks”. El problema: el known_hosts tiene la entrada `[127.0.0.1]:2220` (puerto en el nombre), así que `ssh-keygen -R 127.0.0.1` decía “not found.”

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[19:19]</span>
  <span style="color: #333; font-weight: 600;">No </span>
</div>

borrar las líneas que matcheen `[127.0.0.1]:2220` de `~/.ssh/known_hosts`, luego `ssh -p 2220 hpcuser@127.0.0.1` -> pregunta “yes” al host key y pide password.


<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[19:45]</span>
  <span style="color: #333; font-weight: 600;">Contraseñas</span>
</div>

La contraseña de `lab-credential.xml` funciona con `sshpass -p $Passwd` Verificación del estado del VM: `sshpass -p ... ssh -p 2220 hpcuser@127.0.0.1 'getent passwd hpcuser; ls -d /target ...; systemctl is-active ssh'` -> hpcuser existe (`x:1000:1000:HPC User,,,:/home/hpcuser:/bin/bash`), sin salida de `/target`, ssh `active`.

Me rendi De intentar hacerlo seguro y tal asi que añado las contraseñas de nuevo y a todo sera el nº2

## Día 2026-12-04/2026-12-05 - Soluciones por ensayo y error

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[11:00] - [04:00]</span>
  <span style="color: #333; font-weight: 600;">Too many changes to list</span>
</div>

Cambios que hicimos para “acabar el script y que salga una señal de exito si ya todo está hecho”: `ET1/StartUpHPC.ps1`: en `ConnectNode` (línea ~200) al pasar el check HPC_INSTALLED hacemos `Log "$($Node.Name) is already installed (HPC_INSTALLED); skipping install steps."`. Al final del `try` (líneas 714–717) escribimos el marker `C:\Users\ncado\OneDrive\Escritorio\(Escritorio) Otros\School\3_1 School\CDI\Trabajo1\VMs\DEPLOYMENT_SUCCESS.txt` con timestamp y el mensaje “DEPLOYMENT SUCCESS - all checks passed”. Verificado con `Parser.ParseFile` -> SYNTAX OK.

## Día 2026-12-05 - Soluciones Finales

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[13:10]</span>
  <span style="color: #333; font-weight: 600;">Retomamos con las VMs ya instaladas</span>
</div>

Relanzamos `ET1/StartUpHPC.ps1` sobre el clúster que ya existía ([S]tart existing, sin borrar nada) para ver el siguiente fallo en vez de recrear todo. Llegó hasta `Configuring hosts, MUNGE and SSH keys` y paró con `mkdir: cannot create directory '/home/hpcuser': Permission denied` en worker1.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[XX:XX]</span>
  <span style="color: #333; font-weight: 600;">El culpable: NFS + root_squash</span>
</div>

En una re-ejecución, `/home/hpcuser` ya está montado por NFS en los workers (fstab de la vez anterior) y el export va con `root_squash`: root no puede crear ni cambiar dueño ahí, pero `hpcuser` sí. Ahora el paso de llaves hace primero `umount -l /home/hpcuser` (el paso de NFS lo vuelve a montar después), asegura que existe el home local y solo entonces genera/copia las llaves.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[XX:XX]</span>
  <span style="color: #333; font-weight: 600;">Probando desde cero (y más errores escondidos)</span>
</div>

Para no fiarnos de VMs ya instaladas, hicimos pruebas con un clúster nuevo (`-ClusterId FRESH...`) y consola serie a fichero. Descubrimos dos cosas gordas:

1. El "unattended install" no era unattended: VirtualBox genera el arranque sin `preseed/file=` ni `auto=true`, así que Debian se quedaba en `[!!] Select a language` y sshd nunca arrancaba (de ahí el bucle de `ConnectNode` con "forcibly closed" durante 75 minutos). Se arregla añadiendo `--extra-install-kernel-parameters="preseed/file=/cdrom/preseed.cfg auto=true priority=critical"`.
2. El preseed quedaba corrupto: el script borraba solo la primera línea del `preseed/late_command` multilínea de VirtualBox, dejando continuaciones huérfanas (` \` + `&& ... vboxpostinstall.sh`). Ahora no se toca `late_command` (de ahí sale el post-install de VirtualBox) y `hpcuser` entra al grupo `sudo` con `passwd/user-default-groups`.

<div style="margin-bottom: 4px;">
  <span style="color: #63d297; font-weight: bold; font-family: monospace; font-size: 0.9rem;">[21:14]</span>
  <span style="color: #333; font-weight: 600;">DEPLOYMENT SUCCESS</span>
</div>

Última piedra: al guardar `lab-private-key.pem` daba "Access denied" porque una ejecución anterior le había puesto `icacls ... /grant USER:R` (solo lectura). Ahora se resetea el ACL antes de reescribirla y se vuelve a endurecer después. Con eso, la ejecución completa terminó y escribió el marker `DEPLOYMENT_SUCCESS.txt` en la carpeta `VMs`. Resultado del benchmark de esa pasada: speedup 2.195, eficiencia 54.86% (4 procesos). También corregimos el banner final para que diga la verdad: la contraseña sigue activada (`key-based + password login (both enabled)`) salvo que se active `$DisablePasswordSsh`.

# Bibliografía:



- https://github.com/maltsev-andrey/hpc-cluster-slurm-mpi
- https://doc.hpc.iter.es/latest/en/slurm/example_script.html
- https://github.com/marcohernandezusal/intro2HPC
- https://github.com/KrxGu/slurm-mini-cluster
- https://www.reddit.com/r/virtualbox/comments/h7eja0/complete_newb_question_unattended_guest_install/ 

</div>
