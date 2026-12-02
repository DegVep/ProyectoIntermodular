#!/bin/bash
# Proyecto Intermodular - Dominia - tareas.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Programa las tareas de mantenimiento sin cron: un bucle que mira la hora
# una vez por minuto y lanza lo que toque.
#   Domingos a las 03:00        copia completa
#   Lunes a sábado a las 03:00  copia incremental
#   Todos los días a las 08:00  comprobar el espacio de los clientes
#   Cada 5 minutos              comprobar las webs (monitor)
#
# Uso:
#   sudo -i                                     (sesión de root)
#   nohup /opt/dominia/scripts/tareas.sh > /dev/null 2>&1 &
#   ./tareas.sh prueba HH:MM día                hace una sola revisión con esa hora
#                                               (día: 1 = lunes ... 7 = domingo)
# Para pararlo: kill <PID>   (ps -C tareas.sh muestra el PID)
# Al apagar el servidor se para: hay que volver a lanzarlo al arrancar.

SCRIPTS=/opt/dominia/scripts
LOG=/opt/dominia/logs/dominia.log

# ---------- Función: lanza lo que toque a esa hora ----------
# $1 = hora (HH:MM), $2 = minuto (sin cero delante), $3 = día de la semana (1-7)

revisar() {
    case $1 in
        03:00)
            if [ $3 -eq 7 ]
            then
                $SCRIPTS/backup.sh completa > /dev/null
            else
                $SCRIPTS/backup.sh incremental > /dev/null
            fi
            ;;
        08:00)
            $SCRIPTS/espacio.sh > /dev/null
            ;;
    esac

    # Cada 5 minutos: cuando el minuto es múltiplo de 5
    if [ $(($2 % 5)) -eq 0 ]
    then
        $SCRIPTS/monitor.sh > /dev/null
    fi
}

# ---------- Programa principal ----------

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

case $1 in
    "")
        echo "`date '+%d-%m-%Y %H:%M:%S'` TAREAS en marcha (PID $$)" >> $LOG
        while true
        do
            # %-M: minuto sin cero delante ("08" daría error en $(( )) )
            revisar `date +%H:%M` `date +%-M` `date +%u`
            # Espera hasta el principio del minuto siguiente
            sleep $((60 - `date +%-S`))
        done
        ;;
    prueba)
        if [ $# -ne 3 ]
        then
            echo "Uso: $0 prueba HH:MM día   (ejemplo: $0 prueba 03:00 7)"
            exit 1
        fi
        # Minuto sin el cero delante: "05" -> "5"
        minuto=`echo $2 | cut -d: -f2 | sed 's/^0//'`
        revisar $2 $minuto $3
        echo "Revisión hecha como si fueran las $2 del día $3. Mira los logs."
        ;;
    *)
        echo "Uso: $0 [prueba HH:MM día]"
        exit 1
        ;;
esac
