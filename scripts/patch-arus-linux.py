#!/usr/bin/env python3
"""Guard api extension Windows-only di Arus supaya compile di Linux.
Dijalankan workflow ke clone arus-browser. Gagal keras kalau pola
tidak ketemu, biar ketahuan kalau kode Arus berubah."""
import pathlib, sys

p = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "arus/src-tauri/src/lib.rs")
s = p.read_text()

old1 = """    } else if let Some(dir) = extensions_dir(app) {"""
new1 = """    } else if cfg!(target_os = "windows") {
        if let Some(dir) = extensions_dir(app) {"""
old1b = """        builder = builder
            .browser_extensions_enabled(true)
            .extensions_path(dir);
    }"""
new1b = """        #[cfg(target_os = "windows")]
        {
            builder = builder
                .browser_extensions_enabled(true)
                .extensions_path(dir);
        }
        }
    }"""
old2 = """            if let Some(dir) = extensions_dir(app.handle()) {
                ui_builder = ui_builder
                    .browser_extensions_enabled(true)
                    .extensions_path(dir);
            }"""
new2 = """            #[cfg(target_os = "windows")]
            if let Some(dir) = extensions_dir(app.handle()) {
                ui_builder = ui_builder
                    .browser_extensions_enabled(true)
                    .extensions_path(dir);
            }"""

for old, new in [(old1, new1), (old1b, new1b), (old2, new2)]:
    if old not in s:
        sys.exit(f"pola tidak ketemu, kode Arus berubah: {old[:60]!r}")
    s = s.replace(old, new, 1)
p.write_text(s)
print("patch arus linux diterapkan")
