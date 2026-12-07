import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../services/pdf_export_service.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';
import '../widgets/petpooja_dialogs.dart';
import '../widgets/qr_code_box.dart';

class CRMOpsScreen extends StatefulWidget {
  const CRMOpsScreen({super.key});

  @override
  State<CRMOpsScreen> createState() => _CRMOpsScreenState();
}

class _CRMOpsScreenState extends State<CRMOpsScreen> {
  int _tab = 0; // 0: Table QR Menus, 1: Reservations, 2: Guest CRM, 3: Coupons
  String _guestQuery = '';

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
                      'Guest CRM, Table Bookings & QR Menus',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.textDark,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Manage reservations, regular guests, discount coupons, and table QR standees.',
                      style: TextStyle(
                        color: StitchColors.textMuted,
                        fontSize: 14.5,
                      ),
                    ),
                  ],
                ),
                if (store.isAdmin)
                  OutlinedButton.icon(
                    onPressed: () {
                      // Jump directly to Admin & Sync tab (last tab for Admin)
                      store.setNavIndex(6);
                    },
                    icon: const Icon(Icons.settings, size: 18),
                    label: const Text('Staff & Store Settings'),
                  ),
              ],
            ),
            const SizedBox(height: 18),

            // Sub-Tab Pill Strip (matches Stitch guest_crm_reservations_qr)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SubTabButton(
                  selected: _tab == 0,
                  label: 'Table QR Menus (${store.restaurantTables.length})',
                  onTap: () => setState(() => _tab = 0),
                ),
                _SubTabButton(
                  selected: _tab == 1,
                  label: 'Reservations (${store.reservations.length})',
                  onTap: () => setState(() => _tab = 1),
                ),
                _SubTabButton(
                  selected: _tab == 2,
                  label: 'Guest CRM (${store.customers.length})',
                  onTap: () => setState(() => _tab = 2),
                ),
                if (store.currentUser?.role.canApplyOffers ?? false)
                  _SubTabButton(
                    selected: _tab == 3,
                    label: 'Promo Coupons (${store.coupons.length})',
                    onTap: () => setState(() => _tab = 3),
                  ),
              ],
            ),
            const SizedBox(height: 20),

            if (_tab == 0) _buildTableQrTab(context, store),
            if (_tab == 1) _buildReservationsTab(context, store),
            if (_tab == 2) _buildCustomersTab(context, store),
            if (_tab == 3 && (store.currentUser?.role.canApplyOffers ?? false))
              _buildCouponsTab(context, store),
          ],
        ),
      ),
    );
  }

  Widget _buildTableQrTab(BuildContext context, POSStore store) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 980
            ? 3
            : (constraints.maxWidth >= 600 ? 2 : 1);
        final cardWidth =
            (constraints.maxWidth - (cols - 1) * 18) / cols;

        return Wrap(
          spacing: 18,
          runSpacing: 18,
          children: store.restaurantTables.map((table) {
            final qrOrigin = Uri.base.scheme.startsWith('http')
                ? Uri.base.origin
                : 'https://deyvee-hotel-pos.web.app';
            final qrPayload =
                '$qrOrigin/?table=${Uri.encodeComponent(table)}';
            final areaLabel = table.toLowerCase().contains('ac')
                ? 'AC Dining · Scan to Order'
                : (table.toLowerCase().contains('takeaway')
                    ? 'Counter Pickup · Scan to Order'
                    : 'Main Hall · Scan to Order');

            return SizedBox(
              width: cardWidth.clamp(240.0, 480.0),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: StitchColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: StitchColors.outlineVariant, width: 1.5),
                ),
                child: Column(
                  children: [
                    Text(
                      table,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: StitchColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      areaLabel,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: StitchColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    QrCodeBox(
                      data: qrPayload,
                      size: 146,
                      padding: const EdgeInsets.all(8),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: StitchColors.surfaceLow,
                                side: const BorderSide(
                                    color: StitchColors.outlineVariant,
                                    width: 1.5),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              onPressed: () async {
                                try {
                                  await PdfExportService
                                      .printOrDownloadTableQrPoster(
                                    tableNumber: table,
                                    qrData: qrPayload,
                                    settings: store.settings,
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      behavior: SnackBarBehavior.floating,
                                      content: Text(
                                        'QR Poster PDF downloaded for $table',
                                      ),
                                    ),
                                  );
                                } catch (e) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      behavior: SnackBarBehavior.floating,
                                      backgroundColor: StitchColors.error,
                                      content:
                                          Text('Could not export PDF: $e'),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Poster PDF'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              onPressed: () => showDialog(
                                context: context,
                                builder: (_) => CustomerQRMenuPreviewDialog(
                                  tableNumber: table,
                                ),
                              ),
                              child: const Text('Open Menu'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildReservationsTab(BuildContext context, POSStore store) {
    final waiting =
        store.reservations.where((r) => r.status == 'Waiting').length;
    final confirmed =
        store.reservations.where((r) => r.status == 'Confirmed').length;
    final seated =
        store.reservations.where((r) => r.status == 'Seated').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _MiniStatChip(
              label: 'Waiting Queue: $waiting',
              bg: StitchColors.warningBg,
              fg: StitchColors.warningText,
              border: StitchColors.warning,
            ),
            _MiniStatChip(
              label: 'Confirmed: $confirmed',
              bg: StitchColors.infoBg,
              fg: StitchColors.info,
              border: StitchColors.info,
            ),
            _MiniStatChip(
              label: 'Seated: $seated',
              bg: StitchColors.successBg,
              fg: StitchColors.successText,
              border: StitchColors.success,
            ),
            ElevatedButton.icon(
              onPressed: () => _openAddReservationDialog(context, store),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New Reservation / Waitlist'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: StitchColors.surfaceWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
          ),
          child: store.reservations.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      'No table reservations or waiting guests yet. Add one above.',
                      style: TextStyle(color: StitchColors.textMuted),
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: store.reservations.length,
                  separatorBuilder: (_, _) => const Divider(
                      height: 1, color: StitchColors.outlineVariant),
                  itemBuilder: (_, idx) {
                    final r = store.reservations[idx];
                    Color bg = StitchColors.warningBg;
                    Color fg = StitchColors.warningText;
                    if (r.status == 'Confirmed') {
                      bg = StitchColors.infoBg;
                      fg = StitchColors.info;
                    } else if (r.status == 'Seated') {
                      bg = StitchColors.successBg;
                      fg = StitchColors.successText;
                    } else if (r.status == 'Cancelled') {
                      bg = StitchColors.surfaceMid;
                      fg = StitchColors.textMuted;
                    }

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 8),
                      leading: CircleAvatar(
                        backgroundColor: bg,
                        child: Text(
                          '${r.partySize}P',
                          style: TextStyle(
                            color: fg,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(
                        '${r.guestName} · ${r.tableNumber} (${r.timeSlot})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                      subtitle: Text(
                        'Ph: ${r.phone.isEmpty ? "N/A" : r.phone}${r.notes.isNotEmpty ? " · ${r.notes}" : ""}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: StitchColors.textMuted,
                        ),
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DropdownButton<String>(
                            value: r.status,
                            underline: const SizedBox(),
                            items: const [
                              DropdownMenuItem(
                                  value: 'Waiting', child: Text('Waiting')),
                              DropdownMenuItem(
                                  value: 'Confirmed', child: Text('Confirmed')),
                              DropdownMenuItem(
                                  value: 'Seated', child: Text('Seated')),
                              DropdownMenuItem(
                                  value: 'Cancelled', child: Text('Cancelled')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                store.updateReservationStatus(r.id, val);
                              }
                            },
                          ),
                          if (store.isAdmin)
                            IconButton(
                              tooltip: 'Delete Booking',
                              icon: const Icon(Icons.delete_outline,
                                  color: StitchColors.primary, size: 20),
                              onPressed: () => store.deleteReservation(r.id),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCustomersTab(BuildContext context, POSStore store) {
    final filtered = store.customers.where((c) {
      if (_guestQuery.trim().isEmpty) return true;
      final q = _guestQuery.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _guestQuery = v),
                decoration: const InputDecoration(
                  hintText: 'Search guest by name or mobile number...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Text(
              '${store.customers.length} ${store.customers.length == 1 ? "Guest" : "Guests"} Registered',
              style: const TextStyle(
                color: StitchColors.textMuted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: StitchColors.surfaceWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
          ),
          child: filtered.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      'No customer profiles yet. Attach a phone number while billing or QR ordering to earn loyalty points.',
                      style: TextStyle(color: StitchColors.textMuted),
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(
                      height: 1, color: StitchColors.outlineVariant),
                  itemBuilder: (_, idx) {
                    final c = filtered[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 6),
                      leading: const CircleAvatar(
                        backgroundColor: StitchColors.successBg,
                        child: Icon(Icons.person, color: StitchColors.success),
                      ),
                      title: Text(
                        '${c.name} · ${c.phone}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                      subtitle: Text(
                        '${c.visits} ${c.visits == 1 ? "visit" : "visits"} · Spent ₹${c.totalSpent.toStringAsFixed(0)} · Last visit ${DateFormat('dd MMM yyyy').format(c.lastVisit)}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: StitchColors.textMuted,
                        ),
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: StitchColors.warningBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: StitchColors.warning),
                            ),
                            child: Text(
                              '${c.loyaltyPoints} pts',
                              style: const TextStyle(
                                color: StitchColors.warningText,
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          if (store.isAdmin)
                            IconButton(
                              tooltip: 'Delete Customer',
                              icon: const Icon(Icons.delete_outline,
                                  color: StitchColors.primary, size: 20),
                              onPressed: () => store.deleteCustomer(c.id),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCouponsTab(BuildContext context, POSStore store) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Active Promotional Coupons & Offers',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: StitchColors.textDark,
              ),
            ),
            if (store.isAdmin)
              ElevatedButton.icon(
                onPressed: () => _openAddCouponDialog(context, store),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Promo Coupon'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: StitchColors.surfaceWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
          ),
          child: store.coupons.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'No promo coupons configured.',
                      style: TextStyle(color: StitchColors.textMuted),
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: store.coupons.length,
                  separatorBuilder: (_, _) => const Divider(
                      height: 1, color: StitchColors.outlineVariant),
                  itemBuilder: (_, idx) {
                    final c = store.coupons[idx];
                    final valLabel = c.type == 'percent'
                        ? '${c.value.toStringAsFixed(0)}% OFF'
                        : '₹${c.value.toStringAsFixed(0)} FLAT OFF';
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 6),
                      leading: CircleAvatar(
                        backgroundColor: c.isActive
                            ? StitchColors.successBg
                            : StitchColors.surfaceMid,
                        child: Icon(
                          Icons.local_offer,
                          color: c.isActive
                              ? StitchColors.success
                              : StitchColors.textMuted,
                        ),
                      ),
                      title: Text(
                        '${c.code} · $valLabel',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: StitchColors.textDark,
                        ),
                      ),
                      subtitle: Text(
                        'Min order: ₹${c.minOrderAmount.toStringAsFixed(0)} · ${c.isActive ? "Active" : "Paused"}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: StitchColors.textMuted,
                        ),
                      ),
                      trailing: store.isAdmin
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Switch(
                                  value: c.isActive,
                                  onChanged: (_) => store.toggleCoupon(c.code),
                                ),
                                IconButton(
                                  tooltip: 'Delete Coupon',
                                  icon: const Icon(Icons.delete_outline,
                                      color: StitchColors.primary),
                                  onPressed: () => store.deleteCoupon(c.code),
                                ),
                              ],
                            )
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _openAddReservationDialog(
      BuildContext context, POSStore store) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final partyCtrl = TextEditingController(text: '4');
    final slotCtrl = TextEditingController(text: '8:00 PM');
    final notesCtrl = TextEditingController();
    String selectedTable = store.restaurantTables.first;
    String? nameError;
    String? phoneError;
    String? partyError;
    bool confirmOverlap = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final conflict =
              store.findReservationConflict(selectedTable, slotCtrl.text);
          return AlertDialog(
            title: const Text('New Table Reservation / Waitlist'),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    onChanged: (_) => setModalState(() => nameError = null),
                    decoration: InputDecoration(
                      labelText: 'Guest Name *',
                      isDense: true,
                      errorText: nameError,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          onChanged: (_) =>
                              setModalState(() => phoneError = null),
                          decoration: InputDecoration(
                            labelText: 'Mobile No',
                            isDense: true,
                            errorText: phoneError,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 96,
                        child: TextField(
                          controller: partyCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) =>
                              setModalState(() => partyError = null),
                          decoration: InputDecoration(
                            labelText: 'Guests',
                            isDense: true,
                            errorText: partyError,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedTable,
                          decoration: const InputDecoration(
                            labelText: 'Preferred Table',
                            isDense: true,
                          ),
                          items: store.restaurantTables
                              .map((t) =>
                                  DropdownMenuItem(value: t, child: Text(t)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() {
                                selectedTable = v;
                                confirmOverlap = false;
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: slotCtrl,
                          onChanged: (_) =>
                              setModalState(() => confirmOverlap = false),
                          decoration: const InputDecoration(
                            labelText: 'Time Slot / Wait',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (conflict != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: StitchColors.warningBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: StitchColors.warning),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 18, color: StitchColors.warningText),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$conflict Click "Book Anyway" to override.',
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Special Notes (e.g. Birthday, Highchair)',
                      isDense: true,
                    ),
                  ),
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
                  final cleanName = nameCtrl.text.trim();
                  if (cleanName.isEmpty) {
                    setModalState(() => nameError = 'Guest name is required');
                    return;
                  }
                  if (!POSStore.isValidOptionalPhone(phoneCtrl.text)) {
                    setModalState(
                        () => phoneError = 'Enter 10–13 digit phone number');
                    return;
                  }
                  final parsedParty = int.tryParse(partyCtrl.text.trim());
                  if (parsedParty == null || parsedParty < 1) {
                    setModalState(() => partyError = 'Min 1');
                    return;
                  }
                  if (conflict != null && !confirmOverlap) {
                    setModalState(() => confirmOverlap = true);
                    return;
                  }
                  final res = await store.addReservation(
                    guestName: cleanName,
                    phone: phoneCtrl.text,
                    partySize: parsedParty,
                    tableNumber: selectedTable,
                    timeSlot: slotCtrl.text,
                    notes: notesCtrl.text,
                    allowConflictOverride: confirmOverlap,
                  );
                  if (ctx.mounted && res != null) Navigator.pop(ctx);
                },
                child: Text(
                  conflict != null && confirmOverlap
                      ? 'Book Anyway'
                      : 'Save Booking',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openAddCouponDialog(
      BuildContext context, POSStore store) async {
    final codeCtrl = TextEditingController();
    final valCtrl = TextEditingController(text: '10');
    final minCtrl = TextEditingController(text: '300');
    String type = 'percent';
    String? codeError;
    String? valError;
    String? minError;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create Promo Coupon'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setModalState(() => codeError = null),
                  decoration: InputDecoration(
                    labelText: 'Coupon Code (e.g. FEST15)',
                    isDense: true,
                    errorText: codeError,
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'percent', label: Text('% Percent')),
                    ButtonSegment(value: 'flat', label: Text('Flat ₹')),
                  ],
                  selected: {type},
                  onSelectionChanged: (s) => setModalState(() {
                    type = s.first;
                    valError = null;
                  }),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: valCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setModalState(() => valError = null),
                        decoration: InputDecoration(
                          labelText:
                              type == 'percent' ? 'Discount %' : 'Flat ₹',
                          isDense: true,
                          errorText: valError,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) => setModalState(() => minError = null),
                        decoration: InputDecoration(
                          labelText: 'Min Bill ₹',
                          isDense: true,
                          errorText: minError,
                        ),
                      ),
                    ),
                  ],
                ),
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
                final cleanCode = codeCtrl.text.trim().toUpperCase();
                final parsedVal = double.tryParse(valCtrl.text.trim());
                final parsedMin = double.tryParse(minCtrl.text.trim()) ?? -1;

                if (cleanCode.length < 3 ||
                    !RegExp(r'^[A-Z0-9_-]+$').hasMatch(cleanCode) ||
                    RegExp(r'^\d+$').hasMatch(cleanCode)) {
                  setModalState(() => codeError =
                      'Use >= 3 chars with letters (e.g. FEST15)');
                  return;
                }
                if (store.coupons
                    .any((c) => c.code.toUpperCase() == cleanCode)) {
                  setModalState(() => codeError = 'Code already exists');
                  return;
                }
                if (parsedVal == null || !parsedVal.isFinite || parsedVal <= 0) {
                  setModalState(() => valError = 'Must be > 0');
                  return;
                }
                if (type == 'percent' && parsedVal > 100) {
                  setModalState(() => valError = 'Max 100%');
                  return;
                }
                if (!parsedMin.isFinite || parsedMin < 0) {
                  setModalState(() => minError = 'Cannot be < 0');
                  return;
                }

                final ok = await store.addCoupon(
                  code: cleanCode,
                  type: type,
                  value: parsedVal,
                  minOrderAmount: parsedMin,
                );
                if (ctx.mounted && ok) Navigator.pop(ctx);
              },
              child: const Text('Create Coupon'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubTabButton extends StatelessWidget {
  final bool selected;
  final String label;
  final VoidCallback onTap;

  const _SubTabButton({
    required this.selected,
    required this.label,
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
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? StitchColors.primary
                  : StitchColors.outlineVariant,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : StitchColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final Color border;

  const _MiniStatChip({
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}
