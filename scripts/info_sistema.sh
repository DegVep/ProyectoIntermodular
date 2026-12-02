#!/bin/bash
# Proyecto Intermodular - Dominia - info_sistema.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Menú con información del servidor y de los clientes.
# Uso: sudo ./info_sistema.sh   (sin sudo funciona todo menos el espacio por cliente)

REGISTRO=/opt/dominia/datos/clientes.txt
WEB=/var/www

opcion=1
while [ "$opcion" != "0" ]
do
    clear
    echo "========== DOMINIA - Información del sistema =========="
    echo " Servidor: `hostname`        Fecha: `date '+%d-%m-%Y %H:%M'`"
    echo "======================================================="
    echo " 1) Particiones y espacio en disco"
    echo " 2) Memoria"
    echo " 3) Procesos que más CPU consumen"
    echo " 4) Tiempo encendido y carga"
    echo " 5) Versión del sistema"
    echo " 6) Usuarios conectados"
    echo " 7) Resumen de clientes"
    echo " 8) Espacio usado por cada cliente"
    echo " 0) Salir"
    echo
    read -p "Elige una opción: " opcion
    echo

    case $opcion in
        1)
            df -h
            ;;
        2)
            free -h
            ;;
        3)
            ps -eo pid,user,%cpu,%mem,comm --sort=-%cpu | head -11
            ;;
        4)
            uptime
            ;;
        5)
            uname -a
            grep PRETTY_NAME /etc/os-release | cut -d'"' -f2
            ;;
        6)
            who
            ;;
        7)
            if [ ! -s $REGISTRO ]
            then
                echo "No hay clientes dados de alta."
            else
                echo "Clientes en total: `wc -l < $REGISTRO`"
                echo "Suspendidos: `grep -c ':suspendido$' $REGISTRO`"
                echo
                echo "Clientes por plan:"
                cut -d: -f3 $REGISTRO | sort | uniq -c
                echo
                echo "Listado (dominio - plan - estado):"
                cut -d: -f1,3,5 $REGISTRO | sort | tr ':' ' '
            fi
            ;;
        8)
            if [ `id -u` -ne 0 ]
            then
                echo "Esta opción necesita sudo (las carpetas de los clientes son privadas)."
            else
                du -sh $WEB/*
            fi
            ;;
        0)
            echo "Hasta luego."
            exit 0
            ;;
        *)
            echo "Opción no válida."
            ;;
    esac

    echo
    read -p "Pulsa Enter para volver al menú..." pausa
done
