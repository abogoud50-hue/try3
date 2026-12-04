import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers.dart';

Future<void> signOutAndReset(WidgetRef ref) async {
  await Supabase.instance.client.auth.signOut();
  ref.invalidate(currentUserProvider);
}
