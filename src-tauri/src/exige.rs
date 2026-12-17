// Lo que cada jar dice de sí mismo: qué mods da (su id y los que trae adentro) y cuáles exige para arrancar.
// Modrinth a veces no lo anota (tectonic no dice que pide lithostitched), pero al probar los jars ya están bajados.
use serde_json::Value;
use std::collections::HashSet;
use std::io::{Read, Seek};
use std::path::Path;

#[derive(Default, Clone)]
pub struct Exige {
    pub da: HashSet<String>,
    pub pide: Vec<String>,
    // el modLoader que no es java (kotlinforforge): lo exige aunque venga en un jar de adentro
    lenguaje: Vec<String>,
}

pub fn de_jar(ruta: &Path, cargador: &str) -> Exige {
    let mut x = Exige::default();
    if let Ok(f) = std::fs::File::open(ruta) {
        if let Ok(mut z) = zip::ZipArchive::new(f) {
            leer(&mut z, &mut x, cargador, 0);
        }
    }
    x
}

fn texto<R: Read + Seek>(z: &mut zip::ZipArchive<R>, nombre: &str) -> Option<String> {
    let mut f = z.by_name(nombre).ok()?;
    let mut s = String::new();
    f.read_to_string(&mut s).ok()?;
    Some(s.trim_start_matches('\u{feff}').to_string())
}

fn leer<R: Read + Seek>(z: &mut zip::ZipArchive<R>, x: &mut Exige, cargador: &str, hondo: u8) {
    // los de adentro (jar-in-jar) solo cuentan por lo que dan: lo que piden lo resuelve el mod que los trae
    let mut propio = Exige::default();
    // un jar para varios cargadores trae los datos de cada uno: solo valen los del cargador del pack
    // (el neoforge.mods.toml de un jar pide cosas que en Forge no hacen falta)
    let archivos: &[&str] = match cargador {
        "forge" => &["META-INF/mods.toml"],
        "neoforge" => &["META-INF/neoforge.mods.toml", "META-INF/mods.toml"],
        "quilt" => &["quilt.mod.json", "fabric.mod.json"],
        _ => &["fabric.mod.json"],
    };
    if let Some(a) = archivos.iter().find(|a| z.index_for_name(a).is_some()) {
        if let Some(s) = texto(z, a) {
            if a.ends_with(".toml") {
                de_toml(&s, &mut propio);
            } else {
                de_json(&s, &mut propio);
            }
        }
    }
    x.da.extend(propio.da);
    x.pide.extend(propio.lenguaje);
    if hondo == 0 {
        x.pide.extend(propio.pide);
    }
    if hondo >= 2 {
        return;
    }
    let adentro: Vec<String> = z.file_names().filter(|n| n.starts_with("META-INF/") && n.ends_with(".jar")).map(String::from).collect();
    for n in adentro {
        let Ok(mut f) = z.by_name(&n) else { continue };
        if f.size() > 64 << 20 {
            continue;
        }
        let mut v = vec![];
        if f.read_to_end(&mut v).is_err() {
            continue;
        }
        drop(f);
        if let Ok(mut z2) = zip::ZipArchive::new(std::io::Cursor::new(v)) {
            leer(&mut z2, x, cargador, hondo + 1);
        }
    }
}

/// El valor de una línea `clave = "valor"` (sin el comentario del final).
fn valor(l: &str) -> Option<(String, String)> {
    let (k, r) = l.split_once('=')?;
    let r = r.trim();
    let v = match r.chars().next()? {
        q @ ('"' | '\'') => r[1..].split(q).next()?.to_string(),
        _ => r.split(|c: char| c == '#' || c.is_whitespace()).next()?.to_string(),
    };
    Some((k.trim().to_lowercase(), v))
}

fn de_toml(t: &str, x: &mut Exige) {
    let mut cab = String::new();
    let mut campos: Vec<(String, String)> = vec![];
    let cerrar = |cab: &str, campos: &mut Vec<(String, String)>, x: &mut Exige| {
        let get = |k: &str| campos.iter().find(|(a, _)| a == k).map(|(_, v)| v.as_str());
        // modLoader = "kotlinforforge": el cargador de lenguaje es otro mod, aunque no figure en [[dependencies]]
        if cab.is_empty() {
            if let Some(l) = get("modloader").map(|s| s.to_lowercase()) {
                if !de_base(&l) {
                    x.lenguaje.push(l);
                }
            }
        }
        if let Some(id) = get("modid").map(|s| s.to_lowercase()) {
            if cab == "[[mods]]" {
                x.da.insert(id);
            } else if cab.starts_with("[[dependencies.") {
                // Forge: mandatory=true; NeoForge: type="required"
                let obligatorio = get("mandatory") == Some("true") || get("type").is_some_and(|v| v.eq_ignore_ascii_case("required"));
                let solo_server = get("side").is_some_and(|v| v.eq_ignore_ascii_case("server"));
                if obligatorio && !solo_server {
                    x.pide.push(id);
                }
            }
        }
        campos.clear();
    };
    for l in t.lines() {
        let l = l.trim();
        if l.starts_with('[') {
            cerrar(&cab, &mut campos, x);
            cab = l.split('#').next().unwrap_or("").trim().to_string();
        } else if !l.starts_with('#') {
            if let Some(kv) = valor(l) {
                campos.push(kv);
            }
        }
    }
    cerrar(&cab, &mut campos, x);
}

fn de_json(t: &str, x: &mut Exige) {
    let Ok(v) = serde_json::from_str::<Value>(t) else { return };
    let id_de = |p: &Value| p.as_str().or(p["id"].as_str()).map(str::to_lowercase);
    if let Some(id) = v["id"].as_str() {
        x.da.insert(id.to_lowercase());
        x.da.extend(v["provides"].as_array().into_iter().flatten().filter_map(id_de));
        if let Some(d) = v["depends"].as_object() {
            x.pide.extend(d.keys().map(|k| k.to_lowercase()));
        }
    }
    let q = &v["quilt_loader"];
    if let Some(id) = q["id"].as_str() {
        x.da.insert(id.to_lowercase());
        x.da.extend(q["provides"].as_array().into_iter().flatten().filter_map(id_de));
        for d in q["depends"].as_array().into_iter().flatten() {
            if d["optional"].as_bool() != Some(true) {
                x.pide.extend(id_de(d));
            }
        }
    }
}

/// Lo que da el juego mismo o el cargador: nunca hay que buscarlo.
pub fn de_base(id: &str) -> bool {
    matches!(id, "minecraft" | "forge" | "neoforge" | "fml" | "javafml" | "lowcodefml" | "mclanguage" | "java" | "fabricloader" | "fabric-loader" | "quilt_loader" | "quilt_base")
}
