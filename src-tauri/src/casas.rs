// Casas = servidores. Cada una tiene su carpeta en %APPDATA%\Treehouse\casas\<id>\ con el
// config.json del launcher viejo (enlace, nombre, ramGB, graficos...) y lo que va dejando la
// lógica vieja (servidor-guardado.json, registro, informes del arreglador).
// casas.json guarda solo lo que se muestra en el bosque.
use crate::{carpeta_datos, escribir_json, leer_json};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::Mutex;

static CANDADO: Mutex<()> = Mutex::new(());
static NUEVA: Mutex<()> = Mutex::new(());

#[derive(Serialize, Deserialize, Clone, Default)]
#[serde(default, rename_all = "camelCase")]
pub struct Casa {
    pub id: String,
    pub nombre: String,
    pub minecraft: String,
    pub cargador: String,
    pub version: String,
    pub mods: u32,
    pub direccion: String,
    pub carpeta_juego: String,
    pub instalada: bool,
    pub creada: u64,
    pub importada: String,
    /// en qué árbol del bosque está (-1: todavía en ninguno)
    #[serde(default = "sin_arbol")]
    pub arbol: i32,
    /// "" = servidor con link ftp:// (el del launcher viejo); "ip", "mundo" o "pack" = sin FTP (local.json)
    pub tipo: String,
    /// la foto de tapa (nombre del archivo en screenshots\)
    pub portada: String,
    /// lo que se elige en la pantalla de la casa: avisos, copias del mundo, actualizar solo...
    pub prefs: Value,
}

fn sin_arbol() -> i32 {
    -1
}

#[tauri::command]
pub fn casa_arbol(id: String, arbol: i32) {
    tocar_casa(&id, |c| c.arbol = arbol);
}

pub fn casa(id: &str) -> Option<Casa> {
    leer_casas().into_iter().find(|c| c.id == id)
}

pub fn todas() -> Vec<Casa> {
    leer_casas()
}

/// La carpeta del juego (.minecraft-...), si la casa ya la conoce.
pub fn juego_de(id: &str) -> Option<PathBuf> {
    casa(id).map(|c| PathBuf::from(c.carpeta_juego)).filter(|p| !p.as_os_str().is_empty())
}

#[tauri::command]
pub fn casa_pref(id: String, clave: String, valor: Value) {
    tocar_casa(&id, move |c| {
        if !c.prefs.is_object() {
            c.prefs = json!({});
        }
        c.prefs[clave] = valor;
    });
}

#[tauri::command]
pub fn casa_portada(id: String, archivo: String) {
    tocar_casa(&id, move |c| c.portada = archivo);
}

/// Un id de casa es un nombre de carpeta simple: letras, números, '-' y '_'. Así ningún id que llegue
/// de la pantalla (o de un link) puede salirse de la carpeta de casas con "..", "\\" o una ruta entera.
pub fn id_valido(id: &str) -> bool {
    !id.is_empty() && id.len() <= 64 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

pub fn carpeta_casa(id: &str) -> PathBuf {
    // un id raro va a una carpeta que no es de nadie, nunca afuera de casas\
    carpeta_datos().join("casas").join(if id_valido(id) { id } else { "_id-invalido" })
}

fn ruta_casas() -> PathBuf {
    carpeta_datos().join("casas.json")
}

fn leer_casas() -> Vec<Casa> {
    let r = ruta_casas();
    let v = leer_json(&r);
    // una entrada que no se entiende no se lleva a las demás; y como el próximo guardado
    // pisaría el archivo, antes queda una copia del original (una vez por arranque)
    let (casas, roto) = match v {
        Some(Value::Array(l)) => {
            let n = l.len();
            let c: Vec<Casa> = l.into_iter().filter_map(|x| serde_json::from_value(x).ok()).collect();
            let roto = c.len() < n;
            (c, roto)
        }
        _ => (vec![], r.exists()),
    };
    static COPIADO: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
    if roto && !COPIADO.swap(true, std::sync::atomic::Ordering::SeqCst) {
        let _ = std::fs::copy(&r, r.with_extension(format!("roto-{}.json", ahora())));
    }
    casas
}

fn guardar_casas(c: &[Casa]) -> Result<(), String> {
    escribir_json(&ruta_casas(), &serde_json::to_value(c).unwrap())
}

/// Cambia una casa guardada (lo usa el motor cuando la lógica vieja avisa qué servidor es).
pub fn tocar_casa(id: &str, f: impl FnOnce(&mut Casa)) {
    let _g = CANDADO.lock().unwrap_or_else(|e| e.into_inner());
    let mut cs = leer_casas();
    if let Some(c) = cs.iter_mut().find(|c| c.id == id) {
        f(c);
        let _ = guardar_casas(&cs);
    }
}

fn ruta_treehouse() -> PathBuf {
    carpeta_datos().join("treehouse.json")
}

pub fn jugador() -> String {
    leer_json(&ruta_treehouse()).and_then(|v| v["jugador"].as_str().map(String::from)).unwrap_or_default()
}

pub fn ruta_config(id: &str) -> PathBuf {
    carpeta_casa(id).join("config.json")
}

pub(crate) fn cambiar_config(id: &str, f: impl FnOnce(&mut serde_json::Map<String, Value>)) -> Result<(), String> {
    let ruta = ruta_config(id);
    let mut v = leer_json(&ruta).unwrap_or_else(|| json!({}));
    if !v.is_object() {
        v = json!({});
    }
    f(v.as_object_mut().unwrap());
    escribir_json(&ruta, &v)
}

pub fn ahora() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

/// Lo que la casa sabe del servidor por el servidor.json guardado la última vez.
fn completar_con_guardado(c: &mut Casa) {
    let Some(g) = leer_json(&carpeta_casa(&c.id).join("servidor-guardado.json")) else { return };
    let m = &g["manifiesto"];
    let s = |k: &str| m[k].as_str().unwrap_or("").to_string();
    if !s("nombre").is_empty() {
        c.nombre = s("nombre");
    }
    c.minecraft = s("minecraft");
    c.cargador = s("cargadorNombre");
    c.version = s("version");
    c.direccion = s("direccion");
    c.mods = m["mods"].as_array().map(|a| a.len() as u32).unwrap_or(0);
    if !s("carpeta").is_empty() {
        let juego = PathBuf::from(std::env::var("APPDATA").unwrap_or_default()).join(format!(".minecraft-{}", s("carpeta")));
        c.instalada = juego.join("mods").exists() || juego.join("versions").exists();
        c.carpeta_juego = juego.to_string_lossy().into();
    }
}

#[tauri::command]
pub fn estado() -> Value {
    json!({ "jugador": jugador(), "casas": leer_casas() })
}

#[tauri::command]
pub fn jugador_guardar(nombre: String) -> Result<(), String> {
    let nombre = nombre.trim().to_string();
    let mut t = leer_json(&ruta_treehouse()).unwrap_or_else(|| json!({}));
    t["jugador"] = json!(nombre);
    escribir_json(&ruta_treehouse(), &t)?;
    for c in leer_casas() {
        cambiar_config(&c.id, |m| {
            m.insert("nombre".into(), json!(nombre));
        })?;
    }
    Ok(())
}

/// Antes de instalar o jugar: una casa que se armó antes de que el jugador eligiera su nombre (por
/// ejemplo, abriendo Treehouse con el link del dueño) queda sin nombre y el motor no arranca. Se le
/// pone el de Treehouse o el de la cuenta elegida; si no hay ninguno, la pantalla lo pide.
pub fn asegurar_nombre(id: &str) -> Result<(), String> {
    let cfg = leer_json(&ruta_config(id)).unwrap_or_else(|| json!({}));
    if cfg["nombre"].as_str().is_some_and(|n| !n.trim().is_empty()) {
        return Ok(());
    }
    let mut n = jugador().trim().to_string();
    if n.is_empty() {
        n = crate::cuentas::nombre_elegida().unwrap_or_default().trim().to_string();
    }
    if n.is_empty() {
        return Err(FALTA_NOMBRE.into());
    }
    cambiar_config(id, |m| {
        m.insert("nombre".into(), json!(n));
    })
}

/// La pantalla reconoce este texto y abre el pedido de nombre.
pub const FALTA_NOMBRE: &str = "Antes de jugar elegí tu nombre en el juego.";

fn crear(enlace: &str, nombre_jugador: &str, importada: &str) -> Result<Casa, String> {
    let _g0 = NUEVA.lock().unwrap_or_else(|e| e.into_inner());
    let mut id = format!("c{}", ahora());
    while carpeta_casa(&id).exists() {
        id = format!("c{}", ahora() + 1);
        std::thread::sleep(std::time::Duration::from_millis(2));
    }
    std::fs::create_dir_all(carpeta_casa(&id)).map_err(|e| e.to_string())?;
    cambiar_config(&id, |m| {
        m.insert("enlace".into(), json!(enlace));
        m.insert("nombre".into(), json!(nombre_jugador));
    })?;
    let c = Casa { id, nombre: "Casa nueva".into(), creada: ahora(), importada: importada.into(), arbol: -1, ..Default::default() };
    let _g = CANDADO.lock().unwrap_or_else(|e| e.into_inner());
    let mut cs = leer_casas();
    cs.push(c.clone());
    guardar_casas(&cs)?;
    Ok(c)
}

/// Una casa sin FTP: el motor lee `local` (mismo formato que el servidor.json) en vez de bajarlo.
/// La carpeta del juego es %APPDATA%\.minecraft-treehouse-<id>, como las de los servidores.
pub fn crear_local(nombre: &str, tipo: &str, mut local: Value, importada: &str) -> Result<Casa, String> {
    let mut c = crear("local", &jugador(), importada)?;
    let carpeta = format!("treehouse-{}", c.id);
    local["carpeta"] = json!(carpeta);
    local["tipo"] = json!(tipo);
    local["nombre"] = json!(nombre);
    local["pirata"] = json!(true);
    if local["direccion"].as_str().unwrap_or("").is_empty() {
        local["direccion"] = json!("local");
    }
    escribir_json(&carpeta_casa(&c.id).join("local.json"), &local)?;
    let juego = PathBuf::from(std::env::var("APPDATA").unwrap_or_default()).join(format!(".minecraft-{carpeta}"));
    std::fs::create_dir_all(&juego).map_err(|e| e.to_string())?;
    let s = |k: &str| local[k].as_str().unwrap_or("").to_string();
    c.nombre = nombre.into();
    c.tipo = tipo.into();
    c.minecraft = s("minecraft");
    c.cargador = s("cargador");
    c.version = s("version");
    c.direccion = if tipo == "ip" { s("direccion") } else { String::new() };
    c.carpeta_juego = juego.to_string_lossy().into();
    let c2 = c.clone();
    tocar_casa(&c.id, move |x| *x = c2);
    Ok(c)
}

pub fn leer_local(id: &str) -> Option<Value> {
    leer_json(&carpeta_casa(id).join("local.json"))
}

pub fn guardar_local(id: &str, v: &Value) -> Result<(), String> {
    escribir_json(&carpeta_casa(id).join("local.json"), v)
}

#[tauri::command]
pub fn casa_nueva(enlace: String) -> Result<Casa, String> {
    let enlace = enlace.trim();
    if leer_casas().iter().any(|c| casa_enlace(c.id.clone()).ok().as_deref() == Some(enlace)) {
        return Err("Ya tenés una casa con ese link.".into());
    }
    crear(enlace, &jugador(), "")
}

/// Saca la casa de Treehouse. La carpeta del juego (.minecraft-...) queda: ahí están los mundos.
#[tauri::command]
pub fn casa_borrar(id: String) -> Result<(), String> {
    if !id_valido(&id) {
        return Err("Ese mundo no existe.".into());
    }
    let _g = CANDADO.lock().unwrap_or_else(|e| e.into_inner());
    let mut cs = leer_casas();
    cs.retain(|c| c.id != id);
    guardar_casas(&cs)?;
    let _ = std::fs::remove_dir_all(carpeta_casa(&id));
    Ok(())
}

/// Lo que se puede tocar desde los ajustes de la casa (el link nunca sale de acá salvo para Invitar).
#[tauri::command]
pub fn casa_config(id: String) -> Value {
    let c = leer_json(&ruta_config(&id)).unwrap_or_else(|| json!({}));
    json!({ "ramGB": c["ramGB"], "graficos": c["graficos"], "modsExcluidos": c["modsExcluidos"], "javaExe": c["javaExe"], "carpeta": carpeta_casa(&id),
        "jvmArgs": c["jvmArgs"], "gameArgs": c["gameArgs"], "ancho": c["ancho"], "alto": c["alto"], "carpetaJuego": c["carpetaJuego"] })
}

#[tauri::command]
pub fn casa_ajustes(id: String, cambios: Value) -> Result<(), String> {
    cambiar_config(&id, |m| {
        if let Some(r) = cambios.get("ramGB") {
            m.insert("ramGB".into(), r.clone());
        }
        if let Some(g) = cambios.get("graficos").and_then(|g| g.as_object()) {
            let actual = m.entry("graficos").or_insert_with(|| json!({}));
            if !actual.is_object() {
                *actual = json!({});
            }
            for (k, v) in g {
                actual[k] = v.clone();
            }
        }
        if let Some(e) = cambios.get("enlace").and_then(|e| e.as_str()) {
            m.insert("enlace".into(), json!(e.trim()));
        }
        // Opciones avanzadas (Tellurion): argumentos libres y resolución; "" o 0 los saca
        for k in ["jvmArgs", "gameArgs"] {
            if let Some(t) = cambios.get(k).and_then(|t| t.as_str()) {
                let t = t.replace(['\r', '\n'], " ").trim().to_string();
                if t.is_empty() { m.remove(k); } else { m.insert(k.into(), json!(t)); }
            }
        }
        for k in ["ancho", "alto"] {
            if let Some(n) = cambios.get(k).and_then(|n| n.as_u64()) {
                if n == 0 { m.remove(k); } else { m.insert(k.into(), json!(n.clamp(320, 16384))); }
            }
        }
        // Java elegido a mano: solo un java.exe/javaw.exe que exista; "" vuelve al automático
        if let Some(j) = cambios.get("javaExe").and_then(|j| j.as_str()) {
            let j = j.trim();
            let p = Path::new(j);
            let ok = p.is_file() && p.file_name().and_then(|n| n.to_str()).is_some_and(|n| n.eq_ignore_ascii_case("java.exe") || n.eq_ignore_ascii_case("javaw.exe") || n == "java");
            if j.is_empty() || !ok {
                m.remove("javaExe");
            } else {
                m.insert("javaExe".into(), json!(j));
            }
        }
    })
}

#[tauri::command]
pub fn casa_enlace(id: String) -> Result<String, String> {
    leer_json(&ruta_config(&id))
        .and_then(|v| v["enlace"].as_str().map(String::from))
        .ok_or_else(|| "Esta casa no tiene link.".into())
}

fn carpetas_viejas() -> Vec<PathBuf> {
    let mut v = vec![];
    // para probar la primera vez en una compu que sí tiene el launcher viejo
    if std::env::var("TREEHOUSE_SIN_IMPORTAR").is_ok_and(|x| x == "1") {
        return v;
    }
    if let Ok(p) = std::env::var("USERPROFILE") {
        v.push(Path::new(&p).join("Documents").join("JMR's launcher"));
        v.push(Path::new(&p).join("OneDrive").join("Documents").join("JMR's launcher"));
        v.push(Path::new(&p).join("OneDrive").join("Documentos").join("JMR's launcher"));
    }
    for d in b'C'..=b'Z' {
        v.push(PathBuf::from(format!("{}:\\superLauncher", d as char)));
    }
    v
}

/// Trae los servidores del launcher viejo (JMR's launcher): copia su config.json y la copia del
/// servidor.json, así la casa ya sabe qué es y usa la misma carpeta del juego.
#[tauri::command(async)]
pub fn importar_viejos() -> Vec<Casa> {
    let mut nuevas = vec![];
    let ya: Vec<String> = leer_casas().iter().filter_map(|c| casa_enlace(c.id.clone()).ok()).collect();
    for dir in carpetas_viejas() {
        let Some(cfg) = leer_json(&dir.join("config.json")) else { continue };
        let Some(enlace) = cfg["enlace"].as_str().filter(|e| !e.is_empty()) else { continue };
        if ya.iter().any(|e| e == enlace) || nuevas.iter().any(|c: &Casa| casa_enlace(c.id.clone()).ok().as_deref() == Some(enlace)) {
            continue;
        }
        let nombre = cfg["nombre"].as_str().unwrap_or("").to_string();
        if jugador().is_empty() && !nombre.is_empty() {
            let _ = jugador_guardar(nombre.clone());
        }
        let quien = if nombre.is_empty() { jugador() } else { nombre };
        let Ok(mut c) = crear(enlace, &quien, &dir.to_string_lossy()) else { continue };
        let _ = escribir_json(&ruta_config(&c.id), &cfg);
        let _ = std::fs::copy(dir.join("servidor-guardado.json"), carpeta_casa(&c.id).join("servidor-guardado.json"));
        completar_con_guardado(&mut c);
        let c2 = c.clone();
        tocar_casa(&c.id, move |x| *x = c2);
        nuevas.push(c);
    }
    nuevas
}
