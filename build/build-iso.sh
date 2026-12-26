#!/usr/bin/env bash
# ArusinOS - rakit ISO hybrid (UEFI + BIOS) dari debootstrap Ubuntu noble.
# Jalan di GitHub Actions ubuntu runner (root) atau lokal Ubuntu/Debian.
# Hasil: work/arusinos-<versi>-amd64.iso + .sha256
set -euo pipefail
trap 'echo "::error::build-iso gagal di baris $LINENO: $BASH_COMMAND"' ERR

VERSION="${ARUSINOS_VERSION:-0.1.0}"
SUITE="${ARUSINOS_SUITE:-noble}"
MIRROR="${ARUSINOS_MIRROR:-http://archive.ubuntu.com/ubuntu}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${ARUSINOS_WORK:-$ROOT/work}"
CHROOT="$WORK/chroot"
ISOTREE="$WORK/iso-tree"
ARUS_DEB="${ARUS_DEB:-}"   # path .deb Arus hasil CI, boleh kosong
WELCOME_DEB="${WELCOME_DEB:-}" # path .deb ArusinOS Welcome hasil CI
KURSORAI_DEB="${KURSORAI_DEB:-}" # path .deb KursorinAI, boleh kosong (lihat fallback di bawah)
KURSORAI_SKIP="${KURSORAI_SKIP:-}" # isi 1 buat melewati bundel KursorinAI sama sekali

# --- kursorai: mulai -------------------------------------------------------
# KursorinAI dibundel TANPA mengubah workflow CI: workflow cuma memberi
# ARUS_DEB/WELCOME_DEB, jadi skrip ini yang mengusahakan .deb KursorinAI
# sendiri, berurutan:
#   1. $KURSORAI_DEB kalau diisi dan filenya ada;
#   2. unduh aset *.deb dari rilis terbaru epep32/KursorinAI (GitHub API);
#   3. build dari sumber di mesin build ini (clone + dependensi Tauri
#      Linux + rustup bila perlu + tauri build --bundles deb).
# SEMUA langkah non-fatal dan dibatasi timeout: gagal di mana pun =
# peringatan jelas, ISO tetap jadi tanpa KursorinAI (pola jujur yang sama
# seperti Arus). Fungsi-fungsi ini tidak mengandalkan set -e (mereka
# dipanggil dari konteks kondisional), semua kegagalan dicek eksplisit.

# cek file .deb masuk akal: ada, tidak kosong, dan dpkg-deb bisa membacanya
kursorai_deb_valid() {
  [ -s "$1" ] || return 1
  if command -v dpkg-deb >/dev/null 2>&1; then
    dpkg-deb --info "$1" >/dev/null 2>&1 || return 1
  fi
  return 0
}

# langkah 2: unduh .deb dari rilis terbaru GitHub. $1 = path tujuan.
kursorai_dari_rilis() {
  local tujuan="$1" url rc
  command -v python3 >/dev/null 2>&1 || return 1
  command -v curl >/dev/null 2>&1 || return 1
  # python3 stdlib saja (tanpa jq): cari aset *.deb, utamakan amd64.
  # exit 3 = rilis ada tapi tidak ada aset .deb; exit lain = API gagal.
  url="$(timeout 60 python3 - <<'PY'
import json, os, sys, urllib.request
req = urllib.request.Request(
    "https://api.github.com/repos/epep32/KursorinAI/releases/latest",
    headers={"Accept": "application/vnd.github+json",
             "User-Agent": "arusinos-build"})
token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
if token:
    req.add_header("Authorization", "Bearer " + token)
try:
    with urllib.request.urlopen(req, timeout=20) as r:
        data = json.load(r)
except Exception as e:
    print(f"api github gagal: {e}", file=sys.stderr)
    sys.exit(1)
debs = [a for a in data.get("assets", [])
        if a.get("name", "").lower().endswith(".deb")]
if not debs:
    print("rilis terbaru kursorai belum punya aset .deb", file=sys.stderr)
    sys.exit(3)
debs.sort(key=lambda a: 0 if ("amd64" in a["name"] or "x86_64" in a["name"]) else 1)
print(debs[0]["browser_download_url"])
PY
  )"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -z "$url" ]; then
    if [ "$rc" -eq 3 ]; then
      echo "KursorinAI: rilis terbaru belum ada .deb linux, coba build dari sumber."
    else
      echo "KursorinAI: cek rilis github gagal (rc=$rc), coba build dari sumber."
    fi
    return 1
  fi
  echo "KursorinAI: unduh .deb dari rilis: $url"
  timeout 300 curl -fL --retry 2 --connect-timeout 20 --max-time 280 \
    -o "$tujuan" "$url" || return 1
  kursorai_deb_valid "$tujuan" || return 1
  return 0
}

# langkah 3: build .deb dari sumber di mesin build ini. $1 = path tujuan.
kursorai_dari_sumber() {
  local tujuan="$1" tmp src deb sudo_cmd=""
  tmp="$(mktemp -d)" || return 1
  src="$tmp/Kursorai"
  [ "$(id -u)" -ne 0 ] && sudo_cmd="sudo"

  echo "KursorinAI: build dari sumber (clone epep32/KursorinAI)..."
  timeout 180 git clone --depth 1 \
    https://github.com/epep32/KursorinAI.git "$src" || { rm -rf "$tmp"; return 1; }

  # dependensi build Tauri linux + xcap/enigo. apt di runner iso memang
  # belum punya ini (job arus/welcome yang biasanya memasangnya).
  if command -v apt-get >/dev/null 2>&1; then
    local pkgs="build-essential pkg-config file patchelf git curl \
      libwebkit2gtk-4.1-dev libgtk-3-dev libayatana-appindicator3-dev \
      librsvg2-dev libxdo-dev libxcb-randr0-dev libxcb-xtest0-dev \
      libxcb-shape0-dev libxcb-xfixes0-dev libdbus-1-dev \
      libpipewire-0.3-dev libspa-0.2-dev libxkbcommon-dev libgbm-dev \
      clang libclang-dev"
    command -v npm >/dev/null 2>&1 || pkgs="$pkgs nodejs npm"
    # shellcheck disable=SC2086
    timeout 900 $sudo_cmd apt-get update -o Acquire::Retries=3 \
      && timeout 900 $sudo_cmd apt-get install -y --no-install-recommends $pkgs \
      || { echo "KursorinAI: pasang dependensi build gagal."; rm -rf "$tmp"; return 1; }
  else
    echo "KursorinAI: apt-get tidak ada, lewati pasang dependensi build."
  fi

  # rust: pakai yang sudah ada (runner github biasanya punya), kalau
  # tidak ada pasang rustup profil minimal.
  export PATH="$HOME/.cargo/bin:/root/.cargo/bin:/home/runner/.cargo/bin:$PATH"
  if ! command -v cargo >/dev/null 2>&1; then
    echo "KursorinAI: cargo tidak ada, pasang rustup..."
    timeout 120 curl -fsSL --proto '=https' --tlsv1.2 \
      https://sh.rustup.rs -o "$tmp/rustup.sh" \
      && timeout 600 sh "$tmp/rustup.sh" -y --profile minimal \
      || { echo "KursorinAI: pasang rustup gagal."; rm -rf "$tmp"; return 1; }
    export PATH="$HOME/.cargo/bin:$PATH"
  fi
  command -v cargo >/dev/null 2>&1 || { rm -rf "$tmp"; return 1; }
  command -v npm >/dev/null 2>&1 || { echo "KursorinAI: npm tidak ada."; rm -rf "$tmp"; return 1; }

  # konfigurasi bundle linux: target deb saja, ikon png saja (.ico itu
  # buat windows), dependensi runtime dinyatakan di .deb-nya.
  [ -f "$src/src-tauri/icons/icon.png" ] || {
    mkdir -p "$src/src-tauri/icons"
    python3 "$ROOT/scripts/make-icon.py" "$src/src-tauri/icons/icon.png" \
      >/dev/null 2>&1 || true
  }
  timeout 60 python3 - "$src/src-tauri/tauri.conf.json" <<'PY' || { rm -rf "$tmp"; return 1; }
import json, sys
p = sys.argv[1]
c = json.load(open(p))
b = c.setdefault("bundle", {})
b["targets"] = ["deb"]
b["icon"] = ["icons/icon.png"]
b.setdefault("linux", {}).setdefault("deb", {})["depends"] = [
    "libwebkit2gtk-4.1-0", "libgtk-3-0t64", "xdg-utils"]
json.dump(c, open(p, "w"), indent=2)
PY

  echo "KursorinAI: tauri build --bundles deb (bisa belasan menit)..."
  ( cd "$src" \
    && timeout 600 npm install --no-save @tauri-apps/cli@^2 \
    && CI=true timeout 2400 npx tauri build --bundles deb ) \
    || { echo "KursorinAI: tauri build gagal/timeout."; rm -rf "$tmp"; return 1; }

  deb="$(ls "$src"/src-tauri/target/release/bundle/deb/*.deb 2>/dev/null | head -1)"
  if [ -z "$deb" ] || ! kursorai_deb_valid "$deb"; then
    echo "KursorinAI: hasil build .deb tidak ditemukan/tidak valid."
    rm -rf "$tmp"; return 1
  fi
  cp "$deb" "$tujuan" || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
  return 0
}

# pintu masuk: $1 = path tujuan .deb. rc 0 = .deb siap di tujuan.
ambil_kursorai_deb() {
  local tujuan="$1"
  if [ -n "$KURSORAI_SKIP" ]; then
    echo "::warning::KURSORAI_SKIP diisi, ISO dibangun tanpa KursorinAI."
    return 1
  fi
  if [ -n "$KURSORAI_DEB" ]; then
    if kursorai_deb_valid "$KURSORAI_DEB"; then
      echo "KursorinAI .deb dari KURSORAI_DEB: $KURSORAI_DEB"
      cp "$KURSORAI_DEB" "$tujuan" && return 0
    fi
    echo "::warning::KURSORAI_DEB=$KURSORAI_DEB tidak ada/tidak valid, coba fallback."
  fi
  if kursorai_dari_rilis "$tujuan"; then
    echo "KursorinAI .deb dari rilis github siap."
    return 0
  fi
  if kursorai_dari_sumber "$tujuan"; then
    echo "KursorinAI .deb hasil build sumber siap."
    return 0
  fi
  echo "::warning::KursorinAI gagal didapat (rilis + build sumber), ISO dibangun tanpa KursorinAI."
  rm -f "$tujuan"
  return 1
}
# --- kursorai: selesai -----------------------------------------------------

if [ "$(id -u)" -ne 0 ]; then
  echo "build-iso.sh butuh root (debootstrap + mount). pakai sudo." >&2
  exit 1
fi

echo "== ArusinOS $VERSION, basis ubuntu $SUITE =="
rm -rf "$WORK"
mkdir -p "$CHROOT" "$ISOTREE/casper" "$ISOTREE/boot/grub" "$ISOTREE/.disk"

# --- 1. basis minimal -------------------------------------------------------
debootstrap --variant=minbase --components=main,universe,multiverse \
  "$SUITE" "$CHROOT" "$MIRROR"

# --- 2. overlay branding + config (sebelum paket, biar pin snapd berlaku) --
cp -a "$ROOT/config/overlay/." "$CHROOT/"
# sisa nama lama SihOS/ArusOS di repo (snapshot push tidak bisa menghapus
# file, jadi file lama tetap ikut ke-clone di CI). Hapus semua path
# bernama sihos/arusos yang bukan arusinos, termasuk entri installer
# "instal sihos" yang ketahuan di tes build 17.
find "$CHROOT" -depth \( -iname '*sihos*' -o -iname '*arusos*' \) \
  ! -iname '*arusinos*' -exec rm -rf {} + 2>/dev/null || true

# wallpaper + logo prosedural (png stdlib, tanpa PIL, tanpa biner di repo)
python3 "$ROOT/scripts/make-wallpaper.py" \
  "$CHROOT/usr/share/backgrounds/arusinos/wallpaper.png"
mkdir -p "$CHROOT/etc/calamares/branding/arusinos"
python3 "$ROOT/scripts/make-icon.py" \
  "$CHROOT/etc/calamares/branding/arusinos/logo.png"
cp "$CHROOT/etc/calamares/branding/arusinos/logo.png" \
  "$CHROOT/etc/calamares/branding/arusinos/welcome.png"
# logo plymouth (tema script memuat logo.png dari folder temanya)
mkdir -p "$CHROOT/usr/share/plymouth/themes/arusinos"
cp "$CHROOT/etc/calamares/branding/arusinos/logo.png" \
  "$CHROOT/usr/share/plymouth/themes/arusinos/logo.png"

# Arus .deb kalau ada dari CI; kalau nggak ada, ISO tetap jadi dan
# launcher arusinos-install-arus menjelaskan statusnya (jujur, bukan diam).
if [ -n "$ARUS_DEB" ] && [ -f "$ARUS_DEB" ]; then
  echo "Arus .deb ditemukan: $ARUS_DEB"
  cp "$ARUS_DEB" "$CHROOT/tmp/arus.deb"
else
  echo "PERINGATAN: Arus .deb tidak ada, ISO dibangun tanpa Arus."
fi
if [ -n "$WELCOME_DEB" ] && [ -f "$WELCOME_DEB" ]; then
  echo "ArusinOS Welcome .deb ditemukan: $WELCOME_DEB"
  cp "$WELCOME_DEB" "$CHROOT/tmp/arusinos-welcome.deb"
else
  echo "PERINGATAN: ArusinOS Welcome .deb tidak ada, ISO dibangun tanpanya."
fi
# KursorinAI: env -> unduh rilis -> build sumber, semua non-fatal
# (lihat ambil_kursorai_deb di atas). Gagal = ISO tetap jadi tanpanya,
# dan chroot-setup membuang launcher overlay-nya biar tidak ada ikon mati.
if ambil_kursorai_deb "$CHROOT/tmp/kursorai.deb"; then
  echo "KursorinAI .deb siap dibundel: $(du -h "$CHROOT/tmp/kursorai.deb" | cut -f1)"
else
  echo "PERINGATAN: KursorinAI tidak terbundel di ISO ini."
fi

# --- 3. pasang paket di dalam chroot ---------------------------------------
cp "$ROOT/build/packages.txt" "$CHROOT/tmp/packages.txt"
cp "$ROOT/build/chroot-setup.sh" "$CHROOT/tmp/chroot-setup.sh"
chmod +x "$CHROOT/tmp/chroot-setup.sh"

mount --bind /dev "$CHROOT/dev"
mount --bind /dev/pts "$CHROOT/dev/pts"
mount -t proc proc "$CHROOT/proc"
mount -t sysfs sysfs "$CHROOT/sys"
mkdir -p "$CHROOT/run"
mount -t tmpfs tmpfs "$CHROOT/run"
cleanup_mounts() {
  umount -lf "$CHROOT/run" "$CHROOT/dev/pts" "$CHROOT/dev" "$CHROOT/proc" "$CHROOT/sys" 2>/dev/null || true
}
trap cleanup_mounts EXIT

chroot "$CHROOT" /tmp/chroot-setup.sh "$SUITE"
cleanup_mounts
trap - EXIT

# --- 4. kernel + initrd ke pohon iso ---------------------------------------
cp "$CHROOT"/boot/vmlinuz-* "$ISOTREE/casper/vmlinuz"
cp "$CHROOT"/boot/initrd.img-* "$ISOTREE/casper/initrd"

# --- 5. squashfs ------------------------------------------------------------
# xz + kamus besar: lambat, tapi iso kecil. itu trade-off yang disengaja.
mksquashfs "$CHROOT" "$ISOTREE/casper/filesystem.squashfs" \
  -comp xz -Xdict-size 100% -b 1M -noappend -wildcards \
  -e 'tmp/*' 'var/cache/apt/archives/*.deb' 'root/.cache/*'
printf '%s' "$(du -sx --block-size=1 "$CHROOT" | cut -f1)" \
  > "$ISOTREE/casper/filesystem.size"

# --- 6. grub + metadata -----------------------------------------------------
cat > "$ISOTREE/boot/grub/grub.cfg" <<'GRUB'
set timeout=10
set default=0
set menu_color_normal=white/black
set menu_color_highlight=black/cyan
insmod part_gpt
insmod part_msdos
insmod fat
insmod iso9660
search --set=root --file /casper/filesystem.squashfs

menuentry "ArusinOS. - coba tanpa install" {
    linux /casper/vmlinuz boot=casper quiet splash ---
    initrd /casper/initrd
}
menuentry "ArusinOS. - safe graphics / mode aman (nomodeset, buat nvidia lama)" {
    linux /casper/vmlinuz boot=casper nomodeset ---
    initrd /casper/initrd
}
menuentry "ArusinOS. - cek memori" {
    linux16 /boot/memtest86+.bin
}
GRUB
# memtest opsional, jangan gagalkan build kalau nggak ada
cp "$CHROOT/boot/memtest86+.bin" "$ISOTREE/boot/" 2>/dev/null || true

cat > "$ISOTREE/.disk/info" <<EOF
ArusinOS $VERSION "Sungai" - Release amd64
EOF
touch "$ISOTREE/.disk/base_installable"

# --- 7. iso hybrid ----------------------------------------------------------
ISO="$WORK/arusinos-$VERSION-amd64.iso"
grub-mkrescue -o "$ISO" "$ISOTREE" -- -volid "ARUSINOS_$VERSION"
( cd "$WORK" && sha256sum "$(basename "$ISO")" > "$(basename "$ISO").sha256" )

echo "== beres =="
ls -lh "$ISO" "$ISO.sha256"
echo "ukuran iso: $(du -h "$ISO" | cut -f1) (target < 2 GB buat asset rilis)"
