// Lo que cambia entre Windows y Linux, junto en un solo lugar: PowerShell, abrir carpetas,
// carteles, elegir archivos, el portapapeles y el acceso directo del escritorio.
use std::path::PathBuf;
use std::process::Command;

/// En Linux no hay %APPDATA%: Treehouse y el motor usan ~/.local/share (o $XDG_DATA_HOME), y
/// %USERPROFILE% es la carpeta personal. Se llama antes que nada.
pub fn preparar_entorno() {
    #[cfg(not(windows))]
    {
        let casa = std::env::var("HOME").unwrap_or_else(|_| ".".into());
        let datos = std::env::var("XDG_DATA_HOME").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| format!("{casa}/.local/share"));
        let _ = std::fs::create_dir_all(&datos);
        for (k, v) in [("APPDATA", datos.clone()), ("LOCALAPPDATA", datos), ("USERPROFILE", casa)] {
            if std::env::var_os(k).is_none() {
                std::env::set_var(k, v);
            }
        }
        // con algunas placas (NVIDIA sobre todo) la ventana de WebKit queda en blanco sin esto
        if std::env::var_os("WEBKIT_DISABLE_DMABUF_RENDERER").is_none() {
            std::env::set_var("WEBKIT_DISABLE_DMABUF_RENDERER", "1");
        }
    }
}

/// Que el programa que se abre no muestre una ventana negra (solo hace falta en Windows).
pub fn sin_ventana(c: &mut Command) -> &mut Command {
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        c.creation_flags(0x0800_0000);
    }
    c
}

/// La carpeta donde está el programa (para buscar al lado el motor y el PowerShell).
pub fn al_lado() -> PathBuf {
    std::env::current_exe().ok().and_then(|e| e.parent().map(|p| p.to_path_buf())).unwrap_or_else(|| PathBuf::from("."))
}

/// Dónde puede estar lo que viene con Treehouse (motor, pwsh): al lado del programa o donde lo deja el paquete.
pub fn recursos() -> Vec<PathBuf> {
    let a = al_lado();
    #[allow(unused_mut)]
    let mut v = vec![a.clone()];
    #[cfg(not(windows))]
    {
        if let Some(p) = a.parent() {
            v.push(p.join("lib").join("Treehouse"));
            v.push(p.join("lib").join("treehouse"));
        }
        v.push(PathBuf::from("/usr/lib/Treehouse"));
        v.push(PathBuf::from("/usr/lib/treehouse"));
    }
    v
}

#[cfg(not(windows))]
fn pwsh() -> PathBuf {
    static P: std::sync::OnceLock<PathBuf> = std::sync::OnceLock::new();
    P.get_or_init(|| {
        if let Some(p) = std::env::var_os("TREEHOUSE_PWSH").map(PathBuf::from).filter(|p| p.exists()) {
            return p;
        }
        let mut c: Vec<PathBuf> = recursos().into_iter().map(|r| r.join("pwsh").join("pwsh")).collect();
        c.push(crate::carpeta_datos().join("pwsh").join("pwsh"));
        c.push(PathBuf::from("/opt/microsoft/powershell/7/pwsh"));
        c.push(PathBuf::from("/snap/bin/pwsh"));
        c.into_iter().find(|p| p.exists()).unwrap_or_else(|| PathBuf::from("pwsh"))
    })
    .clone()
}

/// PowerShell: el de Windows, o en Linux el pwsh que viene con Treehouse (o el que haya instalado).
pub fn ps() -> Command {
    #[cfg(windows)]
    {
        Command::new("powershell.exe")
    }
    #[cfg(not(windows))]
    {
        let mut c = Command::new(pwsh());
        c.env("POWERSHELL_TELEMETRY_OPTOUT", "1").env("POWERSHELL_UPDATECHECK", "Off").env("DOTNET_CLI_TELEMETRY_OPTOUT", "1");
        c
    }
}

/// Abre una carpeta, un archivo o una página con lo que el sistema use para eso.
pub fn abrir(que: &str) -> Result<(), String> {
    #[cfg(windows)]
    let r = Command::new("explorer.exe").arg(que).spawn();
    // la pantalla arma algunas rutas con la barra de Windows (carpeta + "logs" con barra invertida)
    #[cfg(not(windows))]
    let que = if que.contains("://") { que.to_string() } else { que.replace('\\', "/") };
    #[cfg(not(windows))]
    let r = Command::new("xdg-open").arg(que).stdin(std::process::Stdio::null()).stdout(std::process::Stdio::null()).stderr(std::process::Stdio::null()).spawn();
    r.map(|_| ()).map_err(|e| e.to_string())
}

#[cfg(windows)]
#[link(name = "user32")]
extern "system" {
    fn MessageBoxW(ventana: isize, texto: *const u16, titulo: *const u16, tipo: u32) -> i32;
}

/// Un cartel del sistema (no depende de la pantalla de Treehouse): true si toca "Sí".
pub fn cartel(texto: &str, pregunta: bool) -> bool {
    #[cfg(windows)]
    {
        let w = |s: &str| s.encode_utf16().chain(std::iter::once(0)).collect::<Vec<u16>>();
        // MB_YESNO|MB_ICONWARNING|MB_TOPMOST|MB_SETFOREGROUND, o MB_OK|MB_ICONERROR
        let tipo = if pregunta { 0x4 | 0x30 | 0x40000 | 0x10000 } else { 0x10 | 0x40000 | 0x10000 };
        unsafe { MessageBoxW(0, w(texto).as_ptr(), w(crate::NOMBRE_APP).as_ptr(), tipo) == 6 }
    }
    #[cfg(not(windows))]
    {
        eprintln!("{}: {texto}", crate::NOMBRE_APP);
        let z = Command::new("zenity").args([if pregunta { "--question" } else { "--error" }, format!("--title={}", crate::NOMBRE_APP).as_str(), "--width=420", "--text", texto]).status();
        match z {
            Ok(s) => s.success() && pregunta,
            Err(_) => {
                let k = Command::new("kdialog").args(["--title", crate::NOMBRE_APP, if pregunta { "--yesno" } else { "--error" }, texto]).status();
                k.map(|s| s.success() && pregunta).unwrap_or(false)
            }
        }
    }
}

/// La RAM de la compu en GB (el navegador no deja ver más de 8).
pub fn ram_gb() -> f64 {
    #[cfg(windows)]
    {
        #[repr(C)]
        struct EstadoMemoria {
            largo: u32,
            carga: u32,
            total: u64,
            libre: u64,
            resto: [u64; 5],
        }
        extern "system" {
            fn GlobalMemoryStatusEx(m: *mut EstadoMemoria) -> i32;
        }
        let mut m = EstadoMemoria { largo: std::mem::size_of::<EstadoMemoria>() as u32, carga: 0, total: 0, libre: 0, resto: [0; 5] };
        let ok = unsafe { GlobalMemoryStatusEx(&mut m) } != 0;
        if ok {
            (m.total as f64 / 1073741824.0).round()
        } else {
            8.0
        }
    }
    #[cfg(not(windows))]
    {
        let kb = std::fs::read_to_string("/proc/meminfo")
            .ok()
            .and_then(|t| t.lines().find(|l| l.starts_with("MemTotal:")).and_then(|l| l.split_whitespace().nth(1).and_then(|n| n.parse::<f64>().ok())));
        kb.map(|k| (k / 1048576.0).round().max(1.0)).unwrap_or(8.0)
    }
}

/// RAM libre ahora (GB, con un decimal).
pub fn ram_libre_gb() -> f64 {
    #[cfg(windows)]
    {
        #[repr(C)]
        struct EstadoMemoria { largo: u32, carga: u32, total: u64, libre: u64, resto: [u64; 5] }
        extern "system" { fn GlobalMemoryStatusEx(m: *mut EstadoMemoria) -> i32; }
        let mut m = EstadoMemoria { largo: std::mem::size_of::<EstadoMemoria>() as u32, carga: 0, total: 0, libre: 0, resto: [0; 5] };
        if unsafe { GlobalMemoryStatusEx(&mut m) } != 0 { (m.libre as f64 / 107374182.4).round() / 10.0 } else { 0.0 }
    }
    #[cfg(not(windows))]
    {
        let kb = std::fs::read_to_string("/proc/meminfo").ok()
            .and_then(|t| t.lines().find(|l| l.starts_with("MemAvailable:")).and_then(|l| l.split_whitespace().nth(1).and_then(|n| n.parse::<f64>().ok())));
        kb.map(|k| (k / 104857.6).round() / 10.0).unwrap_or(0.0)
    }
}

/// Espacio libre (GB, con un decimal) en el disco donde está esa carpeta. None si no se puede saber.
pub fn disco_libre_gb(ruta: &std::path::Path) -> Option<f64> {
    #[cfg(windows)]
    {
        use std::os::windows::ffi::OsStrExt;
        extern "system" { fn GetDiskFreeSpaceExW(dir: *const u16, libre: *mut u64, total: *mut u64, total_libre: *mut u64) -> i32; }
        let mut r = ruta.to_path_buf();
        while !r.exists() { if !r.pop() { return None } }
        let w: Vec<u16> = r.as_os_str().encode_wide().chain(std::iter::once(0)).collect();
        let (mut a, mut b, mut c) = (0u64, 0u64, 0u64);
        if unsafe { GetDiskFreeSpaceExW(w.as_ptr(), &mut a, &mut b, &mut c) } != 0 { Some((a as f64 / 107374182.4).round() / 10.0) } else { None }
    }
    #[cfg(not(windows))]
    {
        let mut r = ruta.to_path_buf();
        while !r.exists() { if !r.pop() { return None } }
        let o = Command::new("df").arg("-Pk").arg(&r).output().ok()?;
        let t = String::from_utf8_lossy(&o.stdout).to_string();
        let kb: f64 = t.lines().nth(1)?.split_whitespace().nth(3)?.parse().ok()?;
        Some((kb / 104857.6).round() / 10.0)
    }
}

/// El escritorio del usuario.
pub fn escritorio() -> PathBuf {
    #[cfg(windows)]
    {
        crate::extra::powershell("[Environment]::GetFolderPath('Desktop')").map(PathBuf::from).unwrap_or_else(|_| PathBuf::from(std::env::var("USERPROFILE").unwrap_or_default()).join("Desktop"))
    }
    #[cfg(not(windows))]
    {
        let casa = PathBuf::from(std::env::var("HOME").unwrap_or_default());
        let x = Command::new("xdg-user-dir").arg("DESKTOP").output().ok().map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string()).filter(|s| !s.is_empty()).map(PathBuf::from);
        // sin escritorio configurado, xdg-user-dir contesta la carpeta personal
        match x {
            Some(p) if p != casa && p.exists() => p,
            _ => ["Escritorio", "Desktop"].iter().map(|n| casa.join(n)).find(|p| p.exists()).unwrap_or(casa),
        }
    }
}

/// La ventanita del sistema para elegir un archivo o una carpeta. El filtro viene como en
/// Windows: "Imágenes|*.png;*.jpg|Todo|*.*".
#[cfg(not(windows))]
pub fn elegir(titulo: &str, filtro: Option<&str>, carpeta: bool) -> Option<String> {
    let limpio = |o: std::io::Result<std::process::Output>| o.ok().filter(|o| o.status.success()).map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string()).filter(|s| !s.is_empty());
    let partes: Vec<&str> = filtro.unwrap_or("").split('|').collect();
    let pares: Vec<(String, String)> = partes.chunks(2).filter(|c| c.len() == 2).map(|c| (c[0].to_string(), c[1].replace(';', " ").replace("*.*", "*"))).collect();
    let mut z = Command::new("zenity");
    z.arg("--file-selection").arg(format!("--title={titulo}"));
    if carpeta {
        z.arg("--directory");
    }
    for (n, p) in &pares {
        z.arg(format!("--file-filter={n} | {p}"));
    }
    match z.output() {
        Ok(o) => limpio(Ok(o)),
        Err(_) => {
            let mut k = Command::new("kdialog");
            k.args(["--title", titulo]);
            if carpeta {
                k.args(["--getexistingdirectory", "."]);
            } else {
                k.args(["--getopenfilename", ".", &pares.iter().map(|(_, p)| p.clone()).collect::<Vec<_>>().join(" ")]);
            }
            limpio(k.output())
        }
    }
}

/// Copia una imagen al portapapeles (xclip en X11, wl-copy en Wayland).
#[cfg(not(windows))]
pub fn copiar_imagen(ruta: &std::path::Path) -> Result<(), String> {
    use std::process::Stdio;
    let wayland = std::env::var_os("WAYLAND_DISPLAY").is_some();
    let wl = || {
        let f = std::fs::File::open(ruta).ok()?;
        Command::new("wl-copy").args(["--type", "image/png"]).stdin(Stdio::from(f)).status().ok().filter(|s| s.success())
    };
    let x = || Command::new("xclip").args(["-selection", "clipboard", "-t", "image/png", "-i"]).arg(ruta).stdout(Stdio::null()).stderr(Stdio::null()).status().ok().filter(|s| s.success());
    let ok = if wayland { wl().or_else(x) } else { x().or_else(wl) };
    ok.map(|_| ()).ok_or_else(|| "Para copiar fotos hace falta xclip (o wl-clipboard). Se instala con: sudo apt install xclip".to_string())
}

/// El acceso directo del escritorio en Linux: un .desktop que abre treehouse://jugar/<id>.
#[cfg(not(windows))]
pub fn acceso_directo(archivo: &str, nombre: &str, enlace: &str, icono: Option<&std::path::Path>) -> Result<String, String> {
    use std::os::unix::fs::PermissionsExt;
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let ruta = escritorio().join(format!("{archivo}.desktop"));
    let ico = icono.map(|p| p.to_string_lossy().to_string()).unwrap_or_else(|| "treehouse".into());
    let t = format!(
        "[Desktop Entry]\nType=Application\nName={nombre}\nComment=Entrar a {nombre} con {app}\nExec=\"{}\" {enlace}\nIcon={ico}\nTerminal=false\nCategories=Game;\n",
        exe.to_string_lossy(),
        app = crate::NOMBRE_APP
    );
    std::fs::write(&ruta, t).map_err(|e| e.to_string())?;
    let _ = std::fs::set_permissions(&ruta, std::fs::Permissions::from_mode(0o755));
    // GNOME no deja abrir un .desktop del escritorio hasta marcarlo como de confianza
    let _ = Command::new("gio").arg("set").arg(&ruta).args(["metadata::trusted", "true"]).status();
    Ok(ruta.to_string_lossy().to_string())
}

/// Los programas que más memoria ocupan ahora (nombre para personas, GB), sumando las ventanas de cada uno.
pub fn procesos_pesados() -> Vec<(String, f64)> {
    let mut pares: Vec<(String, f64)> = vec![];
    #[cfg(windows)]
    {
        let Ok(o) = sin_ventana(&mut Command::new("tasklist").args(["/fo", "csv", "/nh"])).output() else { return vec![] };
        for l in String::from_utf8_lossy(&o.stdout).lines() {
            let c: Vec<&str> = l.split("\",\"").map(|x| x.trim_matches('"')).collect();
            if c.len() < 5 { continue }
            let kb: String = c[4].chars().filter(|x| x.is_ascii_digit()).collect();
            if let Ok(k) = kb.parse::<f64>() { pares.push((c[0].to_string(), k / 1048576.0)) }
        }
    }
    #[cfg(not(windows))]
    {
        let Ok(o) = Command::new("ps").args(["-eo", "rss=,comm="]).output() else { return vec![] };
        for l in String::from_utf8_lossy(&o.stdout).lines() {
            let l = l.trim();
            let Some((k, n)) = l.split_once(char::is_whitespace) else { continue };
            if let Ok(k) = k.trim().parse::<f64>() { pares.push((n.trim().to_string(), k / 1048576.0)) }
        }
    }
    let mut grupos: Vec<(String, f64)> = vec![];
    for (exe, gb) in pares {
        let Some(n) = nombre_programa(&exe) else { continue };
        match grupos.iter_mut().find(|(x, _)| *x == n) { Some(g) => g.1 += gb, None => grupos.push((n, gb)) }
    }
    grupos.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal));
    grupos.into_iter().filter(|(_, g)| *g >= 0.3).take(5).map(|(n, g)| (n, (g * 10.0).round() / 10.0)).collect()
}

fn nombre_programa(exe: &str) -> Option<String> {
    let b = exe.to_lowercase();
    let b = b.trim_end_matches(".exe");
    const SISTEMA: [&str; 30] = ["system idle process", "system", "secure system", "registry", "memory compression", "svchost", "csrss", "smss", "wininit", "winlogon", "services", "lsass", "dwm", "fontdrvhost", "msmpeng", "nissrv", "searchindexer", "searchhost", "explorer", "sihost", "runtimebroker", "treehouse", "conhost", "ctfmon", "audiodg", "spoolsv", "wudfhost", "startmenuexperiencehost", "textinputhost", "shellexperiencehost"];
    if SISTEMA.contains(&b) || b.starts_with("kworker") || b == "xorg" || b == "systemd" || b == "gnome-shell" || b == "kwin_x11" || b == "kwin_wayland" { return None }
    const NOMBRES: [(&str, &str); 24] = [("chrome", "Chrome"), ("msedge", "Edge"), ("firefox", "Firefox"), ("opera", "Opera"), ("brave", "Brave"), ("discord", "Discord"), ("spotify", "Spotify"),
        ("steamwebhelper", "Steam"), ("steam", "Steam"), ("fortniteclient-win64-shipping", "Fortnite"), ("epicgameslauncher", "Epic Games"), ("epicwebhelper", "Epic Games"),
        ("claude", "Claude"), ("msedgewebview2", "Ventanas web (WebView2)"), ("code", "VS Code"), ("obs64", "OBS"), ("whatsapp", "WhatsApp"), ("ms-teams", "Teams"),
        ("teams", "Teams"), ("vmmem", "Docker / máquina virtual"), ("vmmemwsl", "Docker / máquina virtual"), ("com.docker.backend", "Docker"), ("javaw", "Java (otro Minecraft u otro programa)"), ("java", "Java (otro Minecraft u otro programa)")];
    if let Some((_, n)) = NOMBRES.iter().find(|(k, _)| *k == b) { return Some(n.to_string()) }
    let mut c = b.chars();
    c.next().map(|p| p.to_uppercase().collect::<String>() + c.as_str())
}

/// Mientras se juega: Treehouse y sus ventanas web (WebView2) le devuelven a Windows la memoria
/// que no están usando. Nunca toca al juego ni al motor (solo sigue a los hijos msedgewebview2).
/// Devuelve a cuántos procesos se les pidió.
pub fn aliviar_memoria() -> u32 {
    #[cfg(windows)]
    {
        #[repr(C)]
        struct Entrada { tam: u32, uso: u32, pid: u32, heap: usize, modulo: u32, hilos: u32, padre: u32, prio: i32, flags: u32, nombre: [u16; 260] }
        extern "system" {
            fn CreateToolhelp32Snapshot(flags: u32, pid: u32) -> isize;
            fn Process32FirstW(h: isize, e: *mut Entrada) -> i32;
            fn Process32NextW(h: isize, e: *mut Entrada) -> i32;
            fn CloseHandle(h: isize) -> i32;
            fn OpenProcess(acceso: u32, heredar: i32, pid: u32) -> isize;
            fn K32EmptyWorkingSet(h: isize) -> i32;
        }
        let yo = std::process::id();
        let foto = unsafe { CreateToolhelp32Snapshot(2, 0) };
        if foto == -1 || foto == 0 { return 0 }
        let mut lista: Vec<(u32, u32, bool)> = vec![];
        let mut e: Entrada = unsafe { std::mem::zeroed() };
        e.tam = std::mem::size_of::<Entrada>() as u32;
        if unsafe { Process32FirstW(foto, &mut e) } != 0 {
            loop {
                let largo = e.nombre.iter().position(|&c| c == 0).unwrap_or(260);
                let web = String::from_utf16_lossy(&e.nombre[..largo]).eq_ignore_ascii_case("msedgewebview2.exe");
                lista.push((e.pid, e.padre, web));
                if unsafe { Process32NextW(foto, &mut e) } == 0 { break }
            }
        }
        unsafe { CloseHandle(foto) };
        let mut nuestros = vec![yo];
        let mut i = 0;
        while i < nuestros.len() {
            let p = nuestros[i];
            for &(hijo, padre, web) in &lista { if padre == p && web && !nuestros.contains(&hijo) { nuestros.push(hijo) } }
            i += 1;
        }
        let mut n = 0;
        for pid in nuestros {
            let h = unsafe { OpenProcess(0x0100 | 0x0400, 0, pid) };
            if h != 0 {
                if unsafe { K32EmptyWorkingSet(h) } != 0 { n += 1 }
                unsafe { CloseHandle(h) };
            }
        }
        n
    }
    #[cfg(not(windows))]
    { 0 }
}
