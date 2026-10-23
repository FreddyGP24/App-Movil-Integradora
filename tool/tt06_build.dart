import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'tt06_config.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    throw ArgumentError(
      'Uso: dart tool/tt06_build.dart config/google.android.local.json',
    );
  }
  final root = File.fromUri(Platform.script).parent.parent.absolute;
  Directory.current = root;
  Future<String> run(String executable, List<String> args) async {
    final result = await Process.run(
      executable,
      args,
      runInShell: Platform.isWindows,
    );
    if (result.exitCode != 0) {
      stderr.write('${result.stdout}\n${result.stderr}');
      throw StateError('$executable terminó con código ${result.exitCode}.');
    }
    return '${result.stdout}${result.stderr}';
  }

  final apiFile = File('config/railway.json');
  final googleFile = File(arguments.single).absolute;
  final api = jsonDecode(apiFile.readAsStringSync()) as Map<String, dynamic>;
  final google =
      jsonDecode(googleFile.readAsStringSync()) as Map<String, dynamic>;
  validateTt06Configuration(api, google);
  final source = (await run('git', ['rev-parse', 'HEAD'])).trim();
  final dirty =
      (await run('git', ['status', '--porcelain', '--untracked-files=all']))
          .split('\n')
          .where(
            (line) =>
                line.trim().isNotEmpty &&
                line.substring(3).trim().replaceAll('\\', '/') !=
                    '.idea/vcs.xml',
          );
  if (dirty.isNotEmpty) {
    throw StateError(
      'Registra los cambios antes de identificar el APK por commit.',
    );
  }
  final destination = Directory('build/deliveries/TT-06/$source');
  if (destination.existsSync()) {
    throw StateError(
      'Ya existe una entrega de ese commit; se conserva sin sobrescribir.',
    );
  }
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final version = RegExp(
    r'^version:\s*(\S+)',
    multiLine: true,
  ).firstMatch(pubspec)!.group(1)!;
  final buildName =
      '${version.split('+').first}-tt06.${source.substring(0, 7)}';
  final buildNumber = version.split('+').last;
  final sdkProperties = File('android/local.properties').readAsLinesSync();
  final sdk =
      Platform.environment['ANDROID_SDK_ROOT'] ??
      Platform.environment['ANDROID_HOME'] ??
      sdkProperties
          .firstWhere((s) => s.startsWith('sdk.dir='))
          .substring(8)
          .replaceAll('\\\\', '\\')
          .replaceAll('\\:', ':');
  final tools =
      Directory('$sdk/build-tools')
          .listSync()
          .whereType<Directory>()
          .where(
            (d) => RegExp(
              r'^\d+\.\d+\.\d+$',
            ).hasMatch(d.uri.pathSegments.where((s) => s.isNotEmpty).last),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (tools.isEmpty) {
    throw StateError('Instala Android SDK build-tools antes de compilar.');
  }
  final toolRoot = tools.last.path;
  final signer = '$toolRoot/apksigner${Platform.isWindows ? '.bat' : ''}';
  final aapt = '$toolRoot/aapt${Platform.isWindows ? '.exe' : ''}';
  stdout.writeln('TT-06: restaurando dependencias desde pubspec.lock.');
  await run('flutter', ['pub', 'get', '--enforce-lockfile']);
  final lockHash = sha256
      .convert(File('pubspec.lock').readAsBytesSync())
      .toString();
  stdout.writeln('TT-06: compilando $buildName contra HTTPS.');
  final buildLog = await run('flutter', [
    'build',
    'apk',
    '--profile',
    '--no-pub',
    '--dart-define-from-file=${apiFile.path}',
    '--dart-define-from-file=${googleFile.path}',
    '--dart-define=BUILD_COMMIT=$source',
    '--dart-define=BUILD_VERSION=$buildName+$buildNumber',
    '--build-name=$buildName',
    '--build-number=$buildNumber',
  ]);
  final apk = File('build/app/outputs/flutter-apk/app-profile.apk');
  final signature = await run(signer, ['verify', '--print-certs', apk.path]);
  final certSha1 = RegExp(
    r'certificate SHA-1 digest:\s*([0-9a-fA-F]+)',
  ).firstMatch(signature)?.group(1)?.toLowerCase();
  const authorizedSha1 = '894b104de5c7c22a06a0bc7c83a0d147b23e746c';
  if (certSha1 != authorizedSha1) {
    throw StateError(
      'La firma no coincide con la aceptada en HU-06; no distribuyas este APK.',
    );
  }
  final badging = await run(aapt, ['dump', 'badging', apk.path]);
  if (!badging.contains("package: name='com.lidia.labflow_mobile'")) {
    throw StateError(
      'El paquete no coincide con el registro Android de Google.',
    );
  }
  final permissions = await run(aapt, ['dump', 'permissions', apk.path]);
  for (final required in [
    'android.permission.INTERNET',
    'android.permission.CAMERA',
  ]) {
    if (!permissions.contains(required)) {
      throw StateError('Falta el permiso $required.');
    }
  }
  final sdkVersion = jsonDecode(
    await run('flutter', ['--version', '--machine']),
  );
  destination.createSync(recursive: true);
  final output = apk.copySync(
    '${destination.path}/labflow-tt06-${source.substring(0, 7)}-profile.apk',
  );
  File('${destination.path}/build.log').writeAsStringSync(buildLog);
  File(
    '${destination.path}/android-package.txt',
  ).writeAsStringSync('$badging\n$permissions\n$signature');
  final manifest = {
    'task': 'TT-06',
    'source_commit': source,
    'source_clean': true,
    'version': '$buildName+$buildNumber',
    'mode': 'profile',
    'package': 'com.lidia.labflow_mobile',
    'api': api,
    'google_server_client_id_sha256': sha256
        .convert(utf8.encode(google['GOOGLE_SERVER_CLIENT_ID'] as String))
        .toString(),
    'certificate_sha1': certSha1,
    'pubspec_lock_sha256': lockHash,
    'flutter': sdkVersion,
    'apk': output.uri.pathSegments.last,
    'apk_sha256': sha256.convert(output.readAsBytesSync()).toString(),
    'apk_bytes': output.lengthSync(),
    'created_at_utc': DateTime.now().toUtc().toIso8601String(),
    'backend_deployment_sha': null,
    'physical_acceptance': 'pending',
    'google_physical_acceptance': 'pending',
    'distribution': 'internal-testing-only',
  };
  File('${destination.path}/manifest.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );
  stdout.writeln('APK y manifiesto: ${destination.absolute.path}');
}
