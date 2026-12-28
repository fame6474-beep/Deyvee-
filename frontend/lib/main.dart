import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'models/models.dart';
import 'screens/billing_screen.dart';
import 'screens/crm_vendors_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/kot_screen.dart';
import 'screens/login_screen.dart';
import 'screens/pos_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';
import 'state/pos_store.dart';
import 'theme/stitch_theme.dart';
import 'widgets/petpooja_dialogs.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => POSStore()..initialize()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Deyvee Hotel Restaurant POS',
      debugShowCheckedModeBanner: false,
      theme: buildStitchLightTheme(),
      home: const RootGate(),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    if (!store.isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final guestTable = Uri.base.queryParameters['table']?.trim();
    if (guestTable != null && guestTable.isNotEmpty) {
      final matchedTable = store.restaurantTables
          .where((t) => t.toLowerCase() == guestTable.toLowerCase())
          .firstOrNull;
      if (matchedTable != null) {
        return CustomerQRMenuPreviewDialog(
          tableNumber: matchedTable,
          embeddedPage: true,
        );
      }
    }
    if (store.currentUser == null) {
      return const LoginScreen();
    }
    return const MainLayout();
  }
}

class _TopTabEntry {
  final Widget page;
  final IconData icon;
  final String label;

  const _TopTabEntry({
    required this.page,
    required this.icon,
    required this.label,
  });
}

class MainLayout extends StatelessWidget {
  const MainLayout({super.key});

  void _showNotificationsDialog(BuildContext context, POSStore store) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Notifications & Alerts'),
            TextButton(
              onPressed: () {
                store.markAllNotificationsRead();
                Navigator.pop(ctx);
              },
              child: const Text('Mark All Read'),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          height: 380,
          child: store.visibleNotifications.isEmpty
              ? const Center(
                  child: Text('No alerts yet.',
                      style: TextStyle(color: StitchColors.textMuted)),
                )
              : ListView.separated(
                  itemCount: store.visibleNotifications.length,
                  separatorBuilder: (_, _) =>
                      const Divider(color: StitchColors.outlineVariant),
                  itemBuilder: (_, i) {
                    final n = store.visibleNotifications[i];
                    final isReady = n.type == 'kot_ready';
                    final isPreparing = n.type == 'kot_preparing';
                    return ListTile(
                      tileColor: !n.isRead && (isReady || isPreparing)
                          ? (isReady
                              ? StitchColors.successBg.withValues(alpha: 0.45)
                              : StitchColors.warningBg.withValues(alpha: 0.45))
                          : null,
                      onTap: () => store.markNotificationRead(n.id),
                      leading: Icon(
                        n.type == 'low_stock'
                            ? Icons.warning_amber_rounded
                            : n.type == 'ai_reorder'
                                ? Icons.auto_awesome
                                : isReady
                                    ? Icons.room_service
                                    : isPreparing
                                        ? Icons.soup_kitchen
                                        : Icons.notifications_active,
                        color: n.type == 'low_stock'
                            ? StitchColors.primary
                            : isReady
                                ? StitchColors.success
                                : StitchColors.warning,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(n.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                          ),
                          if (!n.isRead)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isReady
                                    ? StitchColors.success
                                    : StitchColors.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'NEW',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        '${n.body}\n${DateFormat('hh:mm a').format(n.createdAt)}',
                        style: const TextStyle(
                            fontSize: 12, color: StitchColors.textMuted),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  List<_TopTabEntry> _buildTabs(UserRole role, int kotCount) {
    switch (role) {
      case UserRole.waiter:
        return [
          const _TopTabEntry(
            page: POSScreen(),
            icon: Icons.restaurant_menu,
            label: 'Take Order',
          ),
          _TopTabEntry(
            page: const KOTScreen(),
            icon: Icons.soup_kitchen,
            label: 'Kitchen KOT ($kotCount)',
          ),
          const _TopTabEntry(
            page: CRMOpsScreen(),
            icon: Icons.qr_code_2,
            label: 'Tables & CRM',
          ),
        ];

      case UserRole.kitchen:
        return [
          _TopTabEntry(
            page: const KOTScreen(),
            icon: Icons.soup_kitchen,
            label: 'Kitchen KOT ($kotCount)',
          ),
          const _TopTabEntry(
            page: InventoryScreen(),
            icon: Icons.inventory_2,
            label: 'Stock & Vendors',
          ),
        ];

      case UserRole.billing:
        return [
          const _TopTabEntry(
            page: BillingScreen(),
            icon: Icons.receipt_long,
            label: 'Bills & Receipts',
          ),
          const _TopTabEntry(
            page: POSScreen(),
            icon: Icons.restaurant_menu,
            label: 'Take Order',
          ),
          _TopTabEntry(
            page: const KOTScreen(),
            icon: Icons.soup_kitchen,
            label: 'Kitchen KOT ($kotCount)',
          ),
          const _TopTabEntry(
            page: CRMOpsScreen(),
            icon: Icons.qr_code_2,
            label: 'Tables & CRM',
          ),
        ];

      case UserRole.admin:
      case UserRole.superAdmin:
        return [
          const _TopTabEntry(
            page: POSScreen(),
            icon: Icons.restaurant_menu,
            label: 'Take Order',
          ),
          _TopTabEntry(
            page: const KOTScreen(),
            icon: Icons.soup_kitchen,
            label: 'Kitchen KOT ($kotCount)',
          ),
          const _TopTabEntry(
            page: BillingScreen(),
            icon: Icons.receipt_long,
            label: 'Bills & Receipts',
          ),
          const _TopTabEntry(
            page: InventoryScreen(),
            icon: Icons.inventory_2,
            label: 'Stock & Vendors',
          ),
          const _TopTabEntry(
            page: CRMOpsScreen(),
            icon: Icons.qr_code_2,
            label: 'Tables & CRM',
          ),
          const _TopTabEntry(
            page: ReportsScreen(),
            icon: Icons.analytics,
            label: 'Reports',
          ),
          const _TopTabEntry(
            page: SettingsScreen(),
            icon: Icons.settings,
            label: 'Admin & Sync',
          ),
        ];
    }
  }

  void _showOpenTablesDialog(BuildContext context, POSStore store) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.table_restaurant, color: StitchColors.warning),
            const SizedBox(width: 8),
            Text(
              'Running Open Tables (${store.openOrders.length})',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: store.openOrders.isEmpty
              ? const Text('No open running tables right now.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: store.openOrders.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 16, color: StitchColors.outlineVariant),
                  itemBuilder: (_, idx) {
                    final o = store.openOrders[idx];
                    final itemCount = o.items.fold<int>(
                        0, (s, i) => s + ((i['quantity'] as num?)?.toInt() ?? 1));
                    return Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${o.tableNumber} · ${o.id}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                '$itemCount item(s) · ₹${o.total.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: StitchColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (store.currentUser?.role.canTakeOrders ?? false)
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: StitchColors.success,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () {
                              Navigator.pop(ctx);
                              QuickAddToTableDialog.show(
                                  context, o.tableNumber);
                            },
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('Add Dishes'),
                          ),
                      ],
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _roleLabel(AppUser user) {
    if (user.role.isHidden) return 'Management';
    return user.role.label;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final user = store.currentUser!;
    final activeKotCount = store.kots
        .where((k) =>
            k.status == KOTStatus.pending || k.status == KOTStatus.preparing)
        .length;
    final tabs = _buildTabs(user.role, activeKotCount);
    final safeIndex = store.navIndex.clamp(0, tabs.length - 1);

    return Scaffold(
      backgroundColor: StitchColors.background,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (store.transportMode == SyncTransportMode.wifiLanFailover)
                  Container(
                    width: double.infinity,
                    color: StitchColors.warning,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.wifi, color: Colors.white, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'INTERNET FLUCTUATION — Working seamlessly over local Shop Wi-Fi Hub (${store.pendingCloudOutboxCount} queued for cloud).',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (store.transportMode == SyncTransportMode.offlineCached)
                  Container(
                    width: double.infinity,
                    color: StitchColors.error,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.wifi_off,
                            color: Colors.white, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'OFFLINE LOCAL CACHE — Connect to Internet or Shop Wi-Fi Hub (${store.pendingCloudOutboxCount} queued).',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Stitch Restaurant Operations Header (Single crisp bar + segmented pill nav)
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: StitchColors.surfaceWhite,
                    border: Border(
                      bottom: BorderSide(
                          color: StitchColors.borderSubtle, width: 1),
                    ),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1440),
                      child: LayoutBuilder(
                        builder: (context, headerBox) {
                          final compactTabs = tabs.length > 5 && headerBox.maxWidth < 1400;
                          final brandWidget = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: StitchColors.primary,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.restaurant,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 9),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: compactTabs
                                      ? 175
                                      : (MediaQuery.of(context).size.width - 102)
                                          .clamp(160.0, 280.0),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      store.settings.restaurantName ==
                                              'DEYVEE HOTEL'
                                          ? 'Deyvee Hotel Restaurant'
                                          : store.settings.restaurantName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: compactTabs ? 14 : 15.5,
                                        fontWeight: FontWeight.w800,
                                        color: StitchColors.textDark,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const Text(
                                      'Coastal Kitchen & POS Suite',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: StitchColors.outline,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );

                          final navPillsWidget = Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: StitchColors.surfaceLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: StitchColors.borderSubtle,
                                width: 1,
                              ),
                            ),
                            child: Wrap(
                              spacing: compactTabs ? 2 : 3,
                              runSpacing: 4,
                              children: List.generate(tabs.length, (i) {
                                final t = tabs[i];
                                final active = i == safeIndex;
                                return Material(
                                  color: active
                                      ? StitchColors.primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(7),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(7),
                                    onTap: () => store.setNavIndex(i),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                          horizontal: compactTabs ? 8 : 11,
                                          vertical: 6.5),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            t.icon,
                                            size: compactTabs ? 14.5 : 16,
                                            color: active
                                                ? Colors.white
                                                : StitchColors.textMuted,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            t.label,
                                            maxLines: 1,
                                            softWrap: false,
                                            style: TextStyle(
                                              fontSize: compactTabs ? 12 : 13,
                                              fontWeight: active
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                              color: active
                                                  ? Colors.white
                                                  : StitchColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          );

                          final userPillText = user.name.toLowerCase() ==
                                  _roleLabel(user).toLowerCase()
                              ? user.name
                              : (compactTabs
                                  ? user.name
                                  : '${user.name} · ${_roleLabel(user)}');

                          final rightUtilityWidget = Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                height: 32,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 9),
                                decoration: BoxDecoration(
                                  color: StitchColors.surfaceWhite,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: StitchColors.outlineVariant,
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7.5,
                                      height: 7.5,
                                      decoration: BoxDecoration(
                                        color: store.transportMode ==
                                                SyncTransportMode.cloudInternet
                                            ? StitchColors.success
                                            : (store.transportMode ==
                                                    SyncTransportMode
                                                        .wifiLanFailover
                                                ? StitchColors.warning
                                                : StitchColors.error),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      userPillText,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: StitchColors.textDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!compactTabs)
                                Text(
                                  DateFormat('HH:mm').format(DateTime.now()),
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: StitchColors.outline,
                                  ),
                                ),
                              if (store.openOrders.isNotEmpty)
                                Material(
                                  color: StitchColors.warningBg,
                                  borderRadius: BorderRadius.circular(8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () =>
                                        _showOpenTablesDialog(context, store),
                                    child: Container(
                                      height: 32,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 9),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: StitchColors.warning
                                              .withValues(alpha: 0.35),
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.table_restaurant,
                                            size: 14,
                                            color: StitchColors.warningText,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${store.openOrders.length} Open',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: StitchColors.warningText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    height: 32,
                                    width: 32,
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(32, 32),
                                        side: const BorderSide(
                                          color: StitchColors.outlineVariant,
                                          width: 1,
                                        ),
                                      ),
                                      onPressed: () => _showNotificationsDialog(
                                          context, store),
                                      child: const Icon(
                                        Icons.notifications_outlined,
                                        color: StitchColors.textMuted,
                                        size: 17,
                                      ),
                                    ),
                                  ),
                                  if (store.unreadNotifications > 0)
                                    Positioned(
                                      right: 1,
                                      top: 1,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: StitchColors.error,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '${store.unreadNotifications}',
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(
                                height: 32,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9),
                                    side: const BorderSide(
                                      color: StitchColors.outlineVariant,
                                    ),
                                  ),
                                  onPressed: () => store.logout(),
                                  icon: const Icon(Icons.logout, size: 14),
                                  label: const Text(
                                    'Sign Out',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ],
                          );

                          if (headerBox.maxWidth >= 1180) {
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                brandWidget,
                                Flexible(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: navPillsWidget,
                                    ),
                                  ),
                                ),
                                rightUtilityWidget,
                              ],
                            );
                          }

                          return Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              brandWidget,
                              navPillsWidget,
                              rightUtilityWidget,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: Column(
              children: [
                if (store.activeWaiterFoodAlerts.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: store.activeWaiterFoodAlerts.any(
                              (a) => a.type == 'kot_ready')
                          ? StitchColors.successBg
                          : StitchColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: store.activeWaiterFoodAlerts.any(
                                (a) => a.type == 'kot_ready')
                            ? StitchColors.success
                            : StitchColors.warning,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          store.activeWaiterFoodAlerts.any(
                                  (a) => a.type == 'kot_ready')
                              ? Icons.room_service
                              : Icons.soup_kitchen,
                          color: store.activeWaiterFoodAlerts.any(
                                  (a) => a.type == 'kot_ready')
                              ? StitchColors.successText
                              : StitchColors.warningText,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                store.activeWaiterFoodAlerts.first.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                  color: store.activeWaiterFoodAlerts.any(
                                          (a) => a.type == 'kot_ready')
                                      ? StitchColors.successText
                                      : StitchColors.warningText,
                                ),
                              ),
                              Text(
                                store.activeWaiterFoodAlerts.first.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: store.activeWaiterFoodAlerts.any(
                                          (a) => a.type == 'kot_ready')
                                      ? StitchColors.successText
                                      : StitchColors.warningText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (store.activeWaiterFoodAlerts.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: TextButton(
                              onPressed: () =>
                                  _showNotificationsDialog(context, store),
                              child: Text(
                                  '+${store.activeWaiterFoodAlerts.length - 1} more'),
                            ),
                          ),
                        TextButton(
                          onPressed: () => store.markNotificationRead(
                              store.activeWaiterFoodAlerts.first.id),
                          child: const Text('Acknowledge'),
                        ),
                      ],
                    ),
                  ),
                Expanded(child: tabs[safeIndex].page),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
