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
