#!/bin/bash
# Proyecto Intermodular - Dominia - monitor.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Comprueba que la web de cada cliente está bien y lo apunta en logs/monitor.log.
# Uso:
#   sudo ./monitor.sh                  una comprobación y muestra el resultado
#   sudo ./monitor.sh bucle [seg]      repite la comprobación cada [seg] segundos (60 si no se pone)
# Para dejarlo funcionando en segundo plano:  sudo ./monitor.sh bucle 30 &
# Para ver el log en directo:                 tail -f /opt/dominia/logs/monitor.log

BASE=/opt/dominia
REGISTRO=$BASE/datos/clientes.txt
LOG=$BASE/logs/monitor.log
WEB=/var/www

# ---------- Función que hace una comprobación completa ----------

comprobar() {
    ahora=`date '+%d-%m-%Y %H:%M:%S'`
    total=0
    errores=0

    # Cada línea es dominio:usuario:plan:fecha:estado (sin espacios)
    for linea in `cat $REGISTRO`
    do
        dominio=`echo $linea | cut -d: -f1`
        usuario=`echo $linea | cut -d: -f2`
        estado=`echo $linea | cut -d: -f5`
        carpeta=$WEB/$dominio
        total=$((total + 1))

        if [ "$estado" = "suspendido" ]
        then
            esperado=2700
        else
            esperado=2750
        fi

        if [ ! -d $carpeta ]
        then
            problema="no existe la carpeta $carpeta"
        elif [ ! -s $carpeta/index.html ]
        then
            problema="falta index.html o está vacío"
        elif [ `stat -c %U:%G $carpeta` != "$usuario:www-data" ]
        then
            problema="propietario `stat -c %U:%G $carpeta` (debería ser $usuario:www-data)"
        elif [ `stat -c %a $carpeta` != "$esperado" ]
        then
            problema="permisos `stat -c %a $carpeta` (deberían ser $esperado)"
        else
            problema=""
        fi

        if [ -z "$problema" ]
        then
            echo "$ahora OK    $dominio ($estado)" >> $LOG
        else
            echo "$ahora ERROR $dominio: $problema" >> $LOG
            errores=$((errores + 1))
        fi
    done

    # Espacio libre en el disco del sistema
    disco=`df --output=pcent / | tail -1 | tr -d ' %'`
    if [ $disco -ge 80 ]
    then
        echo "$ahora AVISO el disco está al $disco %" >> $LOG
        errores=$((errores + 1))
    fi

    # Apache (cuando esté instalado)
    if [ -x /usr/sbin/apache2 ] && ! systemctl is-active --quiet apache2
    then
        echo "$ahora ERROR Apache está parado" >> $LOG
        errores=$((errores + 1))
    fi

    echo "$ahora RESUMEN $total webs, $errores problemas, disco al $disco %" >> $LOG
}

# ---------- Programa principal ----------

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

if [ ! -f $REGISTRO ]
then
    echo "Error: no existe $REGISTRO"
    exit 1
fi

mkdir -p $BASE/logs

case $1 in
    "")
        # Se cuentan las líneas que ya tenía el log para mostrar solo las nuevas
        touch $LOG
        antes=`wc -l < $LOG`
        comprobar
        tail -n +$((antes + 1)) $LOG
        ;;
    bucle)
        segundos=$2
        if [ -z "$segundos" ]
        then
            segundos=60
        fi
        if ! echo "$segundos" | grep -q '^[0-9][0-9]*$' || [ $segundos -lt 1 ]
        then
            echo "Error: los segundos tienen que ser un número mayor que 0."
            exit 1
        fi
        echo "Monitor en marcha cada $segundos s (PID $$). Para pararlo: sudo kill $$"
        while true
        do
            comprobar
            sleep $segundos
        done
        ;;
    *)
        echo "Uso: $0 [bucle [segundos]]"
        exit 1
        ;;
esac
