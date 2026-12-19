// Traer instancias de otros launchers (CurseForge, Prism, MultiMC, Modrinth App, ATLauncher) como
// casas. Siempre copia: la instancia original queda como estaba. Mundos y opciones, si se pide.
use crate::casas::{self, crear_local};
use crate::{cargadores, extra, leer_json};
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use tauri::{AppHandle, Emitter};

fn env(k: &str) -> PathBuf {
    PathBuf::from(std::env::var(k).unwrap_or_default())
}

fn carpetas(dir: &Path) -> Vec<PathBuf> {
    std::fs::read_dir(dir).into_iter().flatten().filter_map(Result::ok).map(|e| e.path()).filter(|p| p.is_dir()).collect()
}

fn ini(t: &str, k: &str) -> String {
    t.lines().find_map(|l| l.strip_prefix(&format!("{k}="))).unwrap_or("").trim().to_string()
}

/// Lo que se adivina mirando los mods y el último log, cuando el launcher no lo dice en un archivo fácil.
fn adivinar(juego: &Path) -> (String, String, String) {
    let mut cargador = String::new();
    for p in std::fs::read_dir(juego.join("mods")).into_iter().flatten().filter_map(Result::ok).map(|e| e.path()).take(40) {
        if !p.to_string_lossy().ends_with(".jar") {
            continue;
        }
        if extra::leer_zip_texto(&p, "META-INF/neoforge.mods.toml").is_some() {
            cargador = "neoforge".into();
            break;
        }
        if extra::leer_zip_texto(&p, "fabric.mod.json").is_some() {
            cargador = "fabric".into();
        } else if cargador.is_empty() && extra::leer_zip_texto(&p, "META-INF/mods.toml").is_some() {
            cargador = "forge".into();
        }
    }
    let log = std::fs::read_to_string(juego.join("logs").join("latest.log")).unwrap_or_default();
    let mc = regex::Regex::new(r"(?:fml\.mcVersion,? |Loading Minecraft |Minecraft Version: |minecraft ?)(1\.\d+(?:\.\d+)?)")
        .unwrap()
        .captures(&log)
        .map(|c| c[1].to_string())
        .unwrap_or_default();
    let ver = regex::Regex::new(r"(?:fml\.neoForgeVersion,? |fml\.forgeVersion,? |Fabric Loader )(\d[\w.\-+]*)").unwrap().captures(&log).map(|c| c[1].to_string()).unwrap_or_default();
    (mc, if cargador.is_empty() { "vanilla".into() } else { cargador }, ver)
}

fn instancia(launcher: &str, nombre: String, juego: PathBuf, mc: String, cargador: String, version: String, icono: Option<PathBuf>) -> Value {
    let mods = std::fs::read_dir(juego.join("mods")).map(|it| it.filter_map(Result::ok).filter(|e| e.file_name().to_string_lossy().ends_with(".jar")).count()).unwrap_or(0);
    let mundos = std::fs::read_dir(juego.join("saves")).map(|it| it.filter_map(Result::ok).filter(|e| e.path().join("level.dat").exists()).count()).unwrap_or(0);
    let icono = icono.filter(|p| p.exists()).and_then(|p| std::fs::read(p).ok()).filter(|b| b.len() < 300_000).map(|b| {
        use base64::Engine;
        format!("data:image/png;base64,{}", base64::engine::general_purpose::STANDARD.encode(b))
    });
    json!({ "launcher": launcher, "nombre": nombre, "carpeta": juego, "minecraft": mc, "cargador": cargador, "version": version, "mods": mods, "mundos": mundos, "icono": icono })
}

pub(crate) fn cargador_de(texto: &str) -> (String, String) {
    let t = texto.to_lowercase();
    for c in ["neoforge", "forge", "fabric", "quilt"] {
        if let Some(r) = t.strip_prefix(&format!("{c}-")) {
            // CurseForge: "forge-47.2.0", "neoforge-21.1.77", "fabric-0.15.11-1.20.1"
            let v = if c == "fabric" || c == "quilt" { r.split('-').next().unwrap_or(r) } else { r };
            return (c.into(), v.into());
        }
    }
    ("vanilla".into(), String::new())
}

/// Busca instancias en los lugares de siempre de cada launcher.
#[tauri::command(async)]
pub fn importar_buscar() -> Value {
    let mut v = vec![];
    let (appdata, perfil) = (env("APPDATA"), env("USERPROFILE"));

    // CurseForge
    for base in [perfil.join("curseforge").join("minecraft").join("Instances"), PathBuf::from("C:\\curseforge\\minecraft\\Instances"), perfil.join("Documents").join("curseforge").join("minecraft").join("Instances")] {
        for d in carpetas(&base) {
            let Some(m) = leer_json(&d.join("minecraftinstance.json")) else { continue };
            let (c, ver) = cargador_de(m["baseModLoader"]["name"].as_str().unwrap_or(""));
            v.push(instancia("CurseForge", m["name"].as_str().unwrap_or("").into(), d.clone(), m["gameVersion"].as_str().unwrap_or("").into(), c, ver, None));
        }
    }

    // Prism y MultiMC (mismo formato)
    let mut mmc: Vec<(&str, PathBuf)> = vec![("Prism", appdata.join("PrismLauncher").join("instances"))];
    for p in [perfil.join("MultiMC"), PathBuf::from("C:\\MultiMC"), perfil.join("Desktop").join("MultiMC"), perfil.join("Downloads").join("MultiMC"), env("LOCALAPPDATA").join("Programs").join("MultiMC")] {
        mmc.push(("MultiMC", p.join("instances")));
    }
    // Linux: Prism por flatpak, y MultiMC en ~/.local/share
    mmc.push(("Prism", perfil.join(".var").join("app").join("org.prismlauncher.PrismLauncher").join("data").join("PrismLauncher").join("instances")));
    mmc.push(("MultiMC", appdata.join("multimc").join("instances")));
    for (quien, base) in mmc {
        for d in carpetas(&base) {
            let Ok(cfg) = std::fs::read_to_string(d.join("instance.cfg")) else { continue };
            let pack = leer_json(&d.join("mmc-pack.json")).unwrap_or(json!({}));
            let comp = |uid: &str| pack["components"].as_array().into_iter().flatten().find(|c| c["uid"] == uid).and_then(|c| c["version"].as_str().map(String::from));
            let mc = comp("net.minecraft").unwrap_or_default();
            let (c, ver) = if let Some(x) = comp("net.neoforged") {
                ("neoforge", x)
            } else if let Some(x) = comp("net.minecraftforge") {
                ("forge", x)
            } else if let Some(x) = comp("net.fabricmc.fabric-loader") {
                ("fabric", x)
            } else if let Some(x) = comp("org.quiltmc.quilt-loader") {
                ("quilt", x)
            } else {
                ("vanilla", String::new())
            };
            let juego = if d.join(".minecraft").exists() { d.join(".minecraft") } else { d.join("minecraft") };
            let icono = ini(&cfg, "iconKey");
            let icono = (!icono.is_empty()).then(|| base.parent().unwrap().join("icons").join(format!("{icono}.png")));
            v.push(instancia(quien, ini(&cfg, "name"), juego, mc, c.into(), ver, icono));
        }
    }

    // Modrinth App (la nueva guarda los datos en una base sqlite: se adivina por los mods y el log)
    for base in [appdata.join("ModrinthApp").join("profiles"), appdata.join("com.modrinth.theseus").join("profiles")] {
        for d in carpetas(&base) {
            let nombre = d.file_name().unwrap().to_string_lossy().to_string();
            if let Some(p) = leer_json(&d.join("profile.json")) {
                let m = &p["metadata"];
                v.push(instancia(
                    "Modrinth App",
                    m["name"].as_str().unwrap_or(&nombre).into(),
                    d.clone(),
                    m["game_version"].as_str().unwrap_or("").into(),
                    m["loader"].as_str().unwrap_or("vanilla").to_lowercase(),
                    m["loader_version"]["id"].as_str().unwrap_or("").into(),
                    d.join("icon.png").exists().then(|| d.join("icon.png")),
                ));
            } else {
                let (mc, c, ver) = adivinar(&d);
                v.push(instancia("Modrinth App", nombre, d.clone(), mc, c, ver, None));
            }
        }
    }

    // ATLauncher
    for base in [appdata.join("ATLauncher").join("instances"), perfil.join("ATLauncher").join("instances"), env("LOCALAPPDATA").join("Programs").join("ATLauncher").join("instances")] {
        for d in carpetas(&base) {
            let Some(m) = leer_json(&d.join("instance.json")) else { continue };
            let lv = &m["launcher"]["loaderVersion"];
            let c = lv["type"].as_str().unwrap_or("vanilla").to_lowercase();
            v.push(instancia(
                "ATLauncher",
                m["launcher"]["name"].as_str().unwrap_or("").into(),
                d.clone(),
                m["id"].as_str().unwrap_or("").into(),
                if c.is_empty() { "vanilla".into() } else { c },
                lv["version"].as_str().unwrap_or("").into(),
                None,
            ));
        }
    }

    otros_launchers(&mut v);

    // ya traídas: que no aparezcan otra vez como nuevas
    let ya: Vec<String> = casas::todas().into_iter().map(|c| c.importada.to_lowercase()).collect();
    for x in v.iter_mut() {
        let c = x["carpeta"].as_str().unwrap_or("").to_lowercase();
        x["yaEsta"] = json!(ya.contains(&c));
    }
    json!(v)
}

/// Qué se copia siempre. Mundos (saves) y options.txt solo si se pide.
const SIEMPRE: &[&str] = &["mods", "config", "defaultconfigs", "kubejs", "resourcepacks", "shaderpacks", "scripts", "global_packs", "datapacks", "patchouli_books", "schematics", "emotes", "CustomSkinLoader"];

/// Copia la instancia a una casa nueva. Avisa el avance con eventos "importando".
#[tauri::command(async)]
pub fn importar_traer(app: AppHandle, inst: Value, mundos: bool, opciones: bool) -> Result<casas::Casa, String> {
    let carpeta = PathBuf::from(inst["carpeta"].as_str().ok_or("¿Qué carpeta?")?);
    if !carpeta.exists() {
        return Err("Esa instancia ya no está.".into());
    }
    let mut mc = inst["minecraft"].as_str().unwrap_or("").to_string();
    let mut cargador = inst["cargador"].as_str().unwrap_or("vanilla").to_string();
    let mut version = inst["version"].as_str().unwrap_or("").to_string();
    if mc.is_empty() {
        let (a, b, c) = adivinar(&carpeta);
        mc = a;
        if cargador == "vanilla" {
            cargador = b;
        }
        if version.is_empty() {
            version = c;
        }
    }
    if mc.is_empty() {
        return Err("No sé de qué versión de Minecraft es: abrila una vez en su launcher y probá de nuevo.".into());
    }
    let ram = if inst["mods"].as_u64().unwrap_or(0) > 120 { 8 } else { 6 };
    let m = cargadores::manifiesto(&mc, &cargador, &version, if cargador == "vanilla" { 3 } else { ram })?;
    let nombre = inst["nombre"].as_str().filter(|n| !n.is_empty()).unwrap_or("Casa traída").to_string();
    let c = crear_local(&nombre, "pack", m.clone(), &carpeta.to_string_lossy())?;
    let destino = PathBuf::from(&c.carpeta_juego);
    let mut que: Vec<&str> = SIEMPRE.to_vec();
    if mundos {
        que.push("saves");
    }
    let total = que.len() + opciones as usize;
    for (k, q) in que.iter().enumerate() {
        let _ = app.emit("importando", json!({ "id": c.id, "paso": k + 1, "total": total, "que": q }));
        let o = carpeta.join(q);
        if o.is_dir() {
            extra::copiar_carpeta(&o, &destino.join(q))?;
        }
    }
    if opciones {
        for f in ["options.txt", "optionsof.txt", "optionsshaders.txt", "servers.dat"] {
            if carpeta.join(f).exists() {
                let _ = std::fs::copy(carpeta.join(f), destino.join(f));
            }
        }
    }
    cargadores::preparar_carpeta(&m, &destino)?;
    if mundos {
        crate::mundos::adoptar_mundo_nuevo(&c.id);
    }
    let n = std::fs::read_dir(destino.join("mods")).map(|it| it.filter_map(Result::ok).filter(|e| e.file_name().to_string_lossy().ends_with(".jar")).count()).unwrap_or(0) as u32;
    casas::tocar_casa(&c.id, |x| {
        x.mods = n;
        x.instalada = false;
    });
    extra::casa_anotar(c.id.clone(), format!("La traje de {} ({} mods)", inst["launcher"].as_str().unwrap_or("otro launcher"), n));
    let _ = extra::foto_mods(&c.id, "Como vino del otro launcher", true);
    Ok(casas::casa(&c.id).unwrap_or(c))
}

// ------------------------------------------------------------------------------ importar cualquier cosa (Tellurion)

/// GDLauncher (el viejo y el nuevo "Carbon") y el launcher oficial, además de los de arriba.
fn otros_launchers(v: &mut Vec<Value>) {
    let appdata = env("APPDATA");
    for d in carpetas(&appdata.join("gdlauncher_next").join("instances")) { if let Some(x) = de_carpeta(&d) { v.push(x) } }
    for d in carpetas(&appdata.join("gdlauncher_carbon").join("data").join("instances")) { if let Some(x) = de_carpeta(&d) { v.push(x) } }
    for x in oficial(&appdata.join(".minecraft")) { v.push(x) }
}

/// Las carpetas de juego de los perfiles del launcher oficial (una por carpeta: varios perfiles pueden compartirla).
fn oficial(mc: &Path) -> Vec<Value> {
    let Some(lp) = leer_json(&mc.join("launcher_profiles.json")) else { return vec![] };
    let mut out: Vec<Value> = vec![];
    let mut vistas: Vec<PathBuf> = vec![];
    for (_, p) in lp["profiles"].as_object().into_iter().flatten() {
        let dir = p["gameDir"].as_str().filter(|d| !d.is_empty()).map(PathBuf::from).unwrap_or_else(|| mc.to_path_buf());
        if vistas.contains(&dir) || !dir.is_dir() { continue }
        if !dir.join("mods").is_dir() && !dir.join("saves").is_dir() { continue }
        vistas.push(dir.clone());
        let id = p["lastVersionId"].as_str().unwrap_or("");
        let (mut mc_v, mut c, mut ver) = version_oficial(id);
        if mc_v.is_empty() { let (a, b, x) = adivinar(&dir); mc_v = a; if c == "vanilla" { c = b; ver = x; } }
        let nombre = p["name"].as_str().filter(|n| !n.is_empty()).unwrap_or(if dir == mc { "Launcher oficial" } else { "Perfil del launcher oficial" });
        out.push(instancia("Launcher oficial", nombre.into(), dir, mc_v, c, ver, None));
    }
    out
}

/// "fabric-loader-0.16.5-1.21.1", "quilt-loader-0.26-1.20.1", "1.20.1-forge-47.2.0", "neoforge-21.1.77", "1.21.1"
fn version_oficial(id: &str) -> (String, String, String) {
    let re_mc = regex::Regex::new(r"^\d+\.\d+(\.\d+)?$").unwrap();
    if let Some(r) = id.strip_prefix("fabric-loader-").or(id.strip_prefix("quilt-loader-")) {
        let c = if id.starts_with("fabric") { "fabric" } else { "quilt" };
        if let Some((l, m)) = r.rsplit_once('-') { return (m.into(), c.into(), l.into()) }
    }
    if let Some((m, f)) = id.split_once("-forge-") { return (m.into(), "forge".into(), f.into()) }
    if let Some(n) = id.strip_prefix("neoforge-") {
        let p: Vec<&str> = n.split('.').collect();
        let mc = if p.len() >= 2 { if p[1] == "0" { format!("1.{}", p[0]) } else { format!("1.{}.{}", p[0], p[1]) } } else { String::new() };
        return (mc, "neoforge".into(), n.into());
    }
    if re_mc.is_match(id) { return (id.into(), "vanilla".into(), String::new()) }
    (String::new(), "vanilla".into(), String::new())
}

/// Reconoce una carpeta de instancia de cualquier launcher conocido (o una .minecraft suelta).
fn de_carpeta(d: &Path) -> Option<Value> {
    if let Ok(cfg) = std::fs::read_to_string(d.join("instance.cfg")) {   // Prism / MultiMC
        let pack = leer_json(&d.join("mmc-pack.json")).unwrap_or(json!({}));
        let comp = |uid: &str| pack["components"].as_array().into_iter().flatten().find(|c| c["uid"] == uid).and_then(|c| c["version"].as_str().map(String::from));
        let (c, ver) = [("net.neoforged", "neoforge"), ("net.minecraftforge", "forge"), ("net.fabricmc.fabric-loader", "fabric"), ("org.quiltmc.quilt-loader", "quilt")]
            .iter().find_map(|(u, c)| comp(u).map(|v| (c.to_string(), v))).unwrap_or(("vanilla".into(), String::new()));
        let juego = if d.join(".minecraft").exists() { d.join(".minecraft") } else { d.join("minecraft") };
        let quien = if d.join("mmc-pack.json").exists() && cfg.contains("ManagedPack") || d.to_string_lossy().contains("Prism") { "Prism" } else { "MultiMC" };
        return Some(instancia(quien, ini(&cfg, "name"), juego, comp("net.minecraft").unwrap_or_default(), c, ver, None));
    }
    if let Some(m) = leer_json(&d.join("minecraftinstance.json")) {   // CurseForge
        let (c, ver) = cargador_de(m["baseModLoader"]["name"].as_str().unwrap_or(""));
        return Some(instancia("CurseForge", m["name"].as_str().unwrap_or("").into(), d.to_path_buf(), m["gameVersion"].as_str().unwrap_or("").into(), c, ver, None));
    }
    if let Some(p) = leer_json(&d.join("profile.json")) {   // Modrinth App (vieja)
        let m = &p["metadata"];
        return Some(instancia("Modrinth App", m["name"].as_str().unwrap_or("").into(), d.to_path_buf(), m["game_version"].as_str().unwrap_or("").into(),
            m["loader"].as_str().unwrap_or("vanilla").to_lowercase(), m["loader_version"]["id"].as_str().unwrap_or("").into(), None));
    }
    if let Some(m) = leer_json(&d.join("instance.json")) {
        if m["launcher"].is_object() {   // ATLauncher
            let lv = &m["launcher"]["loaderVersion"];
            let c = lv["type"].as_str().unwrap_or("vanilla").to_lowercase();
            return Some(instancia("ATLauncher", m["launcher"]["name"].as_str().unwrap_or("").into(), d.to_path_buf(), m["id"].as_str().unwrap_or("").into(),
                if c.is_empty() { "vanilla".into() } else { c }, lv["version"].as_str().unwrap_or("").into(), None));
        }
        // GDLauncher Carbon: el juego va en "instance"; la versión, en game_configuration
        let juego = if d.join("instance").is_dir() { d.join("instance") } else { d.to_path_buf() };
        let std_ = &m["game_configuration"]["version"]["Standard"];
        let mc = std_["release"].as_str().unwrap_or("").to_string();
        let ml = std_["modloaders"].as_array().and_then(|a| a.first()).cloned().unwrap_or(json!({}));
        let c = ml["type_"].as_str().unwrap_or("vanilla").to_lowercase();
        let (mc, c, ver) = if mc.is_empty() { adivinar(&juego) } else { (mc, c, ml["version"].as_str().unwrap_or("").to_string()) };
        return Some(instancia("GDLauncher", m["name"].as_str().map(String::from).unwrap_or_else(|| nombre_de(d)), juego, mc, c, ver, None));
    }
    if let Some(m) = leer_json(&d.join("config.json")).filter(|m| m["loader"].is_object()) {   // GDLauncher viejo
        let l = &m["loader"];
        return Some(instancia("GDLauncher", nombre_de(d), d.to_path_buf(), l["mcVersion"].as_str().unwrap_or("").into(),
            l["loaderType"].as_str().unwrap_or("vanilla").to_lowercase(), l["loaderVersion"].as_str().unwrap_or("").into(), None));
    }
    if d.join("launcher_profiles.json").exists() { return oficial(d).into_iter().next() }
    // una carpeta de juego cualquiera (.minecraft, o la de una instancia sin datos)
    if d.join("mods").is_dir() || (d.join("options.txt").is_file() && d.join("saves").is_dir()) {
        let (mc, c, ver) = adivinar(d);
        return Some(instancia("Carpeta de Minecraft", nombre_de(d), d.to_path_buf(), mc, c, ver, None));
    }
    None
}
fn nombre_de(d: &Path) -> String { d.file_name().map(|n| n.to_string_lossy().trim_start_matches('.').to_string()).unwrap_or_default() }

fn es_de_red(p: &str) -> bool { p.starts_with("\\\\") || p.starts_with("//") }

/// Qué es cada cosa que se soltó o se eligió. Lo de la propia PC se acepta; un .jar que no está en
/// Modrinth vuelve con modrinth = null (la app avisa).
#[tauri::command(async)]
pub fn importar_detectar(rutas: Vec<String>) -> Vec<Value> {
    let mut out: Vec<Value> = rutas.iter().map(|r| detectar(r)).collect();
    // los sueltos que están en Modrinth (un solo pedido)
    let hashes: Vec<(usize, String)> = out.iter().enumerate()
        .filter(|(_, x)| ["mod", "resourcepack", "shader", "datapack"].contains(&x["tipo"].as_str().unwrap_or("")) && !x["carpeta"].as_bool().unwrap_or(false))
        .filter_map(|(i, x)| crate::red::sha1_archivo(Path::new(x["ruta"].as_str().unwrap_or(""))).map(|h| (i, h))).collect();
    if !hashes.is_empty() {
        if let Ok(r) = crate::red::modrinth("/version_files", Some(&json!({"hashes": hashes.iter().map(|(_, h)| h).collect::<Vec<_>>(), "algorithm": "sha1"}))) {
            let ids: Vec<String> = hashes.iter().filter_map(|(_, h)| r[h]["project_id"].as_str().map(String::from)).collect();
            let ps = crate::red::modrinth(&format!("/projects?ids={}", extra::urlencode(&serde_json::to_string(&ids).unwrap_or_default())), None).unwrap_or(json!([]));
            for (i, h) in &hashes {
                let v = &r[h];
                if !v.is_object() { out[*i]["modrinth"] = Value::Null; continue }
                let p = ps.as_array().into_iter().flatten().find(|p| p["id"] == v["project_id"]).cloned().unwrap_or(json!({}));
                out[*i]["modrinth"] = json!({"proyecto": v["project_id"], "version": v["id"], "numero": v["version_number"], "titulo": p["title"], "slug": p["slug"], "icono": p["icon_url"], "tipo": p["project_type"]});
                if let Some(t) = p["title"].as_str() { out[*i]["nombre"] = json!(t) }
                // Modrinth sabe mejor si es un shader o un resource pack
                if out[*i]["tipo"] != "mod" { if let Some(pt) = p["project_type"].as_str().filter(|t| ["resourcepack", "shader", "datapack"].contains(t)) { out[*i]["tipo"] = json!(pt) } }
            }
        }
    }
    out
}

fn detectar(r: &str) -> Value {
    let p = PathBuf::from(r);
    let nombre = p.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
    let base = json!({"ruta": r, "archivo": nombre, "nombre": nombre});
    let con = |tipo: &str, extra: Value| { let mut b = base.clone(); b["tipo"] = json!(tipo); if let Some(o) = extra.as_object() { for (k, v) in o { b[k] = v.clone(); } } b };
    if es_de_red(r) { return con("no", json!({"motivo": "Está en una carpeta de red: copialo primero a esta compu."})) }
    if p.is_dir() {
        if p.join("level.dat").is_file() { return con("mundo", json!({"nombre": nombre})) }
        if let Some(i) = de_carpeta(&p) { return con("instancia", json!({"inst": i, "nombre": i["nombre"]})) }
        if p.join("shaders").is_dir() { return con("shader", json!({"carpeta": true})) }
        if p.join("pack.mcmeta").is_file() { return con(if p.join("data").is_dir() { "datapack" } else { "resourcepack" }, json!({"carpeta": true})) }
        return con("no", json!({"motivo": "No reconozco esta carpeta: no es un mundo, ni una instancia, ni un pack."}))
    }
    let ext = nombre.rsplit('.').next().unwrap_or("").to_lowercase();
    match ext.as_str() {
        "mrpack" => con("mrpack", json!({})),
        "png" => con("skin", json!({})),
        "txt" => con("lista", json!({"texto": std::fs::read_to_string(&p).unwrap_or_default().chars().take(60_000).collect::<String>()})),
        "jar" => {
            let (mut cargador, mut nom) = (String::new(), None);
            for (f, c) in [("META-INF/neoforge.mods.toml", "neoforge"), ("META-INF/mods.toml", "forge"), ("fabric.mod.json", "fabric"), ("quilt.mod.json", "quilt")] {
                if let Some(t) = extra::leer_zip_texto(&p, f) {
                    cargador = c.into();
                    nom = if f.ends_with(".json") { serde_json::from_str::<Value>(t.trim_start_matches('\u{feff}')).ok().and_then(|v| v["name"].as_str().or(v["quilt_loader"]["metadata"]["name"].as_str()).map(String::from)) } else { extra::valor_toml(&t, "displayName") };
                    break;
                }
            }
            if cargador.is_empty() && extra::leer_zip_texto(&p, "pack.mcmeta").is_some() { return con("datapack", json!({})) }
            con("mod", json!({"cargador": cargador, "nombre": nom.unwrap_or(nombre.clone())}))
        }
        "zip" => {
            let Ok(z) = std::fs::File::open(&p).map_err(|_| ()).and_then(|f| zip::ZipArchive::new(f).map_err(|_| ())) else { return con("no", json!({"motivo": "Ese .zip está roto."})) };
            let nombres: Vec<String> = z.file_names().take(20_000).map(String::from).collect();
            let hay = |f: &str| nombres.iter().any(|n| n == f);
            let raiz = |pre: &str| nombres.iter().any(|n| n.starts_with(pre));
            if hay("modrinth.index.json") { return con("mrpack", json!({})) }
            if hay("manifest.json") && extra::leer_zip_texto(&p, "manifest.json").is_some_and(|t| t.contains("\"minecraft\"") && t.contains("\"files\"")) { return con("curseforge", json!({})) }
            if hay("instance.cfg") || hay("mmc-pack.json") || nombres.iter().any(|n| n.ends_with("/instance.cfg") && n.matches('/').count() == 1) { return con("instancia-zip", json!({})) }
            if raiz("shaders/") { return con("shader", json!({})) }
            if hay("pack.mcmeta") { return con(if raiz("data/") { "datapack" } else { "resourcepack" }, json!({})) }
            if nombres.iter().any(|n| n == "level.dat" || (n.ends_with("/level.dat") && n.matches('/').count() <= 2)) { return con("mundo", json!({})) }
            con("no", json!({"motivo": "No reconozco este .zip: no es un modpack, ni un mundo, ni un pack de texturas, shaders o datos."}))
        }
        _ => con("no", json!({"motivo": "No sé qué hacer con este archivo."})),
    }
}

/// Copia un mod, resource pack, shader o datapack suelto a un mundo. Los datapacks van a un mundo
/// guardado (saves/<mundo>/datapacks). Si ya hay uno con ese nombre, no lo pisa: le suma un número.
#[tauri::command(async)]
pub fn importar_suelto(id: String, ruta: String, tipo: String, mundo: Option<String>) -> Result<String, String> {
    if es_de_red(&ruta) { return Err("Está en una carpeta de red: copialo primero a esta compu.".into()) }
    let origen = PathBuf::from(&ruta);
    let j = extra::juego(&id)?;
    let destino = match tipo.as_str() {
        "mod" => j.join("mods"),
        "resourcepack" => j.join("resourcepacks"),
        "shader" => j.join("shaderpacks"),
        "datapack" => {
            let m = mundo.filter(|m| !m.is_empty() && !m.contains(['/', '\\']) && m != "..").ok_or("¿En qué partida? Los datapacks van adentro de una partida guardada.")?;
            let s = j.join("saves").join(&m);
            if !s.join("level.dat").exists() { return Err("Esa partida ya no está.".into()) }
            s.join("datapacks")
        }
        _ => return Err("Eso no se copia así.".into()),
    };
    std::fs::create_dir_all(&destino).map_err(|e| e.to_string())?;
    let n = origen.file_name().map(|n| n.to_string_lossy().to_string()).ok_or("Sin nombre")?;
    let mut dest = destino.join(&n);
    // el mismo archivo ya está: no se duplica
    if dest.is_file() && origen.is_file() && crate::red::sha1_archivo(&dest).is_some() && crate::red::sha1_archivo(&dest) == crate::red::sha1_archivo(&origen) {
        return Err(format!("{n} ya estaba en ese mundo."));
    }
    let mut k = 2;
    while dest.exists() {
        let (a, b) = n.rsplit_once('.').map(|(a, b)| (a.to_string(), format!(".{b}"))).unwrap_or((n.clone(), String::new()));
        dest = destino.join(format!("{a} ({k}){b}"));
        k += 1;
    }
    if origen.is_dir() { extra::copiar_carpeta(&origen, &dest)?; } else { std::fs::copy(&origen, &dest).map_err(|e| e.to_string())?; }
    let final_ = dest.file_name().unwrap().to_string_lossy().to_string();
    extra::casa_anotar(id, format!("Importé {final_}"));
    Ok(final_)
}

/// Un link: de Modrinth o CurseForge dice qué proyecto es; un archivo directo (solo de los dominios que
/// permite la especificación .mrpack) se baja a una carpeta temporal y vuelve su ruta.
#[tauri::command(async)]
pub fn importar_link(url: String) -> Result<Value, String> {
    let u = url.trim();
    let re = regex::Regex::new(r"^https://([a-z0-9.-]+)(/[^\s?#]*)").unwrap();
    let c = re.captures(u).ok_or("Eso no parece un link (tiene que empezar con https://).")?;
    let (host, ruta) = (c[1].to_lowercase(), c[2].to_string());
    let partes: Vec<&str> = ruta.split('/').filter(|x| !x.is_empty()).collect();
    if host == "modrinth.com" || host == "www.modrinth.com" {
        let tipo = partes.first().copied().unwrap_or("");
        let slug = partes.get(1).copied().ok_or("Ese link de Modrinth no dice qué proyecto es.")?;
        let version = (partes.get(2) == Some(&"version")).then(|| partes.get(3).map(|v| v.to_string())).flatten();
        return Ok(json!({"tipo": "modrinth", "clase": tipo, "proyecto": slug, "version": version}));
    }
    if host.ends_with("curseforge.com") {
        let i = partes.iter().position(|p| *p == "minecraft").ok_or("Ese link de CurseForge no es de Minecraft.")?;
        let clase = partes.get(i + 1).copied().unwrap_or("");
        let slug = partes.get(i + 2).copied().ok_or("Ese link de CurseForge no dice qué proyecto es.")?;
        return Ok(json!({"tipo": "curseforge", "clase": clase, "slug": slug}));
    }
    if !crate::taller::DOMINIOS_MRPACK.contains(&host.as_str()) {
        return Err(format!("Por seguridad solo bajo archivos de {}. Si lo tenés en otro lado, bajalo vos y soltalo acá.", crate::taller::DOMINIOS_MRPACK.join(", ")));
    }
    let nombre = partes.last().map(|n| urldecode(n)).filter(|n| !n.is_empty()).ok_or("Ese link no termina en un archivo.")?;
    let ext = nombre.rsplit('.').next().unwrap_or("").to_lowercase();
    if !["jar", "zip", "mrpack"].contains(&ext.as_str()) { return Err("Ese link no es de un .jar, un .zip ni un .mrpack.".into()) }
    let limpio: String = nombre.chars().map(|ch| if ch.is_alphanumeric() || "._-+ ()".contains(ch) { ch } else { '_' }).collect();
    let dir = std::env::temp_dir().join(format!("tellurion-importar-{}", casas::ahora()));
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let dest = dir.join(limpio);
    crate::red::bajar(u, &dest, None)?;
    let sha1 = crate::red::sha1_archivo(&dest).unwrap_or_default();
    Ok(json!({"tipo": "archivo", "ruta": dest, "sha1": sha1}))
}

/// Un .zip de una instancia exportada (Prism, MultiMC): se descomprime en una carpeta temporal (sin
/// salirse de ella) y se reconoce como cualquier instancia.
#[tauri::command(async)]
pub fn importar_instancia_zip(ruta: String) -> Result<Value, String> {
    let mut z = zip::ZipArchive::new(std::fs::File::open(&ruta).map_err(|e| e.to_string())?).map_err(|_| "Ese .zip está roto.".to_string())?;
    let dir = std::env::temp_dir().join(format!("tellurion-instancia-{}", casas::ahora()));
    z.extract(&dir).map_err(|e| format!("No pude descomprimirlo: {e}"))?;   // extract usa enclosed_name: nada se sale de dir
    let d = if dir.join("instance.cfg").exists() { dir.clone() } else { carpetas(&dir).into_iter().find(|d| d.join("instance.cfg").exists()).ok_or("Adentro no hay una instancia.")? };
    de_carpeta(&d).ok_or_else(|| "Adentro no hay una instancia que reconozca.".into())
}

fn urldecode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        // se mira por bytes: cortar `s` en medio de una letra con acento (%aé) haría caer la app
        if b[i] == b'%' && i + 2 < b.len() {
            if let Some(x) = std::str::from_utf8(&b[i + 1..i + 3]).ok().and_then(|h| u8::from_str_radix(h, 16).ok()) { out.push(x); i += 3; continue }
        }
        out.push(b[i]); i += 1;
    }
    String::from_utf8_lossy(&out).to_string()
}

#[cfg(test)]
mod pruebas {
    #[test]
    fn urldecode_no_se_cae_con_acentos() {
        assert_eq!(super::urldecode("Mi%20Pack.zip"), "Mi Pack.zip");
        assert_eq!(super::urldecode("a%41"), "aA");
        assert_eq!(super::urldecode("%aé.jar"), "%aé.jar");
        assert_eq!(super::urldecode("fin%2"), "fin%2");
        assert_eq!(super::urldecode("%"), "%");
    }
}
