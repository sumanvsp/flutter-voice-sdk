import 'package:flutter/foundation.dart';

/// APNs environment associated with an iOS VoIP device token.
enum PushEnvironment {
  debug('debug'),
  production('production');

  const PushEnvironment(this.value);

  final String value;
}

PushEnvironment resolvePushEnvironment(PushEnvironment? environment) =>
    environment ??
    (kDebugMode ? PushEnvironment.debug : PushEnvironment.production);
