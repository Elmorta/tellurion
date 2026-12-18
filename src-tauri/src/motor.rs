// Corre la lógica del launcher viejo (motor/casa.ps1) para una casa y le pasa a la pantalla cada
// línea que escribe (JSON, ver motor/puente.ps1). Las respuestas a las preguntas vuelven por stdin.
use crate::casas::{carpeta_casa, tocar_casa};
use serde_json::{json, Value};
use std::collections::HashMap;
#[cfg(windows)]
use std::ffi::c_void;
use std::io::{BufRead, BufReader, Write};
#[cfg(windows)]
use std::os::windows::io::AsRawHandle;
use std::path::PathBuf;
use std::process::{Child, ChildStdin, Stdio};
use std::sync::{Arc, Mutex, OnceLock};
use tauri::{AppHandle, Emitter, Manager, State};

/// casa.ps1 sale con 10 cuando el dueño subió un pack nuevo mientras se jugaba: se corre de nuevo.
const REABRIR: i32 = 10;

#[derive(Default)]
pub struct Corriendo(Arc<Mutex<HashMap<String, (Child, Option<ChildStdin>)>>>);

impl Corriendo {
    pub fn alguno(&self) -> bool {
        !self.0.lock().unwrap_or_else(|e| e.into_inner()).is_empty()
    }

    /// Corta los PowerShell del motor; el juego que abrieron sigue (queda fuera del trabajo, ver abajo).
    pub fn cortar_todos(&self) {
        for (h, _) in self.0.lock().unwrap_or_else(|e| e.into_inner()).values_mut() {
            let _ = h.kill();
        }
    }
}

// Cada PowerShell del motor entra en un "trabajo" de Windows que muere con Treehouse: si Treehouse
// se cierra o se cae, Windows corta el motor y no queda escondido reabriendo el juego. Lo que el
// motor abre (Minecraft, el instalador) sale del trabajo solo, así el juego no se cierra con él.
#[cfg(windows)]
#[repr(C)]
#[derive(Default)]
struct LimitesBasicos {
    tiempo_proceso: i64,
    tiempo_trabajo: i64,
    banderas: u32,
    memoria_min: usize,
    memoria_max: usize,
    procesos: u32,
    afinidad: usize,
    prioridad: u32,
    planificacion: u32,
}

#[cfg(windows)]
#[repr(C)]
#[derive(Default)]
struct Limites {
    basicos: LimitesBasicos,
    io: [u64; 6],
    memoria_proceso: usize,
    memoria_trabajo: usize,
    pico_proceso: usize,
    pico_trabajo: usize,
}

#[cfg(windows)]
const MORIR_CON_TREEHOUSE: u32 = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
#[cfg(windows)]
const HIJOS_AFUERA: u32 = 0x1000; // JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK
#[cfg(windows)]
const LIMITES_EXTENDIDOS: i32 = 9; // JobObjectExtendedLimitInformation

#[cfg(windows)]
extern "system" {
    fn CreateJobObjectW(atributos: *const c_void, nombre: *const u16) -> isize;
    fn SetInformationJobObject(trabajo: isize, clase: i32, info: *const c_void, largo: u32) -> i32;
    fn AssignProcessToJobObject(trabajo: isize, proceso: isize) -> i32;
}

#[cfg(windows)]
fn trabajo() -> isize {
    static T: OnceLock<isize> = OnceLock::new();
    *T.get_or_init(|| unsafe {
        let t = CreateJobObjectW(std::ptr::null(), std::ptr::null());
        if t != 0 {
            let mut l = Limites::default();
            l.basicos.banderas = MORIR_CON_TREEHOUSE | HIJOS_AFUERA;
            SetInformationJobObject(t, LIMITES_EXTENDIDOS, &l as *const Limites as *const c_void, std::mem::size_of::<Limites>() as u32);
        }
        t
    })
}

pub fn carpeta_motor(app: &AppHandle) -> PathBuf {
    if let Ok(r) = app.path().resource_dir() {
        let m = r.join("motor");
        if m.join("casa.ps1").exists() {
            return m;
        }
    }
    // suelto (sin instalar): el motor va al lado del programa
    for r in crate::so::recursos() {
        let m = r.join("motor");
        if m.join("casa.ps1").exists() {
            return m;
        }
    }
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("..").join("motor")
}

/// Copia la lógica a la carpeta de la casa (siempre, así una versión nueva de Treehouse la actualiza).
fn preparar(app: &AppHandle, casa: &str) -> Result<PathBuf, String> {
    let dir = carpeta_casa(casa);
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    for f in ["casa.ps1", "puente.ps1", "jugar.ps1", "mods-por-ftp.ps1", "arreglar-modpack.ps1"] {
        std::fs::copy(carpeta_motor(app).join(f), dir.join(f)).map_err(|e| format!("{f}: {e}"))?;
    }
    // lo que el motor hace distinto en Linux (puente.ps1 lo carga solo ahí)
    if cfg!(not(windows)) {
        std::fs::copy(carpeta_motor(app).join("linux.ps1"), dir.join("linux.ps1")).map_err(|e| format!("linux.ps1: {e}"))?;
    }
    Ok(dir)
}

/// Desde cuándo está abierto el juego de cada casa (para contar el tiempo jugado).
fn sesiones() -> &'static Mutex<HashMap<String, std::time::Instant>> {
    static S: OnceLock<Mutex<HashMap<String, std::time::Instant>>> = OnceLock::new();
    S.get_or_init(Default::default)
}

/// El juego de esta casa se cerró: suma lo jugado y anota cuándo fue. Devuelve los segundos de esta vez.
fn cerrar_sesion(casa: &str) -> Option<u64> {
    let desde = sesiones().lock().unwrap_or_else(|e| e.into_inner()).remove(casa)?;
    let seg = desde.elapsed().as_secs();
    let ahora = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0);
    tocar_casa(casa, move |c| {
        if !c.prefs.is_object() {
            c.prefs = json!({});
        }
        c.prefs["jugado"] = json!(c.prefs["jugado"].as_u64().unwrap_or(0) + seg);
        c.prefs["veces"] = json!(c.prefs["veces"].as_u64().unwrap_or(0) + 1);
        c.prefs["ultima"] = json!(ahora);
    });
    Some(seg)
}

fn avisar(app: &AppHandle, casa: &str, mut dato: Value) {
    let tipo = dato["t"].as_str().unwrap_or("").to_string();
    match tipo.as_str() {
        "jugando" => {
            sesiones().lock().unwrap_or_else(|e| e.into_inner()).entry(casa.to_string()).or_insert_with(std::time::Instant::now);
        }
        // el juego se cerró (o el motor se cortó con el juego abierto): lo jugado hasta acá cuenta
        "cerrado" | "salio" => {
            if let Some(seg) = cerrar_sesion(casa) {
                dato["seg"] = json!(seg);
            }
        }
        _ => {}
    }
    let s = |k: &str| dato[k].as_str().unwrap_or("").to_string();
    match dato["t"].as_str() {
        Some("servidor") => {
            let (n, mc, ca, v, d) = (s("nombre"), s("minecraft"), s("cargador"), s("version"), s("direccion"));
            let mods = dato["mods"].as_u64().unwrap_or(0) as u32;
            tocar_casa(casa, move |c| {
                if !n.is_empty() {
                    c.nombre = n;
                }
                c.minecraft = mc;
                c.cargador = ca;
                c.version = v;
                c.direccion = d;
                c.mods = mods;
            });
        }
        Some("carpeta") => {
            let r = s("ruta");
            tocar_casa(casa, move |c| c.carpeta_juego = r);
        }
        Some("instalado") => {
            // la dirección por la que de verdad se entra desde esta compu (en la casa del dueño es la de la red local)
            let d = s("direccion");
            tocar_casa(casa, move |c| {
                c.instalada = true;
                if !d.is_empty() {
                    if !c.prefs.is_object() {
                        c.prefs = json!({});
                    }
                    c.prefs["dirJuego"] = json!(d);
                }
            });
            // cómo quedaron los mods antes de jugar (si cambiaron desde la última vez)
            let _ = crate::extra::foto_mods(casa, "Antes de jugar", false);
        }
        Some("cerrado") => {
            crate::mundos::adoptar_mundo_nuevo(casa);
            let auto = crate::casas::casa(casa).map(|c| c.prefs["copiaAuto"].as_bool() != Some(false)).unwrap_or(false);
            if auto && crate::extra::mundo_de(casa).is_some_and(|m| m.exists()) {
                let (a, c) = (app.clone(), casa.to_string());
                std::thread::spawn(move || {
                    let r = crate::extra::casa_copiar(c.clone(), "al cerrar el juego".into());
                    let _ = a.emit("copia", json!({ "casa": c, "ok": r.is_ok(), "error": r.err() }));
                });
            }
        }
        _ => {}
    }
    let _ = app.emit("motor", json!({ "casa": casa, "dato": dato }));
}

/// ¿Esta casa entra con la cuenta de Microsoft? Si el servidor pide original, sí; las casas propias
/// también (así se ve tu skin); los servidores piratas solo si se eligió en la casa.
fn con_cuenta(casa: &str) -> bool {
    let Some(c) = crate::casas::casa(casa) else { return false };
    match c.prefs["cuenta"].as_str() {
        Some("ms") => return true,
        Some("nick") => return false,
        _ => {}
    }
    if !c.tipo.is_empty() {
        return true;
    }
    let g = crate::leer_json(&carpeta_casa(casa).join("servidor-guardado.json")).unwrap_or(json!({}));
    g["manifiesto"]["pirata"].as_bool() == Some(false)
}

fn arrancar(app: &AppHandle, corriendo: &Arc<Mutex<HashMap<String, (Child, Option<ChildStdin>)>>>, casa: &str, accion: &str, enlace: &str, extra: &[String]) -> Result<(), String> {
    let dir = preparar(app, casa)?;
    let mut cmd = crate::so::ps();
    cmd.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(dir.join("casa.ps1"))
        .args(["-Accion", accion]);
    cmd.args(extra);
    // Tellurion arregla los mundos propios desde la app (arreglador.rs): el motor no reabre el juego en loop
    if cfg!(tellurion) { cmd.env("TREEHOUSE_ARREGLADOR", "1"); }
    for k in ["TREEHOUSE_MC_TOKEN", "TREEHOUSE_MC_UUID", "TREEHOUSE_MC_NOMBRE", "TREEHOUSE_ENLACE"] {
        cmd.env_remove(k);
    }
    // el enlace lleva usuario y clave: por variable de entorno, no a la vista en la lista de procesos
    if !enlace.is_empty() {
        cmd.env("TREEHOUSE_ENLACE", enlace);
    }
    if accion == "jugar" && con_cuenta(casa) {
        if let Some((t, u, n)) = crate::cuentas::para_jugar() {
            cmd.env("TREEHOUSE_MC_TOKEN", t).env("TREEHOUSE_MC_UUID", u).env("TREEHOUSE_MC_NOMBRE", n);
        }
    }
    cmd.current_dir(&dir)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let mut hijo = crate::so::sin_ventana(&mut cmd).spawn().map_err(|e| format!("No pude abrir PowerShell: {e}"))?;
    #[cfg(windows)]
    {
        let t = trabajo();
        if t != 0 {
            unsafe { AssignProcessToJobObject(t, hijo.as_raw_handle() as isize) };
        }
    }
    let salida = hijo.stdout.take().unwrap();
    let errores = hijo.stderr.take().unwrap();
    let entrada = hijo.stdin.take();
    corriendo.lock().unwrap_or_else(|e| e.into_inner()).insert(casa.to_string(), (hijo, entrada));

    let (a2, c2) = (app.clone(), casa.to_string());
    std::thread::spawn(move || {
        for l in BufReader::new(errores).split(b'\n').map_while(Result::ok) {
            let l = String::from_utf8_lossy(&l).trim().to_string();
            if !l.is_empty() {
                avisar(&a2, &c2, json!({ "t": "error", "m": l }));
            }
        }
    });

    let (app, corriendo, casa, accion, enlace, extra) = (app.clone(), corriendo.clone(), casa.to_string(), accion.to_string(), enlace.to_string(), extra.to_vec());
    std::thread::spawn(move || {
        for l in BufReader::new(salida).split(b'\n').map_while(Result::ok) {
            let l = String::from_utf8_lossy(&l).trim().to_string();
            if l.is_empty() {
                continue;
            }
            // lo que no es JSON lo escribió otro programa (Java, el instalador de NeoForge)
            let dato = serde_json::from_str::<Value>(&l).ok().filter(|v| v["t"].is_string()).unwrap_or_else(|| json!({ "t": "linea", "m": l }));
            avisar(&app, &casa, dato);
        }
        let codigo = corriendo
            .lock()
            .unwrap()
            .remove(&casa)
            .and_then(|(mut h, _)| h.wait().ok())
            .and_then(|s| s.code())
            .unwrap_or(-1);
        if codigo == REABRIR {
            if arrancar(&app, &corriendo, &casa, &accion, &enlace, &extra).is_ok() {
                return;
            }
        }
        avisar(&app, &casa, json!({ "t": "salio", "codigo": codigo }));
    });
    Ok(())
}

#[tauri::command]
pub fn motor_correr(app: AppHandle, estado: State<Corriendo>, casa: String, accion: String, enlace: Option<String>) -> Result<(), String> {
    if !["manifiesto", "instalar", "jugar"].contains(&accion.as_str()) {
        return Err("Acción desconocida".into());
    }
    if estado.0.lock().unwrap_or_else(|e| e.into_inner()).contains_key(&casa) {
        return Err("Esta casa ya está trabajando.".into());
    }
    if accion != "manifiesto" {
        crate::casas::asegurar_nombre(&casa)?;
    }
    arrancar(&app, &estado.0, &casa, &accion, enlace.as_deref().unwrap_or(""), &[])
}

/// Manda la skin elegida al receptor del dueño de un servidor (o vuelve a la de siempre).
#[tauri::command]
pub fn motor_skin(app: AppHandle, estado: State<Corriendo>, casa: String, borrar: bool) -> Result<(), String> {
    if estado.0.lock().unwrap_or_else(|e| e.into_inner()).contains_key(&casa) {
        return Err("Esta casa está trabajando: probá cuando termine.".into());
    }
    let mut extra = vec![];
    if borrar {
        extra.push("-Borrar".to_string());
    } else {
        let ruta = crate::carpeta_datos().join("skin.png");
        if !ruta.exists() {
            return Err("Primero elegí una skin.".into());
        }
        let fino = crate::leer_json(&crate::carpeta_datos().join("skin.json")).is_some_and(|v| v["modelo"] == "fino");
        extra.extend(["-Ruta".to_string(), ruta.to_string_lossy().to_string(), "-Modelo".to_string(), if fino { "fino" } else { "clasico" }.to_string()]);
    }
    arrancar(&app, &estado.0, &casa, "skin", "", &extra)
}

#[tauri::command]
pub fn motor_responder(estado: State<Corriendo>, casa: String, texto: String) -> Result<(), String> {
    let mut m = estado.0.lock().unwrap_or_else(|e| e.into_inner());
    let (_, entrada) = m.get_mut(&casa).ok_or("La casa ya no está trabajando.")?;
    let e = entrada.as_mut().ok_or("Sin entrada")?;
    writeln!(e, "{}", texto.replace(['\r', '\n'], " ")).and_then(|_| e.flush()).map_err(|e| e.to_string())
}

/// Corta PowerShell y lo que abrió (instalador, descargas), pero no el juego ya abierto.
/// `taskkill /T` se llevaba también el juego, porque el java del juego cuelga del motor.
#[cfg(windows)]
const CORTAR_SIN_JUEGO: &str = r#"param([int]$Raiz)
$todos = @(Get-CimInstance Win32_Process | Select-Object ProcessId, ParentProcessId, Name, CommandLine)
function Get-Hijos([int]$p) { foreach ($x in $todos) { if ($x.ParentProcessId -eq $p -and $x.ProcessId -ne $p) { $x; Get-Hijos $x.ProcessId } } }
$lista = @(Get-Hijos $Raiz)
$juego = @($lista | Where-Object { $_.Name -match '^javaw?\.exe$' -and [string]$_.CommandLine -match '--gameDir' })
$queda = @{}; foreach ($j in $juego) { $queda[$j.ProcessId] = 1; foreach ($h in @(Get-Hijos $j.ProcessId)) { $queda[$h.ProcessId] = 1 } }
[array]::Reverse($lista)
foreach ($x in $lista) { if (-not $queda.ContainsKey($x.ProcessId)) { Stop-Process -Id $x.ProcessId -Force -ErrorAction SilentlyContinue } }
Stop-Process -Id $Raiz -Force -ErrorAction SilentlyContinue"#;

#[tauri::command(async)]
pub fn motor_cortar(estado: State<Corriendo>, casa: String) -> Result<(), String> {
    let pid = estado.0.lock().unwrap_or_else(|e| e.into_inner()).get(&casa).map(|(h, _)| h.id());
    let Some(pid) = pid else { return Ok(()) };
    #[cfg(windows)]
    {
        let mut c = crate::so::ps();
        c.args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"])
            .arg(format!("& {{ {CORTAR_SIN_JUEGO} }} -Raiz {pid}"));
        let _ = crate::so::sin_ventana(&mut c).status();
    }
    #[cfg(not(windows))]
    {
        // en Linux se corta solo el motor (sus descargas mueren con él; el juego queda)
        if let Some((h, _)) = estado.0.lock().unwrap_or_else(|e| e.into_inner()).get_mut(&casa) {
            let _ = h.kill();
        }
        let _ = pid;
    }
    Ok(())
}

/// Cerrar Treehouse aunque haya algo andando (la pantalla ya avisó). El juego abierto sigue.
#[tauri::command]
pub fn salir(app: AppHandle, estado: State<Corriendo>) {
    SALIENDO.store(true, std::sync::atomic::Ordering::SeqCst);
    crate::guardar_ventana(&app);
    estado.cortar_todos();
    app.exit(0);
}

pub static SALIENDO: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
