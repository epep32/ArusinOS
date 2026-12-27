# ArusinOS.

distro linux turunan **ubuntu** yang diracik seringan mungkin, buat pc jadul
yang masih pengen hidup. warna utamanya teal sungai, sama kayak
[Arusin Browser](https://github.com/epep32/arusin-browser): aksen `#35c4b5`
di tema gelap, `#0f766e` di tema terang, logo teks **ArusinOS.** dengan titik
aksen dan garis aliran tipis. flat, tanpa gradasi, tanpa emoji, tanpa
ai slop.

website + pintu update tiga proyek (ArusinOS, Arus, KursorinAI, versi
rilis terbaru diambil live dari github):
**https://epep32.github.io/ArusinOS/**

## isinya apa

- basis ubuntu 24.04 lts (noble), dirakit dari debootstrap minimal,
  bukan ubuntu desktop yang dibuang-buangin
- desktop **xfce** dengan taskbar bawah mirip windows: tombol start
  ArusinOS di kiri, ikon terpin (arus, file manager, terminal,
  pengaturan), jam di kanan. flat gelap teal arus, bukan logo windows
- tanpa snap, snapd di-pin biar nggak bisa nyusup masuk
- zram aktif dari bawaan, biar ram kecil nggak langsung megap-megap
- aplikasi ramping: thunar, terminal, mousepad, kalkulator, arsip,
  network manager buat wifi
- **ArusinOS Welcome**, aplikasi sambutan bawaan berbahasa rust (tauri):
  info sistem, tombol install, buka arus, pengaturan dasar
- **Arusin Browser bawaan** (lihat catatan jujur di bawah), plus netsurf
  sebagai browser cadangan yang super ringan
- **KursorinAI bawaan** (agent desktop gemini, lihat seksi ekosistem),
  dibundel lewat fallback non-fatal: kalau gagal didapat, iso tetap
  jadi tanpanya
- installer grafis calamares, iso hybrid bisa boot uefi + bios lama
- branding sendiri: os-release, hostname `arusinos`, wallpaper prosedural
  4 garis aliran, plymouth logo ArusinOS
- tampilan mirip zorin lite (sama-sama xfce): tema arc-dark, ikon
  papirus-dark, font inter, aksen teal arus. panel bawah 52px:
  tombol start ArusinOS di kiri, ikon pin (arus, file, terminal,
  pengaturan) dan aplikasi berjalan di tengah, systray, volume,
  dan jam di kanan. desktop bersih tanpa ikon bawaan
- wallpaper bawaan 4 garis aliran teal dipasang otomatis saat
  login pertama ke monitor yang benar-benar terdeteksi
  (`arusinos-wallpaper-default`), karena nama konektor monitor
  beda di tiap mesin; sesudah itu wallpaper pilihan pengguna
  tidak ditimpa lagi
- codec video gstreamer (plugins bad/ugly + libav dari arsip ubuntu,
  komponen multiverse) biar youtube h.264 jalan di arus/webkitgtk.
  lisensi dan paten codec itu mengikuti paketnya, bukan MIT arusinos

## bahasa

kayak ubuntu, bahasa bisa dipilih. bawaan ArusinOS **bahasa indonesia**
(`id_ID.UTF-8`), lengkap dengan language pack indonesia buat desktop
dan aplikasi gtk. bahasa inggris (`en_US.UTF-8`) dan melayu
(`ms_MY.UTF-8`) juga sudah terpasang dan tinggal dipilih di
pengaturan atau saat install lewat calamares, yang default-nya
asia/jakarta. keyboard layout us + id (sama persis tombolnya),
ganti layout pakai alt+shift. font noto core + emoji biar aksara
umum dan emoji kebaca. bahasa lain tinggal install language pack-nya
dari repo ubuntu, persis kayak di ubuntu.

## soal ram, jujur-jujuran

ram minimum ArusinOS: **2 gb**. itu angka realistis buat desktop xfce +
browser webkit dipakai harian, bukan angka marketing.

- idle desktop xfce di racikan ini diperkirakan ratusan mb, jadi di
  2 gb masih ada ruang buat browser beberapa tab.
- zram aktif dari bawaan, jadi pas ram mepet sistem nggak langsung
  megap-megap.
- di bawah 2 gb mungkin tetap boot, tapi itu bukan target dan nggak
  dijanjikan nyaman. target awal 512 mb sudah ditinggalkan atas
  keputusan alvino sendiri: "2 gb dah itu nya, ram di pakenya".
- angka idle pastinya baru terbukti setelah dites di pc asli.

## soal rust di ArusinOS, jujur-jujuran

fondasi ArusinOS tetap **ubuntu**: kernel linux, systemd, paket ubuntu.
rust-nya ada di aplikasi bawaan: **ArusinOS Welcome** (tauri, shell rust
+ webkit2gtk) dan **Arusin Browser** (tauri juga). jadi ini bukan distro
berkernel rust dan nggak diklaim begitu. yang rust adalah aplikasi
bawaannya, fondasinya ubuntu.

## soal Arusin Browser di linux

arus desktop itu tauri: di windows engine-nya webview2, di linux
engine-nya webkit2gtk. kode arus sekarang punya dua panggilan api
extension yang cuma ada di windows, jadi build linux butuh patch kecil
(`patches/arus-linux.patch`, cuma meng-guard api itu khusus windows,
extension chrome memang fitur windows/webview2).

alur di ci: workflow clone repo arus, terapkan patch, build paket
`.deb`, lalu .deb itu dimasukkan ke iso. **kalau build arus gagal**,
iso tetap jadi tanpa arus, ada launcher `arusinos-install-arus` yang
menjelaskan statusnya dan netsurf tetap tersedia. status arus bawaan
baru terbukti setelah run ci pertama hijau, bukan sebelumnya.

## ekosistem: arusinos + arus + kursorai

tiga proyek satu arus: [ArusinOS](https://github.com/epep32/ArusinOS)
distronya, [Arusin Browser](https://github.com/epep32/arusin-browser)
browser bawaannya, [KursorinAI](https://github.com/epep32/KursorinAI)
agent desktop-nya (gemini lihat layar, klik, ngetik, ada konfirmasi
sebelum klik). website + pintu update ketiganya:
https://epep32.github.io/ArusinOS/ (versi tiap proyek ditarik live
dari rilis github, ada fallback statis kalau api-nya gagal).

nyambungnya: iso arusinos membundel arus + kursorai; kursorai membuka
tautan lewat browser default sistem, yang di arusinos adalah arus;
bookmark arus bisa diekspor/diimpor sebagai fondasi sinkron. jujur:
sinkron akun otomatis belum ada, belum ada server-nya.

## soal KursorinAI di iso

workflow ci tidak berubah (job arus + welcome bikin .deb, job iso
merakit iso), jadi `build/build-iso.sh` yang mengusahakan .deb
kursorai sendiri, berurutan:

1. `$KURSORAI_DEB` kalau diisi dan filenya valid;
2. unduh aset `*.deb` dari rilis terbaru
   [epep32/KursorinAI](https://github.com/epep32/KursorinAI/releases/latest)
   lewat api github (python3 stdlib, tanpa jq);
3. build dari sumber di runner iso: clone kursorai, pasang dependensi
   tauri linux, rustup bila cargo belum ada, `tauri build --bundles deb`.

semua langkah **non-fatal** dan dibatasi timeout (unduh 5 menit,
clone 3 menit, pasang dependensi 15 menit, build 40 menit): gagal di
mana pun = peringatan jelas di log, iso tetap jadi tanpa kursorai,
dan launcher overlay-nya dibuang dari menu biar tidak ada ikon mati.
`KURSORAI_SKIP=1` melewati bundel ini sama sekali (berguna buat build
lokal). dependensi runtime-nya (webkit2gtk, gtk3, xdg-utils buat
fallback buka browser) sudah ada di `build/packages.txt`.

status jujur: rilis kursorai sekarang masih windows (build 8), versi
linux sedang dibuat. jalur build-dari-sumber di atas belum teruji
sampai ci benar-benar jalan; kalau gagal, iso tetap terbit tanpa
kursorai, bukan build-nya yang mati.

## boot & mode aman

di menu grub iso ada dua pilihan utama: **coba tanpa install** (normal)
dan **safe graphics / mode aman (nomodeset)** buat gpu nvidia lama yang
driver nouveau-nya bikin layar boot freeze (ketahuan di laptop hp alvino
pada tes build 17). kalau boot normal nyangkut di logo, restart dan
pilih safe graphics.

## cara build

iso dibangun di github actions (`.github/workflows/build.yml`), bukan
di mesin lokal. push ke `main` memicu build: job arus bikin .deb, job
iso merakit iso, lalu rilis diterbitkan dengan iso + sha256.

perkiraan ukuran iso: **1,2-1,8 gb** (kernel + firmware + calamares +
webkit itu yang bikin gemuk). targetnya di bawah 2 gb biar muat jadi
asset rilis github. angka pastinya dari run pertama.

build lokal (butuh ubuntu/debian, root, dan sabar):

```bash
sudo ./build/build-iso.sh
```

## kredit & lisensi

ArusinOS adalah racikan turunan ubuntu. ubuntu dan semua paket di
dalamnya tetap milik canonical dan para pengembangnya, dengan lisensi
masing-masing. calamares, xfce, dan kawan-kawan juga begitu.

yang dilisensikan MIT di repo ini cuma racikannya sendiri: skrip
build, konfigurasi, tema, dan branding ArusinOS. lihat `LICENSE`.

terinspirasi semangatnya dari arus: kecil, enteng, jujur soal batasnya.
