#!/bin/bash
# Proyecto Intermodular - Dominia - suspender_cliente.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Suspende o reactiva un cliente (por ejemplo, si no paga) sin borrar nada.
# Suspender: bloquea su usuario y quita a Apache el permiso de leer su web.
# Los permisos llevan el 2 delante (bit SGID), igual que en alta_cliente.sh.
# Uso:     sudo ./suspender_cliente.sh dominio suspender|reactivar
# Ejemplo: sudo ./suspender_cliente.sh floristeria-rosa.tfc suspender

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

if [ $# -ne 2 ]
then
    echo "Uso: $0 dominio suspender|reactivar"
    exit 1
fi

dominio=$1
accion=$2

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

# Se leen los 5 campos de la línea: dominio:usuario:plan:fecha:estado
linea=`grep "^$dominio:" $REGISTRO`
usuario=`echo $linea | cut -d: -f2`
plan=`echo $linea | cut -d: -f3`
fecha=`echo $linea | cut -d: -f4`
estado=`echo $linea | cut -d: -f5`

# ---------- 2. Suspender o reactivar ----------

case $accion in
    suspender)
        if [ "$estado" = "suspendido" ]
        then
            echo "El cliente $dominio ya estaba suspendido."
            exit 0
        fi
        usermod -L $usuario               # bloquea la contraseña: no puede entrar
        pkill -u $usuario                 # cierra las sesiones que tenga abiertas
        chmod 2700 $WEB/$dominio          # el grupo www-data (Apache) ya no puede leer
        plantilla=vhost_suspendido.conf   # la web muestra "servicio suspendido"
        nuevo=suspendido
        ;;
    reactivar)
        if [ "$estado" = "activo" ]
        then
            echo "El cliente $dominio ya estaba activo."
            exit 0
        fi
        usermod -U $usuario               # desbloquea la contraseña
        chmod 2750 $WEB/$dominio          # Apache vuelve a poder leer
        plantilla=vhost.conf              # la web vuelve a ser la del cliente
        nuevo=activo
        ;;
    *)
        echo "Error: acción no válida. Usa suspender o reactivar."
        exit 1
        ;;
esac

# Virtual host de Apache: se genera de nuevo con la plantilla que toque
sed "s/DOMINIO/$dominio/g" $BASE/plantillas/$plantilla > /etc/apache2/sites-available/$dominio.conf
systemctl reload apache2

# ---------- 3. Registro ----------

# Se quita la línea vieja y se añade la nueva con el estado cambiado
grep -v "^$dominio:" $REGISTRO > $REGISTRO.tmp
echo "$dominio:$usuario:$plan:$fecha:$nuevo" >> $REGISTRO.tmp
mv $REGISTRO.tmp $REGISTRO
echo "`date '+%d-%m-%Y %H:%M:%S'` `echo $accion | tr a-z A-Z` $dominio ($usuario)" >> $LOG

echo "Cliente $dominio: $nuevo."
