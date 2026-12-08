import 'dart:io';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../services/file_opener.dart';
import '../../services/mail_dates.dart';

class AttachmentViewerScreen extends StatelessWidget {
  final String path;
  final String name;
  const AttachmentViewerScreen({super.key, required this.path, required this.name});

  String get _ext {
    final p = name.toLowerCase().split('.');
    return p.length > 1 ? p.last : '';
  }

  bool get _isImage =>
      const ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'].contains(_ext);
  bool get _isText =>
      const ['txt', 'csv', 'log', 'json', 'xml', 'eml', 'md', 'yml', 'yaml'].contains(_ext);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final file = File(path);
    return Scaffold(
      backgroundColor: _isImage ? const Color(0xFF0B0F14) : null,
      appBar: AppBar(
        title: Text(name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Открыть во внешней программе',
            icon: const Icon(Icons.open_in_new),
            onPressed: () async {
              final err = await FileOpener.open(path);
              if (err != null && context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text('Не удалось открыть: $err')));
              }
            },
          ),
          IconButton(
            tooltip: 'Поделиться',
            icon: const Icon(Icons.ios_share),
            onPressed: () => Share.shareXFiles([XFile(path)], text: name),
          ),
        ],
      ),
      body: !file.existsSync()
          ? const Center(child: Text('Файл не найден на устройстве'))
          : _isImage
              ? InteractiveViewer(
                  maxScale: 10,
                  minScale: 0.4,
                  child: Center(
                    child: Image.file(
                      file,
                      fit: BoxFit.contain,
                      errorBuilder: (c, e, st) => Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('Не удалось показать изображение: $e',
                            style: TextStyle(color: cs.error)),
                      ),
                    ),
                  ),
                )
              : _isText
                  ? FutureBuilder<String>(
                      future: file.readAsString(),
                      builder: (c, snap) {
                        if (snap.hasError) {
                          return Center(child: Text('Не удалось прочитать: ${snap.error}'));
                        }
                        if (!snap.hasData) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        return Scrollbar(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: SelectableText(
                              snap.data!,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.45),
                            ),
                          ),
                        );
                      },
                    )
                  : FutureBuilder<int>(
                      future: file.length(),
                      builder: (c, snap) {
                        final size = snap.data ?? 0;
                        final mod = file.lastModifiedSync();
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Icons.insert_drive_file_outlined, size: 64, color: cs.primary),
                              const SizedBox(height: 16),
                              Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                              const SizedBox(height: 8),
                              Text('${(size / 1024).toStringAsFixed(1)} КБ · ${MailDates.full(mod)}',
                                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              const SizedBox(height: 20),
                              const Text('Встроенный просмотр доступен для изображений и текста.',
                                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () async {
                                  final err = await FileOpener.open(path);
                                  if (err != null && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Не удалось открыть: $err')));
                                  }
                                },
                                icon: const Icon(Icons.open_in_new),
                                label: const Text('Открыть во внешней программе'),
                              ),
                            ]),
                          ),
                        );
                      },
                    ),
    );
  }
}
