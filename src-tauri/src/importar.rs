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
