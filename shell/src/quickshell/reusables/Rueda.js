.pragma library

// ¿«cosa» está en una página que se desplaza? Entonces la rueda es de la página: una barra o un número que quede
// bajo el puntero al bajar no debe cambiar solo (la escala de la interfaz saltaba de 1.0 a 0.5).
function esDeLaPagina(cosa) {
    for (var p = cosa.parent; p; p = p.parent)
        if (p.flickableDirection !== undefined && p.contentHeight > p.height + 1)
            return true;
    return false;
}
