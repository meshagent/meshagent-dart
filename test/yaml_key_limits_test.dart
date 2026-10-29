import 'dart:collection';

import 'package:meshagent/yaml/equality.dart';
import 'package:meshagent/yaml/yaml.dart';
import 'package:test/test.dart';

final _complexityError = throwsA(
  isA<YamlException>().having((error) => error.message, 'message', contains('YAML key complexity limit exceeded')),
);

void main() {
  test('hashes an aliased DAG in linear child reads', () {
    var reads = 0;
    Object? node = _CountedList(['leaf'], () => reads++);
    for (var i = 0; i < 18; i++) {
      node = _CountedList([node, node], () {
        if (++reads > 1000) throw StateError('bounded regression probe stopped');
      });
    }
    expect(deepHashCode(node), isA<int>());
    expect(reads, lessThan(100));
  });

  test('shared aliases and expanded equivalents hash equally', () {
    final shared = <Object?>[
      'leaf',
      {'answer': 42},
    ];
    final expanded = [
      [
        'leaf',
        {'answer': 42},
      ],
      [
        'leaf',
        {'answer': 42},
      ],
    ];
    expect(deepEquals([shared, shared], expanded), isTrue);
    expect(deepHashCode([shared, shared]), deepHashCode(expanded));
    expect(deepHashCode({'a': 1, 'b': 2}), deepHashCode({'b': 2, 'a': 1}));
  });

  test('preserves collection keys, scalar wrappers, NaN and null', () {
    final map =
        loadYaml('''
? [one, two]
: sequence
? {a: 1, b: 2}
: mapping
.nan: nan
null: nothing
''')
            as YamlMap;
    expect(map[['one', 'two']], 'sequence');
    expect(map.containsKey(['one', 'two']), isTrue);
    expect(map[{'b': 2, 'a': 1}], 'mapping');
    expect(map.containsKey({'b': 2, 'a': 1}), isTrue);
    expect(map[double.nan], 'nan');
    expect(map[null], 'nothing');
    expect(deepHashCode(loadYamlNode('value')), deepHashCode('value'));
  });

  test('still detects duplicate structural and NaN keys', () {
    for (final source in [
      '? [one, two]\n: a\n? [one, two]\n: b\n',
      '? {a: 1, b: 2}\n: a\n? {b: 2, a: 1}\n: b\n',
      '? {? [one, two]: nested}\n: a\n? {? [one, two]: nested}\n: b\n',
      '.nan: first\n.NaN: second\n',
    ]) {
      expect(() => loadYaml(source), throwsA(isA<YamlException>().having((error) => error.message, 'message', 'Duplicate mapping key.')));
    }
  });

  test('supports cyclic sequence and mapping keys', () {
    for (final source in ['? &a [*a]\n: cyclic\n', '? &a {self: *a}\n: cyclic\n', '? &a [{self: *a}]\n: cyclic\n']) {
      final map = loadYaml(source) as YamlMap;
      expect(map[map.keys.single], 'cyclic');
      expect(deepHashCode(map.keys.single), isA<int>());
    }
  });

  test('preserves cycle comparison and context-dependent hashing', () {
    final first = <Object?>[];
    first.add(first);
    final second = <Object?>[];
    second.add(second);
    expect(deepEquals(first, second), isTrue);
    expect(deepHashCode(first), deepHashCode(second));
    expect(deepEquals(first, [second]), isFalse);
    expect(deepEquals([first, first], [second, second]), isTrue);
    expect(deepHashCode([first, first]), deepHashCode([second, second]));
    // An ordinary operation following cycles must not retain traversal state.
    expect(deepEquals([1, 2], [1, 2]), isTrue);
  });

  test('keeps ordinary alias identity and cycles in values', () {
    final map = loadYaml('first: &a [one, two]\nsecond: *a\ncycle: &b [*b]\n') as YamlMap;
    expect(identical(map['first'], map['second']), isTrue);
    final cycle = map['cycle'] as YamlList;
    expect(identical(cycle, cycle.single), isTrue);
  });

  test('hash memoization never survives a completed operation', () {
    final values = <Object?>[1];
    expect(deepHashCode(values), deepHashCode([1]));
    values.add(2);
    expect(deepHashCode(values), deepHashCode([1, 2]));
  });

  test('wrapped node lookups preserve scalar and missing-key semantics', () {
    final map = YamlMap.wrap({'value': null});
    expect(map.containsKey('value'), isTrue);
    expect(map.containsKey('missing'), isFalse);
    expect(map.nodes.containsKey('value'), isTrue);
    expect(map.nodes.containsKey(YamlScalar.wrap('value')), isTrue);
    expect(map.nodes.containsKey(YamlScalar.wrap('missing')), isFalse);
  });

  test('bounds equality as well as hashing', () {
    expect(() => deepEquals(_dag(18), _dag(18)), _complexityError);
    expect(deepEquals(_dag(6), _dag(6)), isTrue);
    expect(deepHashCode(['after failure']), isA<int>());
  });

  test('map equality does not scan all scalar keys for every lookup', () {
    for (final wrapped in [false, true]) {
      var comparisons = 0;
      YamlMap makeMap() {
        final entries = <Object?, Object?>{for (var i = 0; i < 500; i++) _CountedKey(i, () => comparisons++): i};
        if (wrapped) return YamlMap.wrap(entries);
        final nodes = deepEqualsMap<dynamic, YamlNode>();
        for (final entry in entries.entries) {
          nodes[YamlScalar.wrap(entry.key)] = YamlScalar.wrap(entry.value);
        }
        return YamlMap.internal(nodes, loadYamlNode('key').span, CollectionStyle.ANY);
      }

      final first = makeMap();
      final second = makeMap();
      comparisons = 0;
      expect(deepEquals(first, second), isTrue);
      expect(comparisons, lessThan(10000));
    }
  });

  test('bounds recursive callbacks through map values and key lookups', () {
    var key = '[leaf]';
    for (var i = 0; i < 24; i++) {
      key = '{? $key : value}';
    }
    expect(() => loadYaml('? $key\n: result\n'), _complexityError);
    expect(loadYaml('? {? [leaf] : value}\n: result\n'), isA<YamlMap>());
  });

  test('bounds native and wrapped cyclic collections', () {
    final list = <Object?>[];
    list.add(list);
    final map = <String, Object?>{};
    map['self'] = map;
    expect(deepHashCode(list), isA<int>());
    expect(deepHashCode(map), isA<int>());
    expect(() => deepHashCode(YamlList.wrap(list)), _complexityError);
    expect(() => deepHashCode(YamlMap.wrap(map)), _complexityError);
  });

  final loaders = <String, Object? Function(String)>{
    'value': loadYaml,
    'node': loadYamlNode,
    'document': loadYamlDocument,
    'stream': loadYamlStream,
    'documents': loadYamlDocuments,
    'recovery': (source) => loadYaml(source, recover: true),
  };
  for (final entry in loaders.entries) {
    test('${entry.key} API rejects excessive key depth with a source span', () {
      expect(
        () => entry.value(aliasKeyDocument(140)),
        throwsA(
          isA<YamlException>()
              .having((error) => error.message, 'message', contains('YAML key complexity limit exceeded'))
              .having((error) => error.span, 'span', isNotNull),
        ),
      );
      expect(() => entry.value(aliasKeyDocument(6)), returnsNormally);
    });
  }

  test('post-parse map lookups use the same depth guard', () {
    final map = loadYaml('ordinary: value') as YamlMap;
    Object? key = 'leaf';
    for (var i = 0; i < 140; i++) {
      key = [key];
    }
    expect(() => map[key], _complexityError);
    expect(map['ordinary'], 'value');
  });
}

String aliasKeyDocument(int depth) {
  final source = StringBuffer('node0: &a0 [leaf]\n');
  for (var i = 1; i <= depth; i++) {
    source.writeln('node$i: &a$i [*a${i - 1}, *a${i - 1}]');
  }
  source.writeln('? *a$depth\n: result');
  return source.toString();
}

Object? _dag(int depth) {
  Object? value = ['leaf'];
  for (var i = 0; i < depth; i++) {
    value = [value, value];
  }
  return value;
}

class _CountedList extends ListBase<Object?> {
  _CountedList(this.items, this.onRead);

  final List<Object?> items;
  final void Function() onRead;

  @override
  int get length => items.length;
  @override
  set length(int length) => throw UnsupportedError('read only');
  @override
  Object? operator [](int index) {
    onRead();
    return items[index];
  }

  @override
  void operator []=(int index, Object? value) => throw UnsupportedError('read only');
}

class _CountedKey {
  _CountedKey(this.id, this.onCompare);

  final int id;
  final void Function() onCompare;

  @override
  int get hashCode => id;

  @override
  bool operator ==(Object other) {
    onCompare();
    return other is _CountedKey && other.id == id;
  }
}
