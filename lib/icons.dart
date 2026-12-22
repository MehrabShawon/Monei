import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

const Map<String, IconData> kIconMap = {
  'airplane': Icons.flight, 'alarm': Icons.alarm, 'allowance': Icons.savings_outlined,
  'amex': Icons.credit_card_outlined, 'apple-pay': Icons.phone_iphone, 'award': Icons.emoji_events,
  'bag': Icons.shopping_bag_outlined, 'bank': Icons.account_balance_outlined, 'basket': Icons.shopping_basket,
  'bill': Icons.receipt_long_outlined, 'bitcoin': Icons.currency_bitcoin, 'bonus': Icons.card_giftcard_outlined,
  'book': Icons.menu_book, 'briefcase': Icons.work_outline, 'brush': Icons.brush,
  'cake': Icons.cake, 'camera': Icons.camera_alt, 'car': Icons.directions_car_outlined,
  'card': Icons.credit_card_outlined, 'cash': Icons.payments_outlined, 'chart': Icons.bar_chart,
  'clock': Icons.schedule, 'cloud-change': Icons.cloud_sync, 'coffee': Icons.coffee_outlined,
  'coins': Icons.toll, 'credit': Icons.credit_score, 'crown': Icons.workspace_premium_outlined,
  'diamond': Icons.diamond, 'discover': Icons.credit_card_outlined, 'dividend': Icons.trending_up,
  'driver': Icons.local_taxi, 'education': Icons.school_outlined, 'entertainment': Icons.movie_outlined,
  'gallery-favorite': Icons.favorite_border, 'gameboy': Icons.sports_esports, 'gas-station': Icons.local_gas_station,
  'gift': Icons.card_giftcard_outlined, 'glass': Icons.local_bar, 'gold': Icons.circle,
  'heart': Icons.favorite_border, 'home': Icons.home_outlined, 'hospital': Icons.local_hospital,
  'investment': Icons.show_chart, 'judge': Icons.gavel, 'lamp': Icons.lightbulb,
  'mastercard': Icons.credit_card_outlined, 'messages': Icons.chat, 'milk': Icons.local_drink,
  'music': Icons.music_note, 'note': Icons.note, 'notes': Icons.sticky_note_2,
  'other': Icons.widgets_outlined, 'paypal': Icons.account_balance_wallet_outlined, 'percentage-square': Icons.percent,
  'pet': Icons.pets, 'piggy-bank': Icons.savings_outlined, 'podcast': Icons.podcasts,
  'printer': Icons.print, 'profile-circle': Icons.account_circle, 'real-estate': Icons.apartment,
  'receipt-item': Icons.receipt, 'refund': Icons.keyboard_return, 'reserve': Icons.lock,
  'scissor': Icons.content_cut, 'ship': Icons.directions_boat, 'shirt': Icons.checkroom_outlined,
  'shopping-cart': Icons.shopping_cart_outlined, 'tag': Icons.sell, 'telescope': Icons.visibility,
  'transfer': Icons.swap_horiz, 'trash': Icons.delete, 'travel': Icons.luggage,
  'tree': Icons.park, 'truck': Icons.local_shipping, 'upi': Icons.qr_code,
  'video': Icons.videocam, 'visa': Icons.credit_card_outlined, 'wallet': Icons.account_balance_wallet_outlined,
  'weight': Icons.fitness_center_outlined, 'western-union': Icons.send, 'wifi': Icons.wifi,
  'food': Icons.restaurant_outlined, 'groceries': Icons.local_grocery_store_outlined, 'health': Icons.health_and_safety,
  'salary': Icons.payments_outlined, 'shopping': Icons.shopping_bag_outlined, 'transportation': Icons.directions_bus_outlined,
  'beauty': Icons.face_outlined, 'bills': Icons.receipt_long_outlined, 'clothing': Icons.checkroom_outlined,
  'fitness': Icons.fitness_center_outlined, 'furniture': Icons.chair_outlined, 'gifts': Icons.card_giftcard_outlined,
  'interest': Icons.percent, 'cashback': Icons.replay, 'adjustment': Icons.tune_outlined,
};

String normalizeIcon(String? raw) {
  if (raw == null || raw.isEmpty) return 'other';
  var s = raw.trim().toLowerCase();
  s = s.split('/').last;
  if (s.endsWith('.svg')) s = s.substring(0, s.length - 4);
  if (s.endsWith('.png')) s = s.substring(0, s.length - 4);
  return s;
}

IconData iconFor(String? raw) => kIconMap[normalizeIcon(raw)] ?? Icons.widgets_outlined;
List<String> get allIconNames => kSvgIcons.toList()..sort();
// Original app's custom SVG icon set (81 icons, extracted from the
// original APK assets; Shawon Dec 14: use everywhere).
const Set<String> kSvgIcons = {'airplane', 'alarm', 'allowance', 'amex', 'apple-pay', 'award', 'bag', 'bank', 'basket', 'bill', 'bitcoin', 'bonus', 'book', 'briefcase', 'brush', 'cake', 'camera', 'car', 'card', 'cash', 'chart', 'clock', 'cloud-change', 'coffee', 'coins', 'credit', 'crown', 'diamond', 'discover', 'dividend', 'driver', 'education', 'entertainment', 'gallery-favorite', 'gameboy', 'gas-station', 'gift', 'glass', 'gold', 'heart', 'home', 'hospital', 'investment', 'judge', 'lamp', 'mastercard', 'messages', 'milk', 'music', 'note', 'notes', 'other', 'paypal', 'percentage-square', 'pet', 'piggy-bank', 'podcast', 'printer', 'profile-circle', 'real-estate', 'receipt-item', 'refund', 'reserve', 'scissor', 'ship', 'shirt', 'shopping-cart', 'tag', 'telescope', 'transfer', 'trash', 'travel', 'tree', 'truck', 'upi', 'video', 'visa', 'wallet', 'weight', 'western-union', 'wifi'};

/// Stored icon names that are not SVG filenames -> closest SVG.
const Map<String, String> kIconAliases = {
  'food': 'coffee', 'groceries': 'basket', 'health': 'hospital',
  'salary': 'cash', 'shopping': 'bag', 'transportation': 'car',
  'beauty': 'brush', 'bills': 'bill', 'clothing': 'shirt',
  'fitness': 'weight', 'furniture': 'home', 'gifts': 'gift',
  'interest': 'percentage-square', 'cashback': 'refund',
  'adjustment': 'other',
};

/// Resolve a stored icon name to an SVG filename stem, or null if unknown.
String? svgIconName(String? raw) {
  final n = normalizeIcon(raw);
  if (kSvgIcons.contains(n)) return n;
  return kIconAliases[n];
}

/// Precache the SVG icons actually in use so first scroll doesn't
/// parse them on the fly (v1.0.11 perf). Fire-and-forget.
void precacheSvgIcons(Iterable<String?> used) {
  for (final raw in used) {
    final name = svgIconName(raw);
    if (name == null) continue;
    final loader = SvgAssetLoader('assets/icons/$name.svg');
    svg.cache.putIfAbsent(loader.cacheKey(null), () => loader.loadBytes(null));
  }
}

/// Original SVG icon, tinted to context colour. Material fallback only
/// for unknown stored names.
class XIcon extends StatelessWidget {
  final String icon; final double size; final Color? color;
  const XIcon(this.icon, {super.key, this.size = 24, this.color});
  @override Widget build(BuildContext context) {
    final name = svgIconName(icon);
    if (name == null) return Icon(iconFor(icon), size: size, color: color);
    return SvgPicture.asset('assets/icons/$name.svg',
        width: size, height: size,
        colorFilter: color == null ? null
            : ColorFilter.mode(color!, BlendMode.srcIn));
  }
}

