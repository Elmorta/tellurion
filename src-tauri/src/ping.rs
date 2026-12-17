// Server List Ping: lo mismo que hace Minecraft en la lista de Multijugador para saber si el
// servidor está prendido y quién está adentro.
use serde_json::{json, Value};
use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::{Duration, Instant};

fn varint(mut v: u32, out: &mut Vec<u8>) {
    loop {
        if v & !0x7f == 0 {
            out.push(v as u8);
            return;
        }
        out.push((v & 0x7f | 0x80) as u8);
        v >>= 7;
    }
}

fn leer_varint(s: &mut TcpStream) -> std::io::Result<u32> {
    let (mut v, mut corr) = (0u32, 0);
    loop {
        let mut b = [0u8];
        s.read_exact(&mut b)?;
        v |= ((b[0] & 0x7f) as u32) << corr;
        if b[0] & 0x80 == 0 {
            return Ok(v);
        }
        corr += 7;
        if corr > 28 {
            return Err(std::io::Error::other("varint"));
        }
    }
}

fn paquete(cuerpo: &[u8]) -> Vec<u8> {
    let mut p = vec![];
    varint(cuerpo.len() as u32, &mut p);
    p.extend_from_slice(cuerpo);
    p
}

fn consultar(direccion: &str) -> std::io::Result<Value> {
    let (host, puerto) = match direccion.rsplit_once(':') {
        Some((h, p)) if p.parse::<u16>().is_ok() => (h.to_string(), p.parse::<u16>().unwrap()),
        _ => (direccion.to_string(), 25565),
    };
    let dir = (host.as_str(), puerto).to_socket_addrs()?.next().ok_or_else(|| std::io::Error::other("sin IP"))?;
    let t0 = Instant::now();
    let mut s = TcpStream::connect_timeout(&dir, Duration::from_secs(3))?;
    let ms = t0.elapsed().as_millis() as u64;
    s.set_read_timeout(Some(Duration::from_secs(4)))?;
    let mut h = vec![0x00];
    varint(767, &mut h); // 1.21.1
    varint(host.len() as u32, &mut h);
    h.extend_from_slice(host.as_bytes());
    h.extend_from_slice(&puerto.to_be_bytes());
    h.push(1);
    s.write_all(&paquete(&h))?;
    s.write_all(&paquete(&[0x00]))?;
    let _largo = leer_varint(&mut s)?;
    let _id = leer_varint(&mut s)?;
    let n = leer_varint(&mut s)? as usize;
    if n > 1 << 21 {
        return Err(std::io::Error::other("respuesta enorme"));
    }
    let mut buf = vec![0u8; n];
    s.read_exact(&mut buf)?;
    let r: Value = serde_json::from_slice(&buf).map_err(std::io::Error::other)?;
    let motd = sin_colores(&texto(&r["description"]));
    // el portero del panel contesta por el server cuando duerme (y lo prende cuando alguien entra)
    let portero = r.get("forgeData").is_none() && r.get("modinfo").is_none();
    let motd_min = motd.to_lowercase();
    // el panel lo apaga guardando si la compu se recalienta: el portero dice "Descansando por calor" y no se prende
    let calor = portero && motd_min.contains("descansando por calor");
    let dormido = !calor && portero && motd_min.contains("durmiendo");
    let nombres: Vec<Value> = r["players"]["sample"].as_array().map(|a| a.iter().filter_map(|p| p["name"].as_str()).map(|n| json!(n)).collect()).unwrap_or_default();
    Ok(json!({
        "prendido": true,
        "jugadores": r["players"]["online"].as_u64().unwrap_or(0),
        "max": r["players"]["max"].as_u64().unwrap_or(0),
        "nombres": nombres,
        "version": r["version"]["name"].as_str().unwrap_or(""),
        "ms": ms,
        "motd": motd,
        "dormido": dormido,
        "calor": calor,
    }))
}

/// El texto de un mensaje de Minecraft, venga como texto suelto o como componente con "extra".
fn texto(v: &Value) -> String {
    match v {
        Value::String(s) => s.clone(),
        Value::Array(a) => a.iter().map(texto).collect(),
        Value::Object(o) => {
            let mut t = o.get("text").and_then(|x| x.as_str()).unwrap_or("").to_string();
            if let Some(e) = o.get("extra") {
                t.push_str(&texto(e));
            }
            t
        }
        _ => String::new(),
    }
}

fn sin_colores(s: &str) -> String {
    let mut out = String::new();
    let mut it = s.chars();
    while let Some(c) = it.next() {
        if c == '\u{a7}' {
            it.next();
        } else {
            out.push(c);
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

#[tauri::command(async)]
pub fn ping(direccion: String, otra: Option<String>) -> Value {
    // "otra" es la dirección por la que se entró la última vez (la de la red de casa, si el server está ahí)
    let otra = otra.unwrap_or_default();
    let (a, b) = (direccion.trim(), otra.trim());
    for (k, d) in [a, b].into_iter().enumerate() {
        if d.is_empty() || (k == 1 && d == a) {
            continue;
        }
        if let Ok(mut r) = consultar(d) {
            r["por"] = json!(d);
            return r;
        }
    }
    json!({ "prendido": false })
}

/// Despierta un servidor dormido: el "portero" del panel lo prende al recibir un login (como hace
/// el motor antes de abrir el juego). Prueba primero la dirección de la red de casa, si hay.
/// Devuelve true si estaba durmiendo y le llegó el login.
#[tauri::command(async)]
pub fn despertar(direccion: String, otra: Option<String>) -> bool {
    let nombre: String = crate::casas::jugador().chars().filter(|c| c.is_ascii_alphanumeric() || *c == '_').take(16).collect();
    let nombre = if nombre.is_empty() { crate::NOMBRE_APP.to_string() } else { nombre };
    let otra = otra.unwrap_or_default();
    for d in [otra.trim(), direccion.trim()] {
        if d.is_empty() { continue }
        let Ok(v) = consultar(d) else { continue };
        if !v["dormido"].as_bool().unwrap_or(false) { return false }
        let (host, puerto) = match d.rsplit_once(':') {
            Some((h, p)) if p.parse::<u16>().is_ok() => (h.to_string(), p.parse::<u16>().unwrap()),
            _ => (d.to_string(), 25565),
        };
        let Some(dir) = (host.as_str(), puerto).to_socket_addrs().ok().and_then(|mut x| x.next()) else { continue };
        let Ok(mut s) = TcpStream::connect_timeout(&dir, Duration::from_secs(5)) else { continue };
        let _ = s.set_read_timeout(Some(Duration::from_secs(5)));
        let marca = format!("{host}\0FML3\0");
        let mut h = vec![0x00];
        varint(763, &mut h);
        varint(marca.len() as u32, &mut h);
        h.extend_from_slice(marca.as_bytes());
        h.extend_from_slice(&puerto.to_be_bytes());
        h.push(2);
        let mut l = vec![0x00];
        varint(nombre.len() as u32, &mut l);
        l.extend_from_slice(nombre.as_bytes());
        l.push(0);
        if s.write_all(&paquete(&h)).and_then(|_| s.write_all(&paquete(&l))).is_err() { continue }
        let mut b = [0u8; 1];
        let _ = s.read(&mut b);
        return true;
    }
    false
}
