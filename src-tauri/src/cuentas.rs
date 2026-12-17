// Cuentas de Microsoft (para servidores que piden Minecraft original) y la skin del jugador.
//
// Entrar es con código: Treehouse muestra un código, el jugador lo pone en microsoft.com/link y
// listo (nunca escribe la clave acá). Para eso hace falta registrar la app en Azure y que Mojang la
// apruebe: el "client id" va en treehouse.json → microsoftClientId. Sin eso, la pantalla lo dice.
//
// Los tokens se guardan cifrados con DPAPI (solo ese usuario de Windows en esa compu los abre).
use crate::{carpeta_datos, escribir_json, leer_json, red};
use base64::Engine;
use serde_json::{json, Value};
use std::path::PathBuf;
use std::time::Duration;

/* ------------------------------------------------------------- DPAPI --- */

#[cfg(windows)]
#[repr(C)]
struct Blob {
    n: u32,
    p: *mut u8,
}

#[cfg(windows)]
#[link(name = "crypt32")]
extern "system" {
    fn CryptProtectData(i: *const Blob, d: *const u16, e: *const Blob, r: *mut u8, p: *mut u8, f: u32, o: *mut Blob) -> i32;
    fn CryptUnprotectData(i: *const Blob, d: *mut *mut u16, e: *const Blob, r: *mut u8, p: *mut u8, f: u32, o: *mut Blob) -> i32;
}
#[cfg(windows)]
extern "system" {
    fn LocalFree(p: *mut u8) -> *mut u8;
}

#[cfg(windows)]
pub fn cifrar(datos: &[u8]) -> Option<String> {
    let i = Blob { n: datos.len() as u32, p: datos.as_ptr() as *mut u8 };
    let mut o = Blob { n: 0, p: std::ptr::null_mut() };
    // 1 = CRYPTPROTECT_UI_FORBIDDEN
    if unsafe { CryptProtectData(&i, std::ptr::null(), std::ptr::null(), std::ptr::null_mut(), std::ptr::null_mut(), 1, &mut o) } == 0 {
        return None;
    }
    let v = unsafe { std::slice::from_raw_parts(o.p, o.n as usize) }.to_vec();
    unsafe { LocalFree(o.p) };
    Some(base64::engine::general_purpose::STANDARD.encode(v))
}

#[cfg(windows)]
pub fn descifrar(b64: &str) -> Option<Vec<u8>> {
    let datos = base64::engine::general_purpose::STANDARD.decode(b64).ok()?;
    let i = Blob { n: datos.len() as u32, p: datos.as_ptr() as *mut u8 };
    let mut o = Blob { n: 0, p: std::ptr::null_mut() };
    if unsafe { CryptUnprotectData(&i, std::ptr::null_mut(), std::ptr::null(), std::ptr::null_mut(), std::ptr::null_mut(), 1, &mut o) } == 0 {
        return None;
    }
    let v = unsafe { std::slice::from_raw_parts(o.p, o.n as usize) }.to_vec();
    unsafe { LocalFree(o.p) };
    Some(v)
}

/* En Linux no hay DPAPI: se cifra con una llave propia de este usuario, guardada en un archivo
   que solo ese usuario puede leer (como hace el motor con la clave del servidor). */

#[cfg(not(windows))]
fn al_azar(b: &mut [u8]) -> Option<()> {
    use std::io::Read;
    std::fs::File::open("/dev/urandom").ok()?.read_exact(b).ok()
}

#[cfg(not(windows))]
fn llave() -> Option<[u8; 32]> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    let r = carpeta_datos().join(".llave-cuentas");
    if let Ok(b) = std::fs::read(&r) {
        if let Ok(k) = <[u8; 32]>::try_from(b.as_slice()) {
            return Some(k);
        }
    }
    let mut k = [0u8; 32];
    al_azar(&mut k)?;
    let _ = std::fs::create_dir_all(carpeta_datos());
    let mut f = std::fs::OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&r).ok()?;
    f.write_all(&k).ok()?;
    Some(k)
}

#[cfg(not(windows))]
pub fn cifrar(datos: &[u8]) -> Option<String> {
    use chacha20poly1305::aead::{Aead, KeyInit};
    let k = llave()?;
    let mut n = [0u8; 24];
    al_azar(&mut n)?;
    let c = chacha20poly1305::XChaCha20Poly1305::new_from_slice(&k).ok()?.encrypt(chacha20poly1305::XNonce::from_slice(&n), datos).ok()?;
    let mut v = n.to_vec();
    v.extend(c);
    Some(base64::engine::general_purpose::STANDARD.encode(v))
}

#[cfg(not(windows))]
pub fn descifrar(b64: &str) -> Option<Vec<u8>> {
    use chacha20poly1305::aead::{Aead, KeyInit};
    let datos = base64::engine::general_purpose::STANDARD.decode(b64).ok()?;
    if datos.len() < 24 {
        return None;
    }
    let k = llave()?;
    chacha20poly1305::XChaCha20Poly1305::new_from_slice(&k).ok()?.decrypt(chacha20poly1305::XNonce::from_slice(&datos[..24]), &datos[24..]).ok()
}

/* ------------------------------------------------------------ guardado --- */

fn ruta() -> PathBuf {
    carpeta_datos().join("cuentas.json")
}

/// { "elegida": uuid, "cuentas": [{ uuid, nombre, skin, modelo, secreto (cifrado) }] }
/// El nombre de la cuenta de Microsoft elegida, si hay una.
pub fn nombre_elegida() -> Option<String> {
    let v = leer();
    let uuid = v["elegida"].as_str().filter(|u| !u.is_empty())?.to_string();
    v["cuentas"].as_array()?.iter().find(|c| c["uuid"] == uuid.as_str())?["nombre"].as_str().map(String::from)
}

fn leer() -> Value {
    leer_json(&ruta()).unwrap_or(json!({ "elegida": "", "cuentas": [] }))
}

fn secreto(c: &Value) -> Value {
    c["secreto"].as_str().and_then(descifrar).and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or(json!({}))
}

fn guardar_cuenta(perfil: &Value, s: &Value) -> Result<(), String> {
    let mut v = leer();
    let uuid = perfil["id"].as_str().unwrap_or("").to_string();
    let (skin, modelo) = skin_de_perfil(perfil);
    let nueva = json!({
        "uuid": uuid,
        "nombre": perfil["name"],
        "skin": skin,
        "modelo": modelo,
        "secreto": cifrar(&serde_json::to_vec(s).unwrap()).ok_or("El sistema no me dejó guardar la cuenta cifrada.")?,
    });
    let lista = v["cuentas"].as_array_mut().ok_or("cuentas.json raro")?;
    lista.retain(|c| c["uuid"] != uuid.as_str());
    lista.push(nueva);
    v["elegida"] = json!(uuid);
    escribir_json(&ruta(), &v)
}

fn skin_de_perfil(p: &Value) -> (Value, Value) {
    let s = p["skins"].as_array().and_then(|a| a.iter().find(|s| s["state"] == "ACTIVE").cloned()).unwrap_or(Value::Null);
    (s["url"].clone(), json!(if s["variant"] == "SLIM" { "fino" } else { "clasico" }))
}

pub fn client_id() -> String {
    leer_json(&carpeta_datos().join("treehouse.json")).and_then(|v| v["microsoftClientId"].as_str().map(String::from)).unwrap_or_default()
}

#[tauri::command]
pub fn cuentas() -> Value {
    let v = leer();
    json!({
        "elegida": v["elegida"],
        "puede": !client_id().is_empty(),
        "cuentas": v["cuentas"].as_array().into_iter().flatten().map(|c| json!({ "uuid": c["uuid"], "nombre": c["nombre"], "skin": c["skin"], "modelo": c["modelo"] })).collect::<Vec<_>>(),
    })
}

#[tauri::command]
pub fn cuenta_elegir(uuid: String) -> Result<(), String> {
    let mut v = leer();
    if !uuid.is_empty() && !v["cuentas"].as_array().into_iter().flatten().any(|c| c["uuid"] == uuid.as_str()) {
        return Err("No tengo esa cuenta.".into());
    }
    v["elegida"] = json!(uuid);
    escribir_json(&ruta(), &v)
}

#[tauri::command]
pub fn cuenta_sacar(uuid: String) -> Result<(), String> {
    let mut v = leer();
    if let Some(l) = v["cuentas"].as_array_mut() {
        l.retain(|c| c["uuid"] != uuid.as_str());
    }
    if v["elegida"] == uuid.as_str() {
        v["elegida"] = json!("");
    }
    escribir_json(&ruta(), &v)
}

/* ------------------------------------------------- de Microsoft a Minecraft --- */

const MS: &str = "https://login.microsoftonline.com/consumers/oauth2/v2.0";

#[tauri::command(async)]
pub fn cuenta_codigo() -> Result<Value, String> {
    let id = client_id();
    if id.is_empty() {
        return Err("sin-client-id".into());
    }
    let r = red::cliente().post(format!("{MS}/devicecode")).form(&[("client_id", id.as_str()), ("scope", "XboxLive.signin offline_access")]).send().map_err(|e| format!("Microsoft no contesta: {e}"))?;
    let v: Value = r.json().map_err(|e| e.to_string())?;
    if v["user_code"].is_null() {
        return Err(format!("Microsoft no dio el código: {}", v["error_description"].as_str().unwrap_or("sin motivo")));
    }
    Ok(json!({ "codigo": v["user_code"], "web": v["verification_uri"], "device": v["device_code"], "cada": v["interval"].as_u64().unwrap_or(5), "vence": v["expires_in"].as_u64().unwrap_or(900) }))
}

/// Espera a que el jugador ponga el código. Devuelve la cuenta ya lista (o el porqué de que no).
#[tauri::command(async)]
pub fn cuenta_esperar(device: String, cada: u64, vence: u64) -> Result<Value, String> {
    let id = client_id();
    let fin = std::time::Instant::now() + Duration::from_secs(vence.min(1800));
    let mut cada = cada.max(2);
    let token = loop {
        if std::time::Instant::now() > fin {
            return Err("Se venció el código: pedí otro.".into());
        }
        std::thread::sleep(Duration::from_secs(cada));
        let r = red::cliente()
            .post(format!("{MS}/token"))
            .form(&[("grant_type", "urn:ietf:params:oauth:grant-type:device_code"), ("client_id", id.as_str()), ("device_code", device.as_str())])
            .send()
            .map_err(|e| format!("Microsoft no contesta: {e}"))?;
        let v: Value = r.json().map_err(|e| e.to_string())?;
        match v["error"].as_str() {
            None => break v,
            Some("authorization_pending") => continue,
            Some("slow_down") => cada += 5,
            Some("authorization_declined") => return Err("Dijiste que no en la página de Microsoft.".into()),
            Some("expired_token") => return Err("Se venció el código: pedí otro.".into()),
            Some(_) => return Err(format!("Microsoft dijo: {}", v["error_description"].as_str().unwrap_or("algo salió mal"))),
        }
    };
    let (perfil, s) = de_microsoft_a_minecraft(&token)?;
    guardar_cuenta(&perfil, &s)?;
    let (skin, modelo) = skin_de_perfil(&perfil);
    Ok(json!({ "uuid": perfil["id"], "nombre": perfil["name"], "skin": skin, "modelo": modelo }))
}

fn post_json(url: &str, cuerpo: &Value) -> Result<Value, String> {
    let r = red::cliente().post(url).header("Accept", "application/json").json(cuerpo).send().map_err(|e| e.to_string())?;
    let st = r.status().as_u16();
    let v: Value = r.json().unwrap_or(Value::Null);
    if st == 401 && url.contains("xsts") {
        return Err(match v["XErr"].as_u64() {
            Some(2148916233) => "Esa cuenta de Microsoft no tiene perfil de Xbox: entrá una vez a xbox.com y probá de nuevo.".into(),
            Some(2148916235) => "Xbox Live no anda en tu país.".into(),
            Some(2148916236) | Some(2148916237) => "Esa cuenta necesita verificar la edad en xbox.com.".into(),
            Some(2148916238) => "Es una cuenta de menor: un adulto tiene que agregarla a su familia de Microsoft.".into(),
            _ => format!("Xbox no dejó entrar ({st})."),
        });
    }
    if !(200..300).contains(&st) {
        let que = v["errorMessage"].as_str().or(v["error"].as_str()).unwrap_or("");
        if url.contains("login_with_xbox") && st == 403 {
            return Err("Mojang todavía no aprobó esta app para entrar con Microsoft (pasa con apps nuevas: hay que pedirlo en aka.ms/mce-reviewappid).".into());
        }
        return Err(format!("{} contestó {st} {que}", url.split('/').nth(2).unwrap_or(url)));
    }
    Ok(v)
}

/// token de Microsoft → Xbox → XSTS → Minecraft → ¿tiene el juego? → perfil.
fn de_microsoft_a_minecraft(ms: &Value) -> Result<(Value, Value), String> {
    let acceso = ms["access_token"].as_str().ok_or("Microsoft no dio el token.")?;
    let xbl = post_json(
        "https://user.auth.xboxlive.com/user/authenticate",
        &json!({ "Properties": { "AuthMethod": "RPS", "SiteName": "user.auth.xboxlive.com", "RpsTicket": format!("d={acceso}") }, "RelyingParty": "http://auth.xboxlive.com", "TokenType": "JWT" }),
    )?;
    let xsts = post_json(
        "https://xsts.auth.xboxlive.com/xsts/authorize",
        &json!({ "Properties": { "SandboxId": "RETAIL", "UserTokens": [xbl["Token"]] }, "RelyingParty": "rp://api.minecraftservices.com/", "TokenType": "JWT" }),
    )?;
    let uhs = xsts["DisplayClaims"]["xui"][0]["uhs"].as_str().ok_or("Xbox no dio el usuario.")?;
    let mc = post_json("https://api.minecraftservices.com/authentication/login_with_xbox", &json!({ "identityToken": format!("XBL3.0 x={uhs};{}", xsts["Token"].as_str().unwrap_or("")) }))?;
    let token = mc["access_token"].as_str().ok_or("Minecraft no dio el token.")?.to_string();
    let get = |u: &str| -> Result<(u16, Value), String> {
        let r = red::cliente().get(u).bearer_auth(&token).send().map_err(|e| e.to_string())?;
        Ok((r.status().as_u16(), r.json().unwrap_or(Value::Null)))
    };
    let (_, tiene) = get("https://api.minecraftservices.com/entitlements/mcstore")?;
    let (st, perfil) = get("https://api.minecraftservices.com/minecraft/profile")?;
    if st == 404 || perfil["id"].is_null() {
        let compro = tiene["items"].as_array().is_some_and(|a| !a.is_empty());
        return Err(if compro {
            "Tenés el juego pero todavía no elegiste nombre: abrí el launcher oficial una vez y elegilo.".into()
        } else {
            "Esa cuenta no tiene Minecraft Java comprado.".into()
        });
    }
    let s = json!({
        "refresh": ms["refresh_token"],
        "mc": token,
        "mcVence": crate::casas::ahora() + mc["expires_in"].as_u64().unwrap_or(86_400) * 1000,
    });
    Ok((perfil, s))
}

/// Para abrir el juego con la cuenta elegida: (token, uuid, nombre). Si el token venció, lo renueva.
pub fn para_jugar() -> Option<(String, String, String)> {
    let v = leer();
    let uuid = v["elegida"].as_str().filter(|u| !u.is_empty())?.to_string();
    let c = v["cuentas"].as_array()?.iter().find(|c| c["uuid"] == uuid.as_str())?.clone();
    let mut s = secreto(&c);
    let vence = s["mcVence"].as_u64().unwrap_or(0);
    if vence < crate::casas::ahora() + 10 * 60_000 {
        let id = client_id();
        let refresh = s["refresh"].as_str()?.to_string();
        let r = red::cliente()
            .post(format!("{MS}/token"))
            .form(&[("grant_type", "refresh_token"), ("client_id", id.as_str()), ("refresh_token", refresh.as_str()), ("scope", "XboxLive.signin offline_access")])
            .send()
            .ok()?;
        let ms: Value = r.json().ok()?;
        ms["access_token"].as_str()?;
        let (perfil, nuevo) = de_microsoft_a_minecraft(&ms).ok()?;
        let _ = guardar_cuenta(&perfil, &nuevo);
        s = nuevo;
        return Some((s["mc"].as_str()?.to_string(), uuid, perfil["name"].as_str()?.to_string()));
    }
    Some((s["mc"].as_str()?.to_string(), uuid, c["nombre"].as_str()?.to_string()))
}

/* ---------------------------------------------------------------- skin --- */

fn ruta_skin() -> PathBuf {
    carpeta_datos().join("skin.png")
}

/// Mira el PNG: 64x64 o 64x32, y si los brazos son finos (Alex: la columna 54-55 de la fila 20-31 vacía).
pub fn revisar_skin(png: &[u8]) -> Result<(u32, u32, bool), String> {
    if png.len() < 24 || &png[1..4] != b"PNG" {
        return Err("Eso no es un PNG.".into());
    }
    let w = u32::from_be_bytes(png[16..20].try_into().unwrap());
    let h = u32::from_be_bytes(png[20..24].try_into().unwrap());
    if !(w == 64 && (h == 64 || h == 32)) {
        return Err(format!("Una skin mide 64×64 (esta mide {w}×{h})."));
    }
    Ok((w, h, false))
}

#[tauri::command(async)]
pub fn skin_actual() -> Value {
    let cfg = leer_json(&carpeta_datos().join("skin.json")).unwrap_or(json!({}));
    let png = std::fs::read(ruta_skin()).ok();
    json!({
        "png": png.map(|b| format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(b))),
        "modelo": cfg["modelo"].as_str().unwrap_or("clasico"),
        "nombre": cfg["nombre"],
    })
}

/// Guarda la skin elegida (PNG en base64 o ruta de un archivo soltado encima).
#[tauri::command(async)]
pub fn skin_guardar(png: Option<String>, ruta: Option<String>, modelo: String, nombre: Option<String>) -> Result<String, String> {
    let datos = match (png, ruta) {
        (Some(b), _) => base64::engine::general_purpose::STANDARD.decode(b.split_once(',').map(|x| x.1).unwrap_or(&b)).map_err(|e| e.to_string())?,
        (None, Some(r)) => std::fs::read(&r).map_err(|e| e.to_string())?,
        _ => return Err("¿Qué skin?".into()),
    };
    revisar_skin(&datos)?;
    std::fs::create_dir_all(carpeta_datos()).map_err(|e| e.to_string())?;
    std::fs::write(ruta_skin(), &datos).map_err(|e| e.to_string())?;
    escribir_json(&carpeta_datos().join("skin.json"), &json!({ "modelo": if modelo == "fino" { "fino" } else { "clasico" }, "nombre": nombre }))?;
    Ok(ruta_skin().to_string_lossy().to_string())
}

/// Lee un PNG que soltaron encima (para mostrarlo antes de elegirlo).
#[tauri::command(async)]
pub fn skin_de_archivo(ruta: String) -> Result<String, String> {
    let datos = std::fs::read(&ruta).map_err(|e| e.to_string())?;
    revisar_skin(&datos)?;
    Ok(format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(datos)))
}

/// La sube a la cuenta de Microsoft elegida (se ve en todos los servidores originales).
#[tauri::command(async)]
pub fn skin_a_microsoft() -> Result<(), String> {
    let (token, _, _) = para_jugar().ok_or("No hay cuenta de Microsoft elegida.")?;
    let datos = std::fs::read(ruta_skin()).map_err(|_| "Primero elegí una skin.".to_string())?;
    let modelo = leer_json(&carpeta_datos().join("skin.json")).and_then(|v| v["modelo"].as_str().map(String::from)).unwrap_or_default();
    let parte = reqwest::blocking::multipart::Part::bytes(datos).file_name("skin.png").mime_str("image/png").map_err(|e| e.to_string())?;
    let form = reqwest::blocking::multipart::Form::new().text("variant", if modelo == "fino" { "slim" } else { "classic" }).part("file", parte);
    let r = red::cliente().post("https://api.minecraftservices.com/minecraft/profile/skins").bearer_auth(token).multipart(form).send().map_err(|e| e.to_string())?;
    if !r.status().is_success() {
        return Err(format!("Minecraft no aceptó la skin ({}).", r.status().as_u16()));
    }
    Ok(())
}

/// La deja en las casas locales con CustomSkinLoader (ahí se ve sin cuenta original).
pub fn skin_a_casas_locales() -> u32 {
    let Ok(datos) = std::fs::read(ruta_skin()) else { return 0 };
    let fino = leer_json(&carpeta_datos().join("skin.json")).is_some_and(|v| v["modelo"] == "fino");
    let jugador = crate::casas::jugador();
    if jugador.is_empty() {
        return 0;
    }
    let mut n = 0;
    for c in crate::casas::todas().iter().filter(|c| !c.tipo.is_empty()) {
        let j = PathBuf::from(&c.carpeta_juego);
        let con_csl = std::fs::read_dir(j.join("mods")).into_iter().flatten().filter_map(Result::ok).any(|e| e.file_name().to_string_lossy().to_lowercase().contains("customskinloader"));
        if !con_csl {
            continue;
        }
        let base = j.join("CustomSkinLoader").join("LocalSkin");
        let (aca, otra) = if fino { ("finas", "skins") } else { ("skins", "finas") };
        let _ = std::fs::remove_file(base.join(otra).join(format!("{jugador}.png")));
        if crate::extra::escribir_archivo(&base.join(aca).join(format!("{jugador}.png")), &datos).is_ok() {
            n += 1;
        }
    }
    n
}

#[tauri::command(async)]
pub fn skin_a_locales() -> u32 {
    skin_a_casas_locales()
}

/// La skin de otro jugador (para la cara en la casa). Sale de Mojang; si no es cuenta original, nada.
/// Se guarda un día en caras\ (también el "no tiene").
#[tauri::command(async)]
pub fn cara(nombre: String) -> Option<String> {
    if !regex::Regex::new(r"^[A-Za-z0-9_]{2,16}$").unwrap().is_match(&nombre) {
        return None;
    }
    let dir = carpeta_datos().join("caras");
    let png = dir.join(format!("{}.png", nombre.to_lowercase()));
    let no = dir.join(format!("{}.no", nombre.to_lowercase()));
    let fresco = |p: &std::path::Path| p.metadata().and_then(|m| m.modified()).ok().and_then(|t| t.elapsed().ok()).is_some_and(|e| e < Duration::from_secs(86_400));
    let data = |b: &[u8]| format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(b));
    if fresco(&png) {
        return std::fs::read(&png).ok().map(|b| data(&b));
    }
    if fresco(&no) {
        return None;
    }
    let bajar = || -> Option<Vec<u8>> {
        let r = red::cliente().get(format!("https://api.mojang.com/users/profiles/minecraft/{nombre}")).timeout(Duration::from_secs(10)).send().ok()?;
        if r.status().as_u16() != 200 {
            return Some(vec![]);
        }
        let id = r.json::<Value>().ok()?["id"].as_str()?.to_string();
        let p: Value = red::cliente().get(format!("https://sessionserver.mojang.com/session/minecraft/profile/{id}")).timeout(Duration::from_secs(10)).send().ok()?.json().ok()?;
        let tx = p["properties"].as_array()?.iter().find(|x| x["name"] == "textures")?["value"].as_str()?.to_string();
        let t: Value = serde_json::from_slice(&base64::engine::general_purpose::STANDARD.decode(tx).ok()?).ok()?;
        let url = t["textures"]["SKIN"]["url"].as_str()?.replacen("http://", "https://", 1);
        if !url.starts_with("https://textures.minecraft.net/") {
            return Some(vec![]);
        }
        let b = red::cliente().get(url).timeout(Duration::from_secs(10)).send().ok()?.bytes().ok()?.to_vec();
        revisar_skin(&b).ok()?;
        Some(b)
    };
    let _ = std::fs::create_dir_all(&dir);
    match bajar() {
        Some(b) if !b.is_empty() => {
            let _ = std::fs::write(&png, &b);
            Some(data(&b))
        }
        Some(_) => {
            let _ = std::fs::write(&no, b"");
            None
        }
        None => None,
    }
}
