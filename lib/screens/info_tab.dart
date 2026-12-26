// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/app_lang.dart';

/// Developer contacts. An empty value shows as not available.
const _donation = 'https://trakteer.id/kasirsaja/gift';

class InfoTab extends StatelessWidget {
  const InfoTab({super.key});

  Widget _card(String title, List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            _card(AppLang.t('Tentang Aplikasi', 'About'), [
              const Text('Kasir Saja v1.0.0'),
              Text(AppLang.t(
                  '• 100% offline & privat\n• 11 mode usaha & pendidikan\n• QRIS dinamis & transfer\n• Nota grayscale siap cetak\n• Jurnal umum PDF & Excel',
                  '• 100% offline & private\n• 11 business & education modes\n• Dynamic QRIS & transfer\n• Grayscale receipts\n• General journal in PDF & Excel')),
            ]),
            _card(AppLang.t('Panduan Lengkap', 'Full Guide'), [
              Container(
                height: 260,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(8)),
                child: SingleChildScrollView(
                  child: Text(
                    AppLang.t(
                        'Profil dan logo: ketuk ikon gerigi, isi nama usaha, kontak, dan rekening, unggah logo serta gambar QRIS, lalu Simpan. Setiap mode usaha memiliki profil sendiri.\n\nPreset bergambar: buka Transaksi, ketuk Tambah / Kelola, tambahkan preset, isi nama dan harga minimal Rp 1.000,00, unggah gambar, periksa pratinjau, lalu Simpan.\n\nTransaksi: pilih preset, atur jumlah, pilih Lunas atau Kasbon (pelanggan wajib diisi), pilih tunai, QRIS, atau transfer, lalu Simpan. QRIS dinamis memuat nominal tagihan. Periksa dana masuk di aplikasi bank Anda karena Kasir Saja tidak memverifikasi pembayaran.\n\nKas Kecil: catat uang masuk dan keluar beserta keterangannya. Saldo tidak boleh negatif.\n\nJurnal umum: buka Riwayat, ketuk Download Laporan, lalu pilih PDF atau Excel dan periodenya.',
                        'Profile and logo: tap the gear, enter the business name, contact and account, upload the logo and QRIS image, then Save. Each business mode has its own profile.\n\nPicture presets: open Transaction, tap Add / Manage, add a preset, enter a name and a price of at least Rp 1.000,00, upload a picture, check the preview, then Save.\n\nSales: choose a preset, set the quantity, choose Paid or Credit (a customer is required), pick cash, QRIS or transfer, then Save. Dynamic QRIS carries the amount. Check incoming money in your bank app, as Kasir Saja does not verify payments.\n\nPetty cash: record money in and out with a note. The balance cannot go below zero.\n\nGeneral journal: open History, tap Download Report, then pick PDF or Excel and a period.'),
                    textAlign: TextAlign.justify,
                  ),
                ),
              ),
            ]),
            _card(AppLang.t('Bantuan & Dukungan', 'Support'), [
              FilledButton.icon(
                icon: const Icon(Icons.coffee_outlined),
                label: Text(AppLang.t('Traktir Kopi / Donasi', 'Buy me a coffee')),
                onPressed: () => launchUrl(Uri.parse(_donation),
                    mode: LaunchMode.externalApplication),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
