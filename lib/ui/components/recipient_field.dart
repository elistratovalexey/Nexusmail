import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/contacts_providers.dart';
import '../tb_theme.dart';

class RecipientField extends ConsumerStatefulWidget {
  final TextEditingController controller;
  final String label;
  final VoidCallback? onBook;
  final ValueChanged<String>? onChanged;

  const RecipientField({
    super.key,
    required this.controller,
    required this.label,
    this.onBook,
    this.onChanged,
  });

  @override
  ConsumerState<RecipientField> createState() => _RecipientFieldState();
}

class _RecipientFieldState extends ConsumerState<RecipientField> {
  final _focus = FocusNode();
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (mounted) setState(() => _open = _focus.hasFocus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  String get _token {
    final t = widget.controller.text;
    final i = t.lastIndexOf(RegExp(r'[,;]'));
    return (i >= 0 ? t.substring(i + 1) : t).trim().toLowerCase();
  }

  void _apply(String email) {
    final t = widget.controller.text;
    final i = t.lastIndexOf(RegExp(r'[,;]'));
    final head = i >= 0 ? t.substring(0, i + 1) : '';
    final next = head.isEmpty ? '$email, ' : '$head $email, ';
    widget.controller.text = next;
    widget.controller.selection = TextSelection.collapsed(offset: next.length);
    widget.onChanged?.call(next);
    setState(() => _open = false);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final token = _token;
    final contacts = ref.watch(contactsProvider);
    final matches = token.isEmpty
        ? const []
        : contacts
            .where((c) =>
                c.email.toLowerCase().contains(token) ||
                c.display.toLowerCase().contains(token))
            .take(5)
            .toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
        controller: widget.controller,
        focusNode: _focus,
        onChanged: (v) {
          widget.onChanged?.call(v);
          setState(() => _open = true);
        },
        decoration: InputDecoration(
          labelText: widget.label,
          border: const OutlineInputBorder(),
          suffixIcon: widget.onBook == null
              ? null
              : IconButton(tooltip: 'Адресная книга', icon: const Icon(Icons.contacts), onPressed: widget.onBook),
        ),
      ),
      if (_open && matches.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: Tb.surface(context),
            border: Border.all(color: Tb.border(context)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            children: matches
                .map((c) => InkWell(
                      onTap: () => _apply(c.email),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(children: [
                          Icon(Icons.person_outline, size: 15, color: Tb.muted(context)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('${c.display}  ·  ${c.email}',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5)),
                          ),
                        ]),
                      ),
                    ))
                .toList(),
          ),
        ),
    ]);
  }
}
