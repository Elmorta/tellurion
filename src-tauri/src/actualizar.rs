// Treehouse se actualiza solo desde GitHub Releases, con el instalador firmado (la clave pública
// está en tauri.conf.json; la privada no viaja con la app). De dónde mira se pone en
// treehouse.json → "actualizaciones": "https://github.com/<usuario>/<repo>/releases/latest/download/latest.json".
use crate::{carpeta_datos, leer_json};
use serde_json::{json, Value};
use tauri::{AppHandle, Manager};
use tauri_plugin_updater::UpdaterExt;

/// Si se compiló con TREEHOUSE_ACTUALIZACIONES, esa es la de fábrica.
const DE_FABRICA: Option<&str> = option_env!("TREEHOUSE_ACTUALIZACIONES");
/// Canal de esta compilación: "tellurion" o "treehouse" (el de siempre). Solo se instala una versión
/// del mismo canal, así una de Treehouse nunca pisa a Tellurion ni al revés, aunque la dirección esté mal.
pub const CANAL: &str = match option_env!("TREEHOUSE_CANAL") {
    Some(c) => c,
    None => "treehouse",
};

/// La de fábrica manda. treehouse.json solo cuenta si la app se compiló sin dirección
/// (un treehouse.json viejo de Treehouse apuntaba al repo de Treehouse y llevaba Tellurion para atrás).
pub fn adonde() -> Option<String> {
    DE_FABRICA.filter(|s| !s.is_empty()).map(String::from).or_else(|| {
        leer_json(&carpeta_datos().join("treehouse.json"))
            .and_then(|v| v["actualizaciones"].as_str().map(String::from))
            .filter(|s| s.starts_with("https://"))
    })
}

/// El latest.json dice de qué canal es; los viejos no lo dicen y son de Treehouse.
fn mismo_canal(n: &tauri_plugin_updater::Update) -> bool {
    n.raw_json.get("canal").and_then(|c| c.as_str()).unwrap_or("treehouse") == CANAL
}

fn armar(app: &AppHandle) -> Result<tauri_plugin_updater::Updater, String> {
    let url = adonde().ok_or("sin-repo")?;
    app.updater_builder()
        .endpoints(vec![url.parse().map_err(|_| "La dirección de actualizaciones está mal escrita.".to_string())?])
        .map_err(|e| e.to_string())?
        .build()
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn buscar_actualizacion(app: AppHandle) -> Result<Value, String> {
    // en Linux el .deb nuevo lo instala el actualizador con pkexec (pide la clave de la compu una vez)
    let u = armar(&app)?;
    match u.check().await {
        Ok(Some(n)) if !mismo_canal(&n) => Ok(Value::Null),
        Ok(Some(n)) => Ok(json!({ "version": n.version, "actual": n.current_version, "notas": n.body, "fecha": n.date.map(|d| d.to_string()) })),
        Ok(None) => Ok(Value::Null),
        Err(e) => Err(format!("No pude ver si hay versión nueva: {e}")),
    }
}

/// Baja e instala la nueva (el instalador cierra Treehouse y lo vuelve a abrir). Nunca con el juego abierto.
#[tauri::command]
pub async fn instalar_actualizacion(app: AppHandle) -> Result<(), String> {
    if app.state::<crate::motor::Corriendo>().alguno() {
        return Err("Hay una casa abierta: cerrá el juego y actualizo.".into());
    }
    let u = armar(&app)?;
    let n = u.check().await.map_err(|e| format!("No pude ver si hay versión nueva. Revisá tu internet. ({e})"))?.ok_or("Ya tenés la última.")?;
    if !mismo_canal(&n) {
        return Err("Esa versión nueva es de otra app (Treehouse y Tellurion se actualizan por separado). No la instalo.".into());
    }
    let a = app.clone();
    let mut bajado = 0u64;
    let bytes = n
        .download(
            move |trozo, total| {
                use tauri::Emitter;
                bajado += trozo as u64;
                let _ = a.emit("actualizando", json!({ "bajado": bajado, "total": total }));
            },
            || {},
        )
        .await
        .map_err(|e| format!("No pude bajar la versión nueva. Revisá tu internet y probá de nuevo. ({e})"))?;
    // la descarga puede tardar minutos: si mientras tanto abrieron el juego, no lo cierro de golpe
    if app.state::<crate::motor::Corriendo>().alguno() {
        return Err("Abriste el juego mientras bajaba la versión nueva. Cerralo y la instalo.".into());
    }
    n.install(bytes).map_err(|e| format!("No pude instalar la versión nueva: {e}"))?;
    app.restart();
}
