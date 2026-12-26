//! ArusinOS Welcome - aplikasi sambutan ArusinOS.
//! Rust (Tauri v2) di atas WebKit2GTK. Fondasi ArusinOS tetap Ubuntu;
//! yang Rust adalah aplikasi bawaannya, bukan kernelnya.

use serde::Serialize;
use std::process::Command;

#[derive(Serialize)]
struct SystemInfo {
    os: String,
    kernel: String,
    cpu: String,
    ram_total_mb: u64,
    ram_available_mb: u64,
}

fn read(path: &str) -> String {
    std::fs::read_to_string(path).unwrap_or_default()
}

#[tauri::command]
fn system_info() -> SystemInfo {
    let os = read("/etc/os-release")
        .lines()
        .find_map(|l| l.strip_prefix("PRETTY_NAME="))
        .map(|v| v.trim_matches('"').to_string())
        .unwrap_or_else(|| "ArusinOS".into());
    let kernel = read("/proc/sys/kernel/osrelease").trim().to_string();
    let cpu = read("/proc/cpuinfo")
        .lines()
        .find_map(|l| l.strip_prefix("model name"))
        .map(|v| v.trim_start_matches([':', ' ']).to_string())
        .unwrap_or_else(|| "tidak diketahui".into());
    let mem = read("/proc/meminfo");
    let kb = |key: &str| -> u64 {
        mem.lines()
            .find(|l| l.starts_with(key))
            .and_then(|l| l.split_whitespace().nth(1))
            .and_then(|v| v.parse::<u64>().ok())
            .unwrap_or(0)
            / 1024
    };
    SystemInfo {
        os,
        kernel,
        cpu,
        ram_total_mb: kb("MemTotal:"),
        ram_available_mb: kb("MemAvailable:"),
    }
}

fn spawn(cmd: &str, args: &[&str]) -> Result<String, String> {
    Command::new(cmd)
        .args(args)
        .spawn()
        .map(|_| format!("{cmd} dibuka"))
        .map_err(|e| format!("gagal membuka {cmd}: {e}"))
}

#[tauri::command]
fn launch_installer() -> Result<String, String> {
    spawn("pkexec", &["calamares"])
}

#[tauri::command]
fn open_arus() -> Result<String, String> {
    // Arus bawaan kalau .deb-nya berhasil dibangun di CI.
    // Kalau tidak ada, jujur + tawarkan browser ringan cadangan.
    if Command::new("which").arg("arus").output().map(|o| o.status.success()).unwrap_or(false) {
        spawn("arus", &[])
    } else {
        spawn("arusinos-install-arus", &[])
            .map(|_| "Arus belum terpasang di ISO ini, membuka NetSurf cadangan".into())
    }
}

fn open_ecosystem(bin: &str, nama: &str) -> Result<String, String> {
    if Command::new("which").arg(bin).output().map(|o| o.status.success()).unwrap_or(false) {
        spawn(bin, &[])
    } else {
        Ok(format!("{nama} belum terbundel di ISO ini, pasang dari rilis github-nya"))
    }
}

#[tauri::command]
fn open_drop() -> Result<String, String> {
    open_ecosystem("arusin-drop", "Arusin Drop")
}

#[tauri::command]
fn open_notes() -> Result<String, String> {
    open_ecosystem("arusin-note", "Arusin Notes")
}

#[tauri::command]
fn open_settings() -> Result<String, String> {
    spawn("xfce4-settings-manager", &[])
}

#[tauri::command]
fn open_network() -> Result<String, String> {
    spawn("nm-connection-editor", &[])
}

pub fn run() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![
            system_info,
            launch_installer,
            open_arus,
            open_drop,
            open_notes,
            open_settings,
            open_network
        ])
        .run(tauri::generate_context!())
        .expect("gagal menjalankan ArusinOS Welcome");
}
