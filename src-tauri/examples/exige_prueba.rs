// cargo run --release --example exige_prueba -- <carpeta mods>: lo que los jars exigen y nadie da
#[path = "../src/exige.rs"]
mod exige;
fn main() {
    let dir = std::path::PathBuf::from(std::env::args().nth(1).expect("carpeta"));
    let mut hay = vec![];
    for e in std::fs::read_dir(&dir).unwrap().flatten() {
        let n = e.file_name().to_string_lossy().to_string();
        if n.ends_with(".jar") {
            hay.push((n, exige::de_jar(&e.path(), &std::env::args().nth(2).unwrap_or("forge".into()))));
        }
    }
    let da: std::collections::HashSet<&String> = hay.iter().flat_map(|(_, x)| x.da.iter()).collect();
    let sin = hay.iter().filter(|(_, x)| x.da.is_empty()).count();
    println!("{} jars, {} ids, {} sin datos", hay.len(), da.len(), sin);
    for (f, x) in &hay {
        for p in x.pide.iter().filter(|p| !da.contains(p) && !exige::de_base(p)) {
            println!("falta {p} <- {f}");
        }
    }
}
