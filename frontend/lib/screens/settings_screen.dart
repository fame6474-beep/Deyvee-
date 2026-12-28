import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/admin_dialogs.dart';
import '../widgets/qr_code_box.dart';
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
  late TextEditingController _lanUrlCtrl;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _lanUrlCtrl = TextEditingController(
      text: widget.store.localSync.customLanHubUrl ??
          widget.store.localSync.detectedLanUrls.firstOrNull ??
          '',
    );
  }

  @override
  void dispose() {
    _lanUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final detectedUrls = store.localSync.detectedLanUrls;
    final rawHub = store.localSync.hubBaseUri?.toString();
    final isLocalhostOnly = rawHub != null &&
        (rawHub.contains('localhost') || rawHub.contains('127.0.0.1'));
    final activeLanUrl = detectedUrls.isNotEmpty
        ? detectedUrls.first
        : (!isLocalhostOnly ? rawHub : null);

    final modeColor = store.transportMode == SyncTransportMode.cloudInternet
        ? StitchColors.success
        : (store.transportMode == SyncTransportMode.wifiLanFailover
            ? StitchColors.warning
            : StitchColors.error);
    final modeBg = store.transportMode == SyncTransportMode.cloudInternet
        ? StitchColors.successBg
        : (store.transportMode == SyncTransportMode.wifiLanFailover
            ? StitchColors.warningBg
            : StitchColors.errorBg);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      store.transportMode == SyncTransportMode.cloudInternet
                          ? Icons.cloud_done
                          : Icons.wifi,
                      color: modeColor,
                      size: 26,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Internet Cloud Primary + Shop Wi-Fi LAN Failover',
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: modeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  store.syncModeLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: modeColor,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: StitchColors.outlineVariant),
          LayoutBuilder(
            builder: (context, constraints) {
              final leftCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. Normal Operation (Internet Stable): Devices sync in real time via Firebase Cloud Firestore.',
                    style:
                        TextStyle(fontSize: 12.5, color: StitchColors.textDark),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '2. Internet Fluctuations / Outage: Waiter, Kitchen TV, and Billing automatically fail over to your local PC over Wi-Fi with zero downtime, and auto-push queued bills once internet returns.',
                    style: TextStyle(
                        fontSize: 12.5, color: StitchColors.textMuted),
                  ),
                  const SizedBox(height: 14),
                  if (constraints.maxWidth >= 460)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _lanUrlCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'PC Wi-Fi Failover Hub URL (Optional)',
                              hintText: 'http://192.168.1.50:8081',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _testing
                              ? null
                              : () async {
                                  setState(() => _testing = true);
                                  await store.setLanHubUrl(_lanUrlCtrl.text);
                                  final ok =
                                      await store.testLanHubConnection();
                                  if (!context.mounted) return;
                                  setState(() => _testing = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      behavior: SnackBarBehavior.floating,
                                      content: Text(ok
                                          ? 'Shop Wi-Fi LAN Hub connected cleanly!'
                                          : 'Could not reach PC Wi-Fi Hub at ${_lanUrlCtrl.text.trim().isEmpty ? "local origin" : _lanUrlCtrl.text.trim()}.'),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.wifi_tethering, size: 16),
                          label: const Text('Save & Test Wi-Fi'),
                        ),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _lanUrlCtrl,
                          decoration: const InputDecoration(
                            labelText: 'PC Wi-Fi Failover Hub URL (Optional)',
                            hintText: 'http://192.168.1.50:8081',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: _testing
                              ? null
                              : () async {
                                  setState(() => _testing = true);
                                  await store.setLanHubUrl(_lanUrlCtrl.text);
                                  final ok =
                                      await store.testLanHubConnection();
                                  if (!context.mounted) return;
                                  setState(() => _testing = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      behavior: SnackBarBehavior.floating,
                                      content: Text(ok
                                          ? 'Shop Wi-Fi LAN Hub connected cleanly!'
                                          : 'Could not reach PC Wi-Fi Hub at ${_lanUrlCtrl.text.trim().isEmpty ? "local origin" : _lanUrlCtrl.text.trim()}.'),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.wifi_tethering, size: 16),
                          label: const Text('Save & Test Wi-Fi'),
                        ),
                      ],
                    ),
                  if (detectedUrls.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Detected PC Wi-Fi URL(s): ${detectedUrls.join("  •  ")}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: StitchColors.info,
                      ),
                    ),
                  ],
                  if (store.pendingCloudOutboxCount > 0) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final pushed = await store.flushCloudOutbox();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(pushed
                                ? 'All queued offline/LAN records pushed to Cloud Firestore!'
                                : 'Internet still unstable — queue safely preserved.'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                      label: Text(
                        'Push ${store.pendingCloudOutboxCount} Queued Change(s) to Cloud Now',
                      ),
                    ),
                  ],
                ],
              );

              final qrBox = activeLanUrl == null
                  ? const SizedBox.shrink()
                  : Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: StitchColors.surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: StitchColors.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          QrCodeBox(data: activeLanUrl, size: 120),
                          const SizedBox(height: 8),
                          const Text(
                            'Scan on Shop Wi-Fi',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: StitchColors.textDark,
                            ),
                          ),
                          Text(
                            activeLanUrl,
                            style: const TextStyle(
                              fontSize: 11,
                              color: StitchColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    );

              if (constraints.maxWidth >= 780 && activeLanUrl != null) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: leftCol),
                    const SizedBox(width: 20),
                    qrBox,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  leftCol,
                  if (activeLanUrl != null) ...[
                    const SizedBox(height: 14),
                    qrBox,
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
