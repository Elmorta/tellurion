// Casas sin servidor de un amigo: un mundo propio (nuevo o traído), un servidor por IP suelta, y
// lo que dice el level.dat de cada mundo (qué día es adentro, cuándo se jugó).
use crate::casas::{self, crear_local, guardar_local, juego_de, leer_local, Casa};
use crate::{cargadores, extra};
use flate2::read::GzDecoder;
use serde_json::{json, Value};
use std::io::Read;
use std::path::{Path, PathBuf};

/* ------------------------------------------------- NBT (lo justo y necesario) --- */

struct Nbt<'a> {
    b: &'a [u8],
    i: usize,
}

impl<'a> Nbt<'a> {
    fn tomar(&mut self, n: usize) -> Option<&'a [u8]> {
        let s = self.b.get(self.i..self.i + n)?;
        self.i += n;
        Some(s)
    }
    fn u16(&mut self) -> Option<u16> {
        Some(u16::from_be_bytes(self.tomar(2)?.try_into().ok()?))
    }
    fn i32(&mut self) -> Option<i32> {
        Some(i32::from_be_bytes(self.tomar(4)?.try_into().ok()?))
    }
    fn texto(&mut self) -> Option<String> {
        let n = self.u16()? as usize;
        Some(String::from_utf8_lossy(self.tomar(n)?).into_owned())
    }
    /// Lee un valor del tipo `t`. Los compuestos se vuelven objetos; las listas, arreglos; lo demás, números o texto.
    fn valor(&mut self, t: u8, hondo: u32) -> Option<Value> {
        if hondo > 64 {
            return None;
        }
        Some(match t {
            1 => json!(self.tomar(1)?[0] as i8),
            2 => json!(i16::from_be_bytes(self.tomar(2)?.try_into().ok()?)),
            3 => json!(self.i32()?),
            4 => json!(i64::from_be_bytes(self.tomar(8)?.try_into().ok()?)),
            5 => json!(f32::from_be_bytes(self.tomar(4)?.try_into().ok()?)),
            6 => json!(f64::from_be_bytes(self.tomar(8)?.try_into().ok()?)),
            7 => {
                let n = self.i32()?.max(0) as usize;
                self.tomar(n)?;
                Value::Null
            }
            8 => json!(self.texto()?),
            9 => {
                let tt = self.tomar(1)?[0];
                let n = self.i32()?.max(0) as usize;
                let mut v = Vec::with_capacity(n.min(4096));
                for _ in 0..n {
                    v.push(self.valor(tt, hondo + 1)?);
                }
                Value::Array(v)
            }
            10 => {
                let mut o = serde_json::Map::new();
                loop {
                    let tt = self.tomar(1)?[0];
                    if tt == 0 {
                        break;
                    }
                    let k = self.texto()?;
                    let v = self.valor(tt, hondo + 1)?;
                    o.insert(k, v);
                }
                Value::Object(o)
            }
            11 => {
                let n = self.i32()?.max(0) as usize;
                self.tomar(n * 4)?;
                Value::Null
            }
            12 => {
                let n = self.i32()?.max(0) as usize;
                self.tomar(n * 8)?;
                Value::Null
            }
            _ => return None,
        })
    }
}

pub fn leer_level(ruta: &Path) -> Option<Value> {
    let crudo = std::fs::read(ruta).ok()?;
    let mut datos = vec![];
    if GzDecoder::new(&crudo[..]).read_to_end(&mut datos).is_err() {
        datos = crudo;
    }
    let mut n = Nbt { b: &datos, i: 0 };
    if n.tomar(1)?[0] != 10 {
        return None;
    }
    n.texto()?;
    n.valor(10, 0)
}

/// Lo que se muestra de un mundo: nombre, día adentro del juego, última vez, versión.
pub fn info_mundo(dir: &Path) -> Value {
    let Some(l) = leer_level(&dir.join("level.dat")) else { return json!({ "carpeta": dir.file_name().map(|n| n.to_string_lossy().to_string()) }) };
    let d = &l["Data"];
    let tiempo = d["DayTime"].as_i64().or(d["Time"].as_i64()).unwrap_or(0);
    json!({
        "carpeta": dir.file_name().map(|n| n.to_string_lossy().to_string()),
        "nombre": d["LevelName"],
        "dia": tiempo / 24000 + 1,
        "ultima": d["LastPlayed"],
        "version": d["Version"]["Name"],
        "modo": d["GameType"],
        "duro": d["hardcore"].as_i64() == Some(1),
        "trucos": d["allowCommands"].as_i64() == Some(1),
    })
}

#[tauri::command(async)]
pub fn casa_mundos(id: String) -> Value {
    let Some(j) = juego_de(&id) else { return json!({ "mundos": [] }) };
    let mut v: Vec<(u64, Value)> = std::fs::read_dir(j.join("saves"))
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .filter(|e| e.path().join("level.dat").exists())
        .map(|e| {
            let i = info_mundo(&e.path());
            (i["ultima"].as_u64().unwrap_or(0), i)
        })
        .collect();
    v.sort_by(|a, b| b.0.cmp(&a.0));
    let elegido = leer_local(&id).and_then(|l| l["mundo"].as_str().map(String::from)).unwrap_or_default();
    json!({ "mundos": v.into_iter().map(|x| x.1).collect::<Vec<_>>(), "elegido": elegido })
}

/// Cuál de los mundos de la casa abre "Jugar" directo.
#[tauri::command]
pub fn casa_mundo_elegir(id: String, carpeta: String) -> Result<(), String> {
    let mut l = leer_local(&id).ok_or("Esta casa es de un servidor: ahí el mundo lo tiene el dueño.")?;
    l["mundo"] = json!(carpeta);
    guardar_local(&id, &l)
}

/// Después de jugar una casa de mundo nuevo: el mundo que se creó adentro pasa a ser el de la casa.
pub fn adoptar_mundo_nuevo(id: &str) {
    let Some(mut l) = leer_local(id) else { return };
    if l["tipo"] != "mundo" || l["mundo"].as_str().is_some_and(|m| !m.is_empty() && juego_de(id).is_some_and(|j| j.join("saves").join(m).exists())) {
        return;
    }
    let Some(j) = juego_de(id) else { return };
    let nuevo = std::fs::read_dir(j.join("saves"))
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .filter(|e| e.path().join("level.dat").exists())
        .max_by_key(|e| e.metadata().and_then(|m| m.modified()).ok());
    if let Some(e) = nuevo {
        l["mundo"] = json!(e.file_name().to_string_lossy());
        let _ = guardar_local(id, &l);
    }
}

/* ---------------------------------------------------------- casas nuevas --- */

fn mc_de_texto(t: &str) -> Option<String> {
    regex::Regex::new(r"\b1\.\d{1,2}(\.\d{1,2})?\b").unwrap().find(t).map(|m| m.as_str().to_string())
}

/// Servidor de cualquiera por su IP: sin mods (Paper, vanilla...). La versión la dice el servidor.
#[tauri::command(async)]
pub fn casa_ip(nombre: String, direccion: String, minecraft: Option<String>) -> Result<Casa, String> {
    let dir = direccion.trim().trim_start_matches("minecraft://").trim_end_matches('/').to_string();
    if dir.is_empty() || dir.contains(' ') {
        return Err("Esa dirección no parece de un servidor.".into());
    }
    let mc = match minecraft.filter(|m| !m.is_empty()) {
        Some(m) => m,
        None => {
            let p = crate::ping::ping(dir.clone(), None);
            let v = p["version"].as_str().unwrap_or("");
            mc_de_texto(v).ok_or_else(|| {
                if p["prendido"].as_bool() == Some(true) {
                    format!("El servidor dice que es \"{v}\" y no sé qué Minecraft es: elegí la versión a mano.")
                } else {
                    "El servidor no contesta ahora: elegí la versión de Minecraft a mano.".to_string()
                }
            })?
        }
    };
    let mut m = cargadores::manifiesto(&mc, "vanilla", "", 4)?;
    m["direccion"] = json!(dir);
    let n = if nombre.trim().is_empty() { dir.split(':').next().unwrap_or(&dir).to_string() } else { nombre.trim().to_string() };
    crear_local(&n, "ip", m, "")
}

/// Mundo nuevo: elegís versión y (si querés) cargador. Lo creás adentro del juego la primera vez.
#[tauri::command(async)]
pub fn casa_mundo_nuevo(nombre: String, minecraft: String, cargador: String) -> Result<Casa, String> {
    let m = cargadores::manifiesto(&minecraft, &cargador, "", if cargador == "vanilla" { 3 } else { 5 })?;
    let c = crear_local(nombre.trim(), "mundo", m.clone(), "")?;
    cargadores::preparar_carpeta(&m, Path::new(&c.carpeta_juego))?;
    Ok(c)
}

fn buscar_level(dir: &Path, hondo: u32) -> Option<PathBuf> {
    if dir.join("level.dat").exists() {
        return Some(dir.to_path_buf());
    }
    if hondo > 2 {
        return None;
    }
    std::fs::read_dir(dir).ok()?.filter_map(Result::ok).filter(|e| e.path().is_dir()).find_map(|e| buscar_level(&e.path(), hondo + 1))
}

fn carpeta_libre(saves: &Path, base: &str) -> PathBuf {
    let limpio: String = base.chars().map(|c| if "<>:\"/\\|?*".contains(c) { '_' } else { c }).collect();
    let limpio = if limpio.trim().is_empty() { "Mundo".to_string() } else { limpio.trim().to_string() };
    let mut p = saves.join(&limpio);
    let mut k = 2;
    while p.exists() {
        p = saves.join(format!("{limpio} ({k})"));
        k += 1;
    }
    p
}

/// Trae un mundo (carpeta o .zip) a una casa. Sin `id`: arma una casa nueva para ese mundo con la
/// versión que dice su level.dat. El original no se toca.
#[tauri::command(async)]
pub fn mundo_traer(ruta: String, id: Option<String>) -> Result<Value, String> {
    let origen = PathBuf::from(&ruta);
    let temporal = std::env::temp_dir().join(format!("treehouse-mundo-{}", casas::ahora()));
    let dir = if origen.is_file() && ruta.to_lowercase().ends_with(".zip") {
        let mut z = zip::ZipArchive::new(std::fs::File::open(&origen).map_err(|e| e.to_string())?).map_err(|_| "Ese .zip está roto.".to_string())?;
        z.extract(&temporal).map_err(|e| e.to_string())?;
        buscar_level(&temporal, 0)
    } else if origen.is_dir() {
        buscar_level(&origen, 0)
    } else if origen.file_name().is_some_and(|n| n == "level.dat") {
        origen.parent().map(Path::to_path_buf)
    } else {
        None
    };
    let resultado = (|| {
        let dir = dir.ok_or("Ahí no hay un mundo de Minecraft (falta el level.dat).")?;
        let info = info_mundo(&dir);
        let nombre = info["nombre"].as_str().map(String::from).unwrap_or_else(|| dir.file_name().unwrap().to_string_lossy().to_string());
        let id = match id {
            Some(i) => i,
            None => {
                let mc = info["version"].as_str().and_then(mc_de_texto).ok_or("No sé de qué versión es ese mundo: armá una casa de mundo nuevo con la versión y traelo ahí.")?;
                let m = cargadores::manifiesto(&mc, "vanilla", "", 3)?;
                crear_local(&nombre, "mundo", m, &ruta)?.id
            }
        };
        let saves = juego_de(&id).ok_or("No encuentro la carpeta de la casa.")?.join("saves");
        std::fs::create_dir_all(&saves).map_err(|e| e.to_string())?;
        let destino = carpeta_libre(&saves, &dir.file_name().unwrap().to_string_lossy());
        extra::copiar_carpeta(&dir, &destino)?;
        let carpeta = destino.file_name().unwrap().to_string_lossy().to_string();
        if let Some(mut l) = leer_local(&id) {
            if l["mundo"].as_str().unwrap_or("").is_empty() || l["tipo"] == "mundo" {
                l["mundo"] = json!(carpeta);
                guardar_local(&id, &l)?;
            }
        }
        extra::casa_anotar(id.clone(), format!("Traje el mundo {nombre}"));
        Ok(json!({ "id": id, "carpeta": carpeta, "info": info_mundo(&destino) }))
    })();
    let _ = std::fs::remove_dir_all(&temporal);
    resultado
}

/// Para la pantalla de la casa: la línea "Día 41 · jugaste ayer" sale de acá.
#[tauri::command(async)]
pub fn casa_mundo_info(id: String) -> Value {
    let Some(l) = leer_local(&id) else { return Value::Null };
    let Some(m) = l["mundo"].as_str().filter(|m| !m.is_empty()) else { return Value::Null };
    let Some(j) = juego_de(&id) else { return Value::Null };
    let dir = j.join("saves").join(m);
    if !dir.exists() {
        return Value::Null;
    }
    info_mundo(&dir)
}
