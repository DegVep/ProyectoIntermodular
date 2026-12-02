#!/bin/bash
# Proyecto Intermodular - Dominia - restaurar.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Restaura una copia hecha con backup.sh.
#   Sin argumentos:       lista las copias que hay.
#   copia:                restaura todo lo que hay en esa copia.
#   copia dominio:        restaura solo la web de ese cliente.
# Para recuperarlo todo tras un desastre: primero la última completa
# y después, en orden de fecha, las incrementales posteriores.
#
# Uso:     sudo ./restaurar.sh [copia] [dominio]
# Ejemplo: sudo ./restaurar.sh completa_20261202_1300.tar.gz floristeria-rosa.tfc

BASE=/opt/dominia
DESTINO=$BASE/backups
LOG=$BASE/logs/dominia.log

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

# ---------- 1. Sin argumentos: listar las copias ----------

if [ $# -eq 0 ]
then
    echo "Copias disponibles en $DESTINO:"
    ls -lh $DESTINO | grep "tar.gz"
    echo
    echo "Uso: $0 copia [dominio]"
    exit 0
fi

if [ $# -gt 2 ]
then
    echo "Uso: $0 [copia] [dominio]"
    exit 1
fi

copia=$1
dominio=$2

# Solo nombres de copias de backup.sh (así no se puede pasar una ruta como ../../)
if ! echo "$copia" | grep -q '^\(completa\|incremental\)_[0-9_]*\.tar\.gz$'
then
    echo "Error: nombre de copia no válido. Ejemplo: completa_20261202_1300.tar.gz"
    exit 1
fi

if [ ! -f $DESTINO/$copia ]
then
    echo "Error: no existe la copia $DESTINO/$copia"
    exit 1
fi

# ---------- 2. Qué se va a restaurar ----------

if [ -z "$dominio" ]
then
    que="todo el contenido de la copia"
    ruta=""
else
    if ! echo "$dominio" | grep -q '^[a-z0-9][a-z0-9-]*[a-z0-9]\.tfc$'
    then
        echo "Error: dominio no válido. Ejemplo: panaderia-lola.tfc"
        exit 1
    fi
    # ¿Está la web de ese cliente dentro de la copia?
    if ! tar tzf $DESTINO/$copia | grep -q "^var/www/$dominio/"
    then
        echo "Error: la copia no tiene archivos de $dominio"
        exit 1
    fi
    que="la web de $dominio"
    ruta=var/www/$dominio
fi

echo "Copia: $copia"
echo "Se va a restaurar $que."
echo "Los archivos que ya existan se SOBRESCRIBEN con los de la copia."
read -p "¿Seguro? (s/n): " respuesta

if [ "$respuesta" != "s" ]
then
    echo "Cancelado. No se ha restaurado nada."
    exit 0
fi

# ---------- 3. Restaurar ----------

# -C /: se extrae desde la raíz. Como root, tar respeta dueños y permisos.
tar xzf $DESTINO/$copia -C / $ruta
if [ $? -ne 0 ]
then
    echo "Error: ha fallado la restauración."
    exit 1
fi

echo "`date '+%d-%m-%Y %H:%M:%S'` RESTAURAR $copia ($que)" >> $LOG
echo "Restaurado: $que."
