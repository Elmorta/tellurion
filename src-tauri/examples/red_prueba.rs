// Prueba fuera de Tauri: los mismos pedidos que hizo el resolver, uno atrás de otro.
// Con un segundo argumento "tokio" los corre adentro de una tarea del runtime de Tauri (como un comando async).
#[path = "../src/red.rs"]
#[allow(dead_code)]
mod red;
fn correr(lista: String) {
    for (i, u) in lista.lines().enumerate() {
        let t = std::time::Instant::now();
        let r = red::modrinth(u.trim(), None);
        println!("{} {}ms {}", i + 1, t.elapsed().as_millis(), match r { Ok(v) => format!("ok {}", v.to_string().len()), Err(e) => e });
    }
}
fn main() {
    let lista = std::fs::read_to_string(std::env::args().nth(1).unwrap()).unwrap();
    if std::env::args().nth(2).as_deref() == Some("tokio") {
        tauri::async_runtime::block_on(async move { tauri::async_runtime::spawn(async move { correr(lista) }).await.unwrap() });
    } else {
        correr(lista);
    }
}
