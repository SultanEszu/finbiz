import 'package:finbiz/core/theme/app_theme.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.child});

  final Widget child;

  static const _destinations = <({String path, String label, IconData icon})>[
    (path: '/dashboard', label: 'Dashboard', icon: Icons.home_outlined),
    (path: '/transactions', label: 'Transaksi', icon: Icons.payments_outlined),
    (
      path: '/business-category',
      label: 'Kategori UMKM',
      icon: Icons.storefront_outlined,
    ),
    (
      path: '/products',
      label: 'Produk & Stok',
      icon: Icons.inventory_2_outlined,
    ),
    (path: '/reports', label: 'Laporan', icon: Icons.analytics_outlined),
    (path: '/settings', label: 'Pengaturan', icon: Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).matchedLocation;
    final selectedIndex = _selectedIndex(location);
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    final isPrototypeTestMode =
        ref.watch(financeRepositoryProvider).value?.isPrototypeTestMode ??
        false;

    return Scaffold(
      body: Column(
        children: [
          if (isPrototypeTestMode)
            Container(
              width: double.infinity,
              color: Colors.amber.shade100,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: const Row(
                children: [
                  Icon(Icons.science_outlined, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'TEST_FINBIZ aktif · Data simulasi tersimpan terpisah untuk akun prototype',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isWide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: selectedIndex,
                        onDestinationSelected: (index) =>
                            context.go(_destinations[index].path),
                        labelType: NavigationRailLabelType.all,
                        backgroundColor: Colors.white,
                        indicatorColor: AppTheme.primaryBlue.withValues(
                          alpha: 0.1,
                        ),
                        selectedIconTheme: const IconThemeData(
                          color: AppTheme.primaryBlue,
                        ),
                        selectedLabelTextStyle: const TextStyle(
                          color: AppTheme.primaryBlue,
                          fontWeight: FontWeight.w700,
                        ),
                        destinations: _destinations
                            .map(
                              (item) => NavigationRailDestination(
                                icon: Icon(item.icon),
                                selectedIcon: Icon(item.icon),
                                label: Text(item.label),
                              ),
                            )
                            .toList(),
                      ),
                      const VerticalDivider(width: 1, thickness: 1),
                      Expanded(child: child),
                    ],
                  )
                : child,
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : _MobileNavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: (index) =>
                  context.go(_destinations[index].path),
            ),
    );
  }

  int _selectedIndex(String location) {
    if (location.startsWith('/business-activity')) return 1;
    if (location.startsWith('/business-profile') ||
        location.startsWith('/categories')) {
      return 2;
    }
    if (location.startsWith('/stock-history')) return 3;
    if (location.startsWith('/debts') ||
        location.startsWith('/budgets') ||
        location.startsWith('/savings') ||
        location.startsWith('/excel-import') ||
        location.startsWith('/admin/') ||
        location.startsWith('/creator/')) {
      return 5;
    }
    final index = _destinations.indexWhere(
      (item) => location.startsWith(item.path),
    );
    return index < 0 ? 0 : index;
  }
}

class _MobileNavigationBar extends StatelessWidget {
  const _MobileNavigationBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppTheme.border)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            for (var index = 0; index < HomeShell._destinations.length; index++)
              Expanded(
                child: _MobileNavigationDestination(
                  destination: HomeShell._destinations[index],
                  selected: index == selectedIndex,
                  onTap: () => onDestinationSelected(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MobileNavigationDestination extends StatelessWidget {
  const _MobileNavigationDestination({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final ({String path, String label, IconData icon}) destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foregroundColor = selected
        ? AppTheme.primaryBlue
        : AppTheme.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 48,
                height: 28,
                decoration: BoxDecoration(
                  color: selected
                      ? AppTheme.primaryBlue.withValues(alpha: 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(destination.icon, size: 20, color: foregroundColor),
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  destination.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: foregroundColor,
                    fontSize: 9.5,
                    height: 1.1,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
