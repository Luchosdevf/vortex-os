//! Con procesos del sistema se pide permiso (pkexec): una sola vez por cada cosa que pides.

use std::os::unix::fs::PermissionsExt;
use std::process::Command;
use vortex_task_manager::{acciones, sys};

#[test]
fn finalizar_uno_del_sistema_pide_la_clave_una_vez() {
    // Como root no se pide nada (y esto terminaría al proceso 1): solo corre como persona.
    if sys::uid() == 0 {
        return;
    }
    if std::env::var_os("VORTEX_TM_HIJO").is_some() {
        assert_eq!(acciones::terminar(&[1], false), None);
        return;
    }
    // Otra copia de esta prueba, con un pkexec de mentira que solo anota lo que le piden.
    let t = std::env::temp_dir().join(format!("vortex-tm-permiso-{}", std::process::id()));
    std::fs::create_dir_all(&t).unwrap();
    let pkexec = t.join("pkexec");
    let pedidos = t.join("pedidos");
    std::fs::write(
        &pkexec,
        format!("#!/bin/sh\necho \"$*\" >>'{}'\n", pedidos.display()),
    )
    .unwrap();
    std::fs::set_permissions(&pkexec, std::fs::Permissions::from_mode(0o755)).unwrap();
    let bien = Command::new(std::env::current_exe().unwrap())
        .args(["--exact", "finalizar_uno_del_sistema_pide_la_clave_una_vez"])
        .env("PATH", &t)
        .env("VORTEX_TM_HIJO", "1")
        .status()
        .unwrap()
        .success();
    let dicho = std::fs::read_to_string(pedidos).unwrap_or_default();
    let _ = std::fs::remove_dir_all(&t);
    assert!(bien);
    assert_eq!(dicho, "kill -TERM 1\n");
}
