import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../services/pdf_export_service.dart';
import '../state/pos_store.dart';
import '../theme/stitch_theme.dart';

class KOTScreen extends StatelessWidget {
  const KOTScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<POSStore>();
    final canAdvance = store.currentUser?.role.canAdvanceKOT ?? false;

    final activeKots = store.kots
        .where((k) =>
            k.status == KOTStatus.pending || k.status == KOTStatus.preparing)
        .toList();
    final completedKots = store.kots
        .where((k) =>
            k.status == KOTStatus.ready || k.status == KOTStatus.served)
        .toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Live Kitchen KOT Queue',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: StitchColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    canAdvance
                        ? 'Tap the large action button on each ticket to update order status.'
                        : 'Live Order Status — track when Kitchen marks table dishes Ready to serve.',
                    style: const TextStyle(
                      color: StitchColors.textMuted,
                      fontSize: 14.5,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: StitchColors.warningBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: StitchColors.warning, width: 1.5),
                    ),
                    child: Text(
                      '${activeKots.length} Active Tickets',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: StitchColors.warningText,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: StitchColors.successBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: StitchColors.success, width: 1.5),
                    ),
                    child: Text(
                      '${completedKots.length} Ready / Served',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: StitchColors.successText,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                final activeLane = _KOTLane(
                  title: 'Active Kitchen Queue (${activeKots.length})',
                  icon: Icons.soup_kitchen,
                  accentColor: StitchColors.warning,
                  tickets: activeKots,
                  canAdvance: canAdvance,
                );
                final readyLane = _KOTLane(
                  title: 'Ready & Served (${completedKots.length})',
                  icon: Icons.restaurant,
                  accentColor: StitchColors.success,
                  tickets: completedKots,
                  canAdvance: canAdvance,
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: activeLane),
                      const SizedBox(width: 20),
                      Expanded(child: readyLane),
                    ],
                  );
                }
                return SingleChildScrollView(
                  child: Column(
                    children: [
                      SizedBox(height: 460, child: activeLane),
                      const SizedBox(height: 16),
                      SizedBox(height: 460, child: readyLane),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _KOTLane extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final List<KOTTicket> tickets;
  final bool canAdvance;

  const _KOTLane({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.tickets,
    required this.canAdvance,
  });

  ({Color bg, Color fg, Color border}) _statusStyle(KOTStatus status) {
    switch (status) {
      case KOTStatus.pending:
        return (
          bg: StitchColors.warningBg,
          fg: StitchColors.warningText,
          border: StitchColors.warning,
        );
      case KOTStatus.preparing:
        return (
          bg: const Color(0xFFFFF5F5),
          fg: StitchColors.primary,
          border: StitchColors.primary,
        );
      case KOTStatus.ready:
        return (
          bg: StitchColors.successBg,
          fg: StitchColors.successText,
          border: StitchColors.success,
        );
      case KOTStatus.served:
        return (
          bg: StitchColors.surfaceMid,
          fg: StitchColors.textMuted,
          border: StitchColors.outlineVariant,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<POSStore>();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: StitchColors.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StitchColors.outlineVariant, width: 1.5),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, color: accentColor, size: 22),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: StitchColors.textDark,
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: StitchColors.outlineVariant),
          Expanded(
            child: tickets.isEmpty
                ? const Center(
                    child: Text(
                      'No tickets in this lane',
                      style: TextStyle(
                        color: StitchColors.textMuted,
                        fontSize: 15,
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: tickets.length,
                    itemBuilder: (context, index) {
                      final kot = tickets[index];
                      final st = _statusStyle(kot.status);
                      final next = kot.status.next;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: StitchColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: st.border, width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: kot.status == KOTStatus.ready
                                            ? StitchColors.successBg
                                            : StitchColors.surfaceLow,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                            color: StitchColors.outlineVariant),
                                      ),
                                      child: Text(
                                        kot.tableNumber,
                                        style: const TextStyle(
                                          color: StitchColors.textDark,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      kot.id,
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: StitchColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: st.bg,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(color: st.border),
                                      ),
                                      child: Text(
                                        kot.status.label,
                                        style: TextStyle(
                                          color: st.fg,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (store.isAdmin)
                                      IconButton(
                                        tooltip: 'Delete KOT',
                                        icon: const Icon(Icons.delete_outline,
                                            size: 19,
                                            color: StitchColors.error),
                                        onPressed: () async {
                                          final ok = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: Text(
                                                  'Delete KOT ${kot.id}?'),
                                              content: const Text(
                                                'This removes the KOT ticket and restores its dish & ingredient stock.',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(ctx, false),
                                                  child: const Text('Cancel'),
                                                ),
                                                ElevatedButton(
                                                  style: ElevatedButton
                                                      .styleFrom(
                                                    backgroundColor:
                                                        StitchColors.error,
                                                    foregroundColor:
                                                        Colors.white,
                                                  ),
                                                  onPressed: () =>
                                                      Navigator.pop(ctx, true),
                                                  child: const Text('Delete'),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (ok == true) {
                                            await store.deleteKOT(kot.id);
                                          }
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${DateFormat('hh:mm a').format(kot.createdAt)} · ${kot.orderSource == "Dine-In" ? "By ${kot.waiterName}" : "Ordered via ${kot.orderSource}"}',
                                  style: const TextStyle(
                                    color: StitchColors.textMuted,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ...kot.items.map(
                              (item) => Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: StitchColors.surfaceLow,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.name,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: StitchColors.textDark,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          item.unitNote.isNotEmpty
                                              ? item.unitNote
                                              : '${item.quantity}x',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: kot.status == KOTStatus.ready
                                                ? StitchColors.success
                                                : StitchColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (item.cookingNote.trim().isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Chef Note: ${item.cookingNote}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: StitchColors.warning,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                if (canAdvance && next != null) ...[
                                  Expanded(
                                    child: SizedBox(
                                      height: 46,
                                      child: next == KOTStatus.served
                                          ? OutlinedButton.icon(
                                              onPressed: () => store
                                                  .advanceKOTStatus(kot.id),
                                              icon: const Icon(Icons.done_all,
                                                  size: 18),
                                              label: Text(next.actionLabel),
                                            )
                                          : ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    next == KOTStatus.ready
                                                        ? StitchColors.success
                                                        : StitchColors.warning,
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () => store
                                                  .advanceKOTStatus(kot.id),
                                              icon: Icon(
                                                next == KOTStatus.ready
                                                    ? Icons.check_circle_outline
                                                    : Icons.soup_kitchen,
                                                size: 18,
                                              ),
                                              label: Text(next.actionLabel),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                SizedBox(
                                  height: 46,
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        PdfExportService.printKOT(kot),
                                    icon: const Icon(Icons.print, size: 17),
                                    label: const Text('Print'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
