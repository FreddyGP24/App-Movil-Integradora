"""Export only TT-07 changes against the source in main; preserve prior edits."""
from pathlib import Path
import difflib
import subprocess

root = Path(__file__).resolve().parent.parent
paths = [
    'lib/services/report_sharing.dart', 'lib/services/result_draft_editor.dart',
    'lib/screens/capture_results_screen.dart', 'test/hu18_draft_test.dart',
    'test/hu18_screen_test.dart', 'test/hu25_sharing_test.dart',
    'lib/screens/sample_scanner_screen.dart', 'test/hu16_scanner_test.dart',
    'lib/services/sample_label_photo.dart', 'test/tt07_label_photo_test.dart',
]

def original(path):
    result = subprocess.run(['git', 'show', 'HEAD:' + path], cwd=root,
                            capture_output=True, text=True, encoding='utf-8')
    return result.stdout if result.returncode == 0 else ''

out = root / 'docs/evidence/tt07-2026-11-28'
check = root / 'build/tt07-20261128/patch-check'
all_parts, capture_parts, scanner_parts = [], [], []
for path in paths:
    before = original(path)
    after = (root / path).read_text(encoding='utf-8')
    # The user's earlier HU-21 text removals are deliberately outside TT-07.
    if path == 'lib/screens/capture_results_screen.dart':
        block = "        const Text(\n          'Puedes guardar avances parciales. El borrador se comparte con la web y no libera el informe.',\n        ),\n"
        assert block in before and block not in after
        after = after.replace('        if (draft.canEdit) ...[', block + '        if (draft.canEdit) ...[', 1)
    if path == 'lib/screens/sample_scanner_screen.dart':
        block = "                const Text(\n                  'Usaremos la cámara para leer el código de barras de la etiqueta. '\n                  'También puedes escribir el código sin conceder acceso a la cámara.',\n                ),\n                const SizedBox(height: 12),\n"
        assert block in before and block not in after
        after = after.replace('                FilledButton.icon(', block + '                FilledButton.icon(', 1)
    if path == 'test/hu16_scanner_test.dart':
        after = after.replace('HU-16.02 permite búsqueda manual sin abrir cámara',
                              'HU-16.02 explica permiso y permite búsqueda sin abrir cámara', 1)
        replacement = "    expect(find.byKey(const Key('sample-code-input')), findsOneWidget);\n    expect(find.byKey(const Key('start-sample-camera')), findsOneWidget);"
        assert replacement in after
        after = after.replace(replacement, "    expect(find.textContaining('sin conceder acceso'), findsOneWidget);", 1)
    lines = ''.join(difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                        fromfile='a/' + path if before else '/dev/null', tofile='b/' + path))
    assert lines, path
    section = 'diff --git a/' + path + ' b/' + path + '\n'
    if not before:
        section += 'new file mode 100644\n'
    section += lines
    all_parts.append(section)
    if 'sample_scanner' in path or 'sample_label_photo' in path or 'hu16_scanner' in path or 'tt07_label_photo' in path:
        scanner_parts.append(section)
    elif path not in ['lib/services/report_sharing.dart', 'test/hu25_sharing_test.dart']:
        capture_parts.append(section)
    target = check / path
    target.parent.mkdir(parents=True, exist_ok=True)
    if before:
        target.write_text(before, encoding='utf-8', newline='\n')
    elif target.exists():
        target.unlink()
    (target.parent / (target.name + '.expected')).write_text(after, encoding='utf-8', newline='\n')
for name, parts in [('tt07-fixes.diff', all_parts), ('tt07-capture-fixes.diff', capture_parts), ('tt07-scanner-fix.diff', scanner_parts)]:
    (out / name).write_text(''.join(parts), encoding='utf-8', newline='\n')
patch = out / 'tt07-fixes.diff'
relative_check = check.relative_to(root).as_posix()
subprocess.run(['git', 'apply', '--check', '--directory=' + relative_check, str(patch)], cwd=root, check=True)
subprocess.run(['git', 'apply', '--directory=' + relative_check, str(patch)], cwd=root, check=True)
for path in paths:
    target = check / path
    assert target.read_text(encoding='utf-8') == (target.parent / (target.name + '.expected')).read_text(encoding='utf-8'), path
print('patch_applies_to_clean_source=true; preexisting_HU21_edits_excluded=true')
