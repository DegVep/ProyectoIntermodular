# Dominia – Lista de tareas

Para tachar una tarea, cambia `[ ]` por `[x]`.

Cada tarea lleva una etiqueta con el tema del temario que demuestra:

| Etiqueta | Asignatura | Temas |
|---|---|---|
| `SR-T1…T5` | Servicios en Red | T1 Inalámbricas · T2 TCP/IP y NAT · T3 DHCP · T4 DNS · T5 Acceso remoto |
| `SO` | Sistemas (Linux) | Comandos, permisos, procesos, redirecciones, tuberías, shell script |
| `AW-U1/U2` | Aplicaciones Web | U1 Internet, servidores web, dominios · U2 HTML, HTML5, XHTML, CSS |
| `PY` | Python | Variables, tipos, operadores, control (if/for/while/match), funciones, recursividad |
| `SI` | Seguridad Informática | Intro, seguridad física, protección de datos, RAID, SAI, accesos lógicos |

---

## Fase 0 – Organización
- [x] Decidir nombre definitivo del proyecto: **Dominia** (dominio interno `dominia.tfc`)
- [ ] Repartir roles (redes / sistemas y scripts / web / seguridad)
- [ ] Crear repositorio Git compartido
- [x] Elegir TLD inventado: `.tfc`
- [x] Licencia: CC BY-NC-SA 4.0 (`LICENSE.md`): «Proyecto Intermodular» de Diego Borgia, Thirza Pardo Figueroa y Salvador Cutillas
- [x] Cabecera de licencia en cada script (`# SPDX-License-Identifier: CC-BY-NC-SA-4.0`) y en el pie de la web
- [ ] Preguntar al profesor: ¿Apache o Nginx? ¿se puede usar algo fuera del temario (Flask)? (cron: decidido no usarlo)

## Fase 1 – Red (VM Router, Debian) 
- [ ] `SR-T2` Router Debian con 2 adaptadores: RedSMR (Red NAT de VirtualBox) + Red interna
- [ ] `SR-T2` IPs estáticas en `/etc/network/interfaces` y `systemctl restart networking`
- [ ] `SR-T2` Tabla de direccionamiento: dirección de red, broadcast, primer/último host, nº de hosts
- [ ] `SR-T2` Activar IP forwarding + NAT (masquerade) con iptables/nftables
- [ ] `SR-T2` `SR-T5` Reenvío de puertos en dos niveles: VirtualBox → router → servidor web (80/443/22)
- [ ] `SR-T3` Servidor DHCP: ámbito .100–.200, exclusión .1–.20, concesión 2 h
- [ ] `SR-T3` Reserva por MAC para el PC del administrador (Windows 10)
- [ ] `SR-T3` Captura Wireshark de DISCOVER/OFFER/REQUEST/ACK
- [ ] `SR-T3` Probar APIPA (169.254.x.x) con el DHCP apagado; `ipconfig /release` `/renew`, `dhclient -r`
- [ ] `SR-T4` BIND9: zona directa `dominia.tfc` con SOA, NS, A, CNAME (`www`) y MX
- [ ] `SR-T4` Zona inversa `50.168.192.in-addr.arpa` con registros PTR
- [ ] `SR-T4` Reenviadores (8.8.8.8) y caché
- [ ] `SR-T4` DNS secundario en otra VM con transferencia de zona (AXFR)
- [ ] `SR-T4` Pruebas con `nslookup`, `dig`, `host`, `ipconfig /flushdns`, `set debug` (TTL)

## Fase 2 – Servidor de hosting (VM Hosting, Debian)
- [x] `AW-U1` Instalar Apache2 y virtual hosts por cliente (`instalar_apache.sh`, plantilla `vhost.conf`)
- [x] `AW-U1` Páginas de error personalizadas (403, 404, 500) con `ErrorDocument`
- [x] `SO` Usuarios y grupos por cliente; `chmod 750` en `/var/www/<dominio>`
- [x] `SO` Cuotas de disco por usuario: `espacio.sh` (límite por plan con `du`, sin el paquete quota)
- [x] `SR-T5` SSH para administración con claves pública/privada
- [ ] `SR-T5` SFTP enjaulado (chroot) para que cada cliente suba su web
- [ ] `SR-T5` Captura Wireshark: contraseña visible con Telnet vs cifrada con SSH (justifica no usar FTP/Telnet)
- [ ] `SR-T5` `AW-U1` HTTPS: crear CA propia con openssl, certificado por dominio (clave pública/privada, certificado digital)
- [ ] `SR-T5` Documentar puertos abiertos con `ss -ltun` y servicios con `systemctl status`
- [x] `SO` Registro de clientes en `clientes.txt` con formato tipo `/etc/passwd` (`dominio:usuario:plan:fecha`)

## Fase 3 – Automatización
### Shell script (`SO`)
- [x] `alta_cliente.sh dominio plan`: comprobar `$#`, `test -d`, `useradd`, `mkdir`, `chmod`
- [x] Generar el vhost desde plantilla con `sed 's/DOMINIO/…/g'` + `a2ensite` + `systemctl reload apache2`
- [ ] Añadir registro DNS a la zona + subir serial + `rndc reload`
- [x] Añadir línea a `clientes.txt` con `>>`
- [x] `baja_cliente.sh` (deshace todo; pide confirmación con `read`)
- [x] `suspender_cliente.sh`: bloquea usuario (`usermod -L`) y quita lectura a Apache (`chmod 700`)
- [x] `AW-U1` Que el vhost de un cliente suspendido muestre la página "servicio suspendido"
- [x] `info_sistema.sh`: menú `case` con particiones (`df`), memoria, procesos (`ps`, `top`), `uptime`, versión (`uname -a`)
- [x] Listados con tuberías: clientes por plan (`cut -d: -f3 | sort | uniq`), nº de clientes (`wc -l`), buscar (`grep`)

### Python (`PY`)
- [ ] `dominia.py`: menú en bucle `while` con `match/case` (alta, baja, listar, informe, salir)
- [ ] `validar_dominio(nombre)`: métodos de cadena (`lower`, `isalnum`, `len`), sin guion al inicio/final
- [ ] `validar_contrasena(clave)`: longitud, mayúsculas, dígitos (política de contraseñas `SI`)
- [ ] `calcular_precio(plan, meses, descuento=0)`: planes en un diccionario, IVA 21 %
- [ ] `nuevo_serial(serial)`: genera el serial SOA `AAAAMMDDnn` (`SR-T4`)
- [ ] `tamano_carpeta(ruta)`: **recursiva**, suma el tamaño de carpetas y subcarpetas del cliente
- [ ] Informe con listas, diccionarios y `set` de planes; salida con f-strings
- [ ] Cada función con 2–3 pruebas `print(...)` como en los ejercicios de clase
- [ ] Probar flujo completo: alta → web visible por dominio → baja → web eliminada

## Fase 4 – Web pública (HTML + CSS)
- [x] `AW-U1` Diseñar el árbol del sitio (máx. 4–5 niveles) y el mapa del sitio
- [x] `AW-U1` `<title>`, `<h1>/<h2>` y `<meta>` description/keywords en cada página (buscadores)
- [x] `AW-U2` Estructura HTML5 semántica: `header`, `nav`, `section`, `article`, `footer`
- [x] `AW-U2` Portada con imágenes y enlaces (internos, externos, `mailto:`, anclas)
- [x] `AW-U2` Tabla de planes con `<caption>`, `<th>`, `colspan`/`rowspan`
- [x] `AW-U2` Formulario de contratación: text, email, password, radio (plan), select (meses), checkbox (condiciones), submit/reset
- [x] `AW-U2` Atributos HTML5: `required`, `placeholder`, `autofocus`
- [x] `AW-U2` Preguntas frecuentes con listas (`ul`, `ol`, `dl`) y `details`
- [x] `AW-U2` CSS externo (`estilos.css`): selectores de etiqueta, `.clase`, `#id`, `:hover`, unidades `rem`
- [x] `AW-U2` Adaptada al móvil: ancho máximo, tamaños en `rem`, flexbox, tabla con desplazamiento y una sola media query (fuera del temario) para la barra del menú; probada a 375 px
- [x] Diseño profesional: barra superior fija, portada en dos columnas con ilustración SVG animada, cifras reales del sistema, iconos de línea propios, tarjetas de planes con el recomendado destacado, formulario en dos columnas con resumen, acordeón de preguntas y pie en columnas
- [x] JavaScript opcional (`js/dominia.js`, fuera del temario): secciones que aparecen al bajar y calculadora de precio con `<output>`; la web funciona sin él
- [x] Comprobar en un navegador a la vista el efecto de aparecer al bajar
- [x] `AW-U2` Código limpio estilo XHTML: minúsculas, etiquetas cerradas, atributos entre comillas
- [x] `AW-U2` Plantilla de bienvenida que recibe cada cliente nuevo
- [x] `AW-U2` Página "servicio suspendido"
- [ ] `PY` `AW-U2` Página `estado.html` generada por el monitor: tabla con el estado de cada web
- [x] `PY` `AW-U1` `SI` Cuentas de clientes (`cgi-bin/cuenta.py`, Python CGI): registro desde el formulario, entrar/salir con sesión por cookie, panel «Mi cuenta» con el estado de la web leído de `clientes.txt`
- [x] `SI` Contraseñas con sal aleatoria y hash `scrypt` (nunca en claro), comparación con `hmac.compare_digest`, ficheros solo para `www-data` (600)
- [x] `PY` Autopruebas de `cuenta.py` (`--prueba`) y prueba completa con `curl` en la VM
- [ ] `SR` `SI` HTTPS para que la contraseña no viaje en claro (y cookie con `Secure`)

## Fase 5 – Mantenimiento y copias de seguridad
- [ ] `SI` Redactar la política de copias: qué, frecuencia, medio, cómo (comprimidas, cifradas), dónde
- [x] `SI` `SO` Copia **completa** semanal + **incremental** diaria (`tar` + `date +%Y%m%d` en el nombre)
- [ ] `SI` Copias guardadas en otra VM (otra "ubicación"), enviadas por SSH (`scp`/`rsync`)
- [x] `SO` Rotación: borrar copias de más de 7 días (`find -mtime +7 -exec rm {} \;`)
- [x] `SO` Programar copias, monitor y espacio sin cron (no está en el temario): `tareas.sh` con `while` + `sleep` + `date` + `case`, en segundo plano con `nohup ... &`
- [x] `SO` Script de restauración y prueba real de restaurar
- [x] `SO` Monitor (`monitor.sh`): comprobar cada web de `clientes.txt`, guardar log (`>>`), ver con `tail -f`, modo bucle en segundo plano (`kill -19/-18/-15`, `renice`)
- [ ] `PY` Monitor: comprobar además que cada web responde por HTTP cuando esté Apache
- [x] Aviso al pasar el 80 % de cuota (`espacio.sh`)

## Fase 6 – Seguridad
- [ ] `SI` RAID 1 (mdadm) en la VM de hosting con 2 discos virtuales; simular fallo de un disco y reconstruir
- [ ] `SI` Justificar la elección de RAID frente a JBOD, RAID 0, 5, 6 y 10 (tabla capacidad/velocidad/tolerancia)
- [ ] `SI` Cálculo del SAI para el CPD: potencia eficaz, factor de potencia, +20 % margen, autonomía en minutos
- [ ] `SI` Plan de seguridad física del CPD: ubicación, temperatura (15–25 ºC), humedad (45–55 %), extintores CO₂, control de acceso
- [ ] `SI` Tabla de amenazas y medidas (confidencialidad, integridad, disponibilidad)
- [x] `SI` `SO` Control de accesos: permisos por usuario/grupo, cada cliente aislado (`2750` con SGID, probado con `sudo -u`)
- [ ] `SI` Política de contraseñas para clientes y administradores
- [ ] `SI` Firewall: solo 80, 443, 22 (y 22 solo desde la red de administración)
- [ ] `SI` fail2ban contra fuerza bruta en SSH/SFTP
- [ ] `SI` RGPD: datos de clientes protegidos y copias cifradas
- [ ] `SR-T1` Diseño de la WiFi de la oficina: WPA3, WPS desactivado, red de invitados separada, canal

## Fase 7 – Documentación y entrega
- [ ] Esquema de red final
- [ ] Tabla de IPs, puertos y servicios
- [ ] Tabla de cobertura del temario (qué tema se usa dónde)
- [ ] Manual de instalación (cómo montar cada VM)
- [x] Manual del administrador (`docs/manual_administrador.md`)
- [ ] Manual de usuario (cliente)
- [ ] Memoria del proyecto con capturas
- [ ] Presentación

## Fase 8 – Demo
- [ ] Guion de la demo
- [ ] Ensayo: cliente recibe IP por DHCP (y Wireshark de fondo)
- [ ] Ensayo: alta de cliente en directo con `dominia.py`
- [ ] Ensayo: `nslookup` del dominio nuevo + web por HTTPS
- [ ] Ensayo: subida por SFTP
- [ ] Ensayo: caída de Apache → aparece en `estado.html`
- [ ] Ensayo: quitar un disco del RAID → la web sigue funcionando
- [ ] Ensayo: restaurar una copia
- [ ] Snapshot de todas las VMs antes de la demo

## Ampliaciones (solo si sobra tiempo)
- [ ] Panel web de cliente con Flask (fuera del temario)
- [ ] LAMP completo (Apache + MySQL + PHP) e instalar WordPress con un clic (`AW-U1`)
- [ ] Autenticación centralizada con LDAP (`SI`)
- [ ] Verificación en dos pasos (2FA) para SSH del administrador (`SI`)
- [ ] Dominio real con DNS dinámico (DuckDNS) + Let's Encrypt (`SR-T4`)
- [ ] Escritorio remoto (VNC/RDP) para soporte a clientes (`SR-T5`)
