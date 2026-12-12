library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// `export function gridLayoutVersion(): number`.
final gridLayoutVersionProvider =
    NotifierProvider<GridLayoutVersionController, int>(
      GridLayoutVersionController.new,
    );

class GridLayoutVersionController extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// `export function bumpGridLayout(): void`.
void bumpGridLayout(dynamic ref) =>
    ref.read(gridLayoutVersionProvider.notifier).bump();
