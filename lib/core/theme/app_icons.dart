import 'package:flutter/material.dart';

/// Icons that categories and routines can use, stored by key.
///
/// Icons are kept in a const map (rather than stored as raw code points) so
/// release builds can tree-shake the icon font.
abstract final class AppIcons {
  static const Map<String, IconData> catalog = {
    'work': Icons.work_outline_rounded,
    'person': Icons.person_outline_rounded,
    'health': Icons.favorite_border_rounded,
    'fitness': Icons.fitness_center_rounded,
    'study': Icons.school_outlined,
    'book': Icons.menu_book_rounded,
    'cart': Icons.shopping_cart_outlined,
    'home': Icons.home_outlined,
    'money': Icons.account_balance_wallet_outlined,
    'food': Icons.restaurant_outlined,
    'travel': Icons.flight_takeoff_rounded,
    'family': Icons.family_restroom_rounded,
    'code': Icons.code_rounded,
    'music': Icons.music_note_outlined,
    'meditation': Icons.self_improvement_rounded,
    'sleep': Icons.bedtime_outlined,
    'water': Icons.water_drop_outlined,
    'pill': Icons.medication_outlined,
    'call': Icons.call_outlined,
    'idea': Icons.lightbulb_outline_rounded,
    'star': Icons.star_outline_rounded,
    'sun': Icons.wb_sunny_outlined,
    'pet': Icons.pets_outlined,
    'car': Icons.directions_car_outlined,
    'game': Icons.sports_esports_outlined,
    'brush': Icons.brush_outlined,
    'event': Icons.event_outlined,
    'label': Icons.label_outline_rounded,
  };

  static IconData of(String? key) => catalog[key] ?? Icons.label_outline_rounded;
}
