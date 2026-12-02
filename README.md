# Proyecto Intermodular – Dominia

Proyecto intermodular de **2º SMR** (Sistemas Microinformáticos y Redes).

**Dominia** es una empresa ficticia de **hosting y mantenimiento de páginas web**. Un cliente contrata un plan, elige su dominio (por ejemplo `panaderia-lola.tfc`) y en pocos segundos tiene su web publicada en un servidor Linux, con su propio dominio, acceso por SFTP, copias de seguridad y monitorización.

## Autores

- Diego Borgia
- Thirza Pardo Figueroa
- Salvador Cutillas

## Qué incluye

| Asignatura | Qué se usa en el proyecto |
|---|---|
| **Servicios en Red** | Router Debian con NAT, DHCP (ámbito, exclusiones, reservas), DNS con BIND9 (zona directa e inversa, servidor secundario), SSH/SFTP |
| **Sistemas Operativos** | Usuarios, grupos y permisos por cliente, scripts en Bash para alta/baja de clientes, copias de seguridad, monitor, procesos |
| **Aplicaciones Web** | Servidor Apache con un virtual host por cliente, web pública en HTML5 y CSS con formulario de contratación |
| **Python** | Menú de administración (`match/case`), validaciones, cálculo de precios, cálculo recursivo del espacio usado |
| **Seguridad Informática** | RAID 1, política de copias, cálculo de SAI, seguridad física del CPD, control de accesos, firewall |

## Arquitectura

Laboratorio en VirtualBox con máquinas Debian 13 sin escritorio:

| Máquina | Función | Red |
|---|---|---|
| Router | NAT, DHCP, DNS, firewall | RedSMR (exterior) + red interna 192.168.50.0/24 |
| Hosting | Apache, SFTP, scripts de Dominia | 192.168.50.10 |
| Backups | Copias de seguridad y DNS secundario | 192.168.50.20 |
| Cliente | Equipo de prueba (Xubuntu o Windows 10) | IP por DHCP |

Dominio interno: `dominia.tfc`.

## Estado

En desarrollo. El progreso se sigue en [TODO.md](TODO.md); cada tarea indica el tema del temario que cubre.

## Licencia

[CC BY-NC-SA 4.0](LICENSE.md): Atribución-NoComercial-CompartirIgual 4.0 Internacional.
