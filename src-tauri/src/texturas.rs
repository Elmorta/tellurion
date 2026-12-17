// Las texturas del bosque son las de Minecraft 1.21.1. Treehouse no las trae adentro: las saca del
// jar del juego que ya hay en la compu, y si no hay ninguno lo baja de Mojang una sola vez.
use crate::carpeta_datos;
use base64::Engine;
use std::collections::HashMap;
use std::io::Read;
use std::path::PathBuf;
use tauri::AppHandle;

fn candidatos() -> Vec<PathBuf> {
    let mut v = vec![carpeta_datos().join("juego").join("1.21.1.jar")];
    if let Ok(ad) = std::env::var("APPDATA") {
        if let Ok(rd) = std::fs::read_dir(&ad) {
            for e in rd.flatten() {
                if e.file_name().to_string_lossy().starts_with(".minecraft") {
                    v.push(e.path().join("versions").join("1.21.1").join("1.21.1.jar"));
                }
            }
        }
    }
    // en Linux el launcher oficial guarda en ~/.minecraft
    if let Ok(h) = std::env::var("HOME") {
        v.push(PathBuf::from(h).join(".minecraft").join("versions").join("1.21.1").join("1.21.1.jar"));
    }
    v
}

fn leer(jar: &PathBuf, mapa: &HashMap<String, String>) -> Option<HashMap<String, String>> {
    let f = std::fs::File::open(jar).ok()?;
    let mut z = zip::ZipArchive::new(f).ok()?;
    let mut r = HashMap::new();
    for (nombre, ruta) in mapa {
        let mut e = z.by_name(ruta).ok()?;
        let mut b = vec![];
        e.read_to_end(&mut b).ok()?;
        r.insert(nombre.clone(), format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(&b)));
    }
    Some(r)
}

#[tauri::command(async)]
pub fn texturas(app: AppHandle, mapa: HashMap<String, String>) -> Result<HashMap<String, String>, String> {
    crate::pantalla_lista();
    for j in candidatos() {
        if let Some(r) = leer(&j, &mapa) {
            return Ok(r);
        }
    }
    // una sola descarga a la vez: si la pantalla se recarga o tocan "Probar de nuevo" mientras baja,
    // la segunda espera a la primera y usa su jar (antes chocaban en el mismo .bajando y fallaba)
    static BAJANDO: std::sync::Mutex<()> = std::sync::Mutex::new(());
    let _g = BAJANDO.lock().unwrap_or_else(|e| e.into_inner());
    let destino = carpeta_datos().join("juego").join("1.21.1.jar");
    if let Some(r) = leer(&destino, &mapa) {
        return Ok(r);
    }
    let mut c = crate::so::ps();
    c.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"]).arg(crate::motor::carpeta_motor(&app).join("bajar-jar.ps1")).arg("-Destino").arg(&destino);
    let ok = crate::so::sin_ventana(&mut c).status().map(|s| s.success()).unwrap_or(false);
    if !ok {
        let lugar = if cfg!(tellurion) { "el taller" } else { "el bosque" };
        return Err(format!("No pude bajar Minecraft 1.21.1, que hace falta para dibujar {lugar}. ¿Hay internet?"));
    }
    leer(&destino, &mapa).ok_or_else(|| "El jar de Minecraft vino incompleto.".into())
}

// El taller del relojero se arma con los modelos y texturas de bloques del mismo jar (se leen en ejecución,
// no van en el repo). Se abre una sola vez y queda abierto; solo se puede leer adentro de assets/minecraft/.
static JAR: std::sync::Mutex<Option<zip::ZipArchive<std::fs::File>>> = std::sync::Mutex::new(None);

static CREATE: std::sync::Mutex<Option<zip::ZipArchive<std::fs::File>>> = std::sync::Mutex::new(None);
fn jar_create() -> Option<zip::ZipArchive<std::fs::File>> {
    let mut v: Vec<PathBuf> = vec![];
    let ad = std::env::var("APPDATA").ok()?;
    for e in std::fs::read_dir(&ad).ok()?.flatten() {
        if !e.file_name().to_string_lossy().starts_with(".minecraft") {
            continue;
        }
        if let Ok(md) = std::fs::read_dir(e.path().join("mods")) {
            for m in md.flatten() {
                let n = m.file_name().to_string_lossy().to_string();
                if n.starts_with("create-") && n.ends_with(".jar") {
                    v.push(m.path());
                }
            }
        }
    }
    v.sort();
    v.reverse(); // la versión más nueva primero
    v.into_iter().find_map(|j| {
        let z = zip::ZipArchive::new(std::fs::File::open(&j).ok()?).ok()?;
        z.index_for_name("assets/create/models/block/cogwheel.json").is_some().then_some(z)
    })
}

#[tauri::command(async)]
pub fn mc_leer(rutas: Vec<String>) -> Result<Vec<Option<String>>, String> {
    let mut g = JAR.lock().map_err(|_| "jar ocupado".to_string())?;
    if g.is_none() {
        for j in candidatos() {
            if let Some(z) = std::fs::File::open(&j).ok().and_then(|f| zip::ZipArchive::new(f).ok()) {
                if z.index_for_name("assets/minecraft/models/block/bricks.json").is_some() {
                    *g = Some(z);
                    break;
                }
            }
        }
    }
    let z = g.as_mut().ok_or_else(|| "No hay jar de Minecraft 1.21.1".to_string())?;
    // los engranajes del mod Create salen del jar que el usuario ya tiene en alguna instancia (no van en el repo)
    let mut gc = CREATE.lock().map_err(|_| "jar ocupado".to_string())?;
    if gc.is_none() && rutas.iter().any(|r| r.starts_with("assets/create/")) {
        *gc = jar_create();
    }
    Ok(rutas
        .iter()
        .map(|r| {
            if r.contains("..") {
                return None;
            }
            let z = if r.starts_with("assets/minecraft/") { &mut *z } else if r.starts_with("assets/create/") { gc.as_mut()? } else { return None };
            let mut e = z.by_name(r).ok()?;
            let mut b = vec![];
            e.read_to_end(&mut b).ok()?;
            Some(if r.ends_with(".png") {
                format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(&b))
            } else {
                String::from_utf8(b).ok()?
            })
        })
        .collect())
}
