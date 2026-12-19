//! El arreglador de los mundos propios (Tellurion 0.5.0): revisa la carpeta de mods sin abrir el juego y propone arreglos
//! explicados para novatos. Toma la idea del arreglador del server (motor/arreglar-modpack.ps1: identificar cada jar en
//! Modrinth por su sha1, sumar la dependencia que falta, cambiar de versión el que rompe), pero sin prender y apagar el
//! juego: todo sale de los metadatos de Modrinth (versiones, dependencias, incompatibilidades declaradas, client_side)
//! y del último crash-report o latest.log. Nunca borra un mod: los aparta a mods-desactivados, y antes de tocar nada
//! saca una foto de los mods (la misma del historial: "Volver acá").

use crate::{casas, chequeo, extra, red, so};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};

fn enc(v: &Value) -> String { extra::urlencode(&v.to_string()) }

fn loaders_ok(cargador: &str, mc: &str) -> Vec<&'static str> {
    match cargador.to_lowercase().as_str() {
        "fabric" => vec!["fabric"],
        "quilt" => vec!["quilt", "fabric"],
        "forge" => vec!["forge"],
        // en 1.20.1 NeoForge todavía carga mods de Forge
        "neoforge" if mc == "1.20.1" => vec!["neoforge", "forge"],
        "neoforge" => vec!["neoforge"],
        _ => vec![],
    }
}

/// El id que el jar dice de sí mismo (mods.toml / fabric.mod.json / quilt.mod.json).
fn modid(ruta: &Path) -> Option<String> { datos_mod(ruta, false) }
/// el nombre que el mod dice tener (para los que no están en Modrinth)
fn nombre_mod(ruta: &Path) -> Option<String> { datos_mod(ruta, true).filter(|n| !n.trim().is_empty()) }

fn datos_mod(ruta: &Path, nombre: bool) -> Option<String> {
    let mut z = std::fs::File::open(ruta).ok().and_then(|f| zip::ZipArchive::new(f).ok())?;
    for t in ["META-INF/neoforge.mods.toml", "META-INF/mods.toml"] {
        if let Some(x) = extra::leer_zip_txt(&mut z, t) { return extra::valor_toml(&x, if nombre { "displayName" } else { "modId" }) }
    }
    for j in ["fabric.mod.json", "quilt.mod.json"] {
        if let Some(x) = extra::leer_zip_txt(&mut z, j) {
            let v: Value = serde_json::from_str(x.trim_start_matches('\u{feff}')).unwrap_or(json!({}));
            if nombre { return v["name"].as_str().or(v["quilt_loader"]["metadata"]["name"].as_str()).map(String::from) }
            return v["id"].as_str().or(v["quilt_loader"]["id"].as_str()).map(String::from);
        }
    }
    None
}

fn sano(ruta: &Path) -> bool {
    let Ok(f) = std::fs::File::open(ruta) else { return false };
    let Ok(mut z) = zip::ZipArchive::new(f) else { return false };
    // leer de verdad unas entradas: un jar cortado abre el índice pero falla al descomprimir
    for i in 0..z.len().min(400) {
        let Ok(mut e) = z.by_index(i) else { return false };
        if std::io::copy(&mut e, &mut std::io::sink()).is_err() { return false }
    }
    true
}

fn java_mayor(exe: &str) -> Option<u32> {
    let bin = Path::new(exe).parent()?;
    let rel = std::fs::read_to_string(bin.parent()?.join("release")).ok()?;
    let v = rel.lines().find_map(|l| l.strip_prefix("JAVA_VERSION="))?.trim_matches('"').to_string();
    let p: Vec<&str> = v.split('.').collect();
    let m: u32 = p.first()?.parse().ok()?;
    if m == 1 { p.get(1)?.parse().ok() } else { Some(m) }
}

fn java_pedido(mc: &str) -> u32 {
    crate::cargadores::java_para(mc)
}

/// Memoria que conviene para tantos mods (igual que el estimado de la mesa: unos 100 mods andan con 5 o 6 GB, 300 con 8 a 10).
fn ram_para(n: usize) -> u32 { ((2.5 + n as f64 * 0.025).ceil() as u32).clamp(3, 12) }

fn problema(tipo: &str, estado: &str, titulo: String, detalle: String, arreglos: Vec<Value>) -> Value {
    json!({"tipo": tipo, "estado": estado, "titulo": titulo, "detalle": detalle, "arreglos": arreglos})
}
fn apartar(archivo: &str, texto: &str) -> Value { json!({"accion": "apartar", "archivo": archivo, "texto": texto}) }

/// La mejor versión de un proyecto para este cargador y esta versión de Minecraft (la primera release; si no hay, la primera).
fn mejor_version(pid: &str, lds: &[&str], mc: &str) -> Option<Value> {
    let r = red::modrinth(&format!("/project/{}/version?loaders={}&game_versions={}", pid, enc(&json!(lds)), enc(&json!([mc]))), None).ok()?;
    let l = r.as_array()?;
    l.iter().find(|v| v["version_type"] == "release").or(l.first()).cloned()
}
fn archivo_de(v: &Value) -> Option<Value> {
    let fs = v["files"].as_array()?;
    let f = fs.iter().find(|f| f["primary"] == true).or(fs.first())?;
    let url = f["url"].as_str()?;
    if !url.starts_with("https://cdn.modrinth.com/") { return None }
    Some(json!({"url": url, "archivo": f["filename"], "sha1": f["hashes"]["sha1"], "tam": f["size"]}))
}

/// Del crash-report o del latest.log: qué mod parece el culpable (ids de mod).
fn culpables_log(juego: &Path, desde: SystemTime) -> (Option<String>, Vec<String>, Option<SystemTime>) {
    // (si el log dice que faltan dependencias, el culpable no es el mod que las pide: lo marca el texto de "que")
    let mut que = None;
    let mut ids: Vec<String> = vec![];
    let mut cuando = None;
    if let Some((ruta, t)) = chequeo::mas_nuevo(&juego.join("crash-reports"), "txt") {
        if t >= desde { let (q, m) = chequeo::leer_crash(&ruta); que = Some(q); ids = m; cuando = Some(t) }
    }
    let log = juego.join("logs").join("latest.log");
    let t_log = std::fs::metadata(&log).and_then(|m| m.modified()).ok();
    if let Some(t) = t_log.filter(|t| *t >= desde) {
        let txt = String::from_utf8_lossy(&std::fs::read(&log).unwrap_or_default()).to_string();
        let mut poner = |m: &str| { let m = m.trim().trim_matches(['\'', '"', '(', ')', ',', '.']).to_string(); if m.len() > 1 && m.chars().all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-') && !["minecraft", "neoforge", "forge", "fabric", "fabricloader", "java", "mixin", "fml"].contains(&m.as_str()) && !ids.contains(&m) { ids.push(m) } };
        let mut hubo = false;
        for l in txt.lines() {
            // Mixin: "Mixin apply for mod sodium failed ..." / "... mixins.json:Foo from mod sodium ..."
            if let Some(i) = l.find("Mixin apply for mod ") { hubo = true; poner(l[i + 20..].split_whitespace().next().unwrap_or("")) }
            if l.contains("Mixin") && (l.contains("ERROR") || l.contains("FATAL") || l.contains("failed")) {
                if let Some(i) = l.find(" from mod ") { hubo = true; poner(l[i + 10..].split_whitespace().next().unwrap_or("")) }
            }
            // Fabric: "Incompatible mods found!" ... "- Mod 'Nombre' (modid) 1.0 ..."
            if l.contains("Incompatible mods found") || l.contains("Incompatible mod set") { hubo = true }
            // (también traducido: "¡El mod 'Zoomify' (zoomify) ... necesita ...")
            if hubo { if let Some(i) = l.find("' (") { if let Some(f) = l[i + 3..].find(')') { poner(&l[i + 3..i + 3 + f]) } } }
            // NeoForge: "Mod X failed to load correctly" / "Mod file ... failed"
            if let Some(i) = l.find("Failed to create mod instance. ModID: ") { hubo = true; poner(l[i + 38..].split([',', ' ']).next().unwrap_or("")) }
        }
        if hubo && que.is_none() { que = Some(if txt.contains("' (") && (txt.contains("requires") || txt.contains("necesita")) { "Se cayó al abrir: a un mod le falta otro mod, o pide otra versión.".into() } else { "Se cayó al abrir, cargando los mods.".into() }); cuando = Some(t) }
    }
    ids.truncate(4);
    (que, ids, cuando)
}

#[tauri::command(async)]
pub fn casa_diagnostico(id: String, desde: Option<f64>) -> Result<Value, String> {
    let c = casas::casa(&id).ok_or("No encuentro ese mundo.")?;
    if c.tipo.is_empty() { return Err("Los mods de un servidor los elige el dueño: este arreglador es para tus mundos.".into()) }
    let juego = extra::juego(&id)?;
    let mods = juego.join("mods");
    let mc = c.minecraft.clone();
    let lds = loaders_ok(&c.cargador, &mc);
    let nom_ld = match c.cargador.to_lowercase().as_str() { "neoforge" => "NeoForge", "fabric" => "Fabric", "quilt" => "Quilt", "forge" => "Forge", _ => "Minecraft sin mods" };
    let mut out: Vec<Value> = vec![];
    let jars: Vec<PathBuf> = extra::jars(&mods).into_iter().filter(|p| p.to_string_lossy().to_lowercase().ends_with(".jar")).collect();
    let nombre_de = |p: &Path| p.file_name().unwrap().to_string_lossy().to_string();

    // 1) jars rotos (bajados a medias o corruptos)
    let mut sanos = vec![];
    for p in &jars {
        if p.metadata().map(|m| m.len()).unwrap_or(0) == 0 || !sano(p) {
            let a = nombre_de(p);
            out.push(problema("corrupto", "mal", format!("{} está roto", extra::lindo(&extra::base_mod(&a))),
                "El archivo quedó bajado a medias o dañado: con eso el juego no abre. Lo aparto; si lo necesitás, agregalo de nuevo desde \"Mods de este mundo\".".into(),
                vec![apartar(&a, "Apartarlo")]));
        } else { sanos.push(p.clone()) }
    }

    // 2) cada jar en Modrinth por su sha1 (un solo pedido)
    let hashes: Vec<(PathBuf, String)> = sanos.iter().filter_map(|p| red::sha1_archivo(p).map(|h| (p.clone(), h))).collect();
    // sin Modrinth no se puede revisar versiones ni faltantes: se avisa en vez de decir que está todo bien
    let mut sin_modrinth = false;
    let vers = if hashes.is_empty() { json!({}) } else {
        red::modrinth("/version_files", Some(&json!({"hashes": hashes.iter().map(|x| &x.1).collect::<Vec<_>>(), "algorithm": "sha1"}))).unwrap_or_else(|_| { sin_modrinth = true; json!({}) })
    };
    let mut por_jar: Vec<(String, Value)> = vec![];   // (archivo, versión de Modrinth)
    for (p, h) in &hashes { if let Some(v) = vers.get(h) { por_jar.push((nombre_de(p), v.clone())) } }
    let pids: Vec<String> = por_jar.iter().filter_map(|(_, v)| v["project_id"].as_str().map(String::from)).collect::<HashSet<_>>().into_iter().collect();
    let mut proy: HashMap<String, Value> = HashMap::new();
    for trozo in pids.chunks(100) {
        if let Ok(Value::Array(l)) = red::modrinth(&format!("/projects?ids={}", enc(&json!(trozo))), None) {
            for p in l { if let Some(i) = p["id"].as_str() { proy.insert(i.to_string(), p.clone()); } }
        }
    }
    // mods que vienen adentro de otros (jar-in-jar: Distant Horizons trae Fabric API, por ejemplo)
    let mut adentro: HashSet<String> = HashSet::new();
    for p in &sanos {
        if let Some(z) = std::fs::File::open(p).ok().and_then(|f| zip::ZipArchive::new(f).ok()) {
            for n in z.file_names() { if (n.starts_with("META-INF/jars/") || n.starts_with("META-INF/jarjar/")) && n.ends_with(".jar") { adentro.insert(extra::base_mod(n.rsplit('/').next().unwrap_or(n))); } }
        }
    }
    let titulo = |pid: &str, arch: &str| proy.get(pid).and_then(|p| p["title"].as_str()).map(String::from).unwrap_or_else(|| extra::lindo(&extra::base_mod(arch)));
    let mut fuera: HashSet<String> = HashSet::new();   // archivos que ya se apartan (no cuentan para lo demás)

    // 3) duplicados: el mismo proyecto dos veces; queda el más nuevo
    let mut grupos: HashMap<String, Vec<(String, Value)>> = HashMap::new();
    for (a, v) in &por_jar { if let Some(p) = v["project_id"].as_str() { grupos.entry(p.to_string()).or_default().push((a.clone(), v.clone())) } }
    for (pid, mut g) in grupos.into_iter().filter(|(_, g)| g.len() > 1) {
        let original = |x: &(String, Value)| x.1["files"].as_array().map(|f| f.iter().any(|f| f["filename"].as_str() == Some(x.0.as_str()))).unwrap_or(false);
        g.sort_by(|a, b| b.1["date_published"].as_str().unwrap_or("").cmp(a.1["date_published"].as_str().unwrap_or("")).then(original(b).cmp(&original(a))));
        let (queda, sobran) = (g[0].0.clone(), &g[1..]);
        let t = titulo(&pid, &queda);
        for (a, _) in sobran { fuera.insert(a.clone()); }
        out.push(problema("duplicado", "mal", format!("{t} está {} veces", g.len()),
            format!("Hay dos copias del mismo mod y el juego no arranca así. Dejo la más nueva ({queda}) y aparto {}.", sobran.iter().map(|x| x.0.as_str()).collect::<Vec<_>>().join(", ")),
            sobran.iter().map(|(a, _)| apartar(a, "Apartar la vieja")).collect()));
    }

    // 4) de otro cargador o de otra versión de Minecraft; 5) solo de servidor
    if !lds.is_empty() {
        for (a, v) in &por_jar {
            if fuera.contains(a) { continue }
            let pid = v["project_id"].as_str().unwrap_or("");
            let t = titulo(pid, a);
            let vl: Vec<&str> = v["loaders"].as_array().map(|l| l.iter().filter_map(|x| x.as_str()).collect()).unwrap_or_default();
            let vg: Vec<&str> = v["game_versions"].as_array().map(|l| l.iter().filter_map(|x| x.as_str()).collect()).unwrap_or_default();
            let mal_ld = !vl.iter().any(|l| lds.contains(l)) && !vl.iter().any(|l| ["minecraft", "datapack"].contains(l));
            let mal_mc = !vg.contains(&mc.as_str());
            if mal_ld || mal_mc {
                fuera.insert(a.clone());
                let por = if mal_ld { format!("es para {}, y este mundo es {nom_ld}", vl.iter().map(|l| match *l { "neoforge" => "NeoForge".to_string(), "fabric" => "Fabric".into(), "forge" => "Forge".into(), "quilt" => "Quilt".into(), x => extra::lindo(x) }).collect::<Vec<_>>().join(" o ")) } else { format!("es para Minecraft {}, y este mundo es {mc}", vg.last().copied().unwrap_or("otra versión")) };
                let mut arr = vec![];
                if let Some(f) = mejor_version(pid, &lds, &mc).and_then(|nv| archivo_de(&nv)) {
                    arr.push(json!({"accion": "cambiar", "viejo": a, "url": f["url"], "archivo": f["archivo"], "sha1": f["sha1"], "texto": "Cambiarlo por la versión que anda"}));
                }
                arr.push(apartar(a, "Apartarlo"));
                let extra_txt = if arr.len() > 1 { "Hay una versión que sí anda: la cambio." } else { "No hay versión para este mundo: lo aparto." };
                out.push(problema("version", "mal", format!("{t} no es para este mundo"), format!("Este archivo {por}. {extra_txt}"), arr));
                continue;
            }
            if proy.get(pid).map(|p| p["client_side"] == "unsupported").unwrap_or(false) {
                fuera.insert(a.clone());
                out.push(problema("servidor", "aviso", format!("{t} es solo para servidores"),
                    "Este mod funciona del lado del servidor y en tu juego no hace nada (a veces lo hace caer). Lo aparto de este mundo.".into(), vec![apartar(a, "Apartarlo")]));
            }
        }
    }

    // 6) dependencias que faltan y 7) incompatibilidades declaradas en Modrinth
    let quedan: Vec<&(String, Value)> = por_jar.iter().filter(|(a, _)| !fuera.contains(a)).collect();
    let presentes: HashSet<String> = quedan.iter().filter_map(|(_, v)| v["project_id"].as_str().map(String::from)).collect();
    let mut faltan: HashMap<String, Vec<String>> = HashMap::new();
    let mut choques: HashSet<(String, String)> = HashSet::new();
    for (a, v) in &quedan {
        let pid = v["project_id"].as_str().unwrap_or("");
        for d in v["dependencies"].as_array().cloned().unwrap_or_default() {
            let Some(dp) = d["project_id"].as_str() else { continue };
            if dp == pid { continue }
            match d["dependency_type"].as_str() {
                Some("required") if !presentes.contains(dp) => faltan.entry(dp.to_string()).or_default().push(titulo(pid, a)),
                Some("incompatible") if presentes.contains(dp) => { let k = if pid < dp { (pid.to_string(), dp.to_string()) } else { (dp.to_string(), pid.to_string()) }; choques.insert(k); }
                _ => {}
            }
        }
    }
    if !faltan.is_empty() && !lds.is_empty() {
        let ids: Vec<&String> = faltan.keys().collect();
        let mut tit: HashMap<String, String> = HashMap::new();
        if let Ok(Value::Array(l)) = red::modrinth(&format!("/projects?ids={}", enc(&json!(ids))), None) {
            for p in l { if let (Some(i), Some(t)) = (p["id"].as_str(), p["title"].as_str()) { tit.insert(i.into(), t.into()); if p["slug"].as_str().map(|s| adentro.contains(s)).unwrap_or(false) { tit.insert(format!("{i}#adentro"), String::new()); } } }
        }
        for (dp, quienes) in &faltan {
            if tit.contains_key(&format!("{dp}#adentro")) { continue }
            let t = tit.get(dp).cloned().unwrap_or_else(|| dp.clone());
            let quien = quienes.iter().take(2).cloned().collect::<Vec<_>>().join(" y ");
            let necesita = if quienes.len() > 1 { "lo necesitan" } else { "lo necesita" };
            match mejor_version(dp, &lds, &mc).and_then(|nv| archivo_de(&nv)) {
                Some(f) => out.push(problema("dependencia", "mal", format!("Falta {t}"), format!("{quien} {necesita} para andar y no está. Lo bajo de Modrinth."),
                    vec![json!({"accion": "bajar", "url": f["url"], "archivo": f["archivo"], "sha1": f["sha1"], "texto": format!("Bajar {t}")})])),
                None => out.push(problema("dependencia", "mal", format!("Falta {t}"), format!("{quien} lo necesita, pero {t} no tiene versión para {nom_ld} {mc}. Conviene apartar {quien}."),
                    quedan.iter().filter(|(a, v)| quienes.contains(&titulo(v["project_id"].as_str().unwrap_or(""), a))).map(|(a, _)| apartar(a, "Apartar el que lo pide")).collect())),
            }
        }
    }
    for (x, y) in &choques {
        let ax = quedan.iter().find(|(_, v)| v["project_id"] == x.as_str()).map(|(a, _)| a.clone()).unwrap_or_default();
        let ay = quedan.iter().find(|(_, v)| v["project_id"] == y.as_str()).map(|(a, _)| a.clone()).unwrap_or_default();
        let (tx, ty) = (titulo(x, &ax), titulo(y, &ay));
        out.push(problema("conflicto", "mal", format!("{tx} y {ty} no andan juntos"), "Uno de los dos lo dice en Modrinth: juntos hacen caer el juego. Elegí cuál apartar.".into(),
            vec![json!({"accion": "apartar", "archivo": ax, "texto": format!("Apartar {tx}"), "elegir": true}), json!({"accion": "apartar", "archivo": ay, "texto": format!("Apartar {ty}"), "elegir": true})]));
    }

    // 8) el último crash o el latest.log: qué mod lo tiró
    let desde_t = SystemTime::UNIX_EPOCH + Duration::from_millis(desde.unwrap_or(0.0).max(0.0) as u64);
    let semana = SystemTime::now() - Duration::from_secs(7 * 86400);
    // lo de antes del último arreglo ya no cuenta
    let ult = extra::casa_historial(id.clone()).as_array().and_then(|l| l.iter().find(|f| f["texto"] == "Arreglado").and_then(|f| f["ts"].as_u64())).unwrap_or(0);
    let ult_t = SystemTime::UNIX_EPOCH + Duration::from_millis(ult);
    let (que, ids, cuando) = culpables_log(&juego, desde_t.max(semana).max(ult_t));
    let por_deps = que.as_deref().map(|q| q.contains("le falta otro mod")).unwrap_or(false) && out.iter().any(|p| p["tipo"] == "dependencia");
    if por_deps {
        out.push(problema("crash", "aviso", "La última vez no abrió".into(), format!("{} El registro del juego nombra a {}: con las dependencias de arriba se arregla.", que.clone().unwrap_or_default(), ids.join(", ")), vec![]));
    }
    if let Some(que) = que.filter(|_| !por_deps) {
        let mut arr = vec![];
        let mut nombres = vec![];
        for mid in &ids {
            let Some(p) = sanos.iter().find(|p| modid(p).as_deref() == Some(mid.as_str())) else { continue };
            let a = nombre_de(p);
            if fuera.contains(&a) { continue }
            let pv = por_jar.iter().find(|(x, _)| *x == a).map(|(_, v)| v.clone());
            let t = pv.as_ref().map(|v| titulo(v["project_id"].as_str().unwrap_or(""), &a)).unwrap_or_else(|| nombre_mod(p).unwrap_or_else(|| extra::lindo(&extra::base_mod(&a))));
            nombres.push(t.clone());
            if let Some(v) = &pv {
                if let Some(nv) = mejor_version(v["project_id"].as_str().unwrap_or(""), &lds, &mc) {
                    if nv["id"] != v["id"] { if let Some(f) = archivo_de(&nv) {
                        arr.push(json!({"accion": "cambiar", "viejo": a, "url": f["url"], "archivo": f["archivo"], "sha1": f["sha1"], "texto": format!("Actualizar {t}"), "elegir": true}));
                    } }
                }
            }
            arr.push(json!({"accion": "apartar", "archivo": a, "texto": format!("Desactivar {t}"), "elegir": true}));
        }
        let hace = cuando.and_then(|t| SystemTime::now().duration_since(t).ok()).map(|d| d.as_secs() / 60).unwrap_or(0);
        let cuando_txt = if hace < 60 { format!("hace {} min", hace.max(1)) } else if hace < 1440 { format!("hace {} h", hace / 60) } else { format!("hace {} días", hace / 1440) };
        let det = if nombres.is_empty() { format!("{que} ({cuando_txt}). El informe no nombra a ningún mod en particular: si se repite, revisá los avisos de arriba o volvé a como estaba antes.") }
            else { format!("{que} ({cuando_txt}). El informe señala a {}. {}", nombres.join(" y "), if arr.iter().any(|a| a["accion"] == "cambiar") { "Podés actualizarlo o desactivarlo." } else { "No hay una versión que lo arregle: desactivarlo lo saca del juego sin borrarlo." }) };
        out.push(problema("crash", if nombres.is_empty() { "aviso" } else { "mal" }, "La última vez se cayó".into(), det, arr));
    }
    if sin_modrinth {
        out.push(problema("red", "aviso", "No pude consultar Modrinth".into(), "Sin conexión con Modrinth no puedo revisar si cada mod es de la versión justa ni si le falta alguno. Revisá la conexión y volvé a revisar.".into(), vec![]));
    }

    // 9) Java elegido a mano que no sirve para esta versión
    let cfg = casas::casa_config(id.clone());
    if let Some(j) = cfg["javaExe"].as_str().filter(|j| !j.is_empty()) {
        let pide = java_pedido(&mc);
        match java_mayor(j) {
            Some(m) if m < pide || (pide <= 8 && m != 8) => out.push(problema("java", "mal", format!("El Java elegido es el {m}"), format!("Minecraft {mc} pide Java {pide}{}. Vuelvo al automático: Tellurion baja el que corresponde.", if pide <= 8 { " justo (con uno más nuevo no abre)" } else { " o más nuevo" }),
                vec![json!({"accion": "java", "texto": "Usar el Java automático"})])),
            None if !Path::new(j).exists() => out.push(problema("java", "mal", "El Java elegido ya no está".into(), "Ese java.exe se borró o se movió. Vuelvo al automático.".into(), vec![json!({"accion": "java", "texto": "Usar el Java automático"})])),
            _ => {}
        }
    }

    // 10) memoria para tantos mods
    let n = jars.len().saturating_sub(fuera.len());
    let total = so::ram_gb();
    let pide = ram_para(n);
    if let Some(r) = cfg["ramGB"].as_f64().filter(|r| *r > 0.0) {
        if (r as u32) < pide && n >= 20 {
            let nuevo = pide.min((total - 2.0).max(2.0) as u32);
            if nuevo as f64 > r {
                out.push(problema("ram", "aviso", format!("Poca memoria para {n} mods"), format!("Le diste {r} GB y con {n} mods conviene {pide}. Lo subo a {nuevo} GB (tu compu tiene {} GB).", (total * 10.0).round() / 10.0),
                    vec![json!({"accion": "ram", "gb": nuevo, "texto": format!("Subir a {nuevo} GB")})]));
            }
        }
    } else if total > 0.0 && (pide as f64) > total - 2.0 && n >= 20 {
        out.push(problema("ram", "aviso", format!("{n} mods es mucho para esta compu"), format!("Con {n} mods conviene darle {pide} GB y tu compu tiene {} GB en total. Si anda a tirones, sacá mods que no uses.", (total * 10.0).round() / 10.0), vec![]));
    }

    let conocidos = por_jar.len();
    Ok(json!({"problemas": out, "mods": jars.len(), "conocidos": conocidos, "cargador": nom_ld, "minecraft": mc}))
}

/// Aplica los arreglos elegidos. Antes saca una foto de los mods; devuelve su fecha para "Volver como estaba".
#[tauri::command(async)]
pub fn casa_reparar(id: String, arreglos: Vec<Value>) -> Result<Value, String> {
    let c = casas::casa(&id).ok_or("No encuentro ese mundo.")?;
    if c.tipo.is_empty() { return Err("Los mods de un servidor los elige el dueño.".into()) }
    let juego = extra::juego(&id)?;
    let mods = juego.join("mods");
    let aparte = juego.join("mods-desactivados");
    let suelto = |n: &str| -> Result<String, String> { if n.is_empty() || n.contains(['/', '\\']) || n.contains("..") { Err(format!("Nombre de archivo raro: {n}")) } else { Ok(n.to_string()) } };
    extra::foto_mods(&id, "Antes de arreglar el mundo", true)?;
    let ts = extra::casa_historial(id.clone()).as_array().and_then(|l| l.first().cloned()).and_then(|f| f["ts"].as_u64()).unwrap_or(0);
    let mut hechos: Vec<String> = vec![];
    let mut errores: Vec<String> = vec![];
    let mover = |a: &str| -> Result<(), String> {
        let a = suelto(a)?;
        let de = mods.join(&a);
        if !de.exists() { return Ok(()) }
        std::fs::create_dir_all(&aparte).map_err(|e| e.to_string())?;
        let mut dest = aparte.join(&a);
        if dest.exists() { dest = aparte.join(format!("{}-{a}", casas::ahora())) }
        std::fs::rename(&de, &dest).map_err(|e| format!("{a}: {e}. ¿Está el juego abierto?"))
    };
    for x in &arreglos {
        let texto = x["texto"].as_str().unwrap_or("").to_string();
        let r: Result<(), String> = match x["accion"].as_str().unwrap_or("") {
            "apartar" => mover(x["archivo"].as_str().unwrap_or("")),
            "bajar" | "cambiar" => (|| {
                let url = x["url"].as_str().unwrap_or("");
                if !url.starts_with("https://cdn.modrinth.com/") { return Err("Solo bajo de cdn.modrinth.com.".into()) }
                let a = suelto(x["archivo"].as_str().unwrap_or(""))?;
                red::bajar(url, &mods.join(&a), x["sha1"].as_str())?;
                if let Some(v) = x["viejo"].as_str() { if v != a { mover(v)? } }
                Ok(())
            })(),
            "java" => casas::casa_ajustes(id.clone(), json!({"javaExe": ""})),
            "ram" => casas::casa_ajustes(id.clone(), json!({"ramGB": x["gb"]})),
            otra => Err(format!("No sé hacer \"{otra}\".")),
        };
        match r { Ok(()) => hechos.push(texto), Err(e) => errores.push(format!("{texto}: {e}")) }
    }
    if !hechos.is_empty() { extra::casa_anotar(id.clone(), format!("Arreglador: {}", hechos.join("; "))); extra::foto_mods(&id, "Arreglado", false)?; }
    Ok(json!({"hechos": hechos, "errores": errores, "foto": ts, "apartados": aparte.to_string_lossy()}))
}
