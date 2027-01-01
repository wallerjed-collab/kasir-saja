# AGENTS.md — Panduan Kerja Agen untuk Proyek "Kasir Mikro"

> **Kondisi aktual (1 Januari 2027).** Bagian ini menggantikan isi lama yang bertentangan: skema database versi 13 dengan 7 tabel (`customers`, `transactions`, `presets`, `change_log`, `invoice_seq`, `cash_entries`, `custom_modes`); 11 mode usaha dan mode kustom; 4 bahasa; dependency mengikuti `pubspec.yaml`; batas ukuran APK 80 MB.

File ini adalah kontrak kerja untuk semua agen AI (dan developer manusia) yang mengubah repositori ini.
Baca bersama **SPEC.md**: SPEC.md = spesifikasi teknis (sumber kebenaran), AGENTS.md = aturan proses. Jika keduanya bertentangan soal struktur/skema/dependency, SPEC.md yang menang; soal cara kerja, file ini yang menang.

## 1. Ringkasan Proyek

**Kasir Mikro** = aplikasi kasir **Android offline** berbasis **Flutter (Dart)** + **SQLite (sqflite)** untuk usaha rumahan, dengan 3 mode usaha:

1. **Galon/Gas** (`galon`) — jual air galon & gas, setor/retur tabung.
2. **Laundry Kiloan** (`laundry`) — harga per kilogram.
3. **Katering Harian** (`katering`) — harga per porsi / paket harian.

Prinsip utama: **100% offline, satu perangkat, tanpa login, tanpa server, tanpa internet.**

## 2. Aturan Non-negotiable

1. **Offline-first.** Dilarang menambah dependency jaringan (http, dio, firebase, dll.). Satu-satunya keluar ke jaringan yang diizinkan: `url_launcher` untuk membuka link WhatsApp (`wa.me`) dari `utils/wa_helper.dart`.
2. **Dependency runtime hanya 4**: `sqflite`, `path`, `url_launcher`, `intl`. Menambah yang lain (termasuk state-management seperti provider/riverpod) = wajib persetujuan pemilik dulu.
3. **Skema database = 3 tabel** (`customers`, `transactions`, `presets`) persis SPEC.md §3. Perubahan skema wajib: update SPEC.md + naikkan `databaseVersion` + tulis migrasi `onUpgrade`.
4. **Uang selalu INTEGER Rupiah** (`15000` = Rp 15.000). Dilarang `double`/`REAL`/String untuk uang di DB dan model. Format tampilan uang hanya di lapisan UI via `intl`.
5. **Mode usaha** hanya `galon | laundry | katering`. Semua query data wajib difilter per mode aktif; data tidak boleh bocor antar-mode.
6. **Bahasa**: identifier & komentar kode bahasa Inggris; teks UI bahasa Indonesia.

## 3. Pembagian Folder & Tanggung Jawab

| Folder | Boleh | Dilarang |
|---|---|---|
| `lib/models/` | Class Dart murni, `fromMap`/`toMap`, enum | Akses DB, widget, logika bisnis berat |
| `lib/db/` | SQL, CRUD, migrasi, agregasi (rekap harian) | Widget, navigasi |
| `lib/screens/` | Widget UI, form, validasi input ringan | SQL langsung, akses file/URL |
| `lib/utils/` | Helper murni (format uang/tanggal, konstanta, `wa_helper`) | State aplikasi, side effect lain |

Arah dependensi: `screens → db → models`; `screens/utils → models`. Tanpa import melingkar.

## 4. Konvensi Kode

- `flutter analyze` harus **0 issue** (pakai `flutter_lints` dari `analysis_options.yaml`).
- File: `snake_case.dart`; class: `PascalCase`; variabel/fungsi: `camelCase`.
- Model: `factory X.fromMap(Map<String, dynamic>)` dan `Map<String, dynamic> toMap()`.
- Semua akses DB `async`/`await`; koneksi dibuka hanya lewat `DatabaseHelper` (singleton), jangan `openDatabase` tersebar.
- Nama tabel & kolom: `snake_case`, sama persis dengan SPEC.md §3.
- Tanggal disimpan TEXT `yyyy-MM-dd HH:mm:ss` waktu lokal; tampil via `DateFormat` locale `id_ID`.
- Navigasi memakai named routes yang didefinisikan di `main.dart` (pola draf: `Navigator.pushNamed(context, '/home')`).
- Operasi yang mengubah dua hal (insert transaksi + update utang/saldo tabung) wajib satu `db.transaction(...)`.

## 5. Perintah

```bash
flutter pub get          # instal dependensi
flutter analyze          # wajib 0 issue sebelum menyatakan selesai
flutter test             # unit test DAO & utils
flutter run              # jalankan di perangkat/emulator Android
flutter build apk        # build rilis
```

## 6. Definisi Selesai (Definition of Done)

Fitur dianggap selesai bila:

- [ ] Konsisten dengan SPEC.md (struktur folder, 3 tabel, 4 dependency).
- [ ] `flutter analyze` 0 issue dan `flutter test` hijau.
- [ ] Uang bertipe INTEGER di DB dan model; tidak ada input uang berdesimal.
- [ ] Filter mode benar (data galon tidak muncul di mode laundry, dll.).
- [ ] UI berbahasa Indonesia; error ditampilkan via SnackBar/Dialog, bukan crash.
- [ ] Tidak ada dependency baru tanpa persetujuan pemilik.

## 7. Wajib Ditanyakan ke Pemilik (Jangan Diputuskan Sendiri)

- Perubahan skema: tabel/kolom/index baru atau perubahan tipe.
- Penambahan dependency apa pun.
- Perubahan struktur folder atau renaming file mayor.
- Fitur di luar 3 mode (multi-kasir, sinkronisasi cloud, cetak struk Bluetooth, dll.).

## 8. Catatan Teknikal (Known Fixes pada Draf Lama)

Kode draf awal ada di folder `New folder/`. Saat migrasi ke struktur SPEC.md, perbaiki juga:

1. `wa_helper.dart`: `canLaunch`/`launch` sudah deprecated di `url_launcher` 6.x → gunakan `launchUrl(Uri.parse(url))`; encode pesan dengan `Uri.encodeComponent`; jangan `throw` string literal → pakai `Exception`.
2. `pubspec.yaml` draf lama: `sdk: ">=2.12.0 <3.0.0"` dan `intl: ^0.17.0` usang → ganti mengikuti SPEC.md §2.
3. `SPEC.md` draf lama (di `New folder/`) memakai `amount REAL` dan folder `services/api_service` → sudah digantikan SPEC.md di root; jangan implementasi dari draf itu.
4. `onboarding_mode_screen.dart` dan `due_list_screen.dart` belum menyimpan mode terpilih & belum menarik data — sambungkan ke `db/` dan state mode sesuai SPEC.md §4.