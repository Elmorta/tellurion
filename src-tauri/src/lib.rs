/// Nombre visible de la app (build.rs): "Tellurion" con TELLURION=1, si no "Treehouse". No usar para rutas.
pub const NOMBRE_APP: &str = env!("NOMBRE_APP");

mod actualizar;
mod cargadores;
mod casas;
mod arreglador;
mod avanzado;
mod chequeo;
mod limpiar;
mod cuentas;
mod exige;
mod extra;
mod importar;
mod loro;
mod motor;
mod mundos;
mod ping;
mod video;
mod red;
mod so;
mod taller;
mod texturas;

use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;

/// El link treehouse:// con el que se abrió Treehouse (la pantalla lo pide cuando está lista).
static ENLACE: Mutex<Option<String>> = Mutex::new(None);

/// %APPDATA%\Treehouse: las casas, el jugador y el jar de las texturas si hubo que bajarlo.
pub fn carpeta_datos() -> PathBuf {
    let base = std::env::var("APPDATA").unwrap_or_else(|_| ".".into());
    PathBuf::from(base).join("Treehouse")
}

/// Lee un JSON aunque lo haya escrito PowerShell con BOM.
pub fn leer_json(ruta: &std::path::Path) -> Option<serde_json::Value> {
    let t = std::fs::read_to_string(ruta).ok()?;
    serde_json::from_str(t.trim_start_matches('\u{feff}')).ok()
}

pub fn escribir_json(ruta: &std::path::Path, v: &serde_json::Value) -> Result<(), String> {
    if let Some(p) = ruta.parent() {
        std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
    }
    let t = serde_json::to_string_pretty(v).map_err(|e| e.to_string())?;
    let tmp = ruta.with_extension("tmp");
    std::fs::write(&tmp, t).map_err(|e| e.to_string())?;
    std::fs::rename(&tmp, ruta).map_err(|e| e.to_string())
}

/// Abre lo que pide la pantalla, pero solo cosas inofensivas: páginas https,
/// carpetas que existen y archivos de texto o imagen. Un ejecutable o un
/// esquema raro (file:, ms-settings:, ...) no se lanza: se abre su carpeta.
#[tauri::command]
fn abrir_carpeta(ruta: String) -> Result<(), String> {
    so::abrir(&abrible(&ruta)?)
}

fn abrible(ruta: &str) -> Result<String, String> {
    let r = ruta.trim();
    if r.starts_with("https://") && !r.chars().any(|c| c.is_whitespace() || c == '"') {
        return Ok(r.to_string());
    }
    // \\servidor\x o //servidor/x: Windows intentaría entrar por SMB y mandaría el hash de la sesión
    if r.contains("://") || r.is_empty() || r.starts_with("\\\\") || r.starts_with("//") {
        return Err("No abro esa dirección.".into());
    }
    let p = std::path::Path::new(r);
    if p.is_dir() {
        return Ok(r.to_string());
    }
    if p.is_file() {
        const SEGUROS: [&str; 12] = ["txt", "log", "json", "toml", "cfg", "properties", "png", "jpg", "jpeg", "gif", "webp", "md"];
        let ext = p.extension().and_then(|e| e.to_str()).unwrap_or("").to_ascii_lowercase();
        if SEGUROS.contains(&ext.as_str()) {
            return Ok(r.to_string());
        }
        if let Some(d) = p.parent() {
            return Ok(d.to_string_lossy().into_owned());
        }
    }
    Err("No encuentro esa carpeta.".into())
}

fn ruta_treehouse() -> PathBuf {
    carpeta_datos().join("treehouse.json")
}

/// Avisos, silencios y demás cosas de Treehouse entero (no de una casa).
/// La pantalla ya cargó: lo primero que pide (ui/arranque.js) son las texturas.
static LISTA: AtomicBool = AtomicBool::new(false);

pub fn pantalla_lista() {
    if !LISTA.swap(true, Ordering::SeqCst) {
        anotar("pantalla lista");
    }
}

/// Cada paso del arranque a %APPDATA%\Treehouse\arranque.log: si en otra compu la ventana no aparece, ahí se ve hasta dónde llegó.
fn anotar(paso: &str) {
    use std::io::Write;
    let _ = std::fs::create_dir_all(carpeta_datos());
    let ruta = carpeta_datos().join("arranque.log");
    let nuevo = paso.starts_with("arranca");
    let f = std::fs::OpenOptions::new().create(true).write(true).append(!nuevo).truncate(nuevo).open(ruta);
    if let Ok(mut f) = f {
        let s = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0);
        let _ = writeln!(f, "{s} {paso}");
    }
}

use so::cartel;

const WEBVIEW2: &str = "https://go.microsoft.com/fwlink/p/?LinkId=2124703";

/// Si a los 40 segundos la pantalla no cargó (en una Windows 11 pasó: corría sin ventana y el
/// instalador no la podía cerrar), avisa qué hacer y se cierra sola para poder abrirla o reinstalarla.
fn vigilar_arranque() {
    std::thread::spawn(|| {
        std::thread::sleep(std::time::Duration::from_secs(40));
        if LISTA.load(Ordering::SeqCst) {
            return;
        }
        anotar("la pantalla no cargo en 40 s");
        if cfg!(not(windows)) {
            cartel(&format!("{NOMBRE_APP} no pudo abrir su ventana.\n\nAbrilo desde una terminal escribiendo:\n\n    treehouse\n\ny fijate qué dice. Si la ventana queda en blanco, probá con:\n\n    WEBKIT_DISABLE_COMPOSITING_MODE=1 treehouse"), false);
            anotar("cerrada: la ventana no cargo (linux)");
            std::process::exit(2);
        }
        let si = cartel(
            &format!("{NOMBRE_APP} no pudo abrir su ventana.\n\nCasi siempre es el WebView2 de Windows (lo que usa {NOMBRE_APP} para mostrarse) o un antivirus que lo frena.\n\n¿Abro la página de Microsoft para instalar el WebView2? Después volvé a abrir {NOMBRE_APP}.\n\nSi sigue igual, mandale al que te pasó {NOMBRE_APP} el archivo %APPDATA%\\Treehouse\\arranque.log."),
            true,
        );
        if si {
            let _ = so::abrir(WEBVIEW2);
        }
        anotar(if si { "cerrada: fue a bajar el WebView2" } else { "cerrada: no quiso el WebView2" });
        std::process::exit(2);
    });
}

#[cfg(windows)]
#[link(name = "user32")]
extern "system" {
    fn GetForegroundWindow() -> isize;
}

/// ¿Hay otro programa a pantalla completa adelante (un juego como Fortnite, una presentación)?
/// Windows lo dice con SHQueryUserNotificationState: 2 = ocupado/pantalla completa, 3 = juego D3D a pantalla completa.
#[tauri::command]
fn pantalla_ocupada() -> bool {
    #[cfg(windows)]
    {
        extern "system" { fn SHQueryUserNotificationState(estado: *mut i32) -> i32; }
        let mut e = 0i32;
        if unsafe { SHQueryUserNotificationState(&mut e) } == 0 { return e == 2 || e == 3 }
    }
    false
}

/// El ícono de la barra de tareas se llena con lo que va bajando/instalando (None = se apaga).
#[tauri::command]
fn ventana_progreso(app: tauri::AppHandle, pct: Option<f64>) {
    use tauri::Manager;
    use tauri::window::{ProgressBarState, ProgressBarStatus};
    if let Some(v) = app.get_webview_window("main") {
        let _ = v.set_progress_bar(ProgressBarState {
            status: Some(if pct.is_some() { ProgressBarStatus::Normal } else { ProgressBarStatus::None }),
            progress: pct.map(|p| p.clamp(0.0, 100.0) as u64),
        });
    }
}

/// Mientras se juega, Treehouse se puede correr del medio (minimizada no dibuja nada); al cerrar el juego vuelve.
#[tauri::command]
fn ventana(app: tauri::AppHandle, accion: String) -> bool {
    use tauri::Manager;
    let Some(v) = app.get_webview_window("main") else { return false };
    match accion.as_str() {
        // ¿Treehouse es la ventana de adelante?
        "foco" => {
            #[cfg(windows)]
            let adelante = v.hwnd().map(|h| h.0 as isize == unsafe { GetForegroundWindow() }).unwrap_or(true);
            #[cfg(not(windows))]
            let adelante = v.is_focused().unwrap_or(true);
            return adelante && v.is_visible().unwrap_or(true) && !v.is_minimized().unwrap_or(false);
        }
        "minimizar" => {
            let _ = v.minimize();
        }
        // que el ícono de la barra de tareas titile (un amigo entró y Treehouse está atrás)
        "atencion" => {
            let _ = v.request_user_attention(Some(tauri::UserAttentionType::Informational));
        }
        "volver" => {
            let _ = v.unminimize();
            let _ = v.show();
            let _ = v.set_focus();
        }
        _ => {}
    }
    true
}

/// guarda dónde y de qué tamaño quedó la ventana, para abrirla igual la próxima vez
pub fn guardar_ventana(app: &tauri::AppHandle) {
    use tauri::Manager;
    let Some(v) = app.get_webview_window("main") else { return };
    if v.is_minimized().unwrap_or(false) { return }
    let max = v.is_maximized().unwrap_or(false);
    let (Ok(p), Ok(t)) = (v.outer_position(), v.inner_size()) else { return };
    let mut j = leer_json(&ruta_treehouse()).unwrap_or(serde_json::json!({}));
    let prev = j["ventana"].clone();
    // maximizada: se guarda solo eso y se deja el tamaño normal que ya estaba
    j["ventana"] = if max && prev.is_object() {
        let mut x = prev; x["max"] = serde_json::json!(true); x
    } else {
        serde_json::json!({"x": p.x, "y": p.y, "w": t.width, "h": t.height, "max": max})
    };
    let _ = escribir_json(&ruta_treehouse(), &j);
}

fn poner_ventana(v: &tauri::WebviewWindow) {
    let j = leer_json(&ruta_treehouse()).unwrap_or(serde_json::json!({}));
    let g = &j["ventana"];
    let (Some(x), Some(y), Some(w), Some(h)) = (g["x"].as_i64(), g["y"].as_i64(), g["w"].as_u64(), g["h"].as_u64()) else { return };
    if w < 600 || h < 400 { return }
    // solo si la esquina de arriba (con margen) cae en alguna pantalla conectada
    let dentro = v.available_monitors().unwrap_or_default().iter().any(|m| {
        let (mp, ms) = (m.position(), m.size());
        let (cx, cy) = (x + 60, y + 20);
        cx >= mp.x as i64 && cy >= mp.y as i64 && cx < mp.x as i64 + ms.width as i64 && cy < mp.y as i64 + ms.height as i64
    });
    if !dentro { return }
    let _ = v.set_size(tauri::PhysicalSize::new(w as u32, h as u32));
    let _ = v.set_position(tauri::PhysicalPosition::new(x as i32, y as i32));
    if g["max"].as_bool().unwrap_or(false) { let _ = v.maximize(); }
}

#[tauri::command]
fn ajustes() -> serde_json::Value {
    let t = leer_json(&ruta_treehouse()).unwrap_or(serde_json::json!({}));
    serde_json::json!({
        "ajustes": t["ajustes"],
        "microsoftClientId": t["microsoftClientId"],
        "actualizaciones": actualizar::adonde(),
        "version": env!("CARGO_PKG_VERSION"),
    })
}

#[tauri::command]
fn ajuste_guardar(clave: String, valor: serde_json::Value) -> Result<(), String> {
    let mut t = leer_json(&ruta_treehouse()).unwrap_or(serde_json::json!({}));
    if ["microsoftClientId", "actualizaciones"].contains(&clave.as_str()) {
        t[clave] = valor;
    } else {
        if !t["ajustes"].is_object() {
            t["ajustes"] = serde_json::json!({});
        }
        t["ajustes"][clave] = valor;
    }
    escribir_json(&ruta_treehouse(), &t)
}

#[tauri::command]
fn enlace_pendiente() -> Option<String> {
    ENLACE.lock().unwrap_or_else(|e| e.into_inner()).take()
}

fn llego_enlace(app: &tauri::AppHandle, url: String) {
    use tauri::{Emitter, Manager};
    if !url.starts_with("treehouse:") {
        return;
    }
    *ENLACE.lock().unwrap_or_else(|e| e.into_inner()) = Some(url.clone());
    if let Some(v) = app.get_webview_window("main") {
        if std::env::var_os("TREEHOUSE_OCULTO").is_none() {
            let _ = v.show();
            let _ = v.unminimize();
            let _ = v.set_focus();
        }
    }
    let _ = app.emit("enlace", url);
}

/// Una foto para verla grande (data: URL).
#[tauri::command(async)]
fn archivo_data(ruta: String) -> Result<String, String> {
    use base64::Engine;
    let p = std::path::Path::new(&ruta);
    let ext = p.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    let tipo = match ext.as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        _ => return Err("Solo imágenes.".into()),
    };
    let b = std::fs::read(p).map_err(|e| e.to_string())?;
    Ok(format!("data:{tipo};base64,{}", base64::engine::general_purpose::STANDARD.encode(b)))
}

/// La RAM de verdad (el navegador no deja ver más de 8 GB).
#[tauri::command]
fn compu() -> serde_json::Value {
    serde_json::json!({ "ramGB": so::ram_gb() })
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    so::preparar_entorno();
    anotar(&format!("arranca v{}", env!("CARGO_PKG_VERSION")));
    std::panic::set_hook(Box::new(|p| anotar(&format!("se rompio: {p}"))));
    if std::env::var_os("TREEHOUSE_OCULTO").is_none() {
        vigilar_arranque();
    }
    let base = tauri::Builder::default();
    // una sola Treehouse: si la abren otra vez (o con un link treehouse://), le pasa el link a la abierta.
    // La copia escondida de pruebas (TREEHOUSE_OCULTO=1) no se anota: así se puede probar con la del usuario abierta.
    let base = if std::env::var_os("TREEHOUSE_OCULTO").is_some() { base } else { base.plugin(tauri_plugin_single_instance::init(|app, args, _| {
            use tauri::Manager;
            match args.iter().find(|a| a.starts_with("treehouse:")) {
                Some(u) => llego_enlace(app, u.clone()),
                None => {
                    if let Some(v) = app.get_webview_window("main") {
                        let _ = v.show();
                        let _ = v.unminimize();
                        let _ = v.set_focus();
                    }
                }
            }
        })) };
    let hecho = base
        .plugin(tauri_plugin_deep_link::init())
        .plugin(tauri_plugin_updater::Builder::new().build())
        .manage(motor::Corriendo::default())
        // la ventana nace oculta y se muestra acá; TREEHOUSE_OCULTO=1 la deja oculta (pruebas sin tapar la pantalla)
        .setup(|app| {
            use tauri::Manager;
            anotar("ventana creada");
            #[cfg(tellurion)]
            if let Some(v) = app.get_webview_window("main") { let _ = v.set_title(NOMBRE_APP); }
            if std::env::var_os("TREEHOUSE_OCULTO").is_none() {
                if let Some(v) = app.get_webview_window("main") {
                    poner_ventana(&v);
                    v.show()?;
                    anotar("ventana mostrada");
                }
            }
            {
                use tauri_plugin_deep_link::DeepLinkExt;
                // instalado lo anota el instalador; suelto (o en pruebas) se anota acá, para este usuario
                let _ = app.deep_link().register("treehouse");
                if let Ok(Some(us)) = app.deep_link().get_current() {
                    if let Some(u) = us.first() {
                        *ENLACE.lock().unwrap_or_else(|e| e.into_inner()) = Some(u.to_string());
                    }
                }
                let a = app.handle().clone();
                app.deep_link().on_open_url(move |e| {
                    if let Some(u) = e.urls().first() {
                        llego_enlace(&a, u.to_string());
                    }
                });
            }
            if let Some(u) = std::env::args().find(|a| a.starts_with("treehouse:")) {
                *ENLACE.lock().unwrap_or_else(|e| e.into_inner()) = Some(u);
            }
            loro::arrancar(app.handle().clone());
            Ok(())
        })
        // no se cierra de una: la pantalla pregunta (y avisa si el juego o una casa siguen andando)
        .on_window_event(|ventana, evento| {
            use tauri::{Emitter, Manager};
            if let tauri::WindowEvent::CloseRequested { api, .. } = evento {
                // siempre pregunta antes de cerrar; si la pantalla no contesta (trabada), un segundo
                // pedido en menos de 2 s con nada andando cierra igual, para que nunca quede sin salida
                static ULTIMO: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
                let ahora = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0);
                let antes = ULTIMO.swap(ahora, std::sync::atomic::Ordering::SeqCst);
                let alguno = ventana.state::<motor::Corriendo>().alguno();
                if !motor::SALIENDO.load(std::sync::atomic::Ordering::SeqCst) && (alguno || ahora.saturating_sub(antes) > 2000) {
                    api.prevent_close();
                    let _ = ventana.unminimize();
                    let _ = ventana.set_focus();
                    let _ = ventana.emit("cerrar-pedido", ());
                }
            }
        })
        .invoke_handler(tauri::generate_handler![
            abrir_carpeta,
            compu,
            ajustes,
            ajuste_guardar,
            enlace_pendiente,
            archivo_data,
            casas::casa_pref,
            casas::casa_portada,
            extra::casa_fotos,
            extra::foto_copiar,
            extra::casa_texturas,
            extra::casa_texturas_guardar,
            extra::casa_shader,
            extra::casa_agregar_archivo,
            extra::casa_bajar,
            extra::elegir,
            extra::casa_mods,
            extra::casa_novedades,
            extra::casa_actualizar,
            extra::casa_historial,
            extra::casa_volver,
            extra::casa_anotar,
            extra::casa_copias,
            extra::casa_copiar,
            extra::casa_volver_copia,
            extra::casa_arreglos,
            extra::casa_subir_log,
            extra::casa_acceso,
            extra::casa_registro,
            ventana,
            cargadores::versiones_minecraft,
            cargadores::cargadores_para,
            mundos::casa_mundos,
            mundos::casa_mundo_elegir,
            mundos::casa_ip,
            mundos::casa_mundo_nuevo,
            mundos::mundo_traer,
            mundos::casa_mundo_info,
            cuentas::cuentas,
            cuentas::cuenta_elegir,
            cuentas::cuenta_sacar,
            cuentas::cuenta_codigo,
            cuentas::cuenta_esperar,
            cuentas::skin_actual,
            cuentas::skin_guardar,
            cuentas::skin_de_archivo,
            cuentas::skin_a_microsoft,
            cuentas::skin_a_locales,
            cuentas::cara,
            importar::importar_buscar,
            importar::importar_traer,
            taller::pared_leer,
            taller::pared_guardar,
            taller::taller_leer,
            taller::taller_guardar,
            taller::pack_resolver,
            taller::pack_casa,
            taller::pack_revisar,
            taller::pack_exportar,
            taller::casa_textos,
            taller::pack_importar,
            taller::zip_curseforge,
            taller::pack_curseforge,
            taller::pack_modrinth,
            taller::casa_mods_modrinth,
            taller::mod_ficha,
            loro::loro_estado,
            loro::loro_token,
            loro::loro_videos,
            loro::loro_emparejar_otra_vez,
            loro::loro_olvidar,
            loro::loro_revisar,
            loro::loro_revisar_guardar,
            actualizar::buscar_actualizacion,
            actualizar::instalar_actualizacion,
            red::modrinth_pedir,
            motor::motor_skin,
            casas::estado,
            casas::casa_arbol,
            casas::jugador_guardar,
            casas::casa_nueva,
            casas::casa_borrar,
            casas::casa_config,
            chequeo::casa_chequeo,
            arreglador::casa_diagnostico,
            arreglador::casa_reparar,
            avanzado::casa_carpeta_juego,
            avanzado::casa_configs,
            avanzado::casa_config_leer,
            avanzado::casa_config_guardar,
            cargadores::versiones_todas,
            importar::importar_detectar,
            importar::importar_suelto,
            importar::importar_link,
            importar::importar_instancia_zip,
            chequeo::casa_tiempos, chequeo::casa_caida, chequeo::memoria_ahora, chequeo::aliviar_memoria, limpiar::casas_huerfanas, limpiar::huerfana_papelera, ventana_progreso, pantalla_ocupada,
            extra::casa_cambios,
            casas::casa_ajustes,
            casas::casa_enlace,
            casas::importar_viejos,
            motor::motor_correr,
            motor::motor_responder,
            motor::motor_cortar,
            motor::salir,
            ping::ping,
            ping::despertar,
            texturas::texturas,
            texturas::mc_leer,
        ])
        .run(tauri::generate_context!());
    // sin WebView2 (o si Windows no deja crear la ventana) antes se cerraba sin decir nada
    if let Err(e) = hecho {
        anotar(&format!("no abrio: {e}"));
        if cfg!(not(windows)) {
            cartel(&format!("{NOMBRE_APP} no pudo abrir: {e}\n\nSuele faltar WebKitGTK. Se instala con:\n\n    sudo apt install libwebkit2gtk-4.1-0"), false);
        } else if cartel(&format!("{NOMBRE_APP} no pudo abrir: {e}\n\nSuele faltar el WebView2 de Windows. ¿Abro la página de Microsoft para instalarlo?"), true) {
            let _ = so::abrir(WEBVIEW2);
        }
    }
}
