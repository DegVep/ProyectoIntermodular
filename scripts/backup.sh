#!/bin/bash
# Proyecto Intermodular - Dominia - backup.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Copia de seguridad de las webs de los clientes y de los datos de Dominia.
#   completa:    todo (se hace una vez a la semana)
#   incremental: solo lo modificado en las últimas 24 horas (el resto de días)
# Borra las copias de más de 7 días.
# Uso:     sudo ./backup.sh completa|incremental

BASE=/opt/dominia
DESTINO=$BASE/backups
LOG=$BASE/logs/dominia.log
# Lo que se copia (sin la "/" inicial, porque tar trabaja desde la raíz con -C /)
ORIGEN="var/www opt/dominia/datos opt/dominia/plantillas opt/dominia/scripts"

# ---------- 1. Comprobaciones ----------

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

if [ $# -ne 1 ]
then
    echo "Uso: $0 completa|incremental"
    exit 1
fi

tipo=$1
fecha=`date +%Y%m%d_%H%M`
copia=$DESTINO/${tipo}_$fecha.tar.gz

mkdir -p $DESTINO
chmod 700 $DESTINO    # las copias tienen las webs de todos: solo root

# ---------- 2. Copia ----------

# nice -n 19: prioridad mínima, para no ralentizar las webs mientras copia
case $tipo in
    completa)
        nice -n 19 tar czf $copia -C / $ORIGEN
        resultado=$?
        ;;
    incremental)
        # Lista de archivos modificados en las últimas 24 h
        cd /
        find $ORIGEN -type f -mtime 0 > $DESTINO/lista.tmp
        if [ ! -s $DESTINO/lista.tmp ]
        then
            echo "No hay archivos modificados en las últimas 24 horas. No se hace copia."
            rm $DESTINO/lista.tmp
            echo "`date '+%d-%m-%Y %H:%M:%S'` BACKUP incremental: sin cambios" >> $LOG
            exit 0
        fi
        echo "Archivos modificados: `wc -l < $DESTINO/lista.tmp`"
        # -T: tar copia los archivos que hay en la lista
        nice -n 19 tar czf $copia -C / -T $DESTINO/lista.tmp
        resultado=$?
        rm $DESTINO/lista.tmp
        ;;
    *)
        echo "Error: tipo no válido. Usa completa o incremental."
        exit 1
        ;;
esac

if [ $resultado -ne 0 ]
then
    echo "Error: ha fallado la copia."
    echo "`date '+%d-%m-%Y %H:%M:%S'` BACKUP $tipo: ERROR" >> $LOG
    exit 1
fi

chmod 600 $copia
tamano=`du -h $copia | cut -f1`
echo "Copia creada: $copia ($tamano)"
echo "`date '+%d-%m-%Y %H:%M:%S'` BACKUP $tipo: `basename $copia` ($tamano)" >> $LOG

# ---------- 3. Rotación ----------

echo "Copias de más de 7 días que se borran:"
find $DESTINO -name "*.tar.gz" -mtime +7 -print -exec rm {} \;

# PENDIENTE (Seguridad Informática): enviar la copia a la VM de backups con scp
