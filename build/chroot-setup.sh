#!/usr/bin/env bash
# Jalan DI DALAM chroot. Jangan dijalankan di host.
set -euo pipefail
trap 'echo "::error::chroot-setup gagal di baris $LINENO: $BASH_COMMAND"' ERR
SUITE="${1:-noble}"
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a
# jangan start service di dalam chroot (postinst lightdm/dbus bisa gagal)
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
chmod +x /usr/sbin/policy-rc.d
# skrip overlay harus bisa dieksekusi (snapshot push tidak selalu
# mempertahankan bit executable)
chmod +x /usr/local/bin/arusinos-wallpaper-default \
         /usr/local/bin/arusinos-install-arus 2>/dev/null || true

cat > /etc/apt/sources.list <<EOF
deb http://archive.ubuntu.com/ubuntu $SUITE main universe multiverse
deb http://archive.ubuntu.com/ubuntu $SUITE-updates main universe multiverse
deb http://archive.ubuntu.com/ubuntu $SUITE-security main universe multiverse
EOF

# hemat ruang: jangan simpan dokumentasi/man/locale non-id/en
cat > /etc/dpkg/dpkg.cfg.d/01-arusinos-nodoc <<'EOF'
path-exclude=/usr/share/doc/*
path-include=/usr/share/doc/*/copyright
path-exclude=/usr/share/man/*
path-exclude=/usr/share/info/*
EOF

apt-get update -o Acquire::Retries=5
PKGS=""
for p in $(grep -v '^#' /tmp/packages.txt | grep -v '^$'); do
  if apt-cache show "$p" >/dev/null 2>&1; then
    PKGS="$PKGS $p"
  else
    echo "::warning::paket $p tidak ada di $SUITE, dilewati"
  fi
done
# dbus/systemd butuh machine-id + /run yang hidup di chroot
mkdir -p /run/dbus /var/lib/dbus
[ -s /etc/machine-id ] || dbus-uuidgen > /etc/machine-id 2>/dev/null || \
  head -c16 /dev/urandom | od -An -tx1 | tr -d ' \n' > /etc/machine-id
cp /etc/machine-id /var/lib/dbus/machine-id 2>/dev/null || true

# Pasang bertahap: fondasi dulu (systemd/dbus/glib), configure sampai
# bersih, baru sisanya. Satu postinst gagal tidak membunuh semuanya:
# dpkg --configure -a + apt --fix-broken diulang sampai bersih.
: > /tmp/apt-install.log
konfigurasi_bersih() {
  for i in 1 2 3 4 5; do
    dpkg --force-confdef --force-confold --configure -a >>/tmp/apt-install.log 2>&1 && return 0
    apt-get install -y -f --no-install-recommends \
      -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
      >>/tmp/apt-install.log 2>&1 || true
  done
  dpkg --force-confdef --force-confold --configure -a >>/tmp/apt-install.log 2>&1
}
pasang() {
  # shellcheck disable=SC2086
  apt-get install -y --no-install-recommends \
    -o Acquire::Retries=5 -o Acquire::http::Timeout=60 \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@" \
    >>/tmp/apt-install.log 2>&1
}
if ! pasang systemd systemd-sysv dbus udev libglib2.0-0t64 \
     ca-certificates locales; then
  konfigurasi_bersih || true
fi
konfigurasi_bersih || true
# shellcheck disable=SC2086
if ! pasang $PKGS; then
  konfigurasi_bersih || true
  # shellcheck disable=SC2086
  pasang --fix-missing $PKGS || true
  konfigurasi_bersih || true
fi
if ! konfigurasi_bersih; then
  grep -m1 -B15 -A5 -E '^dpkg: error' /tmp/apt-install.log \
    | while IFS= read -r baris; do echo "::error::apt: $baris"; done
  dpkg -l | grep -E '^[^i][^i] ' | head -20 \
    | while IFS= read -r baris; do echo "::error::belum terkonfigurasi: $baris"; done
  tail -30 /tmp/apt-install.log
  exit 100
fi
tail -5 /tmp/apt-install.log
rm -f /usr/sbin/policy-rc.d

# ArusinOS Welcome dari .deb CI kalau ada
if [ -f /tmp/arusinos-welcome.deb ]; then
  apt-get install -y --no-install-recommends -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold /tmp/arusinos-welcome.deb || \
    echo "PERINGATAN: install ArusinOS Welcome gagal, lanjut tanpanya"
  rm -f /tmp/arusinos-welcome.deb
fi

# Arus dari .deb CI kalau ada
if [ -f /tmp/arus.deb ]; then
  apt-get install -y --no-install-recommends -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold /tmp/arus.deb || \
    echo "PERINGATAN: install Arus .deb gagal, lanjut tanpa Arus"
  rm -f /tmp/arus.deb
fi

# KursorinAI dari .deb hasil fallback build-iso.sh kalau ada (non-fatal,
# pola sama seperti Arus/Welcome)
if [ -f /tmp/kursorai.deb ]; then
  apt-get install -y --no-install-recommends -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold /tmp/kursorai.deb || \
    echo "PERINGATAN: install KursorinAI .deb gagal, lanjut tanpa KursorinAI"
  rm -f /tmp/kursorai.deb
fi

# launcher KursorinAI dari overlay cuma dipertahankan kalau binary-nya
# benar-benar terpasang dan .deb-nya tidak membawa entri desktop sendiri
# (kalau bawa, entri overlay dibuang biar tidak dobel di menu).
if command -v kursorai >/dev/null 2>&1; then
  for f in /usr/share/applications/*.desktop; do
    [ "$f" = /usr/share/applications/kursorai.desktop ] && continue
    if grep -qi '^Exec=.*kursorai' "$f" 2>/dev/null; then
      rm -f /usr/share/applications/kursorai.desktop
      echo "KursorinAI: entri desktop bawaan .deb dipakai, entri overlay dibuang."
      break
    fi
  done
else
  rm -f /usr/share/applications/kursorai.desktop
  echo "PERINGATAN: binary kursorai tidak ada, launcher overlay dibuang."
fi

# locale + zona waktu default indonesia
locale-gen id_ID.UTF-8 en_US.UTF-8 ms_MY.UTF-8 || true
update-locale LANG=id_ID.UTF-8 LANGUAGE=id_ID:id:en_US:en || true
# keyboard us + id, ganti layout alt+shift
cat > /etc/default/keyboard <<'KB'
XKBMODEL="pc105"
XKBLAYOUT="us,id"
XKBVARIANT=","
XKBOPTIONS="grp:alt_shift_toggle"
BACKSPACE="guess"
KB
ln -sf /usr/share/zoneinfo/Asia/Jakarta /etc/localtime

# layanan: networkmanager + lightdm + ntp + dns nyala, yang berat mati
systemctl enable NetworkManager lightdm systemd-timesyncd \
  systemd-resolved 2>/dev/null || true
systemctl disable apt-daily.timer apt-daily-upgrade.timer \
  man-db.timer 2>/dev/null || true

# plymouth tema arusinos, bukan ubuntu. Di Ubuntu tema yang masuk
# initramfs dipilih hook plymouth dari update-alternatives
# default.plymouth, BUKAN dari Theme= di plymouthd.conf dan bukan
# plymouth-set-default-theme (perintah itu tidak ada di paket Ubuntu).
# Build 27 terbukti: plymouthd.conf sudah Theme=arusinos, tapi
# default.plymouth masih menunjuk bgrt, jadi initrd cuma membawa
# bgrt/spinner + watermark logo ubuntu dan tema arusinos tidak masuk
# sama sekali. Daftarkan arusinos sebagai alternative prioritas
# tertinggi lalu kunci pilihannya.
rm -rf /usr/share/plymouth/themes/ubuntu-logo \
  /usr/share/plymouth/themes/ubuntu-text
rm -f /usr/share/plymouth/ubuntu-logo.png \
  /usr/share/plymouth/themes/spinner/watermark.png
mkdir -p /etc/plymouth
printf '[Daemon]\nTheme=arusinos\nShowDelay=0\nDeviceTimeout=8\n' \
  > /etc/plymouth/plymouthd.conf
update-alternatives --install \
  /usr/share/plymouth/themes/default.plymouth default.plymouth \
  /usr/share/plymouth/themes/arusinos/arusinos.plymouth 200
update-alternatives --set default.plymouth \
  /usr/share/plymouth/themes/arusinos/arusinos.plymouth
grep -q '^Theme=arusinos' /etc/plymouth/plymouthd.conf || \
  echo "::warning::plymouth theme bukan arusinos"
update-alternatives --query default.plymouth | \
  grep -q '^Value: /usr/share/plymouth/themes/arusinos/arusinos.plymouth' || \
  echo "::warning::default.plymouth bukan arusinos"
# font Inter buat teks tema script: hook plymouth cuma menyalin font
# ubuntu ke initrd, jadi salin Inter-Bold sendiri. Nama hook diawali
# "arusinos" biar jalan sebelum hook plymouth yang menjalankan fc-cache.
mkdir -p /etc/initramfs-tools/hooks
cat > /etc/initramfs-tools/hooks/arusinos-plymouth <<'HOOK'
#!/bin/sh
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in
  prereqs) prereqs; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions
if [ -f /usr/share/fonts/opentype/inter/Inter-Bold.otf ]; then
  mkdir -p "${DESTDIR}/usr/share/fonts/opentype/inter"
  cp /usr/share/fonts/opentype/inter/Inter-Bold.otf \
    "${DESTDIR}/usr/share/fonts/opentype/inter/"
fi
HOOK
chmod +x /etc/initramfs-tools/hooks/arusinos-plymouth

# sisa entri nama lama dari paket/overlay lama: instal sihos dkk dibuang,
# entri calamares generik juga (yang resmi arusinos-install.desktop)
find /usr/share/applications /etc/xdg/autostart -maxdepth 1 \
  \( -iname '*sihos*' -o -iname '*arusos*' \) ! -iname '*arusinos*' \
  -delete 2>/dev/null || true
rm -f /usr/share/applications/calamares.desktop

# dns bersih: /etc/resolv.conf di chroot itu salinan mesin build github
# (search internal.cloudapp.net, ketahuan di tes build 17). Ganti symlink
# ke stub systemd-resolved, dns aslinya dari networkmanager/dhcp.
rm -f /etc/resolv.conf
ln -s /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

# initramfs harus tahu casper + plymouth
update-initramfs -u -k all

# bersih-bersih biar squashfs kecil
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/packages.txt /tmp/chroot-setup.sh
