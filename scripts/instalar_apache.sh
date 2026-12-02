#!/bin/bash
# Proyecto Intermodular - Dominia - instalar_apache.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Prepara Apache para Dominia (se ejecuta una vez, después de "apt install apache2"):
#   - páginas de error 403/404/500 y página de "servicio suspendido" comunes
#   - configuración común (/etc/apache2/conf-available/dominia.conf)
#   - un virtual host para cada cliente que ya esté en clientes.txt
# Se puede volver a ejecutar sin problema: deja todo como debe estar.
# Uso: sudo ./instalar_apache.sh

BASE=/opt/dominia
REGISTRO=$BASE/datos/clientes.txt
PLANTILLAS=$BASE/plantillas
COMUN=/var/www/dominia
SITIOS=/etc/apache2/sites-available

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

if [ ! -d /etc/apache2 ]
then
    echo "Error: Apache no está instalado (sudo apt install apache2)."
    exit 1
fi

# ---------- 1. Páginas comunes ----------

mkdir -p $COMUN/errores $COMUN/suspendido
cp $PLANTILLAS/errores/*.html $COMUN/errores/
cp $PLANTILLAS/suspendido.html $COMUN/suspendido/index.html
chown -R root:root $COMUN
chmod -R 755 $COMUN
echo "Páginas comunes copiadas a $COMUN"

# ---------- 2. Configuración común ----------

cp $PLANTILLAS/apache-dominia.conf /etc/apache2/conf-available/dominia.conf
a2enconf -q dominia

# ---------- 3. Virtual host de cada cliente ----------

if [ -f $REGISTRO ]
then
    for linea in `cat $REGISTRO`
    do
        dominio=`echo $linea | cut -d: -f1`
        estado=`echo $linea | cut -d: -f5`
        if [ "$estado" = "suspendido" ]
        then
            plantilla=$PLANTILLAS/vhost_suspendido.conf
        else
            plantilla=$PLANTILLAS/vhost.conf
        fi
        sed "s/DOMINIO/$dominio/g" $plantilla > $SITIOS/$dominio.conf
        a2ensite -q $dominio
        echo "Virtual host de $dominio ($estado)"
    done
fi

# ---------- 4. Comprobar y recargar ----------

if ! apache2ctl configtest
then
    echo "Error: la configuración de Apache tiene fallos. No se recarga."
    exit 1
fi
systemctl reload apache2
echo "Apache recargado."
