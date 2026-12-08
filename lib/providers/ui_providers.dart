import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final filterFocusProvider = Provider<FocusNode>((ref) {
  final n = FocusNode(debugLabel: 'quick-filter');
  ref.onDispose(n.dispose);
  return n;
});

final listFocusProvider = Provider<FocusNode>((ref) {
  final n = FocusNode(debugLabel: 'message-list');
  ref.onDispose(n.dispose);
  return n;
});
