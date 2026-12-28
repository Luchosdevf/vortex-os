.pragma library

// Nombres que llegan de fuera (canciones, redes, dispositivos): en los rótulos de una línea los saltos de línea
// los deformaban y 5000 letras pesan para nada.
function unaLinea(s) {
    return String(s || "").replace(/[\s\u2028\u2029]+/g, " ").slice(0, 200);
}
