import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telnyx_webrtc/config/telnyx_config.dart';
import 'package:telnyx_webrtc/model/push_notification.dart';
import 'package:telnyx_webrtc/telnyx_client.dart';
import 'package:telnyx_webrtc/tx_socket.dart';
import 'package:telnyx_webrtc/utils/logging/log_level.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingTxSocket socket;
  late TelnyxClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    socket = RecordingTxSocket();
    client = TelnyxClient()..txSocket = socket;
  });

  tearDown(() => client.dispose());

  test('push attach uses the same debug environment as login', () async {
    client.handlePushNotification(
      PushMetaData(callId: 'call-1', voiceSdkId: 'voice-1'),
      credentialConfig(),
      null,
    );

    socket.emitMessage(
      '{"jsonrpc":"2.0","id":"reg","result":{"params":{"state":"REGED"}}}',
    );
    await pumpEventQueue();

    final attach = socket.jsonMessages.singleWhere(
      (message) => message['method'] == 'telnyx_rtc.attachCalls',
    );
    final variables = attach['params']['userVariables'] as Map;
    expect(variables['push_notification_environment'], 'debug');
  });

  test('disable push identifies the registered token and environment', () {
    client.credentialLogin(credentialConfig());
    client.disablePushNotifications();

    final disable = socket.jsonMessages.singleWhere(
      (message) => message['method'] == 'telnyx_rtc.disable_push_notification',
    );
    final variables = disable['params']['User-Agent'] as Map;
    expect(variables['push_device_token'], 'device-token');
    expect(variables['push_notification_environment'], 'debug');
    expect(variables, isNot(contains('push_notification_token')));
  });

  test('one configured environment controls login attach and disable',
      () async {
    final config = credentialConfig(
      pushEnvironment: PushEnvironment.production,
    );
    client.handlePushNotification(
      PushMetaData(callId: 'call-2', voiceSdkId: 'voice-2'),
      config,
      null,
    );
    socket.emitOpen();
    socket.emitMessage(
      '{"jsonrpc":"2.0","id":"reg","result":{"params":{"state":"REGED"}}}',
    );
    await pumpEventQueue();
    client.disablePushNotifications();

    final login = socket.jsonMessages.singleWhere(
      (message) => message['method'] == 'login',
    );
    final loginVariables = login['params']['userVariables'] as Map;
    expect(loginVariables['push_notification_environment'], 'production');

    final attach = socket.jsonMessages.singleWhere(
      (message) => message['method'] == 'telnyx_rtc.attachCalls',
    );
    final attachVariables = attach['params']['userVariables'] as Map;
    expect(attachVariables['push_notification_environment'], 'production');

    final disable = socket.jsonMessages.singleWhere(
      (message) => message['method'] == 'telnyx_rtc.disable_push_notification',
    );
    final disableVariables = disable['params']['User-Agent'] as Map;
    expect(disableVariables['push_notification_environment'], 'production');
  });

  test('disable can remove a stale association from another environment', () {
    client.credentialLogin(
      credentialConfig(pushEnvironment: PushEnvironment.debug),
    );
    client.disablePushNotifications(
      pushEnvironment: PushEnvironment.production,
    );

    final disable = socket.jsonMessages.singleWhere(
      (message) => message['method'] == 'telnyx_rtc.disable_push_notification',
    );
    final variables = disable['params']['User-Agent'] as Map;
    expect(variables['push_notification_environment'], 'production');
  });
}

CredentialConfig credentialConfig({PushEnvironment? pushEnvironment}) =>
    CredentialConfig(
      sipUser: 'user',
      sipPassword: 'password',
      sipCallerIDName: 'caller',
      sipCallerIDNumber: '100',
      notificationToken: 'device-token',
      autoReconnect: false,
      logLevel: LogLevel.none,
      debug: false,
      pushEnvironment: pushEnvironment,
    );

class RecordingTxSocket extends TxSocket {
  RecordingTxSocket() : super('wss://example.test');

  final sentMessages = <dynamic>[];

  List<Map<String, dynamic>> get jsonMessages => sentMessages
      .whereType<String>()
      .map((message) => jsonDecode(message) as Map<String, dynamic>)
      .toList();

  @override
  void connect() {}

  @override
  void close() {}

  @override
  void send(dynamic data) => sentMessages.add(data);

  void emitMessage(dynamic data) => onMessage(data);

  void emitOpen() => onOpen();
}
