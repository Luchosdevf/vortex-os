.pragma library

// Qué imagen pedida por otro programa (aviso, portada) se puede cargar directa en un Image. Lo de la red no:
// desde aquí no se puede saber a dónde apunta ni ponerle tope (las portadas de internet las baja art_fetch.sh,
// que sí). Tampoco los archivos que no lo son (/dev, /proc, /sys).
function segura(valor) {
    var s = String(valor || "");
    // Vortex: «image://icon/<lo que mandó el aviso>» pinta un cuadro magenta si no existe. Se devuelve lo de dentro
    // (una ruta o un nombre), que AppMatcher.icono() y un Image normal sí saben dejar en blanco.
    while (s.indexOf("image://icon/") === 0 && s.indexOf("?") === -1)
        s = s.substring(13);
    if (s.indexOf("image://") === 0)
        return s;
    var ruta = s.indexOf("file://") === 0 ? s.substring(7) : s;
    if (ruta === s && /^[A-Za-z][A-Za-z0-9+.-]*:/.test(s))
        return "";
    return /^\/+(dev|proc|sys)(\/|$)/.test(ruta) || /(^|\/)\.\.(\/|$)/.test(ruta) ? "" : s;
}
