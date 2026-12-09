import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import '../../models/account.dart';
import '../../providers/mail_providers.dart';
import '../../services/cloud_autosync.dart';
import '../tb_theme.dart';

class SignatureScreen extends ConsumerStatefulWidget {
  final NexusMailAccount account;
  const SignatureScreen({super.key, required this.account});
  @override
  ConsumerState<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends ConsumerState<SignatureScreen> {
  late final TextEditingController _text = TextEditingController(text: widget.account.signature);
  late String _image = widget.account.signatureImage;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final x = await openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'Изображения', extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp']),
    ]);
    if (x == null) return;
    setState(() => _busy = true);
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}signatures');
      if (!await dir.exists()) await dir.create(recursive: true);
      final ext = x.name.contains('.') ? x.name.split('.').last.toLowerCase() : 'png';
      final dst = File('${dir.path}${Platform.pathSeparator}${widget.account.id}.$ext');
      await dst.writeAsBytes(await x.readAsBytes(), flush: true);
      if (mounted) setState(() => _image = dst.path);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    ref.read(accountsProvider.notifier).upsertAccount(
        widget.account.copyWith(signature: _text.text.trim(), signatureImage: _image));
    final cur = ref.read(currentAccountProvider);
    if (cur?.id == widget.account.id) {
      ref.read(currentAccountProvider.notifier).state =
          widget.account.copyWith(signature: _text.text.trim(), signatureImage: _image);
    }
    CloudAutoSync.schedule(ref);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Подпись сохранена — идёт синхронизация')));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Подпись · ${widget.account.email}'),
        actions: [IconButton(tooltip: 'Сохранить', icon: const Icon(Icons.check), onPressed: _save)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _text,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Текст подписи',
              hintText: 'С уважением,\nАлексей Елистратов\n+7 ...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _pickImage,
              icon: const Icon(Icons.image_outlined),
              label: const Text('Картинка подписи'),
            ),
            const SizedBox(width: 8),
            if (_image.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => setState(() => _image = ''),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Убрать'),
              ),
          ]),
          const SizedBox(height: 12),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_image.isNotEmpty && File(_image).existsSync())
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Tb.surface(context),
                border: Border.all(color: Tb.border(context)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Предпросмотр', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                const SizedBox(height: 8),
                if (_text.text.trim().isNotEmpty) Text(_text.text.trim()),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: Image.file(File(_image), fit: BoxFit.contain),
                ),
              ]),
            ),
          const SizedBox(height: 12),
          Text('Подпись подставляется в новые письма этого ящика. Картинка отправляется '
              'внутри письма (inline), а не вложением.',
              style: TextStyle(fontSize: 12, color: Tb.muted(context))),
        ],
      ),
    );
  }
}
