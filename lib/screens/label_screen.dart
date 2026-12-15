import 'package:flutter/material.dart';

import '../models/bill_category.dart';
import '../utils/label_folders.dart';
import '../widgets/selectable_bill_grid.dart';

/// One label folder (e.g. Electricity) of a category: its bills as a
/// selectable 3-column grid. The title says where the folder is.
class LabelScreen extends StatelessWidget {
  const LabelScreen({super.key, required this.folder});

  /// A label folder: [BillFolder.label] is set.
  final BillFolder folder;

  /// The route that opens the screen for [folder].
  static Route<void> route(BillFolder folder) =>
      MaterialPageRoute(builder: (_) => LabelScreen(folder: folder));

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SelectableBillGrid(
      folder: folder,
      // Spelled as the folder is now: editing the earliest bill's note
      // can change it.
      title: (groups) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(folder.labelFolderFrom(groups)?.name ?? folder.label!),
          Text(
            placeLabel(folder.month, folder.category),
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
