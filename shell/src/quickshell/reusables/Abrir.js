// Abrir apps desde el shell sin pasarles lo que es solo del shell (hyprland.lua lo pone al arrancarlo y los
// hijos lo heredan): el ajuste de memoria, los portales apagados, el dibujo en un hilo y, con NVIDIA, la
// sincronización explícita apagada. Quien lo importe tiene que importar también Quickshell e Quickshell.Io.
var SOLO_DEL_SHELL = {
    MALLOC_CONF: null, QT_NO_XDG_DESKTOP_PORTAL: null, __NV_DISABLE_EXPLICIT_SYNC: null,
    QSG_RENDER_LOOP: null, QT_LOGGING_RULES: null
};

// «orden» es una lista de argumentos.
function orden(qs, argumentos, carpeta) {
    let c = [];
    for (let i = 0; i < argumentos.length; i++) c.push(argumentos[i]);
    qs.execDetached({ command: c, environment: SOLO_DEL_SHELL, workingDirectory: carpeta || qs.env("HOME") });
}

// Como entry.execute() de una entrada .desktop.
function entrada(qs, entry) {
    orden(qs, entry.command, entry.workingDirectory);
}
