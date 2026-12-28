import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/admin_dialogs.dart';
import '../widgets/receipt_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();

    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        primary: true,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row (matches Stitch sync_admin_settings)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Store Profile, Cloud Sync & Staff Credentials',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.textDark,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Manage restaurant details printed on receipts, staff User IDs & passwords, and cloud sync.',
                      style: TextStyle(
                        color: StitchColors.textMuted,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: StitchColors.success,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(170, 46),
                  ),
                  onPressed:
                      store.isSyncing ? null : () => store.refreshCloudSync(),
                  icon: const Icon(Icons.cloud_done, size: 19),
                  label: Text(
                    store.isSyncing ? 'Syncing...' : 'Verify Cloud Sync',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            if (store.isAdmin) ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 900;
                  final profileCard = _RestaurantProfileCard(store: store);
                  final staffCard = _StaffAccountsCard(store: store);

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: profileCard),
                        const SizedBox(width: 20),
                        Expanded(child: staffCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      profileCard,
                      const SizedBox(height: 18),
                      staffCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),

              // Admin Menu, Tables & Categories Controls
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: StitchColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: StitchColors.outlineVariant, width: 1.5),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Menu Dishes, Dining Tables & Categories CRUD',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: StitchColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${store.allProducts.length} dishes · ${store.restaurantTables.length} dining/takeaway tables · ${store.restaurantCategories.length - 1} categories',
                          style: const TextStyle(
                            color: StitchColors.textMuted,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              ManageTablesAndCategoriesDialog.show(context),
                          icon: const Icon(Icons.table_restaurant, size: 18),
                          label: const Text('Manage Tables & Categories'),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => AdminDishDialog.show(context),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add New Dish'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Hybrid Sync Card: Internet Primary (Firebase) + Wi-Fi LAN Failover
            _HybridSyncFailoverCard(store: store),
            const SizedBox(height: 20),

            // Recent Bills & Sync Status
            const Text(
              'Recent Bills & Sync Status',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: StitchColors.textDark,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: StitchColors.surfaceWhite,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: StitchColors.outlineVariant, width: 1.5),
              ),
              child: store.orders.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'No restaurant orders recorded yet.',
                          style: TextStyle(color: StitchColors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: store.orders.length.clamp(0, 10),
                      separatorBuilder: (_, _) => const Divider(
                          height: 1, color: StitchColors.outlineVariant),
                      itemBuilder: (context, idx) {
                        final o = store.orders[idx];
                        final statusLabel = o.isReturned
                            ? 'Returned (Refund ₹${o.refundAmount.toStringAsFixed(0)} · ${o.returnReason})'
                            : (o.isDue
                                ? 'Due Credit (₹${o.dueAmount.toStringAsFixed(0)} pending)'
                                : (o.isOpen ? 'Open Table' : o.paymentMethod));
                        return ListTile(
                          leading: Icon(
                            o.isReturned
                                ? Icons.assignment_return
                                : (o.syncedToFirebase
                                    ? Icons.cloud_done
                                    : Icons.receipt_long),
                            color: o.isReturned
                                ? StitchColors.error
                                : (o.syncedToFirebase
                                    ? StitchColors.success
                                    : StitchColors.primary),
                          ),
                          title: Text(
                            '${o.id} · ${o.tableNumber} · ₹${o.total.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              decoration: o.isReturned
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: o.isReturned
                                  ? StitchColors.textMuted
                                  : StitchColors.textDark,
                            ),
                          ),
                          subtitle: Text(
                            '$statusLabel · ${DateFormat("dd MMM, hh:mm a").format(o.createdAt)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: o.isReturned
                                  ? StitchColors.error
                                  : StitchColors.textMuted,
                            ),
                          ),
                          trailing: OutlinedButton.icon(
                            onPressed: () =>
                                ReceiptPreviewDialog.show(context, o),
                            icon: const Icon(Icons.receipt_long, size: 17),
                            label: const Text('Receipt'),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffAccountsCard extends StatelessWidget {
  final POSStore store;

  const _StaffAccountsCard({required this.store});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              const Text(
                'Staff Accounts & Credentials',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: StitchColors.textDark,
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: StitchColors.surfaceLow,
                  side: const BorderSide(
                      color: StitchColors.outlineVariant, width: 1.5),
                ),
                onPressed: () => AdminStaffDialog.show(context),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add Staff'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...store.staffAccounts.map((s) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: StitchColors.surfaceLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.name} (${s.role.label})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: StitchColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${s.username} · ${s.email} · Password: ••••••',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            color: StitchColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () =>
                        AdminStaffDialog.show(context, existing: s),
                    child: const Text('Edit'),
                  ),
                  if (s.id != store.currentUser?.id) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Delete Staff',
                      icon: const Icon(Icons.delete_outline,
                          color: StitchColors.error),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Delete Staff Account?'),
                            content: Text(
                              'Are you sure you want to remove ${s.name} (${s.role.label})? Their login credentials (${s.username}) will immediately stop working.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: StitchColors.error,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Delete Staff'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await store.deleteStaff(s.id);
                        }
                      },
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _RestaurantProfileCard extends StatefulWidget {
  final POSStore store;

  const _RestaurantProfileCard({required this.store});

  @override
  State<_RestaurantProfileCard> createState() => _RestaurantProfileCardState();
}

class _RestaurantProfileCardState extends State<_RestaurantProfileCard> {
  late TextEditingController _nameCtrl;
  late TextEditingController _taglineCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _gstinCtrl;
  late TextEditingController _upiCtrl;

  @override
  void initState() {
    super.initState();
    final s = widget.store.settings;
    _nameCtrl = TextEditingController(text: s.restaurantName);
    _taglineCtrl = TextEditingController(text: s.tagline);
    _addressCtrl = TextEditingController(text: s.address);
    _phoneCtrl = TextEditingController(text: s.phone);
    _gstinCtrl = TextEditingController(text: s.gstin);
    _upiCtrl = TextEditingController(text: s.upiId);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _taglineCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _gstinCtrl.dispose();
    _upiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              const Text(
                'Restaurant Profile & UPI QR',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: StitchColors.textDark,
                ),
              ),
              ElevatedButton(
                onPressed: () async {
                  final cleanName = _nameCtrl.text.trim();
                  if (cleanName.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: StitchColors.error,
                        content: Text('Restaurant Name cannot be blank.'),
                      ),
                    );
                    return;
                  }
                  if (!POSStore.isValidOptionalPhone(_phoneCtrl.text)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: StitchColors.error,
                        content:
                            Text('Enter a valid 10–13 digit Contact Phone.'),
                      ),
                    );
                    return;
                  }
                  final ok = await widget.store.updateRestaurantSettings(
                    widget.store.settings.copyWith(
                      restaurantName: cleanName,
                      tagline: _taglineCtrl.text.trim(),
                      address: _addressCtrl.text.trim(),
                      phone: _phoneCtrl.text.trim(),
                      gstin: _gstinCtrl.text.trim(),
                      upiId: _upiCtrl.text.trim(),
                      upiPayeeName: cleanName,
                    ),
                  );
                  if (context.mounted && ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Updated Restaurant & UPI QR Settings!'),
                      ),
                    );
                  }
                },
                child: const Text('Save Settings'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              Widget pair(Widget a, Widget b) {
                if (constraints.maxWidth >= 680) {
                  return Row(
                    children: [
                      Expanded(child: a),
                      const SizedBox(width: 12),
                      Expanded(child: b),
                    ],
                  );
                }
                return Column(
                  children: [a, const SizedBox(height: 12), b],
                );
              }

              return Column(
                children: [
                  pair(
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Restaurant Name',
                        isDense: true,
                      ),
                    ),
                    TextField(
                      controller: _taglineCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Receipt Tagline',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  pair(
                    TextField(
                      controller: _upiCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Merchant UPI ID',
                        isDense: true,
                      ),
                    ),
                    TextField(
                      controller: _gstinCtrl,
                      decoration: const InputDecoration(
                        labelText: 'GSTIN (Shown on Receipt)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  pair(
                    TextField(
                      controller: _phoneCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Contact Phone',
                        isDense: true,
                      ),
                    ),
                    TextField(
                      controller: _addressCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Address',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HybridSyncFailoverCard extends StatefulWidget {
  final POSStore store;

  const _HybridSyncFailoverCard({required this.store});

  @override
  State<_HybridSyncFailoverCard> createState() =>
      _HybridSyncFailoverCardState();
}

class _HybridSyncFailoverCardState extends State<_HybridSyncFailoverCard> {

  @override
  Widget build(BuildContext context) {
    final store = widget.store;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_done,
                  color: StitchColors.success,
                  size: 26,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Firebase Cloud Sync (Online Mode)',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                      Text(
                        store.firebase.statusMessage,
                        style: const TextStyle(
                          color: StitchColors.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: StitchColors.successBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              store.syncModeLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: StitchColors.successText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
