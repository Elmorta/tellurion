// Opciones avanzadas de un mundo (Tellurion): la carpeta del juego a elección y los archivos de config
// editables desde la app. Nunca rutas de red (\\server) ni nada fuera de la carpeta del juego.
use crate::{casas, extra};
use serde_json::{json, Value};
use std::path::{Component, Path, PathBuf};

fn es_de_red(p: &Path) -> bool {
    let t = p.to_string_lossy();
    t.starts_with("\\\\") || t.starts_with("//")
}

/// Cambia la carpeta del juego de un mundo. Con `mover`, lleva lo que había (renombrando si es el mismo
/// disco; si no, copia y deja la vieja como estaba: no se borra nada). "" vuelve a la de siempre.
#[tauri::command(async)]
pub fn casa_carpeta_juego(id: String, nueva: String, mover: bool) -> Result<Value, String> {
    let c = casas::casa(&id).ok_or("Ese mundo ya no está.")?;
    if c.tipo.is_empty() { return Err("Los mundos de un servidor usan la carpeta que arma el server.".into()) }
    let vieja = PathBuf::from(&c.carpeta_juego);
    let defecto = PathBuf::from(std::env::var("APPDATA").unwrap_or_default()).join(vieja.file_name().map(|n| n.to_os_string()).unwrap_or_default());
    let destino = if nueva.trim().is_empty() { defecto.clone() } else { PathBuf::from(nueva.trim()) };
    if es_de_red(&destino) { return Err("Una carpeta de red (\\\\servidor) no sirve: el juego se trabaría. Elegí una de esta compu.".into()) }
    if !destino.is_absolute() { return Err("Elegí la carpeta con el botón.".into()) }
    if destino == vieja { return Ok(json!({"carpeta": destino, "movido": false})) }
    let vacia = std::fs::read_dir(&destino).map(|mut d| d.next().is_none()).unwrap_or(true);
    let mut movido = false;
    if mover && vieja.exists() {
        if !vacia { return Err("Para llevar lo que hay, elegí una carpeta vacía.".into()) }
        let _ = std::fs::remove_dir(&destino);   // vacía: renombrar necesita que no exista
        if std::fs::rename(&vieja, &destino).is_ok() { movido = true; }
        else { extra::copiar_carpeta(&vieja, &destino)?; movido = true; }
    }
    std::fs::create_dir_all(&destino).map_err(|e| format!("No pude usar esa carpeta: {e}"))?;
    casas::cambiar_config(&id, |m| { if destino == defecto { m.remove("carpetaJuego"); } else { m.insert("carpetaJuego".into(), json!(destino)); } })?;
    let d = destino.to_string_lossy().to_string();
    casas::tocar_casa(&id, |x| x.carpeta_juego = d.clone());
    extra::casa_anotar(id.clone(), format!("La carpeta del juego ahora es {d}"));
    Ok(json!({"carpeta": d, "movido": movido, "copiada": movido && vieja.exists()}))
}

const TEXTO: &[&str] = &["toml", "json", "json5", "cfg", "txt", "properties", "yml", "yaml", "ini", "conf", "snbt", "js", "zs", "mcmeta"];

fn dentro(base: &Path, rel: &str) -> Result<PathBuf, String> {
    let r = Path::new(rel);
    if r.is_absolute() || r.components().any(|c| !matches!(c, Component::Normal(_))) { return Err("Esa ruta no es de este mundo.".into()) }
    Ok(base.join(r))
}

/// Los archivos de config que se pueden editar (config/, defaultconfigs/, kubejs/ y options.txt).
#[tauri::command(async)]
pub fn casa_configs(id: String) -> Result<Value, String> {
    let j = extra::juego(&id)?;
    let mut out = vec![];
    for f in ["options.txt", "servers.dat"] { if f.ends_with(".txt") && j.join(f).is_file() { out.push(json!({"ruta": f, "kb": tam(&j.join(f))})); } }
    for d in ["config", "defaultconfigs", "kubejs"] {
        let mut pila = vec![j.join(d)];
        while let Some(x) = pila.pop() {
            for e in std::fs::read_dir(&x).into_iter().flatten().flatten() {
                let p = e.path();
                if p.is_dir() { if pila.len() < 400 { pila.push(p) } continue }
                let ext = p.extension().and_then(|e| e.to_str()).unwrap_or("").to_lowercase();
                if !TEXTO.contains(&ext.as_str()) || tam(&p) > 1024 { continue }
                if let Ok(r) = p.strip_prefix(&j) { out.push(json!({"ruta": r.to_string_lossy().replace('\\', "/"), "kb": tam(&p)})); }
                if out.len() >= 3000 { break }
            }
        }
    }
    out.sort_by(|a, b| a["ruta"].as_str().cmp(&b["ruta"].as_str()));
    Ok(json!({"archivos": out, "carpeta": j}))
}
fn tam(p: &Path) -> u64 { std::fs::metadata(p).map(|m| m.len().div_ceil(1024)).unwrap_or(0) }

#[tauri::command(async)]
pub fn casa_config_leer(id: String, ruta: String) -> Result<String, String> {
    let p = dentro(&extra::juego(&id)?, &ruta)?;
    if tam(&p) > 1024 { return Err("Es muy grande para editarlo acá: abrí la carpeta.".into()) }
    let b = std::fs::read(&p).map_err(|e| e.to_string())?;
    String::from_utf8(b).map_err(|_| "No es un archivo de texto: abrí la carpeta.".into())
}

/// Guarda el archivo; la primera vez deja una copia .antes-de-tellurion al lado, por si algo sale mal.
#[tauri::command(async)]
pub fn casa_config_guardar(id: String, ruta: String, texto: String) -> Result<(), String> {
    let p = dentro(&extra::juego(&id)?, &ruta)?;
    if !p.is_file() { return Err("Ese archivo ya no está.".into()) }
    let ext = p.extension().and_then(|e| e.to_str()).unwrap_or("").to_lowercase();
    if ext == "json" && serde_json::from_str::<Value>(&texto).is_err() { return Err("Ese JSON tiene un error (una coma o una llave de más o de menos): no lo guardo así.".into()) }
    let copia = p.with_file_name(format!("{}.antes-de-tellurion", p.file_name().unwrap().to_string_lossy()));
    if !copia.exists() { let _ = std::fs::copy(&p, &copia); }
    std::fs::write(&p, texto).map_err(|e| e.to_string())?;
    extra::casa_anotar(id, format!("Cambié a mano {ruta}"));
    Ok(())
}
