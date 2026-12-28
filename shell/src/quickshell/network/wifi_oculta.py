"""Entra a una red Wi-Fi oculta (la que no anuncia su nombre) pidiéndoselo a NetworkManager.

Lee por la entrada estándar una línea JSON {"ssid": ..., "password": ...} (sin contraseña, red abierta).
Sale con 0 si conectó, 4 si la contraseña no es (el 2 lo usa Python cuando ni arranca), 3 si no aparece ninguna red con ese nombre y 1 por lo demás.
Si no conecta, borra el perfil que creó.
"""

import json
import sys
import time

from jeepney import DBusAddress, MatchRule, Properties, message_bus, new_method_call
from jeepney.io.blocking import open_dbus_connection
from jeepney.wrappers import unwrap_msg

NM = "org.freedesktop.NetworkManager"
RAIZ = "/org/freedesktop/NetworkManager"
ESPERA_S = 45
BUSQUEDA_S = 5
PSK, SAE = 0x100, 0x400  # NM80211ApSecurityFlags


def main():
    pedido = json.loads(sys.stdin.readline())
    nombre, clave = pedido["ssid"], pedido.get("password", "")
    bus = open_dbus_connection(bus="SYSTEM")

    def llamar(ruta, interfaz, metodo, firma=None, args=()):
        destino = DBusAddress(ruta, bus_name=NM, interface=interfaz)
        return unwrap_msg(bus.send_and_get_reply(new_method_call(destino, metodo, firma, args), timeout=20))

    def propiedad(ruta, interfaz, prop):
        destino = DBusAddress(ruta, bus_name=NM, interface=interfaz)
        return unwrap_msg(bus.send_and_get_reply(Properties(destino).get(prop), timeout=20))[0][1]

    wifi = next((d for d in llamar(RAIZ, NM, "GetDevices")[0] if propiedad(d, NM + ".Device", "DeviceType") == 2), None)
    if wifi is None:
        return 1
    def intentar(key_mgmt):
        """Resultado y perfil creado."""
        perfil = {
            "connection": {"id": ("s", nombre), "type": ("s", "802-11-wireless")},
            "802-11-wireless": {"ssid": ("ay", nombre.encode()), "hidden": ("b", True)},
        }
        if clave:
            perfil["802-11-wireless-security"] = {"key-mgmt": ("s", key_mgmt), "psk": ("s", clave)}

        # Antes de pedir la conexión, para no perderse el resultado.
        regla = MatchRule(type="signal", interface=NM + ".Device", member="StateChanged", path=wifi)
        unwrap_msg(bus.send_and_get_reply(message_bus.AddMatch(regla)))
        with bus.filter(regla, bufsize=50) as cola:
            conexion = llamar(RAIZ, NM, "AddAndActivateConnection", "a{sa{sv}}oo", (perfil, wifi, "/"))[0]
            fin = time.monotonic() + ESPERA_S
            resultado = 1
            preparando = False
            while time.monotonic() < fin:
                try:
                    estado, _, motivo = bus.recv_until_filtered(cola, timeout=max(0.1, fin - time.monotonic())).body
                except TimeoutError:
                    break
                if estado == 40:  # lo de antes (cortar la red en la que estabas) ya pasó
                    preparando = True
                elif estado == 100 and preparando:
                    return 0, conexion
                elif estado == 120:
                    resultado = 4 if clave and motivo in (7, 8, 9, 10, 11) else 3 if motivo == 53 else 1
                    break
        return resultado, conexion

    def solo_wpa3():
        """La red solo admite SAE. Una oculta no está en la lista hasta que se busca por su nombre."""
        def buscar():
            for ap in llamar(wifi, NM + ".Device.Wireless", "GetAllAccessPoints")[0]:
                try:
                    if bytes(propiedad(ap, NM + ".AccessPoint", "Ssid")) == nombre.encode():
                        return propiedad(ap, NM + ".AccessPoint", "RsnFlags")
                except Exception:  # se fue de la lista mientras se miraba
                    pass
            return None

        rsn = buscar()
        if rsn is None:
            try:
                llamar(wifi, NM + ".Device.Wireless", "RequestScan", "a{sv}", ({"ssids": ("aay", [nombre.encode()])},))
            except Exception:  # ya estaba buscando, o no hay permiso
                pass
            fin = time.monotonic() + BUSQUEDA_S
            while rsn is None and time.monotonic() < fin:
                time.sleep(0.5)
                rsn = buscar()
        return rsn is not None and bool(rsn & SAE) and not rsn & PSK

    def borrar(conexion):
        llamar(conexion, NM + ".Settings.Connection", "Delete")

    resultado, conexion = intentar("wpa-psk")
    if resultado and clave and solo_wpa3():
        borrar(conexion)
        resultado, conexion = intentar("sae")
    if resultado:
        borrar(conexion)
    return resultado


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # sin NetworkManager, sin permiso o un nombre que no admite
        print(f"wifi_oculta: {e}", file=sys.stderr)
        sys.exit(1)
