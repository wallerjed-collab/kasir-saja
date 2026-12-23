// The Material deprecation notices from newer Flutter are not actionable yet.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/app_lang.dart';

/// Developer contacts. An empty value shows as not available.
const _whatsApp = '';
const _email = '';
const _donation = 'https://trakteer.id/kasirsaja/gift';
const _github = 'https://github.com/edwin11003721195002-ai';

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

  Widget _link(IconData icon, String label, String url) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        subtitle: url.isEmpty
            ? Text(AppLang.t('[Data Tidak Tersedia]', '[Not available]'))
            : null,
        enabled: url.isNotEmpty,
        onTap: () => launchUrl(Uri.parse(url),
            mode: LaunchMode.externalApplication),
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
                  'Pencatatan 100% offline, multi-mode usaha, QRIS dinamis, dan laporan PDF.',
                  'Offline records, multiple business modes, dynamic QRIS and PDF reports.')),
            ]),
            _card(AppLang.t('Panduan Singkat', 'Quick Guide'), [
              Text(AppLang.t(
                  '1. Transaksi: ketuk tombol Transaksi, pilih preset, lalu Lunas atau Kasbon, dan Simpan.\n2. QRIS dan rekening: ketuk ikon gerigi, unggah QRIS, isi rekening, lalu Simpan.\n3. Nota: muncul setelah disimpan. Ketuk Cetak Nota. Nota lama ada di Riwayat.',
                  '1. Sale: tap Transaction, pick a preset, choose Paid or Credit, then Save.\n2. QRIS and account: tap the gear, upload QRIS, fill the account, then Save.\n3. Receipt: appears after saving. Tap Print. Older ones are in History.')),
            ]),
            _card(AppLang.t('Bantuan & Dukungan', 'Support'), [
              _link(Icons.chat, 'WhatsApp', _whatsApp),
              _link(Icons.email_outlined, 'Email', _email),
              _link(Icons.code, 'GitHub', _github),
              _link(
                  Icons.coffee_outlined,
                  AppLang.t('Traktir Kopi / Donasi', 'Buy me a coffee'),
                  _donation),
            ]),
          ],
        ),
      ),
    );
  }
}
