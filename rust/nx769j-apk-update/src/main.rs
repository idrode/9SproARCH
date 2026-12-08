// nx769j-apk-update: keeps the Android apps of Droidloom up to date from Linux.
//
// The apps to follow are listed in ~/.config/nx769j-apk-update/apps.conf,
// one per line: `<package> <source> [filter]`, where source is
//   mozilla              Firefox for Android (archive.mozilla.org, arm64)
//   fdroid               the F-Droid repository (f-droid.org/api/v1)
//   github:owner/repo    the latest GitHub release; filter = text the APK
//                        asset's name must contain (default: prefer arm64,
//                        then universal, then any .apk)
// The installed version comes from Android itself (adb into the Droidloom
// cell, `dumpsys package`), the install goes through `droidloomctl install`,
// which keeps the app's data. Android refuses an update signed with another
// key, so a wrong source cannot replace an app.
//
// Usage:
//   nx769j-apk-update [update]        check every app and install what is newer
//   nx769j-apk-update check           only report
//   nx769j-apk-update list            third-party apps installed in Android
//   nx769j-apk-update install <apk|https-url>
//
// Downloads use curl (HTTPS only) into ~/.cache/nx769j-apk-update/.

use std::cmp::Ordering;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{exit, Command, Stdio};

use serde_json::Value;

const DEFAULT_CONF: &str = "\
# Apps Android que sigue nx769j-apk-update / Android apps nx769j-apk-update follows
# <paquete> <fuente> [filtro]
#   mozilla             Firefox para Android (archive.mozilla.org)
#   fdroid              repositorio de F-Droid
#   github:dueño/repo   última release de GitHub; filtro = texto del nombre del APK
org.mozilla.firefox  mozilla
";

const CELL_ADB: &str = "10.177.0.2:5555";

struct App {
    package: String,
    source: String,
    filter: Option<String>,
}

struct Installed {
    code: u64,
    name: String,
}

struct Latest {
    code: Option<u64>,
    name: String,
    url: String,
}

fn home() -> PathBuf {
    PathBuf::from(env::var("HOME").unwrap_or_else(|_| "/home/ander".into()))
}

fn die(msg: &str) -> ! {
    eprintln!("error: {msg}");
    exit(1)
}

fn run(cmd: &str, args: &[&str]) -> Result<String, String> {
    let out = Command::new(cmd)
        .args(args)
        .stdin(Stdio::null())
        .output()
        .map_err(|e| format!("{cmd}: {e}"))?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(format!("{cmd} {}: {}", args.first().unwrap_or(&""), err.trim()));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

fn fetch_json(url: &str) -> Result<Value, String> {
    let body = run(
        "curl",
        &["-fsSL", "--proto", "=https", "--max-time", "30", "-H", "Accept: application/json", url],
    )?;
    serde_json::from_str(&body).map_err(|e| format!("{url}: {e}"))
}

fn download(url: &str, dest: &Path) -> Result<(), String> {
    if !url.starts_with("https://") {
        return Err(format!("solo se descarga por https: {url}"));
    }
    let part = dest.with_extension("part");
    let status = Command::new("curl")
        .args(["-fL", "--proto", "=https", "--progress-bar", "-o"])
        .arg(&part)
        .arg(url)
        .status()
        .map_err(|e| format!("curl: {e}"))?;
    if !status.success() {
        let _ = fs::remove_file(&part);
        return Err(format!("falló la descarga de {url}"));
    }
    fs::rename(&part, dest).map_err(|e| e.to_string())
}

// ── Android side ────────────────────────────────────────────────────────

fn adb_serial() -> Result<String, String> {
    let find = || -> Option<String> {
        let out = run("adb", &["devices"]).ok()?;
        out.lines()
            .skip(1)
            .filter_map(|l| l.split_once('\t'))
            .find(|(_, state)| state.trim() == "device")
            .map(|(s, _)| s.to_string())
    };
    if let Some(s) = find() {
        return Ok(s);
    }
    let _ = run("adb", &["connect", CELL_ADB]);
    if let Some(s) = find() {
        return Ok(s);
    }
    println!("Arrancando Droidloom…");
    run("droidloomctl", &["start"])?;
    let _ = run("adb", &["connect", CELL_ADB]);
    find().ok_or_else(|| "no se llega a Android por adb (¿Droidloom arrancado?)".into())
}

fn installed(serial: &str, package: &str) -> Result<Option<Installed>, String> {
    let out = run("adb", &["-s", serial, "shell", "dumpsys", "package", package])?;
    let mut code = None;
    let mut name = None;
    for word in out.split_whitespace() {
        if code.is_none() {
            if let Some(v) = word.strip_prefix("versionCode=") {
                code = v.parse::<u64>().ok();
            }
        }
        if name.is_none() {
            if let Some(v) = word.strip_prefix("versionName=") {
                name = Some(v.to_string());
            }
        }
    }
    Ok(match (code, name) {
        (Some(code), Some(name)) => Some(Installed { code, name }),
        _ => None,
    })
}

fn droidloom_install(apk: &Path) -> Result<(), String> {
    let status = Command::new("droidloomctl")
        .arg("install")
        .arg(apk)
        .status()
        .map_err(|e| format!("droidloomctl: {e}"))?;
    if status.success() {
        Ok(())
    } else {
        Err("droidloomctl install falló (mira `droidloomctl logs -n 200`)".into())
    }
}

// ── Sources ─────────────────────────────────────────────────────────────

fn latest(app: &App) -> Result<Latest, String> {
    if app.source == "mozilla" {
        let v = fetch_json("https://product-details.mozilla.org/1.0/mobile_versions.json")?;
        let ver = v["version"].as_str().ok_or("product-details sin \"version\"")?.to_string();
        let url = format!(
            "https://archive.mozilla.org/pub/fenix/releases/{ver}/android/fenix-{ver}-android-arm64-v8a/fenix-{ver}.multi.android-arm64-v8a.apk"
        );
        return Ok(Latest { code: None, name: ver, url });
    }
    if app.source == "fdroid" {
        let v = fetch_json(&format!("https://f-droid.org/api/v1/packages/{}", app.package))?;
        let code = v["suggestedVersionCode"].as_u64().ok_or("F-Droid no conoce la app")?;
        let name = v["packages"]
            .as_array()
            .and_then(|p| p.iter().find(|x| x["versionCode"].as_u64() == Some(code)))
            .and_then(|x| x["versionName"].as_str())
            .unwrap_or("?")
            .to_string();
        let url = format!("https://f-droid.org/repo/{}_{code}.apk", app.package);
        return Ok(Latest { code: Some(code), name, url });
    }
    if let Some(repo) = app.source.strip_prefix("github:") {
        let v = fetch_json(&format!("https://api.github.com/repos/{repo}/releases/latest"))?;
        let tag = v["tag_name"].as_str().ok_or("release sin tag")?;
        let assets: Vec<(&str, &str)> = v["assets"]
            .as_array()
            .map(|a| {
                a.iter()
                    .filter_map(|x| Some((x["name"].as_str()?, x["browser_download_url"].as_str()?)))
                    .filter(|(n, _)| n.ends_with(".apk"))
                    .collect()
            })
            .unwrap_or_default();
        let pick = match &app.filter {
            Some(f) => assets.iter().find(|(n, _)| n.contains(f.as_str())),
            None => ["arm64", "universal", ""]
                .iter()
                .find_map(|k| assets.iter().find(|(n, _)| n.contains(k))),
        };
        let (_, url) = pick.ok_or_else(|| format!("la release {tag} de {repo} no tiene un APK que encaje"))?;
        let name = tag.trim_start_matches(['v', 'V']).to_string();
        return Ok(Latest { code: None, name, url: url.to_string() });
    }
    Err(format!("fuente desconocida: {}", app.source))
}

/// Dotted numeric comparison ("161.0.1" vs "161.0"); None when either side
/// is not plain numbers, then only "different" is known.
fn cmp_versions(a: &str, b: &str) -> Option<Ordering> {
    let parse = |s: &str| -> Option<Vec<u64>> {
        s.split(['.', '-', '+']).take_while(|p| !p.is_empty()).map(|p| p.parse().ok()).collect()
    };
    let (mut x, mut y) = (parse(a)?, parse(b)?);
    let n = x.len().max(y.len());
    x.resize(n, 0);
    y.resize(n, 0);
    Some(x.cmp(&y))
}

fn is_newer(have: &Installed, new: &Latest) -> bool {
    if let Some(code) = new.code {
        return code > have.code;
    }
    match cmp_versions(&new.name, &have.name) {
        Some(o) => o == Ordering::Greater,
        None => new.name != have.name,
    }
}

// ── Commands ────────────────────────────────────────────────────────────

fn conf_path() -> PathBuf {
    home().join(".config/nx769j-apk-update/apps.conf")
}

fn load_apps() -> Vec<App> {
    let path = conf_path();
    if !path.exists() {
        if let Some(dir) = path.parent() {
            let _ = fs::create_dir_all(dir);
        }
        if fs::write(&path, DEFAULT_CONF).is_ok() {
            println!("Creada la lista de apps: {}", path.display());
        }
    }
    let text = fs::read_to_string(&path).unwrap_or_else(|_| DEFAULT_CONF.to_string());
    text.lines()
        .map(|l| l.split('#').next().unwrap_or("").trim())
        .filter(|l| !l.is_empty())
        .filter_map(|l| {
            let mut w = l.split_whitespace();
            Some(App {
                package: w.next()?.to_string(),
                source: w.next()?.to_string(),
                filter: w.next().map(str::to_string),
            })
        })
        .collect()
}

fn cache_dir() -> PathBuf {
    let dir = home().join(".cache/nx769j-apk-update");
    let _ = fs::create_dir_all(&dir);
    dir
}

fn update(apply: bool) -> i32 {
    let apps = load_apps();
    if apps.is_empty() {
        println!("No hay apps en {}", conf_path().display());
        return 0;
    }
    let serial = adb_serial().unwrap_or_else(|e| die(&e));
    let mut failed = 0;
    let mut pending = 0;
    for app in &apps {
        let have = match installed(&serial, &app.package) {
            Ok(h) => h,
            Err(e) => {
                println!("✗ {}: {e}", app.package);
                failed += 1;
                continue;
            }
        };
        let new = match latest(app) {
            Ok(n) => n,
            Err(e) => {
                println!("✗ {}: {e}", app.package);
                failed += 1;
                continue;
            }
        };
        let label = match &have {
            Some(h) if !is_newer(h, &new) => {
                println!("✓ {}  {} (al día)", app.package, h.name);
                continue;
            }
            Some(h) => format!("{} → {}", h.name, new.name),
            None => format!("no instalada → {}", new.name),
        };
        println!("↑ {}  {label}", app.package);
        pending += 1;
        if !apply {
            continue;
        }
        let file = cache_dir().join(format!("{}-{}.apk", app.package, new.name));
        if let Err(e) = download(&new.url, &file).and_then(|_| droidloom_install(&file)) {
            println!("✗ {}: {e}", app.package);
            failed += 1;
            continue;
        }
        let _ = fs::remove_file(&file);
        println!("  instalada {} {}", app.package, new.name);
        pending -= 1;
    }
    if !apply && pending > 0 {
        println!("\n{pending} actualización(es) disponible(s): nx769j-apk-update update");
    }
    if failed > 0 { 1 } else { 0 }
}

fn list() -> i32 {
    let serial = adb_serial().unwrap_or_else(|e| die(&e));
    let out = run("adb", &["-s", &serial, "shell", "pm", "list", "packages", "-3"]).unwrap_or_else(|e| die(&e));
    for pkg in out.lines().filter_map(|l| l.strip_prefix("package:")) {
        let pkg = pkg.trim();
        if pkg.starts_with("com.android.droidloom.") {
            continue; // Droidloom's own home / keyboard
        }
        match installed(&serial, pkg) {
            Ok(Some(h)) => println!("{pkg}  {} ({})", h.name, h.code),
            _ => println!("{pkg}"),
        }
    }
    0
}

fn install(arg: &str) -> i32 {
    let path = if arg.starts_with("https://") {
        let name = arg.rsplit('/').next().filter(|n| n.ends_with(".apk")).unwrap_or("descarga.apk");
        let dest = cache_dir().join(name);
        download(arg, &dest).unwrap_or_else(|e| die(&e));
        dest
    } else if arg.contains("://") {
        die("solo se descarga por https");
    } else {
        PathBuf::from(arg)
    };
    if !path.is_file() {
        die(&format!("no existe {}", path.display()));
    }
    match droidloom_install(&path) {
        Ok(()) => {
            if path.starts_with(cache_dir()) {
                let _ = fs::remove_file(&path);
            }
            println!("Instalado. Aparece en el lanzador de apps.");
            0
        }
        Err(e) => die(&e),
    }
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let code = match args.first().map(String::as_str) {
        None | Some("update") => update(true),
        Some("check") => update(false),
        Some("list") => list(),
        Some("install") => match args.get(1) {
            Some(a) => install(a),
            None => die("uso: nx769j-apk-update install <archivo.apk|https://…>"),
        },
        Some("-h" | "--help" | "help") => {
            println!(
                "nx769j-apk-update [update|check|list|install <apk|url>]\n\
                 Lista de apps: {}",
                conf_path().display()
            );
            0
        }
        Some(other) => die(&format!("orden desconocida: {other} (prueba --help)")),
    };
    exit(code)
}
