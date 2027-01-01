# Uji Skenario di HP — Hari 2

## Sebelum mulai
1. Cadangkan data: ikon gerigi > Cadangkan Data (Export JSON). Simpan di luar HP.
2. Jangan uninstall aplikasi lama sebelum cadangan aman. Bila pemasangan APK baru ditolak, uninstall akan menghapus data.
3. Pastikan mode Warung Sembako dan Rumah Makan & Katering belum punya transaksi serta Kas Kecil hari ini. Bila sudah ada, angka di bawah tidak akan sama.
4. Data uji masuk ke data asli. Uji di luar jam jualan, karena memulihkan cadangan dari langkah 1 juga menghapus transaksi asli yang dibuat sesudahnya.

Periksa kartu Ringkasan periode "Hari Ini" setelah setiap langkah.

## Mode Warung Sembako

| No. | Langkah | Hasil yang diharapkan | Lulus? |
|---|---|---|---|
| 1 | Kelola Preset: buat "Uji Beras", satuan kg, harga 10.000, modal 7.000, Lacak stok, jumlah 10, batas 2 | Sisa stok 10 | |
| 2 | Jual 2 kg Uji Beras, Lunas, Tunai | Penjualan 20.000; laba 6.000; stok 8 | |
| 3 | Jual 3 kg, Kasbon, pelanggan baru "Budi Uji" | Penjualan 50.000; laba 15.000; piutang 30.000; stok 5 | |
| 4 | Kartu Total Piutang > Cicil / Bayar 10.000 | Cicilan Masuk 10.000; piutang 20.000; laba tetap 15.000 | |
| 5 | Riwayat: ketuk kasbon 3 kg > Edit, jumlah menjadi 2 | Penjualan 40.000; laba 12.000; piutang 10.000; stok 6 | |
| 6 | Ketuk kasbon itu > Batalkan > Ya | Muncul permintaan mengembalikan 10.000 | |
| 7 | Pilih Lanjutkan | Penjualan 20.000; laba 6.000; cicilan 0; piutang 0; stok 8 | |
| 8 | Kas Kecil: Kas Masuk 50.000, lalu Kas Keluar 5.000 tanpa Belanja stok | Kas 45.000; laba 1.000 | |
| 9 | Kas Keluar 8.000 dengan Belanja stok | Kas 37.000; laba tetap 1.000 | |
| 10 | Kelola Preset: Restock +5 | Stok 13 | |
| 11 | Ketuk kartu Estimasi Laba Bersih | Jumlah grafik sama dengan kartu: 1.000 | |

## Mode Rumah Makan & Katering

| No. | Langkah | Hasil yang diharapkan | Lulus? |
|---|---|---|---|
| 12 | Jual "Uji Nasi" 2 porsi @15.000, Kasbon, pelanggan baru "Sari Uji", DP 10.000 | Penjualan 30.000; cicilan 10.000; piutang 20.000 | |
| 13 | Riwayat: batalkan baris kasbon Uji Nasi | Diminta mengembalikan 10.000 | |
| 14 | Pilih Lanjutkan | Penjualan 0; cicilan 0; piutang 0 | |
| 15 | Riwayat: ketuk baris DP > Lihat / Cetak Nota | Nota DP 10.000 tampil, tanpa layar galat atau muter terus | |
