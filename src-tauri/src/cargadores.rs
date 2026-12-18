// El local.json de una casa sin FTP: qué Minecraft, qué cargador y de dónde sale su instalador.
// Mismo formato que el servidor.json que deja el dueño de un servidor, así el motor no distingue.
use crate::red;
use serde_json::{json, Value};
use std::path::Path;

pub fn java_para(mc: &str) -> u32 {
    let n: Vec<u32> = mc.split(['.', '-']).filter_map(|x| x.parse().ok()).collect();
    let (menor, parche) = (n.get(1).copied().unwrap_or(0), n.get(2).copied().unwrap_or(0));
    // numeración nueva (26.1, 26.4…) y snapshots "26w14a": piden Java 25
    if n.first().is_some_and(|&m| m >= 26) || mc.split('w').next().and_then(|a| a.parse::<u32>().ok()).is_some_and(|a| a >= 26) {
        return 25;
    }
    if menor > 20 || (menor == 20 && parche >= 5) {
        21
    } else if menor >= 18 {
        17
    } else if menor == 17 {
        16
    } else {
        8
    }
}

pub fn nombre_cargador(c: &str) -> &'static str {
    match c {
        "neoforge" => "NeoForge",
        "forge" => "Forge",
        "fabric" => "Fabric",
        "quilt" => "Quilt",
        _ => "Minecraft sin mods",
    }
}

/// Las versiones de Minecraft "de verdad" (sin snapshots), de la más nueva a la más vieja.
#[tauri::command(async)]
pub fn versiones_minecraft() -> Result<Vec<String>, String> {
    let v: Value = serde_json::from_str(&red::texto("https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")?).map_err(|e| e.to_string())?;
    Ok(v["versions"].as_array().into_iter().flatten().filter(|x| x["type"] == "release").filter_map(|x| x["id"].as_str().map(String::from)).collect())
}

/// Todas las versiones (snapshots y viejas incluidas) con su tipo, para el filtro del creador.
#[tauri::command(async)]
pub fn versiones_todas() -> Result<Value, String> {
    let v: Value = serde_json::from_str(&red::texto("https://piston-meta.mojang.com/mc/game/version_manifest_v2.json")?).map_err(|e| e.to_string())?;
    Ok(json!(v["versions"].as_array().into_iter().flatten().map(|x| json!({"id": x["id"], "tipo": x["type"]})).collect::<Vec<_>>()))
}

/// La versión del cargador que va con ese Minecraft (la última estable).
pub fn ultima_version(cargador: &str, mc: &str) -> Result<String, String> {
    match cargador {
        "neoforge" => {
            // 1.21.1 -> 21.1.x ; 1.21 -> 21.0.x ; 1.20.4 -> 20.4.x
            let p: Vec<&str> = mc.split('.').collect();
            let prefijo = format!("{}.{}.", p.get(1).unwrap_or(&"0"), p.get(2).unwrap_or(&"0"));
            let v: Value = serde_json::from_str(&red::texto("https://maven.neoforged.net/api/maven/versions/releases/net/neoforged/neoforge")?).map_err(|e| e.to_string())?;
            let todas: Vec<&str> = v["versions"].as_array().into_iter().flatten().filter_map(|x| x.as_str()).filter(|x| x.starts_with(&prefijo)).collect();
            todas
                .iter()
                .rev()
                .find(|x| !x.contains("beta") && !x.contains("alpha"))
                .or(todas.last())
                .map(|x| x.to_string())
                .ok_or_else(|| format!("NeoForge no tiene versión para Minecraft {mc}."))
        }
        "forge" => {
            let v: Value = serde_json::from_str(&red::texto("https://files.minecraftforge.net/net/minecraftforge/forge/promotions_slim.json")?).map_err(|e| e.to_string())?;
            v["promos"][format!("{mc}-recommended")]
                .as_str()
                .or(v["promos"][format!("{mc}-latest")].as_str())
                .map(String::from)
                .ok_or_else(|| format!("Forge no tiene versión para Minecraft {mc}."))
        }
        "fabric" | "quilt" => {
            let base = if cargador == "fabric" { "https://meta.fabricmc.net/v2" } else { "https://meta.quiltmc.org/v3" };
            let v: Value = serde_json::from_str(&red::texto(&format!("{base}/versions/loader/{mc}"))?).map_err(|e| e.to_string())?;
            let lista = v.as_array().cloned().unwrap_or_default();
            lista
                .iter()
                .find(|x| x["loader"]["stable"].as_bool() != Some(false) && !x["loader"]["version"].as_str().unwrap_or("").contains("beta"))
                .or(lista.first())
                .and_then(|x| x["loader"]["version"].as_str().map(String::from))
                .ok_or_else(|| format!("{} no tiene versión para Minecraft {mc}.", nombre_cargador(cargador)))
        }
        _ => Ok(mc.to_string()),
    }
}

/// Arma el manifiesto. `version` vacía = la última estable de ese cargador.
pub fn manifiesto(mc: &str, cargador: &str, version: &str, ram: u32) -> Result<Value, String> {
    let cargador = cargador.to_lowercase();
    let version = if cargador == "vanilla" || cargador.is_empty() || !version.is_empty() { version.to_string() } else { ultima_version(&cargador, mc)? };
    let mut m = json!({
        "nombre": "",
        "minecraft": mc,
        "cargador": if cargador.is_empty() { "vanilla" } else { cargador.as_str() },
        "cargadorNombre": nombre_cargador(&cargador),
        "version": if version.is_empty() { mc.to_string() } else { version.clone() },
        "java": java_para(mc),
        "ram": ram.max(2),
        "pirata": true,
        "direccion": "local",
    });
    let instalador = match cargador.as_str() {
        "neoforge" => {
            let url = format!("https://maven.neoforged.net/releases/net/neoforged/neoforge/{version}/neoforge-{version}-installer.jar");
            let sha = red::texto(&format!("{url}.sha1")).map(|s| s.trim().to_string()).unwrap_or_default();
            Some(json!({ "versionId": format!("neoforge-{version}"), "sha1": if sha.is_empty() { "-".into() } else { sha }, "url": url }))
        }
        "forge" => {
            let url = format!("https://maven.minecraftforge.net/net/minecraftforge/forge/{mc}-{version}/forge-{mc}-{version}-installer.jar");
            let sha = red::texto(&format!("{url}.sha1")).map(|s| s.trim().to_string()).unwrap_or_default();
            Some(json!({ "versionId": format!("{mc}-forge-{version}"), "sha1": if sha.is_empty() { "-".into() } else { sha }, "url": url }))
        }
        // Fabric y Quilt no tienen instalador que correr: el perfil se escribe directo (ver preparar_carpeta)
        "fabric" => Some(json!({ "versionId": format!("fabric-loader-{version}-{mc}"), "sha1": "-", "url": "-" })),
        "quilt" => Some(json!({ "versionId": format!("quilt-loader-{version}-{mc}"), "sha1": "-", "url": "-" })),
        _ => None,
    };
    if let Some(i) = instalador {
        m["instalador"] = i;
    }
    Ok(m)
}

/// Lo que el motor no sabe hacer solo: el perfil de Fabric/Quilt va directo a versions\.
pub fn preparar_carpeta(m: &Value, juego: &Path) -> Result<(), String> {
    let cargador = m["cargador"].as_str().unwrap_or("");
    if cargador != "fabric" && cargador != "quilt" {
        return Ok(());
    }
    let id = m["instalador"]["versionId"].as_str().unwrap_or("");
    let ruta = juego.join("versions").join(id).join(format!("{id}.json"));
    if ruta.exists() {
        return Ok(());
    }
    let (mc, v) = (m["minecraft"].as_str().unwrap_or(""), m["version"].as_str().unwrap_or(""));
    let url = if cargador == "fabric" {
        format!("https://meta.fabricmc.net/v2/versions/loader/{mc}/{v}/profile/json")
    } else {
        format!("https://meta.quiltmc.org/v3/versions/loader/{mc}/{v}/profile/json")
    };
    let t = red::texto(&url)?;
    let mut perfil: Value = serde_json::from_str(&t).map_err(|e| e.to_string())?;
    perfil["id"] = json!(id);
    std::fs::create_dir_all(ruta.parent().unwrap()).map_err(|e| e.to_string())?;
    std::fs::write(&ruta, serde_json::to_string_pretty(&perfil).unwrap()).map_err(|e| e.to_string())
}

/// Qué cargadores hay para esa versión de Minecraft (para elegir en la mesa o al crear un mundo).
#[tauri::command(async)]
pub fn cargadores_para(mc: String) -> Value {
    let mut v = vec![json!({ "id": "vanilla", "nombre": "Sin mods", "version": mc })];
    for c in ["neoforge", "fabric", "forge", "quilt"] {
        if let Ok(ver) = ultima_version(c, &mc) {
            v.push(json!({ "id": c, "nombre": nombre_cargador(c), "version": ver }));
        }
    }
    json!(v)
}
