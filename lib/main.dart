import 'package:flutter/material.dart';

void main() => runApp(const KuraApp());

class KuraApp extends StatelessWidget {
  const KuraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Кура Трекер',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.amber, brightness: Brightness.light),
        darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.amber, brightness: Brightness.dark),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _i = 0;
  static const _tabs = ['Сбор', 'Сводка', 'Заказы', 'Программа'];
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_tabs[_i])),
        body: Center(child: Text('${_tabs[_i]}: в разработке')),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (v) => setState(() => _i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.play_arrow), label: 'Сбор'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Сводка'),
            NavigationDestination(icon: Icon(Icons.list), label: 'Заказы'),
            NavigationDestination(icon: Icon(Icons.flag), label: 'Программа'),
          ],
        ),
      );
}
