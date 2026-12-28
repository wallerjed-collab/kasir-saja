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
            _card(AppLang.t('Tentang Aplikasi', 'About', zh: '关于应用', nan: '關於'), [
              const Text('Kasir Saja v1.0.0'),
              Text(AppLang.t(
                '• Bekerja tanpa internet; data disimpan di HP\n• 11 mode usaha + mode kustom\n• Ringkasan per periode & estimasi laba bersih\n• Harga modal & manajemen stok\n• Cetak Bluetooth 58/80 mm\n• QRIS dinamis & transfer\n• Nota grayscale siap cetak\n• Jurnal umum PDF & Excel\n• 4 bahasa: Indonesia, Inggris, Mandarin, Hokkien',
                '• Works without internet; data stays on the phone\n• 11 business modes + custom modes\n• Period summaries & estimated net profit\n• Cost price & stock management\n• 58/80 mm Bluetooth printing\n• Dynamic QRIS & transfer\n• Grayscale receipts\n• General journal in PDF & Excel\n• 4 languages: Indonesian, English, Mandarin, Hokkien',
                zh: '• 无需联网,数据保存在本机\n• 11 种内置营业模式 + 自定义模式\n• 按期间汇总与预估净利润\n• 成本价与库存管理\n• 58/80 毫米蓝牙打印\n• 动态 QRIS 与转账\n• 灰度小票\n• 普通日记账 PDF 与 Excel\n• 4 种语言:印尼语、英语、普通话、福建话',
                nan: '• 免網路,資料囥佇手機\n• 11 種生理模式 + 家己設的模式\n• 照期間看總數佮估計淨利\n• 本錢價佮存貨管理\n• 58/80 mm 藍牙印單\n• 動態 QRIS 佮轉數\n• 烏白單據\n• 日記帳 PDF 佮 Excel\n• 4 種話:印尼話、英語、華語、福建話',
              )),
            ]),
            _card(AppLang.t('Panduan Lengkap', 'Full Guide', zh: '完整指南', nan: '完整說明'), [
              Container(
                height: 260,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(8)),
                child: SingleChildScrollView(
                  child: Text(
                    AppLang.t(
                        'Profil dan logo: ketuk ikon gerigi, isi nama usaha, kontak, dan rekening, unggah logo serta gambar QRIS, lalu Simpan. Setiap mode usaha memiliki profil sendiri.\n\nUsaha kustom: di halaman Pilih Mode Usaha, ketuk "+ Buat Usaha Baru / Kustom", isi nama bidang, istilah transaksi, dan satuan, lalu lengkapi profil. Ikon label pada kartunya membuka pengelolaan preset.\n\nPreset dan stok: buka layar transaksi, ketuk Tambah / Kelola. Isi nama, harga jual minimal Rp 1.000,00, dan harga modal (opsional). Aktifkan Lacak stok untuk mengisi jumlah dan batas pengingat. Tombol Restock (+) menambah stok.\n\nTransaksi: pilih preset, atur jumlah, pilih Lunas atau Kasbon (pelanggan wajib diisi), pilih tunai, QRIS, atau transfer, lalu Simpan. Periksa dana masuk di aplikasi bank Anda karena Kasir Saja tidak memverifikasi pembayaran.\n\nRingkasan: ketuk tanggal di bagian atas untuk memilih hari, minggu, bulan, atau tanggal tertentu. Estimasi Laba Bersih = omzet - harga modal - kas keluar. Item tanpa harga modal dihitung bermodal nol, jadi isi modal agar angkanya mendekati benar. Mode tanpa stok (laundry, servis, pangkas, cuci kendaraan, rental, sekolah) menampilkan Uang Masuk − Kas Keluar, bukan laba.\n\nTagihan dan pelanggan: ketuk kartu Total Piutang untuk menagih lewat WA, mencicil, atau melunasi. Tombol Daftar Pelanggan membuka profil dan riwayat.\n\nPrinter Bluetooth: pasangkan printer di Pengaturan Android, lalu buka Profil Usaha > Pengaturan Printer Bluetooth, pindai, pilih printer dan lebar 58 atau 80 mm. Pada nota, ketuk Cetak Bluetooth.\n\nBahasa: ketuk ikon bola dunia di kanan atas.\n\nKas Kecil: catat uang masuk dan keluar beserta keterangannya. Saldo tidak boleh negatif.\n\nJurnal umum: buka Riwayat, ketuk Download Laporan, lalu pilih PDF atau Excel dan periodenya. PDF berbahasa Mandarin atau Hokkien memakai label Indonesia; Excel mengikuti bahasa pilihan.',
                        'Profile and logo: tap the gear, enter the business name, contact and account, upload the logo and QRIS image, then Save. Each business mode has its own profile.\n\nCustom business: on the business picker, tap "+ Create Custom Business", enter the line of business, transaction term and units, then complete the profile. The tag icon on its card manages presets.\n\nPresets and stock: open the transaction screen and tap Add / Manage. Enter a name, a selling price of at least Rp 1.000,00 and an optional cost price. Turn on Track stock to set the quantity and threshold. Restock (+) adds stock.\n\nSales: choose a preset, set the quantity, choose Paid or Credit (a customer is required), pick cash, QRIS or transfer, then Save. Check incoming money in your bank app, as Kasir Saja does not verify payments.\n\nSummary: tap the date at the top to choose a day, week, month or specific date. Estimated Net Profit = sales - cost price - cash out. Items without a cost price count as zero cost, so fill it in for a closer figure. Modes without stock (laundry, repair, barber, vehicle wash, rental, school) show Money In − Cash Out instead of profit.\n\nCollections and customers: tap Total Receivables to remind via WhatsApp, take instalments or settle. Customer List opens profiles and history.\n\nBluetooth printer: pair it in Android settings, then open Business Profile > Bluetooth Printer Settings, scan, choose the printer and 58 or 80 mm. On a receipt, tap Bluetooth Print.\n\nLanguage: tap the globe icon at the top right.\n\nPetty cash: record money in and out with a note. The balance cannot go below zero.\n\nGeneral journal: open History, tap Download Report, then pick PDF or Excel and a period. In Mandarin or Hokkien the PDF uses Indonesian labels; Excel follows the chosen language.',
                        zh: '资料与标志:点齿轮图标,填写店名、联系方式和账户,上传标志与 QRIS 图片,然后保存。每种营业模式有独立资料。\n\n自定义行业:在选择营业模式页面点“+ 新建自定义行业”,填写行业名称、交易用语和单位,再完善资料。卡片上的标签图标用于管理预设。\n\n预设与库存:在交易页面点“添加 / 管理”。填写名称、不低于 Rp 1.000,00 的售价和可选的成本价。开启库存跟踪后设置数量和提醒值。补货 (+) 用于增加库存。\n\n交易:选预设、调整数量、选已付或赊账(赊账须填顾客),选现金、QRIS 或转账,然后保存。本应用不核实到账,请在银行应用中确认。\n\n汇总:点顶部日期,可选日、周、月或指定日期。预估净利润 = 营业额 - 成本 - 现金支出。未填成本价的商品按零成本计算。无库存模式(洗衣、维修、理发、洗车、租赁、学校)显示“收款 − 现金支出”,不显示利润。\n\n收款与顾客:点“应收总额”卡片,可用 WhatsApp 催款、分期或结清。“顾客列表”可查看资料和记录。\n\n蓝牙打印机:先在安卓设置中配对,再进入营业资料 > 蓝牙打印机设置,扫描、选择打印机和 58 或 80 毫米。在小票上点“蓝牙打印”。\n\n语言:点右上角的地球图标。\n\n小额现金:记录收支及说明,余额不能为负。\n\n普通日记账:打开记录页,点下载报表,选 PDF 或 Excel 及期间。中文界面下 PDF 标签为印尼语,Excel 按所选语言。',
                        nan: '資料佮標誌:揤齒輪,填店名、聯絡方式佮戶口,傳標誌佮 QRIS 圖,才儉起來。逐款生理模式有家己的資料。\n\n家己設的生理:佇揀生理模式彼頁揤「+ 開新的生理」,填行業名、交易的叫法佮單位,才填資料。卡片頂的標籤圖示會當管理預設。\n\n預設佮存貨:佇交易畫面揤「加 / 管理」。填名、上少 Rp 1.000,00 的賣價,本錢價會使毋填。開「追蹤存貨」了後設數量佮提醒數。補貨 (+) 是加存貨。\n\n交易:揀預設、調數量、揀付清抑是賒數(賒數愛填人客),揀現金、QRIS 抑轉數,才儉起來。本程式袂查錢有入無,請家己去銀行 app 看。\n\n總覽:揤頂懸的日期,會當揀日、禮拜、月抑是指定日期。估計淨利 = 收入 - 本錢 - 現金支出。無填本錢的貨當做零本錢。無存貨的模式(洗衫、修理、剃頭、洗車、出租、學校)顯示「收的錢 − 現金支出」,毋是利潤。\n\n收數佮人客:揤「總欠數」卡片,用 WhatsApp 催數、分期抑是還清。「人客清單」看資料佮記錄。\n\n藍牙印表機:先佇 Android 設定配對,才去生理資料 > 藍牙印表機設定,掃描、揀機器佮 58 抑 80 mm。佇單據揤「藍牙印」。\n\n話語:揤正爿頂的地球圖示。\n\n零星現金:記入佮出,愛寫原因,餘額袂使負數。\n\n日記帳:開記錄,揤下載報表,揀 PDF 抑 Excel 佮期間。揀華語抑福建話時,PDF 用印尼文標籤;Excel 照你揀的話。'),
                    textAlign: TextAlign.justify,
                  ),
                ),
              ),
            ]),
            _card(AppLang.t('Syarat Layanan', 'Terms of Service', zh: '服务条款', nan: '服務條款'), [
              Text(AppLang.t(
                  '1. Aplikasi gratis, tanpa langganan atau biaya tersembunyi. Donasi bersifat sukarela dan tidak membuka fitur apa pun.\n2. Data disimpan di HP Anda. Anda bertanggung jawab atas cadangan dan data pelanggan yang Anda masukkan.\n3. Aplikasi tidak memverifikasi pembayaran. Periksa dana masuk di aplikasi bank atau merchant.\n4. Laba dan laporan adalah perhitungan dari data yang Anda masukkan, bukan nasihat akuntansi atau pajak.\n5. Aplikasi disediakan apa adanya; hak Anda menurut hukum yang berlaku tetap dilindungi.',
                  '1. Free, with no subscription or hidden fees. Donations are voluntary and unlock nothing.\n2. Data stays on your phone. You are responsible for backups and the customer data you enter.\n3. The app does not verify payments. Check your bank or merchant app.\n4. Profit and reports are calculated from your entries; they are not accounting or tax advice.\n5. Provided as is; your statutory rights are unaffected.',
                  zh: '1. Aplikasi gratis, tanpa langganan atau biaya tersembunyi. Donasi bersifat sukarela dan tidak membuka fitur apa pun.\n2. Data disimpan di HP Anda. Anda bertanggung jawab atas cadangan dan data pelanggan yang Anda masukkan.\n3. Aplikasi tidak memverifikasi pembayaran. Periksa dana masuk di aplikasi bank atau merchant.\n4. Laba dan laporan adalah perhitungan dari data yang Anda masukkan, bukan nasihat akuntansi atau pajak.\n5. Aplikasi disediakan apa adanya; hak Anda menurut hukum yang berlaku tetap dilindungi.',
                  nan: '1. Aplikasi gratis, tanpa langganan atau biaya tersembunyi. Donasi bersifat sukarela dan tidak membuka fitur apa pun.\n2. Data disimpan di HP Anda. Anda bertanggung jawab atas cadangan dan data pelanggan yang Anda masukkan.\n3. Aplikasi tidak memverifikasi pembayaran. Periksa dana masuk di aplikasi bank atau merchant.\n4. Laba dan laporan adalah perhitungan dari data yang Anda masukkan, bukan nasihat akuntansi atau pajak.\n5. Aplikasi disediakan apa adanya; hak Anda menurut hukum yang berlaku tetap dilindungi.')),
            ]),
            _card(AppLang.t('Bantuan & Dukungan', 'Support', zh: '帮助与支持', nan: '幫贊佮支援'), [
              FilledButton.icon(
                icon: const Icon(Icons.coffee_outlined),
                label: Text(AppLang.t('Traktir Kopi / Donasi', 'Buy me a coffee', zh: '请喝咖啡 / 捐助', nan: '請啉咖啡 / 贊助')),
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
