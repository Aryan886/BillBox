import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bill_repository.dart';

/// The app's one BillRepository.
///
/// Opening the database is async, but we don't want every screen to handle a
/// "still loading" state just to get the repository. So main() opens the
/// database before the app starts and overrides this provider with the real
/// repository. Reading it without that override is a programming error.
final billRepositoryProvider = Provider<BillRepository>((ref) {
  throw UnimplementedError('billRepositoryProvider is overridden in main()');
});
