import 'dart:convert';
import 'dart:io';

/// Runs the authors' opt-in tests against a separate, explicitly marked checkout.
Future<void> main(List<String> arguments) async {
  final ports = {
    '06': 18066,
    '15': 18065,
    '16': 18076,
    '18': 18078,
    '25': 18025,
  };
  if (arguments.length != 2 || !ports.containsKey(arguments[1])) {
    throw ArgumentError(
      'Usage: dart tool/tt04_backend_acceptance.dart BACKEND_ROOT 06|15|16|18|25',
    );
  }
  final backend = Directory(arguments[0]).absolute.path;
  final story = arguments[1];
  if (File('$backend/.env').existsSync() ||
      !File('$backend/.tt04-disposable').existsSync() ||
      File('$backend/.tt04-disposable').readAsStringSync().trim() !=
          'TT-04-local-only') {
    throw StateError(
      'Use a disposable backend without .env and with the TT-04 marker.',
    );
  }
  final directory = Directory('build/evidence/tt04/hu$story')
    ..createSync(recursive: true);
  final log = File('${directory.path}/steps.log').openWrite();
  final environment = {
    'HU${story}_BACKEND_ROOT': backend,
    'HU${story}_DISPOSABLE_BACKEND': 'true',
    if (story == '25')
      'HU25_ACCEPTANCE_FIXTURE':
          '$backend/storage/app/private/HU-25-fixture.json',
  };
  File(
    '$backend/.hu$story-disposable',
  ).writeAsStringSync('HU-$story-local-only');
  Future<void> run(String executable, List<String> args) async {
    final result = await Process.run(
      executable,
      args,
      environment: environment,
      runInShell: Platform.isWindows,
    );
    log.writeln('${result.stdout}\n${result.stderr}');
    if (result.exitCode != 0) {
      throw StateError(
        '$executable failed (${result.exitCode}); see ${directory.path}/steps.log',
      );
    }
  }

  Process? server;
  var passed = false;
  try {
    await run('php', [
      File('tool/hu${story}_backend/prepare.php').absolute.path,
    ]);
    server = await Process.start('php', [
      '-S',
      '127.0.0.1:${ports[story]}',
      File('tool/hu${story}_backend/router.php').absolute.path,
    ], environment: environment);
    // Server logs stay local: they may contain fixture request diagnostics.
    final serverLog = File('${directory.path}/server.local.log').openWrite();
    server.stdout.listen(serverLog.add);
    server.stderr.listen(serverLog.add);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 1);
    var ready = false;
    for (var attempt = 0; attempt < 80 && !ready; attempt++) {
      try {
        final response = await (await client.getUrl(
          Uri.parse('http://127.0.0.1:${ports[story]}/up'),
        )).close();
        ready = response.statusCode == 200;
        await response.drain<void>();
      } on SocketException {
        // The PHP listener is still starting.
      }
      if (!ready) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    client.close(force: true);
    if (!ready) {
      throw StateError('Disposable Laravel server did not become ready.');
    }
    await run('flutter', [
      'test',
      story == '25'
          ? 'test/hu25_real_backend_test.dart'
          : 'test/hu${story}_backend_test.dart',
      '--no-pub',
      '--reporter',
      'expanded',
      story == '25'
          ? '--dart-define=RUN_HU25_LOCAL_ACCEPTANCE=true'
          : '--dart-define=RUN_HU${story}_BACKEND_ACCEPTANCE=true',
      '--dart-define=API_ENVIRONMENT=development',
      '--dart-define=API_ALLOW_LOCAL_HTTP=true',
      '--dart-define=API_BASE_URL=http://127.0.0.1:${ports[story]}/api/v1',
      if (story == '06') '--dart-define=HU06_DISPOSABLE_BACKEND=true',
      if (story == '06')
        '--dart-define=HU06_FIXTURE_FILE=$backend/storage/app/private/hu06-validation/fixture.json',
    ]);
    if (story == '18') {
      await run('php', [File('tool/hu18_backend/verify.php').absolute.path]);
    }
    passed = true;
  } finally {
    server?.kill();
    if (server != null) await server.exitCode;
    await log.close();
    File('${directory.path}/result.json').writeAsStringSync(
      jsonEncode({
        'task': 'TT-04.03',
        'story': 'HU-$story',
        'passed': passed,
        'provider':
            'Laravel HTTP real; isolated SQLite; external services doubled',
      }),
    );
  }
  stdout.writeln('TT-04 HU-$story HTTP acceptance passed.');
}
