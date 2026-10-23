import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    throw ArgumentError('Pass the Laravel exported contract path.');
  }
  final original = File(arguments.single).absolute;
  final directory = Directory('build/evidence/tt04/regression')
    ..createSync(recursive: true);
  final mutated = File('${directory.path}/mutated.json').absolute;
  final document =
      jsonDecode(original.readAsStringSync()) as Map<String, dynamic>;
  document['cases']['patient']['body']['data']['id'] = 123;
  mutated.writeAsStringSync(jsonEncode(document));
  final results = <String, int>{};
  for (final phase in ['baseline', 'mutation', 'restored']) {
    final path = phase == 'mutation' ? mutated.path : original.path;
    final result = await Process.run('flutter', [
      'test',
      'test/backend_contract_test.dart',
      '--no-pub',
      '--reporter',
      'expanded',
      '--dart-define=TT04_BACKEND_CONTRACT=$path',
    ], runInShell: Platform.isWindows);
    File(
      '${directory.path}/$phase.log',
    ).writeAsStringSync('${result.stdout}\n${result.stderr}');
    results[phase] = result.exitCode;
    if (phase != 'mutation' && result.exitCode != 0) {
      throw StateError(
        'Contract baseline failed: ${directory.path}/$phase.log',
      );
    }
    if (phase == 'mutation' &&
        (result.exitCode != 1 ||
            !result.stdout.toString().contains('Some tests failed'))) {
      throw StateError(
        'The changed patient ID type did not produce a test failure.',
      );
    }
  }
  File('${directory.path}/result.json').writeAsStringSync(
    jsonEncode({
      'task': 'TT-04.02',
      'mutation': 'patient.id string changed to number',
      'exit_codes': results,
      'source_contract_untouched': true,
    }),
  );
  stdout.writeln(
    'TT-04 contract regression detected; original contract passes again.',
  );
}
