import '../utils/app_lang.dart';

/// A business type. Eleven are built in; the owner can add custom ones, which
/// are stored in the `custom_modes` table.
///
/// [name] is the raw value stored in every `mode` column. Instances are
/// canonical (one object per business), so identity equality is enough.
class BusinessMode {
  const BusinessMode._(this.name)
      : customName = null,
        customTerm = null,
        customUnits = null;

  BusinessMode.custom({
    required this.name,
    required String this.customName,
    required String this.customTerm,
    required List<String> this.customUnits,
  });

  final String name;
  final String? customName;
  final String? customTerm;
  final List<String>? customUnits;

  static const galon = BusinessMode._('galon');
  static const laundry = BusinessMode._('laundry');
  static const katering = BusinessMode._('katering');
  static const warung = BusinessMode._('warung');
  static const servis = BusinessMode._('servis');
  static const pangkas = BusinessMode._('pangkas');
  static const steam = BusinessMode._('steam');
  static const rental = BusinessMode._('rental');
  // ignore: constant_identifier_names
  static const online_shop = BusinessMode._('online_shop');
  // ignore: constant_identifier_names
  static const coffee_shop = BusinessMode._('coffee_shop');
  static const sekolah = BusinessMode._('sekolah');

  static const List<BusinessMode> builtIn = [
    galon, laundry, katering, warung, servis, pangkas, //
    steam, rental, online_shop, coffee_shop, sekolah,
  ];

  static final List<BusinessMode> customModes = [];

  static List<BusinessMode> get values => [...builtIn, ...customModes];

  bool get isCustom => customName != null;

  /// 0 food, 1 retail, 2 services and rentals, 3 education, -1 custom.
  int get category => isCustom
      ? -1
      : switch (this) {
          katering || coffee_shop => 0,
          galon || warung || online_shop => 1,
          sekolah => 3,
          _ => 2,
        };

  bool get tracksLoans => this == galon || this == rental;

  /// Modes that sell physical goods, so stock can be counted. Custom
  /// businesses may sell goods too.
  bool get supportsStock =>
      isCustom ||
      const {galon, warung, katering, online_shop, coffee_shop}.contains(this);

  /// Modes whose orders are finished later (in progress / done).
  bool get tracksWorkStatus =>
      this == laundry || this == servis || this == online_shop;

  List<String> get units =>
      customUnits ??
      switch (this) {
        galon => const ['galon', 'tabung', 'pcs'],
        laundry => const ['kg', 'pcs', 'pasang', 'paket'],
        katering => const ['porsi', 'box', 'paket', 'hari', 'minggu'],
        warung => const ['pcs', 'renceng', 'liter', 'ons', 'kg'],
        servis => const ['servis', 'unit', 'pcs', 'paket'],
        pangkas => const ['kepala', 'paket'],
        steam => const ['unit', 'paket'],
        rental => const ['bulan', 'hari', 'jam', 'minggu', 'unit'],
        online_shop => const ['pcs', 'paket', 'lusin', 'kg', 'box'],
        coffee_shop => const ['cup', 'gelas', 'porsi', 'botol', 'paket'],
        sekolah => const ['bulan', 'paket', 'stel', 'pcs', 'kali'],
        _ => const ['pcs'],
      };

  /// Most common unit for quick transactions in this mode.
  String get defaultUnit => units.first;

  static String unitLabel(String unit) {
    final names = _units[unit];
    if (names == null) return unit;
    return AppLang.pick(unit, names.$1, names.$2, names.$3);
  }

  /// English, Mandarin, Hokkien.
  static const Map<String, (String, String, String)> _units = {
    'galon': ('gallon', '桶', '桶'),
    'tabung': ('cylinder', '瓶(煤气)', '矸(瓦斯)'),
    'porsi': ('portion', '份', '份'),
    'renceng': ('strip', '串', '捾'),
    'ons': ('100 g', '百克', '百公克'),
    'servis': ('service', '次维修', '擺修理'),
    'kepala': ('head', '位', '位'),
    'paket': ('package', '套餐', '配套'),
    'jam': ('hour', '小时', '點鐘'),
    'hari': ('day', '天', '工'),
    'minggu': ('week', '周', '禮拜'),
    'kali': ('time', '次', '擺'),
    'lusin': ('dozen', '打', '打'),
    'botol': ('bottle', '瓶', '矸'),
    'gelas': ('glass', '杯', '甌'),
    'pasang': ('pair', '双', '雙'),
    'stel': ('set', '套', '軀'),
    'bulan': ('month', '月', '個月'),
    'unit': ('unit', '台', '台'),
    'box': ('box', '盒', '盒'),
    'cup': ('cup', '杯', '杯'),
    'liter': ('liter', '升', '公升'),
    'kg': ('kg', '公斤', '公斤'),
    'pcs': ('pcs', '件', '个'),
  };

  /// "3 galon", "2 cylinder" and so on.
  static String amount(int count, String unit) => '$count ${unitLabel(unit)}';

  /// Human-readable label shown in the UI.
  String get label =>
      customName ??
      switch (this) {
        galon => AppLang.t('Galon/Gas', 'Water Gallon/Gas', zh: '桶装水/煤气', nan: '桶裝水/瓦斯'),
        laundry => AppLang.t('Laundry Kiloan', 'Kilo Laundry', zh: '按公斤洗衣', nan: '論公斤洗衫'),
        katering => AppLang.t('Rumah Makan & Katering', 'Eatery & Catering', zh: '餐馆与包伙', nan: '飯店佮包飯'),
        warung => AppLang.t('Warung Sembako', 'Grocery Stall', zh: '杂货店', nan: '𥴊仔店'),
        servis => AppLang.t('Servis & Bengkel', 'Repair Shop', zh: '维修店', nan: '修理店'),
        pangkas => AppLang.t('Pangkas & Salon', 'Barber & Salon', zh: '理发与美容', nan: '剃頭佮美容'),
        steam => AppLang.t('Cuci Motor & Mobil', 'Car & Bike Wash', zh: '洗车场', nan: '洗車場'),
        rental => AppLang.t('Rental, Kos & Kontrakan', 'Rentals & Boarding', zh: '租赁与出租房', nan: '出租佮厝間'),
        online_shop => AppLang.t(
            'Toko Online, Reseller & COD', 'Online Shop, Reseller & COD', zh: '网店、代理与货到付款', nan: '網店、代賣佮到貨付款'),
        coffee_shop => AppLang.t('Coffee Shop & Kafe', 'Coffee Shop & Cafe', zh: '咖啡馆', nan: '咖啡店'),
        sekolah => AppLang.t('Sekolah & Lembaga', 'School & Institution', zh: '学校与机构', nan: '學校佮機構'),
        _ => name,
      };

  /// Main action button and transaction screen title.
  String get actionLabel {
    final term = customTerm;
    if (term != null) return AppLang.t('Catat $term', 'Record $term', zh: '记录$term', nan: '記$term');
    return switch (this) {
      online_shop => AppLang.t('Tambah ke Keranjang', 'Add to Cart', zh: '加入购物车', nan: '加入購物籃'),
      sekolah => AppLang.t('Tambah Administrasi', 'Add Administration', zh: '添加缴费', nan: '加學費'),
      laundry || servis || pangkas || steam =>
        AppLang.t('Catat Jasa / Order', 'Record Service / Order', zh: '记录服务 / 订单', nan: '記工課 / 訂單'),
      rental => AppLang.t('Catat Sewa', 'Record Rental', zh: '记录租赁', nan: '記出租'),
      _ => AppLang.t('Tambah Transaksi', 'Add Transaction', zh: '添加交易', nan: '加交易'),
    };
  }

  /// Label of the income card for [period] (for example "Order Hari Ini").
  String summaryLabel(String period) {
    final term = customTerm;
    if (term != null) return '$term $period';
    return switch (this) {
      online_shop => AppLang.t('Order $period', 'Orders $period', zh: '$period订单', nan: '$period訂單'),
      sekolah => AppLang.t('Administrasi $period', 'Fees $period', zh: '$period缴费', nan: '$period學費'),
      laundry || servis || pangkas || steam =>
        AppLang.t('Pendapatan Jasa', 'Service Income', zh: '服务收入', nan: '工課收入'),
      rental => AppLang.t('Pendapatan Sewa', 'Rental Income', zh: '租金收入', nan: '租金收入'),
      _ => AppLang.t('Penjualan $period', 'Sales $period', zh: '$period销售', nan: '$period賣額'),
    };
  }

  /// Parses the raw database value; throws [ArgumentError] if unknown.
  static BusinessMode fromValue(String value) {
    return values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => throw ArgumentError('Unknown business mode: $value'),
    );
  }
}
