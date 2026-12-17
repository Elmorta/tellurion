// Carpetas de juego de casas que ya se borraron (.minecraft-treehouse-<id>): borrar una casa las deja
// a propósito (pueden tener mundos), pero ocupan GB. Treehouse las muestra y las manda a la papelera
// solo si la persona lo pide, una por una.
use crate::casas::todas;
use serde_json::{json, Value};
use std::path::{Path, PathBuf};

fn tam(p: &Path) -> u64 {
    let mut t = 0;
    let mut pila = vec![p.to_path_buf()];
    while let Some(d) = pila.pop() {
        let Ok(rd) = std::fs::read_dir(&d) else { continue };
        for e in rd.flatten() {
            let Ok(ft) = e.file_type() else { continue };
            if ft.is_symlink() { continue }
            if ft.is_dir() { pila.push(e.path()) } else if let Ok(m) = e.metadata() { t += m.len() }
        }
    }
    t
}

fn igual(a: &str, b: &str) -> bool {
    let n = |s: &str| s.replace('\\', "/").trim_end_matches('/').to_string();
    if cfg!(windows) { n(a).eq_ignore_ascii_case(&n(b)) } else { n(a) == n(b) }
}

fn huerfanas() -> Vec<PathBuf> {
    let cs = todas();
    let mut bases: Vec<PathBuf> = cs.iter().filter_map(|c| PathBuf::from(&c.carpeta_juego).parent().map(|p| p.to_path_buf())).collect();
    for v in ["APPDATA", "HOME"] { if let Some(a) = std::env::var_os(v) { bases.push(PathBuf::from(a)) } }
    bases.sort();
    bases.dedup();
    let mut r: Vec<PathBuf> = vec![];
    for b in bases {
        let Ok(rd) = std::fs::read_dir(&b) else { continue };
        for e in rd.flatten() {
            let n = e.file_name().to_string_lossy().to_string();
            if !n.starts_with(".minecraft-treehouse-c") { continue }
            let p = e.path();
            if !p.is_dir() || r.iter().any(|x| igual(&x.to_string_lossy(), &p.to_string_lossy())) { continue }
            // de una casa que sigue en la lista (o que se está armando): no se toca
            if cs.iter().any(|c| n.ends_with(&c.id) || (!c.carpeta_juego.is_empty() && igual(&c.carpeta_juego, &p.to_string_lossy()))) { continue }
            r.push(p);
        }
    }
    r
}

/// Las carpetas que quedaron de casas borradas: tamaño y mundos adentro.
#[tauri::command(async)]
pub fn casas_huerfanas() -> Value {
    let v: Vec<Value> = huerfanas().into_iter().map(|p| {
        let mundos: Vec<String> = std::fs::read_dir(p.join("saves")).map(|d| d.flatten().filter(|e| e.path().is_dir()).map(|e| e.file_name().to_string_lossy().to_string()).collect()).unwrap_or_default();
        let gb = (tam(&p) as f64 / 1073741824.0 * 100.0).round() / 100.0;
        json!({"ruta": p.to_string_lossy(), "nombre": p.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default(), "gb": gb, "mundos": mundos})
    }).collect();
    json!(v)
}

/// Manda una de esas carpetas a la papelera (se puede recuperar). Solo si sigue siendo huérfana.
#[tauri::command(async)]
pub fn huerfana_papelera(ruta: String) -> Result<(), String> {
    if !huerfanas().iter().any(|p| igual(&p.to_string_lossy(), &ruta)) {
        return Err("Esa carpeta ya no es de una casa borrada: no la toco.".into());
    }
    papelera(Path::new(&ruta))
}

#[cfg(windows)]
fn papelera(p: &Path) -> Result<(), String> {
    #[repr(C)]
    struct Operacion { ventana: isize, funcion: u32, desde: *const u16, hacia: *const u16, banderas: u16, cancelada: i32, nombres: *mut std::ffi::c_void, titulo: *const u16 }
    extern "system" { fn SHFileOperationW(op: *mut Operacion) -> i32; }
    use std::os::windows::ffi::OsStrExt;
    let mut desde: Vec<u16> = p.as_os_str().encode_wide().collect();
    desde.push(0);
    desde.push(0);
    // FO_DELETE con FOF_ALLOWUNDO (papelera) | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI
    let mut op = Operacion { ventana: 0, funcion: 3, desde: desde.as_ptr(), hacia: std::ptr::null(), banderas: 0x40 | 0x10 | 0x4 | 0x400, cancelada: 0, nombres: std::ptr::null_mut(), titulo: std::ptr::null() };
    let r = unsafe { SHFileOperationW(&mut op) };
    if r == 0 && op.cancelada == 0 && !p.exists() { Ok(()) } else { Err(format!("No pude mandarla a la papelera (código {r}). Puede que algo la esté usando.")) }
}

#[cfg(not(windows))]
fn papelera(p: &Path) -> Result<(), String> {
    let ok = std::process::Command::new("gio").arg("trash").arg(p).status().map(|s| s.success()).unwrap_or(false);
    if ok && !p.exists() { Ok(()) } else { Err("No pude mandarla a la papelera.".into()) }
}
