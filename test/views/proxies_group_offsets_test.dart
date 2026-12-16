import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/views/proxies/common.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freezed_annotation/freezed_annotation.dart'
    show EqualUnmodifiableListView;

Group _group(String name) => Group(type: GroupType.Selector, name: name);

void main() {
  test('an offset is looked up in the very list it was measured from', () {
    const offsets = GroupOffsets([], []);

    expect(offsets.isEmpty, isTrue);
    expect(offsets.offsetOf('anything'), 0);
  });

  test('a filtered list resolves its own indexes', () {
    final offsets = GroupOffsets([_group('b'), _group('d')], const [0, 120]);

    expect(offsets.offsetOf('b'), 0);
    expect(offsets.offsetOf('d'), 120);
  });

  test('a group the measured list does not carry falls back to the top', () {
    final offsets = GroupOffsets([_group('b')], const [0]);

    expect(offsets.offsetOf('a'), 0);
  });

  test('proxyIndexFinder and selectedRowOffset track reordered proxies', () {
    final reordered = EqualUnmodifiableListView<Proxy>(const [
      Proxy(name: 'n3', type: 'ss'),
      Proxy(name: 'n1', type: 'ss'),
      Proxy(name: 'n0', type: 'ss'),
      Proxy(name: 'n2', type: 'ss'),
    ]);

    final finder = proxyIndexFinder(reordered);
    expect(finder(const ValueKey<String>('n3')), 0);
    expect(finder(const ValueKey<String>('n2')), 3);
    expect(finder(const ValueKey<String>('missing')), isNull);
    expect(finder(const ValueKey<int>(1)), isNull);

    expect(
      selectedRowOffset(
        proxies: reordered,
        selectedProxyName: 'n2',
        columns: 2,
        rowExtent: 80,
      ),
      80,
    );
    expect(
      selectedRowOffset(
        proxies: reordered,
        selectedProxyName: null,
        columns: 2,
        rowExtent: 80,
      ),
      isNull,
    );
  });
}
