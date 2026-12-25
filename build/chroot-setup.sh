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
path-exclude=/usr/share/locale/*
path-include=/usr/share/locale/id/*
path-include=/usr/share/locale/en/*
path-include=/usr/share/locale/ms/*
EOF

apt-get update
# Satu paket salah nama tidak boleh membunuh seluruh ISO: cek dulu,
# yang tidak ada di noble dilewati dengan peringatan jelas di log.
PKGS=""
for p in $(grep -v '^#' /tmp/packages.txt | grep -v '^$'); do
  if apt-cache show "$p" >/dev/null 2>&1; then
    PKGS="$PKGS $p"
  else
    echo "::warning::paket $p tidak ada di $SUITE, dilewati"
  fi
done
echo "paket dipasang:$PKGS"
# unduhan 1 GB lebih: retry fetch, sekali lagi dengan --fix-missing.
# kalau tetap gagal, baris E: apt dikeluarkan sebagai annotation error
# biar penyebabnya terbaca dari halaman Actions, bukan nebak.
pasang() {
  # shellcheck disable=SC2086
  apt-get install -y --no-install-recommends "$@" \
    -o Acquire::Retries=5 -o Acquire::http::Timeout=60 $PKGS \
    > /tmp/apt-install.log 2>&1
}
if ! pasang && ! pasang --fix-missing && \
   ! { dpkg --configure -a >>/tmp/apt-install.log 2>&1; pasang --fix-missing; }; then
  grep -m1 -B15 -A5 -E '^dpkg: error' /tmp/apt-install.log \
    | while IFS= read -r baris; do echo "::error::apt: $baris"; done
  tail -30 /tmp/apt-install.log
  exit 100
fi
tail -5 /tmp/apt-install.log
rm -f /usr/sbin/policy-rc.d

# ArusinOS Welcome dari .deb CI kalau ada
if [ -f /tmp/arusinos-welcome.deb ]; then
  apt-get install -y --no-install-recommends /tmp/arusinos-welcome.deb || \
    echo "PERINGATAN: install ArusinOS Welcome gagal, lanjut tanpanya"
  rm -f /tmp/arusinos-welcome.deb
fi

# Arus dari .deb CI kalau ada
if [ -f /tmp/arus.deb ]; then
  apt-get install -y --no-install-recommends /tmp/arus.deb || \
    echo "PERINGATAN: install Arus .deb gagal, lanjut tanpa Arus"
  rm -f /tmp/arus.deb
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

# layanan: networkmanager + lightdm nyala, yang berat-berat mati
systemctl enable NetworkManager lightdm 2>/dev/null || true
systemctl disable apt-daily.timer apt-daily-upgrade.timer \
  man-db.timer 2>/dev/null || true

# plymouth tema arusinos
plymouth-set-default-theme arusinos 2>/dev/null || \
  plymouth-set-default-theme spinner 2>/dev/null || true

# initramfs harus tahu casper + plymouth
update-initramfs -u -k all

# bersih-bersih biar squashfs kecil
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/packages.txt /tmp/chroot-setup.sh
