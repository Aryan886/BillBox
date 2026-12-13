import 'dart:io';

import 'package:path/path.dart' as p;

/// The bill file at [relativePath] (as stored in the DB, e.g.
/// `bills/2026-04/<id>.jpg`) inside the app documents directory [docsDir].
File billFile(Directory docsDir, String relativePath) =>
    File(p.join(docsDir.path, relativePath));
