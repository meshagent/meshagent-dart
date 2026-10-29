import 'package:meshagent/meshagent.dart';
import 'package:meshagent/yaml/yaml.dart';
import 'package:test/test.dart';

void main() {
  final source = StringBuffer('node0: &a0 [leaf]\n');
  for (var i = 1; i <= 140; i++) {
    source.writeln('node$i: &a$i [*a${i - 1}, *a${i - 1}]');
  }
  source.writeln('? *a140\n: result');

  for (final factory in <String, Object Function(String)>{
    'service': ServiceSpec.fromYaml,
    'template': ServiceTemplateSpec.fromYaml,
    'scheduled task': ScheduledTaskSpec.fromYaml,
  }.entries) {
    test('${factory.key} factory rejects complex YAML keys before JSON conversion', () {
      expect(
        () => factory.value(source.toString()),
        throwsA(isA<YamlException>().having((error) => error.message, 'message', contains('YAML key complexity limit exceeded'))),
      );
    });
  }

  test('ordinary factory inputs and aliases remain valid', () {
    expect(ServiceSpec.fromYaml('metadata: {name: service}\n').metadata.name, 'service');
    expect(ServiceTemplateSpec.fromYaml('metadata: {name: template}\n').metadata.name, 'template');
    final task = ScheduledTaskSpec.fromYaml('''
metadata: {name: scheduled}
schedule: '0 * * * *'
queue:
  name: jobs
  payload:
    first: &value [one, two]
    second: *value
''');
    expect(task.queue!.payload['first'], ['one', 'two']);
    expect(task.queue!.payload['second'], ['one', 'two']);
  });
}
