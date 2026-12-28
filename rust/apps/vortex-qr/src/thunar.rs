//! «Pasar al cel» en el clic derecho de Thunar.

use std::path::Path;

const ACCION: &str = "<action>
	<icon>phone</icon>
	<name>Pasar al cel</name>
	<submenu></submenu>
	<unique-id>vortex-qr</unique-id>
	<command>vortex-qr %F</command>
	<description>Lo bajas en tu cel escaneando un QR, por tu wifi (Vortexine's)</description>
	<range></range>
	<patterns>*</patterns>
	<directories/>
	<audio-files/>
	<image-files/>
	<other-files/>
	<text-files/>
	<video-files/>
</action>
";
const VACIO: &str = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<actions>\n</actions>\n";

/// Agrega la acción a uca.xml sin tocar las que ya tengas.
pub fn accion(uca: &Path) -> std::io::Result<()> {
    let xml = match std::fs::read(uca) {
        Ok(b) => String::from_utf8(b).map_err(|_| std::io::Error::other("uca.xml no es UTF-8"))?,
        Err(_) => VACIO.into(),
    };
    let Some(i) = xml.rfind("</actions>") else {
        return Ok(()); // no es un uca.xml que entendamos: mejor no tocarlo
    };
    if xml.contains("<unique-id>vortex-qr</unique-id>") {
        return Ok(());
    }
    if let Some(d) = uca.parent() {
        std::fs::create_dir_all(d)?;
    }
    vortex_core::config::escribir_seguro(uca, format!("{}{ACCION}{}", &xml[..i], &xml[i..]))
}

#[cfg(test)]
mod pruebas {
    use super::*;

    /// Se reemplaza entero: escribir encima, con el disco lleno, dejaba tus acciones a medias.
    #[test]
    fn no_escribe_encima_del_tuyo() {
        let t = tempfile::tempdir().unwrap();
        let (uca, otro) = (t.path().join("uca.xml"), t.path().join("el de antes"));
        let antes = "<actions><action><unique-id>mia</unique-id></action></actions>";
        std::fs::write(&uca, antes).unwrap();
        std::fs::hard_link(&uca, &otro).unwrap();
        accion(&uca).unwrap();
        assert!(std::fs::read_to_string(&uca).unwrap().contains("vortex-qr"));
        assert_eq!(std::fs::read_to_string(&otro).unwrap(), antes);
    }
}
