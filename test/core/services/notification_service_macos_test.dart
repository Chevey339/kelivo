import 'package:Kelivo/core/services/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'macOS defers permission until the user enables notifications',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      MacOSFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      var allowed = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'initialize') return false;
        if (call.method == 'requestPermissions') return allowed;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });

      await NotificationService.ensureInitialized();
      expect(calls.map((call) => call.method), [
        'initialize',
        'getNotificationAppLaunchDetails',
      ]);
      final settings = calls.first.arguments as Map;
      expect(settings['requestAlertPermission'], isFalse);
      expect(settings['requestBadgePermission'], isFalse);
      expect(settings['requestSoundPermission'], isFalse);

      expect(
        await NotificationService.requestDesktopCompletionPermission(),
        isFalse,
      );
      allowed = true;
      expect(
        await NotificationService.requestDesktopCompletionPermission(),
        isTrue,
      );
      await NotificationService.showChatCompleted(conversationId: 'chat');
      expect(calls.where((call) => call.method == 'initialize'), hasLength(1));
      expect(calls.last.method, 'show');
      expect(calls.last.arguments['payload'], 'chat-complete:chat');
    },
  );
}
