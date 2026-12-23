import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:zxing2/qrcode.dart';

import '../utils/app_lang.dart';
import '../utils/qris.dart';
import '../utils/shop_profile.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController(text: ShopProfile.name);
  final _contact = TextEditingController(text: ShopProfile.contact);
  final _payment = TextEditingController(text: ShopProfile.payment);
  final _qris = TextEditingController(text: ShopProfile.qris);
  String _error = '';

  Future<void> _pickQris() async {
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 1200);
      if (file == null) return;
      final image = img.decodeImage(await file.readAsBytes())!;
      final pixels = image
          .convert(numChannels: 4)
          .getBytes(order: img.ChannelOrder.abgr)
          .buffer
          .asInt32List();
      final source = RGBLuminanceSource(image.width, image.height, pixels);
      final text =
          QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source))).text;
      if (!mounted) return;
      setState(() {
        _qris.text = text;
        _error = '';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = AppLang.t(
          'QR tidak terbaca. Potong foto hingga hanya kode QR, atau tempel teksnya.',
          'QR not readable. Crop the photo to the code, or paste the text.'));
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final qris = _qris.text.trim();
    if (name.isEmpty) {
      setState(() => _error =
          AppLang.t('Nama usaha wajib diisi.', 'Business name is required.'));
      return;
    }
    if (qris.isNotEmpty && !Qris.isValid(qris)) {
      setState(() => _error =
          AppLang.t('Teks QRIS tidak valid.', 'The QRIS text is not valid.'));
      return;
    }
    ShopProfile.name = name;
    ShopProfile.contact = _contact.text.trim();
    ShopProfile.payment = _payment.text.trim();
    ShopProfile.qris = qris;
    await ShopProfile.save();
    if (mounted) widget.onDone();
  }

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c, decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text(AppLang.t('Profil Usaha', 'Business Profile'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field(_name, AppLang.t('Nama Usaha *', 'Business Name *')),
          _field(_contact,
              AppLang.t('Alamat / No. HP Toko', 'Shop Address / Phone')),
          _field(
              _payment,
              AppLang.t('Rekening / E-Wallet (mis. BCA 123 a.n. Budi)',
                  'Bank / E-Wallet details')),
          OutlinedButton.icon(
            onPressed: _pickQris,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(
                AppLang.t('Unggah Foto QRIS Toko', 'Upload Shop QRIS Photo')),
          ),
          const SizedBox(height: 12),
          _field(_qris,
              AppLang.t('Teks QRIS (terisi otomatis)', 'QRIS text (auto)')),
          if (_error.isNotEmpty)
            Text(_error, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: _save, child: Text(AppLang.t('Simpan', 'Save'))),
        ],
      ),
    );
  }
}
