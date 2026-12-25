# patches

`arus-linux.patch` itu catatan patch-nya, tapi workflow menerapkan
perubahan yang sama lewat `scripts/patch-arus-linux.py` (lebih tahan
geser baris daripada patch kontekstual). isi perubahannya sama persis:
guard `#[cfg(target_os = "windows")]` di dua tempat api extension.

kalau suatu hari patch ini masuk ke repo arus langsung, folder ini
dan langkah patch di workflow bisa dibuang.
