fn main() {
    // Nombre visible de la app: "Tellurion" solo si se compila con TELLURION=1; si no, "Treehouse" como siempre.
    // Solo textos (carteles, accesos directos, título); las rutas de datos e instalación no dependen de esto.
    println!("cargo:rerun-if-env-changed=TELLURION");
    println!("cargo:rustc-check-cfg=cfg(tellurion)");
    let tel = std::env::var("TELLURION").map(|v| v == "1").unwrap_or(false);
    if tel { println!("cargo:rustc-cfg=tellurion"); }
    println!("cargo:rustc-env=NOMBRE_APP={}", if tel { "Tellurion" } else { "Treehouse" });
    tauri_build::build()
}
