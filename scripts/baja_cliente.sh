#!/bin/bash
# Proyecto Intermodular - Dominia - baja_cliente.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Da de baja un cliente: borra su usuario, su carpeta web y su línea del registro.
# Uso:     sudo ./baja_cliente.sh dominio
# Ejemplo: sudo ./baja_cliente.sh panaderia-lola.tfc

BASE=/opt/dominia
REGISTRO=$BASE/datos/clientes.txt
LOG=$BASE/logs/dominia.log
WEB=/var/www

# ---------- 1. Comprobaciones ----------

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

if [ $# -ne 1 ]
then
    echo "Uso: $0 dominio"
    exit 1
fi

dominio=$1

# Misma comprobación que en el alta: así nunca se borra algo como "/var/www/" o "../"
if ! echo "$dominio" | grep -q '^[a-z0-9][a-z0-9-]*[a-z0-9]\.tfc$'
then
    echo "Error: dominio no válido. Ejemplo: panaderia-lola.tfc"
    exit 1
fi

if [ ! -f $REGISTRO ] || ! grep -q "^$dominio:" $REGISTRO
then
    echo "Error: el dominio $dominio no está dado de alta."
    exit 1
fi

usuario=`grep "^$dominio:" $REGISTRO | cut -d: -f2`

if [ -z "$usuario" ]
then
    echo "Error: la línea de $dominio en el registro no tiene usuario."
    exit 1
fi

# ---------- 2. Confirmación ----------

echo "Se va a borrar el cliente $dominio:"
echo "  - usuario $usuario"
echo "  - carpeta $WEB/$dominio y TODOS sus archivos"
read -p "¿Seguro? (s/n): " respuesta

if [ "$respuesta" != "s" ]
then
    echo "Cancelado. No se ha borrado nada."
    exit 0
fi

# ---------- 3. Borrado ----------

# Si el cliente tiene sesiones abiertas, userdel falla: se cierran antes
pkill -u $usuario
userdel $usuario

if [ -d $WEB/$dominio ]
then
    rm -r $WEB/$dominio
fi

# Virtual host de Apache
if [ -f /etc/apache2/sites-available/$dominio.conf ]
then
    a2dissite -q $dominio
    rm /etc/apache2/sites-available/$dominio.conf
    systemctl reload apache2
fi

# PENDIENTE (Servicios en Red): borrar el registro DNS en BIND9

# ---------- 4. Registro ----------

grep -v "^$dominio:" $REGISTRO > $REGISTRO.tmp
mv $REGISTRO.tmp $REGISTRO
echo "`date '+%d-%m-%Y %H:%M:%S'` BAJA $dominio ($usuario)" >> $LOG

echo "Cliente $dominio borrado."
