import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../tb_theme.dart';

class ShortcutItem {
  final List<String> keys;
  final String label;
  const ShortcutItem(this.keys, this.label);
}

class ShortcutGroup {
  final String title;
  final IconData icon;
  final List<ShortcutItem> items;
  const ShortcutGroup(this.title, this.icon, this.items);
}

const shortcutGroups = <ShortcutGroup>[
  ShortcutGroup('Почта и синхронизация', Icons.mail_outline, [
    ShortcutItem(['Ctrl', 'N'], 'Написать письмо'),
    ShortcutItem(['F5'], 'Получить почту'),
    ShortcutItem(['Ctrl', '1'], 'Все входящие'),
    ShortcutItem(['Ctrl', '2'], 'Непрочитанные'),
    ShortcutItem(['Ctrl', '3'], 'Со звездой'),
    ShortcutItem(['Ctrl', '4'], 'Сегодня'),
  ]),
  ShortcutGroup('Навигация по списку', Icons.list_alt, [
    ShortcutItem(['F'], 'Следующее письмо'),
    ShortcutItem(['B'], 'Предыдущее письмо'),
    ShortcutItem(['Space'], 'Следующее непрочитанное'),
    ShortcutItem(['Esc'], 'Закрыть письмо / снять выделение'),
    ShortcutItem(['Двойной клик'], 'Открыть письмо отдельным экраном'),
    ShortcutItem(['Правый клик'], 'Контекстное меню письма'),
    ShortcutItem(['Долгое нажатие'], 'Режим множественного выбора'),
  ]),
  ShortcutGroup('Действия с письмом', Icons.bolt_outlined, [
    ShortcutItem(['Ctrl', 'R'], 'Ответить'),
    ShortcutItem(['Ctrl', 'Shift', 'R'], 'Ответить всем'),
    ShortcutItem(['Ctrl', 'L'], 'Переслать'),
    ShortcutItem(['M'], 'Прочитано / непрочитано'),
    ShortcutItem(['S'], 'Звезда'),
    ShortcutItem(['A'], 'Архивировать'),
    ShortcutItem(['J'], 'В спам'),
    ShortcutItem(['Del'], 'Удалить (7 секунд на отмену)'),
  ]),
  ShortcutGroup('Поиск', Icons.search, [
    ShortcutItem(['Ctrl', 'F'], 'Фильтр по загруженным письмам'),
    ShortcutItem(['Ctrl', 'Shift', 'K'], 'Быстрый фильтр'),
    ShortcutItem(['Ctrl', 'Shift', 'F'], 'Поиск по всем сохранённым письмам'),
  ]),
  ShortcutGroup('Окно написания', Icons.edit_outlined, [
    ShortcutItem(['Ctrl', 'Enter'], 'Отправить'),
    ShortcutItem(['Ctrl', 'Shift', 'Enter'], 'Отправить позже'),
    ShortcutItem(['Ctrl', 'S'], 'Сохранить черновик'),
    ShortcutItem(['Esc'], 'Закрыть с вопросом о черновике'),
  ]),
  ShortcutGroup('Справка', Icons.help_outline, [
    ShortcutItem(['?'], 'Эта справка'),
    ShortcutItem(['F1'], 'Эта справка'),
  ]),
];

class _Cap extends StatelessWidget {
  final String text;
  const _Cap(this.text);

  @override
  Widget build(BuildContext context) {
    final wide = text.length > 3;
    return Container(
      constraints: BoxConstraints(minWidth: wide ? 0 : 26),
      padding: EdgeInsets.symmetric(horizontal: wide ? 8 : 6, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Tb.surface(context), Tb.pane(context)],
        ),
        border: Border.all(color: Tb.border(context)),
        borderRadius: BorderRadius.circular(5),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .18), offset: const Offset(0, 1), blurRadius: 0),
        ],
      ),
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace',
              color: Tb.text(context))),
    );
  }
}

class ShortcutsSheet extends StatefulWidget {
  const ShortcutsSheet({super.key});
  @override
  State<ShortcutsSheet> createState() => _ShortcutsSheetState();
}

class _ShortcutsSheetState extends State<ShortcutsSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final groups = shortcutGroups
        .map((g) => ShortcutGroup(
              g.title,
              g.icon,
              g.items.where((i) =>
                  q.isEmpty ||
                  i.label.toLowerCase().contains(q) ||
                  i.keys.join(' ').toLowerCase().contains(q)).toList(),
            ))
        .where((g) => g.items.isNotEmpty)
        .toList();

    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Tb.accent(context).withValues(alpha: .22), Colors.transparent]),
          border: Border(bottom: BorderSide(color: Tb.border(context))),
        ),
        child: Row(children: [
          Icon(Icons.keyboard_outlined, color: Tb.accent(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Сочетания клавиш',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text('Работают в окне почты; в списке — однобуквенные команды',
                  style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
            ]),
          ),
          IconButton(
            tooltip: 'Скопировать список',
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            onPressed: () {
              final text = shortcutGroups
                  .map((g) => '${g.title}\n${g.items.map((i) => '  ${i.keys.join(' + ')} — ${i.label}').join('\n')}')
                  .join('\n\n');
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Список скопирован')));
            },
          ),
          IconButton(
            tooltip: 'Закрыть',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(
            hintText: 'Найти действие или клавишу…',
            prefixIcon: Icon(Icons.search, size: 16),
            prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: 24),
          ),
        ),
      ),
      Expanded(
        child: groups.isEmpty
            ? Center(child: Text('Ничего не найдено', style: TextStyle(color: Tb.muted(context))))
            : Scrollbar(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  children: groups.map((g) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Tb.surface(context),
                        border: Border.all(color: Tb.border(context)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: Row(children: [
                            Icon(g.icon, size: 15, color: Tb.accent(context)),
                            const SizedBox(width: 8),
                            Text(g.title.toUpperCase(),
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: .6,
                                    color: Tb.muted(context))),
                          ]),
                        ),
                        ...g.items.map((i) => Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              child: Row(children: [
                                Expanded(child: Text(i.label, style: const TextStyle(fontSize: 12.5))),
                                const SizedBox(width: 10),
                                Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  alignment: WrapAlignment.end,
                                  children: [
                                    for (var k = 0; k < i.keys.length; k++) ...[
                                      if (k > 0)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 4),
                                          child: Text('+',
                                              style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                                        ),
                                      _Cap(i.keys[k]),
                                    ],
                                  ],
                                ),
                              ]),
                            )),
                        const SizedBox(height: 8),
                      ]),
                    );
                  }).toList(),
                ),
              ),
      ),
    ]);
  }
}

Future<void> showShortcuts(BuildContext context) {
  final wide = MediaQuery.of(context).size.width >= 900;
  if (wide) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Tb.surface(ctx),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: Tb.border(ctx)),
        ),
        child: const SizedBox(width: 720, height: 620, child: ShortcutsSheet()),
      ),
    );
  }
  return Navigator.push(context, MaterialPageRoute(builder: (_) => const ShortcutsScreen()));
}

class ShortcutsScreen extends StatelessWidget {
  const ShortcutsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tb.surface(context),
      appBar: AppBar(title: const Text('Сочетания клавиш')),
      body: const ShortcutsSheet(),
    );
  }
}
