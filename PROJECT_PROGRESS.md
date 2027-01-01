# PROJECT_PROGRESS — Kasir Saja

Basis: commit `7884eff` (v25). Skema database: versi 13.

## Aturan kerja
- Satu giliran: 1–2 file atau 1 sub-fitur. Baca hanya file terkait.
- Anggaran maksimal 100.000 token per sesi; ukuran build maksimal 80 MB.
- Tanpa `// TODO`; setiap file yang diubah harus utuh dan valid.
- "Lanjutkan proyek": baca file ini, lalu kerjakan butir pertama di ANTRIAN BERIKUTNYA.

## [SELESAI]
Status "selesai" berarti lolos `dart analyze` dengan paket tiruan; belum lolos `flutter analyze` atau uji di HP.

`lib/db/database_helper.dart`:
1. Nota untuk baris pembayaran utang (atau DP yang penjualannya batal) tidak lagi gagal tampil.
2. Stok dibulatkan 3 desimal, sehingga tidak muncul angka seperti 0.7000000000000001.
3. `receipt_screen.dart`: nota pembayaran utang via QRIS tidak menampilkan QR lagi.
4. Harga modal dibulatkan per baris, sehingga kartu Laba Bersih sama dengan jumlah grafik.
5. `database_helper.dart` + `backup.dart`: pemulihan cadangan berskema 12 ke atas tidak lagi mengubah harga modal.
6. `home_screen.dart`: Ringkasan dimuat ulang setelah layar transaksi ditutup; pilihan transaksi di tablet tidak hilang saat layar dibangun ulang.
7. `database_helper.dart`: tiga fungsi tak terpakai dihapus (`updateTransaction`, `deleteTransaction`, `updateCustomer`).
8. Skenario Laba Bersih, Piutang, DP, batal/edit, Kas Kecil, dan Stok lolos pada `database_helper.dart` dengan SQLite di komputer; angka cocok. Uji di HP belum.
9. `home_screen.dart` (tab Riwayat): filter dan panel detail disembunyikan saat tinggi layar sempit karena keyboard. Belum diuji tampilan.
10. `onboarding_mode_screen.dart`: diperiksa dari kode, tidak diubah. Belum diuji tampilan.
11. Dialog: semua `AlertDialog` dapat digulir; lembar pilihan tagihan tidak terpotong di Landscape.
12. `add_transaction_screen.dart`: bilah Simpan disembunyikan saat keyboard membuat layar sangat sempit.
13. `report_pdf.dart`: pengembalian uang di Jurnal Umum dicatat dengan debit/kredit dibalik, bukan angka negatif.
14. `info_tab.dart`: Syarat Layanan zh dan nan diterjemahkan (nan perlu ditinjau penutur asli).
15. Nama 53 preset bawaan pada 11 mode punya terjemahan en, zh, nan.
16. Workflow: membuat AAB dan menggagalkan build bila APK lebih dari 80 MB.
17. SPEC.md dan AGENTS.md diberi catatan kondisi aktual.


## [SEDANG DIKERJAKAN]
Tidak ada.

## [ANTRIAN BERIKUTNYA]
1. Pemilik: push, lalu periksa GitHub Actions. Bila merah, kirim log.
2. Pemilik: jalankan `UJI_SKENARIO.md` dan daftar uji perangkat di bawah.
3. Pemilik: putuskan apakah QR tetap tampil pada nota di layar (nota cetak sudah tanpa QRIS).

## Status jadwal
| Hari | Pemeriksaan kode | Verifikasi CI/HP |
|---|---|---|
| 1-2 Inti | Selesai | Belum |
| 3-4 Tampilan | Selesai | Belum |
| 5 Cetak, laporan, QRIS | Sebagian: hanya jurnal diperbaiki | Belum |
| 6 Mode, profil, bahasa | Sebagian: preset dan Syarat Layanan | Belum |
| 7 QA dan rilis | Sebagian: workflow dan dokumen | Belum |

Status: **siap di-push untuk verifikasi, belum siap rilis.**

## Daftar uji perangkat
- [ ] Semua layar dan dialog: Portrait dan Landscape, HP dan tablet, keyboard terbuka
- [ ] Cetak Bluetooth 58 mm dan 80 mm; nota PDF
- [ ] Jurnal Umum dan Laba Bersih: PDF dan `.xlsx`, termasuk satu pengembalian uang
- [ ] QRIS: gambar dikirim lewat WA dan dapat dipindai dengan nominal benar
- [ ] Profil berbeda untuk dua mode; mode kustom; 4 bahasa
- [ ] Cadangkan dan pulihkan data

## Catatan rilis
- Tanpa secret `KEYSTORE_BASE64`, APK dan AAB bertanda tangan debug; Play Store menolak AAB seperti itu.
- `pubspec.lock` belum ada di repo; buat dengan `flutter pub get` lalu commit agar versi terkunci.
- Ukuran build: [Data Tidak Tersedia] sampai CI berjalan.
- R8: mengikuti bawaan Flutter, belum diverifikasi.
