// El taller de verdad: la pared (mods guardados), los borradores de la mesa y sus secciones, y lo
// que sale de la mesa: una casa armada con esos mods, un .mrpack, o una prueba rápida.
// Los mods salen solo de Modrinth (respetando su límite de pedidos, ver red.rs).
use crate::casas::{self, crear_local, guardar_local, leer_local, Casa};
use crate::{cargadores, carpeta_datos, escribir_json, extra, leer_json, red};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use tauri::{AppHandle, Emitter};

pub static PARED: Mutex<()> = Mutex::new(());

pub fn ruta_pared() -> PathBuf {
    carpeta_datos().join("pared.json")
}

fn ruta_taller() -> PathBuf {
    carpeta_datos().join("taller.json")
}

pub fn leer_pared() -> Vec<Value> {
    leer_json(&ruta_pared()).and_then(|v| v.as_array().cloned()).unwrap_or_default()
}

/// Cuelga un mod en la pared (si no estaba). Devuelve false si ya estaba.
pub fn colgar(m: Value) -> Result<bool, String> {
    let _g = PARED.lock().unwrap_or_else(|e| e.into_inner());
    let mut p = leer_pared();
    if p.iter().any(|x| x["id"] == m["id"]) {
        return Ok(false);
    }
    p.push(m);
    escribir_json(&ruta_pared(), &json!(p))?;
    Ok(true)
}

#[tauri::command]
pub fn pared_leer() -> Value {
    json!(leer_pared())
}

#[tauri::command]
pub fn pared_guardar(lista: Vec<Value>) -> Result<(), String> {
    let _g = PARED.lock().unwrap_or_else(|e| e.into_inner());
    escribir_json(&ruta_pared(), &json!(lista))
}

/// Secciones, borradores y grupos de la pared: lo guarda la pantalla tal cual.
#[tauri::command]
pub fn taller_leer() -> Value {
    leer_json(&ruta_taller()).unwrap_or(json!({}))
}

#[tauri::command]
pub fn taller_guardar(datos: Value) -> Result<(), String> {
    escribir_json(&ruta_taller(), &datos)
}

/* ------------------------------------------------------ resolver el pack --- */

fn cargadores_que_sirven(c: &str) -> Vec<&'static str> {
    match c {
        "quilt" => vec!["quilt", "fabric"],
        "neoforge" => vec!["neoforge"],
        "forge" => vec!["forge"],
        "fabric" => vec!["fabric"],
        _ => vec![],
    }
}

/// La mejor versión de un proyecto para ese cargador y Minecraft: la última "release", si no la última que haya.
pub fn mejor_version(proyecto: &str, cargador: &str, mc: &str) -> Result<Option<Value>, String> {
    mejor_version_con(proyecto, &cargadores_que_sirven(cargador), mc)
}

/// Lo mismo con los "cargadores" de Modrinth a mano: texturas son "minecraft", shaders "iris".
fn mejor_version_con(proyecto: &str, loaders: &[&str], mc: &str) -> Result<Option<Value>, String> {
    let loaders = serde_json::to_string(loaders).unwrap();
    let gv = serde_json::to_string(&[mc]).unwrap();
    let ruta = format!("/project/{}/version?loaders={}&game_versions={}", extra::urlencode(proyecto), extra::urlencode(&loaders), extra::urlencode(&gv));
    let v = red::modrinth(&ruta, None)?;
    let lista = v.as_array().cloned().unwrap_or_default();
    Ok(lista.iter().find(|x| x["version_type"] == "release").or(lista.first()).cloned())
}

fn archivo_de(v: &Value, slug: &str, titulo: &str) -> Option<Value> {
    let files = v["files"].as_array()?;
    let f = files.iter().find(|f| f["primary"].as_bool() == Some(true)).or(files.first())?;
    Some(json!({
        "slug": slug,
        "nombre": titulo,
        "proyecto": v["project_id"],
        "version": v["version_number"],
        "archivo": f["filename"],
        "url": f["url"],
        "sha1": f["hashes"]["sha1"],
        "sha512": f["hashes"]["sha512"],
        "tam": f["size"],
    }))
}

/// De la lista de mods (slugs o ids de Modrinth) saca los archivos para ese cargador y versión,
/// sumando lo que cada uno necesita. Avisa lo que no existe y lo que se pelea.
#[tauri::command(async)]
pub fn pack_resolver(app: AppHandle, mods: Vec<String>, cargador: String, minecraft: String, otros: Option<Vec<Value>>, fijas: Option<HashMap<String, String>>, sin: Option<Vec<String>>) -> Result<Value, String> {
    // dependencias que el usuario sacó a mano (0.6.0, más libre): no se vuelven a sumar solas
    let sin: HashSet<String> = sin.unwrap_or_default().into_iter().collect();
    let cargador = cargador.to_lowercase();
    // versiones que el arreglador probó que andan (CustomSkinLoader 15.1 rompe en Forge 1.20.1, la 15.0.1 no): van esas y no la última
    let fijas = fijas.unwrap_or_default();
    if cargador == "vanilla" {
        return Ok(json!({ "archivos": [], "faltan": mods, "sumados": [], "peleas": [] }));
    }
    // texturas y shaders: van a su carpeta y no traen dependencias
    let mut de_otros = vec![];
    let mut faltan_otros = vec![];
    for o in otros.unwrap_or_default() {
        let (Some(slug), Some(carpeta)) = (o["slug"].as_str(), o["carpeta"].as_str()) else { continue };
        if !matches!(carpeta, "resourcepacks" | "shaderpacks") {
            continue;
        }
        let loaders: Vec<&str> = if carpeta == "shaderpacks" { vec!["iris"] } else { vec!["minecraft"] };
        let titulo = o["nombre"].as_str().unwrap_or(slug);
        // el creador puede fijar la versión elegida a mano (de ese proyecto; si no dice que anda con este Minecraft, va igual: "no probada")
        let fija = o["version"].as_str().and_then(|vid| red::modrinth(&format!("/version/{}", extra::urlencode(vid)), None).ok()).filter(|v| {
            (v["project_id"].as_str() == Some(slug) || o["proyecto"].as_str().is_some_and(|p| v["project_id"].as_str() == Some(p)))
        });
        let elegida = match fija {
            Some(v) => Some(v),
            None => mejor_version_con(slug, &loaders, &minecraft)?,
        };
        match elegida.and_then(|v| archivo_de(&v, slug, titulo)) {
            Some(mut a) => {
                a["carpeta"] = json!(carpeta);
                a["cliente"] = json!("required");
                a["servidor"] = json!("unsupported");
                de_otros.push(a);
            }
            None => faltan_otros.push(json!({ "mod": slug, "nombre": titulo, "porque": format!("no hay para Minecraft {minecraft}") })),
        }
    }
    // al revés: así los de la lista salen antes que lo que piden los otros (Sodium no figura como "sumado por Iris")
    let mut cola: Vec<(String, Option<String>)> = mods.iter().rev().map(|m| (m.clone(), None)).collect();
    let mut vistos: HashSet<String> = HashSet::new();
    let mut archivos = vec![];
    let mut faltan = vec![];
    let mut sumados = vec![];
    let mut incompatibles: Vec<(String, String)> = vec![];
    let mut titulos: HashMap<String, String> = HashMap::new();
    // la info de los proyectos de a 100 por pedido: la mitad de pedidos que preguntando de a uno
    let mut infos: HashMap<String, Value> = HashMap::new();
    for tanda in mods.chunks(100) {
        let ids = serde_json::to_string(tanda).unwrap();
        if let Ok(Value::Array(l)) = red::modrinth(&format!("/projects?ids={}", extra::urlencode(&ids)), None) {
            for p in l {
                for k in ["id", "slug"] {
                    if let Some(x) = p[k].as_str() {
                        infos.insert(x.to_string(), p.clone());
                    }
                }
            }
        }
    }
    let total = cola.len();
    let mut hechos = 0;
    while let Some((p, por)) = cola.pop() {
        if !vistos.insert(p.clone()) {
            continue;
        }
        hechos += 1;
        let _ = app.emit("resolviendo", json!({ "n": hechos, "total": total.max(hechos), "mod": p }));
        let info = match infos.get(&p) {
            Some(i) => i.clone(),
            None => red::modrinth(&format!("/project/{}", extra::urlencode(&p)), None)?,
        };
        if info.is_null() {
            faltan.push(json!({ "mod": p, "porque": "no está en Modrinth" }));
            continue;
        }
        let (id, slug) = (info["id"].as_str().unwrap_or("").to_string(), info["slug"].as_str().unwrap_or(&p).to_string());
        vistos.insert(id.clone());
        vistos.insert(slug.clone());
        let titulo = info["title"].as_str().unwrap_or(&slug).to_string();
        titulos.insert(id.clone(), titulo.clone());
        let fija = fijas
            .get(&id)
            .or(fijas.get(&slug))
            .and_then(|vid| red::modrinth(&format!("/version/{}", extra::urlencode(vid)), None).ok())
            // la versión elegida a mano va aunque no diga que anda con esta versión (queda "no probada")
            .filter(|v| v["project_id"].as_str() == Some(id.as_str()));
        let v = match fija {
            Some(v) => v,
            None => match mejor_version(&id, &cargador, &minecraft)? {
                Some(v) => v,
                None => {
                    faltan.push(json!({ "mod": slug, "nombre": titulo, "porque": format!("no hay para {} {minecraft}", cargadores::nombre_cargador(&cargador)) }));
                    continue;
                }
            },
        };
        if let Some(por) = &por {
            sumados.push(json!({ "mod": slug, "nombre": titulo, "por": por }));
        }
        for d in v["dependencies"].as_array().into_iter().flatten() {
            let Some(pid) = d["project_id"].as_str() else { continue };
            match d["dependency_type"].as_str() {
                Some("required") if !sin.contains(pid) => cola.push((pid.to_string(), Some(titulo.clone()))),
                Some("incompatible") => incompatibles.push((id.clone(), pid.to_string())),
                _ => {}
            }
        }
        if let Some(mut a) = archivo_de(&v, &slug, &titulo) {
            // de qué lado va (Sodium solo en la compu, algunos solo en el server)
            let lado = |k: &str| match info[k].as_str() {
                Some(s @ ("required" | "optional" | "unsupported")) => s.to_string(),
                _ => "required".to_string(),
            };
            a["cliente"] = json!(lado("client_side"));
            a["servidor"] = json!(lado("server_side"));
            archivos.push(a);
        }
    }
    let ids: HashSet<String> = archivos.iter().filter_map(|a| a["proyecto"].as_str().map(String::from)).collect();
    let peleas: Vec<Value> = incompatibles
        .iter()
        .filter(|(a, b)| ids.contains(a) && ids.contains(b))
        .map(|(a, b)| json!([titulos.get(a).cloned().unwrap_or(a.clone()), titulos.get(b).cloned().unwrap_or(b.clone())]))
        .collect();
    archivos.extend(de_otros);
    faltan.extend(faltan_otros);
    let total_mb: f64 = archivos.iter().filter_map(|a| a["tam"].as_f64()).sum::<f64>() / 1_048_576.0;
    Ok(json!({ "archivos": archivos, "faltan": faltan, "sumados": sumados, "peleas": peleas, "mb": total_mb }))
}

/* ------------------------------------------------------- construir la casa --- */

/// "mods" salvo texturas y shaders, que van a su carpeta.
fn carpeta_de(a: &Value) -> &'static str {
    match a["carpeta"].as_str() {
        Some("resourcepacks") => "resourcepacks",
        Some("shaderpacks") => "shaderpacks",
        _ => "mods",
    }
}

/// Devuelve cuántos mods (.jar en mods/) quedaron.
fn bajar_mods(app: &AppHandle, id: &str, archivos: &[Value], juego: &Path) -> Result<u32, String> {
    std::fs::create_dir_all(juego.join("mods")).map_err(|e| e.to_string())?;
    let total = archivos.len();
    let mut n = 0;
    for (k, a) in archivos.iter().enumerate() {
        let (Some(url), Some(nombre)) = (a["url"].as_str(), a["archivo"].as_str()) else { continue };
        // la lista viene de la pantalla: solo se baja de Modrinth, como en casa_bajar
        if !url.starts_with("https://cdn.modrinth.com/") {
            continue;
        }
        if a["cliente"] == "unsupported" {
            continue;
        }
        let _ = app.emit("bajando", json!({ "id": id, "n": k + 1, "total": total, "archivo": nombre }));
        let es_mod = carpeta_de(a) == "mods";
        let destino = juego.join(carpeta_de(a)).join(nombre.replace(['/', '\\'], "_"));
        if !es_mod {
            if !(destino.exists() && a["sha1"].as_str().is_some_and(|s| red::sha1_archivo(&destino).as_deref() == Some(s))) {
                red::bajar(url, &destino, a["sha1"].as_str())?;
            }
            continue;
        }
        if destino.exists() && a["sha1"].as_str().is_some_and(|s| red::sha1_archivo(&destino).as_deref() == Some(s)) {
            n += 1;
            continue;
        }
        red::bajar(url, &destino, a["sha1"].as_str())?;
        n += 1;
    }
    Ok(n)
}

/// Busca en Modrinth el mod que da `modid` (el id de adentro del jar, que casi siempre es el slug), lo baja a la
/// carpeta y se fija que de verdad lo dé. Si no hay, None.
fn buscar_dep(modid: &str, cargador: &str, minecraft: &str, mods: &Path) -> Result<Option<Value>, String> {
    let mut probar: Vec<String> = vec![];
    if modid == "fabric" || modid == "fabric-api" || (modid.starts_with("fabric-") && modid.contains("-v")) {
        probar.push("fabric-api".into());
    }
    probar.push(modid.to_string());
    probar.push(modid.replace('_', "-"));
    let mut vistos = HashSet::new();
    for buscar in [false, true] {
        if buscar {
            let lds: Vec<Vec<String>> = vec![cargadores_que_sirven(cargador).iter().map(|l| format!("categories:{l}")).collect(), vec![format!("versions:{minecraft}")], vec!["project_type:mod".into()]];
            let facets = serde_json::to_string(&lds).unwrap();
            let r = red::modrinth(&format!("/search?limit=3&query={}&facets={}", extra::urlencode(modid), extra::urlencode(&facets)), None)?;
            probar = r["hits"].as_array().into_iter().flatten().filter_map(|h| h["slug"].as_str().map(String::from)).collect();
        }
        for slug in std::mem::take(&mut probar) {
            if !vistos.insert(slug.clone()) {
                continue;
            }
            let info = red::modrinth(&format!("/project/{}", extra::urlencode(&slug)), None)?;
            let Some(id) = info["id"].as_str() else { continue };
            let Some(v) = mejor_version(id, cargador, minecraft)? else { continue };
            let titulo = info["title"].as_str().unwrap_or(&slug).to_string();
            let Some(a) = archivo_de(&v, info["slug"].as_str().unwrap_or(&slug), &titulo) else { continue };
            let (Some(url), Some(nombre)) = (a["url"].as_str(), a["archivo"].as_str()) else { continue };
            if !nombre.ends_with(".jar") || !url.starts_with("https://cdn.modrinth.com/") {
                continue;
            }
            let destino = mods.join(nombre.replace(['/', '\\'], "_"));
            let ya = destino.exists();
            if !ya {
                red::bajar(url, &destino, a["sha1"].as_str())?;
            }
            if crate::exige::de_jar(&destino, cargador).da.contains(modid) {
                return Ok(Some(a));
            }
            if !ya {
                let _ = std::fs::remove_file(&destino);
            }
        }
    }
    Ok(None)
}

/// Después de bajar los mods de la prueba: lee lo que cada jar exige de verdad. Lo que falta y está en Modrinth
/// se suma; si no está, se saca el mod que lo pide (si no, el juego no abre).
#[tauri::command(async)]
pub fn pack_revisar(casa: String, cargador: String, minecraft: String, archivos: Vec<Value>) -> Result<Value, String> {
    let cargador = cargador.to_lowercase();
    let juego = casas::juego_de(&casa).ok_or("No encuentro la carpeta de la casa.")?;
    let mods = juego.join("mods");
    let mut hay: Vec<(String, crate::exige::Exige)> = std::fs::read_dir(&mods)
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .map(|e| e.file_name().to_string_lossy().to_string())
        .filter(|n| n.ends_with(".jar"))
        .map(|n| {
            let x = crate::exige::de_jar(&mods.join(&n), &cargador);
            (n, x)
        })
        .collect();
    let nombre_de = |f: &str| {
        archivos.iter().find(|a| a["archivo"] == f).and_then(|a| a["nombre"].as_str().map(String::from)).unwrap_or_else(|| f.trim_end_matches(".jar").to_string())
    };
    let (mut sumados, mut sacados) = (vec![], vec![]);
    let mut buscados: HashMap<String, bool> = HashMap::new();
    for _ in 0..5 {
        let da: HashSet<&String> = hay.iter().flat_map(|(_, x)| x.da.iter()).collect();
        let mut falta: Vec<(String, Vec<String>)> = vec![];
        for (f, x) in &hay {
            for p in x.pide.iter().filter(|p| !da.contains(p) && !crate::exige::de_base(p)) {
                match falta.iter_mut().find(|(id, _)| id == p) {
                    Some((_, q)) => q.push(f.clone()),
                    None => falta.push((p.clone(), vec![f.clone()])),
                }
            }
        }
        if falta.is_empty() {
            break;
        }
        for (modid, quienes) in falta {
            if !buscados.contains_key(&modid) {
                let a = buscar_dep(&modid, &cargador, &minecraft, &mods)?;
                buscados.insert(modid.clone(), a.is_some());
                if let Some(mut a) = a {
                    let f = a["archivo"].as_str().unwrap_or("").to_string();
                    hay.push((f.clone(), crate::exige::de_jar(&mods.join(&f), &cargador)));
                    a["por"] = json!(nombre_de(&quienes[0]));
                    a["modid"] = json!(modid);
                    sumados.push(a);
                    continue;
                }
            }
            if buscados.get(&modid) == Some(&true) {
                continue;
            }
            for f in quienes {
                if !hay.iter().any(|(n, _)| n == &f) {
                    continue;
                }
                let _ = std::fs::remove_file(mods.join(&f));
                hay.retain(|(n, _)| n != &f);
                let a = archivos.iter().find(|a| a["archivo"] == f.as_str()).cloned().unwrap_or(json!({ "archivo": f }));
                sacados.push(json!({ "archivo": f, "nombre": nombre_de(&f), "slug": a["slug"], "proyecto": a["proyecto"], "falta": modid }));
            }
        }
    }
    casas::tocar_casa(&casa, |c| c.mods = hay.len() as u32);
    Ok(json!({ "sumados": sumados, "sacados": sacados }))
}

/// Arma una casa con los mods de la mesa (o rehace la de prueba). Baja todo antes de devolverla.
#[tauri::command(async)]
pub fn pack_casa(app: AppHandle, nombre: String, cargador: String, minecraft: String, archivos: Vec<Value>, reusar: Option<String>, prueba: Option<bool>, textos: Option<Vec<Value>>, conservar: Option<Vec<String>>) -> Result<Casa, String> {
    let cargador = cargador.to_lowercase();
    let ram = if archivos.len() > 120 { 8 } else if archivos.len() > 40 { 6 } else if cargador == "vanilla" { 3 } else { 4 };
    let id = match reusar.filter(|r| casas::casa(r).is_some()) {
        Some(r) => {
            let mut l = leer_local(&r).ok_or("Esa casa no es del taller.")?;
            let viejo = (l["minecraft"].clone(), l["cargador"].clone());
            if viejo != (json!(minecraft), json!(cargador)) {
                let m = cargadores::manifiesto(&minecraft, &cargador, "", ram)?;
                for k in ["minecraft", "cargador", "cargadorNombre", "version", "java", "ram", "instalador"] {
                    l[k] = m[k].clone();
                }
                if m.get("instalador").is_none() {
                    l.as_object_mut().unwrap().remove("instalador");
                }
            }
            l["nombre"] = json!(nombre);
            guardar_local(&r, &l)?;
            casas::tocar_casa(&r, |c| {
                c.nombre = nombre.clone();
                c.minecraft = minecraft.clone();
                c.cargador = cargador.clone();
            });
            r
        }
        None => {
            let m = cargadores::manifiesto(&minecraft, &cargador, "", ram)?;
            let c = crear_local(&nombre, "pack", m, if prueba == Some(true) { "taller-prueba" } else { "taller" })?;
            if prueba == Some(true) {
                casas::tocar_casa(&c.id, |x| x.prefs = json!({ "prueba": true }));
            }
            c.id
        }
    };
    let mut l = leer_local(&id).ok_or("No encuentro la casa.")?;
    // el motor no le suma extras (Distant Horizons) a una prueba: se prueba el pack tal cual
    if prueba == Some(true) && l.get("prueba").is_none() {
        l["prueba"] = json!(true);
        guardar_local(&id, &l)?;
    }
    let juego = casas::juego_de(&id).ok_or("No encuentro la carpeta de la casa.")?;
    cargadores::preparar_carpeta(&l, &juego)?;
    let mods = juego.join("mods");
    // lo que ya no va se saca (antes queda la foto de cómo estaba)
    // "conservar": jars que no son de Modrinth (de un pack importado) y no se tocan al actualizar
    let quedan: HashSet<String> = archivos.iter().filter_map(|a| a["archivo"].as_str().map(String::from)).chain(conservar.unwrap_or_default()).collect();
    if mods.exists() {
        // sin la foto no se borra nada: es la única forma de volver atrás
        extra::foto_mods(&id, "Antes de rehacerla desde la mesa", true).map_err(|e| format!("No pude guardar cómo estaban los mods, así que no toqué nada: {e}"))?;
        for e in std::fs::read_dir(&mods).into_iter().flatten().filter_map(Result::ok) {
            let n = e.file_name().to_string_lossy().to_string();
            if n.ends_with(".jar") && !quedan.contains(&n) {
                let _ = std::fs::remove_file(e.path());
            }
        }
    }
    let n = bajar_mods(&app, &id, &archivos, &juego)?;
    escribir_textos(&juego, &textos.unwrap_or_default())?;
    casas::tocar_casa(&id, |c| c.mods = n);
    let _ = extra::foto_mods(&id, "Armada en la mesa del taller", true);
    extra::casa_anotar(id.clone(), format!("Armada en la mesa con {n} mods"));
    casas::casa(&id).ok_or("No encuentro la casa.".into())
}

/* ------------------------------------------------- la otra mitad del pack --- */

/// Una ruta relativa que no se escapa de la carpeta del juego.
fn ruta_segura(r: &str) -> Option<&str> {
    let r = r.trim();
    let mala = r.is_empty() || r.contains("..") || r.contains(':') || r.starts_with(['/', '\\']) || r.contains('\\');
    (!mala).then_some(r)
}

/// options.txt tiene una línea "clave:valor" por ajuste: se cambian solo las claves que vienen.
fn mezclar_opciones(viejo: &str, nuevo: &str) -> String {
    let mut vienen: Vec<(String, String)> = vec![];
    for l in nuevo.lines() {
        if let Some((k, v)) = l.split_once(':') {
            vienen.push((k.to_string(), v.to_string()));
        }
    }
    let mut usadas: HashSet<String> = HashSet::new();
    let mut s = String::new();
    for l in viejo.lines() {
        let k = l.split_once(':').map(|(k, _)| k).unwrap_or("");
        match vienen.iter().find(|(x, _)| x == k) {
            Some((k, v)) => {
                s += &format!("{k}:{v}\n");
                usadas.insert(k.clone());
            }
            None => s += &format!("{l}\n"),
        }
    }
    for (k, v) in &vienen {
        if !usadas.contains(k) {
            s += &format!("{k}:{v}\n");
        }
    }
    s
}

/// Escribe en la casa los archivos de la otra mitad (los de la compu y los de los dos lados; los del server no).
fn escribir_textos(juego: &Path, textos: &[Value]) -> Result<(), String> {
    for t in textos {
        let (Some(r), Some(texto)) = (t["ruta"].as_str().and_then(ruta_segura), t["texto"].as_str()) else { continue };
        if t["lado"] == "servidor" {
            continue;
        }
        let destino = juego.join(r);
        let datos = if r == "options.txt" { mezclar_opciones(&std::fs::read_to_string(&destino).unwrap_or_default(), texto) } else { texto.to_string() };
        extra::escribir_archivo(&destino, datos.as_bytes())?;
    }
    Ok(())
}

/// Lo que el juego dejó en una carpeta (o archivo) de la casa, como texto: las misiones que armaste, las teclas.
#[tauri::command(async)]
pub fn casa_textos(id: String, ruta: String) -> Result<Vec<Value>, String> {
    let r = ruta_segura(&ruta).ok_or("Ruta rara.")?;
    let juego = casas::juego_de(&id).ok_or("No encuentro la carpeta de la casa.")?;
    let base = juego.join(r);
    let mut out = vec![];
    let mut pila = vec![base.clone()];
    while let Some(p) = pila.pop() {
        if out.len() >= 2000 {
            break;
        }
        if p.is_dir() {
            pila.extend(std::fs::read_dir(&p).into_iter().flatten().filter_map(Result::ok).map(|e| e.path()));
        } else if p.metadata().map(|m| m.len() > 2_000_000).unwrap_or(true) {
            continue;
        } else if let Ok(t) = std::fs::read_to_string(&p) {
            let rel = p.strip_prefix(&juego).map(|x| x.to_string_lossy().replace('\\', "/")).unwrap_or_default();
            out.push(json!({ "ruta": rel, "texto": t }));
        }
    }
    Ok(out)
}

/* ------------------------------------------------------------------ .mrpack --- */

fn clave_dependencia(c: &str) -> &'static str {
    match c {
        "neoforge" => "neoforge",
        "forge" => "forge",
        "fabric" => "fabric-loader",
        "quilt" => "quilt-loader",
        _ => "",
    }
}

fn escritorio() -> PathBuf {
    crate::so::escritorio()
}

/// Guarda el pack como .mrpack en el escritorio (lo abre Modrinth App, Prism y casi todos).
#[tauri::command(async)]
pub fn pack_exportar(nombre: String, cargador: String, minecraft: String, archivos: Vec<Value>, textos: Option<Vec<Value>>) -> Result<String, String> {
    let cargador = cargador.to_lowercase();
    let version = cargadores::ultima_version(&cargador, &minecraft)?;
    let env = |v: &Value| if v == "unsupported" { "unsupported" } else { "required" };
    let files: Vec<Value> = archivos
        .iter()
        .map(|a| {
            json!({
                "path": format!("{}/{}", carpeta_de(a), a["archivo"].as_str().unwrap_or("")),
                "hashes": { "sha1": a["sha1"], "sha512": a["sha512"] },
                // "optional" en un .mrpack hace que el instalador pregunte: si está en el pack, va
                "env": { "client": env(&a["cliente"]), "server": env(&a["servidor"]) },
                "downloads": [a["url"]],
                "fileSize": a["tam"],
            })
        })
        .collect();
    let mut dep = json!({ "minecraft": minecraft });
    let k = clave_dependencia(&cargador);
    if !k.is_empty() {
        dep[k] = json!(version);
    }
    let indice = json!({ "formatVersion": 1, "game": "minecraft", "versionId": "1.0.0", "name": nombre, "summary": format!("Armado en el taller de {}", crate::NOMBRE_APP), "files": files, "dependencies": dep });
    let limpio: String = nombre.chars().map(|c| if "<>:\"/\\|?*".contains(c) { ' ' } else { c }).collect();
    let mut ruta = escritorio().join(format!("{}.mrpack", limpio.trim()));
    let mut k = 2;
    while ruta.exists() {
        ruta = escritorio().join(format!("{} ({k}).mrpack", limpio.trim()));
        k += 1;
    }
    let f = std::fs::File::create(&ruta).map_err(|e| e.to_string())?;
    let mut z = zip::ZipWriter::new(f);
    z.start_file("modrinth.index.json", zip::write::SimpleFileOptions::default()).map_err(|e| e.to_string())?;
    z.write_all(serde_json::to_string_pretty(&indice).unwrap().as_bytes()).map_err(|e| e.to_string())?;
    // la otra mitad: overrides/ va a los dos lados, client-overrides/ y server-overrides/ a uno solo
    for t in textos.unwrap_or_default() {
        let (Some(r), Some(texto)) = (t["ruta"].as_str().and_then(ruta_segura), t["texto"].as_str()) else { continue };
        let raiz = match t["lado"].as_str() {
            Some("cliente") => "client-overrides",
            Some("servidor") => "server-overrides",
            _ => "overrides",
        };
        z.start_file(format!("{raiz}/{r}"), zip::write::SimpleFileOptions::default()).map_err(|e| e.to_string())?;
        z.write_all(texto.as_bytes()).map_err(|e| e.to_string())?;
    }
    z.finish().map_err(|e| e.to_string())?;
    Ok(ruta.to_string_lossy().to_string())
}

pub(crate) const DOMINIOS_MRPACK: &[&str] = &["cdn.modrinth.com", "github.com", "raw.githubusercontent.com", "gitlab.com"];

/// Trae un .mrpack (soltado encima o elegido) como casa nueva: baja sus archivos y saca los overrides.
#[tauri::command(async)]
pub fn pack_importar(app: AppHandle, ruta: String) -> Result<Casa, String> {
    let mut z = zip::ZipArchive::new(std::fs::File::open(&ruta).map_err(|e| e.to_string())?).map_err(|_| "Ese .mrpack está roto.".to_string())?;
    let mut t = String::new();
    z.by_name("modrinth.index.json").map_err(|_| "No es un pack de Modrinth.".to_string())?.read_to_string(&mut t).map_err(|e| e.to_string())?;
    let idx: Value = serde_json::from_str(&t).map_err(|e| e.to_string())?;
    let d = &idx["dependencies"];
    let mc = d["minecraft"].as_str().ok_or("El pack no dice de qué Minecraft es.")?.to_string();
    let (cargador, version) = [("neoforge", "neoforge"), ("forge", "forge"), ("fabric-loader", "fabric"), ("quilt-loader", "quilt")]
        .iter()
        .find_map(|(k, c)| d[*k].as_str().map(|v| (c.to_string(), v.to_string())))
        .unwrap_or(("vanilla".into(), String::new()));
    let nombre = idx["name"].as_str().unwrap_or("Pack de Modrinth").to_string();
    let n_archivos = idx["files"].as_array().map(|a| a.len()).unwrap_or(0);
    let m = cargadores::manifiesto(&mc, &cargador, &version, if n_archivos > 120 { 8 } else { 6 })?;
    let c = crear_local(&nombre, "pack", m.clone(), &ruta)?;
    let juego = PathBuf::from(&c.carpeta_juego);
    cargadores::preparar_carpeta(&m, &juego)?;
    let files: Vec<&Value> = idx["files"].as_array().into_iter().flatten().filter(|f| f["env"]["client"] != "unsupported").collect();
    let total = files.len();
    for (k, f) in files.iter().enumerate() {
        let path = f["path"].as_str().unwrap_or("");
        if path.is_empty() || path.contains("..") || path.starts_with(['/', '\\']) || path.contains(':') {
            continue;
        }
        let url = f["downloads"].as_array().into_iter().flatten().filter_map(|u| u.as_str()).find(|u| DOMINIOS_MRPACK.iter().any(|d| u.starts_with(&format!("https://{d}/"))));
        let Some(url) = url else { continue };
        let _ = app.emit("bajando", json!({ "id": c.id, "n": k + 1, "total": total, "archivo": path }));
        // el formato .mrpack exige el hash: un archivo sin hash no se baja (podría ser cualquier cosa)
        let Some(sha1) = f["hashes"]["sha1"].as_str() else { continue };
        red::bajar(url, &juego.join(path), Some(sha1))?;
    }
    for i in 0..z.len() {
        let mut e = z.by_index(i).map_err(|e| e.to_string())?;
        let Some(n) = e.enclosed_name() else { continue };
        let rel = n.strip_prefix("overrides").or_else(|_| n.strip_prefix("client-overrides")).ok().map(Path::to_path_buf);
        let Some(rel) = rel.filter(|r| !r.as_os_str().is_empty()) else { continue };
        let destino = juego.join(rel);
        if e.is_dir() {
            let _ = std::fs::create_dir_all(&destino);
            continue;
        }
        let mut datos = vec![];
        e.read_to_end(&mut datos).map_err(|e| e.to_string())?;
        extra::escribir_archivo(&destino, &datos)?;
    }
    let n = std::fs::read_dir(juego.join("mods")).map(|it| it.filter_map(Result::ok).filter(|e| e.file_name().to_string_lossy().ends_with(".jar")).count()).unwrap_or(0) as u32;
    casas::tocar_casa(&c.id, |x| x.mods = n);
    let _ = extra::foto_mods(&c.id, "Como vino en el .mrpack", true);
    extra::casa_anotar(c.id.clone(), format!("La traje de un .mrpack ({n} mods)"));
    Ok(casas::casa(&c.id).unwrap_or(c))
}

/// Los mods de una casa, reconocidos en Modrinth por su sha1: para editar como modpack uno importado o traído de otro launcher.
#[tauri::command(async)]
pub fn casa_mods_modrinth(id: String) -> Result<Value, String> {
    let juego = casas::juego_de(&id).ok_or("No encuentro la carpeta del mundo.")?;
    let mut jars: Vec<(String, String)> = vec![];
    for e in std::fs::read_dir(juego.join("mods")).into_iter().flatten().filter_map(Result::ok) {
        let n = e.file_name().to_string_lossy().to_string();
        if n.ends_with(".jar") {
            if let Some(h) = red::sha1_archivo(&e.path()) {
                jars.push((n, h));
            }
        }
    }
    let m = if jars.is_empty() { json!({}) } else {
        red::modrinth("/version_files", Some(&json!({ "hashes": jars.iter().map(|(_, h)| h).collect::<Vec<_>>(), "algorithm": "sha1" })))?
    };
    let mut enc = vec![];
    let mut sueltos = vec![];
    for (n, h) in jars {
        match m[&h]["project_id"].as_str() {
            Some(p) => enc.push(json!({ "archivo": n, "proyecto": p })),
            None => sueltos.push(json!(n)),
        }
    }
    Ok(json!({ "encontrados": enc, "sueltos": sueltos }))
}

/// Instala un modpack de Modrinth (por slug o id): baja el .mrpack de su última versión y lo arma como casa.
#[tauri::command(async)]
pub fn pack_modrinth(app: AppHandle, proyecto: String, version: Option<String>) -> Result<Casa, String> {
    let vs = red::modrinth(&format!("/project/{}/version", extra::urlencode(&proyecto)), None)?;
    let a = vs.as_array().filter(|a| !a.is_empty()).ok_or("Ese pack no tiene versiones en Modrinth.")?;
    // la elegida; si no, la última estable (release); si no hay estables, la última
    let v = match version.as_deref() {
        Some(id) => a.iter().find(|v| v["id"] == id).ok_or("Esa versión del pack ya no está en Modrinth.")?,
        None => a.iter().find(|v| v["version_type"] == "release").unwrap_or(&a[0]),
    };
    let fs = v["files"].as_array().ok_or("La versión del pack no trae archivos.")?;
    let f = fs.iter().find(|f| f["primary"] == true && f["filename"].as_str().is_some_and(|n| n.ends_with(".mrpack")))
        .or_else(|| fs.iter().find(|f| f["filename"].as_str().is_some_and(|n| n.ends_with(".mrpack"))))
        .ok_or("La versión del pack no trae un .mrpack.")?;
    let url = f["url"].as_str().filter(|u| u.starts_with("https://cdn.modrinth.com/")).ok_or("El pack no se baja de Modrinth.")?;
    let seguro: String = proyecto.chars().filter(|c| c.is_ascii_alphanumeric() || *c == '-').take(40).collect();
    let tmp = std::env::temp_dir().join(format!("tellurion-{seguro}.mrpack"));
    red::bajar(url, &tmp, f["hashes"]["sha1"].as_str()).map_err(|e| format!("No pude bajar el pack de Modrinth: {e}. Revisá la conexión y probá de nuevo."))?;
    let r = pack_importar(app, tmp.to_string_lossy().to_string());
    let _ = std::fs::remove_file(&tmp);
    r
}

// ---------- modpacks de CurseForge (.zip con manifest.json) ----------
// Sin clave de la API de CurseForge no se pueden bajar sus archivos: se leen los mods de modlist.html y se buscan
// con el mismo nombre (slug) en Modrinth. Los que no están se avisan por nombre; los overrides (configs) se copian tal cual.
fn leer_cf(ruta: &str) -> Result<(zip::ZipArchive<std::fs::File>, Value, String), String> {
    let mut z = zip::ZipArchive::new(std::fs::File::open(ruta).map_err(|e| e.to_string())?)
        .map_err(|_| "Ese .zip está roto: bajalo de nuevo desde CurseForge.".to_string())?;
    let mut t = String::new();
    z.by_name("manifest.json")
        .map_err(|_| "Ese .zip no es un modpack de CurseForge (no trae manifest.json).".to_string())?
        .read_to_string(&mut t)
        .map_err(|e| e.to_string())?;
    let m: Value = serde_json::from_str(t.trim_start_matches('\u{feff}')).map_err(|_| "El manifest.json del pack está roto.".to_string())?;
    if m["minecraft"]["version"].as_str().is_none() {
        return Err("El pack no dice de qué Minecraft es.".into());
    }
    let mut html = String::new();
    if let Ok(mut f) = z.by_name("modlist.html") {
        let _ = f.read_to_string(&mut html);
    }
    Ok((z, m, html))
}

/// (slug, nombre) de cada mod de modlist.html: links .../mc-mods/<slug> o .../projects/<slug>, sin repetir.
fn mods_de_lista(html: &str) -> Vec<(String, String)> {
    let mut v: Vec<(String, String)> = vec![];
    let mut resto = html;
    while let Some(i) = resto.find("href=\"") {
        resto = &resto[i + 6..];
        let fin = resto.find('"').unwrap_or(resto.len());
        let link = &resto[..fin];
        let slug = ["/mc-mods/", "/projects/"].iter().find_map(|k| link.find(k).map(|j| &link[j + k.len()..])).unwrap_or("");
        let slug: String = slug.chars().take_while(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_').collect::<String>().to_lowercase();
        let nombre = resto[fin..].find('>').map(|a| &resto[fin + a + 1..]).and_then(|r| r.find("</a>").map(|b| r[..b].trim().to_string())).unwrap_or_default();
        if !slug.is_empty() && !v.iter().any(|(s, _)| *s == slug) {
            v.push((slug.clone(), if nombre.is_empty() { slug } else { nombre }));
        }
    }
    v
}

/// ¿Es el .zip de un modpack de CurseForge? (para no confundirlo con el .zip de un mundo)
#[tauri::command(async)]
pub fn zip_curseforge(ruta: String) -> bool {
    leer_cf(&ruta).is_ok()
}

/// Arma una casa con un modpack de CurseForge exportado (.zip). Avisa con "cf-faltan" los mods que no encontró en Modrinth.
#[tauri::command(async)]
pub fn pack_curseforge(app: AppHandle, ruta: String) -> Result<Casa, String> {
    let (mut z, man, html) = leer_cf(&ruta)?;
    let mc = man["minecraft"]["version"].as_str().unwrap_or("").to_string();
    let lds: Vec<&Value> = man["minecraft"]["modLoaders"].as_array().into_iter().flatten().collect();
    let ld = lds.iter().find(|l| l["primary"] == true).or(lds.first()).and_then(|l| l["id"].as_str()).unwrap_or("");
    let (cargador, version) = crate::importar::cargador_de(ld);
    let n_archivos = man["files"].as_array().map(|a| a.len()).unwrap_or(0);
    let lista = mods_de_lista(&html);
    if lista.is_empty() && n_archivos > 0 {
        return Err("Este pack de CurseForge no trae la lista de mods (modlist.html), así que no sé qué bajar. Abrilo una vez con la app de CurseForge y traelo desde Nuevo mundo → Traer de otro launcher.".into());
    }
    let nombre = man["name"].as_str().filter(|s| !s.trim().is_empty()).unwrap_or("Pack de CurseForge").to_string();
    let m = cargadores::manifiesto(&mc, &cargador, &version, if n_archivos > 120 { 8 } else { 6 })?;
    let c = crear_local(&nombre, "pack", m.clone(), &ruta)?;
    let juego = PathBuf::from(&c.carpeta_juego);
    cargadores::preparar_carpeta(&m, &juego)?;
    // NeoForge de 1.20.1 todavía usa mods de Forge
    let mut loaders = vec![cargador.clone()];
    if cargador == "neoforge" && mc == "1.20.1" {
        loaders.push("forge".into());
    }
    let q = |v: &Vec<String>| extra::urlencode(&serde_json::to_string(v).unwrap_or_default());
    let filtro = format!("loaders={}&game_versions={}", q(&loaders), q(&vec![mc.clone()]));
    let mut faltan: Vec<String> = vec![];
    let total = lista.len();
    for (k, (slug, nom)) in lista.iter().enumerate() {
        let _ = app.emit("bajando", json!({ "id": c.id, "n": k + 1, "total": total, "archivo": nom }));
        let vs = red::modrinth(&format!("/project/{}/version?{filtro}", extra::urlencode(slug)), None).unwrap_or(Value::Null);
        let f = vs.as_array().and_then(|a| a.first()).and_then(|v| {
            let fs = v["files"].as_array()?;
            fs.iter().find(|f| f["primary"] == true).or(fs.first()).cloned()
        });
        let ok = f.and_then(|f| {
            let url = f["url"].as_str().filter(|u| u.starts_with("https://cdn.modrinth.com/"))?.to_string();
            let archivo = f["filename"].as_str().filter(|n| n.ends_with(".jar") && !n.contains(['/', '\\', ':']))?.to_string();
            red::bajar(&url, &juego.join("mods").join(&archivo), f["hashes"]["sha1"].as_str()).ok()
        });
        if ok.is_none() {
            faltan.push(nom.clone());
        }
    }
    let ov = man["overrides"].as_str().unwrap_or("overrides").to_string();
    for i in 0..z.len() {
        let mut e = z.by_index(i).map_err(|e| e.to_string())?;
        let Some(n) = e.enclosed_name() else { continue };
        let Some(rel) = n.strip_prefix(&ov).ok().map(Path::to_path_buf).filter(|r| !r.as_os_str().is_empty()) else { continue };
        let destino = juego.join(rel);
        if e.is_dir() {
            let _ = std::fs::create_dir_all(&destino);
            continue;
        }
        let mut datos = vec![];
        e.read_to_end(&mut datos).map_err(|e| e.to_string())?;
        extra::escribir_archivo(&destino, &datos)?;
    }
    let n = std::fs::read_dir(juego.join("mods")).map(|it| it.filter_map(Result::ok).filter(|e| e.file_name().to_string_lossy().ends_with(".jar")).count()).unwrap_or(0) as u32;
    casas::tocar_casa(&c.id, |x| x.mods = n);
    let _ = extra::foto_mods(&c.id, "Como vino del pack de CurseForge", true);
    extra::casa_anotar(c.id.clone(), format!("La traje de un pack de CurseForge ({n} mods{})", if faltan.is_empty() { String::new() } else { format!("; sin {} que no están en Modrinth: {}", faltan.len(), faltan.join(", ")) }));
    if !faltan.is_empty() {
        let _ = app.emit("cf-faltan", json!({ "id": c.id, "nombre": nombre, "faltan": faltan }));
    }
    Ok(casas::casa(&c.id).unwrap_or(c))
}

/// Datos de un mod para la pared o la mesa (por slug, id o link de Modrinth).
#[tauri::command(async)]
pub fn mod_ficha(cual: String) -> Result<Value, String> {
    let slug = slug_de(&cual).ok_or("Eso no parece un mod de Modrinth.")?;
    let p = red::modrinth(&format!("/project/{}", extra::urlencode(&slug)), None)?;
    if p.is_null() {
        return Err("Modrinth no tiene ese mod.".into());
    }
    Ok(p)
}

/// "https://modrinth.com/mod/create/versions" → "create"; un slug suelto queda igual.
pub fn slug_de(t: &str) -> Option<String> {
    let t = t.trim();
    let re = regex::Regex::new(r"(?i)modrinth\.com/(?:mod|plugin|datapack|shader|resourcepack|modpack|project)/([A-Za-z0-9_\-.]+)").unwrap();
    if let Some(c) = re.captures(t) {
        return Some(c[1].to_string());
    }
    if !t.is_empty() && t.len() <= 64 && t.chars().all(|c| c.is_ascii_alphanumeric() || "-_.".contains(c)) {
        return Some(t.to_string());
    }
    None
}
