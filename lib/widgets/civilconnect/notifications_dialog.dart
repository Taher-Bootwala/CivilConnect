import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/civilconnect_tokens.dart';
import '../../services/supabase_service.dart';

Future<void> showNotificationsDialog(
  BuildContext context,
  SupabaseClient db,
  String userId,
) async {
  final rows = List<Map<String, dynamic>>.from(
    await db
        .from('notifications')
        .select('id, title, body, notification_type, is_read, created_at')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50) as List,
  );

  if (!context.mounted) return;
  final api = SupabaseService(db);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: CivilConnectColors.pureWhite,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: CivilConnectColors.borderColor,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Notifications', style: CivilConnectTypography.cardTitle()),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: CivilConnectColors.borderColor),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(
                      'No notifications yet.',
                      style: CivilConnectTypography.body(
                        color: CivilConnectColors.secondaryText,
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final n = rows[i];
                      final isRead = n['is_read'] == true;
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          if (!isRead) {
                            await api.markNotificationAsRead(n['id'] as String);
                            if (ctx.mounted) Navigator.pop(ctx);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isRead
                                ? CivilConnectColors.lightNeutral
                                : CivilConnectColors.warningSurface
                                    .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isRead
                                  ? CivilConnectColors.borderColor
                                  : CivilConnectColors.signatureYellow,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      (n['title'] ?? '').toString(),
                                      style: CivilConnectTypography.body(weight: FontWeight.w600),
                                    ),
                                  ),
                                  if (!isRead)
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: CivilConnectColors.carbonBlack,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                (n['body'] ?? '').toString(),
                                style: CivilConnectTypography.supporting(),
                              ),
                            ],
                          ),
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
