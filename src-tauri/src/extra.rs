// Lo que tiene cada casa además de jugar: fotos, texturas y shaders, mods y cómo estaban antes,
// copias del mundo, el libro de arreglos (y compartir el log) y el acceso directo del escritorio.
use crate::casas::{self, carpeta_casa, juego_de, leer_local, ruta_config, tocar_casa};
use crate::{escribir_json, leer_json, red};
use base64::Engine;
use serde_json::{json, Value};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;
use tauri::{AppHandle, Manager};

fn ms(p: &Path) -> u64 {
    p.metadata().and_then(|m| m.modified()).ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_millis() as u64).unwrap_or(0)
}

pub(crate) fn juego(id: &str) -> Result<PathBuf, String> {
    juego_de(id).filter(|p| p.exists()).ok_or_else(|| "Esta casa todavía no tiene la carpeta del juego: subí a jugar una vez.".into())
}

/// Un nombre de archivo suelto (sin carpetas ni ..), para que nadie pida leer otra cosa.
fn suelto(n: &str) -> Result<&str, String> {
    if n.is_empty() || n.contains(['/', '\\', ':']) || n.contains("..") {
        return Err("Nombre de archivo raro.".into());
    }
    Ok(n)
}

pub fn powershell(script: &str) -> Result<String, String> {
    let mut c = crate::so::ps();
    c.args(["-NoProfile", "-NonInteractive"]);
    // -STA (para las ventanitas de Windows) no existe en el PowerShell de Linux
    #[cfg(windows)]
    c.arg("-STA");
    c.args(["-ExecutionPolicy", "Bypass", "-Command", &format!("[Console]::OutputEncoding=[Text.Encoding]::UTF8; {script}")]);
    let o = crate::so::sin_ventana(&mut c).output().map_err(|e| e.to_string())?;
    if !o.status.success() {
        return Err(String::from_utf8_lossy(&o.stderr).trim().to_string());
    }
    Ok(String::from_utf8_lossy(&o.stdout).trim().to_string())
}

/// Texto para meter entre comillas simples en PowerShell.
pub fn ps_txt(s: &str) -> String {
    // PowerShell también toma ‘ ’ ‚ ‛ como comilla simple: se sacan, igual que los caracteres de control
    let limpio: String = s.chars().filter(|c| !matches!(c, '\u{2018}' | '\u{2019}' | '\u{201A}' | '\u{201B}') && !c.is_control()).collect();
    format!("'{}'", limpio.replace('\'', "''"))
}

/* -------------------------------------------------- registro del juego --- */

/// Lo que el juego fue escribiendo en logs\latest.log desde `desde` (en bytes). La primera vez
/// (desde = 0) manda solo el final, para no traer megas de un saque.
#[tauri::command(async)]
pub fn casa_registro(id: String, desde: u64) -> Result<Value, String> {
    use std::io::{Seek, SeekFrom};
    const COLA: u64 = 96 * 1024;
    const TOPE: u64 = 512 * 1024;
    let ruta = juego(&id)?.join("logs").join("latest.log");
    let Ok(mut f) = std::fs::File::open(&ruta) else {
        return Ok(json!({ "existe": false, "texto": "", "hasta": 0, "nuevo": true }));
    };
    let tam = f.metadata().map(|m| m.len()).unwrap_or(0);
    // si el archivo se achicó, el juego arrancó de nuevo y empezó otro registro
    let nuevo = desde == 0 || desde > tam;
    let mut ini = if nuevo { tam.saturating_sub(COLA) } else { desde };
    if tam - ini > TOPE {
        ini = tam - TOPE;
    }
    let cortado = ini > 0 && (nuevo || ini != desde);
    f.seek(SeekFrom::Start(ini)).map_err(|e| e.to_string())?;
    let mut buf = Vec::with_capacity((tam - ini) as usize);
    f.take(tam - ini).read_to_end(&mut buf).map_err(|e| e.to_string())?;
    // solo renglones enteros: lo que quedó a medio escribir viene en la próxima
    let fin = buf.iter().rposition(|&b| b == b'\n').map(|i| i + 1).unwrap_or(0);
    let mut ini_txt = 0;
    if cortado {
        ini_txt = buf[..fin].iter().position(|&b| b == b'\n').map(|i| i + 1).unwrap_or(0);
    }
    let trozo = &buf[ini_txt.min(fin)..fin];
    // el juego escribe en UTF-8 o en el idioma de Windows, según el Java
    let texto = match std::str::from_utf8(trozo) {
        Ok(t) => t.to_string(),
        Err(_) => trozo.iter().map(|&b| b as char).collect(),
    };
    Ok(json!({ "existe": true, "texto": texto, "hasta": ini + fin as u64, "nuevo": nuevo, "ruta": ruta.to_string_lossy() }))
}

/* ---------------------------------------------------------------- fotos --- */

#[tauri::command(async)]
pub fn casa_fotos(app: AppHandle, id: String) -> Value {
    let Some(j) = juego_de(&id) else { return json!({ "fotos": [] }) };
    let dir = j.join("screenshots");
    let _ = app.asset_protocol_scope().allow_directory(&dir, false);
    let mut v: Vec<(u64, String, u64)> = std::fs::read_dir(&dir)
        .map(|it| {
            it.filter_map(Result::ok)
                .filter(|e| e.path().extension().is_some_and(|x| x.eq_ignore_ascii_case("png") || x.eq_ignore_ascii_case("jpg")))
                .map(|e| (ms(&e.path()), e.file_name().to_string_lossy().to_string(), e.metadata().map(|m| m.len()).unwrap_or(0)))
                .collect()
        })
        .unwrap_or_default();
    v.sort_by(|a, b| b.0.cmp(&a.0));
    let portada = casas::casa(&id).map(|c| c.portada).unwrap_or_default();
    json!({
        "carpeta": dir,
        "portada": portada,
        "fotos": v.iter().map(|(t, n, s)| json!({ "archivo": n, "fecha": t, "tam": s, "ruta": dir.join(n) })).collect::<Vec<_>>()
    })
}

#[tauri::command(async)]
pub fn foto_copiar(id: String, archivo: String) -> Result<(), String> {
    let ruta = juego(&id)?.join("screenshots").join(suelto(&archivo)?);
    #[cfg(not(windows))]
    return crate::so::copiar_imagen(&ruta);
    #[cfg(windows)]
    powershell(&format!(
        "Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $i=[System.Drawing.Image]::FromFile({}); [System.Windows.Forms.Clipboard]::SetImage($i); $i.Dispose()",
        ps_txt(&ruta.to_string_lossy())
    ))
    .map(|_| ())
}

/* ---------------------------------------------------- texturas y shaders --- */

pub(crate) fn leer_zip_txt(zip: &mut zip::ZipArchive<std::fs::File>, nombre: &str) -> Option<String> {
    let mut f = zip.by_name(nombre).ok()?;
    let mut s = String::new();
    f.read_to_string(&mut s).ok()?;
    Some(s)
}

fn leer_zip_bytes(zip: &mut zip::ZipArchive<std::fs::File>, nombre: &str, max: u64) -> Option<Vec<u8>> {
    let mut f = zip.by_name(nombre).ok()?;
    if f.size() > max {
        return None;
    }
    let mut v = vec![];
    f.read_to_end(&mut v).ok()?;
    Some(v)
}

/// La descripción de un pack.mcmeta (puede venir como texto o como componentes de chat).
fn desc_mcmeta(t: &str) -> String {
    let Ok(v) = serde_json::from_str::<Value>(t.trim_start_matches('\u{feff}')) else { return String::new() };
    fn plano(d: &Value) -> String {
        match d {
            Value::String(s) => s.clone(),
            Value::Array(a) => a.iter().map(plano).collect(),
            Value::Object(o) => o.get("text").map(plano).unwrap_or_default() + &o.get("extra").map(plano).unwrap_or_default(),
            _ => String::new(),
        }
    }
    let s = plano(&v["pack"]["description"]);
    // los códigos de color de Minecraft (§a) no se ven
    let mut out = String::new();
    let mut salta = false;
    for ch in s.chars() {
        if salta {
            salta = false;
            continue;
        }
        if ch == '§' {
            salta = true;
            continue;
        }
        out.push(ch);
    }
    out.trim().to_string()
}

fn lista_opciones(opciones: &str, clave: &str) -> Vec<String> {
    opciones
        .lines()
        .find_map(|l| l.strip_prefix(&format!("{clave}:")))
        .and_then(|v| serde_json::from_str::<Vec<String>>(v.trim()).ok())
        .unwrap_or_default()
}

fn propiedad(texto: &str, clave: &str) -> String {
    texto.lines().find_map(|l| l.strip_prefix(&format!("{clave}="))).map(|v| v.trim().replace("\\:", ":").replace("\\\\", "\\")).unwrap_or_default()
}

#[tauri::command(async)]
pub fn casa_texturas(id: String) -> Result<Value, String> {
    let j = juego(&id)?;
    let opciones = std::fs::read_to_string(j.join("options.txt")).ok();
    let activos = opciones.as_deref().map(|o| lista_opciones(o, "resourcePacks")).unwrap_or_default();
    let mut packs = vec![];
    for e in std::fs::read_dir(j.join("resourcepacks")).into_iter().flatten().filter_map(Result::ok) {
        let p = e.path();
        let n = e.file_name().to_string_lossy().to_string();
        let (desc, icono);
        if p.is_dir() {
            if !p.join("pack.mcmeta").exists() {
                continue;
            }
            desc = std::fs::read_to_string(p.join("pack.mcmeta")).map(|t| desc_mcmeta(&t)).unwrap_or_default();
            icono = std::fs::read(p.join("pack.png")).ok().filter(|b| b.len() < 400_000);
        } else if n.to_lowercase().ends_with(".zip") {
            let Ok(mut z) = std::fs::File::open(&p).map_err(|_| ()).and_then(|f| zip::ZipArchive::new(f).map_err(|_| ())) else { continue };
            desc = leer_zip_txt(&mut z, "pack.mcmeta").map(|t| desc_mcmeta(&t)).unwrap_or_default();
            icono = leer_zip_bytes(&mut z, "pack.png", 400_000);
        } else {
            continue;
        }
        let pos = activos.iter().position(|a| a == &format!("file/{n}"));
        packs.push(json!({
            "archivo": n,
            "nombre": n.trim_end_matches(".zip").trim_end_matches(".ZIP"),
            "desc": desc,
            "icono": icono.map(|b| format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(b))),
            "on": pos.is_some(),
            "pos": pos.map(|x| x as i64).unwrap_or(-1),
        }));
    }
    // arriba el que gana: en options.txt el último de la lista es el de más arriba
    packs.sort_by(|a, b| b["pos"].as_i64().cmp(&a["pos"].as_i64()).then(a["nombre"].as_str().cmp(&b["nombre"].as_str())));
    let shaders: Vec<String> = std::fs::read_dir(j.join("shaderpacks"))
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .filter(|e| e.path().is_dir() || e.file_name().to_string_lossy().to_lowercase().ends_with(".zip"))
        .map(|e| e.file_name().to_string_lossy().to_string())
        .collect();
    let iris = std::fs::read_to_string(j.join("config").join("iris.properties")).unwrap_or_default();
    let cfg = leer_json(&ruta_config(&id)).unwrap_or(json!({}));
    let iris_hay = std::fs::read_dir(j.join("mods")).into_iter().flatten().filter_map(Result::ok).any(|e| {
        let n = e.file_name().to_string_lossy().to_lowercase();
        n.ends_with(".jar") && (n.starts_with("iris") || n.starts_with("oculus"))
    });
    Ok(json!({
        "opciones": opciones.is_some(),
        "packs": packs,
        "shaders": shaders,
        "shaderActual": propiedad(&iris, "shaderPack"),
        "shadersPrendidos": cfg["graficos"]["shaders"].as_bool().unwrap_or(false),
        "elegido": cfg["graficos"]["shaderElegido"],
        "iris": iris_hay,
    }))
}

/// `activos`: de arriba (gana) para abajo.
#[tauri::command(async)]
pub fn casa_texturas_guardar(id: String, activos: Vec<String>) -> Result<(), String> {
    let ruta = juego(&id)?.join("options.txt");
    let t = std::fs::read_to_string(&ruta).map_err(|_| "Abrí el juego una vez y después las ordenás acá.".to_string())?;
    let viejos = lista_opciones(&t, "resourcePacks");
    let mut lista: Vec<String> = viejos.into_iter().filter(|p| !p.starts_with("file/")).collect();
    if lista.is_empty() {
        lista.push("vanilla".into());
    }
    for a in activos.iter().rev() {
        lista.push(format!("file/{}", suelto(a)?));
    }
    let linea = format!("resourcePacks:{}", serde_json::to_string(&lista).unwrap());
    let mut hecho = false;
    let mut out: Vec<String> = t
        .lines()
        .map(|l| {
            if l.starts_with("resourcePacks:") {
                hecho = true;
                linea.clone()
            } else if l.starts_with("incompatibleResourcePacks:") {
                // si estaba marcado incompatible y lo prende igual, que no lo vuelva a sacar
                let inc: Vec<String> = lista_opciones(l, "incompatibleResourcePacks").into_iter().filter(|p| !lista.contains(p)).collect();
                format!("incompatibleResourcePacks:{}", serde_json::to_string(&inc).unwrap())
            } else {
                l.to_string()
            }
        })
        .collect();
    if !hecho {
        out.push(linea);
    }
    std::fs::write(&ruta, out.join("\n") + "\n").map_err(|e| e.to_string())
}

/// Elige el shader (o ninguno). Lo anota para el motor y, si se puede, ya lo deja en iris.properties.
#[tauri::command(async)]
pub fn casa_shader(id: String, archivo: Option<String>) -> Result<(), String> {
    if let Some(a) = &archivo {
        suelto(a)?;
    }
    let ruta = ruta_config(&id);
    let mut v = leer_json(&ruta).unwrap_or(json!({}));
    if !v["graficos"].is_object() {
        v["graficos"] = json!({});
    }
    v["graficos"]["shaders"] = json!(archivo.is_some());
    if let Some(a) = &archivo {
        v["graficos"]["shaderElegido"] = json!(a);
    }
    escribir_json(&ruta, &v)?;
    if let Some(j) = juego_de(&id) {
        let ip = j.join("config").join("iris.properties");
        if let Ok(t) = std::fs::read_to_string(&ip) {
            let mut lineas: Vec<String> = t.lines().filter(|l| !l.starts_with("enableShaders=") && !(archivo.is_some() && l.starts_with("shaderPack="))).map(String::from).collect();
            lineas.push(format!("enableShaders={}", archivo.is_some()));
            if let Some(a) = &archivo {
                lineas.push(format!("shaderPack={}", a.replace('\\', "\\\\").replace(':', "\\:")));
            }
            let _ = std::fs::write(&ip, lineas.join("\n") + "\n");
        }
    }
    Ok(())
}

/// Copia a la casa un archivo que soltaron encima (resource pack, shader o mod). El original queda.
#[tauri::command(async)]
pub fn casa_agregar_archivo(id: String, adonde: String, ruta: String) -> Result<String, String> {
    if !["resourcepacks", "shaderpacks", "mods"].contains(&adonde.as_str()) {
        return Err("Adónde?".into());
    }
    let origen = PathBuf::from(&ruta);
    let n = origen.file_name().map(|n| n.to_string_lossy().to_string()).ok_or("Sin nombre")?;
    let ext = n.rsplit('.').next().unwrap_or("").to_lowercase();
    let ok = match adonde.as_str() {
        "mods" => ext == "jar",
        _ => ext == "zip" || origen.is_dir(),
    };
    if !ok {
        return Err(if adonde == "mods" { "Tiene que ser un .jar." } else { "Tiene que ser un .zip." }.into());
    }
    let destino = juego(&id)?.join(&adonde);
    std::fs::create_dir_all(&destino).map_err(|e| e.to_string())?;
    if origen.is_dir() {
        copiar_carpeta(&origen, &destino.join(&n))?;
    } else {
        std::fs::copy(&origen, destino.join(&n)).map_err(|e| e.to_string())?;
    }
    Ok(n)
}

/// La ventanita de Windows para elegir un archivo o una carpeta (arriba de todo, para que no quede tapada).
#[tauri::command(async)]
pub fn elegir(titulo: String, filtro: Option<String>, carpeta: bool) -> Option<String> {
    #[cfg(not(windows))]
    return crate::so::elegir(&titulo, filtro.as_deref(), carpeta);
    #[cfg(windows)]
    elegir_windows(titulo, filtro, carpeta)
}

#[cfg(windows)]
fn elegir_windows(titulo: String, filtro: Option<String>, carpeta: bool) -> Option<String> {
    let dueno = "$f=New-Object System.Windows.Forms.Form -Property @{TopMost=$true;ShowInTaskbar=$false;Width=1;Height=1;StartPosition='CenterScreen'}; $f.Show(); $f.Hide();";
    let s = if carpeta {
        format!("Add-Type -AssemblyName System.Windows.Forms; {dueno} $d=New-Object System.Windows.Forms.FolderBrowserDialog; $d.Description={}; if($d.ShowDialog($f) -eq 'OK'){{$d.SelectedPath}}", ps_txt(&titulo))
    } else {
        format!(
            "Add-Type -AssemblyName System.Windows.Forms; {dueno} $d=New-Object System.Windows.Forms.OpenFileDialog; $d.Title={}; $d.Filter={}; if($d.ShowDialog($f) -eq 'OK'){{$d.FileName}}",
            ps_txt(&titulo),
            ps_txt(filtro.as_deref().unwrap_or("Todo|*.*"))
        )
    };
    powershell(&s).ok().map(|x| x.trim().to_string()).filter(|x| !x.is_empty())
}

/// Baja algo de Modrinth (resource pack, shader o mod) directo a la casa.
#[tauri::command(async)]
pub fn casa_bajar(id: String, adonde: String, url: String, archivo: String, sha1: Option<String>) -> Result<String, String> {
    if !["resourcepacks", "shaderpacks", "mods"].contains(&adonde.as_str()) {
        return Err("Adónde?".into());
    }
    if !url.starts_with("https://cdn.modrinth.com/") {
        return Err("Solo bajo de Modrinth.".into());
    }
    let n = suelto(&archivo)?.to_string();
    red::bajar(&url, &juego(&id)?.join(&adonde).join(&n), sha1.as_deref())?;
    if adonde == "mods" {
        anotar(&id, &format!("Agregué {n}"));
    }
    Ok(n)
}

pub fn copiar_carpeta(de: &Path, a: &Path) -> Result<u64, String> {
    std::fs::create_dir_all(a).map_err(|e| e.to_string())?;
    let mut total = 0;
    for e in std::fs::read_dir(de).map_err(|e| e.to_string())?.filter_map(Result::ok) {
        let p = e.path();
        let d = a.join(e.file_name());
        if p.is_dir() {
            total += copiar_carpeta(&p, &d)?;
        } else if e.file_name() != "session.lock" {
            total += std::fs::copy(&p, &d).map_err(|er| format!("{}: {er}", p.display()))?;
        }
    }
    Ok(total)
}

/* ------------------------------------------------------ mods y versiones --- */

pub(crate) fn valor_toml(t: &str, clave: &str) -> Option<String> {
    t.lines().map(str::trim).find_map(|l| {
        let r = l.strip_prefix(clave)?.trim_start();
        let r = r.strip_prefix('=')?.trim();
        let r = r.trim_start_matches(['"', '\'']);
        let fin = r.find(['"', '\''])?;
        Some(r[..fin].to_string())
    })
}

/// (nombre, versión) que el jar dice de sí mismo.
pub fn datos_mod(ruta: &Path) -> (String, String) {
    let Ok(mut z) = std::fs::File::open(ruta).map_err(|_| ()).and_then(|f| zip::ZipArchive::new(f).map_err(|_| ())) else { return (String::new(), String::new()) };
    for toml in ["META-INF/neoforge.mods.toml", "META-INF/mods.toml"] {
        if let Some(t) = leer_zip_txt(&mut z, toml) {
            let n = valor_toml(&t, "displayName").unwrap_or_default();
            let mut v = valor_toml(&t, "version").unwrap_or_default();
            if v.contains("${") {
                v = leer_zip_txt(&mut z, "META-INF/MANIFEST.MF")
                    .and_then(|m| m.lines().find_map(|l| l.strip_prefix("Implementation-Version:").map(|x| x.trim().to_string())))
                    .unwrap_or_default();
            }
            return (n, v);
        }
    }
    for j in ["fabric.mod.json", "quilt.mod.json"] {
        if let Some(t) = leer_zip_txt(&mut z, j) {
            let v: Value = serde_json::from_str(t.trim_start_matches('\u{feff}')).unwrap_or(json!({}));
            let q = &v["quilt_loader"];
            let n = v["name"].as_str().or(q["metadata"]["name"].as_str()).unwrap_or("").to_string();
            let ver = v["version"].as_str().or(q["version"].as_str()).unwrap_or("").to_string();
            return (n, ver);
        }
    }
    (String::new(), String::new())
}

pub(crate) fn jars(dir: &Path) -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = std::fs::read_dir(dir)
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .map(|e| e.path())
        .filter(|p| {
            let n = p.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
            p.is_file() && (n.ends_with(".jar") || n.ends_with(".jar.disabled"))
        })
        .collect();
    v.sort();
    v
}

#[tauri::command(async)]
pub fn casa_mods(id: String) -> Result<Value, String> {
    let j = juego(&id)?;
    let lista: Vec<Value> = jars(&j.join("mods"))
        .iter()
        .map(|p| {
            let n = p.file_name().unwrap().to_string_lossy().to_string();
            let (nombre, version) = datos_mod(p);
            json!({ "archivo": n, "nombre": if nombre.is_empty() { n.trim_end_matches(".disabled").trim_end_matches(".jar").to_string() } else { nombre }, "version": version, "on": !n.ends_with(".disabled"), "tam": p.metadata().map(|m| m.len()).unwrap_or(0) })
        })
        .collect();
    Ok(json!({ "mods": lista }))
}

fn primer_parrafo(md: &str) -> String {
    let t: String = md
        .lines()
        .map(|l| l.trim().trim_start_matches(['#', '-', '*', '>', ' ']).trim())
        .filter(|l| !l.is_empty() && !l.starts_with("!["))
        .take(2)
        .collect::<Vec<_>>()
        .join(" ");
    let t = t.replace("**", "").replace('`', "");
    if t.chars().count() > 170 {
        t.chars().take(167).collect::<String>() + "…"
    } else {
        t
    }
}

/// Qué mods tienen versión nueva en Modrinth para esta casa (mismo cargador y misma versión de Minecraft).
#[tauri::command(async)]
pub fn casa_novedades(id: String) -> Result<Value, String> {
    let c = casas::casa(&id).ok_or("No encuentro la casa.")?;
    if c.tipo.is_empty() {
        return Ok(json!({ "dueno": true, "lista": [] }));
    }
    let j = juego(&id)?;
    let mut por_sha = std::collections::HashMap::new();
    for p in jars(&j.join("mods")) {
        if let Some(s) = red::sha1_archivo(&p) {
            por_sha.insert(s, p.file_name().unwrap().to_string_lossy().to_string());
        }
    }
    if por_sha.is_empty() {
        return Ok(json!({ "lista": [] }));
    }
    let hashes: Vec<&String> = por_sha.keys().collect();
    let actuales = red::modrinth("/version_files", Some(&json!({ "hashes": hashes, "algorithm": "sha1" })))?;
    let cargador = c.cargador.to_lowercase();
    let nuevas = red::modrinth(
        "/version_files/update",
        Some(&json!({ "hashes": hashes, "algorithm": "sha1", "loaders": [cargador], "game_versions": [c.minecraft] })),
    )?;
    let mut lista = vec![];
    let mut proyectos = vec![];
    for (sha, archivo) in &por_sha {
        let (Some(a), Some(n)) = (actuales.get(sha), nuevas.get(sha)) else { continue };
        if a["id"] == n["id"] || n["date_published"].as_str() <= a["date_published"].as_str() {
            continue;
        }
        let files = n["files"].as_array().cloned().unwrap_or_default();
        let Some(f) = files.iter().find(|f| f["primary"].as_bool() == Some(true)).or(files.first()) else { continue };
        proyectos.push(n["project_id"].as_str().unwrap_or("").to_string());
        lista.push(json!({
            "archivo": archivo,
            "proyecto": n["project_id"],
            "de": a["version_number"],
            "a": n["version_number"],
            "cambio": primer_parrafo(n["changelog"].as_str().unwrap_or("")),
            "url": f["url"],
            "sha1": f["hashes"]["sha1"],
            "nuevo": f["filename"],
        }));
    }
    if !proyectos.is_empty() {
        let ids = serde_json::to_string(&proyectos).unwrap();
        let ruta = format!("/projects?ids={}", urlencode(&ids));
        if let Ok(Value::Array(ps)) = red::modrinth(&ruta, None) {
            for x in lista.iter_mut() {
                if let Some(p) = ps.iter().find(|p| p["id"] == x["proyecto"]) {
                    x["nombre"] = p["title"].clone();
                    x["icono"] = p["icon_url"].clone();
                }
            }
        }
    }
    Ok(json!({ "lista": lista }))
}

pub fn urlencode(s: &str) -> String {
    let mut o = String::new();
    for b in s.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => o.push(b as char),
            _ => o.push_str(&format!("%{b:02X}")),
        }
    }
    o
}

/// Baja las versiones nuevas elegidas. Antes guarda cómo estaba la casa.
#[tauri::command(async)]
pub fn casa_actualizar(id: String, cuales: Vec<Value>) -> Result<(), String> {
    let mods = juego(&id)?.join("mods");
    let nombres: Vec<String> = cuales.iter().map(|x| x["nombre"].as_str().or(x["archivo"].as_str()).unwrap_or("?").to_string()).collect();
    foto_mods(&id, &format!("Antes de actualizar {}", nombres.join(", ")), true)?;
    for x in &cuales {
        let (Some(url), Some(nuevo), Some(viejo)) = (x["url"].as_str(), x["nuevo"].as_str(), x["archivo"].as_str()) else { continue };
        red::bajar(url, &mods.join(suelto(nuevo)?), x["sha1"].as_str())?;
        if nuevo != viejo {
            let _ = std::fs::remove_file(mods.join(suelto(viejo)?));
        }
    }
    anotar(&id, &format!("Actualicé {}", nombres.join(", ")));
    foto_mods(&id, &format!("Actualicé {}", nombres.join(", ")), false)?;
    Ok(())
}

/* -------------------------------------------- cómo estaba antes (historial) --- */

fn dir_historial(id: &str) -> PathBuf {
    carpeta_casa(id).join("historial")
}

fn firma(dir: &Path) -> String {
    jars(dir).iter().map(|p| format!("{}:{}", p.file_name().unwrap().to_string_lossy(), p.metadata().map(|m| m.len()).unwrap_or(0))).collect::<Vec<_>>().join("|")
}

/// Guarda cómo están los mods ahora (con vínculos al mismo archivo: no ocupa lugar de nuevo).
/// Si es igual a la última foto, no hace nada salvo con `siempre`... que igual no duplica.
pub fn foto_mods(id: &str, texto: &str, _siempre: bool) -> Result<(), String> {
    let Some(j) = juego_de(id) else { return Ok(()) };
    let mods = j.join("mods");
    if !mods.exists() {
        return Ok(());
    }
    let f = firma(&mods);
    let h = dir_historial(id);
    let mut fotos = listar_fotos(id);
    if let Some(ult) = fotos.first() {
        if ult.2 == f {
            return Ok(());
        }
    }
    let ts = casas::ahora();
    let d = h.join(ts.to_string());
    std::fs::create_dir_all(&d).map_err(|e| e.to_string())?;
    for p in jars(&mods) {
        let destino = d.join(p.file_name().unwrap());
        if std::fs::hard_link(&p, &destino).is_err() {
            std::fs::copy(&p, &destino).map_err(|e| e.to_string())?;
        }
    }
    escribir_json(&d.join("nota.json"), &json!({ "fecha": ts, "texto": texto, "firma": f }))?;
    fotos.insert(0, (ts, texto.to_string(), f));
    for (ts, _, _) in fotos.iter().skip(15) {
        let _ = std::fs::remove_dir_all(h.join(ts.to_string()));
    }
    Ok(())
}

fn listar_fotos(id: &str) -> Vec<(u64, String, String)> {
    let mut v: Vec<(u64, String, String)> = std::fs::read_dir(dir_historial(id))
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .filter_map(|e| {
            let n = leer_json(&e.path().join("nota.json"))?;
            Some((n["fecha"].as_u64()?, n["texto"].as_str().unwrap_or("").to_string(), n["firma"].as_str().unwrap_or("").to_string()))
        })
        .collect();
    v.sort_by(|a, b| b.0.cmp(&a.0));
    v
}

/// Lo que pasó en la casa, para el libro y el historial.
fn anotar(id: &str, texto: &str) {
    let ruta = carpeta_casa(id).join("libro.json");
    let mut v = leer_json(&ruta).and_then(|v| v.as_array().cloned()).unwrap_or_default();
    v.insert(0, json!({ "fecha": casas::ahora(), "texto": texto }));
    v.truncate(60);
    let _ = escribir_json(&ruta, &json!(v));
}

#[tauri::command]
pub fn casa_anotar(id: String, texto: String) {
    anotar(&id, &texto);
}

#[tauri::command]
pub fn casa_historial(id: String) -> Value {
    let actual = juego_de(&id).map(|j| firma(&j.join("mods"))).unwrap_or_default();
    json!(listar_fotos(&id)
        .iter()
        .map(|(ts, t, f)| json!({ "ts": ts, "texto": t, "ahora": *f == actual, "mods": f.split('|').filter(|x| !x.is_empty()).count() }))
        .collect::<Vec<_>>())
}

/// El nombre de un mod sin la versión: "sodium-neoforge-0.6.13+mc1.21.1.jar" -> "sodium-neoforge".
pub(crate) fn base_mod(archivo: &str) -> String {
    let n = archivo.trim_end_matches(".jar").to_lowercase();
    let b: Vec<&str> = n.split(['-', '_', '+']).collect();
    let mut partes = vec![];
    for p in b {
        let es_version = p.chars().next().map(|c| c.is_ascii_digit()).unwrap_or(false) || p.starts_with("mc1") || p.starts_with("v1") || p.starts_with("v0");
        let es_cargador = ["neoforge", "forge", "fabric", "quilt"].iter().any(|l| p.strip_prefix(l).map(|r| r.trim_start_matches('v').chars().all(|c| c.is_ascii_digit())).unwrap_or(false));
        // lo de adelante ("1.21.1-neoforge-gemstones") se saltea; lo de atrás corta
        if es_version || es_cargador { if partes.is_empty() { continue } if es_version { break } continue }
        partes.push(p);
    }
    if partes.is_empty() { n } else { partes.join("-") }
}

pub(crate) fn lindo(base: &str) -> String {
    base.split('-').filter(|x| !x.is_empty()).map(|w| { let mut c = w.chars(); c.next().map(|f| f.to_uppercase().collect::<String>() + c.as_str()).unwrap_or_default() }).collect::<Vec<_>>().join(" ")
}

/// Qué cambió entre las dos últimas fotos de los mods: los que entraron, salieron y se actualizaron.
#[tauri::command(async)]
pub fn casa_cambios(id: String) -> Value {
    let fotos = listar_fotos(&id);
    let (Some(nueva), Some(vieja)) = (fotos.first(), fotos.get(1)) else { return Value::Null };
    let nombres = |f: &str| -> Vec<String> { f.split('|').filter(|x| !x.is_empty()).map(|x| x.rsplit_once(':').map(|(n, _)| n).unwrap_or(x).to_string()).collect() };
    let (a, b) = (nombres(&vieja.2), nombres(&nueva.2));
    let mut salieron: Vec<String> = a.iter().filter(|x| !b.contains(x)).cloned().collect();
    let mut entraron: Vec<String> = b.iter().filter(|x| !a.contains(x)).cloned().collect();
    let mut cambiaron = vec![];
    salieron.retain(|s| {
        let bs = base_mod(s);
        if let Some(i) = entraron.iter().position(|e| base_mod(e) == bs) {
            let e = entraron.remove(i);
            cambiaron.push(json!({"nombre": lindo(&bs), "de": s, "a": e}));
            false
        } else { true }
    });
    json!({
        "fecha": nueva.0, "antes": vieja.0, "texto": nueva.1,
        "entraron": entraron.iter().map(|x| lindo(&base_mod(x))).collect::<Vec<_>>(),
        "salieron": salieron.iter().map(|x| lindo(&base_mod(x))).collect::<Vec<_>>(),
        "cambiaron": cambiaron,
    })
}

#[tauri::command(async)]
pub fn casa_volver(id: String, ts: u64) -> Result<(), String> {
    let c = casas::casa(&id).ok_or("No encuentro la casa.")?;
    if c.tipo.is_empty() {
        return Err("Los mods de un servidor los pone el dueño: si volvés atrás no te deja entrar.".into());
    }
    let d = dir_historial(&id).join(ts.to_string());
    let nota = leer_json(&d.join("nota.json")).ok_or("Esa foto ya no está.")?;
    let mods = juego(&id)?.join("mods");
    let cuando = fecha_corta(ts);
    foto_mods(&id, &format!("Antes de volver a como estaba el {cuando}"), true)?;
    for p in jars(&mods) {
        std::fs::remove_file(&p).map_err(|e| format!("{}: {e}. ¿Está el juego abierto?", p.display()))?;
    }
    for p in jars(&d) {
        let destino = mods.join(p.file_name().unwrap());
        if std::fs::hard_link(&p, &destino).is_err() {
            std::fs::copy(&p, &destino).map_err(|e| e.to_string())?;
        }
    }
    let _ = nota;
    anotar(&id, &format!("Volví a como estaba el {cuando}"));
    Ok(())
}

pub fn fecha_corta(ms: u64) -> String {
    // sin zona horaria a mano: la pantalla muestra las fechas lindas, esto es solo para textos guardados
    let dias = (ms / 86_400_000) as i64;
    let (y, m, d) = civil(dias);
    const MES: [&str; 12] = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
    let _ = y;
    format!("{d} {}", MES[(m - 1) as usize])
}

fn civil(z: i64) -> (i64, i64, i64) {
    let z = z + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    (if m <= 2 { y + 1 } else { y }, m, d)
}

/* --------------------------------------------------------- copias del mundo --- */

pub fn mundo_de(id: &str) -> Option<PathBuf> {
    let l = leer_local(id)?;
    let n = l["mundo"].as_str().filter(|n| !n.is_empty())?;
    Some(juego_de(id)?.join("saves").join(n))
}

fn dir_copias(id: &str) -> PathBuf {
    carpeta_casa(id).join("copias")
}

fn indice_copias(id: &str) -> Vec<Value> {
    leer_json(&dir_copias(id).join("copias.json")).and_then(|v| v.as_array().cloned()).unwrap_or_default()
}

#[tauri::command(async)]
pub fn casa_copias(id: String) -> Value {
    let c = casas::casa(&id);
    let prefs = c.map(|c| c.prefs).unwrap_or(json!({}));
    let lista: Vec<Value> = indice_copias(&id).into_iter().filter(|x| dir_copias(&id).join(x["archivo"].as_str().unwrap_or("-")).exists()).collect();
    let total: u64 = lista.iter().filter_map(|x| x["tam"].as_u64()).sum();
    json!({
        "mundo": mundo_de(&id).map(|m| m.exists()).unwrap_or(false),
        "copias": lista,
        "total": total,
        "auto": prefs["copiaAuto"].as_bool().unwrap_or(true),
        "guardar": prefs["copiasGuardar"].as_u64().unwrap_or(10),
        "carpeta": dir_copias(&id),
    })
}

fn zipear(origen: &Path, destino: &Path) -> Result<u64, String> {
    let f = std::fs::File::create(destino).map_err(|e| e.to_string())?;
    let mut z = zip::ZipWriter::new(f);
    let op = zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Deflated).compression_level(Some(3)).large_file(true);
    fn andar(z: &mut zip::ZipWriter<std::fs::File>, base: &Path, dir: &Path, op: zip::write::SimpleFileOptions) -> Result<(), String> {
        for e in std::fs::read_dir(dir).map_err(|e| e.to_string())?.filter_map(Result::ok) {
            let p = e.path();
            let rel = p.strip_prefix(base).unwrap().to_string_lossy().replace('\\', "/");
            if p.is_dir() {
                z.add_directory(format!("{rel}/"), op).map_err(|e| e.to_string())?;
                andar(z, base, &p, op)?;
            } else if e.file_name() != "session.lock" {
                z.start_file(rel, op).map_err(|e| e.to_string())?;
                let mut f = std::fs::File::open(&p).map_err(|e| e.to_string())?;
                std::io::copy(&mut f, z).map_err(|e| e.to_string())?;
            }
        }
        Ok(())
    }
    andar(&mut z, origen, origen, op)?;
    z.finish().map_err(|e| e.to_string())?;
    Ok(destino.metadata().map(|m| m.len()).unwrap_or(0))
}

/// Copia del mundo como está ahora. Se queda con las últimas N y una por semana de las de antes.
#[tauri::command(async)]
pub fn casa_copiar(id: String, motivo: String) -> Result<Value, String> {
    let mundo = mundo_de(&id).filter(|m| m.exists()).ok_or("Esta casa no tiene un mundo propio para copiar.")?;
    let d = dir_copias(&id);
    std::fs::create_dir_all(&d).map_err(|e| e.to_string())?;
    let ts = casas::ahora();
    let archivo = format!("{ts}.zip");
    let parte = d.join(format!("{ts}.parte"));
    let tam = zipear(&mundo, &parte).inspect_err(|_| {
        let _ = std::fs::remove_file(&parte);
    })?;
    std::fs::rename(&parte, d.join(&archivo)).map_err(|e| e.to_string())?;
    let mut idx = indice_copias(&id);
    let nueva = json!({ "archivo": archivo, "fecha": ts, "motivo": motivo, "tam": tam });
    idx.insert(0, nueva.clone());
    let guardar = casas::casa(&id).and_then(|c| c.prefs["copiasGuardar"].as_u64()).unwrap_or(10) as usize;
    let mut semanas = std::collections::HashSet::new();
    let mut quedan = vec![];
    for (k, x) in idx.into_iter().enumerate() {
        let semana = x["fecha"].as_u64().unwrap_or(0) / (7 * 86_400_000);
        let queda = k < guardar || (semanas.len() < 8 && semanas.insert(semana));
        if queda {
            quedan.push(x);
        } else {
            let _ = std::fs::remove_file(d.join(x["archivo"].as_str().unwrap_or("-")));
        }
    }
    escribir_json(&d.join("copias.json"), &json!(quedan))?;
    Ok(nueva)
}

#[tauri::command(async)]
pub fn casa_volver_copia(id: String, archivo: String) -> Result<(), String> {
    let zipf = dir_copias(&id).join(suelto(&archivo)?);
    if !zipf.exists() {
        return Err("Esa copia ya no está.".into());
    }
    let mundo = mundo_de(&id).ok_or("Esta casa no tiene un mundo propio.")?;
    if mundo.join("session.lock").exists() && std::fs::OpenOptions::new().write(true).open(mundo.join("session.lock")).is_err() {
        return Err("El mundo está abierto en el juego: cerralo primero.".into());
    }
    let cuando = indice_copias(&id).iter().find(|x| x["archivo"] == archivo.as_str()).and_then(|x| x["fecha"].as_u64()).map(fecha_corta).unwrap_or_default();
    if mundo.exists() {
        casa_copiar(id.clone(), format!("antes de volver a la del {cuando}"))?;
        let viejo = mundo.with_extension("volviendo");
        let _ = std::fs::remove_dir_all(&viejo);
        std::fs::rename(&mundo, &viejo).map_err(|e| format!("No pude mover el mundo: {e}"))?;
        let r = zip::ZipArchive::new(std::fs::File::open(&zipf).map_err(|e| e.to_string())?).map_err(|e| e.to_string()).and_then(|mut z| z.extract(&mundo).map_err(|e| e.to_string()));
        if let Err(e) = r {
            let _ = std::fs::remove_dir_all(&mundo);
            let _ = std::fs::rename(&viejo, &mundo);
            return Err(format!("No pude sacar la copia: {e}"));
        }
        let _ = std::fs::remove_dir_all(&viejo);
    } else {
        zip::ZipArchive::new(std::fs::File::open(&zipf).map_err(|e| e.to_string())?).map_err(|e| e.to_string())?.extract(&mundo).map_err(|e| e.to_string())?;
    }
    anotar(&id, &format!("Volví el mundo a la copia del {cuando}"));
    Ok(())
}

/* ------------------------------------------------------- libro de arreglos --- */

fn mas_nuevo(dir: &Path, ext: &str) -> Option<PathBuf> {
    std::fs::read_dir(dir).ok()?.filter_map(Result::ok).map(|e| e.path()).filter(|p| p.extension().is_some_and(|x| x == ext)).max_by_key(|p| ms(p))
}

#[tauri::command(async)]
pub fn casa_arreglos(id: String) -> Value {
    let mut informes: Vec<Value> = std::fs::read_dir(carpeta_casa(&id).join("informes-doctor"))
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|x| x == "txt"))
        .map(|p| {
            let t = std::fs::read_to_string(&p).unwrap_or_default();
            let corto: String = t.lines().map(str::trim).filter(|l| !l.is_empty() && !l.chars().all(|c| c == '=' || c == '-')).take(6).collect::<Vec<_>>().join(" · ");
            json!({ "fecha": ms(&p), "texto": corto.chars().take(420).collect::<String>() })
        })
        .collect();
    informes.sort_by(|a, b| b["fecha"].as_u64().cmp(&a["fecha"].as_u64()));
    let libro = leer_json(&carpeta_casa(&id).join("libro.json")).unwrap_or(json!([]));
    let mut crash = Value::Null;
    let mut log = Value::Null;
    if let Some(j) = juego_de(&id) {
        if let Some(p) = mas_nuevo(&j.join("crash-reports"), "txt") {
            let t = std::fs::read_to_string(&p).unwrap_or_default();
            let desc = t.lines().find_map(|l| l.strip_prefix("Description:")).unwrap_or("").trim().to_string();
            crash = json!({ "fecha": ms(&p), "descripcion": desc });
        }
        let l = j.join("logs").join("latest.log");
        if l.exists() {
            log = json!({ "fecha": ms(&l) });
        }
    }
    json!({ "informes": informes, "libro": libro, "crash": crash, "log": log })
}

/// Saca del texto lo que no tiene por qué ver otro: el usuario de Windows, IPs, links ftp:// y tokens.
pub fn tapar(t: &str) -> String {
    let mut s = t.to_string();
    for var in ["USERPROFILE", "APPDATA", "LOCALAPPDATA"] {
        if let Ok(v) = std::env::var(var) {
            if v.len() > 3 {
                s = reemplazar_sin_mayus(&s, &v, &format!("%{var}%"));
                s = reemplazar_sin_mayus(&s, &v.replace('\\', "/"), &format!("%{var}%"));
            }
        }
    }
    let re_usr = regex::Regex::new(r"(?i)([a-z]:[\\/]+users[\\/]+|/home/)[^\\/\s'\x22]+").unwrap();
    s = re_usr.replace_all(&s, "${1}<usuario>").into_owned();
    for var in ["USERNAME", "USER"] {
        if let Ok(u) = std::env::var(var) {
            if u.len() >= 3 && u != "root" {
                s = reemplazar_sin_mayus(&s, &u, "<usuario>");
            }
        }
    }
    let re_ftp = regex::Regex::new(r"(?i)\b(?:s?ftps?|treehouse)://\S+").unwrap();
    s = re_ftp.replace_all(&s, "ftp://<oculto>").into_owned();
    let re_tok = regex::Regex::new(r"(?i)(--accessToken\s+|accessToken[\x22']?\s*[:=]\s*[\x22']?|Session ID is token:)[A-Za-z0-9._\-]+").unwrap();
    s = re_tok.replace_all(&s, "${1}<token>").into_owned();
    let re_ip = regex::Regex::new(r"(^|[\s/(=@\[,'\x22])((?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3})(:\d{2,5})?([\s)\],'\x22]|$)").unwrap();
    s = re_ip
        .replace_all(&s, |c: &regex::Captures| {
            let ip = &c[2];
            if ip == "127.0.0.1" || ip == "0.0.0.0" {
                c[0].to_string()
            } else {
                format!("{}<ip>{}{}", &c[1], c.get(3).map(|m| m.as_str()).unwrap_or(""), &c[4])
            }
        })
        .into_owned();
    s
}

fn reemplazar_sin_mayus(s: &str, que: &str, por: &str) -> String {
    let re = regex::Regex::new(&format!("(?i){}", regex::escape(que))).unwrap();
    re.replace_all(s, regex::NoExpand(por)).into_owned()
}

#[tauri::command(async)]
pub fn casa_subir_log(id: String, cual: String) -> Result<String, String> {
    let j = juego(&id)?;
    let ruta = if cual == "crash" { mas_nuevo(&j.join("crash-reports"), "txt").ok_or("No hay crash para subir.")? } else { j.join("logs").join("latest.log") };
    let bruto = std::fs::read(&ruta).map_err(|_| "No encuentro el log.".to_string())?;
    let t = String::from_utf8_lossy(&bruto);
    let lineas: Vec<&str> = t.lines().collect();
    let desde = lineas.len().saturating_sub(24_000);
    let mut texto = tapar(&lineas[desde..].join("\n"));
    if texto.len() > 9_000_000 {
        let corte = texto.len() - 9_000_000;
        let corte = (corte..texto.len()).find(|&i| texto.is_char_boundary(i)).unwrap_or(corte);
        texto = texto[corte..].to_string();
    }
    let r = red::cliente().post("https://api.mclo.gs/1/log").form(&[("content", texto)]).send().map_err(|e| format!("mclo.gs no contesta: {e}"))?;
    let v: Value = r.json().map_err(|e| e.to_string())?;
    if v["success"].as_bool() != Some(true) {
        return Err(format!("mclo.gs no lo aceptó: {}", v["error"].as_str().unwrap_or("sin motivo")));
    }
    let url = v["url"].as_str().unwrap_or("").to_string();
    anotar(&id, "Compartí el log en mclo.gs");
    Ok(url)
}

/* ---------------------------------------------------- acceso directo --- */

/// ICO con una sola imagen PNG adentro (Windows lo entiende desde Vista).
#[cfg_attr(not(windows), allow(dead_code))]
fn ico_de_png(png: &[u8]) -> Vec<u8> {
    let (w, h) = if png.len() > 24 { (u32::from_be_bytes(png[16..20].try_into().unwrap()), u32::from_be_bytes(png[20..24].try_into().unwrap())) } else { (0, 0) };
    let b = |x: u32| if x >= 256 { 0u8 } else { x as u8 };
    let mut v = vec![0, 0, 1, 0, 1, 0, b(w), b(h), 0, 0, 1, 0, 32, 0];
    v.extend_from_slice(&(png.len() as u32).to_le_bytes());
    v.extend_from_slice(&22u32.to_le_bytes());
    v.extend_from_slice(png);
    v
}

fn nombre_archivo(s: &str) -> String {
    let t: String = s.chars().map(|c| if "<>:\"/\\|?*".contains(c) || c.is_control() { ' ' } else { c }).collect();
    let t = t.trim().trim_end_matches('.').to_string();
    if t.is_empty() {
        if cfg!(tellurion) { "Mundo de Tellurion".into() } else { "Casa de Treehouse".into() }
    } else {
        t
    }
}

/// Crea (o saca) el acceso directo del escritorio que abre Treehouse directo en esta casa.
#[tauri::command(async)]
pub fn casa_acceso(id: String, nombre: String, icono: Option<String>, crear: bool) -> Result<Value, String> {
    let c = casas::casa(&id).ok_or("No encuentro la casa.")?;
    if let Some(viejo) = c.prefs["acceso"].as_str() {
        let _ = std::fs::remove_file(viejo);
    }
    if !crear {
        tocar_casa(&id, |c| {
            if let Some(o) = c.prefs.as_object_mut() {
                o.remove("acceso");
            }
        });
        return Ok(Value::Null);
    }
    #[cfg(not(windows))]
    let ruta = {
        let ico = carpeta_casa(&id).join("icono.png");
        if let Some(b64) = icono.as_deref().and_then(|s| s.split_once(',').map(|x| x.1.to_string())) {
            let png = base64::engine::general_purpose::STANDARD.decode(b64).map_err(|e| e.to_string())?;
            std::fs::write(&ico, png).map_err(|e| e.to_string())?;
        }
        crate::so::acceso_directo(&nombre_archivo(&nombre), &nombre, &format!("treehouse://jugar/{id}"), ico.exists().then_some(ico.as_path()))?
    };
    #[cfg(windows)]
    let ruta = casa_acceso_windows(&id, &nombre, icono)?;
    let r2 = ruta.clone();
    tocar_casa(&id, move |c| {
        if !c.prefs.is_object() {
            c.prefs = json!({});
        }
        c.prefs["acceso"] = json!(r2);
    });
    Ok(json!(ruta))
}

#[cfg(windows)]
fn casa_acceso_windows(id: &str, nombre: &str, icono: Option<String>) -> Result<String, String> {
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let ico = carpeta_casa(id).join("icono.ico");
    if let Some(b64) = icono.as_deref().and_then(|s| s.split_once(',').map(|x| x.1.to_string())) {
        let png = base64::engine::general_purpose::STANDARD.decode(b64).map_err(|e| e.to_string())?;
        std::fs::write(&ico, ico_de_png(&png)).map_err(|e| e.to_string())?;
    }
    let script = format!(
        "$d=[Environment]::GetFolderPath('Desktop'); $p=Join-Path $d ({} + '.lnk'); $s=(New-Object -ComObject WScript.Shell).CreateShortcut($p); $s.TargetPath={}; $s.Arguments={}; $s.WorkingDirectory={}; {} $s.Description={}; $s.Save(); $p",
        ps_txt(&nombre_archivo(nombre)),
        ps_txt(&exe.to_string_lossy()),
        ps_txt(&format!("treehouse://jugar/{id}")),
        ps_txt(&exe.parent().unwrap_or(Path::new(".")).to_string_lossy()),
        if ico.exists() { format!("$s.IconLocation={};", ps_txt(&format!("{},0", ico.to_string_lossy()))) } else { String::new() },
        ps_txt(&format!("Entrar a {nombre} con {}", crate::NOMBRE_APP)),
    );
    powershell(&script)
}

/* ---------------------------------------------------- ayudas para otros --- */

pub fn leer_zip_texto(ruta: &Path, nombre: &str) -> Option<String> {
    let mut z = zip::ZipArchive::new(std::fs::File::open(ruta).ok()?).ok()?;
    leer_zip_txt(&mut z, nombre)
}

pub fn escribir_archivo(ruta: &Path, datos: &[u8]) -> Result<(), String> {
    if let Some(p) = ruta.parent() {
        std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
    }
    let mut f = std::fs::File::create(ruta).map_err(|e| e.to_string())?;
    f.write_all(datos).map_err(|e| e.to_string())
}
