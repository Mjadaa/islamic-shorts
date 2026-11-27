import 'package:flutter/material.dart';

/// Bottom-tab shell: اليوم · مقاطع · المكتبة · المحفوظات. Pages keep their state.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.pages, this.initialIndex = 0, this.banner, this.onTabChanged});

  /// Exactly four pages, in tab order.
  final List<Widget> pages;
  final int initialIndex;

  /// Optional widget shown above the body (e.g. the update banner).
  final Widget? banner;

  final ValueChanged<int>? onTabChanged;

  static const labels = ['اليوم', 'مقاطع', 'المكتبة', 'المحفوظات'];
  static const icons = [Icons.wb_twilight_outlined, Icons.play_circle_outline, Icons.menu_book_outlined, Icons.bookmark_border];
  static const reelsTab = 1;

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> {
  late int _index = widget.initialIndex;

  void select(int i) {
    setState(() => _index = i);
    widget.onTabChanged?.call(i);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          if (widget.banner != null) widget.banner!,
          Expanded(child: IndexedStack(index: _index, children: widget.pages)),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: select,
        destinations: [
          for (var i = 0; i < AppShell.labels.length; i++)
            NavigationDestination(icon: Icon(AppShell.icons[i]), label: AppShell.labels[i]),
        ],
      ),
    );
  }
}
