// El loro: un bot de Telegram propio de cada uno (se crea con @BotFather y se pega el token acá).
// Corre en esta compu mientras Treehouse está abierto: le mandás desde el celular un link de
// Modrinth (o un nombre) y lo cuelga en la pared. Solo le hace caso al chat que se emparejó.
use crate::taller::{colgar, slug_de};
use crate::{carpeta_datos, cuentas, escribir_json, extra, leer_json, red, video};
use serde_json::{json, Value};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::Duration;
use tauri::{AppHandle, Emitter};

static CORRIENDO: AtomicBool = AtomicBool::new(false);
static VUELTA: AtomicU64 = AtomicU64::new(0);
static CODIGO: Mutex<String> = Mutex::new(String::new());
/// intentos con código equivocado: a los 5 se cambia el código (no se puede probar de a uno)
static FALLOS: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

fn ruta() -> PathBuf {
    carpeta_datos().join("loro.json")
}

/// { token (cifrado), bot, chat, quien }
fn leer() -> Value {
    leer_json(&ruta()).unwrap_or(json!({}))
}

fn token() -> Option<String> {
    leer()["token"].as_str().and_then(cuentas::descifrar).and_then(|b| String::from_utf8(b).ok())
}

fn api(tok: &str, metodo: &str, cuerpo: &Value, espera: u64) -> Result<Value, String> {
    let r = red::cliente()
        .post(format!("https://api.telegram.org/bot{tok}/{metodo}"))
        .timeout(Duration::from_secs(espera + 15))
        .json(cuerpo)
        .send()
        .map_err(|e| e.to_string().replace(tok, "<token>"))?;
    let v: Value = r.json().map_err(|e| e.to_string())?;
    if v["ok"].as_bool() != Some(true) {
        return Err(v["description"].as_str().unwrap_or("Telegram dijo que no").to_string());
    }
    Ok(v["result"].clone())
}

fn decir(tok: &str, chat: i64, texto: &str) {
    let _ = api(tok, "sendMessage", &json!({ "chat_id": chat, "text": texto, "disable_web_page_preview": true }), 0);
}

#[tauri::command]
pub fn loro_estado() -> Value {
    let v = leer();
    json!({
        "tiene": v["token"].is_string(),
        "bot": v["bot"],
        "emparejado": v["chat"].is_i64(),
        "quien": v["quien"],
        "andando": CORRIENDO.load(Ordering::SeqCst),
        "codigo": CODIGO.lock().unwrap_or_else(|e| e.into_inner()).clone(),
    })
}

/// Guarda el token del bot (lo prueba antes) y arranca. Devuelve el código para emparejar.
#[tauri::command(async)]
pub fn loro_token(app: AppHandle, token: String) -> Result<Value, String> {
    let token = token.trim().to_string();
    if !regex::Regex::new(r"^\d{5,}:[A-Za-z0-9_\-]{30,}$").unwrap().is_match(&token) {
        return Err("Eso no parece un token de @BotFather (es tipo 123456:ABC…).".into());
    }
    let yo = api(&token, "getMe", &json!({}), 0).map_err(|e| format!("Telegram no lo aceptó: {e}"))?;
    let v = json!({ "token": cuentas::cifrar(token.as_bytes()).ok_or("No pude guardarlo cifrado.")?, "bot": yo["username"] });
    escribir_json(&ruta(), &v)?;
    nuevo_codigo();
    arrancar(app);
    Ok(loro_estado())
}

fn nuevo_codigo() {
    // RandomState trae claves al azar del sistema: el código no se puede deducir de la hora
    use std::hash::{BuildHasher, Hasher};
    let mut h = std::collections::hash_map::RandomState::new().build_hasher();
    h.write_u64(crate::casas::ahora());
    let n = h.finish() % 900_000 + 100_000;
    FALLOS.store(0, std::sync::atomic::Ordering::SeqCst);
    *CODIGO.lock().unwrap_or_else(|e| e.into_inner()) = n.to_string();
}

#[tauri::command]
pub fn loro_emparejar_otra_vez() -> Value {
    let mut v = leer();
    if let Some(o) = v.as_object_mut() {
        o.remove("chat");
        o.remove("quien");
    }
    let _ = escribir_json(&ruta(), &v);
    nuevo_codigo();
    loro_estado()
}

#[tauri::command]
pub fn loro_olvidar() -> Result<(), String> {
    VUELTA.fetch_add(1, Ordering::SeqCst);
    CORRIENDO.store(false, Ordering::SeqCst);
    let _ = std::fs::remove_file(ruta());
    Ok(())
}

/// Si hay token guardado, que ande (se llama al abrir Treehouse).
pub fn arrancar(app: AppHandle) {
    if token().is_none() {
        return;
    }
    if leer()["chat"].is_null() && CODIGO.lock().unwrap_or_else(|e| e.into_inner()).is_empty() {
        nuevo_codigo();
    }
    let mia = VUELTA.fetch_add(1, Ordering::SeqCst) + 1;
    CORRIENDO.store(true, Ordering::SeqCst);
    std::thread::spawn(move || {
        let mut desde: i64 = 0;
        let mut errores = 0u32;
        while VUELTA.load(Ordering::SeqCst) == mia {
            let Some(tok) = token() else { break };
            match api(&tok, "getUpdates", &json!({ "offset": desde, "timeout": 50, "allowed_updates": ["message", "callback_query"] }), 50) {
                Ok(Value::Array(us)) => {
                    errores = 0;
                    for u in us {
                        desde = desde.max(u["update_id"].as_i64().unwrap_or(0) + 1);
                        if VUELTA.load(Ordering::SeqCst) == mia {
                            if u["callback_query"].is_object() {
                                atender_boton(&app, &tok, &u["callback_query"]);
                            } else {
                                atender(&app, &tok, &u["message"]);
                            }
                        }
                    }
                }
                Ok(_) => {}
                Err(e) => {
                    errores += 1;
                    if e.contains("Unauthorized") {
                        let _ = app.emit("loro", json!({ "error": "Telegram ya no acepta ese token: pegá uno nuevo." }));
                        break;
                    }
                    std::thread::sleep(Duration::from_secs((5 * errores as u64).min(120)));
                }
            }
        }
        if VUELTA.load(Ordering::SeqCst) == mia {
            CORRIENDO.store(false, Ordering::SeqCst);
        }
    });
}

fn atender(app: &AppHandle, tok: &str, m: &Value) {
    let Some(chat) = m["chat"]["id"].as_i64() else { return };
    let texto = m["text"].as_str().or(m["caption"].as_str()).unwrap_or("").trim().to_string();
    let mut cfg = leer();
    match cfg["chat"].as_i64() {
        None => {
            let codigo = CODIGO.lock().unwrap_or_else(|e| e.into_inner()).clone();
            let dado = texto.trim_start_matches("/start").trim();
            if !codigo.is_empty() && !dado.is_empty() && dado != codigo && FALLOS.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1 >= 5 {
                nuevo_codigo();
            }
            if !codigo.is_empty() && dado == codigo {
                cfg["chat"] = json!(chat);
                cfg["quien"] = m["from"]["first_name"].clone();
                let _ = escribir_json(&ruta(), &cfg);
                CODIGO.lock().unwrap_or_else(|e| e.into_inner()).clear();
                decir(tok, chat, &format!("Listo, ya te conozco. Mandame un link de Modrinth, el nombre de un mod o un video (YouTube, TikTok) y cuelgo los mods en tu pared de {}.", crate::NOMBRE_APP));
                let _ = app.emit("loro", json!({ "emparejado": true, "quien": cfg["quien"] }));
            } else {
                decir(tok, chat, &format!("Hola. Para que te haga caso, mandame el código de 6 números que te muestra {} en la pantalla del loro.", crate::NOMBRE_APP));
            }
            return;
        }
        Some(c) if c != chat => return,
        _ => {}
    }
    if texto.is_empty() {
        decir(tok, chat, "Solo entiendo texto: un link (de Modrinth o de un video) o el nombre del mod. Si es un video, mandame el link, no el video.");
        return;
    }
    if texto == "/start" || texto == "/ayuda" {
        decir(tok, chat, "Mandame un link de modrinth.com, el nombre de un mod o un video de YouTube o TikTok. De los videos leo el título, la descripción y los capítulos, y cuelgo los mods que nombran.");
        return;
    }
    // un link de Modrinth (o "/colgar slug") va directo a la pared
    let link = regex::Regex::new(r"(?i)\S*modrinth\.com/\S+").unwrap().find(&texto).map(|x| x.as_str().to_string());
    let directo = texto.strip_prefix("/colgar").map(|s| s.trim().to_string());
    if let Some(slug) = link.as_deref().and_then(slug_de).or(directo.as_deref().and_then(slug_de)) {
        colgar_slug(app, tok, chat, &slug, &texto);
        return;
    }
    if let Some(url) = regex::Regex::new(r"(?i)https?://\S+").unwrap().find(&texto).map(|x| x.as_str().to_string()) {
        // videos y otros links: lee lo que traen escrito y busca los mods
        decir(tok, chat, "Lo miro, dame un ratito…");
        match video::mirar(&url) {
            Ok(v) if !v.hallados.is_empty() => {
                contar_video(app, tok, chat, &url, v);
                return;
            }
            Ok(_) => {
                let _ = guardar_para_revisar(&texto);
                decir(tok, chat, "No encontré ningún mod escrito ahí (ni en el título, ni en la descripción, ni en los capítulos). Lo dejo en el cofre de \"por revisar\" del taller.");
            }
            Err(e) => {
                let _ = guardar_para_revisar(&texto);
                decir(tok, chat, &format!("No pude abrir ese link ({e}). Lo dejo en el cofre de \"por revisar\" del taller."));
            }
        }
        let _ = app.emit("pared", json!({ "revisar": true }));
        return;
    }
    let q = extra::urlencode(&texto.chars().take(80).collect::<String>());
    match red::modrinth(&format!("/search?query={q}&limit=3&facets=%5B%5B%22project_type%3Amod%22%5D%5D"), None) {
        Ok(v) => {
            let hits = v["hits"].as_array().cloned().unwrap_or_default();
            if hits.is_empty() {
                decir(tok, chat, "No encontré nada con ese nombre en Modrinth.");
            } else {
                let lineas: Vec<String> = hits.iter().map(|h| format!("• {} — /colgar {}", h["title"].as_str().unwrap_or(""), h["slug"].as_str().unwrap_or(""))).collect();
                decir(tok, chat, &format!("Encontré estos. Tocá el que es:\n{}", lineas.join("\n")));
            }
        }
        Err(e) => decir(tok, chat, &e),
    }
}

fn colgar_slug(app: &AppHandle, tok: &str, chat: i64, slug: &str, de: &str) {
    match red::modrinth(&format!("/project/{}", extra::urlencode(slug)), None) {
        Ok(p) if !p.is_null() => {
            let m = mod_para_pared(&p, de);
            let titulo = p["title"].as_str().unwrap_or(slug).to_string();
            match colgar(m.clone()) {
                Ok(true) => {
                    decir(tok, chat, &format!("Colgué {titulo} en la pared."));
                    let _ = app.emit("pared", json!({ "nuevo": m }));
                }
                Ok(false) => decir(tok, chat, &format!("{titulo} ya estaba en la pared.")),
                Err(e) => decir(tok, chat, &format!("No pude guardarlo: {e}")),
            }
        }
        Ok(_) => decir(tok, chat, "Modrinth no tiene ese mod."),
        Err(e) => decir(tok, chat, &e),
    }
}

fn mayuscula(s: &str) -> String {
    let mut c = s.chars();
    c.next().map(|p| p.to_uppercase().collect::<String>() + c.as_str()).unwrap_or_default()
}

/// Cuelga lo seguro, guarda el video para el taller y pregunta lo dudoso con botones.
fn contar_video(app: &AppHandle, tok: &str, chat: i64, url: &str, v: video::Visto) {
    let (mut colgados, mut ya, mut dudas, mut items) = (vec![], vec![], vec![], vec![]);
    for h in &v.hallados {
        match &h.p {
            Some(p) if h.nivel == 3 => {
                let m = mod_para_pared(p, url);
                let n = p["title"].as_str().unwrap_or("").to_string();
                match colgar(m.clone()) {
                    Ok(true) => {
                        colgados.push(n);
                        let _ = app.emit("pared", json!({ "nuevo": m }));
                    }
                    Ok(false) => ya.push(n),
                    Err(_) => {}
                }
                items.push(json!({ "t": h.t, "id": p["slug"], "n": p["title"], "c": 3, "como": h.como }));
            }
            _ => {
                dudas.push(h);
                let cs: Vec<Value> = h.cands.iter().map(|(s, n)| json!({ "id": s, "n": n })).collect();
                items.push(json!({ "t": h.t, "id": null, "c": h.nivel, "como": h.como, "dicho": h.dicho, "cands": cs }));
            }
        }
    }
    let r = carpeta_datos().join("loro-videos.json");
    let mut todos = leer_json(&r).and_then(|v| v.as_array().cloned()).unwrap_or_default();
    todos.push(json!({ "url": url, "titulo": v.titulo, "sitio": v.sitio, "dur": v.dur, "cuando": crate::casas::ahora(), "items": items }));
    let sobra = todos.len().saturating_sub(30);
    let _ = escribir_json(&r, &json!(todos[sobra..]));
    let _ = app.emit("pared", json!({ "video": true }));

    let total = v.hallados.len();
    let mut s = format!("En “{}” encontré {total} {}.", v.titulo.chars().take(90).collect::<String>(), if total == 1 { "mod" } else { "mods" });
    if !colgados.is_empty() {
        s += &format!("\n\nColgué en la pared: {}.", colgados.join(", "));
    }
    if !ya.is_empty() {
        s += &format!("\n\nYa estaban en la pared: {}.", ya.join(", "));
    }
    if !dudas.is_empty() {
        s += &format!("\n\n{} no {} tengo claro{}: te pregunto abajo.", if dudas.len() == 1 { "Uno" } else { "Estos" }, if dudas.len() == 1 { "lo" } else { "los" }, if dudas.len() == 1 { "" } else { "s" });
    }
    let s: String = s.chars().take(3900).collect();
    decir(tok, chat, &s);
    for h in dudas.iter().take(8) {
        let mut botones: Vec<Value> = h.cands.iter().filter(|(s, _)| s.len() <= 60).map(|(s, n)| json!([{ "text": n, "callback_data": format!("c:{s}") }])).collect();
        let texto = if botones.is_empty() {
            format!("{}. Si sabés cuál es, mandame el nombre.", mayuscula(&h.como))
        } else {
            botones.push(json!([{ "text": "Ninguno", "callback_data": "n" }]));
            format!("{}. ¿Es alguno de estos?", mayuscula(&h.como))
        };
        let _ = api(tok, "sendMessage", &json!({ "chat_id": chat, "text": texto, "disable_web_page_preview": true, "reply_markup": { "inline_keyboard": botones } }), 0);
    }
}

/// Tocaron un botón de los que manda contar_video.
fn atender_boton(app: &AppHandle, tok: &str, q: &Value) {
    let _ = api(tok, "answerCallbackQuery", &json!({ "callback_query_id": q["id"] }), 0);
    let Some(chat) = q["message"]["chat"]["id"].as_i64() else { return };
    if leer()["chat"].as_i64() != Some(chat) {
        return;
    }
    // sin botones, así no se toca dos veces
    let _ = api(tok, "editMessageReplyMarkup", &json!({ "chat_id": chat, "message_id": q["message"]["message_id"], "reply_markup": { "inline_keyboard": [] } }), 0);
    match q["data"].as_str().unwrap_or("").strip_prefix("c:") {
        Some(slug) => colgar_slug(app, tok, chat, slug, ""),
        None => decir(tok, chat, "Listo, ese lo salteo."),
    }
}

#[tauri::command]
pub fn loro_videos() -> Value {
    leer_json(&carpeta_datos().join("loro-videos.json")).unwrap_or(json!([]))
}

pub fn mod_para_pared(p: &Value, de: &str) -> Value {
    json!({
        "id": p["slug"],
        "pid": p["id"],
        "n": p["title"],
        "d": p["description"],
        "cat": p["categories"].as_array().and_then(|c| c.first()).cloned().unwrap_or(json!("")),
        "cats": p["categories"],
        "icono": p["icon_url"],
        "color": p["color"],
        "dl": p["downloads"],
        "loaders": p["loaders"],
        "versiones": p["game_versions"],
        "src": "el loro",
        "nota": if de.contains("modrinth.com") { Value::Null } else { json!(de) },
        "cuando": crate::casas::ahora(),
    })
}

fn guardar_para_revisar(texto: &str) -> Result<(), String> {
    let r = carpeta_datos().join("loro-revisar.json");
    let mut v = leer_json(&r).and_then(|v| v.as_array().cloned()).unwrap_or_default();
    v.push(json!({ "texto": texto, "cuando": crate::casas::ahora() }));
    escribir_json(&r, &json!(v))
}

#[tauri::command]
pub fn loro_revisar() -> Value {
    leer_json(&carpeta_datos().join("loro-revisar.json")).unwrap_or(json!([]))
}

#[tauri::command]
pub fn loro_revisar_guardar(lista: Vec<Value>) -> Result<(), String> {
    escribir_json(&carpeta_datos().join("loro-revisar.json"), &json!(lista))
}
