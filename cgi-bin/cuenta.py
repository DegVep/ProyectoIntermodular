#!/usr/bin/env python3
# Proyecto Intermodular - Dominia - cuenta.py
# Autores: Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas
# SPDX-License-Identifier: CC-BY-NC-SA-4.0
#
# Cuentas de los clientes de la web de Dominia. Es un programa CGI: Apache lo ejecuta en cada
# petición, le pasa los datos del formulario y envía al navegador lo que el programa escribe.
#   cuenta.py?accion=registro  (POST desde contratar.html) crea la cuenta y la solicitud de alta
#   cuenta.py?accion=entrar    GET: formulario de acceso · POST: comprueba correo y contraseña
#   cuenta.py?accion=panel     "Mi cuenta": dominio, plan y estado de la web (pide sesión)
#   cuenta.py?accion=salir     POST: cierra la sesión
#
# La contraseña nunca se guarda: solo una sal aleatoria y el hash scrypt de la contraseña con esa sal.
# El alta de verdad (usuario Linux, carpeta y virtual host) la sigue haciendo el administrador
# con alta_cliente.sh; el panel lo detecta leyendo clientes.txt.
#
# Pruebas: python3 cuenta.py --prueba

import fcntl
import hashlib
import hmac
import html
import os
import re
import secrets
import sys
import time
from http.cookies import CookieError, SimpleCookie
from urllib.parse import parse_qs

CARPETA = "/opt/dominia/datos/cuentas"        # solo la puede leer y escribir Apache (www-data)
CUENTAS = CARPETA + "/cuentas.txt"            # correo:sal:hash:nombre:dominio:plan:meses:fecha
SESIONES = CARPETA + "/sesiones.txt"          # token:correo:caducidad (segundos desde 1970)
CLIENTES = "/opt/dominia/datos/clientes.txt"  # dominio:usuario:plan:fecha:estado (de los scripts)

PLANES = {"basico": "Básico", "pro": "Pro", "empresa": "Empresa"}
MESES = ("1", "3", "6", "12")
DURACION_SESION = 2 * 60 * 60                 # 2 horas
PANEL = "/cgi-bin/cuenta.py?accion=panel"
ENTRAR = "/cgi-bin/cuenta.py?accion=entrar"


# ---------- Contraseñas ----------

def hash_clave(clave, sal):
    """Hash scrypt de la contraseña con la sal. scrypt es lento a propósito:
    así probar millones de contraseñas contra un hash robado cuesta muchísimo."""
    return hashlib.scrypt(clave.encode("utf-8"), salt=sal, n=2**14, r=8, p=1).hex()


def comprobar_clave(clave, sal_hex, hash_guardado):
    # compare_digest tarda lo mismo acierte o falle: no da pistas por el tiempo de respuesta
    return hmac.compare_digest(hash_clave(clave, bytes.fromhex(sal_hex)), hash_guardado)


# ---------- Validaciones ----------

def validar_correo(correo):
    return re.fullmatch(r"[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+", correo) is not None


def validar_clave(clave):
    """Política de contraseñas: 8 caracteres o más, con mayúsculas, minúsculas y números."""
    return (len(clave) >= 8
            and any(c.isupper() for c in clave)
            and any(c.islower() for c in clave)
            and any(c.isdigit() for c in clave))


def validar_dominio(nombre):
    """Mismas reglas que alta_cliente.sh: minúsculas, números y guiones, sin guion en los extremos."""
    return len(nombre) <= 63 and re.fullmatch(r"[a-z0-9][a-z0-9-]*[a-z0-9]", nombre) is not None


def validar_nombre(nombre):
    # ":" separa los campos del fichero y un salto de línea partiría la cuenta en dos
    return 0 < len(nombre) <= 80 and ":" not in nombre and nombre.isprintable()


# ---------- Ficheros de datos ----------

def leer_lineas(ruta):
    """Devuelve las líneas del fichero partidas por ":" (lista vacía si aún no existe)."""
    try:
        with open(ruta, encoding="utf-8") as fichero:
            return [linea.rstrip("\n").split(":") for linea in fichero if linea.strip()]
    except FileNotFoundError:
        return []


def anadir_linea(ruta, campos):
    with open(ruta, "a", encoding="utf-8") as fichero:
        fichero.write(":".join(campos) + "\n")


def buscar_cuenta(correo):
    for cuenta in leer_lineas(CUENTAS):
        if cuenta[0] == correo:
            return cuenta
    return None


def dominio_ocupado(dominio):
    return (any(c[4] == dominio for c in leer_lineas(CUENTAS))
            or any(c[0] == dominio for c in leer_lineas(CLIENTES)))


def bloqueo():
    """Cierre exclusivo mientras se escribe: dos peticiones a la vez no se pisan los ficheros."""
    fichero = open(CARPETA + "/.bloqueo", "w")
    fcntl.flock(fichero, fcntl.LOCK_EX)
    return fichero   # se libera al cerrarlo (al salir del "with")


# ---------- Cuentas ----------

def crear_cuenta(datos):
    """Valida el formulario de contratación y guarda la cuenta. Devuelve la lista de errores."""
    nombre = datos.get("nombre", "").strip()
    correo = datos.get("email", "").strip().lower()
    clave = datos.get("clave", "")
    dominio = datos.get("dominio", "").strip().lower()
    plan = datos.get("plan", "")
    meses = datos.get("meses", "")

    errores = []
    if not validar_nombre(nombre):
        errores.append("Escribe tu nombre (máximo 80 caracteres, sin «:»).")
    if not validar_correo(correo):
        errores.append("El correo electrónico no es válido.")
    if not validar_clave(clave):
        errores.append("La contraseña debe tener al menos 8 caracteres, con mayúsculas, minúsculas y números.")
    if not validar_dominio(dominio):
        errores.append("El dominio solo puede tener minúsculas, números y guiones (sin guion al principio ni al final).")
    if plan not in PLANES:
        errores.append("Elige uno de los tres planes.")
    if meses not in MESES:
        errores.append("Elige una duración de la lista.")
    if datos.get("condiciones") != "si":
        errores.append("Tienes que aceptar las condiciones del servicio.")
    if errores:
        return errores

    dominio = dominio + ".tfc"
    if buscar_cuenta(correo):
        return [f'Ya existe una cuenta con ese correo. <a href="{ENTRAR}">Entra en tu cuenta</a>.']
    if dominio_ocupado(dominio):
        return [f"El dominio {dominio} ya está ocupado. Elige otro."]

    sal = secrets.token_bytes(16)
    anadir_linea(CUENTAS, [correo, sal.hex(), hash_clave(clave, sal), nombre,
                           dominio, plan, meses, time.strftime("%d-%m-%Y")])
    return []


# ---------- Sesiones ----------

def sesiones_vigentes():
    ahora = time.time()
    return [s for s in leer_lineas(SESIONES) if len(s) == 3 and int(s[2]) > ahora]


def guardar_sesiones(sesiones):
    # Se escribe en un temporal y se cambia de nombre: nunca queda un fichero a medias
    with open(SESIONES + ".tmp", "w", encoding="utf-8") as fichero:
        for sesion in sesiones:
            fichero.write(":".join(sesion) + "\n")
    os.replace(SESIONES + ".tmp", SESIONES)


def crear_sesion(correo):
    """Guarda una sesión nueva (y de paso borra las caducadas). Devuelve su token."""
    token = secrets.token_hex(32)   # 256 bits aleatorios: imposible de adivinar
    caducidad = str(int(time.time()) + DURACION_SESION)
    guardar_sesiones(sesiones_vigentes() + [[token, correo, caducidad]])
    return token


def correo_de_sesion(token):
    for sesion in sesiones_vigentes():
        if token and hmac.compare_digest(sesion[0], token):
            return sesion[1]
    return None


def cerrar_sesion(token):
    guardar_sesiones([s for s in sesiones_vigentes() if s[0] != token])


# ---------- HTTP ----------

def token_de_cookie():
    try:
        galletas = SimpleCookie(os.environ.get("HTTP_COOKIE", ""))
    except CookieError:
        return ""
    token = galletas["sesion"].value if "sesion" in galletas else ""
    return token if re.fullmatch(r"[0-9a-f]{64}", token) else ""


def cookie_sesion(token, segundos):
    # HttpOnly: JavaScript no puede leerla · SameSite=Lax: otras webs no pueden usarla en un POST
    return f"Set-Cookie: sesion={token}; Path=/; Max-Age={segundos}; HttpOnly; SameSite=Lax"


def leer_formulario():
    longitud = int(os.environ.get("CONTENT_LENGTH") or 0)
    cuerpo = sys.stdin.buffer.read(min(longitud, 20000)).decode("utf-8", "replace")
    return {clave: valores[0] for clave, valores in parse_qs(cuerpo).items()}


def responder(cuerpo, estado="200 OK", cabeceras=()):
    lineas = [f"Status: {estado}", "Content-Type: text/html; charset=utf-8",
              "Cache-Control: no-store", *cabeceras]
    sys.stdout.buffer.write(("\r\n".join(lineas) + "\r\n\r\n" + cuerpo).encode("utf-8"))


def redirigir(ruta, cabeceras=()):
    url = "http://" + os.environ.get("HTTP_HOST", "localhost") + ruta
    responder("", "303 See Other", (f"Location: {url}", *cabeceras))


# ---------- Páginas ----------

def pagina(titulo, contenido, subtitulo=""):
    """Página completa con la cabecera, el menú y el pie de la web de Dominia."""
    return f"""<!DOCTYPE html>
<!-- Proyecto Intermodular - Dominia | CC BY-NC-SA 4.0 | Diego Borgia, Thirza Pardo Figueroa, Salvador Cutillas -->
<html lang="es">
<head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="robots" content="noindex" />
    <title>{titulo} - Dominia</title>
    <link rel="stylesheet" href="/css/estilos.css" />
    <link rel="icon" href="/img/logo.svg" type="image/svg+xml" />
</head>
<body id="arriba">

    <header id="cabecera">
        <div class="container">
            <a class="logo" href="/index.html"><img src="/img/logo.svg" alt="" width="37" height="37" />Dominia</a>
            <nav id="menu">
                <a href="/index.html">Inicio</a>
                <a href="/planes.html">Planes</a>
                <a href="/faq.html">Ayuda</a>
                <a href="/mapa.html">Mapa del sitio</a>
                <a class="activo" href="{PANEL}">Mi cuenta</a>
                <a class="boton boton-pequeno" href="/contratar.html">Contratar</a>
            </nav>
        </div>
    </header>

    <main>
        <section class="cabecera-pagina">
            <div class="container">
                <p class="migas"><a href="/index.html">Inicio</a> / Mi cuenta</p>
                <h1>{titulo}</h1>
                <p>{subtitulo}</p>
            </div>
        </section>
        <section class="seccion">
            <div class="container">
{contenido}
            </div>
        </section>
    </main>

    <footer id="pie">
        <div class="container">
            <p class="pie-legal">&copy; 2026 Dominia &middot; Proyecto Intermodular de Diego Borgia, Thirza Pardo Figueroa y Salvador Cutillas
               &middot; Licencia <a href="https://creativecommons.org/licenses/by-nc-sa/4.0/deed.es" target="_blank">CC BY-NC-SA 4.0</a>
               &middot; <a href="/mapa.html">Mapa del sitio</a></p>
        </div>
    </footer>

</body>
</html>
"""


def pagina_entrar(error="", correo=""):
    aviso = f'<div class="aviso">{error}</div>' if error else ""
    return pagina("Entrar en mi cuenta", f"""
                <form class="tarjeta acceso" action="{ENTRAR}" method="post">
                    {aviso}
                    <div class="campo">
                        <label for="correo">Correo electrónico</label>
                        <input type="email" id="correo" name="correo" required autofocus autocomplete="email"
                               value="{html.escape(correo)}" placeholder="lola@ejemplo.com" />
                    </div>
                    <div class="campo">
                        <label for="clave">Contraseña</label>
                        <input type="password" id="clave" name="clave" required autocomplete="current-password" />
                    </div>
                    <input class="boton ancho-completo" type="submit" value="Entrar" />
                    <p class="nota centrado separado">¿Aún no tienes cuenta? <a href="/contratar.html">Contrata un plan</a></p>
                </form>""", "Consulta el estado de tu web y los datos de tu plan.")


def pagina_errores(errores):
    lista = "".join(f"<li>{e}</li>" for e in errores)
    return pagina("Revisa tus datos", f"""
                <div class="tarjeta acceso">
                    <div class="aviso">No hemos podido crear tu cuenta:<ul>{lista}</ul></div>
                    <a class="boton ancho-completo" href="/contratar.html" onclick="history.back(); return false;">Volver al formulario</a>
                </div>""", "Corrige lo que se indica y vuelve a enviar el formulario.")


def pagina_panel(cuenta):
    _, _, _, nombre, dominio, plan, meses, fecha = cuenta
    # El estado lo decide el administrador: si el dominio ya está en clientes.txt, se dio de alta
    cliente = next((c for c in leer_lineas(CLIENTES) if c[0] == dominio), None)
    estado = cliente[4] if cliente and len(cliente) >= 5 else "pendiente"
    if cliente:
        plan = cliente[2]

    match estado:
        case "activo":
            etiqueta, explicacion = "Publicada", f"Tu web está en Internet. Súbela por SFTP a <code>sftp://www.{dominio}</code>."
        case "suspendido":
            etiqueta, explicacion = "Suspendida", 'Tu web muestra un aviso de servicio suspendido. Escríbenos a <a href="mailto:soporte@dominia.tfc">soporte@dominia.tfc</a>.'
        case _:
            estado = "pendiente"
            etiqueta, explicacion = "En preparación", "Estamos preparando tu espacio. En menos de 24 horas recibirás por correo los datos de acceso por SFTP."

    texto_meses = "1 mes" if meses == "1" else f"{meses} meses"
    return pagina(f"Hola, {html.escape(nombre)}", f"""
                <div class="rejilla panel">
                    <article class="tarjeta">
                        <span class="icono"><img src="/img/iconos/dominio.svg" alt="" width="24" height="24" /></span>
                        <h2>Tu web</h2>
                        <p class="dato">www.{html.escape(dominio)}</p>
                        <p><span class="estado estado-{estado}">{etiqueta}</span></p>
                        <p>{explicacion}</p>
                    </article>
                    <article class="tarjeta">
                        <span class="icono"><img src="/img/iconos/copias.svg" alt="" width="24" height="24" /></span>
                        <h2>Tu plan</h2>
                        <p class="dato">{PLANES.get(plan, html.escape(plan))}</p>
                        <p>Contratado el {html.escape(fecha)} por {texto_meses}.</p>
                        <p><a href="/planes.html">Ver o cambiar de plan</a></p>
                    </article>
                    <article class="tarjeta">
                        <span class="icono"><img src="/img/iconos/seguridad.svg" alt="" width="24" height="24" /></span>
                        <h2>Tu cuenta</h2>
                        <p class="dato">{html.escape(cuenta[0])}</p>
                        <p>Tu contraseña se guarda como hash (scrypt con sal): ni siquiera nosotros podemos verla.</p>
                        <form action="/cgi-bin/cuenta.py?accion=salir" method="post">
                            <input class="boton boton-gris" type="submit" value="Cerrar sesión" />
                        </form>
                    </article>
                </div>""", "Aquí tienes el estado de tu web y los datos de tu plan.")


# ---------- Acciones ----------

def accion_registro(datos):
    errores = crear_cuenta(datos)
    if errores:
        responder(pagina_errores(errores), "400 Bad Request")
        return
    token = crear_sesion(datos["email"].strip().lower())
    redirigir("/gracias.html", [cookie_sesion(token, DURACION_SESION)])


def accion_entrar(datos):
    correo = datos.get("correo", "").strip().lower()
    cuenta = buscar_cuenta(correo)
    if cuenta and comprobar_clave(datos.get("clave", ""), cuenta[1], cuenta[2]):
        redirigir(PANEL, [cookie_sesion(crear_sesion(correo), DURACION_SESION)])
    else:
        # El mismo mensaje en los dos casos: no se revela qué correos tienen cuenta
        responder(pagina_entrar("Correo o contraseña incorrectos.", correo))


def accion_panel():
    correo = correo_de_sesion(token_de_cookie())
    cuenta = buscar_cuenta(correo) if correo else None
    if cuenta:
        responder(pagina_panel(cuenta))
    else:
        redirigir(ENTRAR)


def accion_salir():
    token = token_de_cookie()
    if token:
        cerrar_sesion(token)
    redirigir("/index.html", [cookie_sesion("", 0)])


def principal():
    os.umask(0o077)   # los ficheros nuevos solo los puede leer su dueño (www-data)
    metodo = os.environ.get("REQUEST_METHOD", "GET")
    accion = parse_qs(os.environ.get("QUERY_STRING", "")).get("accion", ["panel"])[0]

    if metodo != "POST":
        match accion:
            case "entrar":
                responder(pagina_entrar())
            case _:
                accion_panel()
        return

    datos = leer_formulario()
    with bloqueo():
        match accion:
            case "registro":
                accion_registro(datos)
            case "entrar":
                accion_entrar(datos)
            case "salir":
                accion_salir()
            case _:
                redirigir(PANEL)


# ---------- Pruebas (python3 cuenta.py --prueba) ----------

def pruebas():
    import tempfile
    global CARPETA, CUENTAS, SESIONES, CLIENTES
    CARPETA = tempfile.mkdtemp()
    CUENTAS, SESIONES, CLIENTES = CARPETA + "/c.txt", CARPETA + "/s.txt", CARPETA + "/clientes.txt"
    anadir_linea(CLIENTES, ["ocupado.tfc", "ocupado", "pro", "01-12-2026", "activo"])

    sal = secrets.token_bytes(16)
    h = hash_clave("Buena1234", sal)
    assert comprobar_clave("Buena1234", sal.hex(), h)
    assert not comprobar_clave("buena1234", sal.hex(), h)
    assert hash_clave("Buena1234", secrets.token_bytes(16)) != h, "otra sal da otro hash"

    assert validar_clave("Buena1234") and not validar_clave("Corta1") and not validar_clave("sinmayus123")
    assert validar_correo("lola@ejemplo.com") and not validar_correo("lola@") and not validar_correo("a:b@c.com")
    assert validar_dominio("panaderia-lola") and not validar_dominio("-mal") and not validar_dominio("Mayus")
    assert validar_nombre("Lola García") and not validar_nombre("Lola:x") and not validar_nombre("a\nb")

    datos = {"nombre": "Lola García", "email": "Lola@Ejemplo.com", "clave": "Buena1234",
             "dominio": "panaderia-lola", "plan": "pro", "meses": "12", "condiciones": "si"}
    assert crear_cuenta(datos) == []
    guardada = open(CUENTAS, encoding="utf-8").read()
    assert "Buena1234" not in guardada and guardada.startswith("lola@ejemplo.com:"), "sin contraseña en claro"
    assert "correo" in crear_cuenta(datos)[0], "correo repetido"
    assert "ocupado" in crear_cuenta(dict(datos, email="otra@ejemplo.com"))[0], "dominio de otra cuenta"
    assert "ocupado" in crear_cuenta(dict(datos, email="otra@ejemplo.com", dominio="ocupado"))[0], "dominio de cliente"
    assert len(crear_cuenta(dict(datos, email="x", clave="corta", condiciones=""))) == 3

    token = crear_sesion("lola@ejemplo.com")
    assert correo_de_sesion(token) == "lola@ejemplo.com" and correo_de_sesion("0" * 64) is None
    anadir_linea(SESIONES, ["f" * 64, "vieja@ejemplo.com", "1"])   # caducada en 1970
    assert correo_de_sesion("f" * 64) is None
    cerrar_sesion(token)
    assert correo_de_sesion(token) is None
    assert "Publicada" in pagina_panel(["x@y.com", "", "", "<b>Lola</b>", "ocupado.tfc", "basico", "1", "01-12-2026"])
    assert "&lt;b&gt;Lola" in pagina_panel(["x@y.com", "", "", "<b>Lola</b>", "nuevo.tfc", "basico", "1", "01-12-2026"])
    print("Todas las pruebas de cuenta.py son correctas.")


if __name__ == "__main__":
    if sys.argv[1:] == ["--prueba"]:
        pruebas()
    else:
        principal()
