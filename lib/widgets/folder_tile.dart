import 'package:flutter/material.dart';

import '../models/bill.dart';
import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import 'app_card.dart';
import 'bill_thumbnail.dart';

/// The 2-column grid that [FolderTile]s sit in, on every level.
const folderGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 2,
  mainAxisSpacing: AppSpacing.md,
  crossAxisSpacing: AppSpacing.md,
  // Taller than wide: thumbnail on top, text below.
  childAspectRatio: 0.8,
);

/// A folder of bills (a month, a category or a label): the thumbnail of
/// its most recently added bill on top, then its [title] and "7 bills".
/// An empty folder ([latestBill] null) shows a folder icon instead.
class FolderTile extends StatelessWidget {
  const FolderTile({
    super.key,
    required this.title,
    required this.billCount,
    required this.latestBill,
    required this.onTap,
  });

  final String title;
  final int billCount;
  final Bill? latestBill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      padding: EdgeInsets.zero,
      // The card's shadow sits outside; the clip rounds the photo's corners.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Takes whatever height the text leaves, so large system font
                // sizes shrink the picture instead of overflowing the tile.
                Expanded(
                  child: switch (latestBill) {
                    final bill? => BillThumbnail(bill: bill),
                    null => const ColoredBox(
                      color: AppColors.canvasSoft,
                      child: ThumbnailPlaceholder(Icons.folder_outlined),
                    ),
                  },
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium,
                      ),
                      Text(
                        billCountLabel(billCount),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.mute,
                        ),
                      ),
                    ],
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
