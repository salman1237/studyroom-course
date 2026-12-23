import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'token_store.dart';

/// Everything private to the signed-in student on this phone (Rule B6). Sign out wipes it all; downloaded public
/// bundles may stay. Features that store private data (attempts queue, progress cache) add their wipe here.
class PrivateData {
  const PrivateData(this._tokens);

  final TokenStore _tokens;

  Future<void> wipe() async {
    await _tokens.clear();
  }
}

final privateDataProvider = Provider<PrivateData>((ref) => PrivateData(ref.watch(tokenStoreProvider)));
