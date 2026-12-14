import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_amap_map/flutter_amap_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final factory = amapViewFactory;
  final denied = throwsA(
    isA<PlatformException>().having(
      (e) => e.code,
      'code',
      'privacy_not_agreed',
    ),
  );
  Future<String> consent(bool agreed) =>
      AMapSdk.initialize(apiKey: agreed ? ' test ' : '', privacyAgreed: agreed);
  tearDown(() {
    amapViewFactory = factory;
    messenger.setMockMethodCallHandler(amapSdkChannel, null);
  });

  test(
    'revocation blocks searches and rejects stale replies after reconsent',
    () async {
      final pending = Completer<List<Object>>();
      final calls = <String>[];
      messenger.setMockMethodCallHandler(amapSdkChannel, (call) async {
        calls.add(call.method);
        if (call.method == 'initialize') {
          expect(call.arguments['apiKey'], 'test');
          return 'test';
        }
        if (call.method == 'searchPoi') return pending.future;
        return null;
      });
      await consent(true);
      final stale = expectLater(AMapPoiSearch.searchKeyword('old'), denied);
      await expectLater(consent(false), denied);
      await expectLater(AMapPoiSearch.inputTips('x'), denied);
      await expectLater(AMapGeocoder.forwardGeocode('x'), denied);
      await expectLater(
        AMapGeocoder.reverseGeocode(const AMapLatLng(1, 2)),
        denied,
      );
      expect(calls, ['initialize', 'searchPoi', 'revokePrivacyConsent']);
      await consent(true);
      pending.complete([]);
      await stale;
      expect(await AMapPoiSearch.searchKeyword('new'), isEmpty);
    },
  );

  test(
    'revocation ends all queries before the native replies arrive',
    () async {
      final search = Completer<Object>();
      final address = Completer<Object>();
      final cleanup = Completer<void>();
      messenger.setMockMethodCallHandler(amapSdkChannel, (call) async {
        switch (call.method) {
          case 'initialize':
            return 'test';
          case 'inputTips':
            return search.future;
          case 'forwardGeocode':
            return address.future;
          case 'revokePrivacyConsent':
            await cleanup.future;
            return null;
          default:
            fail(call.method);
        }
      });
      await consent(true);
      final queries = Future.wait([
        expectLater(AMapPoiSearch.inputTips('x'), denied),
        expectLater(AMapGeocoder.forwardGeocode('x'), denied),
      ]);
      final revoked = expectLater(consent(false), denied);
      await queries;
      search.completeError(PlatformException(code: 'privacy_not_agreed'));
      address.complete([]);
      cleanup.complete();
      await revoked;
    },
  );

  test('a late initialization cannot undo a refusal', () async {
    final pending = Completer<String>();
    messenger.setMockMethodCallHandler(amapSdkChannel, (call) async {
      if (call.method == 'initialize') return pending.future;
      return null;
    });
    final init = expectLater(consent(true), denied);
    await expectLater(consent(false), denied);
    pending.complete('test');
    await init;
    await expectLater(AMapPoiSearch.searchKeyword('x'), denied);
  });

  testWidgets(
    'revocation disposes old maps and reconsent creates fresh controllers',
    (tester) async {
      messenger.setMockMethodCallHandler(
        amapSdkChannel,
        (call) async => call.method == 'initialize' ? 'test' : null,
      );
      final controllers = <AMapController>[];
      final errors = <String>[];
      final disposed = <int>[];
      var nextId = 0;
      amapViewFactory = (_, created) {
        final id = nextId++;
        final channel = MethodChannel('$amapViewType/$id');
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getStatus') return 'loaded';
          if (call.method == 'dispose') disposed.add(id);
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        WidgetsBinding.instance.addPostFrameCallback((_) => created(id));
        return const SizedBox();
      };
      await consent(true);
      await tester.pumpWidget(
        AMapView(onMapCreated: controllers.add, onError: errors.add),
      );
      await tester.pump();
      await expectLater(consent(false), denied);
      expect(controllers.single.isDisposed, isTrue);
      await tester.pump();
      expect(disposed, [0]);
      expect(errors, ['privacy_not_agreed']);
      await tester.pumpWidget(
        AMapView(onMapCreated: controllers.add, zoom: 14),
      );
      expect(nextId, 1);
      await consent(true);
      await tester.pump();
      await tester.pump();
      expect(controllers, hasLength(2));
      expect(controllers.last.isDisposed, isFalse);
      await tester.pumpWidget(const SizedBox());
      expect(disposed, [0, 1]);
    },
  );

  for (final stage in ['activation', 'creation', 'failure']) {
    testWidgets('withdrawal during $stage blocks later calls and events', (
      tester,
    ) async {
      const view = MethodChannel('$amapViewType/42');
      final activation = Completer<void>();
      final methods = <String>[];
      final events = <String>[];
      late Future<void> refusal;
      void withdraw() {
        refusal = expectLater(consent(false), denied);
      }

      messenger.setMockMethodCallHandler(
        amapSdkChannel,
        (call) async => call.method == 'initialize' ? 'test' : null,
      );
      messenger.setMockMethodCallHandler(view, (call) async {
        methods.add(call.method);
        if (call.method == 'setActive' && stage == 'activation') {
          await activation.future;
        }
        if (call.method == 'getStatus') {
          return stage == 'failure' ? 'failed' : 'loaded';
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(view, null));
      amapViewFactory = (_, created) {
        WidgetsBinding.instance.addPostFrameCallback((_) => created(42));
        return const SizedBox();
      };
      await consent(true);
      await tester.pumpWidget(
        AMapView(
          onMapCreated: (_) {
            events.add('created');
            if (stage == 'creation') withdraw();
          },
          onStatusChanged: (status) {
            events.add(status.name);
            if (stage == 'failure') withdraw();
          },
          onError: events.add,
        ),
      );
      await tester.pump();
      if (stage == 'activation') {
        withdraw();
        activation.complete();
      }
      await tester.pump();
      await refusal;
      await tester.pumpWidget(const SizedBox());
      expect(methods, [
        'setActive',
        if (stage != 'activation') 'getStatus',
        'dispose',
      ]);
      expect(events, [
        if (stage == 'creation') 'created',
        if (stage == 'failure') 'failed',
        'privacy_not_agreed',
      ]);
    });
  }
}
