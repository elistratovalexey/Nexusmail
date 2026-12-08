import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProgressState {
  final double value;
  final String label;
  final bool busy;
  const ProgressState({this.value = 1, this.label = 'Готово', this.busy = false});
}

class ProgressNotifier extends StateNotifier<ProgressState> {
  ProgressNotifier() : super(const ProgressState());

  int _total = 1;
  int _done = 0;

  void begin(String label, {int total = 1}) {
    _total = total < 1 ? 1 : total;
    _done = 0;
    state = ProgressState(value: 0.03, label: label, busy: true);
  }

  void step(String label) {
    _done++;
    final v = (_done / _total).clamp(0.0, 1.0);
    state = ProgressState(value: v, label: label, busy: _done < _total);
  }

  void set(double v, String label) {
    final c = v.clamp(0.0, 1.0);
    state = ProgressState(value: c, label: label, busy: c < 1);
  }

  void finish([String label = 'Готово']) {
    state = ProgressState(value: 1, label: label, busy: false);
  }
}

final progressProvider =
    StateNotifierProvider<ProgressNotifier, ProgressState>((ref) => ProgressNotifier());

final lastSyncProvider = StateProvider<DateTime?>((ref) => null);
