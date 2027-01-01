import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huarunwin/onq/onq_activity.dart';
import 'package:huarunwin/onq/onq_history.dart';
import 'package:huarunwin/onq/onq_measurement_store.dart';
import 'package:huarunwin/onq/onq_models.dart';
import 'package:huarunwin/onq/onq_panels.dart';
import 'package:huarunwin/onq/onq_quality_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:shared_preferences/shared_preferences.dart';

final _at = DateTime.utc(2026, 12, 30);
const OnqProfile _profile = (1, null);

OnqMeasurementRound _round(
  int minute,
  int size, {
  int offset = 0,
  int profile = 1,
  bool auto = false,
}) => OnqMeasurementRound(
  id: '$minute-$offset-$profile-$auto',
  startedAt: _at.add(Duration(minutes: minute)),
  profileId: profile,
  profileLabel: '示例',
  subscriptionDomain: null,
  testUrl: '',
  timeoutMs: null,
  unifiedDelay: null,
  trigger: auto ? 'unknown' : 'manual',
  origin: auto ? OnqOrigin.nativeObservation : OnqOrigin.native,
  nodes: [
    for (int i = offset; i < size + offset; i++)
      OnqNodeResult(
        localKey: 'v2:$i',
        originalName: '香港 $i',
        protocol: 'ss',
        status: OnqResultStatus.success,
        delayMs: 20 + i,
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OnqInvitations invites;
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    invites = OnqInvitations(prefs);
  });
  bool offered(List<OnqMeasurementRound> rounds, {DateTime? at}) =>
      invites.invitation(
        rounds,
        _profile,
        (_) => true,
        at ?? _at.add(const Duration(hours: 1)),
      ) !=
      null;

  test(
    'manual batches are scoped by profile, grouped by start, and deduplicated',
    () {
      expect(offered([_round(1, 10)]), isTrue);
      expect(
        offered([
          _round(1, 9),
          _round(2, 1),
          _round(3, 10, profile: 2),
          _round(4, 10, auto: true),
        ]),
        isFalse,
      );
      expect(offered([_round(1, 4), _round(2, 2), _round(3, 4)]), isTrue);
      final same = [_round(1, 5), _round(1, 5, offset: 5)];
      expect(offered(same), isTrue);
      expect(OnqRange.latest.select(same, _at), same.map((r) => r.id).toSet());
      expect(offered([_round(1, 5), _round(1, 5, offset: 3)]), isFalse);
      expect(
        invites.invitation(
          same,
          _profile,
          (n) => n.originalName != '香港 0',
          _at,
        ),
        isNull,
      );
    },
  );
  test('debug prompts once per manual queue, even for one node', () async {
    final single = _round(1, 1);
    final next = _round(2, 1);
    final otherTarget = _round(2, 2, offset: 1);
    final rounds = [
      single,
      next,
      otherTarget,
      _round(2, 10, profile: 2),
      _round(2, 10, auto: true),
    ];
    final now = _at.add(const Duration(hours: 1));
    OnqOffer? prompt() =>
        invites.takePrompt(rounds, _profile, (_) => true, now);
    await invites.submitted(now);
    await invites.postpone(now);
    await invites.enable(false);
    expect(prompt(), isNull);
    invites.completedBatch.value = single.startedAt;
    expect(prompt()?.ids, {single.id});
    expect(prompt(), isNull);
    invites.completedBatch.value = next.startedAt;
    final offer = prompt();
    expect(offer?.ids, {next.id, otherTarget.id});
    expect(offer?.nodes, 3);
    expect(offer?.batches, 1);
    expect(prompt(), isNull);
    expect(invites.enabled, isFalse);
    expect(offered(rounds), isFalse);
  });
  test('normal builds only prompt for eligible new batches', () async {
    final large = _round(1, 10);
    final single = _round(2, 1);
    final another = _round(3, 3);
    final rounds = [large, single, another];
    OnqOffer? prompt() => invites.takePrompt(
      rounds,
      _profile,
      (_) => true,
      _at.add(const Duration(hours: 1)),
      debugEveryBatch: false,
    );
    expect(prompt(), isNull);
    invites.completedBatch.value = single.startedAt;
    expect(prompt(), isNull);
    invites.completedBatch.value = large.startedAt;
    expect(prompt()?.ids, {large.id, another.id});
    invites.completedBatch.value = another.startedAt;
    expect(prompt(), isNull);
    expect(offered(rounds), isTrue);
    await invites.enable(false);
    expect(prompt(), isNull);
    await invites.enable(true);
    await invites.postpone(_at);
    expect(prompt(), isNull);
  });
  test(
    'snooze, explicit opt out, and weekly eligibility survive reopening',
    () async {
      final many = [_round(1, 10)];
      final later = _at.add(const Duration(days: 7));
      await invites.postpone(_at);
      invites = OnqInvitations(prefs);
      expect(offered(many), isFalse);
      expect(offered(many, at: later), isTrue);
      await invites.enable(false);
      invites = OnqInvitations(prefs);
      expect(offered(many, at: later), isFalse);
      await invites.enable(true);
      await invites.submitted(_at.add(const Duration(minutes: 3)));
      expect(offered(many, at: later), isFalse);
      final newer = [_round(4, 2)];
      expect(offered(newer, at: later), isFalse);
      expect(offered(newer, at: later.add(const Duration(minutes: 3))), isTrue);
      expect(
        offered([_round(4, 1)], at: later.add(const Duration(days: 1))),
        isFalse,
      );
    },
  );
  test(
    'contributions count retained results once and exclude pending receipts',
    () {
      final first = _round(1, 3);
      final next = _round(2, 2);
      final receipts = {
        first.nodes[0]: 12,
        first.nodes[1]: 0,
        next.nodes[0]: 13,
        next.nodes[1]: 13,
      };
      OnqShareHistory stats(List<OnqMeasurementRound> rows) =>
          OnqShareHistory(rows, (node) => receipts[node]);
      final history = stats([first, next]);
      expect(history.records, 3);
      expect(history.nodes, 2);
      expect(history.counts, {0: 1, 12: 1, 13: 2});
      expect(history.groups[0], {first});
      receipts[first.nodes[0]] = 14;
      expect(stats([first, next]).records, 3);
      receipts[first.nodes[1]] = 14;
      expect(stats([first, next]).records, 4);
      expect(stats([first]).records, 2);
      expect(stats([]).nodes, 0);
    },
  );

  test(
    'only confirmed outcomes enter the denominator and successes enter median',
    () {
      final nodes = _round(1, 2).nodes;
      final stats = OnqDelayStats([
        ...nodes,
        nodes.first.copyWith(status: OnqResultStatus.timeout),
        nodes.first.copyWith(status: OnqResultStatus.unknown),
      ]);
      expect(stats.median, 20.5);
      expect(stats.nodes, hasLength(2));
      expect(stats.rate, '66.7%');
      expect(stats.unknown, 1);
      expect(OnqDelayStats([]).rate, '—');
    },
  );

  testWidgets(
    'quality page, invite banner, settings, and disclosure render cleanly on narrow screens',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('onq-quality-ui-'),
      ))!;
      addTearDown(() => root.delete(recursive: true));
      final store = (await tester.runAsync(() async {
        final store = await OnqMeasurementStore.open(root, preferences: prefs);
        await store.add(_round(1, 10));
        await store.add(
          OnqMeasurementRound(
            id: 'svc-1',
            startedAt: _at.add(const Duration(minutes: 5)),
            profileId: 1,
            profileLabel: '示例',
            subscriptionDomain: null,
            testUrl: '',
            timeoutMs: null,
            unifiedDelay: null,
            trigger: 'unknown',
            origin: OnqOrigin.nativeObservation,
            nodes: [
              OnqNodeResult(
                localKey: 'v2:svc',
                originalName: '日本 01',
                protocol: 'vless',
                status: OnqResultStatus.unknown,
                observedAt: _at.add(const Duration(minutes: 5)),
                serviceChecks: [
                  OnqServiceCheck(
                    service: OnqService.chatgpt,
                    status: OnqServiceStatus.available,
                    checkedAt: _at.add(const Duration(minutes: 5)),
                    region: 'JP',
                    delayMs: 210,
                  ),
                ],
              ),
            ],
          ),
        );
        store.live
          ..profile = _profile
          ..label = '示例'
          ..onProxies = true;
        return store;
      }))!;

      await tester.pumpWidget(
        prism.Theme(
          data: prism.ThemeData(),
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (ctx) => OnqInvite(
                      store: store,
                      host: ctx,
                      openQuality: () {},
                      proxies: true,
                      compact: true,
                    ),
                  ),
                  Expanded(child: OnqQualityPage(store: store, embedded: true)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('节点延迟'), findsOneWidget);
      expect(find.text('查看并分享'), findsOneWidget);

      await tester.tap(find.text('服务检测'));
      await tester.pumpAndSettle();
      expect(find.text('ChatGPT'), findsOneWidget);
      expect(find.text('可用'), findsOneWidget);

      await tester.tap(find.text('分享历史'));
      await tester.pumpAndSettle();
      expect(find.text('我的 ONQ 贡献'), findsOneWidget);

      await tester.tap(find.text('了解 ONQ'));
      await tester.pumpAndSettle();
      expect(find.text('Open Network Quality'), findsOneWidget);
      expect(find.text('直投 GitHub，零中转'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
