.pragma library
// Las carpetas del usuario con su nombre de verdad («Descargas», «Imágenes»…): las dice
// ~/.config/user-dirs.dirs. Sin archivo, sin esa línea o si apunta a la casa, la de siempre en inglés.
// Sin nada de QML, para probarlo con node (pruebas/carpetas-usuario.sh).
function ruta(texto, clave, porDefecto, casa) {
    var m = String(texto || "").match(new RegExp('^XDG_' + clave + '_DIR="(.*)"', "m"));
    var dir = m ? m[1].replace("$HOME", function () { return casa; }).replace(/\/+$/, "") : "";
    return dir === "" || dir === casa ? casa + "/" + porDefecto : dir;
}
