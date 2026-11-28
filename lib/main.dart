import 'package:flutter/material.dart';
import 'app_state.dart';
import 'data/store.dart';
import 'ui/collect_tab.dart';
import 'ui/orders_tab.dart';
import 'ui/program_tab.dart';
import 'ui/settings_screen.dart';
import 'ui/summary_tab.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final s = AppState(SqliteStore());
  await s.load();
  runApp(KuraApp(s));
}

class KuraApp extends StatelessWidget {
  final AppState s;
  const KuraApp(this.s, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Кура Трекер',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.amber, brightness: Brightness.light),
        darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.amber, brightness: Brightness.dark),
        themeMode: ThemeMode.system,
        home: Home(s),
      );
}

class Home extends StatefulWidget {
  final AppState s;
  const Home(this.s, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int _i = 0;
  static const _tabs = ['Синхронизация', 'Сводка', 'Заказы', 'Программа'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.s.addListener(_onState);
  }

  /// После синхронизации приложение просит открыть «Сводку» (ТЗ 9).
  void _onState() {
    final t = widget.s.tabRequest;
    if (t != null && mounted) {
      widget.s.tabRequest = null;
      setState(() => _i = t);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.s.removeListener(_onState);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.s.refreshService();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      CollectTab(widget.s),
      SummaryTab(widget.s),
      OrdersTab(widget.s),
      ProgramTab(widget.s),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(_tabs[_i]), actions: [
        IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(widget.s)))),
      ]),
      body: IndexedStack(index: _i, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() => _i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.sync), label: 'Синхрон.'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Сводка'),
          NavigationDestination(icon: Icon(Icons.list), label: 'Заказы'),
          NavigationDestination(icon: Icon(Icons.flag), label: 'Программа'),
        ],
      ),
    );
  }
}
