# catatan teknis ArusinOS

## kenapa debootstrap + casper, bukan live-build

live-build di ubuntu dukungannya setengah hati buat basis ubuntu.
debootstrap minimal + casper (live boot resmi ubuntu) + squashfs +
grub-mkrescue itu jalur yang jelas: kita kontrol persis paket apa yang
masuk, iso hybrid uefi+bios dari grub-mkrescue.

## kenapa calamares, bukan ubiquity

ubiquity terikat erat ke installer ubuntu dan susah diracik ulang.
calamares dipakai lubuntu/kubuntu, ada di arsip ubuntu (universe),
konfigurasinya file yaml biasa di /etc/calamares. itu yang realistis
buat distro turunan kecil.

## kenapa xfce

target ram minimum 2 gb (keputusan alvino). xfce nyaman di situ dan
jauh lebih ringan dari gnome. openbox sempat dipertimbangkan waktu
targetnya 512 mb, ditinggalkan karena 2 gb cukup buat desktop beneran.

## rust di mana

fondasi ubuntu: kernel, systemd, apt. rust di aplikasi bawaan:
ArusinOS Welcome dan Arusin Browser, dua-duanya tauri di atas webkit2gtk.
bukan kernel rust, tidak diklaim begitu.

## yang belum terbukti

- iso boot beneran di pc asli (uefi + bios lama)
- installer calamares selesai sampai reboot
- arus .deb linux compile + jalan (api extension di-guard windows)
- welcome .deb compile + autostart di sesi live
- idle ram xfce di racikan ini
- ukuran iso final di bawah 2 gb

semua itu dibuktikan run ci pertama + tes alvino di pc asli, bukan
oleh dokumen ini.
