#!/usr/bin/env sh
set -eu
command -v flutter >/dev/null 2>&1 || { echo "Flutter no está en PATH."; exit 1; }
if [ ! -f android/gradle/wrapper/gradle-wrapper.jar ]; then
  task_tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$task_tmp_dir"' EXIT
  flutter create --platforms=android --project-name wrapper_seed --org com.lidia "$task_tmp_dir"
  cp "$task_tmp_dir/android/gradle/wrapper/gradle-wrapper.jar" android/gradle/wrapper/
  cp "$task_tmp_dir/android/gradlew" "$task_tmp_dir/android/gradlew.bat" android/
fi
flutter pub get
echo "Proyecto preparado. Abre esta carpeta en Android Studio."
