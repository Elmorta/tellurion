// El ojo del loro: saca los mods de un video (o de cualquier link) leyendo lo que trae escrito:
// título, descripción con sus capítulos y links, y hashtags. Sin IA: solo texto y Modrinth.
// No baja el video ni el audio. A Modrinth le pide poco: una búsqueda por nombre dudoso
// (como mucho MAX_BUSQUEDAS) y una sola consulta para todos los mods que cuelga.
use crate::{extra, red};
use regex::Regex;
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};

const MAX_BUSQUEDAS: usize = 15;

pub struct Hallado {
    /// minuto del video (si lo sabe por un capítulo)
    pub t: Option<String>,
    /// 3 seguro · 2 parece · 1 no sé
    pub nivel: u8,
    pub como: String,
    pub slug: Option<String>,
    /// el proyecto entero de Modrinth, para colgarlo (solo nivel 3)
    pub p: Option<Value>,
    /// si no está seguro: (slug, nombre) de los que pueden ser
    pub cands: Vec<(String, String)>,
    /// lo que decía el video
    pub dicho: String,
}

pub struct Visto {
    pub titulo: String,
    pub sitio: String,
    pub dur: String,
    pub hallados: Vec<Hallado>,
}

fn norm(s: &str) -> String {
    s.to_lowercase().chars().filter(|c| c.is_alphanumeric()).collect()
}

fn hora(seg: u64) -> String {
    if seg >= 3600 {
        format!("{}:{:02}:{:02}", seg / 3600, seg / 60 % 60, seg % 60)
    } else {
        format!("{}:{:02}", seg / 60, seg % 60)
    }
}

fn sin_entidades(s: &str) -> String {
    s.replace("&quot;", "\"").replace("&#39;", "'").replace("&#x27;", "'").replace("&lt;", "<").replace("&gt;", ">").replace("&nbsp;", " ").replace("&amp;", "&")
}

fn meta(html: &str, prop: &str) -> Option<String> {
    let p = regex::escape(prop);
    for re in [
        format!(r#"(?is)<meta[^>]+(?:property|name)=["']{p}["'][^>]*content="([^"]*)""#),
        format!(r#"(?is)<meta[^>]+content="([^"]*)"[^>]*(?:property|name)=["']{p}["']"#),
    ] {
        if let Some(c) = Regex::new(&re).unwrap().captures(html) {
            return Some(sin_entidades(&c[1]));
        }
    }
    None
}

fn sitio_de(url: &str) -> String {
    let u = url.to_lowercase();
    for (k, n) in [("youtu", "YouTube"), ("tiktok", "TikTok"), ("instagram", "Instagram"), ("curseforge", "CurseForge"), ("reddit", "Reddit")] {
        if u.contains(k) {
            return n.into();
        }
    }
    Regex::new(r"(?i)^https?://(?:www\.|m\.)?([^/:?#]+)").unwrap().captures(url).map(|c| c[1].to_string()).unwrap_or_else(|| "Link".into())
}

/// (título, texto, sitio, duración)
fn leer(url: &str) -> Result<(String, String, String, String), String> {
    let html = red::pagina(url)?;
    if let Some(c) = Regex::new(r"(?s)ytInitialPlayerResponse\s*=\s*(\{.+?\});\s*(?:var |</script>)").unwrap().captures(&html) {
        if let Ok(j) = serde_json::from_str::<Value>(&c[1]) {
            let d = &j["videoDetails"];
            if d["title"].is_string() {
                let seg = d["lengthSeconds"].as_str().and_then(|s| s.parse::<u64>().ok()).unwrap_or(0);
                let dur = if seg > 0 { hora(seg) } else { String::new() };
                return Ok((d["title"].as_str().unwrap_or("").into(), d["shortDescription"].as_str().unwrap_or("").into(), "YouTube".into(), dur));
            }
        }
    }
    if let Some(c) = Regex::new(r#"(?s)<script[^>]+id="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>(.*?)</script>"#).unwrap().captures(&html) {
        if let Ok(j) = serde_json::from_str::<Value>(&c[1]) {
            let it = &j["__DEFAULT_SCOPE__"]["webapp.video-detail"]["itemInfo"]["itemStruct"];
            if let Some(desc) = it["desc"].as_str() {
                let seg = it["video"]["duration"].as_u64().unwrap_or(0);
                let dur = if seg > 0 { hora(seg) } else { String::new() };
                return Ok((desc.chars().take(80).collect(), desc.into(), "TikTok".into(), dur));
            }
        }
    }
    let titulo = meta(&html, "og:title")
        .or_else(|| Regex::new(r"(?is)<title[^>]*>(.*?)</title>").unwrap().captures(&html).map(|c| sin_entidades(c[1].trim())))
        .unwrap_or_default();
    let desc = meta(&html, "og:description").or_else(|| meta(&html, "description")).unwrap_or_default();
    Ok((titulo, desc, sitio_de(url), String::new()))
}

/// El nombre de un capítulo, limpio; None si es "Intro", "Outro", etc.
fn nombre_limpio(n: &str) -> Option<String> {
    let s = Regex::new(r"https?://\S+").unwrap().replace_all(n, "");
    let s = Regex::new(r"\([^)]*\)|\[[^\]]*\]").unwrap().replace_all(&s, "");
    let s = Regex::new(r"(?i)^\s*(?:#?\d{1,2}\s*[.)\-:º°]\s*|top\s*\d+\s*[-:]?\s*|n[º°]\s*\d+\s*[-:]?\s*)").unwrap().replace(&s, "");
    let s = s.trim_matches(|c: char| c.is_whitespace() || "-–—:|•#.*,;!".contains(c)).to_string();
    let k = norm(&s);
    if k.chars().count() < 3 || s.chars().count() > 50 {
        return None;
    }
    let nada = ["intro", "outro", "introduccion", "introducción", "final", "finale", "conclusion", "conclusión", "ending", "end", "bonus", "sponsor", "patrocinador", "despedida", "credits", "creditos", "créditos", "inicio", "comienzo", "start", "resumen", "summary"];
    if nada.iter().any(|w| k == norm(w)) || ["honorable", "mencion", "mención", "intro", "outro", "suscri", "subscri", "sponsor", "patreon", "discord", "seeyou", "nosvemos", "gracias", "thanks", "thankyou", "nextweek", "nextvideo", "proximovideo", "próximovideo", "bye", "chau"].iter().any(|w| k.contains(&norm(w))) {
        return None;
    }
    Some(s)
}

const GENERICOS: &[&str] = &[
    "minecraft", "mods", "mod", "minecraftmods", "minecraftmod", "modsminecraft", "modsdeminecraft", "fyp", "foryou", "foryoupage", "fy", "parati", "paratii", "viral", "gaming", "gamer", "game",
    "minecraftbuilding", "minecraftmemes", "minecraftpe", "mcpe", "bedrock", "java", "minecraftjava", "shorts", "short", "trending", "tiktok", "xyzbca", "juegos", "videojuegos", "building", "build",
    "survival", "hardcore", "minecrafttutorial", "tutorial", "funny", "meme", "memes", "neoforge", "forge", "fabric", "modpack", "modpacks", "minecraftshorts", "minecraftmodpack",
];

fn variantes(s: &str) -> Vec<String> {
    let k = norm(s);
    let mut v = vec![k.clone()];
    let sin = k.trim_start_matches("minecraft").trim_end_matches("mods").trim_end_matches("mod").to_string();
    if sin.len() >= 3 && sin != k {
        v.push(sin);
    }
    v
}

/// "waystones-fabric" → "waystones": CurseForge suele separar por cargador.
fn sin_cargador(s: &str) -> String {
    let mut s = s.to_lowercase();
    for p in ["official-", "the-official-"] {
        if let Some(x) = s.strip_prefix(p) {
            s = x.to_string();
        }
    }
    loop {
        let antes = s.clone();
        for f in ["-fabricquilt", "-fabric-quilt", "-neoforge", "-forge", "-fabric", "-quilt", "-mod", "-mc"] {
            if let Some(x) = s.strip_suffix(f) {
                if x.len() >= 3 {
                    s = x.to_string();
                }
            }
        }
        if s == antes {
            return s;
        }
    }
}

fn buscar(q: &str) -> Vec<Value> {
    let q = extra::urlencode(&q.chars().take(80).collect::<String>());
    red::modrinth(&format!("/search?query={q}&limit=3&facets=%5B%5B%22project_type%3Amod%22%5D%5D"), None)
        .ok()
        .and_then(|v| v["hits"].as_array().cloned())
        .unwrap_or_default()
}

/// Qué tan seguro está de que `hit` es `dicho`: 3 igual, 2 parecido, 0 nada.
fn parecido(dicho: &str, hit: &Value) -> u8 {
    let t = norm(hit["title"].as_str().unwrap_or(""));
    let s = norm(hit["slug"].as_str().unwrap_or(""));
    let vs = variantes(dicho);
    if vs.iter().any(|k| *k == t || *k == s) {
        return 3;
    }
    let k = &vs[0];
    if k.chars().count() >= 4 && t.chars().count() >= 4 && (t.contains(k.as_str()) || k.contains(t.as_str())) {
        return 2;
    }
    0
}

enum Que {
    Mr(String),
    Cf(String),
    Nombre(String),
    Tag(String),
}

fn cerrar(cap: &mut Option<(String, String, bool)>, pedidos: &mut Vec<(Option<String>, Que)>) {
    if let Some((h, n, usado)) = cap.take() {
        if !usado {
            if let Some(n) = nombre_limpio(&n) {
                pedidos.push((Some(h), Que::Nombre(n)));
            }
        }
    }
}

fn en(t: &Option<String>) -> String {
    t.as_ref().map(|t| format!(" en el {t}")).unwrap_or_default()
}

pub fn mirar(url: &str) -> Result<Visto, String> {
    let (titulo, texto, sitio, dur) = match leer(url) {
        Ok(x) => x,
        // CurseForge no deja leer su página a los programas, pero el nombre del mod está en el link
        Err(_) if url.to_lowercase().contains("curseforge.com/minecraft/") => ("un link de CurseForge".into(), String::new(), "CurseForge".into(), String::new()),
        Err(e) => return Err(e),
    };
    let titulo = if titulo.trim().is_empty() { format!("un link de {sitio}") } else { titulo };
    let re_hora = Regex::new(r"^\s*(?:\d{1,2}[.)]\s*)?[\[(]?(\d{1,2}:\d{2}(?::\d{2})?)[\])]?\s*[-–—:|•]?\s*(.*)$").unwrap();
    let re_mr = Regex::new(r"(?i)modrinth\.com/(?:mod|plugin|datapack|shader|resourcepack|project)/([A-Za-z0-9_\-.]+)").unwrap();
    let re_cf = Regex::new(r"(?i)curseforge\.com/minecraft/(?:mc-mods|data-packs|texture-packs|shaders)/([A-Za-z0-9_\-]+)").unwrap();

    // 1) recorre el link y la descripción: capítulos, y los links que caen debajo de cada uno
    let mut pedidos: Vec<(Option<String>, Que)> = vec![];
    let mut parrafo: Vec<usize> = vec![];
    let mut par = 0usize;
    let mut cap: Option<(String, String, bool)> = None;
    let todo = format!("{url}\n{texto}");
    for linea in todo.lines() {
        parrafo.resize(pedidos.len(), par);
        if linea.trim().is_empty() {
            par += 1;
        }
        if let Some(c) = re_hora.captures(linea) {
            cerrar(&mut cap, &mut pedidos);
            cap = Some((c[1].to_string(), c[2].to_string(), false));
        }
        let h = cap.as_ref().map(|c| c.0.clone());
        let ya_tiene = cap.as_ref().is_some_and(|c| c.2);
        let mut uso = false;
        for c in re_mr.captures_iter(linea) {
            pedidos.push((h.clone(), Que::Mr(c[1].trim_end_matches('.').to_string())));
            uso = true;
        }
        if !uso && !ya_tiene {
            for c in re_cf.captures_iter(linea) {
                pedidos.push((h.clone(), Que::Cf(c[1].to_string())));
                uso = true;
            }
        }
        if uso {
            if let Some(c) = cap.as_mut() {
                c.2 = true;
            }
        }
    }
    cerrar(&mut cap, &mut pedidos);
    parrafo.resize(pedidos.len(), par);
    // 2) sin capítulos ni links: los hashtags (TikTok, Instagram)
    if pedidos.is_empty() {
        let mut vistos = HashSet::new();
        for c in Regex::new(r"#([\p{L}\p{N}_]{4,40})").unwrap().captures_iter(&format!("{titulo} {texto}")) {
            let k = norm(&c[1]);
            if GENERICOS.iter().any(|g| norm(g) == k) || !vistos.insert(k) {
                continue;
            }
            pedidos.push((None, Que::Tag(c[1].to_string())));
            if pedidos.len() >= 6 {
                break;
            }
        }
    }

    // 3) cada cosa contra Modrinth
    let mr: HashSet<String> = pedidos.iter().filter_map(|(_, q)| if let Que::Mr(s) = q { Some(norm(s)) } else { None }).collect();
    // un link de CurseForge al lado de uno de Modrinth (mismo párrafo o mismo capítulo) es el mismo mod
    let con_mr: Vec<(usize, Option<String>)> = pedidos.iter().zip(&parrafo).filter(|((_, q), _)| matches!(q, Que::Mr(_))).map(|((t, _), p)| (*p, t.clone())).collect();
    let pedidos: Vec<(Option<String>, Que)> = pedidos
        .into_iter()
        .zip(parrafo)
        .filter(|((t, q), p)| match q {
            Que::Cf(_) => !con_mr.iter().any(|(pp, tt)| if t.is_some() { tt == t } else { pp == p }),
            Que::Nombre(n) => !variantes(n).iter().any(|k| mr.contains(k)),
            _ => true,
        })
        .map(|(x, _)| x)
        .collect();
    let mut hallados = vec![];
    let mut busquedas = 0usize;
    for (t, q) in pedidos {
        match q {
            Que::Mr(s) => hallados.push(Hallado { como: format!("hay un link de Modrinth{}", en(&t)), t, nivel: 3, slug: Some(s.clone()), p: None, cands: vec![], dicho: s }),
            Que::Cf(s) => {
                let s = sin_cargador(&s);
                if mr.contains(&norm(&s)) || busquedas >= MAX_BUSQUEDAS {
                    continue;
                }
                busquedas += 1;
                let hits = buscar(&s.replace(['-', '_'], " "));
                if let Some(h) = hits.iter().find(|h| parecido(&s, h) == 3) {
                    hallados.push(Hallado { como: format!("hay un link de CurseForge{} y en Modrinth está con el mismo nombre", en(&t)), t, nivel: 3, slug: h["slug"].as_str().map(String::from), p: None, cands: vec![], dicho: s });
                } else {
                    hallados.push(Hallado { como: format!("hay un link de CurseForge ({s}){} y en Modrinth no está con ese nombre", en(&t)), t, nivel: 1, slug: None, p: None, cands: cands(&hits), dicho: s });
                }
            }
            Que::Nombre(n) => {
                if busquedas >= MAX_BUSQUEDAS {
                    continue;
                }
                busquedas += 1;
                let hits = buscar(&n);
                let mejor = hits.iter().map(|h| (parecido(&n, h), h)).max_by_key(|x| x.0);
                match mejor {
                    Some((3, h)) => hallados.push(Hallado { como: format!("el capítulo{} dice “{n}”", en(&t)), t, nivel: 3, slug: h["slug"].as_str().map(String::from), p: None, cands: vec![], dicho: n }),
                    Some((2, h)) => {
                        let otros = cands(&hits);
                        hallados.push(Hallado { como: format!("el capítulo{} dice “{n}”, que se parece a {}", en(&t), h["title"].as_str().unwrap_or("")), t, nivel: 2, slug: None, p: None, cands: otros, dicho: n })
                    }
                    _ if hits.is_empty() => {} // no era un mod (o Modrinth no lo tiene)
                    _ => hallados.push(Hallado { como: format!("el capítulo{} dice “{n}” y no encuentro uno con ese nombre", en(&t)), t, nivel: 1, slug: None, p: None, cands: cands(&hits), dicho: n }),
                }
            }
            Que::Tag(g) => {
                if busquedas >= MAX_BUSQUEDAS {
                    continue;
                }
                busquedas += 1;
                let hits = buscar(&variantes(&g).last().cloned().unwrap_or(g.clone()));
                if let Some(h) = hits.iter().find(|h| parecido(&g, h) == 3) {
                    hallados.push(Hallado { como: format!("por el hashtag #{g}"), t, nivel: 3, slug: h["slug"].as_str().map(String::from), p: None, cands: vec![], dicho: g });
                }
            }
        }
    }

    // 4) una sola consulta para traer enteros los seguros
    let slugs: Vec<String> = {
        let mut v: Vec<String> = hallados.iter().filter_map(|h| h.slug.clone()).collect();
        v.dedup();
        v.into_iter().take(100).collect()
    };
    let mut por: HashMap<String, Value> = HashMap::new();
    if !slugs.is_empty() {
        let ids = extra::urlencode(&json!(slugs).to_string());
        if let Ok(Value::Array(ps)) = red::modrinth(&format!("/projects?ids={ids}"), None) {
            for p in ps {
                for k in ["slug", "id"] {
                    if let Some(s) = p[k].as_str() {
                        por.insert(s.to_lowercase(), p.clone());
                    }
                }
            }
        }
    }
    let mut ya = HashSet::new();
    let resueltos: HashSet<String> = hallados.iter().filter_map(|h| h.slug.as_ref()).filter_map(|s| por.get(&s.to_lowercase())).filter_map(|p| p["slug"].as_str().map(String::from)).collect();
    let mut fin = vec![];
    for mut h in hallados {
        if let Some(s) = &h.slug {
            match por.get(&s.to_lowercase()) {
                Some(p) => {
                    let id = p["id"].as_str().unwrap_or("").to_string();
                    if !ya.insert(id) {
                        continue;
                    }
                    h.slug = p["slug"].as_str().map(String::from);
                    h.p = Some(p.clone());
                }
                None => continue, // el link apunta a algo que Modrinth no tiene
            }
        } else if h.cands.iter().any(|(s, _)| resueltos.contains(s)) {
            continue; // lo que dudaba ya lo encontró por un link
        }
        fin.push(h);
    }
    Ok(Visto { titulo, sitio, dur, hallados: fin })
}

fn cands(hits: &[Value]) -> Vec<(String, String)> {
    hits.iter().take(3).filter_map(|h| Some((h["slug"].as_str()?.to_string(), h["title"].as_str()?.to_string()))).collect()
}

#[cfg(test)]
mod pruebas {
    #[test]
    fn videos_de_verdad() {
        for u in std::env::var("TH_VIDEOS").unwrap_or_default().split_whitespace() {
            match super::mirar(u) {
                Ok(v) => {
                    println!("== {} [{}] {} · {} cosas", v.titulo, v.sitio, v.dur, v.hallados.len());
                    for h in &v.hallados {
                        println!("  {} n{} {:?} | {} | {:?}", h.t.clone().unwrap_or_default(), h.nivel, h.slug, h.como, h.cands);
                    }
                }
                Err(e) => println!("== {u}: error {e}"),
            }
        }
    }
}
