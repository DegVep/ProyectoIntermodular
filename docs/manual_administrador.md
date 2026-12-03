# Manual del administrador – Dominia

**Proyecto Intermodular** © 2026 Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas – [CC BY-NC-SA 4.0](../LICENSE.md)

Este manual explica cómo se administra el servidor de hosting de Dominia: dónde está cada cosa, qué hace cada script y cómo se usa. Todos los scripts están en Bash y se ejecutan en la máquina **hosting** (Debian 13).

## 1. Estructura de carpetas

```
/opt/dominia/
├── scripts/      los scripts de administración
├── plantillas/   index.html que recibe cada cliente nuevo
├── web/          web pública (se copia a /var/www/dominia/web)
├── cgi-bin/      cuenta.py, cuentas de clientes (se copia a /var/www/dominia/cgi-bin)
├── datos/        clientes.txt (registro de clientes) y cuentas/ (cuentas de la web, solo www-data)
├── logs/         dominia.log (acciones) y monitor.log (comprobaciones)
└── backups/      copias de seguridad (solo root: permisos 700)

/var/www/<dominio>/   la web de cada cliente (también es su carpeta personal)
/var/www/dominia/     páginas comunes: errores/ (403, 404, 500), suspendido/, web/ (web pública de Dominia) y cgi-bin/

/etc/apache2/sites-available/<dominio>.conf   virtual host de cada cliente
/etc/apache2/conf-available/dominia.conf      configuración común de Apache
```

## 2. El registro de clientes

`/opt/dominia/datos/clientes.txt` tiene una línea por cliente, con los campos separados por `:` como en `/etc/passwd`:

```
dominio:usuario:plan:fecha_alta:estado
floristeria-rosa.tfc:floristeria-rosa:pro:02-12-2026:activo
```

| Campo | Valores |
|---|---|
| dominio | nombre terminado en `.tfc`, solo minúsculas, números y guiones |
| usuario | el dominio sin `.tfc` |
| plan | `basico` (100 MB), `pro` (500 MB), `empresa` (2048 MB) |
| fecha_alta | `dd-mm-aaaa` |
| estado | `activo` o `suspendido` |

Consultas útiles con tuberías:

```bash
cut -d: -f3 /opt/dominia/datos/clientes.txt | sort | uniq -c   # clientes por plan
wc -l < /opt/dominia/datos/clientes.txt                         # número de clientes
grep ":suspendido$" /opt/dominia/datos/clientes.txt             # clientes suspendidos
```

## 3. Usuarios, grupos y permisos

- Cada cliente es un **usuario de Linux** del grupo **`clientes`**, y su carpeta personal es su carpeta web.
- La carpeta web es de `usuario:www-data` con permisos **`2750`** (`drwxr-s---`):

| Quién | Permisos | Por qué |
|---|---|---|
| El cliente (propietario) | `rwx` (7) | sube y modifica su web |
| Apache (grupo `www-data`) | `r-x` (5) | lee la web para servirla |
| Los demás, incluidos otros clientes | `---` (0) | cada cliente está aislado |
| Bit **SGID** (el 2 delante) | `s` en el grupo | todo lo que suba el cliente hereda el grupo `www-data`, así Apache puede leerlo |

- Un cliente **suspendido** tiene `2700`: Apache ya no puede leer su web y su contraseña está bloqueada (`usermod -L`).

Comprobación del aislamiento:

```bash
sudo -u floristeria-rosa ls /var/www/talleres-garcia.tfc   # Permiso denegado
sudo -u www-data cat /var/www/floristeria-rosa.tfc/index.html   # funciona
```

## 4. Scripts

Todos se ejecutan como root desde `/opt/dominia/scripts` y apuntan lo que hacen en `logs/dominia.log`.

### alta_cliente.sh – dar de alta un cliente

```bash
sudo ./alta_cliente.sh panaderia-lola.tfc basico
```

1. Comprueba: root, número de argumentos, formato del dominio (`grep`), plan (`case`), que el cliente no exista.
2. Crea el usuario (`useradd -g clientes -d /var/www/<dominio>`).
3. Crea la carpeta, copia la plantilla cambiando `DOMINIO` por el dominio (`sed`), y aplica `chown` y `chmod 2750`.
4. Crea su virtual host de Apache desde `plantillas/vhost.conf` (`sed`), lo activa (`a2ensite`), comprueba la configuración (`apache2ctl configtest`) y recarga Apache.
5. Añade la línea a `clientes.txt` (`>>`) y pide la contraseña del cliente (`passwd`).

### baja_cliente.sh – dar de baja un cliente

```bash
sudo ./baja_cliente.sh panaderia-lola.tfc
```

Pide confirmación (`read`, s/n). Cierra los procesos del cliente (`pkill -u`), borra el usuario (`userdel`) y su carpeta (`rm -r`), desactiva y borra su virtual host (`a2dissite`), y quita su línea del registro (`grep -v`). **No se puede deshacer**, salvo restaurando una copia.

### suspender_cliente.sh – suspender o reactivar

```bash
sudo ./suspender_cliente.sh panaderia-lola.tfc suspender
sudo ./suspender_cliente.sh panaderia-lola.tfc reactivar
```

| | Suspender | Reactivar |
|---|---|---|
| Contraseña | `usermod -L` (bloqueada) | `usermod -U` |
| Sesiones abiertas | `pkill -u` | – |
| Carpeta web | `chmod 2700` | `chmod 2750` |
| Virtual host | `vhost_suspendido.conf`: cualquier dirección muestra «Servicio suspendido» | `vhost.conf`: vuelve su web |
| Registro | `suspendido` | `activo` |

### instalar_apache.sh – preparar Apache

```bash
sudo apt install apache2
sudo ./instalar_apache.sh
```

Se ejecuta una vez después de instalar Apache (y se puede repetir sin problema):

1. Copia las páginas comunes a `/var/www/dominia`: errores 403, 404 y 500, la página de servicio suspendido y la web pública de Dominia (carpeta `web/` del proyecto, copiada antes a `/opt/dominia/web`). La web pública tiene el virtual host `000-dominia.conf` (`dominia.tfc` y `www.dominia.tfc`); como es el primero, también se muestra al entrar por la IP o con un dominio que no existe, en lugar de la página de Debian (`000-default` se desactiva).
2. Instala y activa la configuración común (`a2enconf dominia`):
   - `ErrorDocument`: páginas de error propias para todas las webs;
   - `Options -Indexes`: si falta `index.html` se ve un 403, no la lista de archivos;
   - no se sirven archivos ocultos (`.bash_history`, `.profile`…), porque la carpeta web también es la carpeta personal del cliente.
3. Prepara las cuentas de clientes (apartado 9): copia `cgi-bin/cuenta.py`, activa el módulo CGI (`a2enmod cgid`), quita la carpeta `/cgi-bin/` que Debian pone en todas las webs (`a2disconf serve-cgi-bin`) y crea `datos/cuentas` para `www-data` con permisos `700`.
4. Crea el virtual host de cada cliente de `clientes.txt` (normal o suspendido según su estado).
5. Comprueba la configuración y **reinicia** Apache (`restart`, no `reload`: el proceso auxiliar de CGI solo arranca al reiniciar).

**Cómo funcionan los virtual hosts:** todas las webs están en la misma IP y el mismo puerto (80). El navegador manda en la petición HTTP el nombre que ha escrito (cabecera `Host`) y Apache busca el virtual host con ese `ServerName` o `ServerAlias` para saber qué carpeta servir. Se puede probar sin DNS indicando el nombre a mano:

```bash
curl -H "Host: floristeria-rosa.tfc" http://127.0.0.1/
curl -I -H "Host: floristeria-rosa.tfc" http://127.0.0.1/noexiste.html   # HTTP/1.1 404 Not Found
```

### info_sistema.sh – información del servidor

```bash
sudo ./info_sistema.sh
```

Menú (`while` + `case`) con: particiones (`df -h`), memoria (`free -h`), procesos que más CPU usan (`ps`), tiempo encendido (`uptime`), versión (`uname -a`), usuarios conectados (`who`), resumen de clientes y espacio por cliente (`du -sh`, necesita sudo).

### backup.sh – copias de seguridad

```bash
sudo ./backup.sh completa      # todo
sudo ./backup.sh incremental   # solo lo modificado en las últimas 24 h
```

- Copia `/var/www` y las carpetas `datos`, `plantillas` y `scripts` de Dominia.
- Nombre con fecha: `completa_20261202_0300.tar.gz` (`date +%Y%m%d_%H%M`).
- La incremental busca los archivos con `find -mtime 0` y los empaqueta con `tar -T`.
- Se ejecuta con `nice -n 19` (prioridad mínima) para no ralentizar las webs.
- Las copias quedan con permisos `600` dentro de una carpeta `700`: solo root puede leerlas.
- **Rotación:** borra las copias de más de 7 días (`find -mtime +7 -exec rm {} \;`).

### restaurar.sh – recuperar una copia

```bash
sudo ./restaurar.sh                                                     # lista las copias
sudo ./restaurar.sh completa_20261202_0300.tar.gz                       # restaura todo
sudo ./restaurar.sh completa_20261202_0300.tar.gz floristeria-rosa.tfc  # solo una web
```

Pide confirmación antes de sobrescribir. Restaura con dueños y permisos originales.

**Recuperación tras un desastre:** restaurar la última copia completa y después, en orden de fecha, todas las incrementales posteriores.

**Cliente dado de baja por error:** primero `alta_cliente.sh` con el mismo dominio y plan, después `restaurar.sh <copia> <dominio>`.

### monitor.sh – vigilar las webs

```bash
sudo ./monitor.sh                 # una comprobación
sudo ./monitor.sh bucle 30 &      # cada 30 segundos, en segundo plano
tail -f /opt/dominia/logs/monitor.log   # ver el log en directo (Ctrl+C para salir)
```

Para cada cliente comprueba que existe la carpeta, que `index.html` no está vacío (`test -s`), el propietario y los permisos (`stat`), según esté activo o suspendido. También avisa si el disco pasa del 80 % (`df`) y si Apache está parado (`systemctl is-active`).

### espacio.sh – espacio usado por plan

```bash
sudo ./espacio.sh
```

Calcula con `du -sm` lo que ocupa cada cliente y el porcentaje sobre su plan (`$(( ))`). Marca **AVISO** a partir del 80 % y **EXCEDIDO** a partir del 100 %, y lo apunta en `dominia.log`.

## 5. Procesos: control del monitor

El modo `bucle` del monitor sirve para practicar el control de procesos. Lo más cómodo es abrir una sesión de root con `sudo -i`, porque si se lanza con `sudo ... &` el proceso `sudo` también se queda parado al pausar el monitor.

```bash
sudo -i
cd /opt/dominia/scripts
./monitor.sh bucle 10 &          # en segundo plano; muestra el PID
jobs -l                          # trabajos de esta terminal
ps -o pid,ppid,stat,ni,cmd -C monitor.sh
kill -19 <PID>                   # SIGSTOP: pausar (STAT = T)
kill -18 <PID>                   # SIGCONT: continuar (STAT = S)
renice -n 10 -p <PID>            # bajar su prioridad (NI = 10)
fg                               # traerlo al primer plano; Ctrl+Z lo para; bg lo devuelve al fondo
kill -15 <PID>                   # SIGTERM: terminar
```

## 6. Tareas programadas (tareas.sh)

No se usa `cron` porque no está en el temario. En su lugar, `tareas.sh` es un bucle (`while` + `sleep`) que mira la hora una vez por minuto (`date`) y lanza lo que toque (`case`):

| Cuándo | Qué |
|---|---|
| Domingos a las 3:00 | `backup.sh completa` |
| Lunes a sábado a las 3:00 | `backup.sh incremental` |
| Cada 5 minutos | `monitor.sh` |
| Todos los días a las 8:00 | `espacio.sh` |

Se deja funcionando en segundo plano desde una sesión de root. `nohup` hace que siga funcionando aunque se cierre la sesión SSH:

```bash
sudo -i
nohup /opt/dominia/scripts/tareas.sh > /dev/null 2>&1 &
ps -C tareas.sh            # comprobar que está en marcha (y ver su PID)
kill <PID>                 # pararlo
```

Para probarlo sin esperar a la hora real, el modo `prueba` hace una sola revisión con la hora y el día que se le digan (día: 1 = lunes … 7 = domingo):

```bash
sudo ./tareas.sh prueba 03:00 7    # como si fuera domingo a las 3:00 → copia completa
sudo ./tareas.sh prueba 10:05 3    # miércoles a las 10:05 → monitor
```

Limitación: al apagar el servidor el bucle se para y hay que volver a lanzarlo. Cada vez que arranca lo apunta en `dominia.log` (`TAREAS en marcha`).

## 7. Logs

| Archivo | Qué guarda |
|---|---|
| `logs/dominia.log` | altas, bajas, suspensiones, copias, restauraciones y avisos de espacio |
| `logs/monitor.log` | cada comprobación del monitor (OK / ERROR / RESUMEN) |

```bash
tail -20 /opt/dominia/logs/dominia.log
grep ERROR /opt/dominia/logs/monitor.log
```

## 8. Instalar los scripts en un servidor nuevo

Desde el PC (PowerShell, en la carpeta del proyecto):

```powershell
scp -P 2222 -r scripts plantillas web cgi-bin diego@127.0.0.1:~
```

En el servidor:

```bash
sudo mkdir -p /opt/dominia/{scripts,plantillas,datos,logs,backups}
sudo cp -r ~/scripts ~/plantillas ~/web ~/cgi-bin /opt/dominia/
sudo chmod +x /opt/dominia/scripts/*.sh
sudo apt install apache2
sudo /opt/dominia/scripts/instalar_apache.sh
```

Y lanzar las tareas programadas como se explica en el apartado 6.

## 9. Cuentas de clientes (cuenta.py)

Los clientes tienen una cuenta en la web con su correo y su contraseña. La gestiona `cuenta.py`, un programa en **Python** que Apache ejecuta como **CGI**: en cada petición le pasa los datos del formulario y envía al navegador la página que el programa escribe. Solo usa la biblioteca estándar de Python y solo funciona en la web de Dominia (`ScriptAlias /cgi-bin/` en `000-dominia.conf`); las webs de los clientes no pueden ejecutar programas.

| Dirección | Qué hace |
|---|---|
| `contratar.html` → `cuenta.py?accion=registro` | valida el formulario, crea la cuenta y abre la sesión |
| `cuenta.py?accion=entrar` | formulario de acceso; comprueba correo y contraseña |
| `cuenta.py?accion=panel` | **Mi cuenta**: dominio, plan y estado de la web (sin sesión lleva a «entrar») |
| `cuenta.py?accion=salir` | cierra la sesión |

**Contraseñas.** Nunca se guardan. Para cada cuenta se genera una **sal** aleatoria de 16 bytes y se guarda el **hash scrypt** de la contraseña con esa sal. Al entrar se vuelve a calcular el hash con la contraseña escrita y se compara. Por qué así:

- con un hash no se puede recuperar la contraseña, ni siquiera el administrador;
- la sal hace que dos clientes con la misma contraseña tengan hashes distintos, y que no sirvan tablas de hashes calculados de antemano;
- scrypt es lento a propósito: probar millones de contraseñas contra un hash robado costaría muchísimo (un SHA-256 simple se prueba en un instante).

**Ficheros** (en `/opt/dominia/datos/cuentas`, carpeta de `www-data` con permisos `700`, ficheros `600`; entran en las copias de `backup.sh`):

```
cuentas.txt   correo:sal:hash:nombre:dominio:plan:meses:fecha
sesiones.txt  token:correo:caducidad
```

**Sesiones.** Al entrar se crea un token aleatorio de 256 bits que se guarda en `sesiones.txt` y en una cookie del navegador (`HttpOnly`: JavaScript no puede leerla; `SameSite=Lax`: otras webs no pueden usarla para enviar formularios). Caduca a las 2 horas o al cerrar sesión.

**Del registro al alta.** Registrarse no crea la web: queda como solicitud y el panel muestra «En preparación». El administrador hace el alta como siempre:

```bash
sudo cut -d: -f1,4,5,6 /opt/dominia/datos/cuentas/cuentas.txt   # correo, nombre, dominio, plan
sudo ./alta_cliente.sh panaderia-lola.tfc pro
```

En cuanto el dominio aparece en `clientes.txt`, el panel del cliente pasa a «Publicada» (o «Suspendida» si se suspende).

**Pruebas.** `python3 /opt/dominia/cgi-bin/cuenta.py --prueba` comprueba el hash, las validaciones, el registro (sin contraseña en claro, correo o dominio repetidos) y las sesiones, con ficheros temporales.

**Limitación:** la web va por HTTP, así que la contraseña viaja sin cifrar entre el navegador y el servidor. Hay que añadir HTTPS (Servicios en Red); entonces la cookie llevará también la marca `Secure`.
