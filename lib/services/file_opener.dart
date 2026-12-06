import 'dart:io';
import 'package:open_filex/open_filex.dart';

class FileOpener {
  static bool get isDesktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static Future<String?> open(String path) async {
    final f = File(path);
    if (!await f.exists()) return 'файл не найден';
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final r = await OpenFilex.open(path);
        if (r.type == ResultType.done) return null;
        return r.message.isEmpty ? 'нет приложения для этого типа файла' : r.message;
      }
      if (Platform.isWindows) {
        final r = await Process.run('cmd', ['/c', 'start', '', path]);
        if (r.exitCode == 0) return null;
        final r2 = await Process.run('rundll32', ['url.dll,FileProtocolHandler', path]);
        return r2.exitCode == 0 ? null : 'система не открыла файл';
      }
      if (Platform.isMacOS) {
        final r = await Process.run('open', [path]);
        return r.exitCode == 0 ? null : 'система не открыла файл';
      }
      final r = await Process.run('xdg-open', [path]);
      return r.exitCode == 0 ? null : 'система не открыла файл';
    } catch (e) {
      return '$e';
    }
  }

  static Future<String?> reveal(String path) async {
    final f = File(path);
    if (!await f.exists()) return 'файл не найден';
    try {
      if (Platform.isWindows) {
        await Process.run('explorer', ['/select,', path]);
        return null;
      }
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
        return null;
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', [f.parent.path]);
        return null;
      }
      return 'доступно только на компьютере';
    } catch (e) {
      return '$e';
    }
  }
}
