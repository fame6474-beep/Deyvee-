import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/admin_dialogs.dart';
import '../widgets/petpooja_dialogs.dart';
import '../widgets/qr_code_box.dart';
import '../widgets/receipt_dialog.dart';

class POSScreen extends StatefulWidget {
  const POSScreen({super.key});

  @override
  State<POSScreen> createState() => _POSScreenState();
}

class _POSScreenState extends State<POSScreen> {
  late bool _showTableFirst;
  String _tableFilter = 'All'; // 'All' | 'Occupied' | 'Available'
  String _zoneFilter = 'All';
  final _tableBoardScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    final role = context.read<POSStore>().currentUser?.role;
    _showTableFirst = role == UserRole.waiter;
  }

  @override
  void dispose() {
    _tableBoardScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _onWaiterTableSelected(
      BuildContext context, POSStore store, String table) async {
    if (!store.canCurrentUserAccessTable(table)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: StitchColors.error,
          content: Text(
              'Access restricted for zone "${store.areaForTable(table)}".'),
        ),
      );
      return;
    }
    if (store.isTableLockedByAnotherWaiter(table)) {
      final owner = store.waiterOwnerNameForTable(table) ?? 'another waiter';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: StitchColors.error,
          content: Text(
              '$table is serving $owner\'s customer until that bill is paid.'),
        ),
      );
      return;
    }

    final openOrder = store.openOrderForTable(table);
    if (openOrder == null) {
      store.dismissPaidTableState(table);
      store.startNewCustomerOnTable(table);
      setState(() => _showTableFirst = false);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('$table selected — tap dishes or type Short Code'),
          ),
        );
      }
      return;
    }

    final guestNameCtrl = TextEditingController();
    final guestPhoneCtrl = TextEditingController();
    String? phoneErr;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.table_restaurant, color: StitchColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$table · Choose Order Action',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: StitchColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                      border:
                          Border.all(color: StitchColors.warning, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Running Order · ${openOrder.id}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: StitchColors.warningText,
                              ),
                            ),
                            Text(
                              '₹${openOrder.total.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w800,
                                color: StitchColors.warningText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${openOrder.items.fold<int>(0, (s, i) => s + ((i['quantity'] as num?)?.toInt() ?? 1))} item(s) ordered${openOrder.customerName.isNotEmpty ? " · ${openOrder.customerName}" : ""}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: StitchColors.warningText,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),

                  // Option 1: Existing Customer (table already has a running bill)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StitchColors.success,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 54),
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                    ),
                    onPressed: () {
                      store.selectExistingCustomerOnTable(table);
                      Navigator.pop(ctx);
                      setState(() => _showTableFirst = false);
                    },
                    icon: const Icon(Icons.add_circle_outline, size: 22),
                    label: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add New Dishes (Existing Customer)',
                          style: TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Append more items to ${openOrder.id}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                // Option 2: New Customer
                StatefulBuilder(
                  builder: (ctx, setFormState) {
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: StitchColors.surfaceLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: StitchColors.outlineVariant, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Start Order for New Customer',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: StitchColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Creates a separate bill on $table so guests do not mix.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: StitchColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: guestNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Guest Name (Optional)',
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: guestPhoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'Phone Number (Optional)',
                              hintText: '10-digit mobile number',
                              isDense: true,
                              errorText: phoneErr,
                            ),
                            onChanged: (_) => setFormState(() {}),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                            ),
                            onPressed: () {
                              final rawPhone = guestPhoneCtrl.text.trim();
                              if (rawPhone.isNotEmpty) {
                                final digits =
                                    rawPhone.replaceAll(RegExp(r'\D'), '');
                                if (digits != rawPhone ||
                                    digits.length < 10 ||
                                    digits.length > 13) {
                                  setFormState(() => phoneErr =
                                      'Enter valid 10–13 digit mobile number');
                                  return;
                                }
                              }
                              store.startNewCustomerOnTable(
                                table,
                                guestName: guestNameCtrl.text,
                                guestPhone: rawPhone,
                              );
                              Navigator.pop(ctx);
                              setState(() => _showTableFirst = false);
                            },
                            icon: const Icon(Icons.person_add_alt_1, size: 20),
                            label: const Text('New Customer · Open Menu'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  ({Color bg, Color border, Color text, String label, IconData icon})
      _tableStateVisual(POSStore store, String table) {
    final openOrder = store.openOrderForTable(table);
    final elapsedMins = openOrder != null
        ? DateTime.now()
            .difference(openOrder.createdAt)
            .inMinutes
            .clamp(0, 999999)
        : 0;
    final elapsedLabel = elapsedMins >= 1440
        ? '${elapsedMins ~/ 1440}d'
        : (elapsedMins >= 60 ? '${elapsedMins ~/ 60}h' : '${elapsedMins}m');
    switch (store.tableStatus(table)) {
      case TableVisualStatus.runningKot:
        return (
          bg: StitchColors.surfaceWhite,
          border: const Color(0xFFD97706),
          text: StitchColors.warningText,
          label: 'Cooking · $elapsedLabel',
          icon: Icons.soup_kitchen,
        );
      case TableVisualStatus.running:
        return (
          bg: StitchColors.surfaceWhite,
          border: StitchColors.primary,
          text: StitchColors.primary,
          label: 'Running · $elapsedLabel',
          icon: Icons.people,
        );
      case TableVisualStatus.printed:
        return (
          bg: StitchColors.surfaceWhite,
          border: StitchColors.success,
          text: StitchColors.successText,
          label: 'Ready to Pay · $elapsedLabel',
          icon: Icons.receipt_long,
        );
      case TableVisualStatus.paid:
        return (
          bg: StitchColors.surfaceWhite,
          border: const Color(0xFFEA580C),
          text: const Color(0xFF9A3412),
          label: 'Paid · Tap for New',
          icon: Icons.verified,
        );
      case TableVisualStatus.blank:
        return (
          bg: StitchColors.surfaceWhite,
          border: StitchColors.borderSubtle,
          text: StitchColors.textMuted,
          label: 'Available',
          icon: Icons.table_restaurant,
        );
    }
  }

  Widget _legendDot(Color dotColor, Color border, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
            border: Border.all(color: border, width: 1),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: StitchColors.textDark,
          ),
        ),
      ],
    );
  }

  Widget _buildTableBoardView(BuildContext context, POSStore store) {
    final extraOpenTables = store.openOrders
        .map((o) => o.tableNumber)
        .where((t) => !store.restaurantTables.contains(t));
    final allTables = [...store.restaurantTables, ...extraOpenTables];
    final zones = ['All', ...store.tableZones];
    final activeZones = _zoneFilter == 'All'
        ? store.tableZones
        : store.tableZones.where((z) => z == _zoneFilter).toList();
    final canSettle = store.currentUser?.role.canSettleBills ?? false;
    final availableCount =
        allTables.where((t) => store.openOrderForTable(t) == null).length;
    final occupiedCount = allTables.length - availableCount;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1100
            ? 4
            : (constraints.maxWidth >= 760
                ? 3
                : (constraints.maxWidth >= 480 ? 2 : 1));
        return CustomScrollView(
          key: ValueKey('board-$_zoneFilter-$_tableFilter'),
          controller: _tableBoardScrollCtrl,
          primary: false,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 14,
                      runSpacing: 12,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Table View & Floor Zones',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: StitchColors.textDark,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Tap any table to start a new order or add items to an open check.',
                              style: TextStyle(
                                color: StitchColors.textMuted,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            // Segmented Zone Tabs (matches Stitch Waiter Floor Tables)
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: StitchColors.surfaceWhite,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: StitchColors.borderSubtle),
                              ),
                              child: Wrap(
                                spacing: 3,
                                runSpacing: 4,
                                children: zones.map((z) {
                                  final selected = _zoneFilter == z;
                                  final label =
                                      z == 'All' ? 'All Zones' : z;
                                  return Material(
                                    color: selected
                                        ? StitchColors.primarySoftBg
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(7),
                                      onTap: () {
                                        setState(() => _zoneFilter = z);
                                        if (_tableBoardScrollCtrl.hasClients) {
                                          _tableBoardScrollCtrl.jumpTo(0);
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 11, vertical: 6),
                                        child: Text(
                                          label,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: selected
                                                ? StitchColors.primary
                                                : StitchColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 38)),
                              onPressed: () {
                                store.setOrderType('Delivery');
                                setState(() => _showTableFirst = false);
                              },
                              icon: const Icon(Icons.delivery_dining, size: 17),
                              label: const Text('Delivery'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 38)),
                              onPressed: () {
                                store.setOrderType('Pick Up');
                                setState(() => _showTableFirst = false);
                              },
                              icon: const Icon(Icons.takeout_dining, size: 17),
                              label: const Text('Pick Up'),
                            ),
                            if (store.isAdmin)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(0, 38)),
                                onPressed: () =>
                                    ManageTablesAndCategoriesDialog.show(
                                        context),
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Manage Tables'),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: StitchColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: StitchColors.borderSubtle),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 14,
                        runSpacing: 10,
                        children: [
                          Wrap(
                            spacing: 16,
                            runSpacing: 8,
                            children: [
                              _legendDot(StitchColors.surfaceHigh,
                                  StitchColors.outline, 'Available ($availableCount)'),
                              _legendDot(const Color(0xFFD97706),
                                  StitchColors.warning, 'Cooking / Occupied ($occupiedCount)'),
                              _legendDot(StitchColors.primary,
                                  StitchColors.primaryDark, 'Running'),
                              _legendDot(StitchColors.success,
                                  StitchColors.successText, 'Ready to Pay'),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: StitchColors.surfaceLow,
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: StitchColors.borderSubtle),
                            ),
                            child: Wrap(
                              spacing: 2,
                              children:
                                  ['All', 'Occupied', 'Available'].map((f) {
                                final selected = _tableFilter == f;
                                return Material(
                                  color: selected
                                      ? StitchColors.primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () {
                                      setState(() => _tableFilter = f);
                                      if (_tableBoardScrollCtrl.hasClients) {
                                        _tableBoardScrollCtrl.jumpTo(0);
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      child: Text(
                                        f,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: selected
                                              ? Colors.white
                                              : StitchColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final zone in activeZones) ...[
              ...() {
                final zoneTables = allTables.where((t) {
                  if (store.areaForTable(t) != zone) return false;
                  final isOccupied = store.openOrderForTable(t) != null;
                  if (_tableFilter == 'Occupied') return isOccupied;
                  if (_tableFilter == 'Available') return !isOccupied;
                  return true;
                }).toList();
                if (zoneTables.isEmpty) {
                  return const <Widget>[];
                }
                return <Widget>[
                  SliverPadding(
                    key: ValueKey('zone-hdr-$zone'),
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 10),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Text(
                            zone,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: StitchColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: StitchColors.surfaceLow,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${zoneTables.length} tables',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: StitchColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    key: ValueKey('zone-grid-$zone'),
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisExtent: 174,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (_, idx) {
                          final t = zoneTables[idx];
                          final openOrder = store.openOrderForTable(t);
                          final isOccupied = openOrder != null;
                          final vis = _tableStateVisual(store, t);
                          final lockedByOther =
                              store.isTableLockedByAnotherWaiter(t);
                          final restrictedArea =
                              !store.canCurrentUserAccessTable(t);
                          final waiterOwner = store.waiterOwnerNameForTable(t);
                          final itemCount = openOrder?.items.fold<int>(
                                  0,
                                  (s, i) =>
                                      s +
                                      ((i['quantity'] as num?)?.toInt() ?? 1)) ??
                              0;
                          final status = store.tableStatus(t);
                          final pillBg = lockedByOther
                              ? StitchColors.errorBg
                              : (status == TableVisualStatus.runningKot
                                  ? StitchColors.warningBg
                                  : (status == TableVisualStatus.running
                                      ? StitchColors.primaryContainer
                                      : (status == TableVisualStatus.printed
                                          ? StitchColors.successBg
                                          : (status == TableVisualStatus.paid
                                              ? const Color(0xFFFFEDD5)
                                              : StitchColors.surfaceLow))));

                          return Opacity(
                            key: ValueKey('table-tile-$t'),
                            opacity: restrictedArea ? 0.55 : 1.0,
                            child: Material(
                              color: StitchColors.surfaceWhite,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () =>
                                    _onWaiterTableSelected(context, store, t),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: lockedByOther
                                          ? StitchColors.error
                                          : vis.border,
                                      width: isOccupied ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  t,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 16.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: status ==
                                                            TableVisualStatus
                                                                .running
                                                        ? StitchColors.primary
                                                        : StitchColors.textDark,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: pillBg,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  lockedByOther
                                                      ? 'Locked'
                                                      : vis.label,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: lockedByOther
                                                        ? StitchColors.errorText
                                                        : vis.text,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            isOccupied
                                                ? '$zone · ${openOrder.paxCount} guests · ${itemCount == 1 ? '1 item' : '$itemCount items'}${waiterOwner != null ? " · $waiterOwner" : ""}'
                                                : (restrictedArea
                                                    ? 'Zone restricted'
                                                    : '$zone · Ready for seating'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: StitchColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (isOccupied)
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              '₹${openOrder.total.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w800,
                                                color: StitchColors.textDark,
                                              ),
                                            ),
                                            if (canSettle)
                                              InkWell(
                                                onTap: () async {
                                                  await store.markBillPrinted(
                                                      openOrder.id);
                                                  if (!context.mounted) {
                                                    return;
                                                  }
                                                  await ReceiptPreviewDialog
                                                      .show(context, openOrder);
                                                },
                                                child: const Icon(
                                                  Icons.print_outlined,
                                                  size: 18,
                                                  color:
                                                      StitchColors.textMuted,
                                                ),
                                              ),
                                          ],
                                        ),
                                      Container(
                                        width: double.infinity,
                                        height: 36,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: !isOccupied
                                              ? StitchColors.surfaceLow
                                              : (status ==
                                                      TableVisualStatus.printed
                                                  ? StitchColors.surfaceWhite
                                                  : (lockedByOther
                                                      ? StitchColors.errorBg
                                                      : StitchColors.primary)),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: (!isOccupied ||
                                                  status ==
                                                      TableVisualStatus.printed)
                                              ? Border.all(
                                                  color: StitchColors
                                                      .borderSubtle,
                                                )
                                              : null,
                                        ),
                                        child: Text(
                                          !isOccupied
                                              ? 'Start Order'
                                              : (lockedByOther
                                                  ? 'Occupied ($waiterOwner)'
                                                  : (status ==
                                                          TableVisualStatus
                                                              .printed
                                                      ? 'View Bill'
                                                      : 'Open Order')),
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: !isOccupied
                                                ? StitchColors.textDark
                                                : (status ==
                                                        TableVisualStatus
                                                            .printed
                                                    ? StitchColors.textDark
                                                    : (lockedByOther
                                                        ? StitchColors.errorText
                                                        : Colors.white)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        childCount: zoneTables.length,
                      ),
                    ),
                  ),
                ];
              }(),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    if (_showTableFirst) {
      return _buildTableBoardView(context, store);
    }

    final width = MediaQuery.of(context).size.width;
    final height = MediaQuery.of(context).size.height;
    if (width >= 940) {
      final bannerOffset =
          store.transportMode == SyncTransportMode.wifiLanFailover ? 34.0 : 0.0;
      final cartViewportHeight =
          (height - 108.0 - bannerOffset).clamp(420.0, 960.0);
      final showCategorySidebar = width >= 1120;
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showCategorySidebar) ...[
              SizedBox(
                width: 184,
                height: cartViewportHeight,
                child: _StitchCategorySidebar(
                  onOpenTables: () => setState(() => _showTableFirst = true),
                ),
              ),
              const SizedBox(width: 16),
            ],
            Expanded(
              flex: 7,
              child: SizedBox(
                height: cartViewportHeight,
                child: ProductGrid(
                  onOpenTables: () => setState(() => _showTableFirst = true),
                  hideCategoryPills: showCategorySidebar,
                ),
              ),
            ),
            const SizedBox(width: 20),
            SizedBox(
              width: width >= 1240 ? 440 : 380,
              height: cartViewportHeight,
              child: const CartSection(),
            ),
          ],
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.grid_view), text: 'Menu & Dishes'),
              Tab(icon: Icon(Icons.receipt_long), text: 'Active Order'),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: TabBarView(
                children: [
                  ProductGrid(
                    onOpenTables: () => setState(() => _showTableFirst = true),
                  ),
                  const CartSection(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StitchCategorySidebar extends StatelessWidget {
  final VoidCallback? onOpenTables;

  const _StitchCategorySidebar({this.onOpenTables});

  int _countForCategory(POSStore store, String cat) {
    if (cat == 'All') return store.allProducts.length;
    if (cat == 'Favorites') {
      return store.allProducts.where((p) => p.isFavorite).length;
    }
    return store.allProducts.where((p) => p.category == cat).length;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final categories = [
      'All',
      'Favorites',
      ...store.currentCategories
          .where((c) => c != 'All' && c != 'Favorites'),
    ];
    final currentZone = store.areaForTable(store.activeTable);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'CATEGORIES',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: StitchColors.outline,
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, idx) {
              final cat = categories[idx];
              final active = store.selectedCategory == cat;
              final count = _countForCategory(store, cat);
              final isFav = cat == 'Favorites';
              return Material(
                color: active
                    ? StitchColors.primarySoftBg
                    : StitchColors.surfaceWhite,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => store.setCategory(cat),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 11, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: active
                            ? StitchColors.primary
                            : StitchColors.borderSubtle,
                        width: active ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (isFav) ...[
                          Icon(
                            Icons.star,
                            size: 14,
                            color: active
                                ? StitchColors.primary
                                : StitchColors.warning,
                          ),
                          const SizedBox(width: 5),
                        ],
                        Expanded(
                          child: Text(
                            cat,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w600,
                              color: active
                                  ? StitchColors.primary
                                  : StitchColors.textDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? StitchColors.primary
                                : StitchColors.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: StitchColors.surfaceWhite,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: StitchColors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Current Table',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: StitchColors.outline,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      store.activeTable,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '${store.activePaxCount} Guests · $currentZone',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: StitchColors.textMuted,
                ),
              ),
              if (onOpenTables != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 32,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      side: const BorderSide(color: StitchColors.borderSubtle),
                    ),
                    onPressed: onOpenTables,
                    icon: const Icon(Icons.swap_horiz, size: 14),
                    label: const Text(
                      'Change Table',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class ProductGrid extends StatefulWidget {
  final VoidCallback? onOpenTables;
  final bool hideCategoryPills;

  const ProductGrid({
    super.key,
    this.onOpenTables,
    this.hideCategoryPills = false,
  });

  @override
  State<ProductGrid> createState() => _ProductGridState();
}

class _ProductGridState extends State<ProductGrid> {
  final _searchCtrl = TextEditingController();
  final _shortCodeCtrl = TextEditingController();
  int _searchFieldVersion = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _shortCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitShortCode(BuildContext context, POSStore store) async {
    final code = _shortCodeCtrl.text.trim();
    if (code.isEmpty) return;
    final res = store.addByShortCode(code);
    if (res.product == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('No dish found for Short Code "$code".'),
        ),
      );
      return;
    }
    _shortCodeCtrl.clear();
    if (!res.addedDirectly) {
      await _handleAddProduct(context, res.product!, forceDialog: true);
    } else {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(milliseconds: 900),
            content: Text('Added #${res.product!.shortCode} ${res.product!.name}'),
          ),
        );
    }
  }

  void _openTableBoardModal(BuildContext context, POSStore store) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.table_restaurant, color: StitchColors.primary),
                SizedBox(width: 10),
                Text('Select Table Number'),
              ],
            ),
            if (store.isAdmin)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  ManageTablesAndCategoriesDialog.show(context);
                },
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Manage'),
              ),
          ],
        ),
        content: SizedBox(
          width: 580,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: store.restaurantTables.map((t) {
              final openOrder = store.openOrderForTable(t);
              final isSelected = store.activeTable == t;
              final isOccupied = openOrder != null;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  final ok = store.setTable(t);
                  Navigator.pop(ctx);
                  if (!ok && store.lastLockNotice != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: StitchColors.error,
                        content: Text(store.lastLockNotice!),
                      ),
                    );
                  }
                },
                child: Container(
                  width: 132,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? StitchColors.primary.withValues(alpha: 0.1)
                        : (isOccupied
                            ? StitchColors.warningBg
                            : StitchColors.surfaceLow),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? StitchColors.primary
                          : (isOccupied
                              ? StitchColors.warning
                              : StitchColors.outlineVariant),
                      width: isSelected ? 2 : 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              t,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                                color: isSelected
                                    ? StitchColors.primary
                                    : StitchColors.textDark,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: isOccupied
                                ? StitchColors.warning
                                : StitchColors.success,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isOccupied
                            ? 'Open · ₹${openOrder.total.toStringAsFixed(0)}'
                            : 'Available',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isOccupied ? FontWeight.bold : FontWeight.w500,
                          color: isOccupied
                              ? StitchColors.warningText
                              : StitchColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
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

  Future<void> _handleAddProduct(
    BuildContext context,
    Product product, {
    bool forceDialog = false,
  }) async {
    if (product.stockLeft <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('${product.name} is out of stock!'),
        ),
      );
      return;
    }
    if (forceDialog || product.hasModifiers) {
      final res = await showDialog<DishModifierResult>(
        context: context,
        builder: (_) => DishModifierDialog(product: product),
      );
      if (res == null || !context.mounted) return;
      for (var i = 0; i < res.qty; i++) {
        context.read<POSStore>().addToCart(
              product,
              variant: res.variant,
              addons: res.addons,
              note: res.note,
            );
      }
    } else {
      context.read<POSStore>().addToCart(product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = widget.hideCategoryPills
        ? (width > 1280 ? 3 : 2)
        : (width > 1100 ? 3 : (width > 650 ? 2 : 1));

    return CustomScrollView(
      primary: true,
      slivers: [
        // Scrollable Top Filter & Search Card (scrolls out of view with dishes)
        SliverToBoxAdapter(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: StitchColors.surfaceWhite,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: StitchColors.outlineVariant, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.onOpenTables != null) ...[
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              backgroundColor: StitchColors.surfaceLow,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: widget.onOpenTables,
                            icon: const Icon(Icons.arrow_back, size: 16),
                            label: const Text('Tables'),
                          ),
                          const SizedBox(width: 10),
                        ],
                        const Text(
                          'Menu & Dishes',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: StitchColors.textDark,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: StitchColors.surfaceLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: StitchColors.outlineVariant, width: 1),
                      ),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          _DietPillButton(
                            label: 'All',
                            selected: store.dietaryFilter == 'All',
                            dotColor: null,
                            showCheck: true,
                            onTap: () => store.setDietaryFilter('All'),
                          ),
                          _DietPillButton(
                            label: 'Veg',
                            selected: store.dietaryFilter == 'Veg',
                            dotColor: StitchColors.success,
                            isSquareDot: false,
                            onTap: () => store.setDietaryFilter('Veg'),
                          ),
                          _DietPillButton(
                            label: 'Non-Veg',
                            selected: store.dietaryFilter == 'Non-Veg',
                            dotColor: StitchColors.error,
                            onTap: () => store.setDietaryFilter('Non-Veg'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (ctx, box) {
                    final searchBox = SizedBox(
                      height: 42,
                      child: TextField(
                        key: ValueKey('menu-search-$_searchFieldVersion'),
                        controller: _searchCtrl,
                        onChanged: (val) => store.setSearchQuery(val),
                        decoration: const InputDecoration(
                          hintText:
                              'Search dish name (e.g. Fish, Chicken, Meals)...',
                          prefixIcon:
                              Icon(Icons.search, color: StitchColors.outline),
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                        ),
                      ),
                    );
                    final shortCodeBox = SizedBox(
                      height: 42,
                      child: TextField(
                        controller: _shortCodeCtrl,
                        onSubmitted: (_) => _submitShortCode(context, store),
                        decoration: InputDecoration(
                          hintText: 'Code #101',
                          prefixIcon: const Icon(Icons.tag,
                              size: 16, color: StitchColors.primary),
                          suffixIcon: IconButton(
                            tooltip: 'Quick Add by Short Code',
                            icon: const Icon(Icons.add_circle,
                                size: 18, color: StitchColors.primary),
                            onPressed: () => _submitShortCode(context, store),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                        ),
                      ),
                    );
                    final clearBtn = SizedBox(
                      height: 42,
                      child: OutlinedButton(
                        onPressed: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() {
                            _searchCtrl.clear();
                            _shortCodeCtrl.clear();
                            _searchFieldVersion++;
                          });
                          store.setSearchQuery('');
                        },
                        child: const Text('Clear'),
                      ),
                    );

                    if (box.maxWidth < 560) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchBox,
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: shortCodeBox),
                              const SizedBox(width: 8),
                              clearBtn,
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(flex: 3, child: searchBox),
                        const SizedBox(width: 8),
                        SizedBox(width: 170, child: shortCodeBox),
                        const SizedBox(width: 8),
                        clearBtn,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (!widget.hideCategoryPills)
                      ...['All', 'Favorites', ...store.currentCategories.where((c) => c != 'All' && c != 'Favorites')].map((cat) {
                      final active = store.selectedCategory == cat;
                      final isFavChip = cat == 'Favorites';
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => store.setCategory(cat),
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: active
                                ? (isFavChip
                                    ? StitchColors.warning
                                    : StitchColors.primary)
                                : (isFavChip
                                    ? StitchColors.warningBg
                                    : StitchColors.surfaceWhite),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: active
                                  ? (isFavChip
                                      ? StitchColors.warning
                                      : StitchColors.primary)
                                  : (isFavChip
                                      ? StitchColors.warning
                                      : StitchColors.outlineVariant),
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isFavChip) ...[
                                Icon(Icons.star,
                                    size: 15,
                                    color: active
                                        ? Colors.white
                                        : StitchColors.warningText),
                                const SizedBox(width: 5),
                              ] else if (active) ...[
                                const Icon(Icons.check,
                                    size: 15, color: Colors.white),
                                const SizedBox(width: 5),
                              ],
                              Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? Colors.white
                                      : (isFavChip
                                          ? StitchColors.warningText
                                          : StitchColors.textDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => _openTableBoardModal(context, store),
                      icon: const Icon(Icons.table_restaurant, size: 16),
                      label: Text(store.activeTable),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const TableTransferMergeDialog(),
                      ),
                      icon: const Icon(Icons.swap_horiz, size: 16),
                      label: const Text('Transfer/Merge'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => TableQRManagerDialog(
                            initialTable: store.activeTable),
                      ),
                      icon: const Icon(Icons.qr_code_2, size: 16),
                      label: const Text('QR Menus'),
                    ),
                    if (store.isAdmin)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          backgroundColor: StitchColors.warningBg,
                          foregroundColor: StitchColors.warningText,
                          side: const BorderSide(
                              color: StitchColors.warning, width: 1.5),
                        ),
                        onPressed: () => AdminDishDialog.show(context),
                        icon: const Icon(Icons.add, size: 17),
                        label: const Text('Add Dish'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 14)),

        // Dish Cards Grid
        if (store.products.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                'No dishes match your filter.',
                style: TextStyle(
                  color: StitchColors.textMuted,
                  fontSize: 16,
                ),
              ),
            ),
          )
        else ...[
          if (store.customerPhone.isNotEmpty &&
              store.customerPastFavorites(store.customerPhone).isNotEmpty)
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: StitchColors.warningBg.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: StitchColors.warning.withValues(alpha: 0.6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.star,
                            size: 15, color: StitchColors.warningText),
                        SizedBox(width: 6),
                        Text(
                          'Guest Past Favorites (Quick Add)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: StitchColors.warningText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: store
                          .customerPastFavorites(store.customerPhone)
                          .map((fav) => ActionChip(
                                avatar: const Icon(Icons.add, size: 15),
                                label: Text(
                                  '${fav.shortCode.isNotEmpty ? "#${fav.shortCode} " : ""}${fav.name} · ₹${fav.price.toStringAsFixed(0)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onPressed: () =>
                                    _handleAddProduct(context, fav),
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 20),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisExtent: 288,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) =>
                    _buildDishCard(context, store, store.products[index]),
                childCount: store.products.length,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDishCard(
      BuildContext context, POSStore store, Product product) {
    final isOut = product.stockLeft <= 0;
    final dietColor = product.isVeg ? StitchColors.success : StitchColors.error;
    final dietText =
        product.isVeg ? StitchColors.successText : StitchColors.error;

    return Container(
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: product.isLowStock
              ? StitchColors.error.withValues(alpha: 0.65)
              : StitchColors.outlineVariant,
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: () => _handleAddProduct(context, product),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Photo + Veg/Non-Veg Pill + Admin Edit
              SizedBox(
                height: 132,
                child: Stack(
                  children: [
                    Positioned.fill(child: DishImage(product: product)),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 8, color: dietColor),
                            const SizedBox(width: 5),
                            Text(
                              product.isVeg ? 'Veg' : 'Non-Veg',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: StitchColors.textDark,
                              ),
                            ),
                            if (product.shortCode.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: StitchColors.primaryContainer,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '#${product.shortCode}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: StitchColors.primaryDark,
                                  ),
                                ),
                              ),
                            ],
                            if (product.isFavorite) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.star,
                                  size: 12, color: StitchColors.warning),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (store.isAdmin)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Material(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => AdminDishDialog.show(
                              context,
                              existing: product,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: StitchColors.outlineVariant,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.edit,
                                      size: 12, color: StitchColors.textDark),
                                  SizedBox(width: 3),
                                  Text(
                                    'Edit',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: StitchColors.textDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: StitchColors.textDark,
                          height: 1.22,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isOut
                            ? 'Out of stock'
                            : '${product.stockLeft} portions left',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: product.isLowStock
                              ? dietText
                              : StitchColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Sleek Slate Footer Strip matching Take Order Stitch design
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: const BoxDecoration(
                  color: StitchColors.surfaceLow,
                  border: Border(
                    top: BorderSide(
                        color: StitchColors.outlineVariant, width: 1),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '₹${product.price.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: StitchColors.textDark,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                side: const BorderSide(
                                    color: StitchColors.outlineVariant,
                                    width: 1),
                                foregroundColor: StitchColors.textMuted,
                                textStyle: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onPressed: isOut
                                  ? null
                                  : () => _handleAddProduct(
                                        context,
                                        product,
                                        forceDialog: true,
                                      ),
                              child: Text(
                                  product.hasModifiers ? 'Options' : '+ Note'),
                            ),
                            const SizedBox(width: 5),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                textStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onPressed: isOut
                                  ? null
                                  : () => _handleAddProduct(context, product),
                              child: const Text('+ Add'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DietPillButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? dotColor;
  final bool isSquareDot;
  final bool showCheck;
  final VoidCallback onTap;

  const _DietPillButton({
    required this.label,
    required this.selected,
    required this.dotColor,
    this.isSquareDot = false,
    this.showCheck = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? StitchColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCheck && selected) ...[
                const Icon(Icons.check, size: 15, color: Colors.white),
                const SizedBox(width: 5),
              ] else if (dotColor != null) ...[
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : dotColor,
                    borderRadius:
                        BorderRadius.circular(isSquareDot ? 2 : 999),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : StitchColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CartSection extends StatefulWidget {
  const CartSection({super.key});

  @override
  State<CartSection> createState() => _CartSectionState();
}

class _CartSectionState extends State<CartSection> {
  String _paymentMethod = 'UPI';
  String _partSecondaryMethod = 'UPI';
  bool _showRunningItems = false;
  bool _isSendingKot = false;
  bool _isComplimentary = false;
  String? _cashError;
  final _cashTenderedCtrl = TextEditingController();
  final _partFirstAmtCtrl = TextEditingController();
  final _compReasonCtrl = TextEditingController();
  final _deliveryAddressCtrl = TextEditingController();

  @override
  void dispose() {
    _cashTenderedCtrl.dispose();
    _partFirstAmtCtrl.dispose();
    _compReasonCtrl.dispose();
    _deliveryAddressCtrl.dispose();
    super.dispose();
  }

  Map<String, double>? _buildPartBreakdown(double total) {
    final first = (double.tryParse(_partFirstAmtCtrl.text.trim()) ??
            (total / 2))
        .clamp(0.0, total);
    final rest = (total - first).clamp(0.0, total);
    return {
      'Cash': first,
      _partSecondaryMethod: rest,
    };
  }

  Future<void> _openHeldOrdersDialog(
      BuildContext context, POSStore store) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.pause_circle_outline,
                color: StitchColors.primary),
            const SizedBox(width: 8),
            Text('Held Orders (${store.heldOrders.length})'),
          ],
        ),
        content: SizedBox(
          width: 440,
          height: 320,
          child: store.heldOrders.isEmpty
              ? const Center(
                  child: Text('No held orders.',
                      style: TextStyle(color: StitchColors.textMuted)),
                )
              : ListView.separated(
                  itemCount: store.heldOrders.length,
                  separatorBuilder: (_, _) =>
                      const Divider(color: StitchColors.outlineVariant),
                  itemBuilder: (_, i) {
                    final h = store.heldOrders[i];
                    return ListTile(
                      title: Text(
                        '${h.tableNumber} · ${h.orderType} (${h.items.length} lines)',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '₹${h.estimatedTotal.toStringAsFixed(0)} · ${h.waiterName}${h.customerName.isNotEmpty ? " · ${h.customerName}" : ""}',
                      ),
                      trailing: Wrap(
                        spacing: 6,
                        children: [
                          IconButton(
                            tooltip: 'Discard Held Draft',
                            icon: const Icon(Icons.delete_outline,
                                color: StitchColors.error, size: 19),
                            onPressed: () async {
                              await store.discardHeldOrder(h.id);
                              if (ctx.mounted && store.heldOrders.isEmpty) {
                                Navigator.pop(ctx);
                              }
                            },
                          ),
                          ElevatedButton(
                            onPressed: () async {
                              final ok = await store.resumeHeldOrder(h.id);
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              if (!ok && store.lastLockNotice != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: StitchColors.error,
                                    content: Text(store.lastLockNotice!),
                                  ),
                                );
                              }
                            },
                            child: const Text('Resume'),
                          ),
                        ],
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

  Future<void> _openSplitBillDialog(
    BuildContext context,
    POSStore store, {
    BillOrder? openTableOrder,
  }) async {
    String splitMode = 'Equal';
    int guests = 2;
    final total =
        openTableOrder != null ? openTableOrder.total : store.cartGrandTotal;
    final rawSubtotal = openTableOrder != null
        ? openTableOrder.subtotal
        : store.cartSubtotal;
    final ratio = rawSubtotal > 0 ? total / rawSubtotal : 1.0;
    final customCtrl =
        TextEditingController(text: (total / 2).toStringAsFixed(2));

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final perGuest = total / guests;
          final rawFirst = double.tryParse(customCtrl.text.trim()) ?? (total / 2);
          final firstPayee = rawFirst.clamp(0.0, total);
          final secondPayee = (total - firstPayee).clamp(0.0, total);
          return AlertDialog(
            title: Text(
              'Split Bill (${openTableOrder?.tableNumber ?? store.activeTable})',
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Bill: ₹${total.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: StitchColors.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Equal', label: Text('Equal')),
                      ButtonSegment(value: 'By Item', label: Text('By Item')),
                      ButtonSegment(value: 'Custom', label: Text('Custom')),
                    ],
                    selected: {splitMode},
                    onSelectionChanged: (val) =>
                        setModalState(() => splitMode = val.first),
                  ),
                  const SizedBox(height: 16),
                  if (splitMode == 'Equal') ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Number of Guests:',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Row(
                          children: [
                            IconButton(
                              onPressed: guests > 2
                                  ? () => setModalState(() => guests--)
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            Text('$guests',
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                            IconButton(
                              onPressed: () => setModalState(() => guests++),
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: StitchColors.successBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Per Person Share:',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: StitchColors.successText)),
                          Text(
                            '₹${perGuest.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: StitchColors.successText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (splitMode == 'By Item') ...[
                    SizedBox(
                      height: 170,
                      child: openTableOrder != null
                          ? ListView(
                              children: openTableOrder.items.map((m) {
                                final qty =
                                    (m['quantity'] as num?)?.toInt() ?? 1;
                                final price =
                                    (m['price'] as num?)?.toDouble() ?? 0.0;
                                final itemShare = price * qty * ratio;
                                return ListTile(
                                  dense: true,
                                  title: Text('${m['name']} x$qty'),
                                  trailing: Text(
                                    '₹${itemShare.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                );
                              }).toList(),
                            )
                          : ListView(
                              children: store.cart.map((c) {
                                final itemShare =
                                    c.unitPrice * c.quantity * ratio;
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                      '${c.displayName} x${c.quantity}'),
                                  trailing: Text(
                                    '₹${itemShare.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Proportional discounts & taxes included · Total: ₹${total.toStringAsFixed(2)}',
                        style: const TextStyle(
                            fontSize: 11.5, color: StitchColors.textMuted),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: customCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Payee 1 Amount (₹)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: StitchColors.surfaceLow,
                        borderRadius: BorderRadius.circular(8),
                        border:
                            Border.all(color: StitchColors.outlineVariant),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Payee 2 Remaining Balance:',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: StitchColors.textDark,
                            ),
                          ),
                          Text(
                            '₹${secondPayee.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: StitchColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  String summary;
                  if (splitMode == 'Equal') {
                    summary =
                        'Split $guests ways (₹${perGuest.toStringAsFixed(2)} each)';
                  } else if (splitMode == 'By Item') {
                    summary = 'Split by Item';
                  } else {
                    summary =
                        'Custom Split: Payee 1 ₹${firstPayee.toStringAsFixed(2)} + Payee 2 ₹${secondPayee.toStringAsFixed(2)}';
                  }
                  Navigator.pop(ctx);
                  final order = openTableOrder != null
                      ? await store.settleOpenOrder(
                          openTableOrder.id,
                          paymentMethod: 'Split ($_paymentMethod)',
                          splitSummary: summary,
                        )
                      : await store.processCheckout(
                          paymentMethod: 'Split ($_paymentMethod)',
                          splitSummary: summary,
                        );
                  if (context.mounted && order != null) {
                    await ReceiptPreviewDialog.show(context, order);
                  }
                },
                child: const Text('Confirm Split & Settle'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final tables = [
      ...store.restaurantTables,
      if (!store.restaurantTables.contains(store.activeTable)) store.activeTable,
      for (final o in store.openOrders)
        if (!store.restaurantTables.contains(o.tableNumber) &&
            o.tableNumber != store.activeTable)
          o.tableNumber,
    ];
    final canSettle = store.currentUser?.role.canSettleBills ?? false;
    final openTableOrder = store.openOrderForTable(store.activeTable);
    final totalCartItems =
        store.cart.fold<int>(0, (s, item) => s + item.quantity);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useUnifiedScroll = constraints.maxHeight < 420;
          final headerWidgets = <Widget>[
            // Petpooja Order Type Tabs (Dine In | Delivery | Pick Up | Advance)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children:
                  ['Dine In', 'Delivery', 'Pick Up', 'Advance Order'].map((ot) {
                final active = store.activeOrderType == ot;
                return ChoiceChip(
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(
                    ot == 'Advance Order' ? 'Advance' : ot,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : StitchColors.textDark,
                    ),
                  ),
                  selected: active,
                  selectedColor: StitchColors.primary,
                  onSelected: (_) => store.setOrderType(ot),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),

            // Active Table + Pax + Waiter Attribution Row
            Row(
              children: [
                Expanded(
                  child: Text(
                    store.activeOrderType == 'Dine In'
                        ? 'Active Table'
                        : '${store.activeOrderType} Token / Counter',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: StitchColors.textMuted,
                    ),
                  ),
                ),
                // Pax stepper
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: StitchColors.surfaceLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: StitchColors.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.groups_outlined,
                          size: 14, color: StitchColors.textMuted),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: () => store.setPaxCount(store.activePaxCount - 1),
                        child: const Icon(Icons.remove, size: 14),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '${store.activePaxCount} Pax',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: StitchColors.textDark,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => store.setPaxCount(store.activePaxCount + 1),
                        child: const Icon(Icons.add, size: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: StitchColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: StitchColors.outline,
                        width: 1.5,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: tables.contains(store.activeTable)
                          ? store.activeTable
                          : tables.first,
                      isExpanded: true,
                      items: tables.map((t) {
                        final hasOpen = store.openOrderForTable(t) != null;
                        final lockedOther =
                            store.isTableLockedByAnotherWaiter(t);
                        return DropdownMenuItem(
                          value: t,
                          child: Row(
                            children: [
                              if (lockedOther)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(Icons.lock,
                                      size: 13, color: StitchColors.error),
                                )
                              else if (hasOpen)
                                const Padding(
                                  padding: EdgeInsets.only(right: 8),
                                  child: Icon(Icons.circle,
                                      size: 9, color: StitchColors.warning),
                                ),
                              Expanded(
                                child: Text(
                                  lockedOther
                                      ? '$t · Locked'
                                      : (hasOpen ? '$t · Open' : t),
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: lockedOther
                                        ? StitchColors.error
                                        : (hasOpen
                                            ? StitchColors.warningText
                                            : StitchColors.textDark),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          final ok = store.setTable(val);
                          if (!ok && store.lastLockNotice != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                backgroundColor: StitchColors.error,
                                content: Text(store.lastLockNotice!),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => const TableTransferMergeDialog(),
                  ),
                  icon: const Icon(Icons.swap_horiz, size: 17),
                  label: const Text('Switch'),
                ),
              ),
              if (store.isAdmin) ...[
                const SizedBox(width: 6),
                SizedBox(
                  height: 46,
                  width: 46,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () =>
                        ManageTablesAndCategoriesDialog.show(context),
                    child: const Icon(Icons.settings, size: 18),
                  ),
                ),
              ],
            ],
          ),

          if (canSettle) ...[
            const SizedBox(height: 6),
            Builder(builder: (_) {
              final waiters = store.staffAccounts
                  .where((u) => u.role == UserRole.waiter || u.role == UserRole.billing)
                  .toList();
              return Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: StitchColors.surfaceLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: StitchColors.outlineVariant),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: waiters.any((w) => w.id == store.assignedWaiterId)
                        ? store.assignedWaiterId
                        : '',
                    isExpanded: true,
                    style: const TextStyle(
                        fontSize: 12.5, color: StitchColors.textDark),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Captain / Waiter: Auto (Current Staff)'),
                      ),
                      ...waiters.map((w) => DropdownMenuItem(
                            value: w.id,
                            child: Text('Captain: ${w.name}'),
                          )),
                    ],
                    onChanged: (wid) {
                      final w = waiters
                          .where((u) => u.id == wid)
                          .firstOrNull;
                      store.setAssignedWaiter(w);
                    },
                  ),
                ),
              );
            }),
          ],

          const SizedBox(height: 10),
          ];

          final scrollableSections = <Widget>[
                  // Yellow Running Table Banner
                  if (openTableOrder != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: StitchColors.warningBg,
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: StitchColors.warning, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Running Order · ${openTableOrder.id}',
                                style: const TextStyle(
                                  color: StitchColors.warningText,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '₹${openTableOrder.total.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  color: StitchColors.warningText,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${openTableOrder.items.fold<int>(0, (s, i) => s + ((i['quantity'] as num?)?.toInt() ?? 1))} item(s) already sent to kitchen',
                                style: const TextStyle(
                                  color: StitchColors.warningText,
                                  fontSize: 12.5,
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(() =>
                                    _showRunningItems = !_showRunningItems),
                                child: Text(
                                  _showRunningItems ? 'Hide Items' : 'View / +1',
                                  style: const TextStyle(
                                    color: StitchColors.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_showRunningItems) ...[
                            const Divider(
                                height: 12, color: StitchColors.warning),
                            ...openTableOrder.items.map((m) {
                              final qty = (m['quantity'] as num?)?.toInt() ?? 1;
                              final pid = m['productId']?.toString() ?? '';
                              final prod = store.allProducts
                                  .where((p) => p.id == pid)
                                  .firstOrNull;
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${m['name']} x$qty',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: StitchColors.warningText,
                                        ),
                                      ),
                                    ),
                                    if (prod != null)
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(0, 26),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                          foregroundColor: StitchColors.primary,
                                        ),
                                        onPressed: () => store.addToCart(
                                          prod,
                                          note: m['note']?.toString() ?? '',
                                        ),
                                        child: const Text('+1 Again',
                                            style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800)),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          if (canSettle && store.cart.isEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed: () => _openSplitBillDialog(
                                    context,
                                    store,
                                    openTableOrder: openTableOrder,
                                  ),
                                  child: const Text('Split Bill'),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () async {
                                      if (_paymentMethod == 'Due' &&
                                          (openTableOrder.customerName.trim().isEmpty ||
                                              openTableOrder.customerPhone.trim().isEmpty) &&
                                          (store.customerName.trim().isEmpty ||
                                              store.customerPhone.trim().isEmpty)) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            backgroundColor: StitchColors.error,
                                            content: Text('Add Guest Name & Phone before settling as Due.'),
                                          ),
                                        );
                                        return;
                                      }
                                      if (_paymentMethod == 'Cash' &&
                                          !_isComplimentary &&
                                          _cashTenderedCtrl.text
                                              .trim()
                                              .isNotEmpty) {
                                        final parsedCash = double.tryParse(
                                            _cashTenderedCtrl.text.trim());
                                        if (parsedCash == null ||
                                            !parsedCash.isFinite ||
                                            parsedCash + 0.005 <
                                                openTableOrder.total) {
                                          final shortAmt =
                                              (openTableOrder.total -
                                                      (parsedCash ?? 0.0))
                                                  .clamp(0.0,
                                                      openTableOrder.total);
                                          setState(() => _cashError =
                                              'Short ₹${shortAmt.toStringAsFixed(2)} — must cover ₹${openTableOrder.total.toStringAsFixed(2)}');
                                          return;
                                        }
                                      }
                                      final isPart = _paymentMethod == 'Part';
                                      final breakdown = isPart
                                          ? _buildPartBreakdown(openTableOrder.total)
                                          : null;
                                      final settled =
                                          await store.settleOpenOrder(
                                        openTableOrder.id,
                                        paymentMethod: isPart
                                            ? 'Part (Cash + $_partSecondaryMethod)'
                                            : _paymentMethod,
                                        splitSummary: isPart
                                            ? 'Cash ₹${(breakdown!['Cash'] ?? 0).toStringAsFixed(0)} + $_partSecondaryMethod ₹${(breakdown[_partSecondaryMethod] ?? 0).toStringAsFixed(0)}'
                                            : 'Full Bill',
                                        paymentBreakdown: breakdown,
                                        isDue: _paymentMethod == 'Due',
                                        isComplimentary: _isComplimentary,
                                        complimentaryReason:
                                            _compReasonCtrl.text.trim(),
                                        overrideCustomerName:
                                            store.customerName.isNotEmpty
                                                ? store.customerName
                                                : null,
                                        overrideCustomerPhone:
                                            store.customerPhone.isNotEmpty
                                                ? store.customerPhone
                                                : null,
                                      );
                                      if (context.mounted && settled != null) {
                                        _cashTenderedCtrl.clear();
                                        await store.markBillPrinted(settled.id);
                                        if (!context.mounted) return;
                                        await ReceiptPreviewDialog.show(
                                            context, settled);
                                      }
                                    },
                                    child: Text(_isComplimentary
                                        ? 'Settle Complimentary'
                                        : 'Settle ($_paymentMethod)'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Delivery / Pick Up / Advance Order Context Strip
                  if (store.activeOrderType != 'Dine In') ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: StitchColors.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: StitchColors.primary.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (store.activeOrderType == 'Delivery') ...[
                            TextField(
                              controller: _deliveryAddressCtrl,
                              onChanged: (v) =>
                                  store.setDeliveryDetails(address: v),
                              decoration: const InputDecoration(
                                labelText: 'Delivery Address',
                                hintText: 'Flat / Street / Landmark',
                                isDense: true,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: store.deliveryRiders
                                            .contains(store.deliveryRider)
                                        ? store.deliveryRider
                                        : null,
                                    isDense: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Rider / Delivery Boy',
                                      isDense: true,
                                    ),
                                    items: store.deliveryRiders
                                        .map((r) => DropdownMenuItem(
                                              value: r,
                                              child: Text(r,
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                            ))
                                        .toList(),
                                    onChanged: (v) => store.setDeliveryDetails(
                                        rider: v ?? ''),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 100,
                                  child: DropdownButtonFormField<int>(
                                    initialValue: store.prepMinutes,
                                    isDense: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Prep (Min)',
                                      isDense: true,
                                    ),
                                    items: const [15, 20, 30, 45, 60]
                                        .map((m) => DropdownMenuItem(
                                            value: m, child: Text('$m min')))
                                        .toList(),
                                    onChanged: (m) => store.setDeliveryDetails(
                                        prepMins: m ?? 20),
                                  ),
                                ),
                              ],
                            ),
                          ] else if (store.activeOrderType == 'Pick Up') ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Counter Pick Up Prep Timer',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: StitchColors.primaryDark,
                                  ),
                                ),
                                DropdownButton<int>(
                                  value: store.prepMinutes,
                                  isDense: true,
                                  items: const [10, 15, 20, 30, 45]
                                      .map((m) => DropdownMenuItem(
                                          value: m, child: Text('$m mins')))
                                      .toList(),
                                  onChanged: (m) => store.setDeliveryDetails(
                                      prepMins: m ?? 15),
                                ),
                              ],
                            ),
                          ] else if (store.activeOrderType == 'Advance Order') ...[
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: store.scheduledFor ??
                                            DateTime.now().add(
                                                const Duration(days: 1)),
                                        firstDate: DateTime.now(),
                                        lastDate: DateTime.now()
                                            .add(const Duration(days: 90)),
                                      );
                                      if (picked != null) {
                                        store.setAdvanceDetails(when: picked);
                                      }
                                    },
                                    icon: const Icon(Icons.event, size: 16),
                                    label: Text(
                                      store.scheduledFor == null
                                          ? 'Pick Event Date'
                                          : '${store.scheduledFor!.day}/${store.scheduledFor!.month}/${store.scheduledFor!.year}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 120,
                                  child: TextField(
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    onChanged: (v) => store.setAdvanceDetails(
                                        advanceAmount:
                                            double.tryParse(v.trim()) ?? 0.0),
                                    decoration: const InputDecoration(
                                      labelText: 'Advance (₹)',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Current Order Items',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: StitchColors.textDark,
                          ),
                        ),
                      ),
                      if (store.heldOrders.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 30),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: () =>
                                _openHeldOrdersDialog(context, store),
                            icon: const Icon(Icons.pause_circle_outline,
                                size: 15),
                            label: Text('Held (${store.heldOrders.length})',
                                style: const TextStyle(fontSize: 11.5)),
                          ),
                        ),
                      Text(
                        '$totalCartItems ${totalCartItems == 1 ? "dish" : "dishes"}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: StitchColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (store.cart.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          vertical: 28, horizontal: 16),
                      decoration: BoxDecoration(
                        color: StitchColors.surfaceLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: StitchColors.outlineVariant, width: 1.5),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.restaurant_menu,
                            size: 38,
                            color: StitchColors.outline,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Tap any dish on the left to start an order',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: StitchColors.textMuted,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: store.cart.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = store.cart[index];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: StitchColors.surfaceLow,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: StitchColors.outlineVariant,
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                        color: StitchColors.textDark,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '₹${(item.unitPrice * item.quantity).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: StitchColors.textDark,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.kitchenNote.trim().isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Note: ${item.kitchenNote}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: StitchColors.warning,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      _QtyStepperButton(
                                        icon: Icons.remove,
                                        onTap: () =>
                                            store.updateCartItemQuantity(
                                                item.lineKey, -1),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14),
                                        child: Text(
                                          '${item.quantity}',
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: StitchColors.textDark,
                                          ),
                                        ),
                                      ),
                                      _QtyStepperButton(
                                        icon: Icons.add,
                                        onTap: () =>
                                            store.updateCartItemQuantity(
                                                item.lineKey, 1),
                                      ),
                                    ],
                                  ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: StitchColors.primary,
                                    ),
                                    onPressed: () =>
                                        store.removeCartItem(item.lineKey),
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18),
                                    label: const Text('Remove'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),

                  const Divider(height: 20, color: StitchColors.outlineVariant),

          // Guest Info (Waiter) / Customer CRM & Discount / Coupon Pill Bar (Billing/Admin)
          Builder(builder: (context) {
            final canApplyOffers =
                store.currentUser?.role.canApplyOffers ?? false;
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showDialog(
                context: context,
                builder: (_) => const CustomerAndDiscountDialog(),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: canApplyOffers && store.cartDiscountAmount > 0
                      ? StitchColors.successBg
                      : StitchColors.surfaceLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: canApplyOffers && store.cartDiscountAmount > 0
                        ? StitchColors.success
                        : StitchColors.outlineVariant,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      canApplyOffers
                          ? Icons.local_offer_outlined
                          : Icons.person_outline,
                      size: 18,
                      color: canApplyOffers && store.cartDiscountAmount > 0
                          ? StitchColors.successText
                          : StitchColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Builder(builder: (_) {
                        final guestLabel = store.customerName.isNotEmpty
                            ? store.customerName
                            : store.customerPhone;
                        final parts = <String>[
                          if (guestLabel.isNotEmpty) guestLabel,
                          if (canApplyOffers &&
                              store.cartDiscountLabel.isNotEmpty)
                            store.cartDiscountLabel,
                        ];
                        return Text(
                          parts.isEmpty
                              ? (canApplyOffers
                                  ? 'Add Guest CRM, Loyalty & Coupon'
                                  : 'Add Guest Name / Phone')
                              : parts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: canApplyOffers &&
                                    store.cartDiscountAmount > 0
                                ? StitchColors.successText
                                : StitchColors.textDark,
                          ),
                        );
                      }),
                    ),
                    const Icon(Icons.chevron_right,
                        size: 18, color: StitchColors.textMuted),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 10),

          // Summary Box
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: StitchColors.surfaceLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: StitchColors.outlineVariant),
            ),
            child: Column(
              children: [
                _summaryRow('Subtotal', '₹${store.cartSubtotal.toStringAsFixed(2)}'),
                if (store.cartDiscountAmount > 0) ...[
                  const SizedBox(height: 4),
                  _summaryRow(
                    store.cartDiscountLabel.isNotEmpty
                        ? 'Discount (${store.cartDiscountLabel})'
                        : 'Discount',
                    '-₹${store.cartDiscountAmount.toStringAsFixed(2)}',
                    valueColor: StitchColors.success,
                  ),
                ],
                const SizedBox(height: 4),
                _summaryRow(
                  'CGST (2.5%) + SGST (2.5%)',
                  '₹${(store.cartCGST + store.cartSGST).toStringAsFixed(2)}',
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Checkbox(
                            value: store.includeServiceCharge,
                            onChanged: (v) =>
                                store.toggleServiceCharge(v ?? false),
                            visualDensity: VisualDensity.compact,
                          ),
                          const Flexible(
                            child: Text(
                              'Service Charge (5%)',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: StitchColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '₹${store.cartServiceCharge.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: StitchColors.textDark,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 12, color: StitchColors.outlineVariant),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Grand Total',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '₹${store.cartGrandTotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: StitchColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (canSettle) ...[
            if (store.currentUser?.role.canApplyOffers ?? false) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilterChip(
                    avatar: const Icon(Icons.auto_awesome, size: 15),
                    label: const Text('BOGO (Buy 1 Get 1)',
                        style: TextStyle(fontSize: 12)),
                    selected: store.isBogoActive,
                    onSelected: (v) => store.toggleBogoOffer(v),
                  ),
                  FilterChip(
                    avatar: const Icon(Icons.card_giftcard, size: 15),
                    label: const Text('Complimentary',
                        style: TextStyle(fontSize: 12)),
                    selected: _isComplimentary,
                    onSelected: (v) => setState(() => _isComplimentary = v),
                  ),
                ],
              ),
              if (_isComplimentary) ...[
                const SizedBox(height: 6),
                TextField(
                  controller: _compReasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Complimentary / Waived-Off Reason',
                    hintText: 'e.g. Owner guest, Hospitality recovery',
                    isDense: true,
                  ),
                ),
              ],
            ],
            if (_paymentMethod == 'Part' &&
                (store.cartGrandTotal > 0 || openTableOrder != null)) ...[
              const SizedBox(height: 8),
              Builder(builder: (_) {
                final due = store.cartGrandTotal > 0
                    ? store.cartGrandTotal
                    : (openTableOrder?.total ?? 0);
                final cashLeg = (double.tryParse(_partFirstAmtCtrl.text.trim()) ??
                        (due / 2))
                    .clamp(0.0, due);
                final balanceLeg = (due - cashLeg).clamp(0.0, due);
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: StitchColors.surfaceLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: StitchColors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _partFirstAmtCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Cash Amount (₹)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            DropdownButton<String>(
                              value: _partSecondaryMethod,
                              isDense: true,
                              items: const ['UPI', 'Card']
                                  .map((m) => DropdownMenuItem(
                                      value: m, child: Text('Balance $m')))
                                  .toList(),
                              onChanged: (v) => setState(
                                  () => _partSecondaryMethod = v ?? 'UPI'),
                            ),
                            Text(
                              '₹${balanceLeg.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w800,
                                color: StitchColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
            if (_paymentMethod == 'Due') ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: StitchColors.warningBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: StitchColors.warning),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        size: 16, color: StitchColors.warningText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        (store.customerName.isNotEmpty ||
                                (openTableOrder?.customerName.isNotEmpty ??
                                    false))
                            ? 'Pay Later / Credit for ${store.customerName.isNotEmpty ? store.customerName : openTableOrder!.customerName}'
                            : 'Select/Add Guest CRM Name & Phone above to record Due credit.',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: StitchColors.warningText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_paymentMethod == 'Cash' &&
                (store.cartGrandTotal > 0 || openTableOrder != null)) ...[
              const SizedBox(height: 8),
              Builder(builder: (_) {
                final due = store.cartGrandTotal > 0
                    ? store.cartGrandTotal
                    : (openTableOrder?.total ?? 0);
                final tendered =
                    double.tryParse(_cashTenderedCtrl.text.trim()) ?? 0.0;
                final change = tendered - due;
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: StitchColors.surfaceLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: StitchColors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _cashTenderedCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setState(() => _cashError = null),
                              decoration: InputDecoration(
                                labelText: 'Cash Tendered (₹)',
                                hintText: due.toStringAsFixed(2),
                                isDense: true,
                                errorText: _cashError ??
                                    (_cashTenderedCtrl.text.trim().isNotEmpty &&
                                            change < -0.005
                                        ? 'Short ₹${change.abs().toStringAsFixed(2)}'
                                        : null),
                                suffixIcon: TextButton(
                                  onPressed: () {
                                    _cashTenderedCtrl.text =
                                        due.toStringAsFixed(2);
                                    setState(() => _cashError = null);
                                  },
                                  child: const Text('Exact',
                                      style: TextStyle(fontSize: 11)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'Change Due',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: StitchColors.textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                change >= 0
                                    ? '₹${change.toStringAsFixed(2)}'
                                    : 'Short ₹${change.abs().toStringAsFixed(2)}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: change >= 0
                                      ? StitchColors.success
                                      : StitchColors.error,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
            if (_paymentMethod == 'UPI' &&
                (store.cartGrandTotal > 0 || openTableOrder != null)) ...[
              const SizedBox(height: 8),
              Builder(builder: (_) {
                final amt = store.cartGrandTotal > 0
                    ? store.cartGrandTotal
                    : (openTableOrder?.total ?? 0);
                final uri = store.buildUpiPaymentUri(amt);
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: StitchColors.surfaceLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: StitchColors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      QrCodeBox(
                        data: uri,
                        size: 52,
                        padding: const EdgeInsets.all(4),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Dynamic UPI Payment QR',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: StitchColors.textDark,
                              ),
                            ),
                            Text(
                              '${store.settings.upiId} · ₹${amt.toStringAsFixed(2)}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: StitchColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
          ];

          final actionWidgets = <Widget>[
          if (canSettle) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _PaymentChip(
                    label: 'UPI',
                    icon: Icons.qr_code_2,
                    selected: _paymentMethod == 'UPI',
                    onTap: () => setState(() => _paymentMethod = 'UPI'),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: _PaymentChip(
                    label: 'Cash',
                    icon: Icons.payments_outlined,
                    selected: _paymentMethod == 'Cash',
                    onTap: () => setState(() => _paymentMethod = 'Cash'),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: _PaymentChip(
                    label: 'Card',
                    icon: Icons.credit_card,
                    selected: _paymentMethod == 'Card',
                    onTap: () => setState(() => _paymentMethod = 'Card'),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: _PaymentChip(
                    label: 'Part',
                    icon: Icons.call_split,
                    selected: _paymentMethod == 'Part',
                    onTap: () => setState(() {
                      _paymentMethod = 'Part';
                      final due = store.cartGrandTotal > 0
                          ? store.cartGrandTotal
                          : (openTableOrder?.total ?? 0);
                      if (_partFirstAmtCtrl.text.trim().isEmpty && due > 0) {
                        _partFirstAmtCtrl.text = (due / 2).toStringAsFixed(0);
                      }
                    }),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: _PaymentChip(
                    label: 'Due',
                    icon: Icons.schedule,
                    selected: _paymentMethod == 'Due',
                    onTap: () => setState(() => _paymentMethod = 'Due'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: store.cart.isEmpty
                      ? null
                      : () async {
                          final held = await store.holdCurrentCart();
                          if (!context.mounted || held == null) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                  'Order parked on Hold (${held.tableNumber}) without KOT.'),
                            ),
                          );
                        },
                  icon: const Icon(Icons.pause, size: 17),
                  label: const Text('Hold'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StitchColors.success,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: (store.cart.isEmpty || _isSendingKot)
                        ? null
                        : () async {
                            setState(() => _isSendingKot = true);
                            final order = await store.sendTableOrderToKitchen();
                            if (mounted) {
                              setState(() => _isSendingKot = false);
                            }
                            if (!context.mounted || order == null) return;
                            ScaffoldMessenger.of(context)
                              ..clearSnackBars()
                              ..showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    'Kitchen KOT sent for ${order.tableNumber} (${order.id})!',
                                  ),
                                ),
                              );
                          },
                    icon: const Icon(Icons.soup_kitchen, size: 19),
                    label: Text(
                      _isSendingKot
                          ? 'Sending...'
                          : (openTableOrder != null
                              ? 'Add to ${store.activeTable} KOT'
                              : 'Send to Kitchen (KOT)'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),

          if (canSettle) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                SizedBox(
                  height: 42,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: store.cart.isEmpty
                        ? null
                        : () => _openSplitBillDialog(context, store),
                    child: const Text('Split'),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: (store.cart.isEmpty && openTableOrder == null)
                        ? null
                        : () async {
                            // Proforma eBill preview for an existing open running table (no settlement / deduction)
                            if (store.cart.isEmpty && openTableOrder != null) {
                              await DigitalEBillDialog.show(
                                  context, openTableOrder);
                              return;
                            }
                            if (_paymentMethod == 'Due' &&
                                (store.customerName.trim().isEmpty ||
                                    store.customerPhone.trim().isEmpty)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: StitchColors.error,
                                  content: Text(
                                      'Add Guest Name & Phone for Due bill.'),
                                ),
                              );
                              return;
                            }
                            if (_paymentMethod == 'Cash' &&
                                !_isComplimentary &&
                                _cashTenderedCtrl.text.trim().isNotEmpty) {
                              final parsedCash = double.tryParse(
                                  _cashTenderedCtrl.text.trim());
                              if (parsedCash == null ||
                                  !parsedCash.isFinite ||
                                  parsedCash + 0.005 < store.cartGrandTotal) {
                                final shortAmt = (store.cartGrandTotal -
                                        (parsedCash ?? 0.0))
                                    .clamp(0.0, store.cartGrandTotal);
                                setState(() => _cashError =
                                    'Short ₹${shortAmt.toStringAsFixed(2)} — must cover ₹${store.cartGrandTotal.toStringAsFixed(2)}');
                                return;
                              }
                            }
                            final modeDesc = _isComplimentary
                                ? 'Complimentary (₹0)'
                                : (_paymentMethod == 'Part'
                                    ? 'Part (Cash + $_partSecondaryMethod)'
                                    : _paymentMethod);
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Confirm Payment & Send eBill'),
                                content: Text(
                                  'Settle ₹${(_isComplimentary ? 0.0 : store.cartGrandTotal).toStringAsFixed(2)} via $modeDesc for ${store.activeTable} and generate digital eBill?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Confirm Pay & eBill'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true || !context.mounted) return;
                            final isPart = _paymentMethod == 'Part';
                            final breakdown = isPart
                                ? _buildPartBreakdown(store.cartGrandTotal)
                                : null;
                            final order = await store.processCheckout(
                              paymentMethod: isPart
                                  ? 'Part (Cash + $_partSecondaryMethod)'
                                  : _paymentMethod,
                              splitSummary: isPart
                                  ? 'Cash ₹${(breakdown!['Cash'] ?? 0).toStringAsFixed(0)} + $_partSecondaryMethod ₹${(breakdown[_partSecondaryMethod] ?? 0).toStringAsFixed(0)}'
                                  : 'Full Bill',
                              paymentBreakdown: breakdown,
                              isDue: _paymentMethod == 'Due',
                              isComplimentary: _isComplimentary,
                              complimentaryReason: _compReasonCtrl.text.trim(),
                            );
                            if (!context.mounted || order == null) return;
                            _cashTenderedCtrl.clear();
                            setState(() => _isComplimentary = false);
                            await DigitalEBillDialog.show(context, order);
                          },
                    icon: const Icon(Icons.share_outlined, size: 16),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        (store.cart.isEmpty && openTableOrder != null)
                            ? 'Open eBill'
                            : 'Pay & eBill',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: store.cart.isEmpty
                          ? null
                          : () async {
                              if (_paymentMethod == 'Due' &&
                                  (store.customerName.trim().isEmpty ||
                                      store.customerPhone.trim().isEmpty)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: StitchColors.error,
                                    content: Text('Add Guest Name & Phone for Due credit.'),
                                  ),
                                );
                                return;
                              }
                              if (_paymentMethod == 'Cash' &&
                                  !_isComplimentary &&
                                  _cashTenderedCtrl.text.trim().isNotEmpty) {
                                final parsedCash = double.tryParse(
                                    _cashTenderedCtrl.text.trim());
                                if (parsedCash == null ||
                                    !parsedCash.isFinite ||
                                    parsedCash + 0.005 < store.cartGrandTotal) {
                                  final shortAmt = (store.cartGrandTotal -
                                          (parsedCash ?? 0.0))
                                      .clamp(0.0, store.cartGrandTotal);
                                  setState(() => _cashError =
                                      'Short ₹${shortAmt.toStringAsFixed(2)} — must cover ₹${store.cartGrandTotal.toStringAsFixed(2)}');
                                  return;
                                }
                              }
                              final isPart = _paymentMethod == 'Part';
                              final breakdown = isPart
                                  ? _buildPartBreakdown(store.cartGrandTotal)
                                  : null;
                              final order = await store.processCheckout(
                                paymentMethod: isPart
                                    ? 'Part (Cash + $_partSecondaryMethod)'
                                    : _paymentMethod,
                                splitSummary: isPart
                                    ? 'Cash ₹${(breakdown!['Cash'] ?? 0).toStringAsFixed(0)} + $_partSecondaryMethod ₹${(breakdown[_partSecondaryMethod] ?? 0).toStringAsFixed(0)}'
                                    : 'Full Bill',
                                paymentBreakdown: breakdown,
                                isDue: _paymentMethod == 'Due',
                                isComplimentary: _isComplimentary,
                                complimentaryReason:
                                    _compReasonCtrl.text.trim(),
                              );
                              if (!context.mounted) return;
                              if (order != null) {
                                _cashTenderedCtrl.clear();
                                setState(() => _isComplimentary = false);
                                await store.markBillPrinted(order.id);
                                if (!context.mounted) return;
                                await ReceiptPreviewDialog.show(context, order);
                              } else if (store.lastSyncError != null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(store.lastSyncError!),
                                    backgroundColor: StitchColors.primary,
                                  ),
                                );
                              }
                            },
                      icon: const Icon(Icons.print, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_isComplimentary
                            ? 'Comp & Print'
                            : 'Pay & Print Bill'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          ];

          if (useUnifiedScroll) {
            return SingleChildScrollView(
              primary: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...headerWidgets,
                  ...scrollableSections,
                  ...actionWidgets,
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...headerWidgets,
              Expanded(
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: scrollableSections,
                  ),
                ),
              ),
              ...actionWidgets,
            ],
          );
        },
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: valueColor ?? StitchColors.textMuted,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: valueColor ?? StitchColors.textDark,
          ),
        ),
      ],
    );
  }
}

class _QtyStepperButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _QtyStepperButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StitchColors.surfaceWhite,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: StitchColors.outline, width: 1.5),
          ),
          child: Icon(icon, size: 19, color: StitchColors.textDark),
        ),
      ),
    );
  }
}

class _PaymentChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PaymentChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? StitchColors.primary : StitchColors.surfaceWhite,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? StitchColors.primary
                  : StitchColors.outlineVariant,
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: selected ? Colors.white : StitchColors.textDark,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : StitchColors.textDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
