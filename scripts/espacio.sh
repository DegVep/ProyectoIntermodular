#!/bin/bash
# Proyecto Intermodular - Dominia - espacio.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Comprueba el espacio que usa cada cliente comparado con el límite de su plan:
#   basico 100 MB, pro 500 MB, empresa 2048 MB.
# Avisa en el log cuando un cliente pasa del 80 % o del 100 %.
# Uso: sudo ./espacio.sh

BASE=/opt/dominia
REGISTRO=$BASE/datos/clientes.txt
LOG=$BASE/logs/dominia.log
WEB=/var/www

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

if [ ! -s $REGISTRO ]
then
    echo "No hay clientes dados de alta."
    exit 0
fi

echo "DOMINIO                        PLAN      USADO   LÍMITE     %  ESTADO"
echo "---------------------------------------------------------------------"

avisos=0
for linea in `cat $REGISTRO`
do
    dominio=`echo $linea | cut -d: -f1`
    plan=`echo $linea | cut -d: -f3`

    case $plan in
        basico)  limite=100 ;;
        pro)     limite=500 ;;
        empresa) limite=2048 ;;
        *)       limite=0 ;;
    esac

    if [ $limite -eq 0 ] || [ ! -d $WEB/$dominio ]
    then
        echo "$dominio: plan o carpeta incorrectos, se salta."
        continue
    fi

    # du -sm: total de la carpeta en MB (redondeado hacia arriba)
    usado=`du -sm $WEB/$dominio | cut -f1`
    porcentaje=$((usado * 100 / limite))

    if [ $porcentaje -ge 100 ]
    then
        estado="EXCEDIDO"
    elif [ $porcentaje -ge 80 ]
    then
        estado="AVISO"
    else
        estado="OK"
    fi

    printf "%-30s %-8s %5s MB %5s MB %4s  %s\n" $dominio $plan $usado $limite $porcentaje $estado

    if [ $estado != "OK" ]
    then
        echo "`date '+%d-%m-%Y %H:%M:%S'` ESPACIO $estado $dominio: $usado de $limite MB ($porcentaje %)" >> $LOG
        avisos=$((avisos + 1))
    fi
done

echo
echo "Clientes con aviso: $avisos"
