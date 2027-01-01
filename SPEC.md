# SPEC.md — Kasir Mikro

> **Kondisi aktual (1 Januari 2027).** Bagian ini menggantikan isi lama yang bertentangan: skema database versi 13 dengan 7 tabel (`customers`, `transactions`, `presets`, `change_log`, `invoice_seq`, `cash_entries`, `custom_modes`); 11 mode usaha dan mode kustom; 4 bahasa; dependency mengikuti `pubspec.yaml`; batas ukuran APK 80 MB.

**Kasir Mikro** adalah aplikasi kasir Android berbasis **Flutter (Dart)** + **SQLite (sqflite)** untuk usaha rumahan. Dokumen ini adalah spesifikasi teknis dan *single source of truth* untuk implementasi. Semua perubahan kode wajib konsisten dengan dokumen ini; aturan kerja agen/developer ada di `AGENTS.md`.

## Ringkasan Aplikasi

| Aspek | Keputusan |
|---|---|
| Nama | Kasir Mikro (`kasir_mikro`) |
| Platform | Android (minSdkVersion mengikuti default `flutter.minSdkVersion`) |
| Stack | Flutter (Dart) + sqflite (SQLite lokal) |
| Konektivitas | **100% offline** — tanpa server, tanpa login, tanpa internet |
| Pengguna | Satu kasir pada satu perangkat |

### Mode Usaha

Aplikasi memiliki 3 mode usaha. Mode aktif dipilih saat onboarding/pengaturan dan dipegang selama sesi; seluruh data terikat mode lewat kolom `mode`.

| Mode | Kode (`mode`) | Satuan utama | Contoh |
|---|---|---|---|
| Galon / Gas | `galon` | galon, tabung | Jual air galon isi ulang, gas 3 kg, setor/retur tabung galon |
| Laundry Kiloan | `laundry` | kg | Cuci kiloan reguler/ekspres, setrika per kg |
| Katering Harian | `katering` | porsi | Paket nasi + lauk harian, katering acara |

## 1. Struktur Folder Lengkap

```text
kasir-mikro/
├── android/                                # Konfigurasi build Android (hasil `flutter create`)
│   ├── app/
│   │   ├── build.gradle
│   │   └── src/main/AndroidManifest.xml    # Label aplikasi & izin
│   └── build.gradle
├── lib/
│   ├── main.dart                           # Entry point + definisi named routes
│   ├── models/
│   │   ├── business_mode.dart              # enum BusinessMode { galon, laundry, katering }
│   │   ├── customer.dart                   # class Customer (cermin tabel `customers`)
│   │   ├── transaction.dart                # class Transaction (cermin tabel `transactions`) — sudah ada di draf
│   │   └── preset.dart                     # class Preset (cermin tabel `presets`)
│   ├── db/
│   │   ├── database_helper.dart            # Buka DB, versi skema, migrasi, PRAGMA, seed preset
│   │   ├── customer_dao.dart               # CRUD pelanggan + update saldo tabung/utang
│   │   ├── transaction_dao.dart            # Insert/query transaksi + rekap harian
│   │   └── preset_dao.dart                 # CRUD preset + seed awal
│   ├── screens/
│   │   ├── onboarding_mode_screen.dart     # Pilih mode usaha — sudah ada di draf
│   │   ├── home_screen.dart                # Rekap hari ini + pintasan transaksi per mode (route '/home')
│   │   ├── add_transaction_screen.dart     # Input transaksi cepat untuk semua mode (tombol preset besar)
│   │   ├── customer_list_screen.dart       # Daftar pelanggan + pencarian
│   │   ├── customer_form_screen.dart       # Tambah/edit pelanggan
│   │   ├── due_list_screen.dart            # Daftar utang/piutang yang perlu ditagih — sudah ada di draf
│   │   ├── history_screen.dart             # Riwayat transaksi + filter (tanggal, mode, tipe)
│   │   ├── receipt_screen.dart             # Struk digital + kirim ke WhatsApp
│   │   └── settings_screen.dart            # Pengaturan usaha & kelola preset
│   └── utils/
│       ├── wa_helper.dart                  # Kirim pesan WhatsApp via wa.me — sudah ada di draf
│       ├── currency_formatter.dart         # formatRupiah(int) → "Rp 15.000"
│       ├── date_helper.dart                # Format tanggal/waktu Indonesia (intl, locale id_ID)
│       └── constants.dart                  # Nama tabel, string mode, satuan, route names
├── test/
│   ├── customer_dao_test.dart
│   ├── transaction_dao_test.dart
│   └── widget_test.dart
├── analysis_options.yaml                   # flutter_lints
├── pubspec.yaml
├── AGENTS.md                               # Aturan kerja untuk agen/developer
└── SPEC.md                                 # File ini
```

Aturan folder (rincian di `AGENTS.md` §3):

- `lib/models/` — class Dart murni (`fromMap`/`toMap` saja); tanpa akses DB, tanpa UI.
- `lib/db/` — seluruh SQL hidup di sini; tidak ada widget/navigasi.
- `lib/screens/` — hanya widget UI; tidak boleh ada SQL mentah.
- `lib/utils/` — helper murni tanpa side effect (kecuali `wa_helper.dart` yang memang Purpose-nya membuka URL).
- Arah dependensi internal: `screens → db → models`; `screens/utils → models`. Tanpa import melingkar.
- Navigasi memakai **named routes** yang didefinisikan di `main.dart` (contoh draf: `'/home'`), bukan `MaterialPageRoute` acak di setiap tombol.

> **Catatan draf:** kode awal berada di folder `New folder/` (`onboarding_mode_screen.dart`, `due_list_screen.dart`, `wa_helper.dart`, `pubspec.yaml` lama). Saat implementasi, pindahkan dan rapikan ke struktur di atas; jangan memelihara dua sumber. `pubspec.yaml` dan `SPEC.md` lama di sana sudah usang (sdk `<3.0.0`, uang `REAL`, folder `services/api_service`) — SPEC.md ini yang berlaku.

## 2. Dependensi (pubspec.yaml)

```yaml
name: kasir_mikro
description: Aplikasi kasir offline untuk usaha rumahan (galon/gas, laundry kiloan, katering harian).
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.3.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  sqflite: ^2.3.0        # Mesin database SQLite lokal
  path: ^1.9.0           # Path file DB (getDatabasesPath); transitive dari sqflite, dideklarasikan eksplisit
  url_launcher: ^6.3.0   # Membuka link share WhatsApp untuk struk & tagihan
  intl: ^0.19.0          # Format Rupiah & tanggal (locale id_ID)

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0

flutter:
  uses-material-design: true
```

Peran tiap dependency runtime:

| Package | Peran |
|---|---|
| `sqflite` | Penyimpanan SQLite: buka database, CRUD, transaksi DB, query rekap harian/bulanan. |
| `path` | Menyusun path file `.db`: `join(await getDatabasesPath(), 'kasir_mikro.db')`. |
| `url_launcher` | Kirim struk/tagihan ke WhatsApp pelanggan (`https://wa.me/<nomor>?text=<isi>`). Satu-satunya fitur yang menyentuh jaringan. |
| `intl` | `NumberFormat.currency` untuk Rupiah dan `DateFormat` locale `id_ID` untuk tanggal. |

Aturan:

- **Hanya 4 dependency runtime ini.** Menambah dependency lain wajib persetujuan pemilik (lihat `AGENTS.md` §2).
- Tidak ada library state-management (provider/riverpod/bloc) — pakai mekanisme bawaan Flutter (`setState`, callback, `InheritedWidget` bila perlu).
- Versi `intl` harus mengikuti pin Flutter SDK terpasang; sesuaikan bila `flutter pub get` konflik.
- Aplikasi wajib tetap berfungsi penuh tanpa koneksi internet.

## 3. Skema Database SQLite (3 Tabel)

### 3.1 Konvensi

- **Uang selalu `INTEGER`** dalam Rupiah utuh (contoh: `15000` = Rp 15.000). Tanpa desimal, tanpa string, tanpa `REAL`.
- **Waktu** disimpan sebagai `TEXT` format `yyyy-MM-dd HH:mm:ss` waktu lokal (default `datetime('now', 'localtime')`).
- **`mode`** dibatasi `galon | laundry | katering` lewat `CHECK` constraint.
- **Foreign key aktif** via `PRAGMA foreign_keys = ON` di `onConfigure`.
- Versi skema mulai **1**; setiap perubahan mengikuti aturan migrasi §3.7.

### 3.2 Tabel `customers`

```sql
CREATE TABLE customers (
  id                INTEGER PRIMARY KEY AUTOINCREMENT,
  name              TEXT    NOT NULL,
  phone             TEXT,
  address           TEXT,
  mode              TEXT    NOT NULL CHECK (mode IN ('galon', 'laundry', 'katering')),
  container_balance INTEGER NOT NULL DEFAULT 0,
  debt              INTEGER NOT NULL DEFAULT 0,
  note              TEXT,
  created_at        TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
  updated_at        TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);
```

| Kolom | Tipe | Deskripsi |
|---|---|---|
| `id` | INTEGER PK | Autoincrement |
| `name` | TEXT NOT NULL | Nama pelanggan |
| `phone` | TEXT | Nomor WhatsApp; dipakai kirim struk & tagihan |
| `address` | TEXT | Alamat pengiriman (umum di mode galon & katering) |
| `mode` | TEXT NOT NULL | Mode usaha pelanggan tersebut |
| `container_balance` | INTEGER DEFAULT 0 | Jumlah galon/tabung yang belum kembali (hanya relevan mode galon/gas) |
| `debt` | INTEGER DEFAULT 0 | Utang berjalan (Rupiah); bertambah saat `piutang`, berkurang saat `pelunasan` |
| `note` | TEXT | Catatan opsional |
| `created_at` / `updated_at` | TEXT NOT NULL | Waktu lokal; `updated_at` disegarkan tiap edit |

### 3.3 Tabel `transactions`

```sql
CREATE TABLE transactions (
  id             INTEGER PRIMARY KEY AUTOINCREMENT,
  customer_id    INTEGER REFERENCES customers(id) ON DELETE SET NULL,
  mode           TEXT    NOT NULL CHECK (mode IN ('galon', 'laundry', 'katering')),
  type           TEXT    NOT NULL CHECK (type IN ('penjualan', 'piutang', 'pelunasan', 'setor_tabung', 'retur_tabung')),
  item_name      TEXT    NOT NULL,
  quantity       REAL    NOT NULL DEFAULT 1,
  unit           TEXT    NOT NULL,
  unit_price     INTEGER NOT NULL,
  total_price    INTEGER NOT NULL,
  payment_method TEXT    CHECK (payment_method IN ('tunai', 'qris', 'transfer')),
  note           TEXT,
  created_at     TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);
```

| Kolom | Tipe | Deskripsi |
|---|---|---|
| `id` | INTEGER PK | Autoincrement |
| `customer_id` | INTEGER FK | `NULL` untuk penjualan tunai non-member; `ON DELETE SET NULL` agar riwayat tetap ada saat pelanggan dihapus |
| `mode` | TEXT NOT NULL | Mode transaksi |
| `type` | TEXT NOT NULL | Jenis transaksi (tabel di bawah) |
| `item_name` | TEXT NOT NULL | Nama barang/jasa (dari preset atau ketik manual) |
| `quantity` | REAL DEFAULT 1 | Jumlah; `REAL` agar laundry bisa 0,5 kg |
| `unit` | TEXT NOT NULL | `galon`, `tabung`, `kg`, `porsi`, `pcs` |
| `unit_price` | INTEGER NOT NULL | Harga per satuan (Rupiah) |
| `total_price` | INTEGER NOT NULL | `quantity × unit_price` (Rupiah) |
| `payment_method` | TEXT | `tunai` / `qris` / `transfer`; `NULL` untuk movement tabung |
| `note` | TEXT | Catatan opsional |
| `created_at` | TEXT NOT NULL | Waktu lokal |

Semantik `type` dan efek sampingnya terhadap baris `customers`:

| `type` | Arti | Efek ke `debt` | Efek ke `container_balance` |
|---|---|---|---|
| `penjualan` | Penjualan tunai lunas | — | — |
| `piutang` | Penjualan bon/kasal | `+ total_price` | — |
| `pelunasan` | Pelunasan utang pelanggan | `− total_price` | — |
| `setor_tabung` | Pelanggan setor galon/tabung | — | `+ quantity` |
| `retur_tabung` | Pelanggan ambil kembali galon/tabung | — | `− quantity` |

> Update `debt` / `container_balance` wajib dieksekusi **dalam satu `db.transaction(...)`** bersama insert baris `transactions`, agar data tidak pernah simpang.

### 3.4 Tabel `presets`

Preset = tombol cepat produk/harga agar kasir tidak mengetik ulang.

```sql
CREATE TABLE presets (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  mode        TEXT    NOT NULL CHECK (mode IN ('galon', 'laundry', 'katering')),
  name        TEXT    NOT NULL,
  item_name   TEXT    NOT NULL,
  unit        TEXT    NOT NULL,
  unit_price  INTEGER NOT NULL,
  default_qty REAL    NOT NULL DEFAULT 1,
  is_active   INTEGER NOT NULL DEFAULT 1,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  created_at  TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);
```

| Kolom | Tipe | Deskripsi |
|---|---|---|
| `id` | INTEGER PK | Autoincrement |
| `mode` | TEXT NOT NULL | Preset milik mode mana |
| `name` | TEXT NOT NULL | Nama tombol yang tampil (contoh: "Aqua 19L Isi Ulang") |
| `item_name` | TEXT NOT NULL | Nama item yang dicatat ke `transactions.item_name` |
| `unit` | TEXT NOT NULL | Satuan (`galon`, `tabung`, `kg`, `porsi`, `pcs`) |
| `unit_price` | INTEGER NOT NULL | Harga per satuan (Rupiah) |
| `default_qty` | REAL DEFAULT 1 | Jumlah default saat tombol ditekan |
| `is_active` | INTEGER DEFAULT 1 | `0` = disembunyikan (soft delete; riwayat lama tetap aman) |
| `sort_order` | INTEGER DEFAULT 0 | Urut tampil di layar transaksi |
| `created_at` | TEXT NOT NULL | Waktu lokal |

### 3.5 Index

```sql
CREATE INDEX idx_customers_mode  ON customers (mode);
CREATE INDEX idx_tx_mode_created ON transactions (mode, created_at);
CREATE INDEX idx_tx_customer     ON transactions (customer_id);
CREATE INDEX idx_presets_mode    ON presets (mode, sort_order);
```

### 3.6 Seed Preset (Data Awal)

Disisipkan sekali oleh `database_helper.dart` saat pembuatan database versi 1:

```sql
INSERT INTO presets (mode, name, item_name, unit, unit_price, default_qty, sort_order) VALUES
  ('galon',    'Galon 19L Isi Ulang',   'Air Galon 19L',        'galon',  6000,  1, 1),
  ('galon',    'Gas 3 kg',              'Gas 3kg',              'tabung', 20000, 1, 2),
  ('laundry',  'Laundry Reguler',       'Jasa Laundry Reguler', 'kg',      8000,  1, 1),
  ('laundry',  'Laundry Ekspres',       'Jasa Laundry Ekspres', 'kg',     12000, 1, 2),
  ('katering', 'Paket Nasi + Lauk',     'Paket Nasi+Lauk',      'porsi',  15000, 1, 1),
  ('katering', 'Nasi Box Harian',       'Nasi Box',             'porsi',  12000, 10, 2);
```

### 3.7 Versioning & Migrasi

- `DatabaseHelper` membuka database dengan `version: 1` saat pertama kali.
- Setiap perubahan skema (tambah/kubah kolom, tabel, index) wajib:
  1. Memperbarui SPEC.md (§3 ini).
  2. Menaikkan nomor versi di `database_helper.dart`.
  3. Menulis logika `onUpgrade` — utamakan perubahan aditif (`ALTER TABLE ... ADD COLUMN`).
- Perubahan destruktif (DROP tabel/kolom) butuh persetujuan pemilik (lihat `AGENTS.md` §7).

## 4. Alur Transaksi Inti (Referensi)

1. Kasir membuka aplikasi → mode aktif sudah dipilih saat onboarding.
2. Di layar transaksi, kasir menekan **preset** atau mengetik nama item manual.
3. Jumlah & satuan disesuaikan (kg untuk laundry; galon/tabung/porsi untuk mode lain).
4. (Opsional) pilih pelanggan → transaksi tersimpan dengan `customer_id` terisi.
5. Pilih jenis: tunai (`penjualan`) atau bon (`piutang`).
6. Aplikasi menginsert baris `transactions` **dan** dalam satu DB transaction yang sama update `customers.debt` / `customers.container_balance`.
7. Struk digital tampil → opsional dikirim ke WhatsApp pelanggan via `url_launcher` (`WaHelper`).
8. Piutang dipantau dari `due_list_screen.dart` (daftar pelanggan ber-`debt > 0` per mode aktif).