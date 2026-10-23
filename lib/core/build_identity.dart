class BuildIdentity {
  static const commit = String.fromEnvironment('BUILD_COMMIT');
  static const version = String.fromEnvironment('BUILD_VERSION');
  static bool get identified =>
      RegExp(r'^[0-9a-f]{40}$').hasMatch(commit) && version.isNotEmpty;
  static String get label => identified
      ? '$version · ${commit.substring(0, 7)}'
      : 'Compilación de desarrollo';
}
