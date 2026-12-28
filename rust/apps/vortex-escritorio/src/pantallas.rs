//! `vortex-pantallas`: cada monitor, en su resolución nativa, a su frecuencia más alta (144, 165, 200, 240 Hz…).
//! Hyprland con `mode = "preferred"` usa el modo que la pantalla dice preferir, que en muchos monitores rápidos es
//! 60 Hz. Lo corre `hyprland.lua` al entrar y cada vez que se conecta un monitor.
//!
//! ```text
//! vortex-pantallas            ajusta todos los monitores
//! vortex-pantallas --probar   solo dice qué modo pondría a cada uno (no cambia nada)
//! ```
//!
//! También repone la escala elegida en Ajustes → Pantalla (cada recarga y cada arranque la dejan en 1) y recorre
//! las pantallas de la derecha o de abajo lo que cambie de tamaño la que se escaló.
//!
//! No toca nada si el usuario puso sus propios monitores en `~/.config/vortex/hypr-mio.lua` (una línea
//! `hl.monitor`), los cambió desde Ajustes → Pantalla o los trajo de otro escritorio (`hypr-comunes.lua`): ahí
//! manda lo suyo.

use std::fs;
use std::path::Path;

use serde::Deserialize;
use serde_json::Value;
use serde_json::value::RawValue;

use crate::decir;
use crate::estilos::Rutas;
use crate::hypr::hyprctl;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Monitor<'a> {
    name: String,
    #[serde(default)]
    disabled: bool,
    width: u32,
    height: u32,
    refresh_rate: f64,
    /// Tal como la escribe Hyprland («1.00»).
    #[serde(borrow)]
    scale: &'a RawValue,
    available_modes: Vec<String>,
    x: Option<i32>,
    y: Option<i32>,
    /// Girada 90° o 270° si es impar.
    #[serde(default)]
    transform: u8,
}

/// El texto de los Hz de un modo «2560x1440@143.99Hz», si es de esta resolución.
fn hz_de(modo: &str, ancho: u32, alto: u32) -> Option<&str> {
    let (resolucion, hz) = modo.strip_suffix("Hz")?.split_once('@')?;
    let (w, h) = resolucion.split_once('x')?;
    (w.parse() == Ok(ancho) && h.parse() == Ok(alto) && solo_numero(hz)).then_some(hz)
}

fn solo_numero(t: &str) -> bool {
    !t.is_empty() && t.bytes().all(|b| b.is_ascii_digit() || b == b'.') && t.parse::<f64>().is_ok()
}

impl Monitor<'_> {
    /// Los Hz más altos en la resolución que tiene ahora. Hyprland arranca con la que la pantalla prefiere, que es la
    /// nativa; la más grande de la lista puede no serlo (una tele o una VM ofrecen 4K o 5K de más). Hasta 240 si los
    /// hay, para no forzar modos raros de 360/480 Hz.
    fn mejor_hz(&self) -> Option<&str> {
        let todos: Vec<(f64, &str)> = self
            .available_modes
            .iter()
            .filter_map(|m| hz_de(m, self.width, self.height))
            .filter_map(|t| Some((t.parse().ok()?, t)))
            .collect();
        let mayor = |tope: f64| {
            todos
                .iter()
                .filter(|(n, _)| *n <= tope)
                .max_by(|a, b| a.0.total_cmp(&b.0))
        };
        mayor(240.5).or_else(|| mayor(f64::INFINITY)).map(|(_, t)| *t)
    }

    /// Lo que ocupa en el escritorio con esa escala.
    fn tamano(&self, escala: f64) -> (i64, i64) {
        let (w, h) = (f64::from(self.width) / escala, f64::from(self.height) / escala);
        let (w, h) = (w.round() as i64, h.round() as i64);
        if self.transform % 2 == 1 { (h, w) } else { (w, h) }
    }

    /// Se queda en su lugar (más lo que se haya recorrido): con «auto» se iba al final de la fila.
    fn lugar(&self, (dx, dy): (i64, i64)) -> String {
        match (self.x, self.y) {
            (Some(x), Some(y)) => format!("{}x{}", i64::from(x) + dx, i64::from(y) + dy),
            _ => "auto".into(),
        }
    }

    /// Solo nombres de salida normales (DP-1, HDMI-A-1, eDP-1…): van dentro de un comando de Lua.
    fn es_normal(&self) -> bool {
        !self.name.is_empty()
            && self
                .name
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'-'))
            && solo_numero(self.scale.get())
    }
}

/// Una línea que empieza con `hl.monitor(`: el usuario puso ahí sus monitores.
fn trae_monitores(lua: &Path) -> bool {
    fs::read(lua).is_ok_and(|b| {
        String::from_utf8_lossy(&b).lines().any(|l| {
            l.trim_start()
                .strip_prefix("hl.monitor")
                .is_some_and(|r| r.trim_start().starts_with('('))
        })
    })
}

/// Si en Ajustes → Pantalla eligió una frecuencia (o modo, o resolución) para este monitor, se respeta.
fn lo_eligio(ajustes: &Value, monitor: &str) -> bool {
    let m = &ajustes["display"]["monitors"][monitor];
    ["framerate", "mode", "resolution"]
        .iter()
        .any(|k| !matches!(m[*k], Value::Null | Value::Bool(false)))
}

/// La escala que se eligió en Ajustes → Pantalla para este monitor.
fn escala_elegida(ajustes: &Value, monitor: &str) -> Option<f64> {
    ajustes["display"]["monitors"][monitor]["scale"]
        .as_f64()
        .filter(|e| (0.5..=4.0).contains(e))
}

pub fn principal(args: &[String]) -> i32 {
    let probar = args.first().is_some_and(|a| a == "--probar");
    let config = Rutas::del_entorno().config;
    if !probar
        && ["mio", "comunes"]
            .iter()
            .any(|n| trae_monitores(&config.join(format!("vortex/hypr-{n}.lua"))))
    {
        return 0;
    }
    let Some(json) = hyprctl(&["monitors", "all", "-j"]) else {
        return 0;
    };
    let ajustes: Value = fs::read(config.join("serpantinum/settings.json"))
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default();
    // Uno por uno: si de un monitor no se entiende algo, los demás se ajustan igual.
    let crudos: Vec<&RawValue> = serde_json::from_str(&json).unwrap_or_default();
    let monitores: Vec<Monitor> = crudos
        .iter()
        .filter_map(|c| serde_json::from_str::<Monitor>(c.get()).ok())
        .filter(|m| !m.disabled && m.es_normal())
        .collect();
    // La escala de cada uno: la elegida si no es la que ya tiene; si no, la de ahora.
    let escalas: Vec<(String, f64, f64)> = monitores
        .iter()
        .map(|m| {
            let ahora: f64 = m.scale.get().parse().unwrap_or(1.0);
            match escala_elegida(&ajustes, &m.name) {
                // Hyprland la dice con dos decimales.
                Some(e) if (e - ahora).abs() > 0.01 => (e.to_string(), ahora, e),
                _ => (m.scale.get().to_string(), ahora, ahora),
            }
        })
        .collect();
    for (i, m) in monitores.iter().enumerate() {
        let (escala, antes, despues) = (&escalas[i].0, escalas[i].1, escalas[i].2);
        let nombre = &m.name;
        // Lo que crecieron o encogieron los que están antes que este, a la izquierda o arriba.
        let mut corrido = (0, 0);
        for (j, o) in monitores.iter().enumerate() {
            let (Some(x), Some(y), Some(ox), Some(oy)) = (m.x, m.y, o.x, o.y) else {
                continue;
            };
            let (a, d) = (o.tamano(escalas[j].1), o.tamano(escalas[j].2));
            if i != j && i64::from(x) >= i64::from(ox) + a.0 {
                corrido.0 += d.0 - a.0;
            }
            if i != j && i64::from(y) >= i64::from(oy) + a.1 {
                corrido.1 += d.1 - a.1;
            }
        }
        let cambia = corrido != (0, 0) || (despues - antes).abs() > 0.01;
        let hz = m.mejor_hz();
        let ahora_mismo = |h: &str| h.parse::<f64>().is_ok_and(|h| (h - m.refresh_rate).abs() < 0.5);
        // Ya está en ese modo (con tolerancia de 0.5 Hz), o eligió él la frecuencia: no se cambia.
        let nuevo_hz = hz.filter(|h| !ahora_mismo(h) && !lo_eligio(&ajustes, nombre));
        if probar {
            if let Some(hz) = hz {
                decir(&format!(
                    "{nombre} → {}x{}@{hz} (escala {escala})\n",
                    m.width, m.height
                ));
            }
            continue;
        }
        if nuevo_hz.is_none() && !cambia {
            continue;
        }
        let actual = format!("{:.2}", m.refresh_rate);
        let hz = nuevo_hz.unwrap_or(&actual);
        let modo = format!("{}x{}@{hz}", m.width, m.height);
        let orden = format!(
            "hl.monitor({{ output = \"{nombre}\", mode = \"{modo}\", position = \"{}\", scale = {escala} }})",
            m.lugar(corrido)
        );
        if hyprctl(&["eval", &orden]).is_none() {
            eprintln!("vortex-pantallas: no pude poner {nombre} en {modo}");
        }
    }
    0
}

#[cfg(test)]
mod pruebas {
    use super::*;
    use serde_json::json;

    #[test]
    fn solo_los_modos_de_su_resolucion() {
        assert_eq!(hz_de("2560x1440@143.99Hz", 2560, 1440), Some("143.99"));
        for malo in [
            "2560x1440@143.99",
            "3840x2160@60.00Hz",
            "2560x1440@.Hz",
            "2560x1440@1;xHz",
            "raro",
        ] {
            assert_eq!(hz_de(malo, 2560, 1440), None, "{malo}");
        }
    }

    #[test]
    fn se_queda_en_su_lugar() {
        let base =
            r#""name":"DP-1","width":2560,"height":1440,"refreshRate":60.0,"scale":1.00,"availableModes":[]"#;
        let con = format!("{{{base},\"x\":-2560,\"y\":0}}");
        let sin = format!("{{{base}}}");
        assert_eq!(
            serde_json::from_str::<Monitor>(&con).unwrap().lugar((0, 0)),
            "-2560x0"
        );
        assert_eq!(
            serde_json::from_str::<Monitor>(&sin).unwrap().lugar((0, 0)),
            "auto"
        );
    }

    #[test]
    fn lo_elegido_en_ajustes() {
        let a = json!({"display": {"monitors": {"DP-1": {"mode": "x"}, "DP-2": {"framerate": false}}}});
        assert!(lo_eligio(&a, "DP-1"));
        assert!(!lo_eligio(&a, "DP-2") && !lo_eligio(&a, "DP-3") && !lo_eligio(&Value::Null, "DP-1"));
    }
}
