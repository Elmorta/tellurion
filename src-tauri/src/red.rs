// Lo que sale a internet: Modrinth (respetando su límite de pedidos), bajar archivos verificados y
// los pedidos de las cuentas, mclo.gs y Telegram.
use serde_json::Value;
use std::io::Read;
use std::path::Path;
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

/// User-Agent genérico (Modrinth pide uno que identifique la app): sin datos de quien lo usa.
#[cfg(tellurion)]
pub const AGENTE: &str = concat!("Tellurion/", env!("CARGO_PKG_VERSION"));
#[cfg(not(tellurion))]
pub const AGENTE: &str = concat!("treehouse-launcher/", env!("CARGO_PKG_VERSION"));

pub fn cliente() -> &'static reqwest::blocking::Client {
    static C: OnceLock<reqwest::blocking::Client> = OnceLock::new();
    C.get_or_init(|| {
        reqwest::blocking::Client::builder()
            .user_agent(AGENTE)
            .connect_timeout(Duration::from_secs(10))
            .timeout(Duration::from_secs(60))
            // Modrinth (Cloudflare) corta las conexiones quietas: no reusar una vieja
            .pool_idle_timeout(Duration::from_secs(20))
            // una redirección nunca baja de https a http (lo de Modrinth y GitHub siempre es https)
            .redirect(reqwest::redirect::Policy::custom(|a| {
                if a.previous().len() > 10 {
                    a.error("demasiadas redirecciones")
                } else if a.url().scheme() == "https" {
                    a.follow()
                } else {
                    a.stop()
                }
            }))
            .build()
            .expect("cliente http")
    })
}

/// Hasta cuándo no hay que pedirle nada más a Modrinth (lo dicen sus cabeceras X-Ratelimit-*).
static FRENO: Mutex<Option<Instant>> = Mutex::new(None);

fn esperar_freno() {
    let hasta = *FRENO.lock().unwrap_or_else(|e| e.into_inner());
    if let Some(h) = hasta {
        let ahora = Instant::now();
        if h > ahora {
            std::thread::sleep(h - ahora);
        }
    }
}

fn anotar_freno(r: &reqwest::blocking::Response) {
    let num = |k: &str| r.headers().get(k).and_then(|v| v.to_str().ok()).and_then(|v| v.parse::<u64>().ok());
    let quedan = num("x-ratelimit-remaining");
    let reset = num("x-ratelimit-reset").unwrap_or(60);
    let mut f = FRENO.lock().unwrap_or_else(|e| e.into_inner());
    if r.status().as_u16() == 429 || quedan.is_some_and(|q| q <= 2) {
        *f = Some(Instant::now() + Duration::from_secs(reset.clamp(1, 60)));
    }
}

/// Corre lo que va a internet en un hilo propio. Los comandos "async" de Tauri corren en los hilos de tokio,
/// y ahí reqwest bloqueante se cuelga después de unos 130 pedidos (y sin que salte el tiempo límite).
fn aparte<T: Send>(f: impl FnOnce() -> T + Send) -> T {
    std::thread::scope(|s| s.spawn(f).join().unwrap_or_else(|e| std::panic::resume_unwind(e)))
}

/// El error con su causa (reqwest solo dice "error sending request").
fn con_causa(e: &dyn std::error::Error) -> String {
    let mut t = e.to_string();
    let mut c = e.source();
    while let Some(x) = c {
        t.push_str(&format!(": {x}"));
        c = x.source();
    }
    t
}

/// Para buscar problemas: con TREEHOUSE_RED_LOG=<archivo> anota cada pedido a Modrinth.
fn anotar(ruta: &str, t: Instant, que: &str) {
    if let Ok(f) = std::env::var("TREEHOUSE_RED_LOG") {
        use std::io::Write;
        if let Ok(mut a) = std::fs::OpenOptions::new().create(true).append(true).open(f) {
            let _ = writeln!(a, "{:?} {}ms {que} {ruta}", std::time::SystemTime::now(), t.elapsed().as_millis());
        }
    }
}

/// GET o POST a api.modrinth.com/v2 (ruta = "/search?..."). Si pide esperar, espera y prueba otra vez;
/// si se corta la conexión o Modrinth tiene un mal momento (5xx), reintenta con pausas cada vez más largas.
pub fn modrinth(ruta: &str, cuerpo: Option<&Value>) -> Result<Value, String> {
    aparte(|| modrinth_aca(ruta, cuerpo))
}

fn modrinth_aca(ruta: &str, cuerpo: Option<&Value>) -> Result<Value, String> {
    if !ruta.starts_with('/') || ruta.contains("://") {
        return Err("ruta rara".into());
    }
    let url = format!("https://api.modrinth.com/v2{ruta}");
    let mut ultimo = String::new();
    for intento in 0..6u32 {
        if intento > 0 && !ultimo.is_empty() {
            std::thread::sleep(Duration::from_millis(800 * (1 << intento.min(4))));
        }
        esperar_freno();
        // si el anterior se colgó o se cortó, el reintento va por un cliente nuevo (sin conexiones viejas)
        let nuevo;
        let c = if ultimo.is_empty() {
            cliente()
        } else {
            nuevo = reqwest::blocking::Client::builder().user_agent(AGENTE).connect_timeout(Duration::from_secs(10)).build().map_err(|e| e.to_string())?;
            &nuevo
        };
        let pedido = match cuerpo {
            Some(x) => c.post(&url).json(x),
            None => c.get(&url),
        }
        // la API contesta en menos de un segundo: si tarda más de 20, está colgado
        .timeout(Duration::from_secs(20));
        let t = Instant::now();
        let r = match pedido.send() {
            Ok(r) => r,
            Err(e) => {
                ultimo = format!("Modrinth no contesta: {}", con_causa(&e));
                anotar(ruta, t, &ultimo);
                continue;
            }
        };
        anotar_freno(&r);
        let st = r.status().as_u16();
        anotar(ruta, t, &format!("{st} quedan={:?}", r.headers().get("x-ratelimit-remaining")));
        if st == 429 {
            ultimo.clear();
            continue;
        }
        if st >= 500 {
            ultimo = format!("Modrinth contestó {st}");
            continue;
        }
        if st == 404 {
            return Ok(Value::Null);
        }
        if !(200..300).contains(&st) {
            return Err(format!("Modrinth contestó {st}"));
        }
        match r.json::<Value>() {
            Ok(v) => return Ok(v),
            // se cortó a mitad de la respuesta
            Err(e) => ultimo = format!("Modrinth no contesta: {}", con_causa(&e)),
        }
    }
    Err(if ultimo.is_empty() { "Modrinth pide esperar: probá en un minuto.".into() } else { ultimo })
}

#[tauri::command(async)]
pub fn modrinth_pedir(ruta: String, cuerpo: Option<Value>) -> Result<Value, String> {
    modrinth(&ruta, cuerpo.as_ref())
}

pub fn sha1_de(datos: &[u8]) -> String {
    sha1_smol::Sha1::from(datos).digest().to_string()
}

pub fn sha1_archivo(ruta: &Path) -> Option<String> {
    let mut f = std::fs::File::open(ruta).ok()?;
    let mut h = sha1_smol::Sha1::new();
    let mut buf = vec![0u8; 1 << 16];
    loop {
        let n = f.read(&mut buf).ok()?;
        if n == 0 {
            break;
        }
        h.update(&buf[..n]);
    }
    Some(h.digest().to_string())
}

/// Baja un archivo a `destino` (pasando por .parte) y revisa el sha1 si vino.
pub fn bajar(url: &str, destino: &Path, sha1: Option<&str>) -> Result<(), String> {
    aparte(|| bajar_aca(url, destino, sha1))
}

fn bajar_aca(url: &str, destino: &Path, sha1: Option<&str>) -> Result<(), String> {
    if !url.starts_with("https://") {
        return Err("Solo bajo por https.".into());
    }
    if let Some(p) = destino.parent() {
        std::fs::create_dir_all(p).map_err(|e| e.to_string())?;
    }
    // internet de casa: un corte a la mitad no tiene que tirar abajo todo el pack, así que hasta 3 intentos
    let mut ultimo = String::new();
    for intento in 0..3 {
        if intento > 0 {
            std::thread::sleep(Duration::from_secs(2 * intento as u64));
        }
        match bajar_una_vez(url, sha1) {
            Ok(datos) => {
                let mut parte = destino.as_os_str().to_owned();
                parte.push(".parte");
                let parte = std::path::PathBuf::from(parte);
                std::fs::write(&parte, &datos).map_err(|e| e.to_string())?;
                return std::fs::rename(&parte, destino).map_err(|e| e.to_string());
            }
            Err((e, reintentar)) => {
                ultimo = e;
                if !reintentar {
                    break;
                }
            }
        }
    }
    Err(ultimo)
}

/// Un intento. El bool dice si vale la pena reintentar (corte de red, 5xx, 429 o llegó roto).
fn bajar_una_vez(url: &str, sha1: Option<&str>) -> Result<Vec<u8>, (String, bool)> {
    let mut r = cliente().get(url).timeout(Duration::from_secs(600)).send().map_err(|e| (format!("No pude bajar {url}: {e}"), true))?;
    let st = r.status();
    if !st.is_success() {
        return Err((format!("{url} contestó {}", st.as_u16()), st.is_server_error() || st.as_u16() == 429));
    }
    let mut datos = vec![];
    r.read_to_end(&mut datos).map_err(|e| (format!("Se cortó la descarga de {url}: {e}"), true))?;
    if let Some(s) = sha1 {
        if !s.is_empty() && !sha1_de(&datos).eq_ignore_ascii_case(s) {
            return Err((format!("Lo que bajé de {url} vino distinto de lo esperado."), true));
        }
    }
    Ok(datos)
}

pub fn texto(url: &str) -> Result<String, String> {
    aparte(|| texto_aca(url))
}

fn texto_aca(url: &str) -> Result<String, String> {
    let r = cliente().get(url).send().map_err(|e| e.to_string())?;
    if !r.status().is_success() {
        return Err(format!("{url} contestó {}", r.status().as_u16()));
    }
    r.text().map_err(|e| e.to_string())
}

/// Una página como la ve un navegador: YouTube y TikTok les muestran otra cosa a los programas.
pub fn pagina(url: &str) -> Result<String, String> {
    aparte(|| {
        let r = cliente()
            .get(url)
            .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36")
            .header("Accept-Language", "es-AR,es;q=0.9,en;q=0.8")
            .send()
            .map_err(|e| con_causa(&e))?;
        if !r.status().is_success() {
            return Err(format!("la página contestó {}", r.status().as_u16()));
        }
        r.text().map_err(|e| e.to_string())
    })
}
