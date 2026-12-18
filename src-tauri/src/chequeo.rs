// "Revisar la casa": un chequeo rápido de todo lo que suele romper el arranque, en criollo.
// No cambia nada: solo mira. Cada renglón dice ok / aviso / mal y, si hay, qué tocar para arreglarlo.
use crate::casas::{casa, ruta_config};
use crate::{leer_json, so};
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::time::SystemTime;

fn fila(estado: &str, titulo: &str, detalle: String, arreglo: Option<(&str, &str)>) -> Value {
    let mut v = json!({"estado": estado, "titulo": titulo, "detalle": detalle});
    if let Some((accion, texto)) = arreglo {
        v["arreglo"] = json!({"accion": accion, "texto": texto});
    }
    v
}

pub(crate) fn mas_nuevo(dir: &Path, ext: &str) -> Option<(PathBuf, SystemTime)> {
    std::fs::read_dir(dir).ok()?.flatten()
        .filter(|e| e.path().extension().map(|x| x.eq_ignore_ascii_case(ext)).unwrap_or(false))
        .filter_map(|e| Some((e.path(), e.metadata().ok()?.modified().ok()?)))
        .max_by_key(|(_, t)| *t)
}

/// 2.3 -> "2,3" (como escribe el resto de Treehouse)
fn coma(x: f64) -> String { format!("{x}").replace('.', ",") }

fn hace(t: SystemTime) -> String {
    let s = SystemTime::now().duration_since(t).map(|d| d.as_secs()).unwrap_or(0);
    match s {
        0..=119 => "recién".into(),
        120..=3599 => format!("hace {} minutos", s / 60),
        3600..=7199 => "hace una hora".into(),
        7200..=86399 => format!("hace {} horas", s / 3600),
        86400..=172799 => "ayer".into(),
        _ => format!("hace {} días", s / 86400),
    }
}

/// Los archivos que arma el instalador de NeoForge/Forge (los mismos que revisa el motor antes de abrir).
fn faltan_cargador(juego: &Path) -> Option<(String, Vec<String>)> {
    let versiones = juego.join("versions");
    let mut mejor: Option<(SystemTime, String, Value)> = None;
    for e in std::fs::read_dir(&versiones).ok()?.flatten() {
        let id = e.file_name().to_string_lossy().to_string();
        let ruta = e.path().join(format!("{id}.json"));
        let Some(j) = leer_json(&ruta) else { continue };
        let tiene_fml = j["arguments"]["game"].as_array().map(|a| a.iter().any(|x| x.as_str().map(|s| s.starts_with("--fml.")).unwrap_or(false))).unwrap_or(false);
        if !tiene_fml { continue }
        let t = std::fs::metadata(&ruta).and_then(|m| m.modified()).unwrap_or(SystemTime::UNIX_EPOCH);
        if mejor.as_ref().map(|m| t > m.0).unwrap_or(true) { mejor = Some((t, id, j)) }
    }
    let (_, id, j) = mejor?;
    let args: Vec<String> = j["arguments"]["game"].as_array()?.iter().filter_map(|x| x.as_str().map(String::from)).collect();
    let val = |k: &str| args.iter().position(|a| a == k).and_then(|i| args.get(i + 1)).cloned();
    let mc = val("--fml.mcVersion");
    let mut esperados = vec![];
    if let Some(nf) = val("--fml.neoForgeVersion") {
        esperados.push(format!("net/neoforged/neoforge/{nf}/neoforge-{nf}-client.jar"));
        if let (Some(mc), Some(f)) = (&mc, val("--fml.neoFormVersion")) { let f = format!("{mc}-{f}"); esperados.push(format!("net/minecraft/client/{f}/client-{f}-srg.jar")) }
    } else if let (Some(fv), Some(mc)) = (val("--fml.forgeVersion"), &mc) {
        let fv = format!("{mc}-{fv}");
        esperados.push(format!("net/minecraftforge/forge/{fv}/forge-{fv}-client.jar"));
        if let Some(m) = val("--fml.mcpVersion") { let f = format!("{mc}-{m}"); esperados.push(format!("net/minecraft/client/{f}/client-{f}-srg.jar")) }
    }
    let libs = juego.join("libraries");
    let faltan = esperados.into_iter().filter(|r| std::fs::metadata(libs.join(r)).map(|m| m.len() == 0).unwrap_or(true)).collect();
    Some((id, faltan))
}

/// Lo importante de un crash-report: qué pasó, cuándo y a qué mods señala.
pub(crate) fn leer_crash(ruta: &Path) -> (String, Vec<String>) {
    let t = String::from_utf8_lossy(&std::fs::read(ruta).unwrap_or_default()).to_string();
    let desc = t.lines().find_map(|l| l.strip_prefix("Description: ")).unwrap_or("").trim().to_string();
    let bajo = t.to_lowercase();
    let que = if bajo.contains("outofmemoryerror") {
        "Se quedó sin memoria.".to_string()
    } else if desc.contains("Mod loading") || bajo.contains("mod loading error") || bajo.contains("loadingmodlist") {
        "Se cayó cargando los mods.".to_string()
    } else if desc.contains("Initializing game") || desc.contains("Initializing") {
        "Se cayó al abrir.".to_string()
    } else if desc.contains("server tick") || desc.contains("Ticking") {
        "Se cayó jugando, en el mundo.".to_string()
    } else if desc.contains("Rendering") || desc.contains("Tesselating") || desc.contains("render") {
        "Se cayó dibujando la pantalla.".to_string()
    } else if desc == "Unexpected error" {
        "Se cayó jugando (un error inesperado).".to_string()
    } else if desc.is_empty() {
        "Se cayó.".to_string()
    } else {
        format!("Se cayó: \"{desc}\".")
    };
    let mut mods: Vec<String> = vec![];
    let mut en_sospechosos = false;
    for l in t.lines() {
        if l.trim_start().starts_with("Suspected Mod") { en_sospechosos = true; continue }
        if en_sospechosos {
            let x = l.trim();
            if x.is_empty() || x.starts_with("Stacktrace") || x.starts_with("--") { en_sospechosos = false; continue }
            if let Some(n) = x.split(", Version").next() { if !n.is_empty() && !n.eq_ignore_ascii_case("none") { mods.push(n.to_string()) } }
        }
        if let Some(i) = l.find("Mod ID: '") {
            let r = &l[i + 9..];
            if let Some(f) = r.find('\'') { let m = r[..f].to_string(); if !["minecraft", "neoforge", "forge"].contains(&m.as_str()) && !mods.contains(&m) { mods.push(m) } }
        }
    }
    // otras formas en que el informe nombra al mod: "Mod 'x' failed...", "Failed to transform ... with x:parche", "-- MOD x --"
    let mut poner = |m: &str| { let m = m.trim().to_string(); if !m.is_empty() && m.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-') && !["minecraft", "neoforge", "forge", "fml"].contains(&m.as_str()) && !mods.contains(&m) { mods.push(m) } };
    if let Some(i) = desc.find("Mod '") { if let Some(f) = desc[i + 5..].find('\'') { poner(&desc[i + 5..i + 5 + f]) } }
    for l in t.lines().take(80) {
        if let Some(i) = l.find("Failed to transform ") { if let Some(w) = l[i..].find(" with ") { let r = &l[i + w + 6..]; if let Some(f) = r.find(':') { poner(&r[..f]) } } }
        if let Some(x) = l.trim().strip_prefix("-- MOD ") { poner(x.trim_end_matches('-').trim()) }
    }
    mods.dedup();
    mods.truncate(4);
    (que, mods)
}

/// Mientras se juega: Treehouse le devuelve a Windows la memoria que no usa.
#[tauri::command(async)]
pub fn aliviar_memoria() -> u32 { so::aliviar_memoria() }

/// Memoria de la compu justo antes de jugar: cuánta queda y quién la ocupa.
#[tauri::command(async)]
pub fn memoria_ahora() -> Value {
    let top: Vec<Value> = so::procesos_pesados().into_iter().map(|(n, g)| json!({"nombre": n, "gb": g})).collect();
    json!({"libre": so::ram_libre_gb(), "total": so::ram_gb(), "top": top})
}

/// Si el juego se cayó después de `desde` (ms desde 1970): qué pasó y a qué mods señala, con nombre de persona.
#[tauri::command(async)]
pub fn casa_caida(id: String, desde: f64) -> Value {
    let Some(c) = casa(&id) else { return Value::Null };
    if c.carpeta_juego.is_empty() { return Value::Null }
    let juego = PathBuf::from(&c.carpeta_juego);
    let t0 = SystemTime::UNIX_EPOCH + std::time::Duration::from_millis(desde.max(0.0) as u64);
    let solo = |s: &str| -> String { s.to_lowercase().chars().filter(|c| c.is_ascii_alphanumeric()).collect() };
    let jars: Vec<String> = std::fs::read_dir(juego.join("mods")).map(|d| d.flatten().filter_map(|e| e.file_name().into_string().ok()).filter(|n| n.ends_with(".jar")).collect()).unwrap_or_default();
    let nombre = |m: &str| -> String {
        let k = solo(m);
        if k.len() < 3 { return m.to_string() }
        jars.iter().map(|j| crate::extra::base_mod(j)).find(|b| { let b2 = solo(b); b2 == k || b2.starts_with(&k) || (b2.len() >= 4 && k.starts_with(&b2)) })
            .map(|b| crate::extra::lindo(&b)).unwrap_or_else(|| m.to_string())
    };
    if let Some((ruta, t)) = mas_nuevo(&juego.join("crash-reports"), "txt") {
        if t >= t0 {
            let (que, mods) = leer_crash(&ruta);
            let mut nombres: Vec<String> = mods.iter().map(|m| nombre(m)).collect();
            nombres.dedup();
            let tipo = if que.contains("memoria") { "memoria" } else { "crash" };
            return json!({"tipo": tipo, "que": que, "mods": nombres, "ruta": ruta.to_string_lossy()});
        }
    }
    // Java se cae sin crash-report (driver de video, memoria de la compu): deja un hs_err_pid*.log en la carpeta del juego
    let hs = std::fs::read_dir(&juego).ok().and_then(|d| d.flatten()
        .filter(|e| e.file_name().to_string_lossy().starts_with("hs_err_pid"))
        .filter_map(|e| Some((e.path(), e.metadata().ok()?.modified().ok()?)))
        .max_by_key(|(_, t)| *t));
    if let Some((ruta, t)) = hs {
        if t >= t0 {
            let txt = String::from_utf8_lossy(&std::fs::read(&ruta).unwrap_or_default()).to_lowercase();
            let video = ["atio6axx", "nvoglv", "ig9icd", "ig7icd", "ig75icd", "igxelpicd", "amdxc", "opengl32", "libgl", "radeonsi", "iris_dri"].iter().any(|x| txt.contains(x));
            let memoria = txt.contains("out of memory") || txt.contains("insufficient memory");
            let (tipo, que) = if memoria { ("memoria", "Java se cerró de golpe: la compu se quedó sin memoria.") }
                else if video { ("video", "Java se cerró de golpe por el driver de video.") }
                else { ("java", "Java se cerró de golpe.") };
            return json!({"tipo": tipo, "que": que, "mods": [], "ruta": ruta.to_string_lossy()});
        }
    }
    Value::Null
}

/// Lo que aprendió el motor: cuánto tarda el server en prender y el juego en abrir (segundos).
#[tauri::command(async)]
pub fn casa_tiempos(id: String) -> Value {
    let Some(c) = casa(&id) else { return Value::Null };
    if c.carpeta_juego.is_empty() { return Value::Null }
    let juego = PathBuf::from(&c.carpeta_juego);
    let mut t = leer_json(&juego.join("treehouse-tiempos.json")).unwrap_or(json!({}));
    // sin lo aprendido todavía: lo que dijo el juego la última vez ("Game took 288.4 seconds to start")
    if t["cargaSeg"].as_f64().unwrap_or(0.0) <= 0.0 {
        use std::io::BufRead;
        if let Ok(f) = std::fs::File::open(juego.join("logs").join("latest.log")) {
            for l in std::io::BufReader::new(f).split(10u8).take(200_000).flatten() {
                let l = String::from_utf8_lossy(&l);
                if let Some(i) = l.find("Game took ") {
                    if let Some(s) = l[i + 10..].split_whitespace().next().and_then(|x| x.parse::<f64>().ok()) { t["cargaSeg"] = json!(s.round()); break }
                }
            }
        }
    }
    if t.as_object().map(|o| o.is_empty()).unwrap_or(true) { Value::Null } else { t }
}

#[tauri::command(async)]
pub fn casa_chequeo(id: String) -> Value {
    let Some(c) = casa(&id) else { return json!({"error": "No encuentro esa casa."}) };
    let mut filas = vec![];
    let juego = PathBuf::from(&c.carpeta_juego);
    let hay_juego = !c.carpeta_juego.is_empty() && juego.exists();

    // memoria
    let total = so::ram_gb();
    let libre = so::ram_libre_gb();
    let cfg = leer_json(&ruta_config(&id)).unwrap_or(json!({}));
    let pedida = cfg["ramGB"].as_f64().unwrap_or(0.0);
    let pide = if pedida > 0.0 { format!("Le diste {} GB al juego.", coma(pedida)) } else { "La RAM del juego la elijo yo según la compu.".into() };
    if pedida > 0.0 && pedida > total - 2.0 {
        filas.push(fila("mal", "Memoria", format!("{pide} Es demasiado para una compu de {} GB: Windows se queda sin aire y todo se traba.", coma(total)), Some(("cfg", "Cambiar la RAM"))));
    } else if libre > 0.0 && libre < 3.0 {
        filas.push(fila("aviso", "Memoria", format!("Ahora quedan {} GB libres de {}. {pide} Cerrá el navegador o Discord antes de jugar.", coma(libre), coma(total)), None));
    } else {
        filas.push(fila("ok", "Memoria", format!("{} GB libres de {}. {pide}", coma(libre), coma(total)), None));
    }

    // disco
    match so::disco_libre_gb(if hay_juego { &juego } else { Path::new(".") }) {
        Some(g) if g < 2.0 => filas.push(fila("mal", "Disco", format!("Quedan {} GB libres. Con menos de 2 GB el juego puede no guardar el mundo.", coma(g)), None)),
        Some(g) if g < 6.0 => filas.push(fila("aviso", "Disco", format!("Quedan {} GB libres: alcanza, pero está justo para bajar un pack nuevo.", coma(g)), None)),
        Some(g) => filas.push(fila("ok", "Disco", format!("{} GB libres.", coma(g)), None)),
        None => {}
    }

    if !hay_juego {
        filas.push(fila("aviso", "Juego", "Todavía no está instalado en esta compu. Se instala la primera vez que subís a jugar.".into(), Some(("jugar", "Instalar y jugar"))));
        return json!({"filas": filas});
    }

    // cargador
    let sin_cargador = ["vanilla", "", "minecraft", "sin mods"].contains(&c.cargador.to_lowercase().as_str());
    if !sin_cargador {
        match faltan_cargador(&juego) {
            Some((v, f)) if f.is_empty() => filas.push(fila("ok", "Cargador", format!("{v} completo."), None)),
            Some((v, f)) => filas.push(fila("mal", "Cargador", format!("A {v} le faltan {} archivo(s) que arma su instalador; sin eso el juego se cae con \"minecraft [MISSING]\". Al subir a jugar lo instalo de nuevo solo.", f.len()), Some(("jugar", "Arreglar y jugar")))),
            None => filas.push(fila("aviso", "Cargador", format!("No encuentro {} instalado. Se instala al subir a jugar.", c.cargador), Some(("jugar", "Instalar y jugar")))),
        }
    }

    // mods
    let mods = juego.join("mods");
    if mods.exists() {
        let jars: Vec<_> = std::fs::read_dir(&mods).map(|r| r.flatten().filter(|e| e.path().extension().map(|x| x.eq_ignore_ascii_case("jar")).unwrap_or(false)).collect()).unwrap_or_default();
        let vacios = jars.iter().filter(|e| e.metadata().map(|m| m.len() < 100).unwrap_or(false)).count();
        let n = jars.len() as u32;
        if vacios > 0 {
            filas.push(fila("mal", "Mods", format!("{vacios} mod(s) quedaron bajados a medias (archivos vacíos). Al subir a jugar los vuelvo a bajar."), Some(("jugar", "Arreglar y jugar"))));
        } else if c.tipo.is_empty() && c.mods > 0 && n + 2 < c.mods {
            filas.push(fila("aviso", "Mods", format!("Tenés {n} de los {} mods del dueño. Los que faltan se bajan al subir a jugar.", c.mods), Some(("jugar", "Bajar y jugar"))));
        } else {
            filas.push(fila("ok", "Mods", format!("{n} mods en la carpeta."), None));
        }
        // compu justa para tantos mods: el modo rendimiento ayuda mucho (todo al mínimo, 60 fps, Java afinado)
        let hilos = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(4);
        let rend = cfg["graficos"]["rendimiento"].as_bool().unwrap_or(false);
        if n > 120 && (total <= 12.0 || hilos <= 4) {
            if rend {
                filas.push(fila("ok", "Rendimiento", format!("Modo rendimiento prendido: con {n} mods y {hilos} núcleos es lo mejor para esta compu."), None));
            } else {
                filas.push(fila("aviso", "Rendimiento", format!("{n} mods es mucho para {total} GB y {hilos} núcleos: puede andar a tirones. El modo rendimiento baja los gráficos y deja el juego a 60 fps."), Some(("rend", "Prender modo rendimiento"))));
            }
        }
    }

    // último crash
    match mas_nuevo(&juego.join("crash-reports"), "txt") {
        Some((ruta, t)) if SystemTime::now().duration_since(t).map(|d| d.as_secs() < 7 * 86400).unwrap_or(false) => {
            let (que, mods) = leer_crash(&ruta);
            let culpa = if mods.is_empty() { String::new() } else { format!(" Señala a: {}.", mods.join(", ")) };
            let reciente = SystemTime::now().duration_since(t).map(|d| d.as_secs() < 86400).unwrap_or(false);
            filas.push(fila(if reciente { "aviso" } else { "ok" }, "Último error", format!("{} {que}{culpa}", { let h = hace(t); let mut c = h.chars(); c.next().map(|p| p.to_uppercase().collect::<String>() + c.as_str()).unwrap_or(h) }), Some(("crash", "Ver el informe"))));
        }
        _ => filas.push(fila("ok", "Último error", "Ninguna caída en la última semana.".into(), None)),
    }

    json!({"filas": filas, "crashes": juego.join("crash-reports").to_string_lossy()})
}

#[cfg(test)]
mod pruebas {
    // corre el chequeo de verdad contra una casa: TH_CASA=<id> cargo test chequeo -- --nocapture
    #[test]
    fn chequeo_casa_real() {
        let Ok(id) = std::env::var("TH_CASA") else { return };
        let v = super::casa_chequeo(id);
        println!("{}", serde_json::to_string_pretty(&v).unwrap());
        assert!(v["filas"].as_array().map(|a| !a.is_empty()).unwrap_or(false));
    }
}
