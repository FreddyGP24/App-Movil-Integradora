import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

Future<void> main(List<String> arguments) async {
  final directory = Directory('build/evidence/tt04')
    ..createSync(recursive: true);
  final git = await Process.run('git', ['rev-parse', 'HEAD']);
  final status = await Process.run('git', ['status', '--porcelain']);
  final paired = jsonDecode(File('ci/backend.json').readAsStringSync());
  File('${directory.path}/manifest.json').writeAsStringSync(
    jsonEncode({
      'task': 'TT-04',
      'working_tree_dirty': status.stdout.toString().trim().isNotEmpty,
      'pubspec_lock_sha256': sha256
          .convert(File('pubspec.lock').readAsBytesSync())
          .toString(),
      'tested_mobile_sha': git.stdout.toString().trim(),
      'source_mobile_sha': Platform.environment['TT04_SOURCE_SHA'],
      'backend': paired,
      'outcome': arguments.isEmpty ? 'unknown' : arguments.first,
      'created_at_utc': DateTime.now().toUtc().toIso8601String(),
      'run_url': Platform.environment['GITHUB_RUN_ID'] == null
          ? null
          : '${Platform.environment['GITHUB_SERVER_URL']}/${Platform.environment['GITHUB_REPOSITORY']}/actions/runs/${Platform.environment['GITHUB_RUN_ID']}',
      'attempt': Platform.environment['GITHUB_RUN_ATTEMPT'],
    }),
  );
}
