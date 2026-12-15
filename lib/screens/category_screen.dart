import 'package:flutter/material.dart';

import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/label_folders.dart';
import '../widgets/folder_tile.dart';
import '../widgets/selectable_bill_grid.dart';
import 'label_screen.dart';

/// One category of a month: a folder per label in a 2-column grid, then
/// the bills without a label as a selectable 3-column grid.
class CategoryScreen extends StatelessWidget {
  const CategoryScreen({
    super.key,
    required this.month,
    required this.category,
  });

  final YearMonth month;
  final BillCategory category;

  /// Names this screen's route, so screens above it can go back to it.
  static const routeName = 'category';

  /// The route that opens the screen for [category] of [month].
  static Route<void> route(YearMonth month, BillCategory category) =>
      MaterialPageRoute(
        settings: const RouteSettings(name: routeName),
        builder: (_) => CategoryScreen(month: month, category: category),
      );

  /// After bills of a folder changed, leaves screens that have nothing left
  /// to show: back to Home if the month is empty ([monthEmpty]), else back
  /// to the category screen if the folder is empty ([folderEmpty]). The
  /// category screen itself always stays, even with no bills.
  static void leaveIfEmptied(
    NavigatorState navigator, {
    required bool monthEmpty,
    required bool folderEmpty,
  }) {
    if (monthEmpty) {
      navigator.popUntil((route) => route.isFirst);
    } else if (folderEmpty) {
      navigator.popUntil(
        (route) => route.settings.name == routeName || route.isFirst,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SelectableBillGrid(
      folder: BillFolder(month, category),
      title: (_) => Text(placeLabel(month, category)),
      header: (groups) {
        if (groups.folders.isEmpty && groups.loose.isEmpty) {
          return [const SliverToBoxAdapter(child: _EmptyCategory())];
        }
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              0,
            ),
            sliver: SliverGrid(
              gridDelegate: folderGridDelegate,
              delegate: SliverChildListDelegate([
                for (final folder in groups.folders)
                  FolderTile(
                    title: folder.name,
                    billCount: folder.bills.length,
                    latestBill: folder.bills.last,
                    onTap: () => Navigator.push(
                      context,
                      LabelScreen.route(
                        BillFolder(month, category, label: folder.name),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ];
      },
    );
  }
}

class _EmptyCategory extends StatelessWidget {
  const _EmptyCategory();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.s5xl),
      child: Text(
        'No bills here yet. Tap Add bill to add some.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: AppColors.body),
      ),
    );
  }
}
