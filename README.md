# Inventaris Pro — APK (Flutter WebView wrapper)

APK untuk https://inventoryopname.infinityfree.me/ — dibuat 3 Des 2026 atas
permintaan user ("Buatkan apk versi mu").

## Apa ini

Aplikasi Android yang memuat situs Inventaris Pro apa adanya di WebView:
login (USERNAME + PASSWORD), daftar akun, reset password, dan semua fitur
setelah login (dashboard / opname / sinkron Google Sheet) jalan lewat akun
pengguna sendiri — data & login tersimpan di situsnya, bukan di APK.

Yang dicek dari situs (browser, 3 Des 10:23–10:24 WIB, tanpa login):
- Judul: "Inventaris Pro - Login & Cloud GSheet", heading "Login Inventaris Pro"
- Login / daftar / reset adalah toggle JavaScript di SATU halaman yang sama
  (URL `?i=2` -> `?i=3` adalah cookie challenge InfinityFree)
- Latar navy gelap #0F172A, tombol indigo; logo hanya ikon CSS (kotak),
  tidak ada file gambar
- Fitur setelah login BELUM terverifikasi (butuh akun) — APK ini tidak
  mengubah/meniru fitur itu, hanya menampilkan situs aslinya

## APK v1.0.0+1 (3 Des 2026)

- Package: `com.danryu.inventory_opname` (baru — tidak menimpa aplikasi lain)
- Ukuran: 43.762.865 byte, SHA256
  `de1ea51df7255e8324a21cd7b544e226a8b0bab13b478d0f12b6bfd9dee0caa8`
- Izin INTERNET ada di main manifest (wajib — tanpa ini WebView gagal
  resolve DNS). Signing release, sidik jari SHA-256 sertifikat:
  `831445072d6d6aa97e90d4a4141141fb4db3906530c77b4c0d95e69706e653e0`
- Fitur APK: WebView JavaScript penuh + cookie persisten (wajib lolos
  challenge InfinityFree), tombol back mundur di riwayat web dulu, tombol
  Beranda / Muat ulang / Buka di browser, layar offline + Coba Lagi.

## APK v1.0.0+2 (3 Des 2026) — perbaikan unduhan

- Package sama `com.danryu.inventory_opname`, versionCode 2 — menimpa v+1
  tanpa uninstall (tanda tangan sama, sidik jari `83144507…53e0`).
- Ukuran: 45.091.615 byte, SHA256
  `f27f4cb29fd3c38eb3cbe381e5be09c054f7cc1abd9ad53d4b18e600ac1ee492`
- Masalah user 3 Des ~11:16 WIB: "tidak bisa download data nya" — tombol
  Export ke Excel / Download Template Excel ditekan tidak terjadi apa-apa.
  Penyebab: web memakai SheetJS (XLSX.writeFile) lewat Blob URL, dan
  Android WebView tidak menjalankan unduhan blob. Perbaikan: hook
  JavaScript menangkap klik unduhan blob, membaca isinya, mengirim ke
  Flutter lewat channel InventarisDownload; Flutter menyimpan file lalu
  membuka lembar berbagi supaya pengguna memilih tempat menyimpan
  (Downloads / Drive / WA). Dikonfirmasi user 3 Des ~12:51 WIB: Export
  Excel sudah bisa di HP-nya.
- Build sempat gagal 2x karena daemon Gradle 8.7 lain mengunci journal-1
  (dimatikan dulu dengan `gradle --stop`, seperti sebelumnya).

## APK v1.0.0+3 (3 Des 2026) — perbaikan Import, PDF, WhatsApp

- Package sama `com.danryu.inventory_opname`, versionCode 3 — menimpa v+2
  tanpa uninstall (tanda tangan sama, sidik jari `83144507…53e0`).
- Ukuran: 50.869.755 byte, SHA256
  `09921c39899f979bfd4187856ef015550a7533dba84f2941fd2e09ac5b9fdf3b`
- Laporan user 3 Des ~12:51 WIB: Export Excel sudah bisa, tapi Import,
  Download PDF, dan Kirim WhatsApp tidak bisa. Penyebab ketiganya dibaca
  dari kode web: (1) Import — input file tersembunyi ditekan programatik,
  pemilih file WebView tidak terbuka; perbaikan: pemilih file native
  (`file_picker`) lalu file diumpankan ke `importExcel()` web.
  (2) Cetak/PDF — `window.print()` dan `window.open()+print()` tidak jalan
  di WebView; perbaikan: data laporan (filter sama seperti Export Excel)
  dan gambar QR dikirim sebagai JSON, PDF dibuat di Flutter
  (package `pdf`, bukan `printing` — printing 5.15.1 mendeklarasikan
  AGP 7.3.0 yang tidak cocok dengan Gradle 9.5) lalu dibagikan.
  (3) WhatsApp — `window.open(api.whatsapp.com/send, '_blank')` tidak
  didukung WebView; perbaikan: tautan dibuka di luar aplikasi
  (`url_launcher`) + NavigationDelegate sebagai jaring pengaman.
- Belum terkonfirmasi di HP user — menunggu user coba ketiga tombol di
  HP-nya (Import, Cetak Report, Kirim ke WA).
- Build sempat gagal 2x: kunci journal Gradle dipegang daemon 8.7
  menganggur (dihentikan via `gradle --stop`) + CA egress berputar lagi
  (A8:37:E5:7E…, import ulang ke cacerts jdk17 + matikan semua daemon
  Gradle). Repo GitHub: https://github.com/danryu655-ship-it/inventaris-pro-apk

## APK v1.0.0+4 (3 Des 2026) — ukuran ramping (split per prosesor)

- Isi sama persis dengan v+3, hanya build `--split-per-abi`: arm64
  17.734.260 byte (SHA256 `74b69113…71df64`, versionCode 2004),
  armeabi-v7a 15,6 MB (1004), x86_64 19,0 MB (4004). Tanda tangan sama.
- Penyebab 51 MB di v+3: APK gemuk berisi mesin Flutter + kode Dart
  untuk 3 ABI sekaligus (libflutter.so 11,3+8,5+12,5 MB; libapp.so
  5,4+5,6+6,3 MB).

## APK v1.0.0+5 (3 Des 2026) — perbaikan akar masalah PDF

- Laporan user 3 Des ~13:45 WIB: WhatsApp sudah bisa, PDF belum bisa.
  Akar masalah: DUA regex literal JS di hook (`/src="(data:image\/…)/`
  dan `/<b>([^<]*)<\/b>/`) — escape `\/` di dalam string Dart DIHAPUS
  Dart, sehingga JS yang sampai ke HP menjadi regex tidak valid
  (`/src="(data:image/: Unterminated group`) dan SELURUH hook mati
  diam-diam di v+3/v+4 (PDF + Import + Export mati; WhatsApp selamat
  hanya berkat NavigationDelegate). Terbukti: skrip lama gagal
  `node --check`, skrip baru lolos.
- Perbaikan: regex ditulis `new RegExp('...')` (tanpa `/` pembatas);
  hook dipindah ke konstanta top-level `kInventarisWebHook` + test baru
  `hook JavaScript valid menurut node --check` supaya kesalahan ini
  tertangkap sebelum build. Ukuran sama seperti v+4 (arm64 17,7 MB,
  SHA256 `5ef2d9b3…e1c5ac3`, versionCode 2005).
- Dikonfirmasi user 3 Des ~19:17 WIB: PDF sudah bisa di v+5. (Status
  Export + Import di v+5 belum dikonfirmasi terpisah.)

## Build ulang

```sh
source ~/.bashrc
export GRADLE_USER_HOME=~/workspace/gradle-home
export JAVA_TOOL_OPTIONS=-Djava.net.preferIPv4Stack=true
cd ~/workspace/inventory-opname-flutter
flutter build apk --release
```

Keystore release tetap: `~/workspace/keystore/inventoryopname-release.keystore`
(alias `inventoryopname`, password di
`~/workspace/keystore/inventoryopname-release.pass`, mode 600).
`android/key.properties` menunjuk ke keystore itu. JANGAN buat keystore
baru — tanda tangan harus sama supaya update APK bisa dipasang menimpa
versi lama.

## Pelajaran build 3 Des 2026 (masalah lingkungan, bukan kode)

1. CA egress di `jdk17/lib/security/cacerts` kedaluwarsa/berputar — sidik
   jarinya beda dari `/usr/local/share/ca-certificates/hatch-egress-ca.crt`.
   Perbaikan: hapus alias `hatch-egress-ca` lalu import ulang file CA
   terbaru; lalu matikan daemon Gradle lama supaya daemon baru memuat
   cacerts yang sudah diperbaiki. Gejala: Gradle gagal unduh
   `androidx.webkit:webkit:1.15.0` dengan `PKIX path validation failed /
   signature check failed`, padahal `curl` ke dl.google.com sukses (200).
2. `proxyPassword` di `~/workspace/gradle-home/gradle.properties` ikut
   berputar tiap sesi — refresh dari nilai `https_proxy` di env DALAM
   perintah yang sama sebelum build.
3. Daemon Gradle 8.7 yang menganggur (PID 4885, sejak 09:01) mengunci
   `gradle-home/caches/journal-1` dan menggagalkan build — dimatikan
   dengan `gradle --stop` sebelum build ulang.
