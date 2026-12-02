#!/bin/bash
# Proyecto Intermodular - Dominia - alta_cliente.sh
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Da de alta un cliente: usuario Linux, carpeta web con permisos y registro.
# Uso:     sudo ./alta_cliente.sh dominio plan
# Ejemplo: sudo ./alta_cliente.sh panaderia-lola.tfc basico

BASE=/opt/dominia
REGISTRO=$BASE/datos/clientes.txt
LOG=$BASE/logs/dominia.log
PLANTILLA=$BASE/plantillas/index.html
WEB=/var/www

# ---------- 1. Comprobaciones ----------

if [ `id -u` -ne 0 ]
then
    echo "Error: hay que ejecutarlo como root (sudo)."
    exit 1
fi

if [ $# -ne 2 ]
then
    echo "Uso: $0 dominio plan"
    echo "Planes: basico, pro, empresa"
    exit 1
fi

dominio=$1
plan=$2

# Solo minúsculas, números y guiones, y terminado en .tfc
if ! echo "$dominio" | grep -q '^[a-z0-9][a-z0-9-]*[a-z0-9]\.tfc$'
then
    echo "Error: dominio no válido. Ejemplo: panaderia-lola.tfc"
    exit 1
fi

case $plan in
    basico|pro|empresa) ;;
    *) echo "Error: plan no válido. Usa basico, pro o empresa."
       exit 1;;
esac

# El usuario es el dominio sin ".tfc" (panaderia-lola.tfc -> panaderia-lola)
usuario=`echo $dominio | cut -d. -f1`

# Linux no admite nombres de usuario de más de 32 caracteres
if [ `echo -n $usuario | wc -m` -gt 32 ]
then
    echo "Error: el nombre del dominio es demasiado largo (máximo 32 caracteres antes de .tfc)."
    exit 1
fi

if [ ! -f $PLANTILLA ]
then
    echo "Error: no existe la plantilla $PLANTILLA"
    exit 1
fi

mkdir -p $BASE/datos $BASE/logs
touch $REGISTRO

if grep -q "^$dominio:" $REGISTRO
then
    echo "Error: el dominio $dominio ya está dado de alta."
    exit 1
fi

if [ -d $WEB/$dominio ]
then
    echo "Error: ya existe la carpeta $WEB/$dominio"
    exit 1
fi

if id $usuario > /dev/null 2>&1
then
    echo "Error: ya existe el usuario $usuario"
    exit 1
fi

# ---------- 2. Usuario y grupo ----------

if ! grep -q "^clientes:" /etc/group
then
    groupadd clientes
fi

useradd -g clientes -d $WEB/$dominio -s /bin/bash $usuario
if [ $? -ne 0 ]
then
    echo "Error: no se pudo crear el usuario $usuario"
    exit 1
fi

# ---------- 3. Carpeta web y permisos ----------

mkdir -p $WEB/$dominio
sed "s/DOMINIO/$dominio/g" $PLANTILLA > $WEB/$dominio/index.html

# 750: el cliente todo, Apache (www-data) leer, el resto de clientes nada
# El 2 delante es el bit SGID: lo que el cliente suba hereda el grupo www-data
chown -R $usuario:www-data $WEB/$dominio
chmod 2750 $WEB/$dominio
chmod 640 $WEB/$dominio/index.html

# ---------- 4. Virtual host de Apache ----------

sed "s/DOMINIO/$dominio/g" $BASE/plantillas/vhost.conf > /etc/apache2/sites-available/$dominio.conf
a2ensite -q $dominio
if apache2ctl configtest > /dev/null 2>&1
then
    systemctl reload apache2
else
    echo "Aviso: la configuración de Apache tiene fallos (apache2ctl configtest)."
fi

# PENDIENTE (Servicios en Red): añadir el registro DNS en BIND9

# ---------- 5. Registro ----------

echo "$dominio:$usuario:$plan:`date +%d-%m-%Y`:activo" >> $REGISTRO
echo "`date '+%d-%m-%Y %H:%M:%S'` ALTA $dominio ($usuario, plan $plan)" >> $LOG

echo "Cliente $dominio creado. Usuario: $usuario"
echo "Escribe la contraseña del cliente:"
passwd $usuario
